shader_type spatial;
// Far-off apartment blocks: a window grid that lights up at night. Box UVs are ignored, object scale sets the grid.
global uniform float night;
varying vec3 p;
varying flat vec3 size;
varying flat float id;
void vertex() {
	size = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
	p = VERTEX * size;
	id = float(INSTANCE_ID);
}
void fragment() {
	vec2 g = vec2(p.x + p.z, p.y) / vec2(3.4, 3.2);
	vec2 c = floor(g), f = fract(g);
	float hole = step(0.28, f.x) * step(f.x, 0.72) * step(0.25, f.y) * step(f.y, 0.75);
	float h = fract(sin(dot(c, vec2(12.99, 78.23)) + id * 3.7) * 43758.5);
	vec3 paint = mix(vec3(0.42, 0.34, 0.24), vec3(0.50, 0.46, 0.40), fract(id * 0.377));
	ALBEDO = mix(paint, vec3(0.05), hole * 0.8);
	EMISSION = vec3(1.0, 0.68, 0.36) * hole * step(0.62, h) * night * 2.5;
	ROUGHNESS = 0.9;
}
