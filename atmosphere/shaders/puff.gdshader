shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, skip_vertex_transform, fog_disabled;
// Powder, crumbs, steam and smoke. An instance is written once when it is born; its whole flight is computed here.
// MODEL_MATRIX: [0] velocity, [1] ground height, drag, buoyancy, [2] size at birth and at death, seed, [3] origin
// INSTANCE_CUSTOM: birth, life, kind (0 powder, 1 crumbs, 2 steam, 3 smoke, 4 trickle), opacity
#include "res://atmosphere/shaders/spots.gdshaderinc"
uniform sampler2D puff_tex : filter_linear_mipmap, repeat_disable, hint_default_white;
uniform vec3 color = vec3(0.2);
uniform vec3 wind = vec3(0.0);
uniform float t = 0.0;
varying vec3 lit;
varying vec4 v;                         // height over the ground, opacity, kind, age 0..1
varying flat vec2 tile;

void vertex() {
	float age = t - INSTANCE_CUSTOM.x, life = max(INSTANCE_CUSTOM.y, 1e-3), k = age / life;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	if (k < 0.0 || k >= 1.0) {
		VERTEX = vec3(0.0, 0.0, 10.0);
		v = vec4(0.0);
	} else {
		vec3 vel = MODEL_MATRIX[0].xyz;
		float ground_y = MODEL_MATRIX[1].x, drag = MODEL_MATRIX[1].y, lift = MODEL_MATRIX[1].z, seed = MODEL_MATRIX[2].z;
		float slow = (1.0 - exp(-drag * age)) / drag;
		// velocity decays toward wind + terminal fall or lift
		vec3 p = MODEL_MATRIX[3].xyz + vel * slow + (wind + vec3(0.0, lift, 0.0)) * (age - slow);
		float r = mix(MODEL_MATRIX[2].x, MODEL_MATRIX[2].y, 1.0 - exp(-3.0 * k));
		vec3 to = normalize(cam - p), right = normalize(cross(vec3(0.0, 1.0, 0.0), to) + vec3(1e-5, 0.0, 0.0)), up = cross(to, right);
		float an = seed * TAU + (seed - 0.5) * age * 1.4;
		vec2 q = mat2(vec2(cos(an), sin(an)), vec2(-sin(an), cos(an))) * VERTEX.xy * 2.0;
		p += (right * q.x + up * q.y) * r;
		v = vec4(p.y - ground_y, INSTANCE_CUSTOM.w * smoothstep(0.0, 0.05, k) * (1.0 - smoothstep(0.35, 1.0, k)) * smoothstep(0.12, 0.45, length(cam - p)), INSTANCE_CUSTOM.z, k);
		lit = (color * (INSTANCE_CUSTOM.z > 1.5 && INSTANCE_CUSTOM.z < 2.5 ? 1.15 : 1.0) + vec3(1.6, 1.8, 2.0) * spots(p) * 0.6) * (INSTANCE_CUSTOM.z > 2.5 && INSTANCE_CUSTOM.z < 3.5 ? 0.09 : 1.0);
		tile = vec2(floor(seed * 3.999) * 0.25, 0.0);
		VERTEX = (VIEW_MATRIX * vec4(p, 1.0)).xyz;
	}
	NORMAL = vec3(0.0, 0.0, 1.0);
}

void fragment() {
	vec4 s = texture(puff_tex, vec2(clamp(UV.x, 0.01, 0.99) * 0.25, UV.y) + tile);
	bool grains = v.z > 0.5 && v.z < 1.5 || v.z > 3.5;
	float a = grains ? smoothstep(0.25, 0.7, s.g) : max(s.r * 1.25 - v.w * 0.30, 0.0) * (0.45 + 0.75 * s.r);
	ALBEDO = lit;
	ALPHA = clamp(a * v.y, 0.0, 1.0) * smoothstep(-0.02, grains ? 0.0 : 0.10, v.x);
}
