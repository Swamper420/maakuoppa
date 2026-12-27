shader_type spatial;
// Loose items, bolts, skillet, quiver.
#include "res://arms/shaders/surface.gdshaderinc"

void vertex() {
	COLOR.rgb = to_linear(COLOR.rgb);
	v_layer = floor(UV2.x + 0.5);
	v_extra = CUSTOM0;
	v_at = VERTEX;
}

void fragment() {
#include "res://arms/shaders/surface_fragment.gdshaderinc"
}
