shader_type spatial;
// Trees near the eye, built from cards with scanned twigs. From biathlon-vr (MIT, same author), with wind and lidar of this game.
// COLOR: light that reaches this part of the crown, sway, 1 on needles and 0 on bark, thickness of a snow pillow or 0.
// INSTANCE_CUSTOM: snow load, hue, kind, spare.
// bake_mode writes the impostors of world/test/bake_trees.gd instead of shading.
render_mode specular_disabled, cull_disabled;
#include "res://atmosphere/lidar.gdshaderinc"
global uniform vec4 atmo_wind;

uniform sampler2D branch_color : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D branch_shape : filter_linear_mipmap, repeat_enable;
uniform int bake_mode = 0;
uniform vec3 bake_right = vec3(1., 0., 0.);

varying vec3 world;
varying flat vec4 tree;
varying float leaf;
varying float melt;
varying float pillow;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	if (bake_mode == 0) {
		float tall = length(MODEL_MATRIX[1].xyz);
		float phase = root.x * .31 + root.z * .23;
		float speed = atmo_wind.z;
		float along = dot(root.xz, atmo_wind.xy) - atmo_wind.w;
		float gust = .55 + .45 * sin(along * .11) + .35 * sin(TIME * 1.1 + phase) + .15 * sin(TIME * 2.3 + phase * 2.7);
		// A crown of 15 m moves about a foot in a fresh breeze.
		float lean = gust * speed * speed * .0011 * tall * .066 * VERTEX.y * VERTEX.y;
		float flutter = sin(TIME * 3.1 + phase * 4.1 + VERTEX.x * 21. + VERTEX.y * 13.) * COLOR.g * min(speed, 14.);
		vec3 at = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
		at.xz += atmo_wind.xy * lean;
		at.y += flutter * .0022 * tall * .1;
		// Turned and scaled, never sheared: the transpose undoes the turn.
		vec3 back = (at - root) * mat3(MODEL_MATRIX);
		VERTEX = back / vec3(dot(MODEL_MATRIX[0].xyz, MODEL_MATRIX[0].xyz), tall * tall, dot(MODEL_MATRIX[2].xyz, MODEL_MATRIX[2].xyz));
		world = at;
	} else {
		world = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
	}
	tree = INSTANCE_CUSTOM;
	pillow = COLOR.a;
}

void fragment() {
	if (bake_mode > 0 && world.y < NODE_POSITION_WORLD.y - .012) {
		discard;
	}
	vec4 needles = texture(branch_color, UV);
	vec3 shape = texture(branch_shape, UV).rgb;
	leaf = COLOR.b;
	float load = bake_mode > 0 ? .5 : tree.x;
	vec3 normal = normalize(NORMAL);
	// Snow lies on the upper side only.
	vec3 up = (VIEW_MATRIX * vec4(0., 1., 0., 0.)).xyz;
	float level = dot(normal, up);
	float edge = mix(.80, .42, load);
	float snow = smoothstep(edge - .07, edge + .07, shape.b) * smoothstep(.08, .34, level) * leaf;
	float alpha = max(needles.a, snow);
	if (pillow > .01) {
		// The rim of a pillow frays: snow holds longest where the needles are dense.
		float fray = texture(branch_shape, UV * vec2(3., 2.3)).b * .5 + shape.b * .5;
		snow = smoothstep(.0, .10, pillow - mix(.86, .34, load) + (fray - .40) * .75);
		alpha = snow;
	}
	vec3 slope = vec3(shape.xy * 2. - 1., 0.);
	vec3 bent = normalize(normal + (TANGENT * slope.x + BINORMAL * slope.y) * mix(.9, pillow > .01 ? .30 : .75, leaf) * (FRONT_FACING ? 1. : -1.));
	float mip = textureQueryLod(branch_color, UV).x;
	// Thin needles fade out in smaller mipmaps. Keep their coverage.
	alpha *= 1. + max(0., mip) * .28;

	if (leaf < .5 && bake_mode == 0) {
		needles.rgb = mix(needles.rgb, vec3(dot(needles.rgb, vec3(.33))), .45);
	}
	vec3 color = needles.rgb * mix(vec3(.74, .86, .96), vec3(1.02, .96, .84), tree.y);
	color = mix(color * mix(1., .85, leaf), vec3(.83, .84, .85), snow);
	if (bake_mode == 0) {
		// A branch right in front of the face must not shut out the view.
		float near_ = length(VERTEX);
		if (near_ < .95 && leaf > .5) {
			alpha *= step(fract(52.9829 * fract(dot(floor(FRAGCOORD.xy), vec2(.06711, .00584)))), smoothstep(.40, .95, near_));
		}
	}
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = .42;
	ALPHA_ANTIALIASING_EDGE = .25;
	ALPHA_TEXTURE_COORDINATE = UV * vec2(textureSize(branch_color, 0));
	NORMAL = bent;
	// Overcast light comes from above: a pillow is bright on its back and grey towards its hem.
	AO = COLOR.r * mix(1., clamp(.30 + .70 * dot(bent, up), 0., 1.) * (pillow > .01 ? .62 + .38 * smoothstep(.15, .7, pillow) : 1.), snow);
	AO_LIGHT_AFFECT = .30;
	melt = snow;
	if (bake_mode == 0) {
		ALBEDO = color;
		if (leaf < .5) {
			EMISSION = lidar_glow(world, (INV_VIEW_MATRIX * vec4(normal, 0.)).xyz);
		}
	} else {
		ALBEDO = vec3(0.);
		AO = 0.;
		vec3 facing = (INV_VIEW_MATRIX * vec4(bent, 0.)).xyz;
		vec3 data = vec3(dot(facing, bake_right) * .5 + .5, facing.y * .5 + .5, clamp((pillow > .01 ? .95 : shape.b * .9) * smoothstep(-.05, .35, level) * leaf, 0., 1.));
		vec3 plain = needles.rgb * mix(.45, 1., COLOR.r);
		EMISSION = bake_mode == 1 ? plain : pow(data, vec3(2.2));
	}
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	// Needles let light around and through them. Snow barely does.
	float soft = mix(.35, .08, max(melt, 1. - leaf));
	float lit = max(0., (facing + soft) / (1. + soft));
	float through = pow(max(dot(-VIEW, LIGHT), 0.), 4.) * .35 * leaf * (1. - melt);
	DIFFUSE_LIGHT += (lit + through) * ATTENUATION * LIGHT_COLOR / PI;
}
