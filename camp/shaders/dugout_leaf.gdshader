shader_type spatial;
render_mode ambient_light_disabled, cull_disabled, specular_disabled;
// Spruce twigs between the poles, on the floor and in the bunk.
uniform sampler2D branch : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 openings = vec2(0.0);
uniform float lamp = 1.0;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.72, 0.42);
uniform vec3 sky_color = vec3(0.115, 0.15, 0.21);
varying vec3 baked;
varying float rime;

void vertex() {
	baked = CUSTOM0.xyz;
	rime = CUSTOM0.w;
}

void fragment() {
	vec4 t = texture(branch, UV);
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	vec3 c = t.rgb * COLOR.rgb;
	c = mix(c, vec3(0.55, 0.6, 0.66), rime * smoothstep(0.02, 0.10, t.g) * 0.8);
	vec3 inside = lamp_color * baked.x * lamp + sky_color * (baked.y * openings.x + baked.z * openings.y);
	inside += (sky_color * 0.050 + lamp_color * 0.055 * lamp) * COLOR.a;
	ALBEDO = c;
	EMISSION = c * inside;
}

void light() {
	if (!LIGHT_IS_DIRECTIONAL) DIFFUSE_LIGHT += (0.35 + 0.65 * abs(dot(NORMAL, LIGHT))) * ATTENUATION * LIGHT_COLOR / PI;
}
