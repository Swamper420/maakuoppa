shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Every flake lives in a world-anchored box that repeats around the head. No work on the CPU.
#include "res://atmosphere/shaders/spots.gdshaderinc"
uniform sampler2D flake_tex : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform sampler2D canopy_tex : filter_linear, repeat_enable, hint_default_black;   // dense spruce overhead, 48 m window
uniform vec4 shelter = vec4(0.0);       // dugout: centre.xyz, 1 when there is one
uniform vec4 shelter_axis = vec4(1.0, 0.0, 1.5, 1.7);   // x axis.xz, half width, half length
uniform vec3 drift = vec3(0.0);         // accumulated wind + fall, m
uniform vec3 velocity = vec3(0.0, -1.0, 0.0);
uniform vec3 color = vec3(0.2);
uniform float alpha = 0.9;
uniform float t = 0.0;
uniform float haze = 0.01;
uniform float ice = 0.0;                // 1: diamond dust, only seen when it catches light
varying float a;
varying vec3 lit;

vec3 hash3(uint n) {
	n = (n << 13U) ^ n; n = n * (n * n * 15731U + 789221U) + 1376312589U;
	uvec3 k = n * uvec3(n, n * 16807U, n * 48271U);
	return vec3(k & uvec3(0x7fffffffU)) / float(0x7fffffff);
}

void vertex() {
	uint id = uint(INSTANCE_ID);
	vec3 h = hash3(id), h2 = hash3(id + 91813U);
	uint lay = id % 8U;                                   // 5 near, 2 middle, 1 far
	float box = lay < 5U ? 7.5 : (lay < 7U ? 22.0 : 52.0);
	float sz = (lay < 5U ? 0.0058 : (lay < 7U ? 0.0105 : 0.024)) * mix(0.6, 1.4, h2.x * h2.x) * mix(1.0, 0.45, ice);
	float k = mix(0.75, 1.25, h2.y);
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 flutter = vec3(sin(t * (1.1 + h2.x) + h.x * TAU), 0.0, cos(t * (0.9 + h2.z) + h.y * TAU)) * 0.16;
	vec3 pos = h * box * 7.0 + drift * k + flutter;
	pos = mod(pos - cam + box * 0.5, box) - box * 0.5;    // relative to the head
	float d = length(pos);
	vec3 f = pos / max(d, 1e-3);
	vec3 vel = velocity * k;
	vec3 across = normalize(cross(vel + vec3(1e-3, -1e-2, 0.0), f) + vec3(1e-5));
	vec3 along = cross(f, across);
	float px = 2.0 * d / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	float s = max(sz, px * 0.9);
	a = alpha * min(sz * sz / (s * s) * 1.9, 1.0);
	float vis = length(vel - f * dot(vel, f)) * 0.007;
	a *= s / (s + vis * 0.75);
	a *= smoothstep(0.30, 0.9, d) * (1.0 - smoothstep(0.38, 0.5, d / box));
	vec3 at = pos + cam;
	a *= 1.0 - 0.95 * smoothstep(0.45, 0.9, textureLod(canopy_tex, at.xz / 48.0, 0.0).r);
	if (shelter.w > 0.5) {
		vec3 q = at - shelter.xyz;
		vec2 l = abs(vec2(dot(q.xz, shelter_axis.xy), dot(q.xz, vec2(-shelter_axis.y, shelter_axis.x))));
		if (l.x < shelter_axis.z && l.y < shelter_axis.w && q.y < 0.35) a = 0.0;
	}
	float sp = spots(at);
	lit = color * (1.0 - ice) + vec3(1.6, 1.8, 2.0) * sp * mix(1.8, 1.6 * pow(abs(sin(t * (2.0 + 5.0 * h2.z) + h.z * TAU)), 6.0), ice);
	a = min(a * (1.0 + sp * 2.0), 1.0) * mix(1.0, min(sp, 1.0), ice) * exp(-d * haze);
	vec2 q2 = VERTEX.xy * 2.0;
	vec3 world = at + (a < 0.004 ? vec3(0.0) : across * q2.x * s + along * q2.y * (s + vis));
	UV = vec2((UV.x + float(id % 4U)) * 0.25, UV.y);
	VERTEX = (VIEW_MATRIX * vec4(world, 1.0)).xyz;
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	ALBEDO = lit;
	ALPHA = texture(flake_tex, UV).r * a;
}
