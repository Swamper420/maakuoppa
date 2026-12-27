shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A collimated scale: marks stand at the angles the bolt drops for 10, 20, 30 and 40 m, wherever the eye is.
uniform vec4 drops = vec4(0.02, 0.05, 0.075, 0.105);
uniform float light = 1.0;
uniform vec3 ink : source_color = vec3(0.85, 0.12, 0.04);
varying mat3 to_model;

void vertex() {
	to_model = transpose(mat3(normalize(MODEL_MATRIX[0].xyz), normalize(MODEL_MATRIX[1].xyz), normalize(MODEL_MATRIX[2].xyz)));
}

float line(float d, float w) {
	float f = max(fwidth(d), 1e-5);
	return 1.0 - smoothstep(w, w + f * 1.3, abs(d));
}

void fragment() {
	vec3 ray = to_model * mat3(INV_VIEW_MATRIX) * -VIEW;
	vec2 a = ray.xy / max(-ray.z, 0.01);
	float w = 0.00055;
	float m = 0.0;
	for (int i = 0; i < 4; i++) {
		float half_width = 0.020 - 0.0038 * float(i);
		float inside = 1.0 - smoothstep(half_width, half_width + 0.0006, abs(a.x));
		float gap = i == 1 ? smoothstep(0.0022, 0.0028, abs(a.x)) : 1.0;
		m = max(m, line(a.y + tan(drops[i]), w) * inside * gap);
	}
	float dot_r = length(vec2(a.x, a.y + tan(drops.y)));
	m = max(m, 1.0 - smoothstep(0.0009, 0.0009 + fwidth(dot_r) * 1.3, dot_r));
	float post = step(tan(drops.x), -a.y) * step(-a.y, tan(drops.w));
	m = max(m, line(a.x, w * 0.6) * post * 0.45);
	float rim = 1.0 - smoothstep(0.85, 1.0, length(UV));
	ALBEDO = (ink * m * 0.55 * light + vec3(0.0015, 0.0012, 0.002)) * rim;
}
