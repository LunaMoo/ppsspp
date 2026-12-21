// First pass of the multi-pass upscalers: takes one color for each original pixel.
//
// Some games stretch graphics made for a lower resolution to the screen, so their pixels don't line up with the PSP's.
// The pass has the size of the original graphics (see SourceResolution in the ini file), and reads the middle of each
// original pixel, as the edges are often blurry. u_setting has the image's rectangle in the texture.

#ifdef GL_ES
#ifdef GL_FRAGMENT_PRECISION_HIGH
precision highp float;
#else
precision mediump float;
#endif
precision mediump int;
#endif

uniform sampler2D sampler0;
uniform vec2 u_texelDelta;
uniform vec4 u_setting;
varying vec2 v_texcoord0;

void main() {
	// Pixels at the border can have their middle outside.
	vec2 pos = clamp(v_texcoord0, u_setting.xy + 0.5 * u_texelDelta, u_setting.zw - 0.5 * u_texelDelta);
	// Filtering is on for this pass, so go for the middle of a rendered pixel. The middle of an original one is often
	// right between two of them, and has to end up on the same side everywhere.
	pos = (floor(pos / u_texelDelta - 0.01) + 0.5) * u_texelDelta;
	gl_FragColor = vec4(texture2D(sampler0, pos).rgb, 1.0);
}
