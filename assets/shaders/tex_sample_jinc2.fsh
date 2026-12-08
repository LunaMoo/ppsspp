// Jinc2, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Hyllian's Jinc2 (Copyright (C) 2011-2014 Hyllian/Jararaca - sergiogdb@gmail.com, GNU GPL v2 or later), ported
// from libretro's slang-shaders, with its default settings (window sinc 0.44, sinc 0.82, anti-ringing 0.5). A
// windowed jinc over the 4x4 texels around uv: round (the same in every direction), so it doesn't favour
// horizontal and vertical edges the way the separable filters do. Soft, for 3D textures, photos and painted art.
//
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation; either version 2 of the License, or (at your
// option) any later version.

float jincWeight(vec2 d) {
	float x = length(d);
	// wa = 0.44 pi, wb = 0.82 pi
	return (x == 0.0) ? (1.38230077 * 2.57610598) : sin(x * 1.38230077) * sin(x * 2.57610598) / (x * x);
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 pc = uv * texSize - vec2(0.5, 0.5);
	highp vec2 base = floor(pc);
	vec2 f = pc - base;

	vec4 sum = vec4(0.0, 0.0, 0.0, 0.0);
	float weights = 0.0;
#define JINC_TAP(x, y) { float w = jincWeight(vec2(x, y) - f); sum += texFetch(base + vec2(x, y)) * w; weights += w; }
#define JINC_ROW(y) JINC_TAP(-1.0, y) JINC_TAP(0.0, y) JINC_TAP(1.0, y) JINC_TAP(2.0, y)
	JINC_ROW(-1.0)
	JINC_ROW(0.0)
	JINC_ROW(1.0)
	JINC_ROW(2.0)
#undef JINC_ROW
#undef JINC_TAP
	vec4 color = sum / weights;

	// Anti-ringing: halfway back toward the range of the 2x2 nearest texels.
	vec4 c00 = texFetch(base);
	vec4 c10 = texFetch(base + vec2(1.0, 0.0));
	vec4 c01 = texFetch(base + vec2(0.0, 1.0));
	vec4 c11 = texFetch(base + vec2(1.0, 1.0));
	vec4 lo = min(min(c00, c10), min(c01, c11));
	vec4 hi = max(max(c00, c10), max(c01, c11));
	color = mix(color, clamp(color, lo, hi), 0.5);
	color = clamp(color, 0.0, 1.0);
	return vec4(min(color.rgb, vec3(color.a, color.a, color.a)), color.a);
}
