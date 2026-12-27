shader_type spatial;
// Loose items, bolts, skillet, quiver.
#include "res://arms/shaders/surface.gdshaderinc"

varying flat float v_wax;        // UV2.y 3: taut wet skin that lets light through (berries, lenses), 4: waxy leaves

void vertex() {
	COLOR.rgb = to_linear(COLOR.rgb);
	v_layer = floor(UV2.x + 0.5);
	v_wax = UV2.y > 2.5 && UV2.y < 4.5 ? (UV2.y < 3.5 ? 1.0 : 0.55) : 0.0;
	v_extra = CUSTOM0;
	v_at = VERTEX;
	// The shadow map is coarse next to a pan or a spool: cast from a little lower, on the snow and not in patches on itself.
	if (IN_SHADOW_PASS) VERTEX -= inverse(mat3(MODEL_MATRIX)) * vec3(0.0, 0.018, 0.0);
}

void fragment() {
#include "res://arms/shaders/surface_fragment.gdshaderinc"
	// Everything out here lies on snow, which throws light at it from below and from all sides; the ambient light knows
	// nothing of that, and dark things would be holes in the picture. Bare metal has only a black sky to mirror.
	ALBEDO *= mix(1.7, 1.0, smoothstep(0.02, 0.55, dot(ALBEDO, vec3(0.3, 0.59, 0.11))));
	METALLIC *= 0.6;
	// What is smooth keeps its own colour under a thin dusting of rime, and a frozen berry lets some of the light through.
	float bloom = v_wax * v_wax * (0.05 + 0.34 * smoothstep(0.50, 0.95, patchy)) * step(0.01, frost);
	ALBEDO = mix(ALBEDO, mix(COLOR.rgb * mix(0.5, 1.0, ao), vec3(0.60, 0.65, 0.70), bloom), min(v_wax * 1.8, 1.0));
	ALBEDO.r *= 1.0 + 0.25 * v_wax * v_wax * step(COLOR.g * 3.0, COLOR.r);     // light goes into a berry and comes out red
	ROUGHNESS = mix(ROUGHNESS, 0.17 + 1.2 * bloom, v_wax);
	BACKLIGHT = COLOR.rgb * (0.55 * v_wax * v_wax);
}
