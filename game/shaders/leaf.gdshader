shader_type spatial;
render_mode cull_disabled, diffuse_burley;
// Palm fronds: vertex colour r = sway weight, g = phase, b = dryness. Light glows through from behind.
global uniform float wind;
varying vec3 tone;

void vertex() {
	float t = TIME * 1.3 + COLOR.g * 6.283;
	float s = COLOR.r * wind;
	VERTEX += vec3(sin(t) * 0.16 + sin(t * 2.7) * 0.05, sin(t * 1.7 + 1.0) * 0.12, cos(t * 0.8) * 0.13) * s;
	tone = mix(mix(vec3(0.045, 0.085, 0.022), vec3(0.085, 0.125, 0.030), COLOR.g), vec3(0.20, 0.135, 0.065), COLOR.b);
	NORMAL = normalize(NORMAL + vec3(0.0, 0.6, 0.0));
}

void fragment() {
	ALBEDO = tone * mix(0.8, 1.15, UV.y);
	ROUGHNESS = 0.48;
	SPECULAR = 0.4;
	BACKLIGHT = tone * vec3(1.6, 1.5, 0.55);
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
