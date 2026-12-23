shader_type spatial;
render_mode cull_disabled;
uniform sampler2D ripple_a : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D ripple_b : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float shore_z = 34.0;
varying vec3 wpos;
varying float crest;

vec3 wave(vec2 p, vec2 dir, float len, float amp, float t) {
	float k = TAU / len, f = k * (dot(dir, p) - sqrt(9.8 / k) * t);
	return vec3(dir.x * amp * cos(f), amp * sin(f), dir.y * amp * cos(f));
}

void vertex() {
	vec2 p = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
	float fade = smoothstep(380.0, 60.0, length(p - CAMERA_POSITION_WORLD.xz));
	vec3 o = wave(p, normalize(vec2(0.3, -1.0)), 17.0, 0.16, TIME) + wave(p, normalize(vec2(-0.5, -0.8)), 9.0, 0.08, TIME)
		+ wave(p, normalize(vec2(0.9, -0.5)), 5.3, 0.045, TIME);
	VERTEX += o * fade;
	crest = o.y * fade;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(wpos - CAMERA_POSITION_WORLD);
	vec3 a = texture(ripple_a, p * 0.055 + TIME * vec2(0.012, -0.018)).xyz;
	vec3 b = texture(ripple_b, p * 0.17 + TIME * vec2(-0.028, -0.022)).xyz;
	vec3 c = texture(ripple_a, p * 0.011 + TIME * vec2(0.002, -0.004)).xyz;
	vec2 n = (a.xy + b.xy + c.xy) / 3.0;
	float foam_noise = texture(noise_tex, p * 0.11 + TIME * 0.012).r * 0.6 + texture(noise_tex, p * 0.43 - TIME * 0.02).r * 0.4;
	float near_shore = smoothstep(shore_z + 7.0, shore_z - 1.0, p.y + 1.6 * sin(p.x * 0.12 + TIME * 0.5));
	float foam = smoothstep(0.62 - near_shore * 0.30, 0.78 - near_shore * 0.25, foam_noise + crest * 0.35);
	vec3 deep = mix(vec3(0.004, 0.030, 0.042), vec3(0.016, 0.085, 0.085), near_shore * 0.8 + clamp(crest * 1.4, 0.0, 0.5));
	ALBEDO = mix(deep, vec3(0.72, 0.76, 0.76), foam);
	ROUGHNESS = mix(mix(0.06, 0.17, smoothstep(30.0, 900.0, dist)), 0.8, foam);
	SPECULAR = 0.5;
	NORMAL_MAP = vec3(n, 1.0);
	NORMAL_MAP_DEPTH = mix(1.7, 0.95, smoothstep(40.0, 900.0, dist));
}
