shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, depth_test_disabled;
uniform float press = 0.0;
void fragment() {
	float r = length(UV * 2.0 - 1.0);
	float aa = fwidth(r) * 1.2;
	float disc = 1.0 - smoothstep(0.95 - aa, 0.95, r);
	float core = 1.0 - smoothstep(0.60 - aa, 0.60, r + press * 0.2);
	ALBEDO = mix(vec3(0.62, 0.60, 0.54), vec3(0.26, 0.02, 0.013), core);
	ALPHA = disc;
}
