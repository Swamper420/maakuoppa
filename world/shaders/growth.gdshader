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

void vertex() {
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
}

void fragment() {
	vec4 color = texture(growth_color, UV);
	float snow = texture(growth_shape, UV).b;
	float white = clamp(plant.z * .5 + snow * .5, 0., 1.);
	ALBEDO = mix(color.rgb * mix(.7, 1.2, plant.y), vec3(.8), white * .55);
	ALPHA = color.a * (1. + textureQueryLod(growth_color, UV).x * .12);
	AO = .5 + .5 * up_;
	ALPHA_SCISSOR_THRESHOLD = .4;
	ALPHA_ANTIALIASING_EDGE = .3;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(growth_color, 0));
}

void light() {
	DIFFUSE_LIGHT += (.35 + .65 * max(dot(NORMAL, LIGHT), 0.)) * ATTENUATION * LIGHT_COLOR / PI;
}
