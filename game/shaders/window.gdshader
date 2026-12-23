shader_type spatial;
// Glass with a fake room behind it. UV2 = metres inside the opening, COLOR = (seed, width/8, height/8).
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform bool shop = false;
global uniform float night;       // 0 day, 1 night
global uniform float lamp_gain;

varying vec3 wpos;
varying vec3 wnorm;

float hash(float n) { return fract(sin(n * 91.345) * 47453.545); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnorm);
	vec3 right = normalize(cross(vec3(0.0, 1.0, 0.0), n));
	vec3 d = normalize(wpos - CAMERA_POSITION_WORLD);
	vec3 ray = vec3(dot(d, right), d.y, max(-dot(d, n), 0.02));
	float seed = COLOR.r;
	vec2 win = max(COLOR.gb * 8.0, vec2(0.3));
	vec2 at = vec2(UV2.x, 1.0 - UV2.y);
	vec3 room = shop ? vec3(win.x + 0.6, 3.0, 5.5) : vec3(win.x + 1.8, 2.9, 4.0);
	vec3 p = vec3(at.x + (room.x - win.x) * 0.5, shop ? at.y + 0.45 : at.y + max(room.y - win.y - 0.4, 0.05), 0.0);
	vec3 t3 = vec3(((ray.x > 0.0 ? room.x : 0.0) - p.x) / ray.x, ((ray.y > 0.0 ? room.y : 0.0) - p.y) / ray.y, room.z / ray.z);
	t3 = mix(t3, vec3(1e4), lessThan(t3, vec3(0.0)));
	float t = min(t3.x, min(t3.y, t3.z));
	vec3 hit = p + ray * t;

	float h1 = hash(seed + 0.11), h2 = hash(seed + 0.37), h3 = hash(seed + 0.71);
	vec3 paint = mix(mix(vec3(0.62, 0.52, 0.38), vec3(0.42, 0.50, 0.44), h1), vec3(0.60, 0.42, 0.36), step(0.7, h2));
	vec3 c = paint;
	if (t == t3.y) {
		c = ray.y > 0.0 ? vec3(0.75, 0.72, 0.66) : mix(vec3(0.20, 0.12, 0.07), vec3(0.36, 0.30, 0.25), h3) * (0.8 + 0.2 * step(0.5, fract(hit.x * 1.5)));
	} else {
		vec2 wall = t == t3.z ? hit.xy : hit.zy;
		if (shop) {   // shelves of goods
			float row = floor(wall.y / 0.42), ry = fract(wall.y / 0.42);
			float w = mix(0.11, 0.24, hash(row * 3.1 + seed));
			float k = hash(floor(wall.x / w) * 1.7 + row * 9.3 + seed * 5.0), rx = fract(wall.x / w);
			vec3 goods = mix(vec3(0.24, 0.17, 0.11), vec3(0.50, 0.44, 0.34), hash(k + 0.2));
			goods = mix(goods, 0.38 + 0.32 * cos(6.283 * (k * 3.0 + vec3(0.0, 0.33, 0.67))), step(0.84, k));
			float item = step(0.10, rx) * step(rx, 0.90) * step(0.10, ry) * step(ry, 0.42 + 0.45 * k);
			c = mix(paint * 0.22, goods * mix(0.7, 1.1, rx), item);
			c = mix(c, vec3(0.13, 0.08, 0.05), step(ry, 0.10));
			c = mix(vec3(0.17, 0.11, 0.07), c, step(0.42, wall.y) * step(wall.y, 2.5));
		} else {      // a picture or a wardrobe
			vec2 q = abs(wall - vec2(room.x * (0.25 + 0.5 * h3), 1.55)) - vec2(0.25 + 0.3 * h1, 0.2 + 0.25 * h2);
			c = mix(c, vec3(0.22, 0.15, 0.10) + 0.25 * vec3(h2, h3, h1), step(max(q.x, q.y), 0.0));
		}
	}
	if (shop) {       // counter across part of the room
		vec3 q = p + ray * (1.7 / ray.z);
		if (1.7 / ray.z < t && q.y < 1.02 && q.x > room.x * (0.08 + 0.3 * h1) && q.x < room.x * (0.62 + 0.3 * h3)) {
			hit = q;
			c = mix(vec3(0.20, 0.12, 0.07), vec3(0.42, 0.38, 0.32), step(0.94, q.y)) * mix(0.75, 1.0, step(0.08, fract(q.x * 1.6)));
		}
	}
	vec3 bulb = vec3(room.x * 0.5, 2.5, room.z * (shop ? 0.35 : 0.55));
	float fall = 1.0 / (0.6 + dot(hit - bulb, hit - bulb) * 0.32);
	vec3 daylight = c * exp(-hit.z * 0.55) * 0.30 * (1.0 - night);
	bool lit = shop ? h2 > 0.12 : h2 > 0.52;
	vec3 lamp = mix(vec3(1.0, 0.62, 0.30), mix(vec3(1.0, 0.86, 0.66), vec3(0.72, 0.88, 1.0), step(0.8, h1)), h3);
	vec3 inside = daylight + (lit ? c * lamp * fall * lamp_gain * (shop ? 3.2 : 1.7) * max(night, shop ? 0.45 : 0.0) : vec3(0.0));

	if (shop && lit) { // pendant lamps
		vec3 q = p + ray * (1.3 / ray.z);
		float dist = length(vec2(mod(q.x + h1, 1.1) - 0.55, q.y - 2.28));
		inside += lamp * (smoothstep(0.075, 0.055, dist) * 7.0 + exp(-dist * 7.0) * 0.35) * max(night, 0.45) * lamp_gain;
	}
	if (!shop) {      // curtains just behind the glass
		vec3 cp = p + ray * (0.12 / ray.z);
		float cover = h3 < 0.25 ? 0.5 : 0.08 + 0.26 * h1;
		float edge = min(cp.x - (room.x - win.x) * 0.5, (room.x + win.x) * 0.5 - cp.x) / win.x;
		if (edge < cover) {
			vec3 cloth = mix(vec3(0.72, 0.66, 0.56), vec3(0.55, 0.30, 0.22), step(0.72, h2));
			float fold = 0.75 + 0.25 * sin(cp.x * 46.0 + 3.0 * sin(cp.x * 9.0));
			inside = cloth * fold * (0.10 * (1.0 - night) + (lit ? 0.42 * night * lamp_gain : 0.0)) * (lit ? lamp : vec3(1.0));
		}
	}
	float dust = texture(noise_tex, at * 0.4 + seed).r;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);
	ALBEDO = vec3(0.012);
	EMISSION = inside * (1.0 - 0.85 * fres);
	ROUGHNESS = 0.05 + 0.10 * dust;
	SPECULAR = 0.75;
	METALLIC = 0.0;
}
