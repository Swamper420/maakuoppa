// Searchlights, for things without real lighting (flakes, powder). Fed by beams.gd.
uniform vec4 spot_at[4];                // xyz, range
uniform vec4 spot_dir[4];               // xyz, cosine of the half angle
uniform int spot_count = 0;

float spots(vec3 p) {
	float s = 0.0;
	for (int i = 0; i < spot_count; i++) {
		vec3 d = p - spot_at[i].xyz;
		float l = max(length(d), 0.4), c = dot(d / l, spot_dir[i].xyz);
		s += smoothstep(spot_dir[i].w, mix(spot_dir[i].w, 1.0, 0.45), c) * (1.0 - smoothstep(0.7, 1.0, l / spot_at[i].w)) * min(9.0 / l, 1.6);
	}
	return s;
}
