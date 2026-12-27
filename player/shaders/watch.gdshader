shader_type spatial;
// Wrist watch and strap thermometer. COLOR.g: part (0 steel, 1 leather, 2 watch dial, 3 thermometer dial, 4 lumed hand, 5 needle), COLOR.r: which
// angle turns it (0 none, 1 hours, 2 minutes, 3 seconds, 4 thermometer) about its own pivot (UV2 = pivot x, z; axis +Y).
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
uniform sampler2D dial : filter_linear_mipmap_anisotropic;
uniform sampler2D leather : repeat_enable, filter_linear_mipmap;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec4 turn = vec4(0.0);           // hours, minutes, seconds, needle, radians clockwise
uniform mat3 tilt = mat3(1.0);            // the thermometer sits further round the wrist
uniform float flip = 0.0;                 // 0 left wrist, 1 right wrist: rotate 180 deg around +Y before sliding up the cuff
varying flat float part;
void vertex() {
	part = floor(COLOR.g * 10.0 + 0.5);
	int k = int(floor(COLOR.r * 10.0 + 0.5));
	if (k > 0) {
		float a = -turn[k - 1]; mat2 r = mat2(vec2(cos(a), -sin(a)), vec2(sin(a), cos(a)));
		VERTEX.xz = r * VERTEX.xz; NORMAL.xz = r * NORMAL.xz;
	}
	if (COLOR.b > 0.5) { VERTEX = tilt * (VERTEX + vec3(0.0, 0.0555, 0.0)); NORMAL = tilt * NORMAL; }
	else if (part != 1.0) VERTEX.y += 0.0535;
	if (flip > 0.5) { VERTEX.xz = -VERTEX.xz; NORMAL.xz = -NORMAL.xz; }
	VERTEX.z += 0.030;
}
void fragment() {
	vec4 n = texture(noise_tex, UV * 1.3);
	ALBEDO = vec3(0.32, 0.33, 0.34) * (0.75 + 0.4 * n.r); METALLIC = 0.9; ROUGHNESS = 0.34 + 0.30 * n.g; SPECULAR = 0.5;
	if (part == 1.0) { vec3 l = texture(leather, UV * vec2(3.0, 0.7)).rgb; ALBEDO = vec3(0.085, 0.048, 0.028) * (0.4 + l.b); METALLIC = 0.0; ROUGHNESS = 0.6; }
	else if (part == 2.0 || part == 3.0) {
		vec3 d = texture(dial, vec2(UV.x * 0.5 + (part - 2.0) * 0.5, UV.y)).rgb;
		ALBEDO = mix(vec3(0.010, 0.010, 0.010) * (0.7 + 0.8 * d.b), vec3(0.64, 0.60, 0.48), d.r);
		EMISSION = vec3(0.34, 0.54, 0.24) * d.g * d.r * 0.14;
		METALLIC = 0.0; ROUGHNESS = 0.5;
	} else if (part == 4.0) { ALBEDO = vec3(0.62, 0.62, 0.50); METALLIC = 0.0; EMISSION = vec3(0.34, 0.54, 0.24) * 0.16; ROUGHNESS = 0.6; }
	else if (part == 5.0) { ALBEDO = vec3(0.62, 0.10, 0.05); METALLIC = 0.0; EMISSION = vec3(0.18, 0.025, 0.012) * 0.55; ROUGHNESS = 0.5; }
}
