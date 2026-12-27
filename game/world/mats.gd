class_name Mats
## Shared materials. Photo textures live in assets/tex as <name>_d / _n / _arm.

## Average sRGB colour of each wall texture. Dividing it out lets a tint set the wall colour exactly.
const MEAN := {
	"painted_plaster_wall": Color8(171, 162, 161), "white_stucco": Color8(215, 211, 209), "yellow_plaster": Color8(140, 119, 78),
	"worn_plaster_wall": Color8(118, 108, 93), "concrete_wall_008": Color8(141, 133, 113),
}
## Average colour of each person's neck. The shader finds bare skin with it.
const SKIN := {
	"female_adult_05": "b77b5c", "female_adult_15": "b07a5d", "male_adult_08": "916348", "male_adult_12": "472d1f", "male_adult_14": "b07052",
	"male_adult_20": "87604b", "police_male_05": "ac7d5f",
}
static var _cache := {}
static var _noise: NoiseTexture2D
static var _worn: NoiseTexture2D


static func tex(name: String, kind := "d") -> Texture2D:
	return load("res://assets/tex/%s_%s.jpg" % [name, kind])


static func noise() -> NoiseTexture2D:
	if not _noise:
		_noise = _make_noise(false, 5, 0.012)
	return _noise


static func ripples(rng_seed: int) -> NoiseTexture2D:
	return _make_noise(true, 4, 0.016, rng_seed)


## Seamless noise with depth, for clouds. Round lumps, not smooth hills.
static func lumps(size: int, freq: float, octaves: int) -> NoiseTexture3D:
	var f := FastNoiseLite.new()
	f.seed = 4
	f.noise_type = FastNoiseLite.TYPE_CELLULAR
	f.cellular_return_type = FastNoiseLite.RETURN_DISTANCE
	f.frequency = freq
	f.fractal_octaves = octaves
	var t := NoiseTexture3D.new()
	t.width = size
	t.height = size
	t.depth = size
	t.seamless = true
	t.invert = true
	t.noise = f
	return t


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


## Ground to walk on: like pbr(), with stains and damp patches.
static func paving(name: String, metres: float, tint := Color.WHITE) -> ShaderMaterial:
	return shader("paving", {"albedo_tex": tex(name), "normal_tex": tex(name, "n"), "arm_tex": tex(name, "arm"), "metres": metres, "tint": tint})


## Paint on a photographed surface: its bumps and shine, a colour of our own, a little uneven from the sun.
static func painted(name: String, metres: float, color: Color, bump := 1.0) -> ORMMaterial3D:
	var key := ["painted", name, metres, color, bump]
	if not _cache.has(key):
		var m := pbr(name, metres, color, bump).duplicate() as ORMMaterial3D
		m.albedo_texture = wear()
		_cache[key] = m
	return _cache[key]


## Almost white, with paler and darker patches.
static func wear() -> NoiseTexture2D:
	if not _worn:
		_worn = _make_noise(false, 3, 0.008, 23)
		_worn.color_ramp = Gradient.new()
		_worn.color_ramp.offsets = [0.0, 0.45, 1.0]
		_worn.color_ramp.colors = [Color(0.86, 0.85, 0.83), Color(0.97, 0.97, 0.97), Color.WHITE]
	return _worn


## Skin and clothes for a character model. Its photos stay, the way they take light changes.
static func flesh(root: Node, id: String) -> void:
	var tone := Color(SKIN[id]).srgb_to_linear()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as BaseMaterial3D
			if m and m.resource_name in ["head", "body"]:
				mi.set_surface_override_material(i, keep(id + m.resource_name, func() -> Material:
					return shader("person", {"albedo_tex": m.albedo_texture, "normal_tex": m.normal_texture, "skin": Vector3(tone.r, tone.g, tone.b), "head": m.resource_name == "head"})))


## Puts materials on every mesh under root by slot name ("car_paint" -> slots.paint).
static func apply(root: Node, slots: Dictionary) -> void:
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false) + ([root] if root is MeshInstance3D else []):
		for i in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(i)
			if src:
				var slot := src.resource_name.trim_prefix("car_").trim_prefix("b_").get_slice(".", 0)
				if slots.has(slot):
					mi.set_surface_override_material(i, slots[slot])
