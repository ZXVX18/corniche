#[compute]
#version 450
// Smears every pixel along the way it moved while the shutter was open. Things that stand still in the picture, like your own car, stay sharp.
layout(local_size_x = 8, local_size_y = 8) in;
layout(set = 0, binding = 0) uniform sampler2D picture;
layout(set = 0, binding = 1) uniform sampler2D velocity;
layout(set = 0, binding = 2) uniform sampler2D depth;
layout(rgba16f, set = 0, binding = 3) uniform restrict writeonly image2D result;
layout(push_constant, std430) uniform Params {
	mat4 back;      // from this picture to the last one, for the sky, which has no velocity of its own
	vec2 size;
	float share;    // part of the frame the shutter is open
	float copy;     // second pass: only copy. Otherwise below zero, another number every frame
} p;

const int TAPS = 9;
const float LIMIT = 0.035;  // longest smear, in pictures

vec2 way(vec2 uv, float z) {
	vec2 v = textureLod(velocity, uv, 0.0).xy;
	if (z <= 0.0 || v.x < -0.99) {
		vec4 was = p.back * vec4(uv * 2.0 - 1.0, 0.0, 1.0);
		v = uv - (was.xy / was.w * 0.5 + 0.5);
	}
	v *= p.share;
	float far = length(v);
	return far > LIMIT ? v * LIMIT / far : v;
}

void main() {
	ivec2 at = ivec2(gl_GlobalInvocationID.xy);
	if (any(greaterThanEqual(at, ivec2(p.size)))) return;
	vec2 uv = (vec2(at) + 0.5) / p.size;
	vec4 here = textureLod(picture, uv, 0.0);
	if (p.copy > 0.5) { imageStore(result, at, here); return; }
	float z = textureLod(depth, uv, 0.0).r;
	vec2 v = way(uv, z);
	float len = length(v * p.size);
	if (len < 0.75) { imageStore(result, at, here); return; }
	float shift = fract(52.9829189 * fract(dot(vec2(at) - p.copy * 5.588238, vec2(0.06711056, 0.00583715)))) - 0.5;
	vec4 sum = here;
	float all = 1.0;
	for (int i = 0; i < TAPS; i++) {
		vec2 q = clamp(uv + v * ((float(i) + 0.5 + shift) / float(TAPS) - 0.5), vec2(0.0), vec2(1.0));
		float zq = textureLod(depth, q, 0.0).r;
		// something nearer that moves less must not bleed into the street behind it
		float w = zq > z * 1.08 + 1e-5 ? smoothstep(0.3, 1.0, length(way(q, zq) * p.size) / len) : 1.0;
		sum += min(textureLod(picture, q, 0.0), vec4(40.0)) * w;
		all += w;
	}
	imageStore(result, at, vec4(sum.rgb / all, here.a));
}
