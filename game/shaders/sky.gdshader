shader_type sky;
// Two photographed skies, cross-faded. Below the horizon we mirror upwards so no photo ground shows.
uniform sampler2D sky_a : filter_linear, repeat_enable;
uniform sampler2D sky_b : filter_linear, repeat_enable;
uniform float blend = 0.0;
uniform vec2 rot = vec2(0.0);   // in turns, lines each photo's sun up with the game's sun
uniform vec2 gain = vec2(1.0);
uniform float peak = 14.0;
global uniform float night;

vec3 look(sampler2D t, vec3 d, float r, float g, float cap) {
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5 + r, acos(clamp(d.y, -1.0, 1.0)) / PI);
	return min(textureLod(t, uv, 0.0).rgb * g, vec3(cap));
}

void sky() {
	vec3 d = normalize(vec3(EYEDIR.x, abs(EYEDIR.y) + 0.004, EYEDIR.z));
	float cap = AT_CUBEMAP_PASS ? 2.6 : peak;  // keep the sun glow from tinting all the bounce light orange
	vec3 c = mix(look(sky_a, d, rot.x, gain.x, cap), look(sky_b, d, rot.y, gain.y, cap), blend);
	c *= mix(vec3(1.0), vec3(0.40, 0.62, 1.15), smoothstep(0.75, 1.0, night));
	c += vec3(0.050, 0.028, 0.012) * exp(-d.y * 7.0) * smoothstep(0.6, 1.0, night);
	COLOR = EYEDIR.y < 0.0 ? c * mix(1.0, 0.25, smoothstep(0.0, 0.35, -EYEDIR.y)) : c;
}
