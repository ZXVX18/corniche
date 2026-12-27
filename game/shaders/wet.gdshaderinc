// Wet ground. Puddles are a true mirror (see world/mirror.gd), damp ground a rough one that draws lights out towards you.
global uniform sampler2D mirror : filter_linear, repeat_disable;
global uniform mat4 mirror_view;

vec3 wet_light(vec3 world, vec2 bend, float rough, float grain, vec3 n, vec3 v) {
	float f = 0.02 + 0.98 * pow(1.0 - clamp(dot(n, v), 0.0, 1.0), 5.0);
	vec4 p = mirror_view * vec4(world, 1.0);
	vec2 at = vec2(0.5, -0.5) * p.xy / p.w + 0.5 + bend;
	vec3 c = vec3(0.0);
	for (int i = 0; i < 4; i++) {
		float k = (float(i) + grain) * 0.25 - 0.5;
		c += textureLod(mirror, clamp(at + vec2(k * rough * 0.012 * float(i % 2 * 2 - 1), k * rough * 0.13), vec2(0.002), vec2(0.998)), 0.0).rgb;
	}
	return min(c * 0.25, vec3(12.0)) * f * (1.0 - 0.55 * rough);
}

float grain_at(vec2 frag) { return fract(52.9829189 * fract(dot(frag, vec2(0.06711056, 0.00583715)))); }
