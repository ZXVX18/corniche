shader_type spatial;
render_mode cull_disabled;
// Awnings (striped) and washing. COLOR.r/g pick the colours.
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform bool striped = true;

vec3 dye(float k) {
	int i = int(k * 6.99);
	vec3 c[7] = vec3[](vec3(0.42, 0.07, 0.05), vec3(0.05, 0.20, 0.20), vec3(0.55, 0.30, 0.06), vec3(0.08, 0.14, 0.30), vec3(0.12, 0.24, 0.10), vec3(0.46, 0.16, 0.10), vec3(0.60, 0.57, 0.50));
	return c[i];
}

void fragment() {
	vec3 base = dye(COLOR.r);
	if (striped) {
		base = mix(dye(COLOR.r * 0.8), vec3(0.62, 0.57, 0.47), step(0.5, fract(UV.x / 0.48)));
	} else {
		base = mix(base, vec3(0.62, 0.62, 0.60), step(0.55, COLOR.g));
	}
	base *= mix(0.72, 1.08, texture(noise_tex, UV * 0.35).r);
	ALBEDO = base;
	// threads, seen from close by only
	vec2 weave = sin(UV * vec2(900.0, 900.0)) * smoothstep(0.004, 0.0008, fwidth(UV.x) + fwidth(UV.y));
	vec2 sag = vec2(texture(noise_tex, UV * 0.9).r, texture(noise_tex, UV.yx * 0.9 + 0.3).r) - 0.5;
	NORMAL = normalize(NORMAL + TANGENT * (weave.x * 0.12 + sag.x * 0.35) + BINORMAL * (weave.y * 0.12 + sag.y * 0.35));
	ROUGHNESS = mix(0.80, 1.0, texture(noise_tex, UV * 1.7).r);
	SPECULAR = 0.2;
	BACKLIGHT = base * 0.55;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
