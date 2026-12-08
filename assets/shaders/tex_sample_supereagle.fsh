// Super Eagle, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Super Eagle by Derek Liauw Kie Fa, from the DOSBox source (Copyright (C) 2002-2007 The DOSBox Team, GNU GPL),
// adapted to a shader by guest(r) in 2007, ported here from libretro's slang-shaders (with the texel above the
// center read from above it). Each texel becomes 2x2 subpixels, with diagonals blended in: smoother than 2xSaI.

bool seSame(vec4 a, vec4 b) {
	vec4 d = abs(a - b);
	return max(max(d.r, d.g), max(d.b, d.a)) < 0.002;
}

float seResult(vec4 A, vec4 B, vec4 C, vec4 D) {
	float x = 0.0;
	float y = 0.0;
	float r = 0.0;
	if (seSame(A, C)) {
		x += 1.0;
	} else if (seSame(B, C)) {
		y += 1.0;
	}
	if (seSame(A, D)) {
		x += 1.0;
	} else if (seSame(B, D)) {
		y += 1.0;
	}
	if (x <= 1.0) {
		r += 1.0;
	}
	if (y <= 1.0) {
		r -= 1.0;
	}
	return r;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	highp vec2 fp = tc - base;
#define T(x, y) texFetch(base + vec2(x, y))

	//    C1
	// C3 C4 C5 D4
	// C6 C7 C8 D5
	//    D1 D2
	vec4 C1 = T(0.0, -1.0); vec4 C2 = T(1.0, -1.0);
	vec4 C3 = T(-1.0, 0.0); vec4 C4 = T(0.0, 0.0); vec4 C5 = T(1.0, 0.0); vec4 D4 = T(2.0, 0.0);
	vec4 C6 = T(-1.0, 1.0); vec4 C7 = T(0.0, 1.0); vec4 C8 = T(1.0, 1.0); vec4 D5 = T(2.0, 1.0);
	vec4 D1 = T(0.0, 2.0); vec4 D2 = T(1.0, 2.0);
#undef T

	// p00 top left, p01 top right, p10 bottom left, p11 bottom right.
	vec4 p00, p01, p10, p11;
	if (!seSame(C4, C8)) {
		if (seSame(C7, C5)) {
			p01 = C7;
			p10 = C7;
			if (seSame(C6, C7) || seSame(C5, C2)) {
				p00 = 0.25 * (3.0 * C7 + C4);
			} else {
				p00 = 0.5 * (C4 + C5);
			}
			if (seSame(C5, D4) || seSame(C7, D1)) {
				p11 = 0.25 * (3.0 * C7 + C8);
			} else {
				p11 = 0.5 * (C7 + C8);
			}
		} else {
			p11 = 0.125 * (6.0 * C8 + C7 + C5);
			p00 = 0.125 * (6.0 * C4 + C7 + C5);
			p10 = 0.125 * (6.0 * C7 + C4 + C8);
			p01 = 0.125 * (6.0 * C5 + C4 + C8);
		}
	} else {
		if (!seSame(C7, C5)) {
			p11 = C4;
			p00 = C4;
			if (seSame(C1, C4) || seSame(C8, D5)) {
				p01 = 0.25 * (3.0 * C4 + C5);
			} else {
				p01 = 0.5 * (C4 + C5);
			}
			if (seSame(C8, D2) || seSame(C3, C4)) {
				p10 = 0.25 * (3.0 * C4 + C7);
			} else {
				p10 = 0.5 * (C7 + C8);
			}
		} else {
			float r = seResult(C5, C4, C6, D1);
			r += seResult(C5, C4, C3, C1);
			r += seResult(C5, C4, D2, D5);
			r += seResult(C5, C4, C2, D4);
			if (r > 0.0) {
				p01 = C7;
				p10 = C7;
				p00 = 0.5 * (C4 + C5);
				p11 = p00;
			} else if (r < 0.0) {
				p11 = C4;
				p00 = C4;
				p01 = 0.5 * (C4 + C5);
				p10 = p01;
			} else {
				p11 = C4;
				p00 = C4;
				p01 = C7;
				p10 = C7;
			}
		}
	}
	return (fp.x < 0.5) ? (fp.y < 0.5 ? p00 : p10) : (fp.y < 0.5 ? p01 : p11);
}
