shader_type spatial;
// The snow over his face: a lumpy shell with a gap in front. UV is the direction (yaw, elevation) from the head.
render_mode cull_disabled, diffuse_lambert_wrap, specular_disabled;
uniform float cover = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
varying vec3 dir;
varying float lump;

float lumps(vec3 d) {
	vec3 w = abs(d); w /= w.x + w.y + w.z;
	return textureLod(noise_tex, d.yz * 0.33 + 0.1, 1.0).r * w.x + textureLod(noise_tex, d.xz * 0.33 + 0.4, 1.0).r * w.y + textureLod(noise_tex, d.xy * 0.33 + 0.7, 1.0).r * w.z;
}
float radius(vec3 d) { return 0.33 + 0.16 * (lumps(d) - 0.5) + 0.10 * abs(d.x); }

void vertex() {
	dir = VERTEX;
	vec3 t1 = normalize(cross(VERTEX, vec3(0.03, 1.0, 0.07))), t2 = cross(VERTEX, t1);
	float e = 0.09, r = radius(VERTEX);
	vec3 pa = normalize(VERTEX + t1 * e), pb = normalize(VERTEX + t2 * e);
	vec3 p = VERTEX * r; pa *= radius(pa); pb *= radius(pb);
	vec3 n = normalize(cross(pa - p, pb - p));
	NORMAL = dot(n, VERTEX) > 0.0 ? -n : n;
	VERTEX = p;
	lump = lumps(dir);
}
void fragment() {
	vec3 d = normalize(dir);
	float yaw = atan(d.x, -d.z), el = asin(clamp(d.y, -1.0, 1.0));
	vec4 n = texture(noise_tex, vec2(yaw, el) * 0.55), m = texture(noise_tex, vec2(yaw, el) * 2.3);
	// the gap: a slot he keeps free with his breath, narrowing with every armful
	float w = mix(2.9, 0.80, smoothstep(0.0, 0.9, cover)), lowr = mix(-1.3, -0.17, smoothstep(0.0, 0.55, cover)), upr = mix(1.7, 0.27, smoothstep(0.25, 1.0, cover));
	float jag = (n.r - 0.5) * 0.50 + (m.r - 0.5) * 0.16;
	float s = max(abs(yaw) - w, max(lowr - el, el - upr)) + jag;
	if (s < 0.0) discard;
	float edge = smoothstep(0.0, 0.16, s);
	vec3 snow = vec3(0.80, 0.85, 0.93) * (0.72 + 0.4 * m.r);
	ALBEDO = snow * mix(1.0, 0.34, edge);          // inside the drift it is dark; the lip catches the moon
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((m.r - 0.5) * 0.7, (m.g - 0.5) * 0.7, (n.g - 0.5) * 0.7, 0.0)).xyz);
	ROUGHNESS = 1.0;
	AO = mix(1.0, 0.45, edge); AO_LIGHT_AFFECT = 0.6;
}
