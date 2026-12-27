shader_type spatial;
// Stand-in for Atmosphere's snow. COLOR: depth, litter, lost sky, crust.
render_mode specular_disabled;

void fragment() {
	ALBEDO = mix(vec3(.82), vec3(.40, .36, .31), COLOR.g * .45);
	AO = 1. - .6 * COLOR.b;
	AO_LIGHT_AFFECT = .1;
}
