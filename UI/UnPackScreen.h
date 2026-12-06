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

#include <vector>

#include "Common/File/Path.h"
#include "Common/UI/Notice.h"
#include "Common/UI/View.h"
#include "Common/UI/ViewGroup.h"
#include "UI/SimpleDialogScreen.h"

// Whether the Un/Pack screen has a job going. The game screen's "Compress game" waits for it.
bool IsUnPackJobRunning();
// Stops a running job and waits for it, leaving no partial output.
void ShutdownUnPack();
// Wraps up a finished job (recents, the game list). Call every frame.
void UpdateUnPackOnUIThread();

// Tools > Un/Pack: converts one game or a folder of games between ISO, CSO, CHD and PBP, with the
// game screen's presets (GamePacker::Convert does the work).
class UnPackScreen : public UITwoPaneBaseDialogScreen {
public:
	UnPackScreen(const Path &gamePath)
		: UITwoPaneBaseDialogScreen(gamePath, TwoPaneFlags::SettingsToTheRight | TwoPaneFlags::ContentsCanScroll) {}

	const char *tag() const override { return "UnPack"; }
	void update() override;

protected:
	std::string_view GetTitle() const override;
	void BeforeCreateViews() override;
	void CreateSettingsViews(UI::ViewGroup *parent, bool inPopup) override;
	void CreateContentViews(UI::ViewGroup *parent) override;

private:
	void BrowseAndStart(bool folder);
	void RefreshStatus();

	UI::TextView *statusText_ = nullptr;
	UI::ProgressBar *fileProgress_ = nullptr;
	UI::ProgressBar *totalProgress_ = nullptr;
	NoticeView *summary_ = nullptr;
	UI::LinearLayout *results_ = nullptr;
	UI::Choice *cancelChoice_ = nullptr;
	// Disabled while a job runs.
	std::vector<UI::View *> jobLockedViews_;
	size_t shownResults_ = 0;
};
