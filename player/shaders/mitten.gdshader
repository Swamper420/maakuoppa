shader_type spatial;
// Grey wool mitten with a trigger finger, faced with worn leather.
// CUSTOM0: r signed border of the leather (+-10 mm), g along the arm, b ribbed cuff, a wear. Textures: rg normal, b shade.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D knit : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D leather : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float wet = 0.0;
uniform float ice = 0.0;
uniform float snow = 0.0;
varying vec4 cus;
varying vec3 up_v;
void vertex() { cus = CUSTOM0; up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; }
void fragment() {
	vec3 k = texture(knit, UV).rgb;
	vec3 l = texture(leather, UV * 1.15 + 0.3).rgb;
	vec4 n = texture(noise_tex, UV * 0.8), g = texture(noise_tex, UV * 5.3);
	float mm = (cus.r - 0.5) * 20.0 + (n.r - 0.5) * 1.2;              // millimetres inside the facing
	float lea = smoothstep(-0.25, 0.25, mm) * (1.0 - step(0.5, cus.b));
	// wool: undyed, two greys carded together; the cuff has rows of a darker yarn
	float fleck = g.b * 0.5 + texture(noise_tex, UV * 2.1).r * 0.5;
	vec3 wool = mix(vec3(0.082, 0.075, 0.066), vec3(0.175, 0.162, 0.142), fleck);
	float row = floor(UV.y * 18.0), st = mod(floor(UV.x * 14.0) + row, 2.0);
	float z = cus.g * 0.34 - 0.21;
	float band = step(0.038, z) * step(z, 0.090) * cus.b;
	float two = mod(row, 6.0);
	float pat = band * max(step(two, 0.5), step(abs(two - 3.0), 0.5) * st);
	float cream = band * step(abs(two - 1.5), 0.6) * (1.0 - st);
	wool = mix(wool, vec3(0.18, 0.042, 0.030), pat);
	wool = mix(wool, vec3(0.27, 0.24, 0.19), cream * 0.75);
	wool *= mix(1.0, 0.72, cus.a * 0.7);                               // grime where things rub
	vec3 a_w = wool * (0.32 + 1.25 * k.b);
	// leather: reindeer, dark and polished at the working places
	vec3 hide = mix(vec3(0.150, 0.082, 0.042), vec3(0.085, 0.045, 0.026), clamp(cus.a * 0.8 + (0.55 - n.g) * 0.5, 0.0, 1.0));
	vec3 a_l = hide * (0.30 + 1.05 * l.b) * mix(1.0, 1.35, smoothstep(0.62, 0.85, n.r));
	// turned edge and a waxed thread through it
	float edge = 1.0 - smoothstep(0.0, 0.9, abs(mm - 0.3));
	a_l *= 1.0 - 0.55 * edge;
	float dash = smoothstep(0.25, 0.45, abs(fract((UV.x + UV.y * 0.83) * 21.0) - 0.5) * 2.0);
	float thread = (1.0 - smoothstep(0.35, 0.62, abs(mm - 2.6))) * dash;
	a_l = mix(a_l, vec3(0.26, 0.21, 0.14), thread * 0.85);
	vec3 alb = mix(a_w, a_l, lea);
	float rough = mix(0.96, mix(0.62, 0.42, cus.a), lea);
	vec2 nm = mix(k.rg, l.rg, lea);
	// water darkens, ice glazes
	float w = wet * smoothstep(0.75, 0.25, n.r - wet * 0.45);
	alb *= 1.0 - 0.50 * w; rough = mix(rough, 0.48, w * 0.8);
	float up = dot(NORMAL, up_v);
	float frost = smoothstep(0.62 - 0.50 * ice, 0.95 - 0.45 * ice, g.r * 0.45 + n.g * 0.45 + k.b * 0.22 + up * 0.10) * step(0.02, ice);
	alb = mix(alb, vec3(0.36, 0.41, 0.47), frost * 0.62); rough = mix(rough, 0.30, frost * 0.8);
	nm = mix(nm, vec2(0.5) + (g.rg - 0.5) * 0.5, frost * 0.5);
	// snow in clots, held by the wool, shaken out of the leather
	float s = smoothstep(1.02 - snow, 1.10 - snow, n.r * 0.50 + g.r * 0.22 + k.b * 0.20 + up * 0.18 + (1.0 - lea) * 0.10) * step(0.02, snow);
	alb = mix(alb, vec3(0.78, 0.83, 0.90) * (0.82 + 0.25 * g.b), s); rough = mix(rough, 0.92, s);
	nm = mix(nm, vec2(0.5) + (g.rg - 0.5) * 0.7, s);
	float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);     // the nap against the light
	NORMAL_MAP = vec3(nm, 1.0); NORMAL_MAP_DEPTH = mix(1.0, 0.8, lea);
	ALBEDO = alb + wool * fr * 0.7 * (1.0 - lea) * (1.0 - s) * (1.0 - w * 0.7);
	ROUGHNESS = rough; SPECULAR = mix(0.22, 0.42, lea);
	AO = COLOR.a * mix(0.55 + 0.6 * k.b, 1.0, max(lea, s)); AO_LIGHT_AFFECT = 0.5;
}
