shader_type spatial;
render_mode cull_disabled, sss_mode_skin;
// Skin lets light through and shines a little, cloth has a weave and does not. Where there is skin is told by its colour.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform vec3 skin = vec3(0.6, 0.35, 0.25);  // linear colour of the neck
uniform bool head = false;

void fragment() {
	vec3 col = texture(albedo_tex, UV).rgb;
	float light = dot(col, vec3(0.333)), tone = dot(skin, vec3(0.333));
	vec3 off = col / max(light, 0.004) - skin / tone;
	float bare = smoothstep(0.42, 0.20, length(off)) * smoothstep(tone * 0.22, tone * 0.5, light);
	float fine = texture(noise_tex, UV * 23.0).r, coarse = texture(noise_tex, UV * 5.0).g;
	float eye = head ? smoothstep(0.050, 0.044, length(UV - vec2(0.262, 0.932))) : 0.0;
	ALBEDO = col;
	// pores and oil on skin, wear on cloth, hair in between
	float cloth = head ? 0.58 : mix(0.74, 0.98, coarse);
	ROUGHNESS = mix(mix(cloth, mix(0.40, 0.62, fine), bare), 0.06, eye);
	SPECULAR = mix(head ? 0.35 : 0.25, 0.45, max(bare, eye));
	vec3 n = texture(normal_tex, UV).rgb;
	if (!head) n.xy += (vec2(fine, texture(noise_tex, UV.yx * 23.0 + 0.4).r) - 0.5) * 0.07 * (1.0 - bare);
	NORMAL_MAP = n;
	SSS_STRENGTH = bare * 0.30;
	SSS_TRANSMITTANCE_COLOR = vec4(0.42, 0.16, 0.10, bare);
	SSS_TRANSMITTANCE_DEPTH = 0.05;
	SSS_TRANSMITTANCE_BOOST = 0.0;
	if (!FRONT_FACING) NORMAL = -NORMAL;
}
