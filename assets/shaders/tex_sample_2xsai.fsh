// 2xSaI, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// 2xSaI by Derek Liauw Kie Fa, from the DOSBox source (Copyright (C) 2002-2007 The DOSBox Team, GNU GPL),
// adapted to a shader by guest(r) in 2007, ported here from libretro's slang-shaders. Each texel becomes 2x2
// subpixels; edges get blended with their neighbours, so it's softer than Scale2x and Eagle.

bool saiSame(vec4 a, vec4 b) {
	vec4 d = abs(a - b);
	return max(max(d.r, d.g), max(d.b, d.a)) < 0.002;
}

float saiResult(vec4 A, vec4 B, vec4 C, vec4 D) {
	return (saiSame(A, C) && saiSame(A, D) ? 0.0 : 1.0) - (saiSame(B, C) && saiSame(B, D) ? 0.0 : 1.0);
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	highp vec2 fp = tc - base;
	// The rules give the bottom left subpixel (p10) and the bottom right one (p11). For the top right one, the
	// neighbourhood is transposed.
	bool flip = fp.x >= 0.5 && fp.y < 0.5;
#define T(x, y) texFetch(base + (flip ? vec2(y, x) : vec2(x, y)))

	// C0 C1 C2
	// C3 C4 C5 D4
	// C6 C7 C8 D5
	// D0 D1 D2
	vec4 C0 = T(-1.0, -1.0); vec4 C1 = T(0.0, -1.0); vec4 C2 = T(1.0, -1.0);
	vec4 C3 = T(-1.0, 0.0); vec4 C4 = T(0.0, 0.0); vec4 C5 = T(1.0, 0.0); vec4 D4 = T(2.0, 0.0);
	vec4 C6 = T(-1.0, 1.0); vec4 C7 = T(0.0, 1.0); vec4 C8 = T(1.0, 1.0); vec4 D5 = T(2.0, 1.0);
	vec4 D0 = T(-1.0, 2.0); vec4 D1 = T(0.0, 2.0); vec4 D2 = T(1.0, 2.0);
#undef T

	vec4 p10, p11;
	if (saiSame(C4, C8)) {
		if (!saiSame(C5, C7)) {
			if ((saiSame(C4, C3) && saiSame(C7, D2)) || (saiSame(C4, C5) && saiSame(C4, C6) && !saiSame(C3, C7) && saiSame(C7, D0))) {
				p10 = C4;
			} else {
				p10 = 0.5 * (C4 + C7);
			}
			p11 = C4;
		} else {
			if (saiSame(C4, C5)) {
				p10 = C4;
				p11 = C4;
			} else {
				float r = saiResult(C4, C5, C3, C1);
				r -= saiResult(C5, C4, D4, C2);
				r -= saiResult(C5, C4, C6, D1);
				r += saiResult(C4, C5, D5, D2);
				if (r > 0.0) {
					p11 = C4;
				} else if (r < 0.0) {
					p11 = C5;
				} else {
					p11 = 0.25 * (C4 + C5 + C7 + C8);
				}
				p10 = 0.5 * (C4 + C7);
			}
		}
	} else if (saiSame(C5, C7)) {
		if ((saiSame(C7, C6) && saiSame(C4, C2)) || (saiSame(C7, C3) && saiSame(C7, C8) && !saiSame(C4, C6) && saiSame(C4, C0))) {
			p10 = C7;
		} else {
			p10 = 0.5 * (C4 + C7);
		}
		p11 = C5;
	} else {
		p11 = 0.25 * (C4 + C5 + C7 + C8);
		if (saiSame(C4, C5) && saiSame(C4, C6) && !saiSame(C3, C7) && saiSame(C7, D0)) {
			p10 = C4;
		} else if (saiSame(C7, C3) && saiSame(C7, C8) && !saiSame(C4, C6) && saiSame(C4, C0)) {
			p10 = C7;
		} else {
			p10 = 0.5 * (C4 + C7);
		}
	}

	if (fp.x >= 0.5 && fp.y >= 0.5) {
		return p11;
	}
	if (fp.x < 0.5 && fp.y < 0.5) {
		return C4;
	}
	return p10;
}
