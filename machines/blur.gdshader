shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Rotor discs. A turning blade is a thin grey veil with a few darker sectors that beat with the frame rate of the eye.
instance uniform float turn = 1.0;     // 0 stopped (the real blades are visible) .. 1 full speed

void fragment() {
	float r = length(UV);
	float a = atan(UV.y, UV.x);
	float blade = pow(0.5 + 0.5 * sin(a * 2.0 + TIME * 37.0), 6.0) * 0.5 + pow(0.5 + 0.5 * sin(a * 2.0 - TIME * 23.0), 10.0) * 0.35;
	float ring = smoothstep(0.12, 0.3, r) * (1.0 - smoothstep(0.96, 1.0, r)) * (0.55 + 0.45 * r);
	ALBEDO = vec3(0.10, 0.105, 0.11);
	ROUGHNESS = 0.5;
	ALPHA = ring * (0.16 + 0.22 * blade) * turn;
}
