shader_type spatial;
// Trees beyond the full models. One card each, cut close to the outline of its kind and turned to the eye, showing the two nearest of the
// eight views baked from the near mesh. With cast set it faces the light and throws the shadow. From biathlon-vr (MIT, same author).
// INSTANCE_CUSTOM: snow load, hue, kind, spare.
render_mode specular_disabled, cull_disabled, skip_vertex_transform, shadows_disabled;

uniform sampler2D views_color : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D views_shape : filter_linear_mipmap, repeat_disable;
uniform bool cast = false;
uniform float near_end = 30.;     // the full models cover everything up to here
uniform float view_end = 260.;
uniform float kinds = 4.;
const float FADE = 4.;
// Half width of each kind at the top, the middle and the root, as a share of the baked cell.
uniform vec3 span[8];
uniform int row[8];

varying vec4 frames;
varying vec3 mixing; // Blend of the two views, presence, height.
varying flat vec4 tree;
varying flat float boost; // Coverage lost in small mipmaps.
varying vec3 right;
varying vec3 toward;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	int kind = int(INSTANCE_CUSTOM.z + .5);
	vec3 s = span[kind];
	if (VERTEX.z > .5) {
		// The farthest cards have no middle row.
		s.x = max(s.x, 2. * s.y - s.z);
	}
	float wide = UV.y < .5 ? mix(s.x, s.y, UV.y * 2.) : mix(s.y, s.z, UV.y * 2. - 1.);
	if (VERTEX.z > .5) {
		wide = mix(s.x, s.z, UV.y);
	}
	VERTEX.x *= wide;
	UV.x = .5 + (UV.x - .5) * wide;
	vec3 to_eye = cast ? INV_VIEW_MATRIX[2].xyz : CAMERA_POSITION_WORLD - root;
	float far = distance(CAMERA_POSITION_WORLD.xz, root.xz);
	toward = normalize(vec3(to_eye.x, 0., to_eye.z) + vec3(0., 0., 1e-5));
	right = vec3(toward.z, 0., -toward.x);
	float girth = length(MODEL_MATRIX[0].xyz);
	float tall = length(MODEL_MATRIX[1].xyz);
	float presence = cast ? 1. : smoothstep(near_end - FADE, near_end, far) * (1. - smoothstep(view_end - 14., view_end, far));
	vec3 world = root + right * VERTEX.x * girth + vec3(0., VERTEX.y * tall, 0.);
	if (presence <= 0.) {
		world = root;
	}
	VERTEX = (VIEW_MATRIX * vec4(world, 1.)).xyz;
	NORMAL = (VIEW_MATRIX * vec4(toward, 0.)).xyz;
	vec3 axis = MODEL_MATRIX[0].xyz / girth;
	float turn = fract((atan(toward.x, toward.z) - atan(-axis.z, axis.x)) / TAU + 1.) * 8.;
	float first = floor(turn);
	vec2 cell = vec2(1. / 8., 1. / kinds);
	vec2 inside = clamp(UV, .004, .996);
	float line = float(row[kind]);
	frames = vec4((vec2(mod(first, 8.), line) + inside) * cell, (vec2(mod(first + 1., 8.), line) + inside) * cell);
	mixing = vec3(smoothstep(.3, .7, turn - first), presence, 1. - UV.y);
	tree = INSTANCE_CUSTOM;
	float texels = 256. / (.52 * girth) * far * 2. / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	boost = 1. + max(0., log2(max(texels, 1.))) * .22;
}

void fragment() {
	// Most cards face near enough to one of the baked views to need only that one.
	bool single = mixing.x < .01 || mixing.x > .99 || length(VERTEX) > 150.;
	vec2 main_view = mixing.x > .5 ? frames.zw : frames.xy;
	vec4 color = texture(views_color, main_view);
	if (!single) {
		color = mix(texture(views_color, frames.xy), texture(views_color, frames.zw), mixing.x);
	}
	ALPHA = clamp(color.a * boost, 0., 1.) * mixing.y;
	ALPHA_SCISSOR_THRESHOLD = cast ? .35 : .45;
	ALPHA_ANTIALIASING_EDGE = .25;
	ALPHA_TEXTURE_COORDINATE = frames.xy * vec2(textureSize(views_color, 0));
	if (!cast) {
		vec3 shape = texture(views_shape, main_view).rgb;
		if (!single) {
			shape = mix(texture(views_shape, frames.xy).rgb, texture(views_shape, frames.zw).rgb, mixing.x);
		}
		vec2 lean = shape.xy * 2. - 1.;
		vec3 n = right * lean.x + vec3(0., lean.y, 0.) + toward * sqrt(max(.05, 1. - dot(lean, lean)));
		float edge = mix(.78, .22, tree.x);
		float snow = smoothstep(edge - .16, edge + .16, shape.b);
		vec3 needles = color.rgb / max(color.a, .3) * mix(vec3(.74, .86, .96), vec3(1.02, .96, .84), tree.y);
		ALBEDO = mix(needles, vec3(.83, .84, .85), snow);
		NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.)).xyz);
		AO = .35 + .65 * mixing.z;
		AO_LIGHT_AFFECT = .2;
	}
}

void light() {
	float lit = max(0., (dot(NORMAL, LIGHT) + .22) / 1.22);
	float through = pow(max(dot(-VIEW, LIGHT), 0.), 4.) * .15;
	DIFFUSE_LIGHT += (lit + through) * ATTENUATION * LIGHT_COLOR / PI;
}
