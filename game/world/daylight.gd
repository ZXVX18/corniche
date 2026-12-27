class_name Daylight extends Node3D
## Sun, sky, haze and street-light level for any hour between late afternoon and night.

const SUN_AZIMUTH := Vector3(-0.80, 0.0, 0.60)  ## low over the sea, raking along the seafront
## hour, sun elevation, sun colour, sun energy, sky mix (0 sunset, 1 dusk, 2 night), sky gain, haze colour, haze density, exposure, night amount, wet streets, light on the clouds
const KEYS := [
	[17.0, 14.0, Color(1.0, 0.80, 0.58), 4.6, 0.0, 0.95, Color(0.95, 0.74, 0.55), 0.0007, 1.10, 0.0, 0.35, Color(1.0, 0.86, 0.70)],
	[18.2, 7.5, Color(1.0, 0.72, 0.46), 4.2, 0.0, 0.85, Color(1.0, 0.68, 0.46), 0.0009, 1.14, 0.0, 0.5, Color(1.0, 0.72, 0.50)],
	[18.8, 3.8, Color(1.0, 0.58, 0.34), 0.9, 0.58, 0.60, Color(0.76, 0.52, 0.46), 0.0011, 1.13, 0.38, 0.66, Color(0.95, 0.52, 0.38)],
	[19.2, 1.0, Color(1.0, 0.42, 0.22), 0.05, 1.0, 0.42, Color(0.52, 0.38, 0.46), 0.0014, 1.1, 0.75, 0.8, Color(0.80, 0.30, 0.26)],
	[21.0, 34.0, Color(0.50, 0.64, 1.0), 0.16, 2.0, 0.045, Color(0.030, 0.042, 0.080), 0.0012, 1.35, 1.0, 0.95, Color(0.020, 0.026, 0.042)],
]
## Colour grade: what black, shadows, mid tones, light and white turn into, by day and at night. Cool shadows, warm light.
const GRADE := [
	[Color(0.000, 0.003, 0.010), Color(0.232, 0.246, 0.262), Color(0.503, 0.500, 0.492), Color(0.790, 0.762, 0.728), Color(1.0, 0.994, 0.972)],
	[Color(0.000, 0.006, 0.016), Color(0.205, 0.242, 0.292), Color(0.486, 0.503, 0.518), Color(0.792, 0.760, 0.708), Color(1.0, 0.990, 0.962)],
]
const SKIES := ["sunset", "dusk_2", "night"]
const PHOTO_SUN := [0.5999, 0.6038, 0.5579]  ## where the bright spot sits in each photo, in turns

var sun := DirectionalLight3D.new()
var env := Environment.new()
var sky_mat := Mats.shader("sky")
var blur := MotionBlur.new()
var mirror: Mirror
var night := 0.0
var drift := Vector2.ZERO  ## how far the wind has carried the clouds, in kilometres
var _exposure := 1.0  ## for this hour, in the open
var _eyes := 0.0  ## 0 in the open, 1 when used to the shade between the houses


func _ready() -> void:
	sun.shadow_enabled = true
	sun.shadow_blur = 2.0  # not light_angular_distance: those soft edges let the sun through houses that are far from the camera
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_split_1 = 0.07
	sun.directional_shadow_split_2 = 0.19
	sun.directional_shadow_split_3 = 0.45
	sun.directional_shadow_blend_splits = true
	sun.shadow_normal_bias = 1.4
	sun.light_volumetric_fog_energy = 2.0
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)

	sky_mat.set_shader_parameter("puffs", Mats.lumps(64, 0.05, 4))
	sky_mat.set_shader_parameter("wisps", Mats.lumps(32, 0.11, 3))
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_contrast = 1.35
	env.sdfgi_enabled = true
	env.sdfgi_cascades = 4  # 0.40 x 4 looks the same as 0.25 x 5 and saves 1 to 2 ms while driving
	env.sdfgi_min_cell_size = 0.40
	env.sdfgi_use_occlusion = true
	env.sdfgi_energy = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.6
	env.ssao_detail = 0.8  # creases, not only corners
	env.ssao_light_affect = 0.12
	env.ssao_ao_channel_affect = 0.25
	env.ssr_enabled = true
	env.ssr_max_steps = 24  # puddles have a real mirror, this is for glass, paint and the sea
	env.glow_enabled = true
	env.glow_intensity = 0.45
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.fog_enabled = true
	env.fog_sun_scatter = 0.18
	env.fog_aerial_perspective = 0.35
	env.fog_sky_affect = 0.25
	env.volumetric_fog_enabled = true
	env.volumetric_fog_length = 110.0
	env.volumetric_fog_anisotropy = 0.72  # brightest when you look towards a light
	env.volumetric_fog_detail_spread = 2.4
	env.volumetric_fog_ambient_inject = 0.0
	env.volumetric_fog_sky_affect = 0.0
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.08
	env.adjustment_contrast = 1.04
	var grade := GradientTexture1D.new()
	grade.gradient = Gradient.new()
	grade.gradient.offsets = [0.0, 0.25, 0.5, 0.78, 1.0]
	env.adjustment_color_correction = grade
	var we := WorldEnvironment.new()
	we.environment = env
	we.compositor = Compositor.new()
	we.compositor.compositor_effects = [blur]
	add_child(we)


func set_hour(h: float) -> void:
	var i := 0
	while i < KEYS.size() - 2 and h > KEYS[i + 1][0]:
		i += 1
	var a: Array = KEYS[i]
	var b: Array = KEYS[i + 1]
	var t := clampf(inverse_lerp(a[0], b[0], h), 0.0, 1.0)
	var k: Array = []
	for j in a.size():
		k.append(lerp(a[j], b[j], t))
	var el := deg_to_rad(k[1])
	var toward := (SUN_AZIMUTH.normalized() * cos(el) + Vector3.UP * sin(el)).normalized()
	sun.look_at_from_position(Vector3.ZERO, -toward)
	sun.light_color = k[2]
	sun.light_energy = k[3]
	sun.shadow_opacity = 1.0 - smoothstep(0.36, 0.43, k[9])  # after sunset shadows are barely visible but cost up to 9 ms
	sun.shadow_enabled = sun.shadow_opacity > 0.0
	var first := clampi(int(k[4]), 0, 1)
	var turn := atan2(SUN_AZIMUTH.x, -SUN_AZIMUTH.z) / TAU + 0.5
	sky_mat.set_shader_parameter("sky_a", load("res://assets/sky/%s.hdr" % SKIES[first]))
	sky_mat.set_shader_parameter("sky_b", load("res://assets/sky/%s.hdr" % SKIES[first + 1]))
	sky_mat.set_shader_parameter("rot", Vector2(PHOTO_SUN[first] - turn, PHOTO_SUN[first + 1] - turn))
	sky_mat.set_shader_parameter("blend", k[4] - first)
	sky_mat.set_shader_parameter("gain", Vector2(k[5], k[5]))
	sky_mat.set_shader_parameter("sun_dir", toward)
	sky_mat.set_shader_parameter("sun_light", k[11])
	env.fog_light_color = k[6]
	env.fog_light_energy = 0.55 if k[9] < 0.5 else 0.35
	env.fog_density = k[7] * 0.85  # the rest hangs in the volumetric fog, where light and shadow draw beams
	env.volumetric_fog_density = lerpf(0.0034, 0.0021, k[9])
	env.volumetric_fog_albedo = Color(1.0, 0.94, 0.86)
	mirror.match_air(env)
	night = k[9]
	_exposure = k[8]
	(env.adjustment_color_correction as GradientTexture1D).gradient.colors = range(5).map(func(i: int) -> Color: return GRADE[0][i].lerp(GRADE[1][i], night))
	RenderingServer.global_shader_parameter_set("night", night)
	RenderingServer.global_shader_parameter_set("wetness", k[10])
	RenderingServer.global_shader_parameter_set("lamp_gain", lerpf(0.6, 1.0, night))
	for l: Light3D in get_tree().get_nodes_in_group("street_lights"):
		l.visible = night > 0.43  # when the sun's shadows go, both together are slow
	for m: StandardMaterial3D in get_tree().get_meta("lamp_mats", []):
		m.emission_energy_multiplier = maxf(m.get_meta("power") * night, m.get_meta("always", 0.0))
	Car.lights(night > 0.43, get_tree())


## The camera gets used to the shade in the narrow streets by day, like an eye.
func _process(dt: float) -> void:
	drift += Vector2(0.011, 0.004) * dt
	blur.dt = dt / Engine.time_scale
	RenderingServer.global_shader_parameter_set("drift", drift)
	var cam := get_viewport().get_camera_3d()
	if cam:
		_eyes = lerpf(_eyes, smoothstep(4.0, -12.0, cam.global_position.z), 1.0 - exp(-dt * 4.0))
	env.tonemap_exposure = _exposure * lerpf(1.0, 2.9, _eyes * (1.0 - night))
