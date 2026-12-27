shader_type sky;
render_mode use_debanding;
// A winter night: moonlight in the air, cloud structure from photographs, the moon behind it, stars, on the coldest nights
// a weak aurora. The snow on the ground lights the underside of everything through the lower half.
uniform sampler2D clouds : filter_linear_mipmap, repeat_enable, hint_default_white;    // R closed, G broken, 0.5 = no structure
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform vec3 zenith = vec3(0.01, 0.014, 0.022);
uniform vec3 horizon = vec3(0.02, 0.025, 0.034);         // equals the fog
uniform float seen = 0.5;               // the sky one sees is darker than the light it gives: a night is judged by its sky
uniform vec3 cloud_color = vec3(0.04);
uniform vec3 ground = vec3(0.03);
uniform vec3 moon_dir = vec3(0.4, 0.6, -0.6);
uniform vec3 moon_color = vec3(0.9, 0.95, 1.0);
uniform float moon = 1.0;               // light that comes through
uniform float cloud = 1.0;
uniform float haze = 0.2;
uniform float stars = 0.0;
uniform float aurora = 0.0;
uniform float drift = 0.0;              // turns
uniform vec3 dawn = vec3(0.0);

float hash(vec3 p) { p = fract(p * 0.1031); p += dot(p, p.zyx + 31.32); return fract((p.x + p.y) * p.z); }

float star(vec3 d) {
	float s = 0.0;
	for (int k = 0; k < 2; k++) {
		float n = k == 0 ? 90.0 : 170.0;
		vec3 a = abs(d);                  // a cube map grid: no bunching at the pole
		vec2 q = a.x > a.y && a.x > a.z ? d.yz / a.x : (a.y > a.z ? d.xz / a.y : d.xy / a.z);
		float face = a.x > a.y && a.x > a.z ? sign(d.x) : (a.y > a.z ? 2.0 * sign(d.y) : 3.0 * sign(d.z));
		vec2 g = q * n * 0.5, c = floor(g);
		float h = hash(vec3(c, face * 7.0 + float(k) * 31.0));
		if (h > 0.945) {
			vec2 o = 0.25 + 0.5 * vec2(hash(vec3(c, 3.1 + face)), hash(vec3(c, 9.7 + face)));
			float r = length(fract(g) - o) / (n * 0.5), px = max(length(dFdx(d)) * 0.75, 0.0005);
			float m = pow(hash(vec3(c, 5.3 + face)), 11.0) * 1.6 + 0.035;
			s += m * exp(-r * r / (px * px)) * (0.0011 / px);
		}
	}
	return s;
}

void sky() {
	vec3 d = EYEDIR;
	float y = max(d.y, 0.0);
	vec3 c = mix(zenith, horizon, exp(-y * 4.5));
	float md = max(dot(d, moon_dir), 0.0);
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + drift, clamp(acos(clamp(y, 0.0, 1.0)) / PI * 2.0, 0.002, 0.996));
	vec2 s = textureLod(clouds, uv, AT_CUBEMAP_PASS ? 4.0 : 0.0).rg - 0.5;
	float structure = mix(s.g * 1.5, s.r * 1.1, smoothstep(0.6, 1.0, cloud));
	float cover = (1.0 - smoothstep(0.0, 0.42, 1.0 - cloud * 1.02 + 0.16 - s.g * (1.0 - cloud) * 1.6)) * smoothstep(0.0, 0.10, cloud);
	if (!AT_CUBEMAP_PASS && stars > 0.0 && d.y > 0.0) c += vec3(0.82, 0.90, 1.0) * star(d) * stars * (1.0 - cover) * smoothstep(0.02, 0.35, d.y);
	// the disc, and the ring of light around it that cloud and ice spread wide
	float halo = exp((md - 1.0) * 260.0) * 0.30 + exp((md - 1.0) * 26.0) * 0.085;
	vec3 through = moon_color * moon * halo * mix(0.25, 1.0, cloud);
	if (!AT_CUBEMAP_PASS) {
		float ang = acos(min(md, 1.0));
		float disc = 1.0 - smoothstep(0.0044, 0.0052, ang);
		float mare = textureLod(noise_tex, d.xy * 22.0, 0.0).b;
		c += moon_color * disc * mix(1.0, 0.62, smoothstep(0.35, 0.75, mare)) * 1.2 * moon * (1.0 - smoothstep(0.35, 0.9, cover));
		through += moon_color * moon * exp(-ang * 55.0) * 0.55 * smoothstep(0.3, 1.0, cover) * (1.0 - 0.55 * cloud);
	}
	if (aurora > 0.0 && d.y > 0.05) {
		// a faint still band low in the north, folded, fading upward: long exposure grey-green
		float az = atan(d.x, -d.z);
		float fold = textureLod(noise_tex, vec2(az * 0.10 + drift * 9.0, 0.37), 3.0).b + 0.35 * textureLod(noise_tex, vec2(az * 0.33 - drift * 17.0, 0.71), 2.0).b;
		float base = 0.14 + 0.20 * fold;
		float h = (d.y - base);
		float ray = 0.75 + 0.25 * textureLod(noise_tex, vec2(az * 1.1 + drift * 25.0, 0.13), 1.0).a;
		float band = smoothstep(-0.05, 0.03, h) * exp(-max(h, 0.0) * 6.5) * ray * (1.0 - smoothstep(0.5, 1.7, abs(az))) ;
		c += vec3(0.42, 0.72, 0.52) * band * aurora * (1.0 - cover);
	}
	vec3 cl = cloud_color * (1.0 + structure * 1.3) * mix(1.0, 1.35, y) + through;
	c = mix(c + through * 0.5, cl, cover);
	c += dawn * exp(-y * 2.2) * (0.75 + 0.25 * dot(normalize(d.xz + 1e-5), vec2(0.85, 0.5)));
	if (!AT_CUBEMAP_PASS) c *= seen;
	c = mix(c, horizon * (AT_CUBEMAP_PASS ? 1.0 : seen), haze + (1.0 - haze) * exp(-y * mix(15.0, 4.0, haze)));
	COLOR = mix(ground, c, smoothstep(-0.08, 0.0, d.y));
}
