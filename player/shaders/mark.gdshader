shader_type spatial;
// aid/outline: a rim of frost light on something within reach.
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() { ALBEDO = vec3(0.16, 0.20, 0.24); ALPHA = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 1.6) * 0.8 + 0.10; }
