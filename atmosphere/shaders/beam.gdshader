shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled, fog_disabled;
// Light of a searchlight in cold air. The path of each eye's ray through the cone is solved exactly and sampled five times,
// so the volume has true depth. Unit cone along -Z, apex in the origin; both windings are in the mesh, COLOR.r 1 = inside out.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable, hint_default_white;
uniform float air = 0.05;               // how much the air shows light
uniform float haze = 0.01;
uniform vec3 drift = vec3(0.0);
varying flat vec3 apex;
varying flat vec3 axis;
varying flat vec4 beam;                 // tan, range, ground height, strength
varying vec3 at;

void vertex() {
	apex = MODEL_MATRIX[3].xyz;
	float range = length(MODEL_MATRIX[2].xyz);
	axis = -MODEL_MATRIX[2].xyz / max(range, 1e-3);
	beam = vec4(length(MODEL_MATRIX[0].xyz) / max(range, 1e-3), range, INSTANCE_CUSTOM.x, INSTANCE_CUSTOM.y);
	vec3 d = INV_VIEW_MATRIX[3].xyz - apex;
	float z = dot(d, axis);
	bool inside = z > -0.3 && z < range + 0.5 && length(d - axis * z) < max(z, 0.0) * beam.x + 0.25;
	if (beam.w <= 0.0 || inside != (COLOR.r > 0.5)) VERTEX = vec3(0.0);
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 eye = CAMERA_POSITION_WORLD + (INV_VIEW_MATRIX * vec4(EYE_OFFSET, 0.0)).xyz;
	vec3 r = normalize(at - eye), o = eye - apex;
	float k2 = 1.0 + beam.x * beam.x, dz = dot(r, axis), oz = dot(o, axis);
	float a = 1.0 - k2 * dz * dz, b = dot(r, o) - k2 * dz * oz, c = dot(o, o) - k2 * oz * oz;
	float q = b * b - a * c, t0 = 0.0, t1 = 0.0;
	if (q > 0.0 && abs(a) > 1e-5) {
		float s = sqrt(q), u0 = (-b - s) / a, u1 = (-b + s) / a;
		t0 = min(u0, u1); t1 = max(u0, u1);
		bool f0 = oz + t0 * dz > 0.0, f1 = oz + t1 * dz > 0.0;      // the other half of the double cone does not exist
		if (f0 && !f1) { t1 = t0; t0 = -1e4; } else if (!f0 && f1) { t0 = t1; t1 = 1e4; } else if (!f0) { t1 = t0; }
	}
	// ends: lamp, range, ground
	float ta = -oz / dz, tb = (beam.y - oz) / dz;
	t0 = max(t0, min(ta, tb)); t1 = min(t1, max(ta, tb));
	t0 = max(t0, 0.05);
	if (abs(r.y) > 1e-4) {
		float tg = (beam.z - eye.y) / r.y;
		if (r.y < 0.0) t1 = min(t1, max(tg, 0.0)); else t0 = max(t0, tg);
	}
	float sum = 0.0, seg = max(t1 - t0, 0.0);
	for (int i = 0; i < 5; i++) {
		float t = t0 + seg * (float(i) + 0.5) / 5.0;
		vec3 p = eye + r * t, d = p - apex;
		float z = max(dot(d, axis), 0.05), e = clamp(1.0 - length(d - axis * z) / (z * beam.x), 0.0, 1.0);
		vec3 w = p + drift;
		float n = textureLod(noise_tex, w.xz * 0.11 + w.y * 0.07, 1.0).b * 0.6 + textureLod(noise_tex, vec2(w.x + w.z, w.y * 1.3) * 0.23, 1.0).b * 0.4;
		sum += e * e * (3.0 - 2.0 * e) / (z + 1.0) * (0.35 + 1.3 * n) * (1.0 - smoothstep(0.75, 1.0, z / beam.y)) * exp(-t * haze);
	}
	float forward = 1.0 + 1.6 * pow(max(dot(-r, axis), 0.0), 6.0);        // ice scatters mostly straight on: looking into it hurts
	ALBEDO = vec3(1.6, 1.8, 2.0);
	ALPHA = clamp(sum * seg / 5.0 * air * beam.w * forward * 2.0, 0.0, 0.85);
}
