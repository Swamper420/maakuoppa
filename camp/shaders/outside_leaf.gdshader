shader_type spatial;
render_mode cull_disabled, specular_disabled;
// The dead juniper before the slit and the spruce boughs over the hatch. COLOR.a: how far it is from its root, for the wind.
#include "res://atmosphere/lidar.gdshaderinc"
uniform sampler2D branch : source_color, filter_linear_mipmap, repeat_disable;
global uniform vec4 atmo_wind;
varying vec3 world;
varying vec3 world_normal;
varying float rime;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float sway = sin(TIME * 2.3 + world.x * 3.1 + world.z * 2.7) * 0.6 + sin(TIME * 5.9 + world.x * 7.0) * 0.4;
	vec3 push = vec3(atmo_wind.x, 0.0, atmo_wind.y) * (sway * 0.006 + 0.004) * min(atmo_wind.z, 12.0) * COLOR.a;
	VERTEX += (inverse(MODEL_MATRIX) * vec4(push, 0.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	rime = CUSTOM0.w;
}

void fragment() {
	vec4 t = texture(branch, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.40;
	vec3 n = normalize(world_normal);
	vec3 c = t.rgb * COLOR.rgb;
	ALBEDO = mix(c, vec3(0.62, 0.66, 0.71), rime * smoothstep(-0.2, 0.7, abs(n.y)) * smoothstep(0.01, 0.12, t.g));
	ROUGHNESS = 1.0;
	EMISSION = lidar_glow(world, n);
}
