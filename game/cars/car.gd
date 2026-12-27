class_name Car extends VehicleBody3D
## A drivable car. Faces -Z and stands on the ground at its origin. Whoever is at the wheel calls drive() every physics tick.

const SPECS := {  ## pull = m/s2 at full throttle, top = m/s, spring = stiffness, cabin = centre z and length of the upper box, lean = how far back the driver sits
	"hero": {"kg": 1450.0, "pull": 8.5, "top": 62.0, "grip": 1.7, "spring": 45.0, "motor": "hero", "cabin": Vector2(0.15, 2.1), "lean": 0.52},
	"sedan": {"kg": 1150.0, "pull": 5.4, "top": 41.0, "grip": 1.2, "spring": 30.0, "cabin": Vector2(0.30, 2.3), "lean": 0.28},
	"wagon": {"kg": 1250.0, "pull": 5.0, "top": 40.0, "grip": 1.2, "spring": 30.0, "cabin": Vector2(0.75, 3.0), "lean": 0.28},
	"van": {"kg": 1500.0, "pull": 4.4, "top": 36.0, "grip": 1.1, "spring": 28.0, "cabin": Vector2(0.10, 3.9), "lean": 0.12},
}
const REST := 0.24  ## spring length without load
const SAG := 4.0  ## how far a spring sinks under the parked car, times its stiffness (measured)
const SEA := -1.5
const MOTORS := {"old": [800, 1800, 3300, 5200], "hero": [900, 2300, 4300, 7200]}  ## revs of each recorded layer, see tools/sounds.py
const GEARS := [0.22, 0.38, 0.58, 0.80, 1.05]  ## speed at full revs in each gear, as a share of the top speed

const SMOKES := 45.0  ## health below which the engine smokes

signal crashed(force: float)  ## speed lost in one blow, in m/s

static var dark := false  ## headlights are on
static var _shared := {}
static var _tails: Array[StandardMaterial3D] = []
var id: String
var driver: Driver  ## somebody from the traffic, never the player
var body: Walker  ## somebody who died at the wheel
var health := 100.0
var burning := false
var wreck := false
var _fuse := 0.0  ## seconds until it explodes
var _looks: Array[Array] = []  ## [mesh, surface, material] of everything that burnt
var _model: Node3D
var spec: Dictionary
var half: Vector3  ## half the body's size
var middle: float  ## z of the body's centre
var hip: Vector3  ## where the driver's hips go
var wheel: Vector3  ## centre of the steering wheel
var deck: float  ## height of the cabin floor
var lamps: Array[SpotLight3D] = []
var engine: AudioStreamPlayer3D
var starter: AudioStreamPlayer3D
var tyres: AudioStreamPlayer3D
var road: AudioStreamPlayer3D
var latch: AudioStreamPlayer3D  ## doors
var bang: AudioStreamPlayer3D
var clatter: AudioStreamPlayer3D
var horn: AudioStreamPlayer3D
var revs := 0.0  ## engine turns per minute
var _gear := 0
var _load := 0.0  ## how hard the engine pulls, 0 to 1
var _running := 0.0  ## seconds since the engine was started
var _slide := 0.0
var _before := Vector3.ZERO  ## velocity one tick ago
var _hush := 0.0  ## one crash makes one sound
var _wheels: Array[VehicleWheel3D] = []
var _doors := {}
var _tail: StandardMaterial3D
var base := 2.6  ## distance between the axles
var _good: Transform3D  ## last place it stood properly on its wheels
var _lost := 0.0
var _steady := 0.0
var _smoke := 0.0  ## until the tyres throw up the next puff


static func create(kind: String, paint: Color, second := Color.TRANSPARENT) -> Car:
	var car := Car.new()
	var info: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/cars/%s.json" % kind))
	var model: Node3D = load("res://assets/cars/%s.glb" % kind).instantiate()
	model.rotation.y = PI
	car.add_child(model)
	car._model = model
	car.id = kind
	car.spec = SPECS[kind]
	var slots := _slots().duplicate()
	slots.paint = _paint(paint, kind == "hero")
	slots.paint2 = _paint(second if second.a > 0 else paint, false)
	car._tail = lamp(Color(0.32, 0.010, 0.008), Color(1.0, 0.04, 0.02), 5.0)
	_tails.append(car._tail)
	slots.taillight = car._tail
	Mats.apply(model, slots)
	for side in [-1.0, 1.0]:
		car._doors[side] = model.get_node_or_null("DoorL" if side < 0 else "DoorR")
		var l := SpotLight3D.new()
		l.position = Vector3(0.6 * side, 0.66, -2.25)
		l.rotation_degrees = Vector3(-4, -3 * side, 0)
		l.spot_range = 34.0
		l.spot_angle = 27.0
		l.spot_attenuation = 0.5  # flatter than in life, or the car behind you burns your rear white
		l.light_energy = 5.0
		l.light_volumetric_fog_energy = 0.8
		l.light_color = Color(1.0, 0.93, 0.8) if kind != "hero" else Color(0.86, 0.93, 1.0)
		l.visible = false
		car.add_child(l)
		car.lamps.append(l)
	car._make_solid(info, model)
	Mirror.show_in(car)
	car._make_sounds()
	return car


func _make_solid(info: Dictionary, model: Node3D) -> void:
	add_to_group("cars")
	collision_layer = Geo.CARS
	collision_mask = Geo.WORLD | Geo.CARS | Geo.LOOSE
	mass = spec.kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.34, 0)
	angular_damp = 0.5
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = 0.25  # slides along walls instead of sticking
	physics_material_override.bounce = 0.1
	var body: MeshInstance3D = model.get_node("Body")
	var box := body.get_aabb()
	half = box.size / 2
	middle = -box.get_center().z
	hip = Vector3(-info.hip[0], info.hip[1], -info.hip[2])  # models face +Z, cars -Z
	wheel = Vector3(-info.wheel[0], info.wheel[1], -info.wheel[2])
	deck = info.floor
	var belt := lerpf(0.30, box.end.y, 0.58)
	for part in [[Vector3(box.size.x * 0.94, belt - 0.30, box.size.z * 0.97), Vector3(0, (belt + 0.30) / 2, middle)],
			[Vector3(box.size.x * 0.76, box.end.y - belt, spec.cabin.y), Vector3(0, (box.end.y + belt) / 2, spec.cabin.x)]]:
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = part[0]
		s.position = part[1]
		add_child(s)
	base = info.front.z - info.rear.z
	var mesh: MeshInstance3D = model.get_node("Wheel")
	for axle in ["front", "rear"]:
		for side in [-1.0, 1.0]:
			var w := VehicleWheel3D.new()
			w.position = Vector3(info[axle].x * side, info.hub_y + REST - SAG / spec.spring, -info[axle].z)
			w.use_as_steering = axle == "front"
			w.use_as_traction = axle == "rear" or id == "hero"
			w.wheel_radius = info.radius
			w.wheel_rest_length = REST
			w.suspension_travel = REST
			w.suspension_stiffness = spec.spring
			w.suspension_max_force = mass * 40.0
			w.damping_compression = 0.6 * sqrt(spec.spring)
			w.damping_relaxation = 0.9 * sqrt(spec.spring)
			w.wheel_friction_slip = spec.grip
			w.wheel_roll_influence = 0.12
			var m: MeshInstance3D = mesh.duplicate()
			m.rotation.y = 0.0 if side > 0 else PI
			w.add_child(m)
			add_child(w)
			_wheels.append(w)
	mesh.free()


func _make_sounds() -> void:
	var layers := AudioStreamSynchronized.new()  # all layers run in step, drive() fades between them
	var motor: String = spec.get("motor", "old")
	layers.stream_count = MOTORS[motor].size()
	for i in layers.stream_count:
		layers.set_sync_stream(i, Sounds.looped("engine_%s_%d" % [motor, MOTORS[motor][i]]))
	engine = Sounds.speaker(self, layers, -60.0, 7.0)
	engine.position = Vector3(0, 0.6, -1.3)
	starter = Sounds.speaker(self, load("res://assets/sounds/engine_start.wav"), -6.0, 6.0)
	tyres = Sounds.speaker(self, Sounds.looped("tyres"), -60.0, 9.0)
	road = Sounds.speaker(self, Sounds.looped("road"), -60.0, 6.0)
	latch = Sounds.speaker(self, null, -5.0, 5.0)
	bang = Sounds.speaker(self, Sounds.any_of("crash", 3), 0.0, 14.0)
	clatter = Sounds.speaker(self, Sounds.any_of("clatter", 4, 1.2), -4.0, 9.0)
	horn = Sounds.speaker(self, load("res://assets/sounds/horn_%s.wav" % ("sedan" if id == "hero" else id)), 0.0, 13.0)
	for p in [bang, clatter]:
		p.max_polyphony = 3


func _ready() -> void:
	body_entered.connect(_touched)
	_good = global_transform
	for w in _wheels:
		w.brake = mass * 0.03


## Forward speed in m/s, negative in reverse.
func speed() -> float:
	return -global_basis.z.dot(linear_velocity)


## How far a point on the ground is from the bodywork.
func gap(p: Vector3) -> float:
	var at := to_local(p)
	return Vector2(maxf(absf(at.x) - half.x, 0.0), maxf(absf(at.z - middle) - half.z, 0.0)).length()


## The furthest the wheels can be turned at this speed, as much as the tyres can use.
func lock() -> float:
	return minf(0.6, atan(base * spec.grip * 11.0 / maxf(speed() ** 2, 1.0)))


## throttle and turn run from -1 to 1. Throttle against the motion brakes; turn 1 is full left.
func drive(throttle: float, turn: float, handbrake: bool, dt: float) -> void:
	sleeping = false
	var v := speed()
	var stopping := throttle * v < 0.0 and absf(v) > 0.7
	var top: float = spec.top if throttle > 0.0 else 9.0
	var push: float = 0.0 if stopping else throttle * spec.pull * mass * (1.0 - minf(absf(v) / top, 1.0) ** 2)
	var slow := 10.0 * absf(throttle) if stopping else 0.0 if throttle else 1.2 if absf(v) > 1.0 else 6.0
	steering = move_toward(steering, turn * lock(), dt * (1.8 if turn else 2.8))
	var pulling := _wheels.filter(func(w: VehicleWheel3D) -> bool: return w.use_as_traction).size()
	for w in _wheels:
		var locked := handbrake and w.position.z > 0.0
		w.engine_force = -push / pulling if w.use_as_traction and not locked else 0.0
		w.brake = mass * dt * (3.5 if locked else slow / 4.0)
		w.wheel_friction_slip = spec.grip * (0.55 if locked else 1.0)
	_tail.emission_energy_multiplier = 9.0 if stopping or handbrake else 5.0 if dark else 0.0
	if engine.playing:
		_sing(0.0 if stopping else absf(throttle), dt)


## Engine, tyres and road noise follow what the car is doing.
func _sing(throttle: float, dt: float) -> void:
	var v := absf(speed())
	var motor: Array = MOTORS[spec.get("motor", "old")]
	while _gear < GEARS.size() - 1 and v > GEARS[_gear] * spec.top * 0.94:
		_gear += 1
	while _gear > 0 and v < GEARS[_gear - 1] * spec.top * 0.66:
		_gear -= 1
	_load = move_toward(_load, throttle, dt * 5.0)
	var turning: float = v / (GEARS[_gear] * spec.top) * motor[-1]
	var idling: float = motor[0] + _load * motor[-1] * 0.28  # the clutch slips while pulling away
	revs = lerpf(revs, maxf(turning, idling), 1.0 - exp(-dt * 8.0))
	engine.pitch_scale = revs / 3000.0
	for i in motor.size():
		var share := 1.0
		if i > 0 and revs < motor[i]:
			share = clampf(inverse_lerp(motor[i - 1], motor[i], revs), 0.0, 1.0)
		elif i < motor.size() - 1 and revs > motor[i]:
			share = clampf(inverse_lerp(motor[i + 1], motor[i], revs), 0.0, 1.0)
		engine.stream.set_sync_stream_volume(i, linear_to_db(maxf(share, 0.001)))
	_running += dt
	engine.volume_db = lerpf(-15.0, -5.0, _load) + 5.0 * (revs / motor[-1]) + linear_to_db(clampf(maxf(_running - 0.7, throttle * _running) * 2.5, 0.001, 1.0))
	var slip := 0.0
	for w in _wheels:
		if w.is_in_contact():
			slip = maxf(slip, 1.0 - w.get_skidinfo())
	_slide = lerpf(_slide, slip * smoothstep(2.0, 8.0, linear_velocity.length()), 1.0 - exp(-dt * 12.0))
	tyres.volume_db = linear_to_db(maxf(_slide, 0.001)) - 4.0
	_smoke -= dt * _slide
	if _slide > 0.35 and _smoke < 0.0:
		_smoke = 0.035
		for w in _wheels:
			if w.is_in_contact() and w.get_skidinfo() < 0.6:
				get_tree().call_group("effects", "burst", "rubber", w.get_contact_point(), Vector3.UP - global_basis.z * 0.4)
	tyres.pitch_scale = 0.85 + 0.010 * v
	road.volume_db = linear_to_db(clampf(v / 40.0, 0.001, 1.0)) - 6.0
	road.pitch_scale = 0.8 + 0.012 * v


## Somebody sits down at the wheel, or leaves it.
func taken(on: bool) -> void:
	manned(on)
	contact_monitor = on
	max_contacts_reported = 4 if on else 0
	if on:
		if not engine.playing:  # or it still runs, because somebody just had to get out
			starter.play()
			hum(true, 0.0)
		add_to_group("driven")
	else:
		remove_from_group("driven")
		tyres.stop()
		road.stop()
		var t := create_tween()
		t.tween_property(engine, "volume_db", -60.0, 0.5)
		t.tween_callback(engine.stop)


## Starts or stops the sounds of driving. since: seconds since the engine was started.
func hum(on: bool, since := 0.7) -> void:
	_running = since
	revs = MOTORS[spec.get("motor", "old")][0]
	for p in [engine, tyres, road]:
		p.playing = on


## Wakes the car up and turns its lamps on, or parks it. No sounds.
func manned(on: bool) -> void:
	can_sleep = not on
	if not on:
		for w in _wheels:
			w.engine_force = 0.0
			w.brake = mass * 0.03
		_tail.emission_energy_multiplier = 5.0 if dark else 0.0
	for l in lamps:
		l.visible = dark and on
	if on:
		add_to_group("lit_cars")
	else:
		remove_from_group("lit_cars")


# ---------- damage ----------

func hurt(amount: float) -> void:
	if wreck or amount <= 0.0:
		return
	health -= amount
	if health < SMOKES:
		get_tree().call_group("effects", "smoulder", self)
	if health <= 0.0 and not burning:
		burning = true
		_fuse = randf_range(4.5, 7.0)
		get_tree().call_group("effects", "ignite", self)
		get_tree().call_group("traffic", "alarm", global_position, 15.0)
		if driver:
			var who := driver.rider
			driver.robbed(-1.0)
			who.flee(global_position)
	if health < -90.0:
		explode()


func explode() -> void:
	if wreck:
		return
	wreck = true
	burning = true
	health = minf(health, 0.0)
	sleeping = false
	for who in get_children():
		if who is Person:
			who.hurt(1000.0)
			if who is Walker:
				for m: MeshInstance3D in who.sk.find_children("*", "MeshInstance3D", true, false):
					m.material_override = _burnt()
	hum(false)
	horn.stop()
	for l in lamps:
		l.visible = false
	for part: Node3D in [_model] + _wheels:
		for m: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false):
			for i in m.get_surface_override_material_count():
				var was := m.get_surface_override_material(i)
				_looks.append([m, i, was])
				m.set_surface_override_material(i, _nothing() if was == _slots().glass else _burnt())
	for w in _wheels:
		w.suspension_stiffness = spec.spring * 0.6
	for side in _doors:
		if _doors[side]:
			_doors[side].rotation.y = side * randf_range(0.2, 0.9)
	apply_central_impulse(Vector3.UP * mass * randf_range(3.6, 5.2))
	apply_torque_impulse(global_basis * Vector3(randf_range(-0.6, 0.6), randf_range(-0.3, 0.3), randf_range(-0.7, 0.7)) * mass)
	var at := global_position + Vector3.UP * 0.6
	get_tree().call_group("effects", "explode", self, at)
	_blast(at)
	get_tree().call_group("traffic", "alarm", at, 70.0)


## Throws people, cars and chairs away and hurts them, less with distance.
func _blast(at: Vector3) -> void:
	const FAR := 9.0
	var ball := PhysicsShapeQueryParameters3D.new()
	ball.shape = SphereShape3D.new()
	ball.shape.radius = FAR
	ball.transform.origin = at
	ball.collision_mask = Geo.CARS | Geo.LOOSE | Geo.PEOPLE | Geo.OTHERS | Geo.FALLEN
	ball.exclude = [get_rid()]
	var near_by := {}  # once each, however many shapes they have
	for h in get_world_3d().direct_space_state.intersect_shape(ball, 64):
		near_by[h.collider] = true
	for what: Node3D in near_by:
		var to := what.global_position + Vector3.UP * 0.5 - at
		var near := clampf(1.15 - to.length() / FAR, 0.0, 1.0)
		var push := (to.normalized() + Vector3.UP * 0.6) * near
		if what is Person:
			if near > 0.3:
				what.topple(push * 8.0)
			what.hurt(190.0 * near)
		elif what is Car:
			what._hush = 0.5  # being thrown is not a crash
			what.sleeping = false
			what.apply_central_impulse(push * what.mass * 2.5)
			what.hurt(110.0 * near)
		else:
			what.apply_central_impulse(push * what.mass * 8.0)


static func _burnt() -> Material:
	return Mats.keep("burnt", func() -> Material:
		var m := Mats.flat(Color(0.23, 0.155, 0.12), 0.95, 0.1)
		m.albedo_texture = Mats.noise()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * 0.7
		m.metallic_specular = 0.2
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		return m)


## What is left of the windows.
static func _nothing() -> Material:
	return Mats.keep("nothing", func() -> Material:
		var m := StandardMaterial3D.new()
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0, 0, 0, 0)
		return m)


func _exit_tree() -> void:
	get_tree().call_group("effects", "put_out", self)


## Whom a bullet hits that flies through the windows: [the person, whether it is the head], or nothing.
func in_the_way(from: Vector3, dir: Vector3) -> Array:
	for who: Person in [driver.rider if driver else null, body]:
		for spot in [["Bip01 Head", Vector3(0.09, 0.02, 0), 0.17], ["Bip01 Spine2", Vector3.ZERO, 0.24], ["Bip01 Spine", Vector3.ZERO, 0.22]] if who else []:
			var at := who.sk.global_transform * (who.sk.get_bone_global_pose(who.sk.find_bone(spot[0])) * (spot[1] as Vector3)) - from
			if at.dot(dir) > 0.0 and at.cross(dir).length() < spot[2]:
				return [who, spot[0] == "Bip01 Head"]
	return []


## As good as new, before it goes back into the traffic.
func mend() -> void:
	health = 100.0
	burning = false
	get_tree().call_group("effects", "put_out", self)
	for d in get_children():
		if d is Decal:
			d.hide()
	if wreck:
		wreck = false
		for l in _looks:
			l[0].set_surface_override_material(l[1], l[2])
		_looks.clear()
		for w in _wheels:
			w.suspension_stiffness = spec.spring
		for side in _doors:
			if _doors[side]:
				_doors[side].rotation.y = 0.0
	if body:
		body.queue_free()
		body = null


func door(side: float, open: bool) -> void:
	latch.position = Vector3(side * half.x, 0.8, hip.z)
	latch.stream = load("res://assets/sounds/door_%s.wav" % ["open" if open else "close"])
	latch.play()
	if _doors.get(side):
		create_tween().set_trans(Tween.TRANS_SINE).tween_property(_doors[side], "rotation:y", side * 1.05 if open else 0.0, 0.3)


## Somewhere beside the car with floor under it, nothing in it, and no wall on the way. `first`: the side to try first, -1 is the driver's.
func free_spot(first: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	var x := first * (half.x + 0.45)
	var z := half.z + 0.6
	for p: Vector3 in [Vector3(x, 0, hip.z), Vector3(-x, 0, hip.z), Vector3(x, 0, 1.7), Vector3(-x, 0, 1.7), Vector3(x, 0, -1.7), Vector3(-x, 0, -1.7), Vector3(0, 0, z + middle), Vector3(0, 0, middle - z)]:
		var at := to_global(p)
		var floor_hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 1.5, Geo.WORLD))
		if floor_hit.is_empty():
			continue
		at = floor_hit.position
		var body := PhysicsShapeQueryParameters3D.new()
		body.shape = CapsuleShape3D.new()
		body.shape.radius = 0.26
		body.shape.height = 1.6
		body.transform.origin = at + Vector3.UP * 0.98
		body.collision_mask = Geo.WORLD | Geo.CARS
		body.exclude = [get_rid()]
		var wall := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.9, at + Vector3.UP * 0.9, Geo.WORLD)
		if space.intersect_shape(body, 1).is_empty() and space.intersect_ray(wall).is_empty():
			return at
	return global_position + Vector3.UP * (half.y * 2.0 + 0.2)  # boxed in on every side: climb out on the roof


## Teleports the car, standing still or already moving.
func place(t: Transform3D, v := Vector3.ZERO) -> void:
	global_transform = t
	linear_velocity = v
	angular_velocity = Vector3.ZERO
	sleeping = false
	_before = v
	_lost = 0.0
	_steady = 0.0
	reset_physics_interpolation()


func _physics_process(dt: float) -> void:
	if burning and not wreck:
		_fuse -= dt
		if _fuse < 0.0:
			explode()
	if sleeping or wreck:
		return
	var blow := (linear_velocity - _before).length()
	_before = linear_velocity
	_hush -= dt
	if blow > 2.5 and _hush < 0.0:
		_hush = 0.3
		bang.volume_db = remap(minf(blow, 14.0), 2.5, 14.0, -14.0, 3.0)
		bang.play()
		crashed.emit(blow)
		hurt((blow - 4.0) * 3.2)
		for who in get_children():
			if who is Person and blow > 8.0:
				who.hurt((blow - 8.0) * 2.5)
	var up := global_basis.y.y
	var standing := up > 0.9 and _wheels.all(func(w: VehicleWheel3D) -> bool: return w.is_in_contact())
	_steady = _steady + dt if standing else 0.0
	if _steady > 0.4:
		_good = global_transform
	if global_position.y < SEA or (up < 0.4 and linear_velocity.length() < 2.0):  # in the water, or on its side or roof
		_lost += dt
		if _lost > 1.3 or global_position.y < SEA * 2.0:
			place(Transform3D(Basis(Vector3.UP, _good.basis.get_euler().y), _good.origin + Vector3.UP * 0.25))
	else:
		_lost = 0.0


func _touched(what: Node) -> void:
	if what is RigidBody3D and what.collision_layer == Geo.LOOSE and linear_velocity.length() > 1.0:
		clatter.volume_db = remap(minf(linear_velocity.length(), 15.0), 1.0, 15.0, -12.0, 2.0)
		clatter.play()


static func _paint(color: Color, flakes: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.metallic = 0.75 if flakes else 0.15
	m.metallic_specular = 0.6
	m.roughness = 0.33 if flakes else 0.42
	m.roughness_texture = Mats.wear()  # a little dust here and there
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.55
	m.clearcoat_enabled = true
	m.clearcoat = 1.0
	m.clearcoat_roughness = 0.12 if flakes else 0.14  # sharper coats sparkle along panel edges
	m.cull_mode = BaseMaterial3D.CULL_BACK if flakes else BaseMaterial3D.CULL_DISABLED
	return m


static func _slots() -> Dictionary:
	if _shared.is_empty():
		var glass := StandardMaterial3D.new()
		glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		glass.albedo_color = Color(0.015, 0.022, 0.022, 0.62)
		glass.roughness = 0.03
		glass.metallic_specular = 0.9
		var dark := Mats.flat(Color(0.012, 0.012, 0.013), 0.55)
		_shared = {
			"glass": glass, "trim": dark, "tyre": Mats.flat(Color(0.018, 0.018, 0.019), 0.85), "tread": Mats.flat(Color(0.015, 0.015, 0.016), 0.95),
			"chrome": Mats.flat(Color(0.78, 0.77, 0.75), 0.12, 1.0), "rim": Mats.flat(Color(0.30, 0.30, 0.31), 0.35, 0.9),
			"rim_bright": Mats.flat(Color(0.72, 0.72, 0.72), 0.2, 1.0), "metal": Mats.flat(Color(0.5, 0.5, 0.5), 0.3, 1.0),
			"mirror": Mats.flat(Color(0.9, 0.9, 0.9), 0.02, 1.0), "disc": Mats.flat(Color(0.35, 0.35, 0.36), 0.35, 1.0),
			"brake": Mats.flat(Color(0.55, 0.08, 0.02), 0.4), "paint_dark": Mats.flat(Color(0.014, 0.015, 0.016), 0.6),
			"interior": Mats.flat(Color(0.030, 0.026, 0.024), 0.85), "leather": Mats.flat(Color(0.23, 0.12, 0.065), 0.6),
			"mech": Mats.flat(Color(0.05, 0.05, 0.052), 0.6, 0.5), "dash": Mats.flat(Color(0.02, 0.02, 0.02), 0.3),
			"plate": Mats.flat(Color(0.62, 0.62, 0.58), 0.5), "wood": Mats.pbr("wood_shutter", 0.8),
			"headlight": lamp(Color(0.80, 0.80, 0.76), Color(1.0, 0.93, 0.80), 9.0), 
			"signal": lamp(Color(0.62, 0.20, 0.02), Color(1.0, 0.35, 0.02), 0.0),
		}
		for m: BaseMaterial3D in [_shared.paint_dark, _shared.tyre, _shared.tread]:
			m.metallic_specular = 0.15  # or low light turns dark sills tan and tyres grey
		for m: BaseMaterial3D in _shared.values():
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _shared


static func lamp(off: Color, on: Color, power: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = off
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = on
	m.emission_energy_multiplier = 0.0
	m.set_meta("power", power)
	return m


## Head and tail lamps for every car at once.
static func lights(on: bool, tree: SceneTree) -> void:
	dark = on
	for m: StandardMaterial3D in [_slots().headlight] + _tails:
		m.emission_energy_multiplier = m.get_meta("power") if on else 0.0
	for c: Car in tree.get_nodes_in_group("lit_cars"):
		for l in c.lamps:
			l.visible = on
