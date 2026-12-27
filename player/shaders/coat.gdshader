shader_type spatial;
// Pekka's clothes: fulled wool, belt leather, a brass buckle, felt boots. CUSTOM0: r layer (0 cloth 1 leather 2 metal 3 felt)/16.
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D cloth : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D leather : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float snow = 0.06;
varying flat float layer;
varying vec3 up_v;
void vertex() { layer = floor(CUSTOM0.r * 16.0); up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz; }
void fragment() {
	vec3 c = texture(cloth, UV).rgb, l = texture(leather, UV * 1.4).rgb, n = texture(noise_tex, UV * 0.21).rgb, g = texture(noise_tex, UV * 1.7).rgb;
	float lea = step(0.5, layer) * step(layer, 1.5), met = step(1.5, layer) * step(layer, 2.5), felt = step(2.5, layer);
	vec3 t = mix(c, l, lea); t = mix(t, vec3(0.5 + (g.rg - 0.5) * 0.12, 0.62), met);
	vec3 alb = COLOR.rgb * (0.45 + 0.95 * t.b);
	alb *= mix(1.0, 0.62, smoothstep(0.52, 0.80, n.r) * (1.0 - met));            // old wet, soot, resin
	alb *= mix(vec3(1.0), vec3(1.20, 1.10, 0.96), smoothstep(0.55, 0.85, n.g) * (1.0 - lea) * 0.6);
	float up = dot(NORMAL, up_v), fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	float s = smoothstep(1.02 - snow, 1.12 - snow, n.r * 0.42 + g.r * 0.26 + t.b * 0.16 + up * 0.26);
	alb = mix(alb, vec3(0.78, 0.83, 0.90) * (0.8 + 0.3 * g.b), s);
	NORMAL_MAP = vec3(mix(t.rg, vec2(0.5) + (g.rg - 0.5) * 0.6, s), 1.0); NORMAL_MAP_DEPTH = mix(0.9, 0.4, felt);
	ALBEDO = alb + COLOR.rgb * fr * 0.8 * (1.0 - lea) * (1.0 - met) * (1.0 - s);
	METALLIC = met * 0.9; ROUGHNESS = mix(mix(0.97, 0.55, lea), 0.42, met); SPECULAR = mix(0.18, 0.45, max(lea, met));
	AO = COLOR.a; AO_LIGHT_AFFECT = 0.5;
}
