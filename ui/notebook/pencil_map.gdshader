shader_type canvas_item;
// World.map_image() as a pencil drawing. R relief and contours (1 is bare paper), G forest cover, B lake.
// Forest is short upright strokes, denser where it is thick; the lake is long level strokes with a drawn shore; relief is soft shading.
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec4 pencil : source_color = vec4(0.24, 0.24, 0.24, 1.0);
uniform float px = 550.0;      // size of the drawing in pixels
uniform float unit = 1.0;      // pixels per page unit

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

void fragment() {
	vec2 p = UV * px / unit;                       // page units
	float tooth = (texture(grain, p / 150.0).g - 0.5) * 3.4;
	vec3 m = textureLod(TEXTURE, UV, 0.0).rgb;
	float lead = (1.0 - m.r) * 0.85;               // relief

	// forest: one stroke to a cell, kept or left out by the cover there
	vec2 cell = vec2(5.0, 7.0);
	vec2 q = p / cell;
	q.x += 0.5 * mod(floor(q.y), 2.0);
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	float h = hash(id);
	vec2 at = (id + 0.5 - vec2(0.5 * mod(id.y, 2.0), 0.0)) * cell / (px / unit);
	vec3 there = textureLod(TEXTURE, at, 0.0).rgb;
	float x = (f.x + (h - 0.5) * 0.45 + f.y * 0.12) * cell.x;
	float len = 0.26 + 0.18 * hash(id + 7.0);
	float stroke = smoothstep(1.05, 0.35, abs(x)) * smoothstep(len, len - 0.10, abs(f.y));
	lead += stroke * step(h * 0.85 + 0.12, there.g) * step(there.b, 0.4) * 0.40;

	// lake
	float wy = p.y + 0.8 * sin(p.x * 0.045 + 2.0 * hash(vec2(floor(p.y / 9.0), 3.0)));
	float level = smoothstep(0.75, 0.25, abs(fract(wy / 9.0) - 0.5) * 9.0);
	float broken = step(0.30, hash(vec2(floor(p.x / 46.0 + 9.0 * hash(vec2(floor(wy / 9.0), 1.0))), floor(wy / 9.0))));
	float in_lake = smoothstep(0.55, 0.8, m.b);
	lead = mix(lead, level * broken * 0.30, in_lake);
	float w = max(fwidth(m.b), 0.02);
	lead = max(lead, (1.0 - smoothstep(0.0, w * 1.6, abs(m.b - 0.5))) * 0.8);

	COLOR = vec4(pencil.rgb, clamp(lead * (0.86 + tooth * 0.55), 0.0, 0.92));
}
