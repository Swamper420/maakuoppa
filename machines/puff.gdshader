shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, specular_disabled;
// Smoke, steam and oil mist. Turned to the eye about the world's up axis, so it does not roll with the head.
uniform vec3 color : source_color = vec3(0.03);
uniform float density = 0.6;
uniform float streak = 0.0;            // droplets: stretched along their path
uniform sampler2D wear : repeat_enable, filter_linear_mipmap;
varying float seed;
varying vec4 tone;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	float size = length(MODEL_MATRIX[0].xyz);
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float d = max(length(to_eye), 0.05);
	to_eye /= d;
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + vec3(1e-5, 0.0, 0.0));
	vec3 y = cross(to_eye, x);
	float a = INSTANCE_CUSTOM.x;
	vec2 c = VERTEX.xy;
	c = vec2(c.x * cos(a) - c.y * sin(a), c.x * sin(a) + c.y * cos(a));
	at += (x * c.x + y * c.y) * size;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0));
	VERTEX = at;
	NORMAL = normalize(to_eye + vec3(0.0, 0.8, 0.0));
	seed = INSTANCE_CUSTOM.x;
	tone = COLOR;
	// never fill the eye
	tone.a *= smoothstep(0.25, 0.9, d);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float n = texture(wear, UV * 0.35 + seed).a;
	float m = texture(wear, UV * 0.8 - seed * 0.7 + TIME * 0.02).a;
	float body = smoothstep(1.0, 0.1, length(p) + (n - 0.5) * 0.9 + (m - 0.5) * 0.4);
	ALBEDO = color * tone.rgb;
	ROUGHNESS = 1.0;
	ALPHA = body * density * tone.a;
}
