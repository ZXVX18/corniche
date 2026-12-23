shader_type spatial;
// Painted plaster or stone with rain streaks under ledges, splashed dirt at street level and sun fade.
// UV is metres; height above the pavement is 1 - UV.y (glTF flips V).
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 texture_mean = vec3(0.5);   // linear mean of the albedo, divided out so tint sets the colour
uniform float metres = 2.5;
uniform float grime : hint_range(0.0, 1.0) = 0.6;
uniform float ground_h = 4.6;
uniform float floor_h = 3.5;
uniform float bump = 1.0;

void fragment() {
	vec2 uv = UV / metres;
	float h = 1.0 - UV.y;
	float big = texture(noise_tex, UV * 0.037).r;
	float mid = texture(noise_tex, UV * 0.21 + 0.3).r;
	float run = texture(noise_tex, vec2(UV.x * 0.55, UV.y * 0.028)).r;
	vec3 col = tint * (texture(albedo_tex, uv).rgb / texture_mean);
	col *= mix(0.78, 1.14, big) * mix(0.93, 1.05, mid);
	float below = fract((h - ground_h) / floor_h);
	float ledge = h > ground_h ? smoothstep(0.35, 1.0, below) : smoothstep(0.5, 1.0, h / ground_h) * 0.6;
	float drip = ledge * smoothstep(0.47, 0.72, run);
	float splash = smoothstep(1.6, 0.0, h) * (0.45 + 0.55 * mid);
	float dirt = clamp(drip * 0.75 + splash * 0.7, 0.0, 1.0) * grime;
	col = mix(col, col * vec3(0.40, 0.35, 0.29), dirt);
	float patchy = smoothstep(0.66, 0.70, mix(mid, big, 0.55)) * grime;   // paint worn through to grey render
	col = mix(col, vec3(0.36, 0.33, 0.29) * (texture(albedo_tex, uv * 1.7).rgb / texture_mean), patchy * 0.55);
	vec3 arm = texture(arm_tex, uv).rgb;
	ALBEDO = col;
	AO = arm.r;
	ROUGHNESS = clamp(arm.g * 1.05, 0.55, 1.0);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = bump;
}
