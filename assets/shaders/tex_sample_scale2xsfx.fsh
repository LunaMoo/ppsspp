// Scale2xSFX, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Scale2xSFX by Sp00kyFox (2015), ported from libretro's slang-shaders with its default thresholds. Scale2x (EPX)
// with a tolerant color comparison (in YUV) and rules against its artifacts. Each texel becomes 2x2 subpixels.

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
	highp vec2 fp = floor(2.0 * (tc - base));
#define T(x, y) texFetch(base + vec2(x, y))
	//     J
	//   A B C       E0 E1
	// K D E F L     E2 E3
	//   G H I
	//     M
	vec4 A = T(-1.0, -1.0); vec4 B = T(0.0, -1.0); vec4 C = T(1.0, -1.0);
	vec4 D = T(-1.0, 0.0); vec4 E = T(0.0, 0.0); vec4 F = T(1.0, 0.0);
	vec4 G = T(-1.0, 1.0); vec4 H = T(0.0, 1.0); vec4 I = T(1.0, 1.0);
	vec4 J = T(0.0, -2.0); vec4 K = T(-2.0, 0.0); vec4 L = T(2.0, 0.0); vec4 M = T(0.0, 2.0);
#undef T

	// parent condition
	bool par0 = !sfxEq(B, F) && !sfxEq(D, H);
	bool par1 = !sfxEq(B, D) && !sfxEq(F, H);
	bool AE = sfxEq(A, E), CE = sfxEq(C, E), EG = sfxEq(E, G), EI = sfxEq(E, I);
	// artifact prevention
	bool art0 = CE || EG;
	bool art1 = AE || EI;

	if (fp.y == 0.0) {
		if (fp.x == 0.0) {
			return sfxEq(B, D) && par0 && (!AE || art0 || sfxEq(A, J) || sfxEq(A, K)) ? 0.5 * (B + D) : E;
		}
		return sfxEq(B, F) && par1 && (!CE || art1 || sfxEq(C, J) || sfxEq(C, L)) ? 0.5 * (B + F) : E;
	}
	if (fp.x == 0.0) {
		return sfxEq(D, H) && par1 && (!EG || art1 || sfxEq(G, K) || sfxEq(G, M)) ? 0.5 * (H + D) : E;
	}
	return sfxEq(F, H) && par0 && (!EI || art0 || sfxEq(I, L) || sfxEq(I, M)) ? 0.5 * (H + F) : E;
}
