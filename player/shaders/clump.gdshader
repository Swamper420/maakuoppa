shader_type spatial;
// Thrown snow: lumps and powder, lit like the snow they came from.
render_mode cull_disabled, depth_draw_never, diffuse_lambert_wrap, specular_disabled, shadows_disabled;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float seed;
void vertex() {
	vec3 c = MODEL_MATRIX[3].xyz;
	vec3 f = normalize(CAMERA_POSITION_WORLD - c);
	vec3 r = normalize(cross(vec3(0.0, 1.0, 0.0), f)), u = cross(f, r);
	float sc = length(MODEL_MATRIX[0].xyz), a = INSTANCE_CUSTOM.x;
	vec2 p = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * sc;
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(c + r * p.x + u * p.y, 1.0);
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz + (VIEW_MATRIX * vec4(f, 0.0)).xyz * 0.5);
	seed = a;
}
void fragment() {
	vec2 d = UV - 0.5; float n = texture(noise_tex, UV * 0.22 + seed).r;
	float r = length(d) + (n - 0.5) * 0.35;
	ALPHA = (1.0 - smoothstep(0.28, 0.44, r)) * 0.95;
	ALBEDO = vec3(0.80, 0.84, 0.90) * (0.75 + 0.35 * (0.5 - d.y));
}
