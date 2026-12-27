shader_type canvas_item;
// Squared exercise-book paper. Everything in the canvas units of the control.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec4 paper : source_color = vec4(0.86, 0.84, 0.77, 1.0);
uniform vec4 rule : source_color = vec4(0.62, 0.68, 0.69, 1.0);
uniform vec2 size = vec2(1000.0, 700.0);
uniform vec2 origin = vec2(0.0);
uniform float pitch = 20.0;       // 0: plain paper
uniform float line = 0.9;

void fragment() {
	vec2 p = UV * size;
	float g = texture(grain, p / 300.0).r - 0.5;
	vec3 c = paper.rgb * (1.0 + g * 0.045);
	if (pitch > 0.0) {
		vec2 q = p - origin;
		vec2 w = max(fwidth(q), vec2(0.0001));
		vec2 d = abs(q - round(q / pitch) * pitch);
		vec2 l = clamp((vec2(line * 0.5) - d) / w + 0.5, 0.0, 1.0) * min(vec2(1.0), line / w);
		c = mix(c, rule.rgb, max(l.x, l.y) * (0.50 + g * 1.0));
	}
	COLOR = vec4(c, COLOR.a);
}
