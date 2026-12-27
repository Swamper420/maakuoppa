shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled;
// Steel sparks: streaks along their own ballistic path. COLOR = direction (xy, z up along the normal), a = speed. UV = side, along.
uniform float t = 0.0;
uniform float strength = 1.0;
varying float heat;

void vertex() {
	vec3 d = COLOR.rgb * 2.0 - 1.0;
	float v = 2.0 + 9.0 * COLOR.a;
	float life = 0.10 + 0.32 * fract(COLOR.a * 7.3 + COLOR.r * 3.1);
	mat3 m = mat3(MODEL_MATRIX);
	float now = max(t - (1.0 - UV.y) * 0.018, 0.0);
	vec3 fall = transpose(m) * vec3(0.0, -4.9, 0.0) * now * now;
	vec3 p = d * v * now * (1.0 - now) + fall;
	vec3 world = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	vec3 along = normalize(m * d + vec3(0.0, -0.4, 0.0) * now);
	vec3 side = normalize(cross(along, normalize(CAMERA_POSITION_WORLD - world)));
	world += side * UV.x * 0.0011;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(world, 1.0)).xyz;
	heat = clamp(1.0 - t / life, 0.0, 1.0) * strength;
}

void fragment() {
	ALBEDO = mix(vec3(1.0, 0.28, 0.05), vec3(1.0, 0.82, 0.55), heat) * heat * heat * 2.2;
}
