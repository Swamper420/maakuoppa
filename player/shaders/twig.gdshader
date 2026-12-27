shader_type spatial;
// Birch twig between the teeth: pale bark with dark lenticels, a dark hollow at the end. UV: x around, y along (metres).
render_mode cull_back, diffuse_burley, depth_draw_opaque;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying float end;
void vertex() { end = COLOR.r; }
void fragment() {
	vec4 n = texture(noise_tex, vec2(UV.x * 0.5, UV.y * 9.0)), m = texture(noise_tex, vec2(UV.x, UV.y * 34.0) + 0.4);
	vec3 bark = mix(vec3(0.21, 0.135, 0.095), vec3(0.56, 0.52, 0.46), smoothstep(0.30, 0.66, n.r));       // brown young bark, paper peeling through
	float slit = smoothstep(0.70, 0.80, texture(noise_tex, vec2(UV.x * 0.25, UV.y * 30.0) + 0.7).r);
	bark = mix(bark, vec3(0.060, 0.042, 0.034), slit * 0.8) * (0.8 + 0.4 * m.b);
	vec3 cut = mix(vec3(0.33, 0.26, 0.17) * (0.8 + 0.3 * m.b), vec3(0.006), smoothstep(0.62, 0.70, end));    // rim, then the hole
	ALBEDO = end > 0.01 ? cut : bark;
	ALPHA = 1.0;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(0.0, (n.r - 0.5), (m.r - 0.5), 0.0)).xyz * 0.35 * step(end, 0.01));
	ROUGHNESS = mix(0.55, 0.9, n.r); SPECULAR = 0.35;
}
