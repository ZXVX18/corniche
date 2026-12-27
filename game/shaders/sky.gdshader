shader_type sky;
render_mode use_half_res_pass;
// Three layers: air that scatters sunlight (blue overhead, red low down), photographed skies for the stars and the fine glow,
// and volumetric clouds that are marched through and lit by the sun. Below the horizon everything is mirrored upwards.
uniform sampler2D sky_a : filter_linear, repeat_enable;
uniform sampler2D sky_b : filter_linear, repeat_enable;
uniform sampler3D puffs : filter_linear, repeat_enable;   // the shape of the clouds
uniform sampler3D wisps : filter_linear, repeat_enable;   // eats into their edges
uniform float blend = 0.0;
uniform vec2 rot = vec2(0.0);   // in turns, lines each photo's sun up with the game's sun
uniform vec2 gain = vec2(1.0);
uniform float peak = 14.0;
uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 sun_light : source_color = vec3(1.0);  // on the clouds
uniform float air = 0.6;        // how much of the sky is computed instead of photographed
uniform float cover = 0.5;
global uniform float night;
global uniform vec2 drift;      // a global one, because changing any other value would light the whole city again every frame

const float EARTH = 6360.0, TOP = 6420.0;        // km
const vec3 RAYLEIGH = vec3(0.0058, 0.0135, 0.0331);  // per km
const float MIE = 0.0060;
const float LOW = 1.5, HIGH = 3.3;               // km, floor and ceiling of the clouds

vec3 look(sampler2D t, vec3 d, float r, float g, float cap) {
	vec2 uv = vec2(atan(d.x, -d.z) / TAU + 0.5 + r, acos(clamp(d.y, -1.0, 1.0)) / PI);
	return min(textureLod(t, uv, 0.0).rgb * g, vec3(cap));
}

float shell(float height, float up, float r) {  // distance to a sphere of radius r from inside it
	float b = height * up;
	return -b + sqrt(max(b * b - height * height + r * r, 0.0));
}

float haze(float c, float g) { return (1.0 - g * g) / (4.0 * PI * pow(1.0 + g * g - 2.0 * g * c, 1.5)); }

// How much air of each kind (Rayleigh, Mie) lies between a height and space.
vec2 above(float h, float up) {
	float m = 1.0 / (max(up, 0.0) + 0.15 * pow(93.885 - degrees(acos(clamp(up, 0.0, 1.0))), -1.253));  // Kasten and Young
	return vec2(8.0 * exp(-h / 8.0), 1.2 * exp(-h / 1.2)) * m;
}

vec3 scatter(vec3 d, vec3 s) {
	float far = shell(EARTH + 0.05, d.y, TOP), c = dot(d, s);
	vec3 sum_r = vec3(0.0), sum_m = vec3(0.0);
	vec2 depth = vec2(0.0);
	float last = 0.0;
	for (int i = 1; i <= 10; i++) {
		float t = far * pow(float(i) / 10.0, 2.2), step_km = t - last, at = (t + last) * 0.5;
		last = t;
		float h = sqrt(EARTH * EARTH + at * at + 2.0 * EARTH * at * d.y) - EARTH;
		vec2 here = vec2(exp(-h / 8.0), exp(-h / 1.2)) * step_km;
		depth += here;
		vec2 all = depth + above(h, s.y);
		vec3 left = exp(-(RAYLEIGH * all.x + MIE * 1.1 * all.y));
		sum_r += left * here.x;
		sum_m += left * here.y;
	}
	return sum_r * RAYLEIGH * 0.0597 * (1.0 + c * c) + sum_m * MIE * haze(c, 0.76);
}

float cloud(vec3 p, bool fine) {  // p in km
	float h = (p.y - LOW) / (HIGH - LOW);
	if (h < 0.0 || h > 1.0) return 0.0;
	vec2 at = p.xz + drift;
	float base = textureLod(puffs, vec3(at * 0.085, h * 0.22 + 0.1), 0.0).r;
	float where = textureLod(puffs, vec3(at * 0.017, 0.6), 0.0).r;  // fields of clouds with clear sky in between
	float shape = base * 0.62 + where * 0.38 - (1.0 - cover) - 0.16 * h;
	shape *= smoothstep(0.0, 0.10, h) * smoothstep(1.0, 0.55, h);
	if (shape <= 0.0) return 0.0;
	if (fine) shape -= textureLod(wisps, vec3(at * 0.62, p.y * 0.62), 0.0).r * 0.085 * (1.0 - shape);
	return clamp(shape * 7.0, 0.0, 1.0);
}

vec4 clouds(vec3 d, float jitter, int steps, bool fine) {  // light, and how much of the sky behind is covered
	float a = shell(EARTH, d.y, EARTH + LOW), b = min(shell(EARTH, d.y, EARTH + HIGH), a + 9.0);
	if (a > 42.0) return vec4(0.0);
	float len = (b - a) / float(steps), left = 1.0, c = dot(d, sun_dir);
	float phase = mix(haze(c, 0.72), haze(c, -0.12), 0.45) * 4.0 * PI;
	vec3 lit = vec3(0.0), s = normalize(vec3(sun_dir.x, max(sun_dir.y, 0.12), sun_dir.z));
	vec3 shade = mix(look(sky_a, vec3(0.0, 1.0, 0.0), 0.0, gain.x, 2.0), look(sky_b, vec3(0.0, 1.0, 0.0), 0.0, gain.y, 2.0), blend);
	for (int i = 0; i < steps && left > 0.03; i++) {
		vec3 p = d * (a + len * (float(i) + jitter));
		p.y = sqrt(EARTH * EARTH + dot(p, p) + 2.0 * EARTH * p.y) - EARTH;  // the earth is round
		float dense = cloud(p, fine);
		if (dense <= 0.0) continue;
		float block = 0.0;
		for (int k = 1; k <= 3; k++) block += cloud(p + s * 0.16 * float(k * k) * 0.6, false) * float(k);
		float h = (p.y - LOW) / (HIGH - LOW);
		float sun = max(exp(-block * 1.5), exp(-block * 0.35) * 0.32) * (1.0 - 0.6 * exp(-dense * 6.0));
		vec3 light = sun_light * 2.4 * sun * phase + shade * mix(0.55, 1.25, h) + vec3(0.030, 0.021, 0.014) * night * (1.3 - h);  // street lamps shine up at them
		float pass = exp(-dense * len * 9.0);
		lit += light * left * (1.0 - pass);
		left *= pass;
	}
	float fade = smoothstep(42.0, 14.0, a);  // far clouds sink into the haze
	return vec4(lit * fade, (1.0 - left) * fade);
}

void sky() {
	vec3 d = normalize(vec3(EYEDIR.x, abs(EYEDIR.y) + 0.004, EYEDIR.z));
	if (AT_HALF_RES_PASS && !AT_CUBEMAP_PASS) {
		float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
		vec4 v = clouds(d, jitter, 26, true);
		COLOR = v.rgb;
		ALPHA = v.a;
	} else {
		float cap = AT_CUBEMAP_PASS ? 2.6 : peak;  // keep the sun glow from tinting all the bounce light orange
		vec3 c = mix(look(sky_a, d, rot.x, gain.x, cap), look(sky_b, d, rot.y, gain.y, cap), blend);
		c = mix(c, min(scatter(d, sun_dir) * 20.0 * (1.0 - night), vec3(cap)), air);
		c *= mix(vec3(1.0), vec3(0.40, 0.62, 1.15), smoothstep(0.75, 1.0, night));
		c += vec3(0.050, 0.028, 0.012) * exp(-d.y * 7.0) * smoothstep(0.6, 1.0, night);
		vec4 v = AT_CUBEMAP_PASS ? clouds(d, 0.5, 10, false) : HALF_RES_COLOR;
		c = c * (1.0 - v.a) + v.rgb;
		COLOR = EYEDIR.y < 0.0 ? c * mix(1.0, 0.25, smoothstep(0.0, 0.35, -EYEDIR.y)) : c;
	}
}
