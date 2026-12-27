// Scanned materials for everything in arms/. The baked meshes carry all of it per vertex:
// UV tiles of the layer, UV2.x layer, UV2.y part + 16 * group (bow only), COLOR.rgb tint (sRGB), COLOR.a baked occlusion,
// CUSTOM0 = print atlas u, v, amount of print, metalness.
// surface_color: grain around 0.5. surface_detail: slope xy, roughness, height.
uniform sampler2DArray surface_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray surface_detail : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D surface_print : source_color, hint_default_transparent, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float frost : hint_range(0.0, 1.0) = 0.55;

varying flat float v_layer;
varying vec4 v_extra;
varying vec3 v_at;

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
