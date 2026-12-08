// Catmull-Rom bicubic, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// The Catmull-Rom spline over the 4x4 texels around uv (the weights as in MJP's version, MIT license, which
// Hyllian ported to libretro's slang-shaders). Sharper than bilinear with no blocks; for 3D textures, photos and
// painted art rather than pixel art. Slight halos at hard edges, as with any sharp interpolation.

vec4 crRow(highp vec2 t, vec4 w) {
	return texFetch(t + vec2(-1.0, 0.0)) * w.x + texFetch(t) * w.y + texFetch(t + vec2(1.0, 0.0)) * w.z + texFetch(t + vec2(2.0, 0.0)) * w.w;
}

vec4 sampleTexture(highp vec2 uv) {
	// Texel centers on integers: base and base + 1 are the texels around uv.
	highp vec2 tc = uv * texSize - vec2(0.5, 0.5);
	highp vec2 base = floor(tc);
	vec2 f = tc - base;

	vec2 w0 = f * (-0.5 + f * (1.0 - 0.5 * f));
	vec2 w1 = 1.0 + f * f * (-2.5 + 1.5 * f);
	vec2 w2 = f * (0.5 + f * (2.0 - 1.5 * f));
	vec2 w3 = f * f * (-0.5 + 0.5 * f);
	vec4 wx = vec4(w0.x, w1.x, w2.x, w3.x);

	vec4 c = crRow(base + vec2(0.0, -1.0), wx) * w0.y + crRow(base, wx) * w1.y +
		crRow(base + vec2(0.0, 1.0), wx) * w2.y + crRow(base + vec2(0.0, 2.0), wx) * w3.y;
	// The overshoot can leave the range, or give more color than alpha.
	c = clamp(c, 0.0, 1.0);
	return vec4(min(c.rgb, vec3(c.a, c.a, c.a)), c.a);
}
