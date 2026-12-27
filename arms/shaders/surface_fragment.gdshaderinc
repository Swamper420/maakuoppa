// Body of fragment() for both shaders.
	vec4 detail = texture(surface_detail, vec3(UV, v_layer));
	vec3 grain = texture(surface_color, vec3(UV, v_layer)).rgb;
	vec4 ink = texture(surface_print, v_extra.xy);
	float ao = COLOR.a;
	vec3 paint = COLOR.rgb * grain * 2.0 * (0.94 + 0.12 * detail.a);
	float metal = v_extra.w;
	float rough = clamp(detail.b, 0.08, 1.0);
	float printed = clamp(ink.a * v_extra.z, 0.0, 1.0);
	paint = mix(paint, ink.rgb * (0.72 + 0.56 * grain.g), printed);
	rough = mix(rough, 0.52 + 0.3 * (detail.b - 0.5), printed);
	metal *= 1.0 - printed;
	vec2 slope = (detail.rg * 2.0 - 1.0) * (1.0 - 0.5 * printed);
	// Rime sits where nothing rubs it off: in corners, in the low parts of the grain, in patches.
	float patchy = texture(surface_detail, vec3(v_at.xz * 3.1 + v_at.y * 2.3, 13.0)).a;
	float hollow = (1.0 - ao) * 1.25 + (0.5 - detail.a) * 0.75;
	float ice = smoothstep(0.40, 1.05, hollow + patchy * 0.75 + frost * 0.55 - 0.55) * step(0.01, frost);
	paint = mix(paint, vec3(0.60, 0.65, 0.70), ice * 0.62);
	rough = mix(rough, 0.86, ice);
	metal *= 1.0 - ice;
	NORMAL = normalize(NORMAL + TANGENT * slope.x + BINORMAL * slope.y);
	ALBEDO = paint * mix(0.42, 1.0, ao);
	METALLIC = metal;
	ROUGHNESS = rough;
	SPECULAR = 0.42;
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
