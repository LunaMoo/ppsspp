// Scale3xSFX, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Scale3xSFX by Sp00kyFox (2015), ported from libretro's slang-shaders with its default thresholds. Scale3x with
// a tolerant color comparison (in YUV) and rules against its artifacts, and smoother 45 degree edges: the filter
// ScaleFX grew out of. Each texel becomes 3x3 subpixels. One pass over the 3x3 around the texel and the four
// texels two away, so much lighter than ScaleFX.

// Thresholds 48, 7 and 6 (of 255) for Y, U and V; alpha uses Y's.
bool sfxEq(vec4 a, vec4 b) {
	vec4 d = a - b;
	vec3 yuv = abs(vec3(0.299 * d.r + 0.587 * d.g + 0.114 * d.b,
		-0.168736 * d.r - 0.331264 * d.g + 0.5 * d.b,
		0.5 * d.r - 0.418688 * d.g - 0.081312 * d.b));
	return yuv.x <= 48.0 / 255.0 && yuv.y <= 7.0 / 255.0 && yuv.z <= 6.0 / 255.0 && abs(d.a) <= 48.0 / 255.0;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	highp vec2 fp = floor(3.0 * (tc - base));
#define T(x, y) texFetch(base + vec2(x, y))
	//     J
	//   A B C       E0 E1 E2
	// K D E F L     E3 E4 E5
	//   G H I       E6 E7 E8
	//     M
	vec4 A = T(-1.0, -1.0); vec4 B = T(0.0, -1.0); vec4 C = T(1.0, -1.0);
	vec4 D = T(-1.0, 0.0); vec4 E = T(0.0, 0.0); vec4 F = T(1.0, 0.0);
	vec4 G = T(-1.0, 1.0); vec4 H = T(0.0, 1.0); vec4 I = T(1.0, 1.0);
	vec4 J = T(0.0, -2.0); vec4 K = T(-2.0, 0.0); vec4 L = T(2.0, 0.0); vec4 M = T(0.0, 2.0);
#undef T

	bool AE = sfxEq(A, E), AJ = sfxEq(A, J), AK = sfxEq(A, K), BD = sfxEq(B, D), BF = sfxEq(B, F), CE = sfxEq(C, E);
	bool CJ = sfxEq(C, J), CL = sfxEq(C, L), DH = sfxEq(D, H), EG = sfxEq(E, G), EI = sfxEq(E, I), FH = sfxEq(F, H);
	bool GK = sfxEq(G, K), GM = sfxEq(G, M), IL = sfxEq(I, L), IM = sfxEq(I, M);

	// parent condition
	bool par0 = !(BF || DH);
	bool par1 = !(BD || FH);
	// diagonal condition
	bool dia0 = AE || EI;
	bool dia1 = CE || EG;
	// artifact prevention
	bool art0 = BD && par0 && (!AE || dia1 || AJ || AK);
	bool art2 = BF && par1 && (!CE || dia0 || CJ || CL);
	bool art6 = DH && par1 && (!EG || dia0 || GK || GM);
	bool art8 = FH && par0 && (!EI || dia1 || IL || IM);

	if (fp.y == 0.0) {
		if (fp.x == 0.0) {
			return art0 || BD && (CE && !CJ && !AE || EG && !AE && !GK) ? 0.5 * (B + D) : E;
		}
		if (fp.x == 1.0) {
			return art0 && !CE || art2 && !AE ? B : E;
		}
		return art2 || BF && (AE && !AJ && !CE || EI && !CE && !IL) ? 0.5 * (B + F) : E;
	}
	if (fp.y == 1.0) {
		if (fp.x == 0.0) {
			return art0 && !EG || art6 && !AE ? D : E;
		}
		if (fp.x == 1.0) {
			return E;
		}
		return art8 && !CE || art2 && !EI ? F : E;
	}
	if (fp.x == 0.0) {
		return art6 || DH && (AE && !AK && !EG || EI && !EG && !IM) ? 0.5 * (H + D) : E;
	}
	if (fp.x == 1.0) {
		return art8 && !EG || art6 && !EI ? H : E;
	}
	return art8 || FH && (CE && !CL && !EI || EG && !EI && !GM) ? 0.5 * (H + F) : E;
}
