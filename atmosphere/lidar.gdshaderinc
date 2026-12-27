// Where a Hunter-Killer's lidar touches a surface: thin red lines sweeping over it. Include it in any spatial shader and add
//     EMISSION += lidar_glow(world_position, world_normal);
// in fragment(). Costs two compares while no lidar runs. Owned and driven by atmosphere/beams.gd.
//   [0] xyz source, w range (0 = off)   [1] xyz forward, w half angle   [2] xyz up, w height of the sweep, rad
//   [3] x strength, y spacing of the sheets, rad, z half the number of sheets, w phase along the lines, rad
global uniform mat4 lidar_a;
global uniform mat4 lidar_b;

float _lidar_lines(mat4 l, vec3 at, vec3 normal) {
	vec3 d = at - l[0].xyz;
	float far = length(d), aa = max(far, 0.3);
	vec3 right = cross(l[1].xyz, l[2].xyz);
	float f = dot(d, l[1].xyz), r = dot(d, right), u = dot(d, l[2].xyz);
	float az = atan(r, f), el = atan(u, length(vec2(f, r)) + 1e-4) - l[2].w;
	// sheets of light: lines that run across everything in front of the machine
	float s = el / l[3].y, w = fwidth(s) + 1e-5;
	float a = (az + l[3].w) / 0.035, wa = fwidth(a) + 1e-5;     // before any test: derivatives need the whole quad
	float n = clamp(round(s), -l[3].z, l[3].z), thin = 0.0045 / (aa * l[3].y), width = max(thin, w * 0.9);
	float line = (1.0 - smoothstep(0.0, width, abs(s - n))) * min(thin / width * 1.6, 1.0);
	// the scan is made of pulses: faint steps along the lines where they are close
	line *= mix(0.65, 0.35 + 0.65 * smoothstep(0.18, 0.30, abs(fract(a) - 0.5)), clamp(1.0 - wa * 2.0, 0.0, 1.0));
	float side = 1.0 - smoothstep(l[1].w * 0.93, l[1].w, abs(az));
	float facing = clamp(dot(normal, -d / aa) * 1.4 + 0.12, 0.0, 1.0);
	return line * side * facing * clamp(1.0 - far / max(l[0].w, 0.01), 0.0, 1.0) * l[3].x;
}

vec3 lidar_glow(vec3 at, vec3 normal) {
	float k = 0.0;
	if (lidar_a[0].w > 0.0) k += _lidar_lines(lidar_a, at, normal);
	if (lidar_b[0].w > 0.0) k += _lidar_lines(lidar_b, at, normal);
	return vec3(1.0, 0.09, 0.045) * k;
}
