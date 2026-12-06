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

#pragma once

#include <functional>
#include <string>
#include <vector>

#include "Common/File/Path.h"
#include "Common/UI/PopupScreens.h"
#include "Core/FileSystems/CSOCompress.h"

// Compresses the game shown on the game screen as CSO, CHD or PBP, or extracts or recompresses it,
// in the background (Core/FileSystems/CSOCompress.h, CHDCompress.h and PBPCompress.h do the work).
// One game at a time.
namespace GamePacker {

enum class Container {
	None,  // Nothing we convert.
	ISO,
	CSO,
	CHD,
	PBP,  // A PSN EBOOT.PBP holding a UMD image.
};

// What the game at gamePath is stored as. *file is the image itself: for a PSP/GAME/<folder>
// game, its EBOOT.PBP.
Container DetectContainer(const Path &gamePath, Path *file);

// What a game is compressed to. Stored in the config (iPackFormat).
enum class Format {
	CSO = 0,
	CHD = 1,
	PBP = 2,
};

struct Option {
	bool toISO = false;  // Extract only.
	Format format = Format::CSO;
	int preset = 0;  // By format: CSOCompress::Preset, CHDCompress::Preset or PBPCompress::Preset.
	std::string title;
	std::string description;
};

// For an ISO every format's presets, for anything else Extract to ISO first and then the presets.
std::vector<Option> ListOptions(Container from);

// The original can't be kept: a PSP/GAME/<folder> game recompressed as PBP, whose folder only
// holds one EBOOT.PBP.
bool MustReplace(const Path &gamePath, const Option &option);

// Writes file (anything PPSSPP plays as a disc) to output as an ISO or in the given format. Blocking;
// shared with the Un/Pack screen. Never overwrites, and leaves no partial output.
bool Convert(const Path &file, const Path &output, bool toISO, Format format, int preset, const CSOCompress::ProgressFunc &progress, std::string *error, bool *cancelled);
const char *ExtensionOf(Format format);

// Whether a pack can start now: no other job (here or in Un/Pack), and no game running.
bool CanStart();
// Unless keepOriginal, the game's file is deleted once the new one is written. A name that's
// taken (by the original, when it's kept, or by another file) gets a number added.
bool Start(const Path &gamePath, const Option &option, bool keepOriginal);

bool IsBusy();
bool IsPacking(const Path &gamePath);
void Abort();

struct Status {
	Path gamePath;
	std::string label;  // "Compressing GAME.iso"
	float progress = 0.0f;
	double etaSeconds = -1.0;  // Negative if not known yet.
	bool aborting = false;
};
bool GetStatus(Status *status);

struct Result {
	Path oldPath;
	Path newPath;  // Where the game is now: oldPath unless the original was replaced.
	bool success = false;
};
// Bumped when a finished job has been wrapped up, so screens know to look at LastResult().
int Generation();
Result LastResult();

// Wraps up a finished job (replacing the original, updating recents). Call every frame.
void UpdateOnUIThread();
// Stops a running job and waits for it, leaving no partial output.
void Shutdown();

}  // namespace GamePacker

// The preset list the game screen's "Compress game" opens.
class GamePackPopupScreen : public UI::PopupScreen {
public:
	GamePackPopupScreen(const Path &gamePath, GamePacker::Container from);

	const char *tag() const override { return "GamePack"; }
	void CreatePopupContents(UI::ViewGroup *parent) override;

protected:
	bool FillVertical() const override { return options_.size() > 5; }
	UI::Size PopupWidth() const override { return 600; }
	void OnCompleted(DialogResult result) override;

private:
	void Select(int index);

	Path gamePath_;
	std::vector<GamePacker::Option> options_;
	std::vector<UI::View *> choices_;
	UI::CheckBox *keepCheckBox_ = nullptr;
	int selected_ = 0;
	bool keepOriginal_ = false;
	bool keepWanted_ = false;  // What was picked, for when an option that can't keep it is undone.
};
