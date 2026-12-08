// Eagle, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Dirk Stevens' Eagle (1997), written for PPSSPP from the published algorithm. Each texel becomes 2x2 subpixels:
// a corner takes the color of the three texels around it when all three match. Bolder than Scale2x (it also
// rounds the outside of corners), and just as cheap.

bool eagleSame(vec4 a, vec4 b) {
	vec4 d = abs(a - b);
	return max(max(d.r, d.g), max(d.b, d.a)) < 0.002;
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize;
	highp vec2 base = floor(tc);
	highp vec2 sub = tc - base;
	// Toward the corner of the texel uv is in.
	vec2 dir = vec2(sub.x < 0.5 ? -1.0 : 1.0, sub.y < 0.5 ? -1.0 : 1.0);

	vec4 E = texFetch(base);
	vec4 h = texFetch(base + vec2(dir.x, 0.0));
	vec4 v = texFetch(base + vec2(0.0, dir.y));
	vec4 c = texFetch(base + dir);
	return (eagleSame(h, v) && eagleSame(h, c)) ? h : E;
}
