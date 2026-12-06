// Copyright (c) 2012- PPSSPP Project.

// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, version 2.0 or later versions.

// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License 2.0 for more details.

// A copy of the GPL 2.0 should have been included with the program.
// If not, see http://www.gnu.org/licenses/

// Official git repository and contact information can be found at
// https://github.com/hrydgard/ppsspp and http://www.ppsspp.org/.

#include <algorithm>
#include <atomic>
#include <memory>
#include <mutex>
#include <thread>
#include <utility>
#include <vector>

#include "Common/Common.h"
#include "Common/Data/Text/I18n.h"
#include "Common/Data/Text/Parsers.h"
#include "Common/File/DirListing.h"
#include "Common/File/FileUtil.h"
#include "Common/Log.h"
#include "Common/StringUtils.h"
#include "Common/System/Request.h"
#include "Common/System/System.h"
#include "Common/Thread/ThreadUtil.h"
#include "Common/UI/PopupScreens.h"

#include "Core/Config.h"
#include "Core/Loaders.h"
#include "Core/System.h"
#include "Core/Util/RecentFiles.h"

#include "UI/BackgroundAudio.h"
#include "UI/GameInfoCache.h"
#include "UI/GamePacker.h"
#include "UI/UnPackScreen.h"

namespace {

// iUnPackFormat past GamePacker::Format: extract to ISO.
const int UNPACK_TO_ISO = 3;

// "<input size> -> <output size> (66.21%)", the output's size as a share of the input's.
std::string SizeChange(uint64_t before, uint64_t after) {
	std::string text = NiceSizeFormat(before) + " -> " + NiceSizeFormat(after);
	if (before > 0) {
		text += StringFromFormat(" (%.2f%%)", 100.0 * (double)after / (double)before);
	}
	return text;
}

enum class ItemStatus {
	Pending,
	Running,
	Done,
	Skipped,
	Failed,
	Cancelled,
};

struct JobItem {
	Path input;
	Path output;
	ItemStatus status = ItemStatus::Pending;
	std::string message;
	uint64_t inputSize = 0;
	uint64_t outputSize = 0;
	bool originalDeleted = false;
};

// What a job does, fixed when it starts.
struct JobSettings {
	bool toISO = false;
	GamePacker::Format format = GamePacker::Format::CSO;
	int preset = 0;  // By format, like iCSOPreset, iCHDPreset and iPBPPreset.
	bool recursive = false;
	bool recompress = false;
	bool deleteOriginals = false;
};

// Shared between the worker thread and whichever UnPackScreen is showing. Lives in a global so that
// leaving the screen doesn't lose track of a running job: coming back shows it again.
struct JobState {
	JobSettings settings;

	std::atomic<bool> scanning{true};
	std::atomic<bool> done{false};
	std::atomic<bool> cancel{false};
	std::atomic<float> fileProgress{0.0f};
	bool wrappedUp = false;  // UI thread only.

	std::mutex mutex;
	// Guarded by mutex. Filled once scanning ends, after that only statuses change.
	std::vector<JobItem> items;
	// Order in which items finished, to show results as they come in. Guarded by mutex.
	std::vector<size_t> finished;
	int current = -1;
};

std::shared_ptr<JobState> g_job;
// The worker of g_job, joined at shutdown so it can't leave a half-written file.
std::thread g_jobThread;

bool IsJobRunning() {
	return g_job && !g_job->done;
}

const char *TargetExtension(const JobSettings &settings) {
	return settings.toISO ? ".iso" : GamePacker::ExtensionOf(settings.format);
}

bool IsDiscImageExtension(const std::string &ext) {
	return ext == ".iso" || ext == ".cso" || ext == ".chd" || ext == ".pbp";
}

void ScanFolder(const Path &folder, const JobSettings &settings, std::vector<Path> *out) {
	std::vector<File::FileInfo> files;
	File::GetFilesInDir(folder, &files, "iso:cso:chd:pbp");
	const std::string targetExt = TargetExtension(settings);
	for (const auto &file : files) {
		if (file.isDirectory) {
			if (settings.recursive) {
				ScanFolder(file.fullName, settings, out);
			}
			continue;
		}
		const std::string ext = file.fullName.GetFileExtension();
		// Files already in the chosen format are recompressed only when asked. An ISO has nothing to redo.
		if (ext == targetExt && (settings.toISO || !settings.recompress)) {
			continue;
		}
		out->push_back(file.fullName);
	}
}

// "<name> (2).<ext>", "<name> (3).<ext>"... for a name that's taken.
Path NumberedName(const Path &path) {
	const std::string ext = path.GetFileExtension();
	std::string name = path.GetFilename();
	name.resize(name.size() - ext.size());
	for (int i = 2; i < 1000; i++) {
		Path candidate = path.NavigateUp() / StringFromFormat("%s (%d)%s", name.c_str(), i, ext.c_str());
		if (!File::Exists(candidate)) {
			return candidate;
		}
	}
	return Path();
}

void RunJob(std::shared_ptr<JobState> job, Path source, bool folder) {
	SetCurrentThreadName("UnPack");
	// Games in Android's scoped storage are read and written through JNI.
	AndroidJNIThreadContext jniContext;
	auto sy = GetI18NCategory(I18NCat::SYSTEM);

	const JobSettings &settings = job->settings;
	std::vector<Path> inputs;
	if (folder) {
		ScanFolder(source, settings, &inputs);
		std::sort(inputs.begin(), inputs.end());
	} else {
		inputs.push_back(source);
	}

	const std::string targetExt = TargetExtension(settings);
	{
		std::lock_guard<std::mutex> guard(job->mutex);
		for (const Path &input : inputs) {
			JobItem item;
			item.input = input;
			job->items.push_back(std::move(item));
		}
	}
	job->scanning = false;

	for (size_t i = 0; i < inputs.size(); i++) {
		JobItem item;
		{
			std::lock_guard<std::mutex> guard(job->mutex);
			item = job->items[i];
		}

		auto finish = [&](ItemStatus status, std::string_view message) {
			std::lock_guard<std::mutex> guard(job->mutex);
			job->items[i].status = status;
			job->items[i].message = message;
			job->items[i].output = item.output;
			job->items[i].inputSize = item.inputSize;
			job->items[i].outputSize = item.outputSize;
			job->items[i].originalDeleted = item.originalDeleted;
			job->finished.push_back(i);
		};

		if (job->cancel) {
			finish(ItemStatus::Cancelled, "");
			continue;
		}

		const std::string inputExt = item.input.GetFileExtension();
		if (!IsDiscImageExtension(inputExt)) {
			finish(ItemStatus::Failed, sy->T("UnPackNotImage", "Not an ISO, CSO, CHD or PBP file"));
			continue;
		}
		if (inputExt == ".iso" && settings.toISO) {
			finish(ItemStatus::Skipped, sy->T("UnPackAlreadyISO", "Already an ISO"));
			continue;
		}

		std::string baseName = item.input.GetFilename();
		baseName.resize(baseName.size() - inputExt.size());
		if (inputExt == ".pbp") {
			// Homebrew and PS1 EBOOTs are PBPs too, and a folder of games is full of them.
			std::unique_ptr<FileLoader> loader(ConstructFileLoader(item.input));
			std::string identifyError;
			if (!loader || !loader->Exists() || Identify_File(loader.get(), &identifyError) != IdentifiedFileType::PSP_ISO_NP) {
				finish(ItemStatus::Skipped, sy->T("UnPackNotUMDPBP", "Not a PSP game EBOOT (homebrew or PS1?)"));
				continue;
			}
			// PSP/GAME/<folder>/EBOOT.PBP becomes <DISC_ID>.<ext> next to it, as on the game screen.
			if (equalsNoCase(item.input.GetFilename(), "EBOOT.PBP")) {
				const std::string discId = SanitizeString(GetPBPGameID(loader.get()), StringRestriction::FileName);
				if (!discId.empty()) {
					baseName = discId;
				}
			}
		}

		item.inputSize = File::GetFileSize(item.input);
		const Path finalOutput = item.input.NavigateUp() / (baseName + targetExt);
		// Recompressing in the same format writes beside the original, and takes its name if it's deleted.
		const bool sameName = finalOutput == item.input;
		if (!sameName && File::Exists(finalOutput)) {
			item.output = finalOutput;
			finish(ItemStatus::Skipped, sy->T("UnPackOutputExists", "Output file already exists"));
			continue;
		}
		const Path writeOutput = sameName ? NumberedName(finalOutput) : finalOutput;
		if (writeOutput.empty()) {
			finish(ItemStatus::Failed, sy->T("UnPackNoName", "No free file name for the output"));
			continue;
		}
		item.output = writeOutput;

		{
			std::lock_guard<std::mutex> guard(job->mutex);
			job->items[i].status = ItemStatus::Running;
			job->items[i].output = writeOutput;
			job->current = (int)i;
		}
		job->fileProgress = 0.0f;

		INFO_LOG(Log::Loader, "UnPack: %s -> %s", item.input.c_str(), writeOutput.c_str());
		auto progress = [job](float p) {
			job->fileProgress = p;
			return !job->cancel;
		};
		std::string error;
		bool cancelled = false;
		const bool success = GamePacker::Convert(item.input, writeOutput, settings.toISO, settings.format, settings.preset, progress, &error, &cancelled);
		if (cancelled) {
			finish(ItemStatus::Cancelled, "");
			continue;
		}
		if (!success) {
			ERROR_LOG(Log::Loader, "UnPack: Failed on %s: %s", item.input.c_str(), error.c_str());
			finish(ItemStatus::Failed, error);
			continue;
		}

		item.outputSize = File::GetFileSize(writeOutput);
		std::string message;
		if (settings.deleteOriginals && item.outputSize > 0) {
			if (File::Delete(item.input)) {
				item.originalDeleted = true;
				if (sameName) {
					if (File::Rename(writeOutput, finalOutput)) {
						item.output = finalOutput;
					} else {
						message = sy->T("UnPackRenameFailed", "Could not rename the new file");
					}
				} else if (equalsNoCase(item.input.GetFilename(), "EBOOT.PBP")) {
					// Fails, as it should, when the game's folder still holds anything else.
					File::DeleteDir(item.input.NavigateUp());
				}
			} else {
				message = sy->T("UnPackDeleteFailed", "Could not delete the original");
			}
		}
		finish(ItemStatus::Done, message);
	}

	{
		std::lock_guard<std::mutex> guard(job->mutex);
		job->current = -1;
	}
	job->done = true;
}

void StartJob(const Path &source, bool folder) {
	// One game screen pack at a time too: both could pick the same file.
	if (IsJobRunning() || GamePacker::IsBusy() || PSP_IsInited()) {
		return;
	}

	JobSettings settings;
	settings.toISO = g_Config.iUnPackFormat == UNPACK_TO_ISO;
	settings.format = (GamePacker::Format)std::clamp(g_Config.iUnPackFormat, 0, 2);
	switch (settings.format) {
	case GamePacker::Format::CHD: settings.preset = g_Config.iCHDPreset; break;
	case GamePacker::Format::PBP: settings.preset = g_Config.iPBPPreset; break;
	default: settings.preset = g_Config.iCSOPreset; break;
	}
	settings.recursive = g_Config.bUnPackIncludeSubfolders;
	settings.recompress = g_Config.bUnPackRecompress;
	settings.deleteOriginals = g_Config.bUnPackDeleteOriginals;

	if (settings.deleteOriginals) {
		// Let go of everything that might hold a game open, or Windows won't delete it.
		g_BackgroundAudio.SetGame(Path());
		g_gameInfoCache->Clear();
	}

	if (g_jobThread.joinable()) {
		// The last job, finished.
		g_jobThread.join();
	}
	auto job = std::make_shared<JobState>();
	job->settings = settings;
	g_job = job;
	g_jobThread = std::thread(RunJob, job, source, folder);
}

}  // namespace

bool IsUnPackJobRunning() {
	return IsJobRunning();
}

void ShutdownUnPack() {
	if (g_job) {
		g_job->cancel = true;
	}
	if (g_jobThread.joinable()) {
		g_jobThread.join();
	}
}

void UpdateUnPackOnUIThread() {
	if (!g_job || !g_job->done || g_job->wrappedUp) {
		return;
	}
	g_job->wrappedUp = true;

	bool anyConverted = false;
	std::lock_guard<std::mutex> guard(g_job->mutex);
	for (const JobItem &item : g_job->items) {
		if (item.status != ItemStatus::Done) {
			continue;
		}
		anyConverted = true;
		if (item.originalDeleted && g_recentFiles.ContainsFile(item.input.ToString())) {
			g_recentFiles.Remove(item.input.ToString());
			g_recentFiles.Add(item.output.ToString());
		}
	}
	if (anyConverted) {
		// New files, and maybe some gone.
		g_gameInfoCache->Clear();
	}
}

std::string_view UnPackScreen::GetTitle() const {
	auto sy = GetI18NCategory(I18NCat::SYSTEM);
	return sy->T("Un/Pack");
}

void UnPackScreen::BeforeCreateViews() {
	g_Config.iUnPackFormat = std::clamp(g_Config.iUnPackFormat, 0, UNPACK_TO_ISO);
	g_Config.iCSOPreset = std::clamp(g_Config.iCSOPreset, 0, 2);
	g_Config.iCHDPreset = std::clamp(g_Config.iCHDPreset, 0, 2);
	g_Config.iPBPPreset = std::clamp(g_Config.iPBPPreset, 0, 2);
}

void UnPackScreen::CreateContentViews(UI::ViewGroup *parent) {
	using namespace UI;

	auto sy = GetI18NCategory(I18NCat::SYSTEM);

	LinearLayout *content = parent->Add(new LinearLayout(ORIENT_VERTICAL, new LinearLayoutParams(FILL_PARENT, WRAP_CONTENT)));

	content->Add(new ItemHeader(sy->T("Status")));
	statusText_ = content->Add(new TextView(sy->T("UnPackIdle", "Pick a game or a folder to convert."), ALIGN_LEFT | FLAG_WRAP_TEXT, false));
	fileProgress_ = content->Add(new ProgressBar());
	totalProgress_ = content->Add(new ProgressBar());
	summary_ = content->Add(new NoticeView(NoticeLevel::SUCCESS, "", ""));
	summary_->SetVisibility(V_GONE);

	content->Add(new ItemHeader(sy->T("Results")));
	results_ = content->Add(new LinearLayout(ORIENT_VERTICAL, new LinearLayoutParams(FILL_PARENT, WRAP_CONTENT)));
	shownResults_ = 0;

	RefreshStatus();
}

void UnPackScreen::CreateSettingsViews(UI::ViewGroup *parent, bool inPopup) {
	using namespace UI;

	auto sy = GetI18NCategory(I18NCat::SYSTEM);
	auto di = GetI18NCategory(I18NCat::DIALOG);

	jobLockedViews_.clear();

	// Indexed by GamePacker::Format, then ISO.
	static const char *formats[] = { "CSO", "CHD", "PBP", "ISO" };
	PopupMultiChoice *formatChoice = parent->Add(new PopupMultiChoice(&g_Config.iUnPackFormat, sy->T("Convert to"), formats, 0, ARRAY_SIZE(formats), I18NCat::SYSTEM, screenManager()));
	formatChoice->OnChoice.Add([this](UI::EventParams &) {
		// The presets depend on the format.
		RecreateViews();
	});
	jobLockedViews_.push_back(formatChoice);

	// Indexed like iCSOPreset, iCHDPreset and iPBPPreset. The same presets as "Compress game".
	switch (g_Config.iUnPackFormat) {
	case (int)GamePacker::Format::CSO:
	{
		static const char *presets[] = { "Great", "PSP Compatible", "Max" };
		jobLockedViews_.push_back(parent->Add(new PopupMultiChoice(&g_Config.iCSOPreset, sy->T("Compression"), presets, 0, ARRAY_SIZE(presets), I18NCat::GAME, screenManager())));
		break;
	}
	case (int)GamePacker::Format::CHD:
	{
		static const char *presets[] = { "Large Hunk", "Small Hunk", "Quick Access" };
		jobLockedViews_.push_back(parent->Add(new PopupMultiChoice(&g_Config.iCHDPreset, sy->T("Compression"), presets, 0, ARRAY_SIZE(presets), I18NCat::GAME, screenManager())));
		break;
	}
	case (int)GamePacker::Format::PBP:
	{
		static const char *presets[] = { "Max", "PSP Compatible", "Uncompressed" };
		jobLockedViews_.push_back(parent->Add(new PopupMultiChoice(&g_Config.iPBPPreset, sy->T("Compression"), presets, 0, ARRAY_SIZE(presets), I18NCat::GAME, screenManager())));
		break;
	}
	default:
		break;
	}

	jobLockedViews_.push_back(parent->Add(new CheckBox(&g_Config.bUnPackIncludeSubfolders, sy->T("Include subfolders"))));
	if (g_Config.iUnPackFormat != UNPACK_TO_ISO) {
		jobLockedViews_.push_back(parent->Add(new CheckBox(&g_Config.bUnPackRecompress, sy->T("UnPackRecompress", "Also recompress files already in this format"))));
	}
	jobLockedViews_.push_back(parent->Add(new CheckBox(&g_Config.bUnPackDeleteOriginals, sy->T("Delete originals"))));

	const bool hasFileBrowser = System_GetPropertyBool(SYSPROP_HAS_FILE_BROWSER);
	const bool hasFolderBrowser = System_GetPropertyBool(SYSPROP_HAS_FOLDER_BROWSER);

	parent->Add(new ItemHeader(sy->T("Convert")));
	if (hasFileBrowser) {
		Choice *choice = parent->Add(new Choice(sy->T("Convert game..."), ImageID("I_FILE")));
		choice->OnClick.Add([this](UI::EventParams &) { BrowseAndStart(false); });
		jobLockedViews_.push_back(choice);
	}
	if (hasFolderBrowser) {
		Choice *choice = parent->Add(new Choice(sy->T("Convert folder..."), ImageID("I_FOLDER")));
		choice->OnClick.Add([this](UI::EventParams &) { BrowseAndStart(true); });
		jobLockedViews_.push_back(choice);
	}

	cancelChoice_ = parent->Add(new Choice(di->T("Cancel")));
	cancelChoice_->OnClick.Add([](UI::EventParams &) {
		if (g_job) {
			g_job->cancel = true;
		}
	});

	if (!hasFileBrowser && !hasFolderBrowser) {
		parent->Add(new NoticeView(NoticeLevel::WARN, sy->T("UnPackNoBrowser", "No file browser is available on this platform"), ""));
	}
	if (PSP_IsInited()) {
		parent->Add(new NoticeView(NoticeLevel::INFO, sy->T("UnPackNeedsNoGame", "Stop the game to convert games"), ""));
	}

	RefreshStatus();
}

void UnPackScreen::BrowseAndStart(bool folder) {
	auto sy = GetI18NCategory(I18NCat::SYSTEM);
	std::string_view title = sy->T("Convert");
	if (folder) {
		System_BrowseForFolder(GetRequesterToken(), title, g_Config.currentDirectory, [this](std::string_view value, int) {
			StartJob(Path(value), true);
			RefreshStatus();
		});
	} else {
		System_BrowseForFile(GetRequesterToken(), title, BrowseFileType::BOOTABLE, [this](std::string_view value, int) {
			StartJob(Path(value), false);
			RefreshStatus();
		});
	}
}

void UnPackScreen::RefreshStatus() {
	using namespace UI;

	auto sy = GetI18NCategory(I18NCat::SYSTEM);

	const bool running = IsJobRunning();
	for (View *view : jobLockedViews_) {
		view->SetEnabled(!running && !PSP_IsInited() && !GamePacker::IsBusy());
	}
	if (cancelChoice_) {
		cancelChoice_->SetVisibility(running ? V_VISIBLE : V_GONE);
		cancelChoice_->SetEnabled(running && !g_job->cancel);
	}

	if (!statusText_) {
		return;
	}

	if (!g_job) {
		fileProgress_->SetVisibility(V_GONE);
		totalProgress_->SetVisibility(V_GONE);
		return;
	}

	std::lock_guard<std::mutex> guard(g_job->mutex);
	const size_t total = g_job->items.size();
	const size_t finished = g_job->finished.size();

	// New results since the last refresh.
	for (; shownResults_ < finished && results_; shownResults_++) {
		const JobItem &item = g_job->items[g_job->finished[shownResults_]];
		std::string right;
		switch (item.status) {
		case ItemStatus::Done: right = SizeChange(item.inputSize, item.outputSize); break;
		case ItemStatus::Skipped: right = std::string(sy->T("Skipped")); break;
		case ItemStatus::Cancelled: right = std::string(sy->T("Cancelled")); break;
		default: right = std::string(sy->T("Failed")); break;
		}
		results_->Add(new InfoItem(item.input.GetFilename(), right));
		if (!item.message.empty()) {
			results_->Add(new TextView(item.message, ALIGN_LEFT | FLAG_WRAP_TEXT, true));
		}
	}

	if (g_job->scanning) {
		statusText_->SetText(sy->T("Looking for games..."));
	} else if (running && g_job->current >= 0) {
		const JobItem &item = g_job->items[g_job->current];
		std::string_view verb = sy->T("Converting");
		std::string text = StringFromFormat("%.*s (%d / %d): %s", STR_VIEW(verb), g_job->current + 1, (int)total, item.input.GetFilename().c_str());
		if (g_job->cancel) {
			text += "\n" + std::string(sy->T("UnPackCancelling", "Stopping..."));
		}
		statusText_->SetText(text);
	} else if (running) {
		statusText_->SetText(sy->T("Working..."));
	} else {
		statusText_->SetText(sy->T("Done"));
	}

	fileProgress_->SetVisibility(running && !g_job->scanning ? V_VISIBLE : V_GONE);
	fileProgress_->SetProgress(g_job->fileProgress);
	totalProgress_->SetVisibility(running && total > 1 ? V_VISIBLE : V_GONE);
	totalProgress_->SetProgress(total > 0 ? (float)finished / (float)total : 0.0f);

	if (g_job->done && summary_) {
		int converted = 0, skipped = 0, failed = 0, cancelled = 0;
		uint64_t before = 0, after = 0;
		for (const JobItem &item : g_job->items) {
			switch (item.status) {
			case ItemStatus::Done:
				converted++;
				before += item.inputSize;
				after += item.outputSize;
				break;
			case ItemStatus::Skipped: skipped++; break;
			case ItemStatus::Cancelled: cancelled++; break;
			default: failed++; break;
			}
		}
		std::string details = StringFromFormat("%s: %d, %s: %d, %s: %d",
			std::string(sy->T("Converted")).c_str(), converted,
			std::string(sy->T("Skipped")).c_str(), skipped,
			std::string(sy->T("Failed")).c_str(), failed);
		if (cancelled > 0) {
			details += StringFromFormat(", %s: %d", std::string(sy->T("Cancelled")).c_str(), cancelled);
		}
		if (converted > 0) {
			details += "\n" + SizeChange(before, after);
		}
		if (total == 0) {
			summary_->SetLevelAndText(NoticeLevel::WARN, sy->T("UnPackNothingFound", "No games to convert found"));
		} else {
			summary_->SetLevelAndText(failed > 0 || cancelled > 0 ? NoticeLevel::WARN : NoticeLevel::SUCCESS, sy->T("Done"));
		}
		summary_->SetDetailsText(details);
		summary_->SetVisibility(V_VISIBLE);
	}
}

void UnPackScreen::update() {
	UITwoPaneBaseDialogScreen::update();
	RefreshStatus();
}
