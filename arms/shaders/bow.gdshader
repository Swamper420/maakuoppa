shader_type spatial;
// The Mättääjä-3000: one mesh, one draw. The ski bends with the formula of geo.gd, the string hangs between its
// tips and the nock point, small parts turn, and parts that are not fitted collapse to a point.
#include "res://arms/shaders/surface.gdshaderinc"

const float FIXED = 0.045;
const float LIMB = 0.385;
const float TILLER = 1.15;
const float BREAK_AT = 0.13;
const vec3 PROD = vec3(0.0, 0.0365, -0.525);
const float CANT = 0.10;
const vec3 TRIGGER_PIVOT = vec3(0.0, 0.028, -0.030);

uniform int parts = 1;          // bit n: group n is fitted
uniform float theta = 0.2;
uniform vec3 tip_l = vec3(-0.43, 0.04, -0.48);
uniform vec3 tip_r = vec3(0.43, 0.04, -0.48);
uniform vec3 nock = vec3(0.0, 0.062, -0.435);
uniform float hum = 0.0;
uniform float trigger = 0.0;
uniform float rod = 0.0;

vec2 arc(float s, float th) {
	vec4 a = th * pow(vec4(0.0694318442, 0.3300094782, 0.6699905218, 0.9305681558) * s / LIMB, vec4(TILLER));
	const vec4 w = vec4(0.1739274226, 0.3260725774, 0.3260725774, 0.1739274226);
	return vec2(dot(cos(a), w), dot(sin(a), w)) * s;
}

mat3 split_turn() {
	// Basis.from_euler(Vector3(0.25, -0.75, -0.62)), order YXZ
	float cx = cos(0.25), sx = sin(0.25), cy = cos(-0.75), sy = sin(-0.75), cz = cos(-0.62), sz = sin(-0.62);
	mat3 y = mat3(vec3(cy, 0.0, -sy), vec3(0.0, 1.0, 0.0), vec3(sy, 0.0, cy));
	mat3 x = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cx, sx), vec3(0.0, -sx, cx));
	mat3 z = mat3(vec3(cz, sz, 0.0), vec3(-sz, cz, 0.0), vec3(0.0, 0.0, 1.0));
	return y * x * z;
}

void vertex() {
	COLOR.rgb = to_linear(COLOR.rgb);
	v_layer = floor(UV2.x + 0.5);
	v_extra = CUSTOM0;
	v_at = VERTEX;
	int code = int(UV2.y + 0.5);
	int part = code & 15;
	int group = code >> 4;
	if (group > 0 && ((parts >> group) & 1) == 0) {
		VERTEX = vec3(0.0, 0.03, -0.1);
	} else if (part == 1) {
		float side = VERTEX.x < 0.0 ? -1.0 : 1.0;
		float s = max(abs(VERTEX.x) - FIXED, 0.0);
		float inside = min(s, LIMB);
		float a = theta * pow(inside / LIMB, TILLER);
		vec2 p = arc(inside, theta) + vec2(cos(a), sin(a)) * (s - inside);
		p.x += min(abs(VERTEX.x), FIXED);
		p += vec2(-sin(a), cos(a)) * VERTEX.z;
		mat3 turn = mat3(vec3(cos(a), 0.0, side * sin(a)), vec3(0.0, 1.0, 0.0), vec3(-side * sin(a), 0.0, cos(a)));
		vec3 q = vec3(side * p.x, VERTEX.y, p.y);
		if (((parts >> 9) & 1) == 1 && side > 0.0 && s > BREAK_AT) {
			mat3 b = split_turn();
			vec3 c = vec3(FIXED + BREAK_AT, 0.0, 0.010);
			q = c + b * (q - c);
			turn = b * turn;
		}
		mat3 lean = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(CANT), sin(CANT)), vec3(0.0, -sin(CANT), cos(CANT)));
		VERTEX = PROD + lean * q;
		NORMAL = lean * turn * NORMAL;
		TANGENT = lean * turn * TANGENT;
		BINORMAL = lean * turn * BINORMAL;
	} else if (part == 2) {
		// x: -1 left tip .. 0 nock .. 1 right tip, y up, z across
		float t = abs(VERTEX.x);
		vec3 end = VERTEX.x < 0.0 ? tip_l : tip_r;
		vec3 along = normalize(end - nock);
		vec3 up = vec3(0.0, 1.0, 0.0);
		up = normalize(up - along * dot(up, along));
		vec3 across = cross(along, up);
		if (VERTEX.x < 0.0) { across = -across; }
		vec3 at = mix(nock, end, t);
		// round the corner at the nock a little
		at.z -= (1.0 - smoothstep(0.0, 0.05, t)) * 0.0025 * clamp(rod / 0.2, 0.0, 1.0);
		at.z += hum * sin(t * 3.14159 * 2.0);
		mat3 frame = mat3(VERTEX.x < 0.0 ? -along : along, up, across);
		VERTEX = at + up * VERTEX.y + across * VERTEX.z;
		NORMAL = normalize(frame * NORMAL);
		TANGENT = normalize(frame * TANGENT);
		BINORMAL = normalize(frame * BINORMAL);
	} else if (part == 3) {
		float a = -trigger * 0.24;
		mat3 turn = mat3(vec3(1.0, 0.0, 0.0), vec3(0.0, cos(a), sin(a)), vec3(0.0, -sin(a), cos(a)));
		VERTEX = TRIGGER_PIVOT + turn * (VERTEX - TRIGGER_PIVOT);
		NORMAL = turn * NORMAL;
		TANGENT = turn * TANGENT;
		BINORMAL = turn * BINORMAL;
	} else if (part == 4) {
		VERTEX.y += trigger * 0.007;
	} else if (part == 5) {
		VERTEX.z += rod * 0.45;
	}
}

void fragment() {
#include "res://arms/shaders/surface_fragment.gdshaderinc"
}
