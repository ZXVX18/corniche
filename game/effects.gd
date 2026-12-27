class_name Effects extends Node3D
## What shots, hits, fire and explosions look and sound like. Everything is made once and used again,
## so a long shoot-out costs no more than a short one. Others call these through the group "effects".

const GRAVITY := 9.8
var _bursts := {}  ## name -> [emitters, next one]
var _marks := {}  ## name -> [decals, next one]
var _tracers: Array[MeshInstance3D] = []
var _shells: Array[Dictionary] = []
var _flash := MeshInstance3D.new()
var _light := OmniLight3D.new()
var _sounds := {}
var _next := 0
var blazes := {}  ## car that smokes or burns -> its Blaze
var boom: AudioStreamPlayer3D
var _spare: Array[Blaze] = []
var _flare := OmniLight3D.new()  ## of explosions
var air: GPUParticles3D  ## dust round the camera
var spray: GPUParticles3D  ## along the sea wall


## The smoke and flames on one car.
class Blaze extends Node3D:
	var smoke: GPUParticles3D
	var flames: GPUParticles3D
	var light := OmniLight3D.new()
	var sound: AudioStreamPlayer3D
	var left := INF  ## seconds until it has burnt out


func _ready() -> void:
	add_to_group("effects")
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var drop := _spot(Color(0.50, 0.015, 0.012), 0.0)
	var spark := _spot(Color(9.0, 4.6, 1.3), 1.0)
	_burst("blood", 7, 34, 0.55, _matter(drop, Vector2(0.006, 0.016), Vector2(1.0, 4.6), 34.0, GRAVITY, true))
	_burst("mist", 7, 6, 0.40, _matter(_puff(Color(0.55, 0.04, 0.03, 0.7)), Vector2(0.10, 0.24), Vector2(0.4, 1.6), 40.0, 1.0))
	_burst("sparks", 7, 14, 0.30, _matter(spark, Vector2(0.004, 0.008), Vector2(3.0, 9.0), 42.0, GRAVITY, true))
	_burst("dust", 8, 9, 0.9, _matter(_puff(Color(0.66, 0.60, 0.52, 0.5)), Vector2(0.10, 0.26), Vector2(0.5, 2.6), 28.0, 0.6))
	_burst("chips", 7, 10, 0.7, _matter(_spot(Color(0.55, 0.50, 0.43), 0.0), Vector2(0.005, 0.014), Vector2(1.5, 5.0), 38.0, GRAVITY))
	_burst("breath", 6, 4, 0.7, _matter(_puff(Color(0.75, 0.74, 0.72, 0.16)), Vector2(0.10, 0.20), Vector2(0.4, 1.6), 9.0, -0.3))
	_burst("fireball", 3, 24, 0.85, _matter(_flame(), Vector2(2.0, 3.8), Vector2(2.0, 8.0), 85.0, -1.5, false, Vector2(0.45, 1.25), 0.05))
	_burst("soot", 3, 16, 3.4, _matter(_puff(Color(0.05, 0.05, 0.052, 0.95)), Vector2(2.6, 4.8), Vector2(1.0, 5.5), 70.0, -0.8, false, Vector2(0.4, 1.3)))
	_burst("embers", 3, 60, 1.3, _matter(spark, Vector2(0.015, 0.035), Vector2(6.0, 17.0), 80.0, GRAVITY, true))
	_burst("debris", 3, 16, 1.6, _matter(_spot(Color(0.03, 0.03, 0.03), 0.0), Vector2(0.05, 0.16), Vector2(4.0, 12.0), 70.0, GRAVITY))
	_burst("rubber", 28, 3, 1.5, _matter(_puff(Color(0.80, 0.79, 0.78, 0.30)), Vector2(0.55, 1.2), Vector2(0.3, 1.3), 40.0, -0.35, false, Vector2(0.35, 1.5), 0.2))
	_hang_dust()
	_mark("scorch", 6)
	for i in 6:
		_spare.append(_new_blaze())
	_flare.light_color = Color(1.0, 0.62, 0.28)
	_flare.omni_range = 34.0
	_flare.light_energy = 0.0
	_flare.visible = false
	add_child(_flare)
	boom = Sounds.speaker(self, load("res://assets/sounds/explosion.wav"), 3.0, 60.0)
	boom.max_polyphony = 3
	_mark("hole_stone", 40)
	_mark("hole_metal", 30)
	for i in 3:
		_mark("blood_%d" % (i + 1), 9)
	_mark("pool", 10)
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.012, 1.0)
	streak.material = _spot(Color(7.0, 4.4, 1.7, 0.5), 1.0)
	for i in 8:
		var m := MeshInstance3D.new()
		m.mesh = streak
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_tracers.append(m)
	var brass := CylinderMesh.new()
	brass.top_radius = 0.0052
	brass.bottom_radius = 0.0052
	brass.height = 0.022
	brass.radial_segments = 8
	brass.rings = 0
	brass.material = Mats.flat(Color(0.72, 0.47, 0.14), 0.28, 1.0)
	for i in 24:
		var m := MeshInstance3D.new()
		m.mesh = brass
		m.visible = false
		add_child(m)
		_shells.append({"node": m, "v": Vector3.ZERO, "floor": 0.0, "bounces": 9})
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34)
	var glare := StandardMaterial3D.new()
	glare.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glare.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	glare.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glare.billboard_keep_scale = true
	glare.albedo_texture = load("res://assets/fx/flash.png")
	glare.albedo_color = Color(3.2, 2.6, 1.9)
	quad.material = glare
	_flash.mesh = quad
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	add_child(_flash)
	_light.light_color = Color(1.0, 0.72, 0.38)
	_light.omni_range = 9.0
	_light.visible = false
	add_child(_light)
	for s in [["stone", "hit_stone", 4, -2.0, 7.0], ["metal", "hit_metal", 4, 0.0, 9.0], ["body", "hit_body", 3, 1.0, 6.0], ["whine", "ricochet", 3, -8.0, 7.0], ["shell", "shell", 3, -14.0, 2.5], ["thud", "body_fall", 3, 0.0, 6.0]]:
		_sounds[s[0]] = Sounds.speaker(self, Sounds.any_of(s[1], s[2], 1.12), s[3], s[4])
		_sounds[s[0]].max_polyphony = 5
	_warm_up()


## Dust that floats in the sunlight round the camera, and spray where the waves meet the rocks.
func _hang_dust() -> void:
	var mote := _puff(Color(1.0, 0.93, 0.80, 0.9))
	var speck := GradientTexture2D.new()  # soft and round
	speck.width = 32
	speck.height = 32
	speck.fill = GradientTexture2D.FILL_RADIAL
	speck.fill_from = Vector2(0.5, 0.5)
	speck.fill_to = Vector2(1.0, 0.5)
	speck.gradient = Gradient.new()
	speck.gradient.offsets = [0.0, 0.35, 1.0]
	speck.gradient.colors = [Color.WHITE, Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)]
	mote.albedo_texture = speck
	mote.particles_anim_h_frames = 1
	mote.particles_anim_v_frames = 1
	mote.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL  # only visible where the sun gets to it
	mote.backlight_enabled = true
	mote.backlight = Color(0.9, 0.8, 0.65)
	mote.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mote.distance_fade_min_distance = 0.4  # none right in your eye
	mote.distance_fade_max_distance = 1.2
	air = _matter(mote, Vector2(0.018, 0.045), Vector2(0.02, 0.16), 180.0, 0.004, false, Vector2(1, 1), 0.3)
	air.amount = 300
	air.lifetime = 9.0
	air.preprocess = 6.0
	air.process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	air.process_material.emission_box_extents = Vector3(6, 2.6, 6)
	air.process_material.damping_max = 0.0
	air.process_material.damping_min = 0.0
	air.process_material.turbulence_enabled = true
	air.process_material.turbulence_noise_strength = 0.12
	air.process_material.turbulence_influence_max = 0.06
	air.visibility_aabb = AABB(Vector3(-14, -8, -14), Vector3(28, 16, 28))
	var foam := _puff(Color(1.0, 1.0, 1.0, 0.62))
	foam.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	foam.backlight_enabled = true  # the sun stands behind it
	foam.backlight = Color.WHITE
	spray = _matter(foam, Vector2(0.5, 1.5), Vector2(4.5, 9.0), 14.0, 7.5, false, Vector2(0.35, 1.8), 0.1)
	spray.amount = 130
	spray.lifetime = 1.4
	spray.randomness = 1.0
	spray.process_material.direction = Vector3(0, 1, -0.12)
	spray.process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	spray.process_material.emission_box_extents = Vector3(26, 0.1, 1.0)
	spray.visibility_aabb = AABB(Vector3(-30, -2, -6), Vector3(60, 9, 12))
	for e in [air, spray]:
		add_child(e)
		e.emitting = true


## Shows everything once behind the curtain at the start, so that the first shot does not stutter.
func _warm_up() -> void:
	await get_tree().create_timer(0.2).timeout
	var cam := get_viewport().get_camera_3d()
	var at := cam.global_position - cam.global_basis.z * 8.0
	for what in _bursts:
		burst(what, at, Vector3.UP)
	_spare[0].global_position = at
	for e: Node3D in [_spare[0].smoke, _spare[0].flames]:
		e.emitting = true
	_flash.global_position = at
	for n: Node3D in [_flash, _light, _flare, _spare[0].light]:
		n.show()
	await get_tree().create_timer(0.3).timeout
	for n: Node3D in [_flash, _light, _flare, _spare[0].light]:
		n.hide()
	for e: Node3D in [_spare[0].smoke, _spare[0].flames]:
		e.emitting = false


# ---------- making them ----------

func _spot(color: Color, glow: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.25
	if glow > 0.0:
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _puff(color: Color, picture := "smoke") -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load("res://assets/fx/%s.png" % picture)
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.particles_anim_h_frames = 2
	m.particles_anim_v_frames = 2
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX  # big clouds fill the screen many times over
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	return m


func _flame() -> StandardMaterial3D:
	var m := _puff(Color(3.0, 2.3, 1.9, 0.95), "flame")
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _new_blaze() -> Blaze:
	var b := Blaze.new()
	b.smoke = _matter(_puff(Color(0.08, 0.08, 0.085, 0.85)), Vector2(2.4, 4.6), Vector2(1.7, 3.0), 9.0, -0.25, false, Vector2(0.18, 1.0))  # a column you can see from the next street
	b.smoke.process_material.damping_min = 0.1
	b.smoke.process_material.damping_max = 0.3
	b.smoke.amount = 34
	b.smoke.lifetime = 5.5
	b.flames = _matter(_flame(), Vector2(0.7, 1.35), Vector2(0.8, 2.2), 14.0, -2.4, false, Vector2(1.0, 0.3), 0.15)
	b.flames.amount = 46
	b.flames.lifetime = 0.8
	for e: GPUParticles3D in [b.smoke, b.flames]:
		e.process_material.direction = Vector3.UP
		e.process_material.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		e.visibility_aabb = AABB(Vector3(-9, -2, -9), Vector3(18, 26, 18))
		b.add_child(e)
	b.light.light_color = Color(1.0, 0.55, 0.22)
	b.light.omni_range = 10.0
	b.light.visible = false
	b.light.position.y = 1.0
	b.add_child(b.light)
	b.sound = Sounds.speaker(b, Sounds.looped("fire"), 0.0, 7.0)
	add_child(b)
	return b


## How one kind of particle looks and flies. grow: its size at the start and at the end of its life.
func _matter(mat: StandardMaterial3D, size: Vector2, speed: Vector2, spread: float, weight: float, streaks := false, grow := Vector2(0.45, 1.6), fade := 0.12) -> GPUParticles3D:
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3.FORWARD
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3.DOWN * weight
	p.scale_min = size.x
	p.scale_max = size.y
	var mesh: Mesh
	if mat.albedo_texture:
		mesh = QuadMesh.new()
		p.damping_min = 1.5
		p.damping_max = 3.0
		p.anim_offset_max = 1.0
		p.angle_max = 360.0
		p.color_ramp = _fade(fade)
		p.scale_curve = _grow(grow.x, grow.y)
	else:
		mesh = BoxMesh.new()
		mesh.size = Vector3(1, 3.2 if streaks else 1.0, 1)
		p.particle_flag_align_y = streaks
	mesh.material = mat
	var e := GPUParticles3D.new()
	e.process_material = p
	e.draw_pass_1 = mesh
	e.emitting = false
	e.fixed_fps = 0
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return e


## A few emitters that each throw out one handful of particles at a time.
func _burst(what: String, copies: int, amount: int, life: float, one: GPUParticles3D) -> void:
	var p: ParticleProcessMaterial = one.process_material
	var far := p.initial_velocity_max * life + p.scale_max + 1.0
	one.amount = amount
	one.lifetime = life
	one.one_shot = true
	one.explosiveness = 0.96
	one.visibility_aabb = AABB(-Vector3.ONE * far, Vector3.ONE * far * 2.0)
	var all: Array[GPUParticles3D] = [one]
	while all.size() < copies:
		all.append(one.duplicate())
	for e in all:
		add_child(e)
	_bursts[what] = [all, 0]


static func _fade(start: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = [0.0, start, 1.0]
	g.colors = [Color(1, 1, 1, 0), Color.WHITE, Color(1, 1, 1, 0)]
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


static func _grow(from: float, to: float) -> CurveTexture:
	var c := Curve.new()
	c.max_value = maxf(from, to)
	c.add_point(Vector2(0, from), 0, 2)
	c.add_point(Vector2(1, to), 0, 0)
	var t := CurveTexture.new()
	t.curve = c
	return t


func _mark(picture: String, copies: int) -> void:
	_marks[picture] = [range(copies).map(func(_i: int) -> Decal: return _decal(picture)), 0]


func _decal(picture: String) -> Decal:
	var d := Decal.new()
	d.texture_albedo = load("res://assets/fx/%s.png" % picture)
	d.visible = false
	d.cull_mask = 1  # not on people, see Person
	d.upper_fade = 0.05
	d.lower_fade = 0.05
	d.distance_fade_enabled = true
	d.distance_fade_begin = 45.0
	d.distance_fade_length = 12.0
	add_child(d)
	return d


# ---------- using them ----------

## Throws out one handful of particles. dir: where most of them fly.
func burst(what: String, at: Vector3, dir: Vector3) -> void:
	var b: Array = _bursts[what]
	var e: GPUParticles3D = b[0][b[1]]
	b[1] = (b[1] + 1) % b[0].size()
	e.global_transform = Transform3D(_facing(dir), at)
	e.restart()


static func _facing(dir: Vector3) -> Basis:
	return Basis.looking_at(dir, Vector3.RIGHT if absf(dir.normalized().y) > 0.99 else Vector3.UP)


## Leaves a picture on a surface. It moves along with a car.
func mark(picture: String, on: Node3D, at: Vector3, normal: Vector3, size: float, deep := 0.4) -> Decal:  # deep, because what you see is not exactly where the collision shape is
	var m: Array = _marks[picture]
	var d: Decal = m[0][m[1]] if is_instance_valid(m[0][m[1]]) else _decal(picture)  # the car it was on may be gone
	m[0][m[1]] = d
	m[1] = (m[1] + 1) % m[0].size()
	var home: Node = on if on is Car else self
	if d.get_parent() != home:
		d.reparent(home, false)
	d.size = Vector3(size, deep, size)
	var b := _facing(normal) * Basis(Vector3.RIGHT, -PI / 2)  # decals look down their own y
	d.global_transform = Transform3D(b.rotated(normal, randf() * TAU), at)
	d.visible = true
	return d


func say(what: String, at: Vector3) -> void:
	_sounds[what].global_position = at
	_sounds[what].play()


## A bullet arrives. what: stone, metal or body.
func struck(on: Node3D, at: Vector3, normal: Vector3, dir: Vector3, what: String) -> void:
	say(what, at)
	if what == "body":
		burst("blood", at, (dir + normal * 0.7).normalized())
		burst("mist", at, normal)
		splash(at, dir)
		return
	var off := (dir.bounce(normal) + normal).normalized()
	if what == "metal" or randf() < 0.3:
		burst("sparks", at, off)
	mark("hole_" + what, on, at, normal, randf_range(0.055, 0.075) if what == "metal" else randf_range(0.10, 0.16))
	if what == "stone":
		burst("dust", at, normal)
		burst("chips", at, normal)
	if randf() < 0.22:
		say("whine", at)


## Blood on whatever is behind somebody who was hit, or on the ground.
func splash(at: Vector3, dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	for ray in [dir * 2.6, Vector3(dir.x * 0.8, -2.2, dir.z * 0.8)]:
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + ray, Geo.WORLD))
		if h:
			mark("blood_%d" % randi_range(1, 3), h.collider, h.position, h.normal, randf_range(0.35, 0.8))


## The pool under somebody who will not get up.
func bleed(who: Person) -> void:
	await get_tree().create_timer(1.6, false, true).timeout
	if not is_instance_valid(who) or not who.fall:
		return
	var at := who.fall.parts.Spine2.global_position as Vector3
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 1.5, Geo.WORLD))
	if h:
		var d := mark("pool", h.collider, h.position, h.normal, 0.2)
		create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT).tween_property(d, "size", Vector3(1.3, 0.4, 1.3) * Vector3(randf_range(0.7, 1.1), 1, 1), 9.0)


func flash(at: Vector3, dir: Vector3, power: float) -> void:
	var size := 0.8 + power * 0.25
	_flash.global_transform = Transform3D(Basis(Vector3.UP, 0).scaled(Vector3.ONE * size * randf_range(0.8, 1.2)), at + dir * 0.06)
	_light.global_position = at + dir * 0.3
	_light.light_energy = 2.2 + power * 1.6
	_flash.visible = true
	_light.visible = true
	burst("breath", at, dir)
	_next += 1
	var mine := _next
	await get_tree().create_timer(0.045, false).timeout
	if mine == _next:
		_flash.visible = false
		_light.visible = false


func tracer(from: Vector3, to: Vector3) -> void:
	var far := from.distance_to(to)
	if far < 3.0:
		return
	var m: MeshInstance3D = _tracers.pop_front()
	_tracers.append(m)
	var long := minf(far * 0.6, 14.0)
	var dir := (to - from) / far
	m.global_transform = Transform3D(_facing(dir) * Basis.from_scale(Vector3(1, 1, long)), from + dir * (1.2 + long / 2.0 + randf() * maxf(far - long - 1.2, 0.0)))
	m.visible = true
	await get_tree().create_timer(0.03, false).timeout
	m.visible = false


func shell(at: Vector3, v: Vector3, ground: float) -> void:
	var s: Dictionary = _shells.pop_front()
	_shells.append(s)
	s.node.global_position = at
	s.node.visible = true
	s.v = v * randf_range(0.8, 1.2)
	s.floor = ground + 0.006
	s.bounces = 0


# ---------- fire ----------

func _blaze(on: Car) -> Blaze:
	if not blazes.has(on):
		if _spare.is_empty():
			put_out(blazes.keys()[0])  # the oldest
		blazes[on] = _spare.pop_front()
	return blazes[on]


## An engine that will not last much longer.
func smoulder(on: Car) -> void:
	var b := _blaze(on)
	if not b.smoke.emitting:
		b.left = INF
		b.smoke.amount_ratio = 0.45
		_spread(b, Vector3(0.45, 0.05, 0.3))
		b.smoke.restart()


func ignite(on: Car) -> void:
	var b := _blaze(on)
	b.smoke.amount_ratio = 1.0
	b.flames.restart()
	b.light.visible = true
	b.sound.play()


func put_out(on: Car) -> void:
	if not blazes.has(on):
		return
	var b: Blaze = blazes[on]
	blazes.erase(on)
	b.smoke.emitting = false
	b.flames.emitting = false
	b.light.visible = false
	b.sound.stop()
	_spare.append(b)


func _spread(b: Blaze, reach: Vector3) -> void:
	b.smoke.process_material.emission_box_extents = reach
	b.flames.process_material.emission_box_extents = reach


func explode(on: Car, at: Vector3) -> void:
	smoulder(on)
	ignite(on)
	var b := _blaze(on)
	b.left = 26.0
	_spread(b, Vector3(0.6, 0.25, 1.5))
	for what in ["fireball", "soot", "embers", "debris"]:
		burst(what, at, Vector3.UP)
	boom.global_position = at
	boom.play()
	_flare.global_position = at + Vector3.UP * 1.5
	_flare.visible = true
	var t := create_tween()
	t.tween_property(_flare, "light_energy", 0.0, 0.7).from(15.0)
	t.tween_callback(_flare.hide)
	var h := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 3.0, Geo.WORLD))
	if h:
		mark("scorch", h.collider, h.position, h.normal, 6.5, 0.8)
	var cam := get_viewport().get_camera_3d() as ChaseCam
	if cam:
		cam.shake(clampf(2.4 - cam.global_position.distance_to(at) / 22.0, 0.0, 2.0))


func _process(dt: float) -> void:
	var eye := get_viewport().get_camera_3d()
	if eye:
		air.global_position = eye.global_position - eye.global_basis.z * 4.0
		spray.global_position = Vector3(eye.global_position.x, City.SEA_LEVEL + 0.2, City.PROM.y + 3.0)
		spray.emitting = absf(eye.global_position.z - City.PROM.y) < 45.0
	for on: Car in blazes.keys():
		var b: Blaze = blazes[on]
		b.global_transform = on.get_global_transform_interpolated() * Transform3D(Basis(), Vector3(0, 0.8, on.middle - (0.0 if on.wreck else on.half.z * 0.62)))
		b.light.light_energy = 3.2 * randf_range(0.7, 1.1) if b.left > 6.0 else b.left * 0.5
		b.left -= dt
		if b.left < 0.0:
			put_out(on)
		elif b.left < 8.0:  # only smoke at the end
			b.flames.emitting = false
			b.sound.volume_db = -20.0
	for s in _shells:
		if s.bounces > 3:
			continue
		var m: MeshInstance3D = s.node
		s.v.y -= GRAVITY * dt
		m.position += s.v * dt
		m.rotate_object_local(Vector3.RIGHT, dt * 22.0)
		if m.position.y < s.floor:
			m.position.y = s.floor
			s.v = Vector3(s.v.x * 0.5, -s.v.y * 0.35, s.v.z * 0.5)
			if s.bounces == 0:
				say("shell", m.position)
			s.bounces += 1
			if s.bounces > 3:
				m.rotation = Vector3(PI / 2, randf() * TAU, 0)
