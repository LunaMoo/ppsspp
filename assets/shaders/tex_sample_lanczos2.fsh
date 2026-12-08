// Lanczos2, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// The Lanczos filter with a = 2 over the 4x4 texels around uv, as in guest(r)'s lanczos2 shader (Copyright (C)
// 2007 guest(r) - guest.r@gmail.com, GNU GPL v2 or later) from libretro's slang-shaders. A bit sharper than
// Catmull-Rom, with a little more ringing at hard edges. For 3D textures, photos and painted art.
//
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation; either version 2 of the License, or (at your
// option) any later version.

// sinc(x) * sinc(x / 2), without the constant factor (the weights get normalized).
vec4 lanczosWeights(vec4 x) {
	vec4 res;
	res.x = (x.x == 0.0) ? (3.14159265 * 1.57079633) : sin(x.x * 1.57079633) * sin(x.x * 3.14159265) / (x.x * x.x);
	res.y = (x.y == 0.0) ? (3.14159265 * 1.57079633) : sin(x.y * 1.57079633) * sin(x.y * 3.14159265) / (x.y * x.y);
	res.z = (x.z == 0.0) ? (3.14159265 * 1.57079633) : sin(x.z * 1.57079633) * sin(x.z * 3.14159265) / (x.z * x.z);
	res.w = (x.w == 0.0) ? (3.14159265 * 1.57079633) : sin(x.w * 1.57079633) * sin(x.w * 3.14159265) / (x.w * x.w);
	return res;
}

vec4 lanczosRow(highp vec2 t, vec4 w) {
	return texFetch(t + vec2(-1.0, 0.0)) * w.x + texFetch(t) * w.y + texFetch(t + vec2(1.0, 0.0)) * w.z + texFetch(t + vec2(2.0, 0.0)) * w.w;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize - vec2(0.5, 0.5);
	highp vec2 base = floor(tc);
	vec2 f = tc - base;

	vec4 wx = lanczosWeights(vec4(1.0 + f.x, f.x, 1.0 - f.x, 2.0 - f.x));
	vec4 wy = lanczosWeights(vec4(1.0 + f.y, f.y, 1.0 - f.y, 2.0 - f.y));
	vec4 c = lanczosRow(base + vec2(0.0, -1.0), wx) * wy.x + lanczosRow(base, wx) * wy.y +
		lanczosRow(base + vec2(0.0, 1.0), wx) * wy.z + lanczosRow(base + vec2(0.0, 2.0), wx) * wy.w;
	c /= dot(wx, vec4(1.0, 1.0, 1.0, 1.0)) * dot(wy, vec4(1.0, 1.0, 1.0, 1.0));
	c = clamp(c, 0.0, 1.0);
	return vec4(min(c.rgb, vec3(c.a, c.a, c.a)), c.a);
}
