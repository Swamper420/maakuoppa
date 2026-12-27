shader_type spatial;
// Every solid part of every machine. COLOR.rgb albedo (sRGB), COLOR.a woven carbon, UV metres, UV2 metallic and roughness,
// CUSTOM0: r lamp, g dent, b takes frost, a worn edge. wear.png: r scuffs, g frozen droplets, b brushed, a frost clumps.

uniform sampler2D wear : repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec3 lamp_color : source_color = vec3(1.0, 0.05, 0.02);
uniform float frost_amount = 0.55;
instance uniform float lamp = 1.0;          // optics or searchlight
instance uniform float dent = 0.0;
instance uniform float soot = 0.0;          // oil and smoke on a wreck
instance uniform float seed = 0.0;

varying vec4 more;
varying vec3 up_view;

void vertex() {
	COLOR.rgb = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	more = CUSTOM0;
	TANGENT = normalize(cross(abs(NORMAL.y) < 0.9 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0), NORMAL));
	BINORMAL = cross(NORMAL, TANGENT);
}

void fragment() {
	vec3 n = NORMAL;
	if (dent > 0.01 && more.g > 0.02) {
		// skinning moved the plate but not its normals
		vec3 g = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
		g *= sign(dot(g, NORMAL));
		n = normalize(mix(n, g, 0.85));
	}
	vec3 up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec2 uv = UV + seed;
	vec4 fine = texture(wear, uv * 2.6);
	vec4 broad = texture(wear, uv * 0.9 + 0.37);
	vec3 paint = COLOR.rgb;
	float metal = UV2.x;
	float rough = UV2.y;
	float carbon = COLOR.a;
	if (carbon > 0.01) {
		// 2x2 twill, tows 2.6 mm wide, fading to its mean before it can shimmer
		vec2 w = UV / 0.0026;
		float px = max(length(dFdx(w)), length(dFdy(w)));
		float near = 1.0 - smoothstep(0.35, 0.95, px);
		vec2 c = floor(w);
		float over = step(2.0, mod(c.x + c.y, 4.0));
		vec2 f = fract(w) - 0.5;
		// each tow is a bundle of fibres lying one way: light runs across it, not along it
		vec2 round_tow = over > 0.5 ? vec2(0.0, f.y) : vec2(f.x, 0.0);
		float gap = smoothstep(0.30, 0.50, over > 0.5 ? abs(f.y) : abs(f.x));
		n = normalize(n + (TANGENT * round_tow.x + BINORMAL * round_tow.y) * 0.75 * near * carbon);
		paint *= mix(1.0, (over > 0.5 ? 1.45 : 0.62) * (1.0 - 0.6 * gap), near * carbon);
		rough = clamp(rough + (fine.r - 0.4) * 0.22, 0.2, 0.95);
		// scratches show the grey resin beneath
		float cut = smoothstep(0.80, 0.97, fine.b * 0.62 + broad.r * 0.52);
		paint = mix(paint, vec3(0.055), cut * 0.7);
		rough = mix(rough, 0.72, cut);
	} else if (metal > 0.3) {
		rough = clamp(rough + (fine.b - 0.5) * 0.28 + (broad.r - 0.4) * 0.25, 0.16, 0.92);
		paint *= 0.72 + 0.45 * fine.b;
	} else {
		paint *= 0.75 + 0.4 * broad.r;
		rough = clamp(rough + (fine.r - 0.5) * 0.2, 0.15, 1.0);
	}
	// worn edges
	float worn = smoothstep(0.35, 0.8, more.a * 0.7 + broad.r * 0.5 - 0.15) * step(0.01, more.a);
	paint = mix(paint, vec3(0.16, 0.16, 0.17), worn * 0.5);
	paint *= 1.0 - 0.6 * soot * smoothstep(0.25, 0.7, broad.a);
	// rime grows on what faces the sky, and thinly in every droplet
	float level = dot(n, up);
	float grow = more.b * frost_amount * (1.0 - 0.6 * soot);
	float rime = smoothstep(0.42, 0.95, level * 0.75 + fine.a * 0.45 + broad.g * 0.30 + (grow - 0.5) * 0.9 - 0.12);
	rime = max(rime * step(0.02, more.b), smoothstep(0.45, 0.9, fine.g) * grow * 0.55);
	paint = mix(paint, vec3(0.62, 0.66, 0.70), rime * 0.85);
	rough = mix(rough, 0.92, rime);
	metal *= 1.0 - rime;
	if (more.r > 0.01) {
		paint = vec3(0.01);
		rough = 0.12;
		float face = clamp(dot(n, VIEW), 0.0, 1.0);
		EMISSION = lamp_color * lamp * more.r * (0.35 + 2.4 * face * face);
	}
	NORMAL = n;
	ALBEDO = paint;
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.5;
}
