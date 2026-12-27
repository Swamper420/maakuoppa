shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// A lamp seen in cold air: a quad turned to the eye that never gets smaller than a pixel or two, so the pair of
// optics can be told apart at a distance. Upright in the world, it does not roll with the head.

uniform vec3 tint : source_color = vec3(1.0, 0.06, 0.02);
uniform float radius = 0.05;
uniform float least = 0.0019;       // half size as an angle
uniform float reach = 90.0;         // metres after which cold air has swallowed most of it
uniform vec3 facing = vec3(0.0, 0.0, -1.0);
instance uniform float glow = 1.0;

varying float power;

void vertex() {
	vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float d = max(length(to_eye), 0.05);
	to_eye /= d;
	vec3 dir = normalize(mat3(MODEL_MATRIX) * facing);
	float front = smoothstep(-0.05, 0.75, dot(dir, to_eye));
	vec3 x = normalize(cross(vec3(0.0, 1.0, 0.0), to_eye) + vec3(1e-5, 0.0, 0.0));
	vec3 y = cross(to_eye, x);
	float size = max(radius * (0.6 + 0.4 * front), least * d);
	vec2 c = UV;
	at += to_eye * 0.02 + (x * c.x + y * c.y) * size;
	POSITION = PROJECTION_MATRIX * (VIEW_MATRIX * vec4(at, 1.0));
	power = glow * front * mix(0.30, 1.0, smoothstep(4.0, 30.0, d)) * exp(-d / reach);
}

void fragment() {
	float r = length(UV);
	float core = exp(-r * r * 14.0);
	float halo = pow(max(1.0 - r, 0.0), 3.0) * 0.18;
	ALBEDO = tint * (core + halo) * power + vec3(core * core * core) * power * 0.25;
}
