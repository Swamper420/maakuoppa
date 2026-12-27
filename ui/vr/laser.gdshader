shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, fog_disabled, depth_draw_never, depth_test_disabled;
void fragment() {
	// UV.y runs from the hand (0) to the panel (1), UV.x across the ribbon. A plain pale thread, no glow.
	ALBEDO = vec3(0.60, 0.58, 0.52);
	ALPHA = smoothstep(0.0, 0.25, UV.y) * 0.55;
}
