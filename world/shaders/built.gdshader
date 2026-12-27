shader_type spatial;
// Everything people and machines put up, see kit.gd. COLOR: tint in linear light, a: how much sky reaches it.
// UV in tiles, UV2: layer of the surface arrays, how readily snow settles on it 0..1.
render_mode specular_schlick_ggx;
#include "res://atmosphere/lidar.gdshaderinc"

uniform sampler2DArray surface_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_detail : filter_linear_mipmap, repeat_enable;

uniform float lift = 1.;         // brighter than a tint can say, for bare new wood

varying vec3 world;
varying vec3 facing;
varying flat vec2 kind;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	facing = normalize(mat3(MODEL_MATRIX) * NORMAL);
	kind = UV2;
}

void fragment() {
	vec3 n = normalize(facing);
	float layer = floor(kind.x + .5);
	vec3 color = texture(surface_color, vec3(UV, layer)).rgb;
	vec3 detail = texture(surface_detail, vec3(UV, layer)).rgb;
	// Frame of the texture from the picture itself, so the meshes carry no tangents.
	vec3 dx = dFdx(world), dy = dFdy(world);
	vec2 ux = dFdx(UV), uy = dFdy(UV);
	vec3 a = cross(dy, n), b = cross(n, dx);
	vec3 t = a * ux.x + b * uy.x, s = a * ux.y + b * uy.y;
	float big = inversesqrt(max(max(dot(t, t), dot(s, s)), 1e-12));
	vec2 slope = (detail.xy * 2. - 1.) * (layer == 6. ? .35 : 1.);
	vec3 bent = normalize(n + (t * slope.x - s * slope.y) * big * .8);
	float grain = texture(surface_detail, vec3(world.xz * .8 + world.y * .3, 6.)).z;
	float lumps = sin(world.x * 7.1 + sin(world.z * 5.) * 1.3) * sin(world.z * 6.3 + world.y * 4.);
	float need = mix(1.02, .50, min(kind.y * 1.25, 1.));
	float snow = smoothstep(need, need + .18, mix(n.y, bent.y, .3) + lumps * .08 + (grain - .5) * .25) * step(.01, kind.y);
	// Rime on the weather side and in the grain.
	float rime = kind.y * smoothstep(.55, .95, grain * .5 + detail.z * .35 + max(-n.x, 0.) * .25) * .22;
	if (layer == 6.) snow = 1.;
	vec3 out_ = normalize(mix(bent, normalize(mix(n, bent, .25)), snow));
	ALBEDO = mix(mix(color * COLOR.rgb * lift, vec3(.55, .57, .60), rime), vec3(.83, .84, .85), snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(out_, 0.)).xyz);
	ROUGHNESS = layer == 0. ? mix(.55, 1., snow) : 1.;
	SPECULAR = layer == 0. ? .4 * (1. - snow) : 0.;
	AO = COLOR.a * (.60 + .40 * clamp(out_.y * .6 + .5, 0., 1.));
	AO_LIGHT_AFFECT = .15;
	EMISSION = lidar_glow(world, n);
}
