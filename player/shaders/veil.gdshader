shader_type spatial;
// The rim of his sight. A ring whose inner edge closes, so nothing is drawn over the clear middle.
render_mode unshaded, cull_disabled, depth_test_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform float tunnel = 0.0;
uniform float dim = 0.0;
uniform float frost = 0.0;
uniform float dark = 0.0;
uniform float wall = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float t;

float inner() {
	float o = 1.30;
	o = mix(o, 0.32, tunnel);
	o = min(o, mix(1.30, 0.50, wall));
	o = min(o, mix(1.30, 0.16, dim));
	o = min(o, mix(1.30, 0.46, frost));
	return o;
}
void vertex() {
	t = UV.x;
	float open = mix(inner(), 0.0, step(0.004, dark));
	float a = mix(open, 2.3, t * t * 0.6 + t * 0.4), p = UV.y * TAU;
	VERTEX = vec3(sin(a) * cos(p), sin(a) * sin(p), -cos(a)) * 1.2;
	UV2 = vec2(cos(p), sin(p)) * a;
}
void fragment() {
	float ang = length(UV2 * vec2(1.0, 1.25));
	vec3 col = vec3(0.004, 0.006, 0.010);
	float o1 = mix(1.30, 0.32, tunnel);
	float al = smoothstep(o1, o1 + 0.40, ang) * smoothstep(0.0, 0.12, tunnel);
	float o4 = mix(1.30, 0.50, wall);
	al = max(al, smoothstep(o4, o4 + 0.50, ang) * smoothstep(0.0, 0.25, wall) * 0.85);
	float o2 = mix(1.30, 0.16, dim);
	al = max(al, smoothstep(o2, o2 + 0.75, ang) * smoothstep(0.0, 0.2, dim) * 0.96);
	if (frost > 0.01) {        // feathers of ice on lashes and brow
		vec4 n = texture(noise_tex, UV2 * 0.42);
		float fern = n.g * 0.65 + n.r * 0.35;
		float o3 = mix(1.35, 0.55, frost);
		float f = smoothstep(o3, o3 + 0.55, ang + (fern - 0.5) * 0.75);
		float a3 = f * (0.18 + 0.62 * smoothstep(0.35, 0.8, fern)) * (1.0 - al * 0.8);
		col = mix(col, vec3(0.075, 0.095, 0.125) * (0.5 + fern), a3 / max(a3 + al, 0.001));
		al = max(al, a3);
	}
	col *= 1.0 - dark;
	ALBEDO = col; ALPHA = max(al, dark);
}
