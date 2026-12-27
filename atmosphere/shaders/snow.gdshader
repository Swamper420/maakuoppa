shader_type spatial;
render_mode world_vertex_coords, depth_draw_opaque, cull_back, ambient_light_disabled;
// The ground. Vertex COLOR: r snow depth / 1.4, g forest-floor litter, b lost sky, a wind crust (0.5) .. bare ice (1).
// atmosphere.gd inserts #defines after the first line: DEFORM, PATCH (the fine mesh around the player), PIT (cut the dugout out of it)
#include "res://atmosphere/lidar.gdshaderinc"

uniform sampler2DArray detail : filter_linear_mipmap_anisotropic, repeat_enable;       // see tools/build_textures.py
uniform sampler2D floor_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D macro_tex : filter_linear_mipmap, repeat_enable;                      // slope.xz, patches, streaks
uniform sampler2D crystal_tex : filter_nearest, repeat_enable;

uniform sampler2D near_a : filter_linear, repeat_enable, hint_default_black;            // height m, worked -1 loose .. 1 packed
uniform sampler2D near_b : filter_linear, repeat_enable, hint_default_white;            // slope, sky, moon
uniform sampler2D far_a : filter_linear, repeat_enable, hint_default_black;
uniform sampler2D far_b : filter_linear, repeat_enable, hint_default_white;
uniform sampler2D whole_a : filter_linear, repeat_enable, hint_default_black;
uniform vec4 near_win = vec4(1e6, 1e6, 1.0, 1.0);        // centre.xz, 1/half size, texel m
uniform vec4 far_win = vec4(1e6, 1e6, 1.0, 1.0);
uniform float whole_inv = 0.001953125;

uniform sampler2D land_height : filter_nearest, repeat_disable;     // Game.world.ground_maps()
uniform sampler2D land_color : filter_nearest, repeat_disable;
uniform vec4 land = vec4(0.0, 0.0, 1.0, 0.0);            // origin.xz, cell, 1 when there are maps
uniform vec4 gap = vec4(1.0, 1.0, 0.0, 0.0);             // grid lines between which World's land gives way to the patch
uniform vec4 pit = vec4(1.0, 1.0, 0.0, 0.0);             // dugout, min.xz max.xz: Camp's, neither covered nor lowered
uniform vec3 eye = vec3(0.0);                            // head, for the rings of the patch

uniform vec3 moon_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 amb_up = vec3(0.1);         // light of the sky, look.gd
uniform vec3 amb_low = vec3(0.05);
uniform vec3 amb_moon = vec3(0.02);      // the brighter side of the clouds
uniform vec3 sky_low = vec3(0.03);
uniform float sparkle = 1.0;
uniform vec4 spin = vec4(1.0, 0.0, 0.0, 0.0);            // blowing powder: wind dir.xz, scroll m, strength

varying vec4 vcol;
varying vec3 wpos;
varying vec3 wnrm;
varying vec4 facet;                     // crystal facing (view space), strength
varying vec3 lit;                       // x moonlight that reaches into the hole, y snowness, z forward scatter
const mat2 R1 = mat2(vec2(0.7986, 0.6018), vec2(-0.6018, 0.7986));
const mat2 R2 = mat2(vec2(-0.2079, 0.9781), vec2(-0.9781, -0.2079));

float window(vec2 p, vec4 w, float from) {
	vec2 q = abs(p - w.xy) * w.z;
	return 1.0 - smoothstep(from, 0.98, max(q.x, q.y));
}

#ifdef PATCH
float lh(ivec2 i) { return texelFetch(land_height, clamp(i, ivec2(0), textureSize(land_height, 0) - 1), 0).r; }
vec3 ln(ivec2 i) { return normalize(vec3(lh(i - ivec2(1, 0)) - lh(i + ivec2(1, 0)), 2.0 * land.z, lh(i - ivec2(0, 1)) - lh(i + ivec2(0, 1)))); }
vec4 lc(ivec2 i) { return texelFetch(land_color, clamp(i, ivec2(0), textureSize(land_color, 0) - 1), 0); }
#endif

void vertex() {
#ifdef PATCH
	// rings: odd vertices slide onto the coarser grid before the ring ends. The diagonal survives, so the shape is World's own.
	float cell = UV.x, half_size = UV.y;
	vec2 away = abs(VERTEX.xz - eye.xz);
	float m = smoothstep(half_size * 0.62, half_size * 0.84, max(away.x, away.y));
	if (half_size < 9.0) VERTEX.xz -= mod(round(VERTEX.xz / cell), 2.0) * cell * m;
	vec2 q = (VERTEX.xz - land.xy) / land.z, f = fract(q);
	ivec2 i = ivec2(floor(q));
	bool low = f.x >= f.y;
	ivec2 j = i + (low ? ivec2(1, 0) : ivec2(0, 1)), k = i + ivec2(1);
	vec3 w = low ? vec3(1.0 - f.x, f.x - f.y, f.y) : vec3(1.0 - f.y, f.y - f.x, f.x);
	VERTEX.y = dot(w, vec3(lh(i), lh(j), lh(k)));
	NORMAL = normalize(ln(i) * w.x + ln(j) * w.y + ln(k) * w.z);
	vcol = lc(i) * w.x + lc(j) * w.y + lc(k) * w.z;
	wnrm = NORMAL;
	// where cells are coarser than the map, take the mean over the cell, or the rims turn into teeth
	float d = 0.0, nw = window(VERTEX.xz, near_win, 0.84), e = cell * mix(0.30, 0.6, m);
	for (int n = 0; n < 4; n++) {
		vec2 at = VERTEX.xz + vec2(n < 2 ? e : -e, (n & 1) == 0 ? e : -e);
		if (nw < 1.0) d += textureLod(far_a, at * far_win.z * 0.5, 0.0).r * (1.0 - nw);
		if (nw > 0.0) d += textureLod(near_a, at * near_win.z * 0.5, 0.0).r * nw;
	}
	d *= 0.25;
	d *= 1.0 - smoothstep(8.0, 9.0, max(away.x, away.y));
	VERTEX.y += max(d, -vcol.r * 1.4);
	if (any(lessThan(VERTEX.xz, gap.xy - 0.01)) || any(greaterThan(VERTEX.xz, gap.zw + 0.01))) VERTEX.y -= 0.03;
#else
	vcol = COLOR;
	wnrm = NORMAL;
	// The skirt of Camp's mound dives under the land just outside the pit and must not be taken for land: that has whole metres only.
	if (land.w > 0.5 && all(greaterThan(VERTEX.xz, gap.xy + 0.01)) && all(lessThan(VERTEX.xz, gap.zw - 0.01))
			&& !(all(greaterThan(VERTEX.xz, pit.xy - 0.6)) && all(lessThan(VERTEX.xz, pit.zw + 0.6)))) {
		ivec2 i = ivec2(round((VERTEX.xz - land.xy) / land.z));
		if (abs(texelFetch(land_height, clamp(i, ivec2(0), textureSize(land_height, 0) - 1), 0).r - VERTEX.y) < 0.02) VERTEX.y -= 3.0;   // land only, not a roof above it
	}
#endif
	wpos = VERTEX;
}

vec2 unpack(vec2 e) { vec2 s = e * 2.0 - 1.0; return s / max(1.0 - abs(s), 0.06); }

// spruce needles and scraps of bark lying on the snow. x cover, y shade
vec2 needles(vec2 p, float cell, float some, float fp) {
	vec2 g = p / cell;
	vec4 r = texelFetch(crystal_tex, ivec2(floor(g)) & ivec2(255), 0);
	if (r.a > some) return vec2(0.0);
	float an = r.b * 6.283;
	vec2 o = (fract(g) - 0.35 - 0.3 * r.rg) * cell, l = vec2(dot(o, vec2(cos(an), sin(an))), dot(o, vec2(-sin(an), cos(an))));
	l.y += l.x * l.x * 14.0;
	float wide = 0.0007 + 0.0014 * step(0.93, r.r), k = max(fp * 0.6, 0.0003);
	return vec2((1.0 - smoothstep(wide, wide + k, abs(l.y))) * (1.0 - smoothstep(0.0, 0.002, abs(l.x) - 0.004 - 0.006 * r.g)) * min(wide * 2.0 / k, 1.0), r.g);
}

void fragment() {
	vec2 p = wpos.xz;
#ifdef PIT
	if (all(greaterThan(p, pit.xy)) && all(lessThan(p, pit.zw))) discard;
#endif
	float dist = length(VERTEX);
	mat3 v2w = mat3(INV_VIEW_MATRIX);
	float fp = max(length(dFdx(p)), length(dFdy(p)));     // pixel footprint on the ground, m
	float depth = vcol.r * 1.4;
	vec3 Ng = normalize(wnrm);

	// --- what has been done to the snow here
	float hd = 0.0, work = 0.0, sky = 1.0, moon = 1.0;
	vec2 ds = vec2(0.0);
#ifdef DEFORM
	float nw = window(p, near_win, 0.84), fw = window(p, far_win, 0.84);
	if (nw > 0.0) {
		vec2 uv = p * near_win.z * 0.5;
		vec4 a = textureLod(near_a, uv, 0.0), b = textureLod(near_b, uv, 0.0);
		hd = a.r; work = a.g; ds = unpack(b.rg) / (1.0 + pow(fp / near_win.w * 0.5, 2.0)); sky = b.b; moon = b.a;
	}
	if (nw < 1.0 && fw > 0.0) {
		vec2 uv = p * far_win.z * 0.5;
		vec4 a = textureLod(far_a, uv, 0.0), b = textureLod(far_b, uv, 0.0);
		vec2 s = unpack(b.rg) / (1.0 + pow(fp / far_win.w * 0.5, 2.0));
		float k = 1.0 - nw;
		hd = mix(hd, a.r, k); work = mix(work, a.g, k); ds = mix(ds, s, k); sky = mix(sky, b.b, k); moon = mix(moon, b.a, k);
	}
	if (fw < 1.0) {                                        // far trails: a grey-blue furrow
		vec2 uv = p * whole_inv;
		vec4 a = textureLod(whole_a, uv, 0.0);
		float k = 1.0 - fw;
		if (abs(a.g) > 0.004) {
			float e = whole_inv * 0.25;
			vec2 s = vec2(textureLod(whole_a, uv - vec2(e, 0.0), 0.0).r - textureLod(whole_a, uv + vec2(e, 0.0), 0.0).r,
				textureLod(whole_a, uv - vec2(0.0, e), 0.0).r - textureLod(whole_a, uv + vec2(0.0, e), 0.0).r) / (e * 2.0) * whole_inv;
			hd = mix(hd, a.r, k); work = mix(work, a.g, k); ds = mix(ds, s * 1.6, k);
			sky = mix(sky, 1.0 / (1.0 - a.r * 3.0), k); moon = mix(moon, 1.0 / (1.0 - a.r * 5.0), k);
		}
	}
#endif
	float left = depth + hd;                               // snow still lying here, m
	float dug = smoothstep(0.02, 0.10, -hd);
	float steep = smoothstep(0.7, 1.8, length(ds));

	// walls of holes are textured from the side
	vec2 u = p;
#ifdef PATCH
	vec2 tp = abs(ds.x) > abs(ds.y) ? vec2(p.y, wpos.y) : vec2(p.x, wpos.y);
	u = mix(p, tp, step(0.5, steep));
#endif

	// --- surface detail, as slopes (-dh/dx, -dh/dz)
	vec4 mac = texture(macro_tex, p / 17.0);
	vec4 mac2 = texture(macro_tex, R1 * p / 61.0);
	float patches = mac2.b * 0.55 + mac.b * 0.45;
	float open = 1.0 - vcol.b;
	float crust = clamp(vcol.a * 2.0, 0.0, 1.0);
	float ice = smoothstep(0.55, 0.95, vcol.a + (patches - 0.5) * 0.7 * smoothstep(0.5, 0.7, vcol.a));
	crust = clamp(crust * 0.85 + smoothstep(0.55, 0.85, patches) * 0.35 * smoothstep(0.55, 0.9, open), 0.0, 1.0) * (1.0 - dug);
	float loose = max(-work, 0.0), packed = max(work, 0.0);

	// powder, sampled twice so that nothing repeats, and once more for the grain close by
	vec4 f1 = texture(detail, vec3(u / 1.7, 0.0)), f2 = texture(detail, vec3(R1 * u / 2.63 + 0.31, 0.0));
	float mm = smoothstep(0.35, 0.65, mac.b);
	vec2 slope = mix(f1.rg * 2.0 - 1.0, (f2.rg * 2.0 - 1.0) * R1, mm);
	vec2 hc = mix(f1.ba, f2.ba, mm);
	float grain = 1.0 - smoothstep(0.0007, 0.0032, fp);
	if (grain > 0.0) {
		vec4 g = texture(detail, vec3(R2 * u / 0.41, 0.0));
		slope += ((g.rg * 2.0 - 1.0) * R2) * 0.5 * grain;
		hc = mix(hc, g.ba, 0.35 * grain);
	}
	slope *= mix(0.74, 0.5, smoothstep(0.002, 0.008, fp));       // softer where single grains can no longer be seen
	// scallops and hard edges where the wind has been
	if (crust > 0.01) {
		vec4 c1 = texture(detail, vec3(u / 2.2, 1.0)), c2 = texture(detail, vec3(R2 * u / 3.1 + 0.17, 1.0));
		float cm = smoothstep(-0.1, 0.1, (mac2.b - 0.5) * 1.4 + (c2.b - c1.b) * 0.35);
		vec2 cs = mix(c1.rg * 2.0 - 1.0, (c2.rg * 2.0 - 1.0) * R2, cm);
		slope = mix(slope, slope * 0.35 + cs * 1.5, crust);
		hc = mix(hc, mix(c1.ba, c2.ba, cm), crust * 0.7);
	}
	// crumbs, thrown out or fallen in
	if (loose > 0.01) {
		vec4 c = texture(detail, vec3(u / 0.62, 2.0)), c2 = texture(detail, vec3(R1 * u / 0.23, 2.0));
		vec2 s = (c.rg * 2.0 - 1.0) * 1.5 + ((c2.rg * 2.0 - 1.0) * R1) * 0.6 * grain;
		float k = smoothstep(0.05, 0.75, loose * 0.8 + (c.b - 0.5) * 0.5);
		slope = mix(slope, s, k);
		hc = mix(hc, vec2(c.b, c.a), k * 0.85);
	}
	slope *= 1.0 - packed * 0.62;
	float relief = smoothstep(0.03, 0.3, depth);
	slope += (mac.rg * 2.0 - 1.0) * (0.34 + 0.25 * crust) * relief * (1.0 - dug) + ((mac2.rg * 2.0 - 1.0) * R1) * 0.22 * relief * (1.0 - dug);

	float cav = mix(0.90, 1.0, smoothstep(0.10, 0.62, hc.y * 0.7 + hc.x * 0.3));
	vec3 alb = mix(vec3(0.845, 0.855, 0.870), vec3(0.895, 0.900, 0.905), smoothstep(0.2, 0.7, hc.x));
	alb *= 1.0 - packed * 0.07;
	float rough = mix(0.90, 0.62, max(crust * 0.6, packed * 0.7)), spec = 0.22, snowness = 1.0;

	// needles, bark and lichen dust on the snow under dense trees; the ground itself where the snow is gone
	float thin = left + (hc.x - 0.5) * 0.030 + (patches - 0.5) * 0.03;
	float bare = 1.0 - smoothstep(0.004, 0.026, thin);
	float litter = clamp(vcol.g * (1.0 - dug * 0.7), 0.0, 1.0);
	float showing = 0.0;
	if (bare > 0.0 || litter > 0.02) {
		vec4 fl = texture(detail, vec3(p / 1.4, 3.0));
		vec3 fa = texture(floor_tex, p / 1.4).rgb;
		float specks = smoothstep(0.0, 0.16, litter * 0.62 + (fl.b - 0.78) * 0.9 + (patches - 0.5) * 0.35);
		showing = max(bare, specks * litter);
		alb = mix(alb, fa * mix(0.9, 1.5, fl.b), showing);
		slope = mix(slope, (fl.rg * 2.0 - 1.0) * 1.1, showing);
		cav = mix(cav, mix(0.45, 1.0, fl.b), showing);
		rough = mix(rough, 0.92, showing);
		// frost in the hollows of the litter
		float rime = smoothstep(0.62, 0.9, hc.x) * 0.5 * bare;
		alb = mix(alb, vec3(0.62, 0.63, 0.65), rime * 0.45);
		snowness *= 1.0 - showing;
	}

	if (fp < 0.004 && ice < 0.5) {
		float some = 0.012 + 0.30 * smoothstep(0.02, 0.6, vcol.g + 0.10 * vcol.b * patches);
		vec2 n1 = needles(p, 0.045, some, fp), n2 = needles(R1 * p + 0.013, 0.061, some, fp);
		if (n2.x > n1.x) n1 = n2;
		n1.x *= (1.0 - smoothstep(0.0015, 0.004, fp)) * snowness * (1.0 - 0.8 * loose);
		alb = mix(alb, mix(vec3(0.10, 0.075, 0.045), vec3(0.20, 0.17, 0.09), n1.y), n1.x);
		snowness *= 1.0 - n1.x;
	}

	// lake ice where the wind has swept it: black, cracked, frosted along the cracks, a dusting on top
	if (ice > 0.001) {
		vec3 Vi = v2w * VIEW;
		vec2 in_ = -Vi.xz / max(Vi.y, 0.25);
		vec4 i1 = texture(detail, vec3(p / 5.0, 4.0));
		vec4 i2 = texture(detail, vec3(R2 * (p + in_ * 0.05) / 11.0, 4.0));     // deeper cracks, seen through the ice
		float dust = smoothstep(0.62, 0.70, mac.a * 0.50 + patches * 0.45 + f1.b * 0.16 + f2.a * 0.07 - i1.b * 0.05);
		dust = max(dust, 0.5 * loose);
		float k = ice * (1.0 - dust) * (1.0 - bare);
		vec3 ia = vec3(0.020, 0.028, 0.034) + vec3(0.42, 0.45, 0.47) * i1.b + vec3(0.12, 0.15, 0.17) * (i2.b * 0.7 + i2.a * 0.45) + vec3(0.16, 0.18, 0.19) * i1.a * 0.5;
		alb = mix(alb, ia, k);
		slope = mix(slope, (i1.rg * 2.0 - 1.0) * 0.7 + (mac.rg * 2.0 - 1.0) * 0.03, k);
		cav = mix(cav, 1.0, k);
		rough = mix(rough, 0.16 + 0.35 * i1.a, k);
		spec = mix(spec, 0.5, k);
		snowness *= 1.0 - k * 0.95;
	}

	// blowing powder snakes over the open
	if (spin.w > 0.0) {
		vec2 wp = vec2(dot(p, spin.xy), dot(p, vec2(-spin.y, spin.x)));
		wp.y += sin(wp.x * 0.35 + spin.z * 0.12) * 0.35;
		float s1 = texture(macro_tex, vec2(wp.x - spin.z, wp.y * 1.6).yx / 9.0).a;
		float s2 = texture(macro_tex, vec2(wp.x - spin.z * 1.35, wp.y * 1.25 + 3.1).yx / 21.0).a;
		float drift = smoothstep(0.50, 0.92, s1 * 0.55 + s2 * 0.55) * spin.w * open * (1.0 - dug);
		alb = mix(alb, vec3(0.90), drift * 0.85);
		slope *= 1.0 - drift * 0.75;
		cav = mix(cav, 1.0, drift);
		rough = mix(rough, 0.95, drift);
		snowness = mix(snowness, 1.0, drift);
	}

	slope = slope * (1.0 - 0.4 * steep) + ds * (1.0 - showing * 0.6);
	vec3 N = normalize(vec3(Ng.x + slope.x * Ng.y, Ng.y, Ng.z + slope.y * Ng.y));
	alb = mix(alb, alb * vec3(0.90, 0.95, 1.0), dug * snowness * (1.0 - sky));        // light that has been through snow

	lit = vec3(moon, snowness, 0.0);
	vec3 Vc = v2w * normalize(-VERTEX);                   // from the middle of the head: both eyes see the same crystals
	lit.z = pow(1.0 - clamp(dot(N, Vc), 0.0, 1.0), 4.0) * snowness;
	facet = vec4(0.0);
	float gf = (1.0 - smoothstep(7.0, 16.0, dist)) * snowness * sparkle * (1.0 - packed * 0.6);
	if (gf > 0.01) {
		// crystals live on a world grid that doubles with distance, so each stays about a pixel wide
		float l = log2(max(fp * 2.4, 0.005)), lf = fract(l), cell = exp2(floor(l));
		for (int i = 0; i < 2; i++) {
			vec2 g = p / cell;
			vec4 r = texelFetch(crystal_tex, ivec2(floor(g)) & ivec2(255), 0);
			float k = (1.0 - smoothstep(0.06, 0.26, length(fract(g) - 0.3 - 0.4 * fract(r.ba * 7.13)))) * (i == 0 ? 1.0 - lf : lf) * step(0.90, r.a) * r.b;
			if (k > facet.w) facet = vec4(normalize(vec3(r.x * 2.0 - 1.0, 0.8, r.y * 2.0 - 1.0)), k);
			cell *= 2.0;
		}
		facet = vec4((VIEW_MATRIX * vec4(facet.xyz, 0.0)).xyz, facet.w * gf);
	}
	ALBEDO = alb;
	ROUGHNESS = rough;
	SPECULAR = spec;
	METALLIC = 0.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(N, 0.0)).xyz);
	// light of the sky, with the moon's side of the clouds brighter: without it shade would have no relief
	float occ = open * cav * mix(1.0, sky, 0.92);
	float side = max(dot(N, moon_dir) + 0.25, 0.0) / 1.25;
	vec3 amb = mix(amb_low, amb_up, smoothstep(-0.2, 1.0, N.y)) + amb_moon * side * side * (0.4 + 0.6 * sky);
	// a hole in snow is lit by its own white walls as well: never as bright as the open snow, but never black
	vec3 glow = amb * occ;
	glow = mix(glow, max(glow, amb_up * mix(0.62, 1.05, smoothstep(0.4, 0.95, N.y) * smoothstep(0.12, 0.35, -hd)) * open * cav), dug * snowness * smoothstep(0.0, 0.5, 1.0 - sky));
	EMISSION = alb * glow + lidar_glow(wpos, N) * (0.35 + 0.65 * alb);
	if (rough < 0.55) {                                    // ice mirrors the sky
		vec3 Ve = v2w * VIEW, R = reflect(-Ve, N);
		float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(N, Ve), 0.0, 1.0), 5.0);
		EMISSION += mix(sky_low, amb_up * 0.8, smoothstep(0.0, 0.7, R.y)) * f * (1.0 - smoothstep(0.15, 0.55, rough)) * open;
	}
}

void light() {
	float nl = dot(NORMAL, LIGHT), att = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) att *= lit.x;
	// light bleeds past the edge of shade inside the snow
	float w = 0.22 * lit.y;
	float wrapped = max((nl + w) / ((1.0 + w) * (1.0 + w)), 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * wrapped * att / PI;
	vec3 H = normalize(LIGHT + VIEW);
	float a2 = ROUGHNESS * ROUGHNESS * ROUGHNESS * ROUGHNESS + 1e-4, nh = max(dot(NORMAL, H), 0.0), dn = nh * nh * (a2 - 1.0) + 1.0;
	float gl = facet.w * smoothstep(0.985, 0.9995, dot(facet.xyz, H)) * 5.0;
	SPECULAR_LIGHT += LIGHT_COLOR * att * (max(nl, 0.0) * min(a2 / (dn * dn), 30.0) * 0.02 * (1.0 - lit.y * 0.6) + gl + lit.z * max(dot(-VIEW, LIGHT), 0.0) * 0.12);
}
