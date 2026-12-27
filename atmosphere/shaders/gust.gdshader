shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Ground-hugging curtains of blown powder on open land. They repeat around the head like the snowfall.
#include "res://atmosphere/shaders/spots.gdshaderinc"
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform sampler2D canopy_tex : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D land_height : filter_nearest, repeat_disable, hint_default_black;
uniform vec4 land = vec4(0.0, 0.0, 1.0, 0.0);
uniform vec3 wind_dir = vec3(1.0, 0.0, 0.0);
uniform float scroll = 0.0;
uniform vec3 color = vec3(0.2);
uniform float strength = 0.0;
uniform float ground_y = 0.0;
uniform float t = 0.0;
varying vec4 v;
varying vec3 lit;

float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float lh(ivec2 i) { return texelFetch(land_height, clamp(i, ivec2(0), textureSize(land_height, 0) - 1), 0).r; }

void vertex() {
	float id = float(INSTANCE_ID);
	const float box = 40.0;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec2 wd = wind_dir.xz, wn = vec2(-wd.y, wd.x);
	vec2 c = vec2(hash(id + 1.0), hash(id + 17.0)) * box * 5.0 + wd * scroll * mix(0.7, 1.1, hash(id + 5.0));
	c = mod(c - cam.xz + box * 0.5, box) - box * 0.5;
	float life = sin(t * mix(0.25, 0.5, hash(id + 3.0)) + id * 2.4) * 0.5 + 0.5;
	float len = mix(4.0, 9.0, hash(id + 7.0)), hgt = mix(0.18, 1.0, hash(id + 9.0) * hash(id + 9.0));
	float d = length(c);
	vec2 q = vec2(VERTEX.x * 2.0, VERTEX.y + 0.5);
	vec2 xz = c + cam.xz + wd * q.x * len * 0.5 + wn * sin(q.x * 2.5 + id + t * 0.8) * 0.35;
	float y = ground_y;
	if (land.w > 0.5) {
		vec2 g = (xz - land.xy) / land.z, f = fract(g);
		ivec2 i = ivec2(floor(g));
		y = mix(mix(lh(i), lh(i + ivec2(1, 0)), f.x), mix(lh(i + ivec2(0, 1)), lh(i + ivec2(1, 1)), f.x), f.y);
	}
	v = vec4(q, id * 0.37, strength * life * smoothstep(2.0, 6.0, d) * (1.0 - smoothstep(0.34, 0.5, d / box)) * (1.0 - textureLod(canopy_tex, xz / 48.0, 0.0).r));
	vec3 pos = vec3(xz.x, y - 0.04 + q.y * hgt, xz.y);
	if (v.w < 0.01) pos = cam;
	lit = color + vec3(1.6, 1.8, 2.0) * spots(pos) * 0.5;
	VERTEX = (VIEW_MATRIX * vec4(pos, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	float n = texture(noise_tex, vec2(v.x * 0.22 - scroll * 0.05 + v.z, v.y * 0.35 + v.z)).b;
	float n2 = texture(noise_tex, vec2(v.x * 0.5 - scroll * 0.11 + v.z, v.y * 0.6)).b;
	float e = (1.0 - v.x * v.x) * (1.0 - v.y) * smoothstep(0.0, 0.12, v.y);
	ALBEDO = lit;
	ALPHA = clamp(e * smoothstep(0.30, 0.85, n * 0.6 + n2 * 0.45), 0.0, 1.0) * v.w;
}
