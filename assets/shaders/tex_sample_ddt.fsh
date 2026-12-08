// DDT, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Hyllian's DDT (diagonal-detection triangulation), from libretro's slang-shaders (MIT license, below). It's
// bilinear filtering that first looks at which diagonal of the four texels around uv is the smoother one, and
// splits the square into two triangles along it, so diagonal edges get interpolated along themselves instead of
// turning into stairs. Cheap (four texel reads) and soft; where neither diagonal stands out it's plain bilinear.
//
// Copyright (C) 2011-2024 Hyllian/Jararaca - sergiogdb@gmail.com
//
// Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated
// documentation files (the "Software"), to deal in the Software without restriction, including without
// limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the
// Software, and to permit persons to whom the Software is furnished to do so, subject to the following
// conditions:
//
// The above copyright notice and this permission notice shall be included in all copies or substantial portions
// of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED
// TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
// THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF
// CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
// DEALINGS IN THE SOFTWARE.

// Where the two diagonals differ by less than this (in luma), it fades back to bilinear.
#define DDT_BIL_FALLBACK 0.6

float ddtLuma(vec4 c) {
	return dot(c.rgb, vec3(0.2126, 0.7152, 0.0722));
}

vec4 ddtBilinear(float p, float q, vec4 A, vec4 B, vec4 C, vec4 D) {
	return (1.0 - p) * (1.0 - q) * A + p * (1.0 - q) * B + (1.0 - p) * q * C + p * q * D;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	// Position inside the texel from its center, and toward which neighbours.
	highp vec2 pos = tc - base - vec2(0.5, 0.5);
	vec2 dir = vec2(pos.x < 0.0 ? -1.0 : 1.0, pos.y < 0.0 ? -1.0 : 1.0);

	vec4 A = texFetch(base);
	vec4 B = texFetch(base + vec2(dir.x, 0.0));
	vec4 C = texFetch(base + vec2(0.0, dir.y));
	vec4 D = texFetch(base + dir);

	float a = ddtLuma(A);
	float b = ddtLuma(B);
	float c = ddtLuma(C);
	float d = ddtLuma(D);

	float p = abs(pos.x);
	float q = abs(pos.y);
	float k = distance(pos, vec2(dir.x, 0.0));
	float l = distance(pos, vec2(0.0, dir.y));

	float wd1 = abs(a - d);
	float wd2 = abs(b - c);

	vec4 color = ddtBilinear(p, q, A, B, C, D);
	// The texel across the smoother diagonal is replaced by the one that puts it on the plane of the other three.
	if (wd1 < wd2) {
		if (k < l) {
			C = A + D - B;
		} else {
			B = A + D - C;
		}
	} else if (wd1 > wd2) {
		D = B + C - A;
	}
	vec4 ddt = ddtBilinear(p, q, A, B, C, D);
	vec4 r = clamp(mix(color, ddt, smoothstep(0.0, DDT_BIL_FALLBACK, abs(wd2 - wd1))), 0.0, 1.0);
	// Still premultiplied.
	return vec4(min(r.rgb, vec3(r.a, r.a, r.a)), r.a);
}
