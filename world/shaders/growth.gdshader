shader_type spatial;
// Small plants whose tips stand out of the snow. INSTANCE_CUSTOM: column of the atlas, hue, hoar frost, spare.
render_mode specular_disabled, cull_disabled, shadows_disabled, skip_vertex_transform;
global uniform vec4 atmo_wind;
uniform sampler2D growth_color : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D growth_shape : filter_linear_mipmap, repeat_disable;
uniform float reach = 15.;
varying flat vec4 plant;
varying float presence;
varying float up_;
varying float berry;               // 1 on what is modelled, 0 on cards
varying flat vec3 skin;

void vertex() {
	vec3 NORMAL_ = NORMAL;
	vec3 root = MODEL_MATRIX[3].xyz;
	presence = 1. - smoothstep(reach * .7, reach, distance(root.xz, CAMERA_POSITION_WORLD.xz));
	vec3 at = (MODEL_MATRIX * vec4(VERTEX * vec3(1., presence, 1.), 1.)).xyz;
	float up = 1. - UV.y;
	up_ = up;
	at.xz += atmo_wind.xy * up * up * min(atmo_wind.z, 12.) * .004 * (1. + sin(TIME * 5. + root.x * 9.) * .6);
	VERTEX = (VIEW_MATRIX * vec4(at, 1.)).xyz;
	NORMAL = normalize((VIEW_MATRIX * vec4(MODEL_MATRIX[2].xyz * .4 + vec3(0., 1., 0.), 0.)).xyz);
	UV.x = (INSTANCE_CUSTOM.x + clamp(UV.x, .01, .99)) / 4.;
	plant = INSTANCE_CUSTOM;
	berry = 1. - COLOR.r;
	skin = COLOR.rgb;
	if (berry > .5) {                  // round bodies: they keep their own normals and their place on the shoot
		NORMAL = normalize((VIEW_MATRIX * vec4(mat3(MODEL_MATRIX) * NORMAL_, 0.)).xyz);
	}
}

void fragment() {
	vec4 color = texture(growth_color, UV);
	float snow = texture(growth_shape, UV).b;
	float white = clamp(plant.z * .5 + snow * .5, 0., 1.);
	ALBEDO = mix(color.rgb * mix(.7, 1.2, plant.y), vec3(.8), white * .55);
	ALPHA = color.a * (1. + textureQueryLod(growth_color, UV).x * .12);
	AO = .5 + .5 * up_;
	if (berry > .5) {
		ALPHA = 1.;
		if (skin.g > .5) {
			// Leathery leaves: dark above, paler below, some gone red with the cold, rime along the rim.
			vec3 leaf = mix(vec3(.050, .135, .036), vec3(.210, .048, .030), step(.80, skin.b));
			ALBEDO = mix(leaf * (FRONT_FACING ? 1. : 2.) * mix(.8, 1.3, plant.y), vec3(.6), plant.z * .9 * up_);
		} else {
			// Deep red skin with frost on the upper side.
			ALBEDO = mix(vec3(.62, .020, .022), vec3(.70, .36, .38), .35 * smoothstep(.5, 1., up_));
			AO = .7 + .3 * up_;
		}
	}
	ALPHA_SCISSOR_THRESHOLD = .4;
	ALPHA_ANTIALIASING_EDGE = .3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(growth_color, 0));
}

void light() {
	DIFFUSE_LIGHT += (.35 + .65 * max(dot(NORMAL, LIGHT), 0.)) * ATTENUATION * LIGHT_COLOR / PI;
}
