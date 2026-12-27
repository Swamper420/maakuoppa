shader_type spatial;
// A bare hand in the cold. CUSTOM0: r how near the finger tip, g which finger (index 0 .. thumb 1), a along the arm.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D skin_c : filter_linear_mipmap_anisotropic;
uniform sampler2D skin_n : filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float snow = 0.0;
instance uniform float frost = 0.0;       // stages 0..3 of this hand
instance uniform float chill = 0.0;       // on the way there
varying vec4 cus;
varying vec3 up_v;
void vertex() { cus = CUSTOM0; up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; }
void fragment() {
	vec4 c = texture(skin_c, UV); vec3 n = texture(skin_n, UV).rgb; vec4 q = texture(noise_tex, UV * 3.0);
	vec3 alb = c.rgb * c.rgb;                                          // stored as sRGB, close enough
	alb = mix(vec3(dot(alb, vec3(0.3, 0.59, 0.11))), alb, 0.52) * vec3(0.86, 0.80, 0.80);          // blood has left the skin
	float t = cus.r;
	// cold: first red knuckles and tips, then white, then the colours that do not go away
	alb = mix(alb, alb * vec3(1.05, 0.62, 0.60), smoothstep(0.3, 0.9, t) * clamp(chill * 1.6, 0.0, 1.0) * 0.55);
	float f = floor(cus.g * 4.0 + 0.5);
	float order = f == 3.0 ? 0.0 : (f == 2.0 ? 1.0 : (f == 0.0 ? 1.6 : (f == 1.0 ? 2.0 : 2.7)));     // little finger first
	float dead = smoothstep(0.0, 0.9, frost - order * 0.8);
	float line = smoothstep(1.02 - 0.32 * dead, 1.14 - 0.32 * dead, t + (q.r - 0.5) * 0.22) * dead;
	float halo = smoothstep(0.80 - 0.34 * dead, 1.05 - 0.34 * dead, t + (q.r - 0.5) * 0.2) * dead;
	alb = mix(alb, vec3(0.52, 0.50, 0.46) * (0.7 + 0.4 * q.r), halo * 0.55);                         // waxy
	alb = mix(alb, mix(vec3(0.11, 0.045, 0.075), vec3(0.035, 0.022, 0.030), smoothstep(1.0, 2.6, frost)) * (0.7 + 0.7 * q.g), line * 0.92);  // plum
	alb *= mix(1.0, 0.55, smoothstep(0.55, 0.85, texture(noise_tex, UV * 1.3 + 0.2).r) * 0.5);       // soil
	float s = smoothstep(1.02 - snow, 1.10 - snow, q.r * 0.65 + dot(NORMAL, up_v) * 0.22 + (1.0 - n.b) * 0.4) * step(0.02, snow);
	alb = mix(alb, vec3(0.76, 0.81, 0.88), s);
	NORMAL_MAP = vec3(n.rg, 1.0); NORMAL_MAP_DEPTH = 0.75;
	ALBEDO = alb; ROUGHNESS = mix(clamp(c.a * 0.9 + 0.08, 0.35, 1.0), 0.9, s); SPECULAR = 0.38;
	AO = n.b; AO_LIGHT_AFFECT = 0.6;
}
