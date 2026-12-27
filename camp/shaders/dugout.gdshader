shader_type spatial;
render_mode ambient_light_disabled, specular_schlick_ggx, cull_back;
// Inside the maakuoppa. Light that never moves is baked per vertex by camp/tools/bake.gd, one bounce included:
//   CUSTOM0.x the lamp on its cell, .y the sky through the slit, .z the sky through the hatch, .w hoarfrost;  COLOR.a occlusion.
// What does move (searchlight through the slit, muzzle of a lidar, lamp on hands and tools) comes through light().
// UV2.x is the layer, UV2.y a tag: 0 always there, kind + n / 64 for the n-th thing of that kind on the shelf, -1 the lamp itself,
// 40.x the column of the thermometer.
#include "surfaces.gdshaderinc"

uniform vec2 openings = vec2(0.0);          // shutter, hatch: 0 shut .. 1 open
uniform float lamp = 1.0;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.72, 0.42);
uniform vec3 sky_color = vec3(0.115, 0.15, 0.21);   // what the snow outside sends in, set by dugout.gd from the weather
uniform float counts[24];
uniform float temperature = -14.0;

varying flat float layer;
varying flat float glowing;
varying vec3 baked;
varying float rime;
varying vec3 at;

void vertex() {
	layer = UV2.x;
	glowing = step(UV2.y, -0.5);
	if (UV2.y > 0.5 && UV2.y < 30.0) {
		int kind = int(floor(UV2.y + 0.001));
		if (counts[kind] <= fract(UV2.y + 0.001) * 64.0 + 0.5) VERTEX = vec3(0.0, -3.0, 0.0);
	} else if (UV2.y > 39.5) {
		// the alcohol: the top of its thread is tagged 41, everything else in it 40
		VERTEX.y += step(40.5, UV2.y) * (clamp(temperature, -50.0, 30.0) + 50.0) * 0.0021;
	}
	baked = CUSTOM0.xyz;
	rime = CUSTOM0.w;
	at = VERTEX;
}

void fragment() {
	vec3 c = texture(surface_color, vec3(UV, layer)).rgb * COLOR.rgb;
	vec3 d = texture(surface_detail, vec3(UV, layer)).rgb;
	// hoarfrost grows on what sticks out
	float white = 0.0;
	if (rime > 0.01) {
		vec3 f = texture(surface_color, vec3(at.xz * 1.9 + at.y * 1.3, FROST_LAYER)).rgb;
		float lum = dot(c, vec3(0.6)) * 1.4 + (d.x - 0.5) * 0.6;
		white = smoothstep(1.02 - rime, 1.35 - rime * 0.8, lum + f.g * 0.55 + 0.28);
		c = mix(c, f * 0.95, white * 0.85);
	}
	vec3 inside = lamp_color * baked.x * lamp + sky_color * (baked.y * openings.x + baked.z * openings.y);
	inside += (sky_color * 0.050 + lamp_color * 0.055 * lamp) * COLOR.a;      // eyes that have been here an hour
	ALBEDO = c;
	NORMAL_MAP = vec3(d.xy, 1.0);
	NORMAL_MAP_DEPTH = 1.1;
	ROUGHNESS = mix(d.z, 0.75, white);
	SPECULAR = 0.35;
	METALLIC = layer == TIN_LAYER ? 0.55 : 0.0;
	float relief = clamp(0.72 + (d.x + d.y - 1.0) * 0.9, 0.35, 1.3);          // so that baked light still has grain
	EMISSION = c * inside * relief + glowing * lamp_color * lamp * 5.0;
}

void light() {
	// The moon is in the bake. Everything else is real.
	if (!LIGHT_IS_DIRECTIONAL) {
		float n = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
		DIFFUSE_LIGHT += n * ATTENUATION * LIGHT_COLOR / PI;
		vec3 h = normalize(LIGHT + VIEW);
		float g = mix(60.0, 4.0, ROUGHNESS);
		SPECULAR_LIGHT += pow(clamp(dot(NORMAL, h), 0.0, 1.0), g) * (1.0 - ROUGHNESS) * 0.35 * n * ATTENUATION * LIGHT_COLOR;
	}
}
