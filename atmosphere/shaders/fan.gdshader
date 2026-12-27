shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// One sheet of a lidar fan. The mesh is a unit strip bent into a sector here. INSTANCE_CUSTOM: height rad, half angle, range, strength
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D crystal_tex : filter_nearest, repeat_enable, hint_default_black;
uniform float air = 0.05;
uniform float t = 0.0;
uniform vec3 drift = vec3(0.0);
varying vec3 at;
varying vec4 v;                         // reach 0..1, side -1..1, strength, metres
varying flat vec3 plane;

void vertex() {
	float az = VERTEX.x * INSTANCE_CUSTOM.y, el = INSTANCE_CUSTOM.x, r = VERTEX.z * VERTEX.z * INSTANCE_CUSTOM.z;
	vec3 p = vec3(sin(az) * cos(el), sin(el), -cos(az) * cos(el)) * r;
	v = vec4(VERTEX.z * VERTEX.z, VERTEX.x, INSTANCE_CUSTOM.w, r);
	VERTEX = p;
	at = (MODEL_MATRIX * vec4(p, 1.0)).xyz;
	plane = normalize((MODEL_MATRIX * vec4(0.0, cos(el), sin(el), 0.0)).xyz);
}

void fragment() {
	vec3 w = at + drift;
	float n = textureLod(noise_tex, w.xz * 0.31 + w.y * 0.2, 0.0).b * 0.6 + textureLod(noise_tex, w.xz * 0.9 - w.y * 0.4, 0.0).b * 0.4;
	float dist = length(VERTEX);
	// snow crystals flashing as they fall through the sheet
	vec2 g = w.xz / 0.035;
	vec4 c = texelFetch(crystal_tex, ivec2(floor(g)) & ivec2(255), 0);
	float s = step(0.965, c.a) * (1.0 - smoothstep(0.10, 0.32, length(fract(g) - 0.5))) * step(0.6, fract(c.b * 7.0 + t * (1.5 + c.r * 3.0))) * (1.0 - smoothstep(2.5, 9.0, dist));
	float thin = min(0.05 / max(abs(dot(VIEW, normalize((VIEW_MATRIX * vec4(plane, 0.0)).xyz))), 0.01), 1.0);     // brighter seen edge on
	float e = (1.0 - v.x) * (1.0 - smoothstep(0.85, 1.0, abs(v.y))) * smoothstep(0.0, 0.25, v.w) * v.z * smoothstep(0.1, 0.5, dist);
	ALBEDO = vec3(2.0, 0.20, 0.10);
	ALPHA = clamp(e * (thin * (0.15 + 1.6 * n * n * n) * air * 0.55 + s * 0.7) / (1.0 + v.w * 0.12) * 1.5, 0.0, 1.0);
}
