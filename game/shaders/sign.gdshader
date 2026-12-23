shader_type spatial;
// Shop signs read from a 4x4 atlas drawn at start-up. COLOR.r = index / 16. They light up at night.
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
global uniform float night;
global uniform float lamp_gain;

void fragment() {
	float i = floor(COLOR.r * 16.0 + 0.5);
	vec2 cell = vec2(mod(i, 4.0), floor(i / 4.0));
	vec2 uv = (cell + clamp(UV2, 0.004, 0.996)) / 4.0;
	vec3 c = texture(atlas, uv).rgb;
	float dirt = texture(noise_tex, UV * 0.3).r;
	ALBEDO = c * mix(0.6, 1.0, dirt);
	ROUGHNESS = 0.45;
	EMISSION = c * night * lamp_gain * 1.5;
}
