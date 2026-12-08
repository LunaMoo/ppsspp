// SABR v3.0, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// SABR v3.0 by Joshua Street, with portions taken from Hyllian's 5xBR v3.7c, ported from libretro's
// slang-shaders. Like xBR, it finds edges at each corner of the texel from the 21 texels around it, but also
// tells 30 and 60 degree edges from 45 degree ones, and blends along them. Colors are premultiplied, and the
// luminance comparisons count alpha, so transparent texels don't fringe sprites.
//
// This program is free software; you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation; either version 2 of the License, or (at your
// option) any later version.

// Rules as 0/1 per corner (no bool vectors in HLSL).
#define SABR_ONE vec4(1.0, 1.0, 1.0, 1.0)
#define SABR_NOT(a) (SABR_ONE - (a))
#define SABR_LT(a, b) (SABR_ONE - step(b, a))
#define SABR_LE(a, b) step(a, b)
#define SABR_NE(a, b) step(vec4(0.000001, 0.000001, 0.000001, 0.000001), abs((a) - (b)))
// Luminances "equal" within 0.32.
#define SABR_EQ(a, b) SABR_LT(abs((a) - (b)), vec4(0.32, 0.32, 0.32, 0.32))

// Luminance (from GIMP), plus alpha.
vec4 sabrLum(vec4 v0, vec4 v1, vec4 v2, vec4 v3) {
	vec4 l = vec4(0.21, 0.72, 0.07, 1.0);
	return vec4(dot(l, v0), dot(l, v1), dot(l, v2), dot(l, v3));
}

vec4 sabrWd(vec4 a, vec4 b, vec4 c, vec4 d, vec4 e, vec4 f, vec4 g, vec4 h) {
	return abs(a - b) + abs(a - c) + abs(d - e) + abs(d - f) + 4.0 * abs(g - h);
}

float sabrDf(vec4 c1, vec4 c2) {
	vec4 df = abs(c1 - c2);
	return df.r + df.g + df.b + df.a;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	vec2 fp = tc - base;
#define T(x, y) texFetch(base + vec2(x, y))
	//     1  2  3
	//  5  6  7  8  9
	// 10 11 12 13 14
	// 15 16 17 18 19
	//    21 22 23
	vec4 P1 = T(-1.0, -2.0); vec4 P2 = T(0.0, -2.0); vec4 P3 = T(1.0, -2.0);
	vec4 P5 = T(-2.0, -1.0); vec4 P6 = T(-1.0, -1.0); vec4 P7 = T(0.0, -1.0); vec4 P8 = T(1.0, -1.0); vec4 P9 = T(2.0, -1.0);
	vec4 P10 = T(-2.0, 0.0); vec4 P11 = T(-1.0, 0.0); vec4 P12 = T(0.0, 0.0); vec4 P13 = T(1.0, 0.0); vec4 P14 = T(2.0, 0.0);
	vec4 P15 = T(-2.0, 1.0); vec4 P16 = T(-1.0, 1.0); vec4 P17 = T(0.0, 1.0); vec4 P18 = T(1.0, 1.0); vec4 P19 = T(2.0, 1.0);
	vec4 P21 = T(-1.0, 2.0); vec4 P22 = T(0.0, 2.0); vec4 P23 = T(1.0, 2.0);
#undef T

	// Luminances in groups of 4, one per corner.
	vec4 p7 = sabrLum(P7, P11, P17, P13);
	vec4 p8 = sabrLum(P8, P6, P16, P18);
	vec4 p11 = p7.yzwx;
	vec4 p12 = sabrLum(P12, P12, P12, P12);
	vec4 p13 = p7.wxyz;
	vec4 p14 = sabrLum(P14, P2, P10, P22);
	vec4 p16 = p8.zwxy;
	vec4 p17 = p7.zwxy;
	vec4 p18 = p8.wxyz;
	vec4 p19 = sabrLum(P19, P3, P5, P21);
	vec4 p22 = p14.wxyz;
	vec4 p23 = sabrLum(P23, P9, P1, P15);

	// Lines Ay + Bx = C at 45, 30 and 60 degrees, and how far each corner could be smoothed.
	vec4 Ai = vec4(1.0, -1.0, -1.0, 1.0);
	vec4 B45 = vec4(1.0, 1.0, -1.0, -1.0);
	vec4 C45 = vec4(1.5, 0.5, -0.5, 0.5);
	vec4 B30 = vec4(0.5, 2.0, -0.5, -2.0);
	vec4 C30 = vec4(1.0, 1.0, -0.5, 0.0);
	vec4 B60 = vec4(2.0, 0.5, -2.0, -0.5);
	vec4 C60 = vec4(2.0, 0.0, -1.0, 0.5);
	vec4 M45 = vec4(0.4, 0.4, 0.4, 0.4);
	vec4 M30 = vec4(0.2, 0.4, 0.2, 0.4);
	vec4 M60 = M30.yxwz;
	vec4 Mshift = vec4(0.2, 0.2, 0.2, 0.2);
	vec4 ma45 = smoothstep(C45 - M45, C45 + M45, Ai * fp.y + B45 * fp.x);
	vec4 ma30 = smoothstep(C30 - M30, C30 + M30, Ai * fp.y + B30 * fp.x);
	vec4 ma60 = smoothstep(C60 - M60, C60 + M60, Ai * fp.y + B60 * fp.x);
	vec4 marn = smoothstep(C45 - M45 + Mshift, C45 + M45 + Mshift, Ai * fp.y + B45 * fp.x);

	// Edge weights.
	vec4 e45 = sabrWd(p12, p8, p16, p18, p22, p14, p17, p13);
	vec4 econt = sabrWd(p17, p11, p23, p13, p7, p19, p12, p18);
	vec4 e30 = abs(p13 - p16);
	vec4 e60 = abs(p8 - p17);

	// Rules.
	vec4 r45_1 = SABR_NE(p12, p13) * SABR_NE(p12, p17);
	vec4 r45_2 = SABR_NOT(SABR_EQ(p13, p7)) * SABR_NOT(SABR_EQ(p13, p8));
	vec4 r45_3 = SABR_NOT(SABR_EQ(p17, p11)) * SABR_NOT(SABR_EQ(p17, p16));
	vec4 r45_4_1 = SABR_NOT(SABR_EQ(p13, p14)) * SABR_NOT(SABR_EQ(p13, p19));
	vec4 r45_4_2 = SABR_NOT(SABR_EQ(p17, p22)) * SABR_NOT(SABR_EQ(p17, p23));
	vec4 r45_4 = SABR_EQ(p12, p18) * max(r45_4_1, r45_4_2);
	vec4 r45_5 = max(SABR_EQ(p12, p16), SABR_EQ(p12, p8));
	vec4 r45 = r45_1 * max(max(max(r45_2, r45_3), r45_4), r45_5);
	vec4 r30 = SABR_NE(p12, p16) * SABR_NE(p11, p16);
	vec4 r60 = SABR_NE(p12, p8) * SABR_NE(p7, p8);

	// Rules with edge weights.
	vec4 edr45 = SABR_LT(e45, econt) * r45;
	vec4 edrrn = SABR_LE(e45, econt);
	vec4 edr30 = SABR_LE(2.0 * e30, e60) * r30;
	vec4 edr60 = SABR_LE(2.0 * e60, e30) * r60;

	vec4 final45 = SABR_NOT(edr30) * SABR_NOT(edr60) * edr45;
	vec4 final30 = edr45 * SABR_NOT(edr60) * edr30;
	vec4 final60 = edr45 * SABR_NOT(edr30) * edr60;
	vec4 final36 = edr60 * edr30 * edr45;
	vec4 finalrn = SABR_NOT(edr45) * edrrn;

	// The color each corner mixes with, and how much.
	vec4 px = step(abs(p12 - p17), abs(p12 - p13));
	vec4 mac = final36 * max(ma30, ma60) + final30 * ma30 + final60 * ma60 + final45 * ma45 + finalrn * marn;

	// Around the corners clockwise and counter-clockwise, keeping the result further from the texel's color.
	vec4 res1 = P12;
	res1 = mix(res1, mix(P13, P17, px.x), mac.x);
	res1 = mix(res1, mix(P7, P13, px.y), mac.y);
	res1 = mix(res1, mix(P11, P7, px.z), mac.z);
	res1 = mix(res1, mix(P17, P11, px.w), mac.w);

	vec4 res2 = P12;
	res2 = mix(res2, mix(P17, P11, px.w), mac.w);
	res2 = mix(res2, mix(P11, P7, px.z), mac.z);
	res2 = mix(res2, mix(P7, P13, px.y), mac.y);
	res2 = mix(res2, mix(P13, P17, px.x), mac.x);

	return mix(res1, res2, step(sabrDf(P12, res1), sabrDf(P12, res2)));
}
