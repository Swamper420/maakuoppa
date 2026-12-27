shader_type spatial;
render_mode cull_back;
// Hatch, slit frame and what else of the dugout is seen from outside. Lit by the scene; COLOR.a is baked occlusion.
#include "surfaces.gdshaderinc"
#include "res://atmosphere/lidar.gdshaderinc"
varying flat float layer;
varying float rime;
varying float lamp;         // what of the lamp in the room reaches it: the underside of the hatch
varying vec3 world;
varying vec3 world_normal;

void vertex() {
	layer = UV2.x;
	rime = CUSTOM0.w;
	lamp = CUSTOM0.x;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 c = texture(surface_color, vec3(UV, layer)).rgb * COLOR.rgb;
	vec3 d = texture(surface_detail, vec3(UV, layer)).rgb;
	vec3 n = normalize(world_normal);
	float white = smoothstep(1.0 - rime, 1.3 - rime * 0.8, n.y * 0.55 + dot(c, vec3(0.5)) + d.x * 0.4);
	c = mix(c, vec3(0.62, 0.66, 0.71), white * 0.9);
	ALBEDO = c;
	NORMAL_MAP = vec3(d.xy, 1.0);
	ROUGHNESS = mix(d.z, 0.85, white);
	SPECULAR = 0.3;
	AO = COLOR.a;
	AO_LIGHT_AFFECT = 0.8;
	EMISSION = lidar_glow(world, n) + c * vec3(1.0, 0.72, 0.42) * lamp;
}
