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

class PointerWrap;

void Register_sceImpose();
void Register_sceImpose_driver();
void __ImposeInit();
void __ImposeDoState(PointerWrap &p);

// Muting with the sound (note) button, as impose does: the game's audio goes silent until the
// button is pressed again or the volume changes. This is the host's state, like the volume, so
// it isn't in savestates and lasts across games. Safe to call from any thread.
bool __ImposeIsMuted();
void __ImposeSetMuted(bool muted);

// What the host changed with the volume keys and the sound button (the game volume, and the
// sound mode, which is g_Config.iPSPSoundMode): reported through sceImposeChanges, as impose does
// for its own buttons, so the XMB's impose_plugin can show them. Safe to call from any thread.
void __ImposeHostChangedVolume();
void __ImposeHostChangedSoundMode();
