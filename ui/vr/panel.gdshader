shader_type spatial;
// The menu panel and the other cards. The source holds premultiplied sRGB; four rotated samples keep type crisp when the card is
// smaller on the lenses than in the texture. The card is depth-tested as if it stood at `reach` of its distance, so that hands
// pass in front of it but a branch behind them never covers the text.
render_mode unshaded, blend_premul_alpha, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never;
uniform sampler2D tex : filter_linear, repeat_disable;
uniform float gain = 0.6;        // paper lands at 0.39 linear: snow in moonlight, not a lamp (docs, Light levels)
uniform float fade = 1.0;
uniform float reach = 0.55;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void vertex() {
	vec4 c = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	c.z = min(c.z / reach, c.w * 0.999);
	POSITION = c;
}

void fragment() {
	vec2 dx = dFdx(UV);
	vec2 dy = dFdy(UV);
	vec4 c = texture(tex, UV + dx * 0.125 + dy * 0.375);
	c += texture(tex, UV - dx * 0.125 - dy * 0.375);
	c += texture(tex, UV + dx * 0.375 - dy * 0.125);
	c += texture(tex, UV - dx * 0.375 + dy * 0.125);
	c *= 0.25;
	ALBEDO = to_linear(clamp(c.rgb / max(c.a, 0.001), 0.0, 1.0)) * gain * c.a * fade;
	ALPHA = c.a * fade;
}
