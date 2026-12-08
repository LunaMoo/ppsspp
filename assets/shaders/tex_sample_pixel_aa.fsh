// Pixel AA, as a texture sampling shader (Type=Sampling, see defaultshaders.ini).
//
// Pixel AA by fishku (Copyright (C) 2023-2025, public domain, CC0), ported from libretro's slang-shaders with its
// default sharpening (1.5), gamma-correct blending and no subpixel AA. Texels stay square and sharp, and only the
// boundary between two of them is anti-aliased, over about one screen pixel: like sharp bilinear, with a steeper
// ramp and blending in linear light, so edges don't look darker. No shimmer at odd scales.

// Like smoothstep, with a given slope at the middle.
vec2 pixelAASlopestep(vec2 edge0, vec2 edge1, vec2 x, float slope) {
	x = clamp((x - edge0) / (edge1 - edge0), 0.0, 1.0);
	vec2 s = sign(x - vec2(0.5, 0.5));
	vec2 o = (vec2(1.0, 1.0) + s) * 0.5;
	return o - 0.5 * s * pow(2.0 * (o - s * x), vec2(slope, slope));
}

vec4 pixelAALinear(vec4 c) {
	return vec4(pow(c.rgb, vec3(2.2, 2.2, 2.2)), c.a);
}

vec4 sampleTexture(highp vec2 uv) {
	highp vec2 tc = uv * texSize - vec2(0.5, 0.5);
	highp vec2 period = floor(tc);
	vec2 phase = tc - period;
	// The ramp is one screen pixel wide, around the boundary at phase 0.5.
	vec2 texelsPerPixel = vec2(1.0, 1.0) / max(texScale, vec2(1.0, 1.0));
	vec2 lb = vec2(0.5, 0.5) - 0.5 * texelsPerPixel;
	vec2 ub = vec2(0.5, 0.5) + 0.5 * texelsPerPixel;
	vec2 offset = pixelAASlopestep(lb, ub, phase, 1.5);

	vec4 top = mix(pixelAALinear(texFetch(period)), pixelAALinear(texFetch(period + vec2(1.0, 0.0))), offset.x);
	vec4 bottom = mix(pixelAALinear(texFetch(period + vec2(0.0, 1.0))), pixelAALinear(texFetch(period + vec2(1.0, 1.0))), offset.x);
	vec4 c = mix(top, bottom, offset.y);
	return vec4(pow(c.rgb, vec3(1.0 / 2.2, 1.0 / 2.2, 1.0 / 2.2)), c.a);
}
