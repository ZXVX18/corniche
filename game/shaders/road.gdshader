shader_type spatial;
// Asphalt with worn lane paint, zebra crossings and puddles. UV = metres (x across, y along); world XZ drives the rest.
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D arm_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float metres = 3.0;
uniform vec4 solid = vec4(-99.0);     // x positions of solid lines
uniform vec2 dashed = vec2(-99.0);    // x positions of dashed lines
uniform vec4 zebra[4];                // x0, z0, x1, z1 in world metres; stripes run along the travel direction
uniform float zebra_along_x[4];
global uniform float wetness;
#include "wet.gdshaderinc"

varying vec3 wpos;

void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

float bar(float x, float c, float w) {
	float f = max(fwidth(x), 0.004);
	return smoothstep(w * 0.5 + f, w * 0.5 - f, abs(x - c));
}

void fragment() {
	vec2 uv = wpos.xz / metres;
	float big = texture(noise_tex, wpos.xz * 0.021).r;
	float mid = texture(noise_tex, wpos.xz * 0.13).r;
	float fine = texture(noise_tex, wpos.xz * 0.9).r;
	// the photo is brown and speckled; asphalt is grey and only slightly speckled
	vec3 col = mix(textureLod(albedo_tex, uv, 6.0).rgb, texture(albedo_tex, uv).rgb, 0.42);
	col = mix(vec3(dot(col, vec3(0.3, 0.5, 0.2))) * vec3(0.98, 1.0, 1.04), col, 0.10) * 1.75 * mix(0.62, 1.12, big) * mix(0.9, 1.06, mid);
	vec3 arm = texture(arm_tex, uv).rgb;
	float rough = arm.g;
	// wheel tracks polish the lanes, oil darkens the middle
	float lane = abs(fract(UV.x / 3.3) - 0.5);
	col *= mix(1.0, 0.84, smoothstep(0.10, 0.0, lane) * mid);

	float paint = 0.0;
	for (int i = 0; i < 4; i++) paint = max(paint, bar(UV.x, solid[i], 0.12));
	for (int i = 0; i < 2; i++) paint = max(paint, bar(UV.x, dashed[i], 0.13) * step(fract(UV.y / 8.0), 0.4));
	for (int i = 0; i < 4; i++) {
		vec4 z = zebra[i];
		if (wpos.x > z.x && wpos.x < z.z && wpos.z > z.y && wpos.z < z.w) {
			float a = zebra_along_x[i] > 0.5 ? wpos.z - z.y : wpos.x - z.x;
			float s = abs(fract(a) - 0.5), f = max(fwidth(a), 0.004);
			paint = max(paint, smoothstep(0.25 + f, 0.25 - f, s));
		}
	}
	paint *= smoothstep(0.30, 0.52, fine * 0.55 + mid * 0.45);
	col = mix(col, vec3(0.62, 0.60, 0.55) * mix(0.75, 1.0, fine), paint * 0.88);
	rough = mix(rough, 0.62, paint);

	float low = mix(big, mid, 0.35) + (wetness - 0.5) * 0.16 - 0.06 * paint;  // where water collects; more of it after dark
	float damp = smoothstep(0.50, 0.62, low) * min(wetness * 1.6, 1.0);
	float pool = smoothstep(0.605, 0.650, low);
	col *= mix(1.0, 0.52, damp);
	ALBEDO = col;
	ROUGHNESS = mix(mix(rough, 0.32, damp), 0.03, pool);
	SPECULAR = mix(mix(0.4, 0.32, damp), 0.0, smoothstep(0.0, 0.5, pool));
	AO = arm.r;
	NORMAL_MAP = texture(normal_tex, uv).rgb;
	NORMAL_MAP_DEPTH = mix(0.55, 0.0, max(pool, damp * 0.6));
	float shine = max(pool, damp * 0.55);
	if (shine > 0.01) {
		vec2 bend = (texture(normal_tex, uv).xy - 0.5) * mix(0.030, 0.006, pool);
		EMISSION = wet_light(wpos, bend, 1.0 - pool, grain_at(FRAGCOORD.xy), NORMAL, VIEW) * shine;
	}
}
