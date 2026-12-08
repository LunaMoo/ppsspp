// 4xScaleHQ, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// 4xScaleHQ by guest(r) (Copyright (C) 2005 guest(r) - guest.r@gmail.com, GNU GPL v2 or later), ported from
// libretro's slang-shaders. An HQ4x-like smoother that needs no lookup table: it works out 4x4 subpixels per
// texel, each a blend of the texels around it weighted by how alike they are. Like the original (which has a
// bicubic pass after it), the subpixels are blended into each other, here bilinearly.
//
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation; either version 2 of the License, or (at your
// option) any later version.

float hqDiff(vec4 a, vec4 b) {
	vec4 d = abs(a - b);
	return d.r + d.g + d.b + d.a;
}

float hqSum(vec4 a) {
	return a.r + a.g + a.b + a.a;
}

// p: a subpixel center, in texels. The original's reads (nearest, at offsets of a quarter and half a texel).
vec4 scaleHQ(highp vec2 p) {
#define T(x, y) texFetch(floor(p + vec2(x, y)))
	vec4 c = T(0.0, 0.0);
	vec4 i1 = T(-0.25, -0.25); vec4 i2 = T(0.25, -0.25); vec4 i3 = T(0.25, 0.25); vec4 i4 = T(-0.25, 0.25);
	vec4 o1 = T(-0.5, -0.5); vec4 o2 = T(0.5, -0.5); vec4 o3 = T(0.5, 0.5); vec4 o4 = T(-0.5, 0.5);
	vec4 s1 = T(0.0, -0.5); vec4 s2 = T(0.5, 0.0); vec4 s3 = T(0.0, 0.5); vec4 s4 = T(-0.5, 0.0);
#undef T

	float ko1 = hqDiff(o1, c);
	float ko2 = hqDiff(o2, c);
	float ko3 = hqDiff(o3, c);
	float ko4 = hqDiff(o4, c);

	float k1 = min(hqDiff(i1, i3), max(ko1, ko3));
	float k2 = min(hqDiff(i2, i4), max(ko2, ko4));

	float w1 = k2; if (ko3 < ko1) w1 *= ko3 / ko1;
	float w2 = k1; if (ko4 < ko2) w2 *= ko4 / ko2;
	float w3 = k2; if (ko1 < ko3) w3 *= ko1 / ko3;
	float w4 = k1; if (ko2 < ko4) w4 *= ko2 / ko4;

	c = (w1 * o1 + w2 * o2 + w3 * o3 + w4 * o4 + 0.001 * c) / (w1 + w2 + w3 + w4 + 0.001);
	// mx 1.0, k -1.10, min_w 0.03, max_w 0.75, lum_add 0.33 (the original's constants).
	w1 = -1.10 * (hqDiff(i1, c) + hqDiff(i3, c)) / (0.125 * hqSum(i1 + i3) + 0.33);
	w2 = -1.10 * (hqDiff(i2, c) + hqDiff(i4, c)) / (0.125 * hqSum(i2 + i4) + 0.33);
	w3 = -1.10 * (hqDiff(s1, c) + hqDiff(s3, c)) / (0.125 * hqSum(s1 + s3) + 0.33);
	w4 = -1.10 * (hqDiff(s2, c) + hqDiff(s4, c)) / (0.125 * hqSum(s2 + s4) + 0.33);
	w1 = clamp(w1 + 1.0, 0.03, 0.75);
	w2 = clamp(w2 + 1.0, 0.03, 0.75);
	w3 = clamp(w3 + 1.0, 0.03, 0.75);
	w4 = clamp(w4 + 1.0, 0.03, 0.75);
	return (w1 * (i1 + i3) + w2 * (i2 + i4) + w3 * (s1 + s3) + w4 * (s2 + s4) + c) / (2.0 * (w1 + w2 + w3 + w4) + 1.0);
}

vec4 sampleTexture(highp vec2 uv) {
	// The four subpixel centers around uv, on the grid of 4 per texel.
	highp vec2 q = uv * texSize * 4.0 - vec2(0.5, 0.5);
	highp vec2 q0 = floor(q);
	highp vec2 f = q - q0;
	vec4 a = scaleHQ((q0 + vec2(0.5, 0.5)) * 0.25);
	vec4 b = scaleHQ((q0 + vec2(1.5, 0.5)) * 0.25);
	vec4 c = scaleHQ((q0 + vec2(0.5, 1.5)) * 0.25);
	vec4 d = scaleHQ((q0 + vec2(1.5, 1.5)) * 0.25);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
