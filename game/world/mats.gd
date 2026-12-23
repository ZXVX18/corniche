class_name Mats
## Shared materials. Photo textures live in assets/tex as <name>_d / _n / _arm.

## Average sRGB colour of each wall texture. Dividing it out lets a tint set the wall colour exactly.
const MEAN := {
	"painted_plaster_wall": Color8(171, 162, 161), "white_stucco": Color8(215, 211, 209), "yellow_plaster": Color8(140, 119, 78),
	"worn_plaster_wall": Color8(118, 108, 93), "concrete_wall_008": Color8(141, 133, 113),
}
static var _cache := {}
static var _noise: NoiseTexture2D


static func tex(name: String, kind := "d") -> Texture2D:
	return load("res://assets/tex/%s_%s.jpg" % [name, kind])


static func noise() -> NoiseTexture2D:
	if not _noise:
		_noise = _make_noise(false, 5, 0.012)
	return _noise


static func ripples(rng_seed: int) -> NoiseTexture2D:
	return _make_noise(true, 4, 0.016, rng_seed)


static func _make_noise(as_normal: bool, octaves: int, freq: float, rng_seed := 7) -> NoiseTexture2D:
	var f := FastNoiseLite.new()
	f.seed = rng_seed
	f.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	f.frequency = freq
	f.fractal_octaves = octaves
	var t := NoiseTexture2D.new()
	t.width = 512
	t.height = 512
	t.seamless = true
	t.generate_mipmaps = true
	t.as_normal_map = as_normal
	t.bump_strength = 5.0
	t.noise = f
	return t


## Textured surface whose UVs are in metres.
static func pbr(name: String, metres: float, tint := Color.WHITE, bump := 1.0) -> ORMMaterial3D:
	var key := [name, metres, tint, bump]
	if not _cache.has(key):
		var m := ORMMaterial3D.new()
		m.albedo_texture = tex(name)
		m.albedo_color = tint
		m.normal_enabled = true
		m.normal_texture = tex(name, "n")
		m.normal_scale = bump
		m.orm_texture = tex(name, "arm")
		m.metallic = 0.0
		m.uv1_scale = Vector3.ONE / metres
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_cache[key] = m
	return _cache[key]


## A material that is made once.
static func keep(key: String, make: Callable) -> Material:
	if not _cache.has(key):
		_cache[key] = make.call()
	return _cache[key]


static func flat(color: Color, rough := 0.8, metal := 0.0) -> StandardMaterial3D:
	var key := [color, rough, metal]
	if not _cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		_cache[key] = m
	return _cache[key]


static func shader(file: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % file)
	m.set_shader_parameter("noise_tex", noise())
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


static func wall(name: String, tint: Color, metres: float, grime: float, ground_h: float, floor_h: float, bump := 1.0) -> ShaderMaterial:
	var mean: Color = MEAN[name].srgb_to_linear()
	return shader("wall", {
		"albedo_tex": tex(name), "normal_tex": tex(name, "n"), "arm_tex": tex(name, "arm"), "tint": tint,
		"texture_mean": Vector3(mean.r, mean.g, mean.b), "metres": metres, "grime": grime,
		"ground_h": ground_h, "floor_h": floor_h, "bump": bump,
	})


## Puts materials on every mesh under root by slot name ("car_paint" -> slots.paint).
static func apply(root: Node, slots: Dictionary) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src:
				var slot := src.resource_name.trim_prefix("car_").trim_prefix("b_").get_slice(".", 0)
				if slots.has(slot):
					mi.set_surface_override_material(i, slots[slot])
