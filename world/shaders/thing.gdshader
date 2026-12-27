shader_type spatial;
// Scanned boulders, stumps and fallen trunks, with the snow that settled on them. COLOR.r picks the layer of the arrays.
// INSTANCE_CUSTOM: thickness of the snow in metres, hue, seed, spare.
render_mode specular_disabled;
#include "res://atmosphere/lidar.gdshaderinc"

uniform sampler2DArray thing_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray thing_detail : filter_linear_mipmap, repeat_enable;
uniform sampler2DArray surface_detail : filter_linear_mipmap, repeat_enable;

varying vec3 world;
varying vec3 facing;
varying flat vec4 thing;
varying flat float layer;
varying float cap;

void vertex() {
	mat3 turn = mat3(MODEL_MATRIX);
	vec3 size = vec3(dot(turn[0], turn[0]), dot(turn[1], turn[1]), dot(turn[2], turn[2]));
	facing = normalize(turn * (NORMAL / size));
	world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	cap = smoothstep(.25, .75, facing.y);
	// Snow rounds itself: it stands highest over the middle of the thing.
	float lump = .75 + .25 * sin(world.x * 2.3 + world.z * 1.7);
	world.y += cap * INSTANCE_CUSTOM.x * lump;
	VERTEX.y += cap * INSTANCE_CUSTOM.x * lump / sqrt(size.y);
	thing = INSTANCE_CUSTOM;
	layer = floor(COLOR.r * 8. + .5);
}

void fragment() {
	vec3 n = normalize(facing);
	// Coarse meshes share normals between top and sides. The face itself knows how steep it is.
	vec3 face = normalize(cross(dFdy(world), dFdx(world)));
	face *= sign(dot(face, n));
	vec3 color = texture(thing_color, vec3(UV, layer)).rgb;
	vec3 detail = texture(thing_detail, vec3(UV, layer)).rgb;
	vec3 slope = normalize((INV_VIEW_MATRIX * vec4(TANGENT * (detail.x * 2. - 1.) + BINORMAL * (detail.y * 2. - 1.) + NORMAL * .7, 0.)).xyz);
	float grain = texture(surface_detail, vec3(world.xz * .8, 6.)).z;
	float lumps = sin(world.x * 7.1 + sin(world.z * 5.) * 1.3) * sin(world.z * 6.3 + world.y * 4.);
	float snow = smoothstep(.42, .60, mix(face.y, slope.y, .35) + lumps * .06 + (grain - .5) * .2) * step(.001, thing.x);
	vec3 out_ = mix(normalize(n + (slope - n) * .8), normalize(mix(n, face, .4)), snow);
	ALBEDO = mix(color * mix(.75, 1.05, thing.y), vec3(.83, .84, .85), snow);
	NORMAL = normalize((VIEW_MATRIX * vec4(out_, 0.)).xyz);
	ROUGHNESS = 1.;
	AO = .45 + .55 * clamp(mix(n.y, out_.y, .5), 0., 1.);
	AO_LIGHT_AFFECT = .2;
	EMISSION = lidar_glow(world, n);
}
