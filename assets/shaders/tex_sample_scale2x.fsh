// Scale2x / EPX, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Eric Johnston's EPX (LucasArts, 1992), the same rules as Andrea Mazzoleni's Scale2x (AdvanceMAME, 2001).
// Written for PPSSPP from the published algorithm. Each texel becomes 2x2 subpixels: a corner takes the color of
// its two neighbours when they match each other and not the other two. The classic, very cheap (five reads).

bool s2xSame(vec4 a, vec4 b) {
	vec4 d = abs(a - b);
	return max(max(d.r, d.g), max(d.b, d.a)) < 0.002;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	highp vec2 sub = tc - base;

	//   B
	// D E F
	//   H
	vec4 E = texFetch(base);
	vec4 B = texFetch(base + vec2(0.0, -1.0));
	vec4 D = texFetch(base + vec2(-1.0, 0.0));
	vec4 F = texFetch(base + vec2(1.0, 0.0));
	vec4 H = texFetch(base + vec2(0.0, 1.0));

	if (s2xSame(B, H) || s2xSame(D, F)) {
		return E;
	}
	bool left = sub.x < 0.5;
	bool top = sub.y < 0.5;
	vec4 v = top ? B : H;
	vec4 h = left ? D : F;
	return s2xSame(v, h) ? v : E;
}
