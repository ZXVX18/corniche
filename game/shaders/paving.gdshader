shader_type spatial;
// Pavement: a photographed stone pattern, broken up by stains, dust and damp patches so that it never repeats. World XZ in metres.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec4 tint : source_color = vec4(1.0);
uniform float metres = 2.0;
global uniform float wetness;
#include "wet.gdshaderinc"

varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	vec2 uv = UV / metres;
	float big = texture(noise_tex, wpos.xz * 0.033 + 0.37).r;
	float mid = texture(noise_tex, wpos.zx * 0.17).r;
	float fine = texture(noise_tex, wpos.xz * 1.1).r;
	vec3 arm = texture(arm_tex, uv).rgb;
	vec3 col = texture(albedo_tex, uv).rgb * tint.rgb;
	col *= mix(0.76, 1.14, big) * mix(0.90, 1.07, mid);
	col = mix(col, col * vec3(0.52, 0.47, 0.42), smoothstep(0.60, 0.70, mix(mid, fine, 0.4)) * 0.45);  // spills
	col = mix(col, col * 0.72, (1.0 - arm.r) * 0.8);  // dirt sits in the joints
	float low = mix(big, mid, 0.4) + (wetness - 0.5) * 0.14 + (1.0 - arm.r) * 0.10;
	float damp = smoothstep(0.60, 0.74, low);
	ALBEDO = col * mix(1.0, 0.62, damp);
	AO = arm.r;
	ROUGHNESS = mix(clamp(arm.g * mix(0.82, 1.12, fine), 0.0, 1.0), 0.30, damp);
	SPECULAR = mix(0.45, 0.22, damp);
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(1.0, 0.45, damp);
	if (damp > 0.01) EMISSION = wet_light(wpos, (texture(normal_tex, uv).xy - 0.5) * 0.03, 0.75, grain_at(FRAGCOORD.xy), NORMAL, VIEW) * damp * wetness * 0.5;
}
