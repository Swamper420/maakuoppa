#[compute]
#version 450
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0) uniform sampler2DArray src;
layout(rgba16f, set = 0, binding = 1) uniform restrict writeonly image2D dst;
void main() {
	ivec3 s = textureSize(src, 0); ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (g.x >= s.x * s.z || g.y >= s.y) return;
	imageStore(dst, g, texelFetch(src, ivec3(g.x % s.x, g.y, g.x / s.x), 0));
}
