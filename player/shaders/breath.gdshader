shader_type spatial;
// Vapour. Faces the camera's position, never rolls with the head.
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float thick = 0.6;      // the colder the air, the more there is to see
varying float seed;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 f = normalize(CAMERA_POSITION_WORLD - c);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f)), u = cross(f, r);
	float sc = length(MODEL_MATRIX[0].xyz), a = INSTANCE_CUSTOM.x;
	vec2 p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * sc;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(c + r * p.x + u * p.y, 1.0);
	seed = a;
	// nothing right in front of the eyes
	COLOR.a *= smoothstep(0.10, 0.45, distance(CAMERA_POSITION_WORLD, c));
}
void fragment() {
	vec2 d = UV - 0.5; float r = 1.0 - smoothstep(0.05, 0.5, length(d));
	float n = texture(noise_tex, UV * 0.35 + seed).r;
	float a = COLOR.a * r * r * smoothstep(0.15, 0.85, n * 0.9 + r * 0.35) * 0.16 * thick;
	ALBEDO = vec3(0.20, 0.25, 0.33); ALPHA = a;
}
