shader_type spatial;
// Packed snow close around his face, with one gap in front. A shell in the world, not on the lens: both eyes see the same edge at the
// same place. VERTEX comes in as a direction; UV is that direction (yaw, elevation). Light comes through where the snow is thin.
render_mode cull_disabled, depth_draw_never, specular_disabled, shadows_disabled;
uniform float cover = 0.0;
uniform float above = 0.10;              // eyes above the snow surface: under the chin the shell stays nearer than the ground
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 dir;

float radius(vec3 d) {
	vec3 w = abs(d); w /= w.x + w.y + w.z;
	float l = textureLod(noise_tex, d.yz * 0.30 + 0.1, 3.0).r * w.x + textureLod(noise_tex, d.xz * 0.30 + 0.4, 3.0).r * w.y + textureLod(noise_tex, d.xy * 0.30 + 0.7, 3.0).r * w.z;
	float r = 0.36 + 0.07 * (l - 0.5);
	return min(r, max(above * 0.82, 0.07) / max(-d.y, 0.05));
}
void vertex() {
	dir = VERTEX;
	VERTEX *= radius(VERTEX);
	NORMAL = -dir;
}
void fragment() {
	vec3 d = normalize(dir);
	float yaw = atan(d.x, -d.z), el = asin(clamp(d.y, -1.0, 1.0));
	vec2 a = vec2(yaw, el);
	// one gap, wide and low, narrowing with every armful; its edge crumbles only by a grain or two
	float w = mix(3.0, 0.74, smoothstep(0.0, 0.85, cover)), lo = mix(-1.5, -0.16, smoothstep(0.0, 0.55, cover)), hi = mix(1.6, 0.25, smoothstep(0.25, 1.0, cover));
	vec2 c = vec2(0.0, (lo + hi) * 0.5), h = vec2(w, (hi - lo) * 0.5);
	float cr = min(h.y, 0.17);
	vec2 q = abs(a - c) - h + cr;
	float s = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - cr;
	s += (texture(noise_tex, a * 0.16 + 0.31).r - 0.5) * 0.24 + (texture(noise_tex, a * 0.75 + 0.6, 1.5).r - 0.5) * 0.075;
	// too close to be sharp: a soft edge, and grains that have run together a little
	float al = smoothstep(-0.012, 0.050, s);
	if (al < 0.004) discard;
	float g1 = texture(noise_tex, a * 1.7, 0.8).b, g2 = texture(noise_tex, a * 4.3 + 0.17, 0.6).b, lump = texture(noise_tex, a * 0.62, 2.5).r;
	float grain = (g1 - 0.5) * 0.55 + (g2 - 0.5) * 0.35;
	float thick = max(s, 0.0) * (0.75 + 0.6 * lump) + 0.02;
	float through = exp(-thick * 5.5);
	ALBEDO = vec3(0.80, 0.84, 0.90) * clamp(0.82 + grain * 0.46 + (lump - 0.5) * 0.62, 0.2, 1.25) * mix(vec3(0.74, 0.86, 1.0), vec3(1.0), through);
	ALPHA = al;
	AO = mix(0.50, 0.95, through) * (0.85 + 0.15 * smoothstep(-0.6, 0.6, el)); AO_LIGHT_AFFECT = 0.0;
	BACKLIGHT = vec3(through);
	ROUGHNESS = 1.0;
}
void light() {
	// it does not matter where the lamp stands: snow passes light on in all directions, less with depth
	DIFFUSE_LIGHT += LIGHT_COLOR * ATTENUATION * (0.045 + 0.34 * BACKLIGHT) * (0.7 + 0.3 * abs(dot(NORMAL, LIGHT)));
}
