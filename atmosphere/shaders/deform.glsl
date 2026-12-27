#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
// a: height of the surface against untouched snow, m (holes negative); worked state -1 broken loose .. 1 pressed hard
layout(rg16f, set = 0, binding = 0) uniform restrict image2D a_img;
// b: slope -dh/dx, -dh/dz as s/(1+|s|); open sky seen from here; moonlight that gets here
layout(rgba8, set = 0, binding = 1) uniform restrict writeonly image2D b_img;
layout(push_constant, std430) uniform PC {
	vec4 a;   // centre.xz, radius, depth
	vec4 b;   // dir.xz, seed, snow depth here (nothing goes deeper)
	ivec4 c;  // first texel (world, unwrapped), size
	ivec4 d;  // mode, step, map size, whole-map flag
	vec4 e;   // texel m, fill m, moon tangent of elevation, penumbra
	vec4 f;   // horizontal direction toward the moon, 0, 0
} pc;

int wrapi(int v, int n) { v %= n; return v < 0 ? v + n : v; }
ivec2 at(ivec2 q) { return ivec2(wrapi(q.x, pc.d.z), wrapi(q.y, pc.d.z)); }
float H(ivec2 q) { return imageLoad(a_img, at(q)).r; }
float hash(vec2 p) { vec3 k = fract(vec3(p.xyx) * 0.1031); k += dot(k, k.yzx + 33.33); return fract((k.x + k.y) * k.z); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void derive(ivec2 q, ivec2 id) {
	float t = pc.e.x, h = H(q);
	vec2 s = vec2(H(q - ivec2(1, 0)) - H(q + ivec2(1, 0)), H(q - ivec2(0, 1)) - H(q + ivec2(0, 1))) * 0.5 / t;
	float sky = 0.0;
	for (int i = 0; i < 8; i++) {
		float an = (float(i) + 0.5 * float((q.x + q.y) & 1)) * 0.785398;
		vec2 dir = vec2(cos(an), sin(an));
		float hor = 0.0;
		for (int k = 0; k < 4; k++) {
			float r = 0.03 * pow(2.35, float(k));
			float dh = H(q + ivec2(round(dir * r / t))) - h;
			hor = max(hor, dh / sqrt(dh * dh + r * r));
		}
		sky += 1.0 - hor * hor;
	}
	float block = 0.0, r = max(t * 1.5, 0.012);
	for (int k = 0; k < 13; k++) {
		float over = H(q + ivec2(round(pc.f.xy * r / t))) - h - r * pc.e.z;
		block = max(block, over / (0.006 + r * pc.e.w));
		r *= 1.42;
	}
	imageStore(b_img, id, vec4(s / (1.0 + abs(s)) * 0.5 + 0.5, sky / 8.0, 1.0 - smoothstep(0.0, 1.0, block)));
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(g, pc.c.zw))) return;
	ivec2 q = pc.c.xy + g, id = at(q);
	int mode = pc.d.x;
	if (mode == 3) {
		imageStore(a_img, id, vec4(0.0));
		imageStore(b_img, id, vec4(0.5, 0.5, 1.0, 1.0));
		return;
	}
	if (mode == 5) { derive(q, id); return; }
	vec2 v = imageLoad(a_img, id).rg;
	if (mode == 4) {                                       // new snow
		float f = pc.e.y;
		if (pc.d.w == 0) v.r = mix(v.r, 0.25 * (H(q - ivec2(1, 0)) + H(q + ivec2(1, 0)) + H(q - ivec2(0, 1)) + H(q + ivec2(0, 1))), 0.16);
		v.r = v.r < 0.0 ? min(v.r + f, 0.0) : max(v.r - f * 0.7, 0.0);
		v.g *= exp(-f / 0.012);
		imageStore(a_img, id, vec4(v, 0.0, 0.0));
		return;
	}
	if (mode == 6) {                                       // walls steeper than this crumble
		float s = float(pc.d.y), top = 2.4 * s * pc.e.x, n = (noise(vec2(q) * 0.21) - 0.3) * 0.02 * s;
		float lo = min(min(H(q - ivec2(pc.d.y, 0)), H(q + ivec2(pc.d.y, 0))), min(H(q - ivec2(0, pc.d.y)), H(q + ivec2(0, pc.d.y))));
		float h = lo + top + n;
		if (v.r > h) { v.g = min(v.g, -0.6); v.r = h; }
		imageStore(a_img, id, vec4(v, 0.0, 0.0));
		return;
	}
	vec2 p = (vec2(q) + 0.5) * pc.e.x, o = p - pc.a.xy;
	float r = pc.a.z, depth = pc.a.w, most = -pc.b.w;
	if (pc.d.w == 1) {                                      // whole map: one texel is wider than a boot
		float R = max(r, pc.e.x * 0.55), k = 1.0 - smoothstep(R * 0.5, R + pc.e.x * 0.6, length(o));
		float h = -min(depth, pc.b.w) * min(r * 1.7 / R, 1.0) * k;
		if (mode == 1) v.r = max(min(v.r, max(v.r + h, h * 3.0)), most); else v.r = min(v.r, h);
		v.g = mix(v.g, mode == 1 ? -1.0 : 1.0, k);
		imageStore(a_img, id, vec4(v, 0.0, 0.0));
		return;
	}
	float n = noise(p * 31.0 + pc.b.z) * 0.6 + noise(p * 83.0) * 0.4;
	float coarse = noise(p * 11.0 + pc.b.z * 3.0);
	float sd, tread = 0.0;                                  // signed distance to the outline, m
	bool dir = dot(pc.b.xy, pc.b.xy) > 0.25, boot = dir && r < 0.2 && mode == 0;
	if (dir) {
		vec2 l = vec2(dot(o, pc.b.xy), dot(o, vec2(-pc.b.y, pc.b.x))) / r;
		if (boot) {
			float sole = length((l - vec2(0.30, 0.0)) / vec2(0.72, 0.44));
			float heel = length((l - vec2(-0.62, 0.0)) / vec2(0.40, 0.36));
			float waist = length((l - vec2(-0.25, 0.0)) / vec2(0.50, 0.31));
			sd = (min(min(sole, heel), waist) - 1.0) * 0.42 * r;
			float bar = abs(fract(l.x * r / 0.026 + abs(l.y) * 0.55) - 0.5) * 2.0;
			tread = 0.009 * smoothstep(0.35, 0.65, bar) * (1.0 - smoothstep(0.013, 0.019, pc.e.x)) * step(sd, -0.012);
			depth *= 1.0 + l.x * 0.10;
		} else {
			sd = (length(l / vec2(1.4, 0.8)) - 1.0) * 0.8 * r;
		}
	} else {
		sd = length(o) - r;
	}
	if (mode == 0) {
		float wall = 0.012 + depth * 0.20;
		sd += (n - 0.5) * (0.010 + depth * 0.06) + (coarse - 0.5) * depth * 0.10;
		float in_ = 1.0 - smoothstep(-wall * 0.8, wall * 0.6, sd);
		float was = v.r;
		float h = -depth * in_ + (tread - n * 0.006) * in_;
		h = min(h, was - min(0.03, depth * 0.3) * in_ * (1.0 - clamp(v.g, 0.0, 1.0)));      // loose snow in a dug hole packs a little more
		if (in_ > 0.001) v.r = min(v.r, h);
		float rim = smoothstep(-wall * 0.5, wall * 0.6, sd) * (1.0 - smoothstep(wall * 0.6, wall * 0.8 + 0.05 + depth * 0.16, sd));
		rim *= min(depth * 0.14, 0.028) * (0.35 + 0.9 * coarse + 0.25 * n);
		v.r += max(rim - max(v.r, 0.0), 0.0) * smoothstep(-0.02, 0.0, v.r) * (1.0 - in_);
		v.g = mix(v.g, 1.0, in_);
		v.g = min(v.g, mix(v.g, -0.7, clamp(rim * 60.0, 0.0, 1.0) * (1.0 - in_)));
	} else if (mode == 1) {                                 // a hand takes snow away and throws it beside the hole
		sd += (n - 0.5) * 0.030 + (coarse - 0.5) * r * 0.42;
		float in_ = 1.0 - smoothstep(-r * 0.62, r * 0.10, sd);
		v.r -= depth * in_ * (0.86 + 0.28 * n);
		float rim = smoothstep(-0.01, 0.03, sd) * (1.0 - smoothstep(0.03, 0.05 + r * 0.7, sd));
		float lump = smoothstep(0.35, 0.85, noise(p * 19.0 + pc.b.z * 7.0)) * 0.55 + coarse * 0.55;
		v.r = min(v.r + rim * depth * 0.42 * lump * smoothstep(-0.10, 0.0, v.r), max(v.r, 0.16));
		v.g = min(v.g, mix(v.g, -1.0, clamp(in_ * 4.0 + rim * lump * 2.0, 0.0, 1.0)));
	} else {                                               // mode 2: snow pulled over something, or fallen in a heap
		sd += (n - 0.5) * 0.03 + (coarse - 0.5) * r * 0.5;
		float in_ = 1.0 - smoothstep(-r * 0.75, r * 0.25, sd);
		v.r = min(v.r + depth * in_ * (0.7 + 0.6 * n), max(v.r, pc.b.w));
		v.g = mix(v.g, -1.0, clamp(in_ * 2.0, 0.0, 1.0));
	}
	v.r = max(v.r, most);
	imageStore(a_img, id, vec4(v, 0.0, 0.0));
}
