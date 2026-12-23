class_name Player extends Person
## The person you control: walk and run on foot, get in and out of cars, aim and shoot.

const WALK := 1.65
const RUN := 5.6
const REACH := 2.4  ## how near a car has to be, measured to its bodywork
const AIM_WALK := 1.9
const SLOTS := ["", "pistol", "smg", "shotgun"]  ## keys 1 to 4
const TOUGH := 0.6  ## how much of a blow gets through to you
const REST := 5.0  ## seconds without a scratch until health comes back, up to half
const GOODBYE := 4.2  ## seconds from the last blow to the hospital

var cam: ChaseCam  ## nobody is in control until there is a camera
var car: Car
var busy := false  ## getting in or out
var _pace := 0.0
var _street: Node
var money := 250
var dying := -1.0  ## seconds since you died
var sees: Object  ## what is in the middle of the picture
var _sore := 0.0  ## seconds since the last blow
var _pocket: AudioStreamPlayer3D
var gun: Gun  ## in your hands
var aiming := false
var arms := Arms.new()
var _guns := {}
var _due := false  ## the trigger was pulled and nothing has happened yet
var _safe := false  ## the trigger has to be let go before it works again
var _up := 0.0  ## seconds the gun stays raised after a shot
var _drift := Vector3.ZERO  ## how you move while the gun is up


func _ready() -> void:
	_street = get_parent()
	_bump(true)
	add_to_group("you")
	_pocket = Sounds.speaker(self, load("res://assets/sounds/cash.wav"), -6.0, 4.0)
	arms.who = self
	sk.add_child(arms)


func _notification(what: int) -> void:
	if what == NOTIFICATION_UNPAUSED:
		_safe = true  # the click that ends a pause is not a shot


func _bump(on: bool) -> void:
	collision_layer = Geo.PEOPLE if on else 0
	collision_mask = Geo.WORLD | Geo.CARS | Geo.OTHERS | Geo.LOOSE if on else 0


func _physics_process(dt: float) -> void:
	_sore += dt
	if _sore > REST and health < 50.0:
		health = minf(health + dt * 5.0, 50.0)
	if not cam or busy:
		return
	if not car and _hit_by_a_car():
		return
	if Input.is_action_just_pressed("use"):
		var c := car_in_reach()
		if car:
			get_out()
		elif c:
			get_in(c)
		return
	if car:
		car.drive(Input.get_axis("back", "forward"), Input.get_axis("right", "left"), Input.is_action_pressed("handbrake"), dt)
		return
	_weapons(dt)
	var want := Input.get_vector("left", "right", "forward", "back").limit_length()
	if arms.up:
		_sidestep(want, dt)
		return
	arms.legs = move_toward(arms.legs, 0.0, dt * 6.0)
	_pace = move_toward(_pace, want.length() * (RUN if Input.is_action_pressed("run") else WALK), dt * (10.0 if want else 16.0))
	if want:
		turn_to(Vector3(want.x, 0, want.y).rotated(Vector3.UP, cam.yaw), 11.0, dt)
	step(-basis.z * _pace, dt)
	var real := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	_pace = minf(_pace, real + 1.0)  # leaning on a wall does not build up speed
	_drift = -basis.z * _pace
	gait(real)


# ---------- guns ----------

## Takes a gun in hand, or puts it away.
func take(kind: String) -> void:
	if gun:
		gun.visible = false
		gun.reloading = 0.0
	gun = null
	_due = false
	if kind:
		if not _guns.has(kind):
			_guns[kind] = Gun.make(kind)
			add_child(_guns[kind])
		gun = _guns[kind]
		gun.visible = true
		gun.say("draw")
	arms.gun = gun


## No guns at the wheel.
func _holster(on: bool) -> void:
	if gun:
		gun.visible = not on
		gun.reloading = 0.0
	arms.gun = null if on else gun
	arms.up = false
	arms.legs = 0.0
	aiming = false
	cam.aiming = false
	_due = false
	_up = 0.0


func _weapons(dt: float) -> void:
	for i in SLOTS.size():
		if Input.is_action_just_pressed("gun_%d" % i):
			take(SLOTS[i])
	var turn := int(Input.is_action_just_pressed("gun_up")) - int(Input.is_action_just_pressed("gun_down"))
	if turn:
		take(SLOTS[wrapi(SLOTS.find(gun.kind if gun else "") + turn, 0, SLOTS.size())])
	var pull := Input.is_action_pressed("shoot")
	_safe = _safe and pull
	aiming = gun != null and Input.is_action_pressed("aim")
	cam.aiming = aiming
	_up -= dt
	if gun:
		arms.at = _target()
		if Input.is_action_just_pressed("reload"):
			gun.reload()
		if Input.is_action_just_pressed("shoot") and not _safe:
			_due = true
		if gun.reloading > 0.0:
			_due = false
		if _due or pull and not _safe and gun.spec.get("auto", false):
			_up = 1.2
			if arms.ready_to_fire():
				if gun.fire(arms.at, self):
					_due = false
					arms.kick += gun.spec.kick
					cam.recoil(gun.spec.kick)
				elif gun.rounds == 0:
					_due = false
	arms.up = gun != null and (aiming or _up > 0.0)


## What is in the middle of the picture, from your own depth on.
func _target() -> Vector3:
	var dir := -cam.global_basis.z
	var from := cam.global_position + dir * maxf((global_position - cam.global_position).dot(dir) + 0.4, 0.5)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * Gun.REACH, Gun.EVERYTHING, [get_rid()]))
	sees = hit.collider if hit else null
	return hit.position if hit else from + dir * Gun.REACH


## Walks any way while the chest faces the target. The hips turn as far as legs do, beyond that the steps go backwards.
func _sidestep(want: Vector2, dt: float) -> void:
	rotation.y = lerp_angle(rotation.y, cam.yaw, 1.0 - exp(-18.0 * dt))
	_drift = _drift.move_toward(Vector3(want.x, 0, want.y).rotated(Vector3.UP, cam.yaw) * AIM_WALK, dt * 12.0)
	step(_drift, dt)
	var real := basis.inverse() * get_real_velocity()
	real.y = 0.0
	_pace = real.length()
	var way := atan2(-real.x, -real.z) if _pace > 0.2 else 0.0
	var back := absf(way) > PI * 0.6
	arms.legs = lerp_angle(arms.legs, way - PI * signf(way) if back else way, 1.0 - exp(-10.0 * dt))
	gait(_pace)
	if back:
		anim.speed_scale *= -1.0


# ---------- hurt ----------

func _hit_by_a_car() -> bool:
	for c: Car in get_tree().get_nodes_in_group("cars"):
		var v := Vector3(c.linear_velocity.x, 0, c.linear_velocity.z)
		if v.length() > 4.5 and c.gap(global_position) < 0.15 and (global_position - c.global_position).dot(v) > 0.0:
			_run_over(c, v)
			return true
	return false


func hurt(amount: float, push := Vector3.ZERO, at := global_position + Vector3.UP) -> void:
	var was := dead
	super(amount * TOUGH, push, at)
	_sore = 0.0
	cam.shake(clampf(amount / 40.0, 0.2, 1.2))
	if dead and not was:
		_die()


func topple(v: Vector3) -> void:
	if fall or in_car:
		return
	busy = true
	_holster(true)
	super(v)
	cam.follow(fall.parts.Pelvis)


func _rise() -> void:
	cam.follow(self)
	super()


func _got_up() -> void:
	busy = false
	_holster(false)


## Time slows down, and you wake up at the hospital with a little less money.
func _die() -> void:
	busy = true
	dying = 0.0
	if car:
		car.drive(0.0, 0.0, false, 0.02)
	get_tree().call_group("effects", "bleed", self)
	Engine.time_scale = 0.35
	while dying < GOODBYE:
		await get_tree().physics_frame
		if not get_tree().paused:
			dying += 1.0 / Engine.physics_ticks_per_second
	Engine.time_scale = 1.0
	dying = -1.0
	if fall:
		fall.let_go()
		fall = null
	health = 100.0
	money -= money / 10
	place(City.HOSPITAL, PI)
	cam.follow(self, true)
	cam.yaw = PI * 0.75
	cam.pitch = -0.08
	sk.reset_bone_poses()
	anim.play("m_idle_neutral_01")
	set_physics_process(true)


func earn(pounds: int) -> void:
	money += pounds
	_pocket.play()


# ---------- cars ----------


func car_in_reach() -> Car:
	var best: Car = null
	for c: Car in get_tree().get_nodes_in_group("cars"):
		if not c.wreck and c.gap(global_position) < REACH and c.linear_velocity.length() < 2.0 and (not best or c.gap(global_position) < best.gap(global_position)):
			best = c
	return best


func get_in(c: Car) -> void:
	busy = true
	_holster(true)
	_bump(false)
	var side := -1.0 if c.to_local(global_position).x < 0.0 else 1.0
	if c.driver:
		c.driver.robbed(-side)
	elif c.body:
		c.body.pulled_out(-side)
	var door := c.to_global(Vector3(side * (c.half.x + 0.4), 0.0, c.hip.z))
	door.y = global_position.y
	var far := door.distance_to(global_position)
	gait(minf(far * 3.0, 3.0))
	await _glide(door, c.global_rotation.y + side * PI / 2, clampf(far / 3.0, 0.05, 0.8))
	c.door(side, true)
	reparent(c)
	reset_physics_interpolation()
	cam.follow(c)
	anim.play("m_sit_chair_idle_neutral_01", 0.35)
	anim.speed_scale = 1.0
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(self, "rotation:x", c.spec.lean, 0.5)
	await _glide(seat(c), 0.0, 0.5, false)
	_hold_wheel(c)
	c.door(side, false)
	car = c
	in_car = c
	c.taken(true)
	busy = false


func get_out() -> void:
	busy = true
	var waited := 0.0
	while absf(car.speed()) > 0.8 and waited < 5.0:  # stop first
		var dt := get_physics_process_delta_time()
		car.drive(-signf(car.speed()), 0.0, false, dt)
		waited += dt
		await get_tree().physics_frame
		if dead or not car:
			return
	var c := car
	var spot := c.free_spot(-1.0)
	var side := signf(c.to_local(spot).x)
	c.door(side, true)
	_leave()
	cam.follow(self)
	await _alight(spot, c.global_rotation.y + side * PI / 2, 0.5, 1.4)
	c.door(side, false)
	gait(0.0)
	_bump(true)
	_holster(false)
	busy = false


## Puts the player somewhere on foot at once.
func place(at: Vector3, heading: float) -> void:
	if _tween:
		_tween.kill()
	if get_parent() != _street:
		_leave()
		cam.follow(self)
	busy = false
	_bump(true)
	_holster(false)
	global_position = at
	rotation = Vector3(0, heading, 0)
	velocity = Vector3.ZERO
	_pace = 0.0
	reset_physics_interpolation()


func _leave() -> void:
	if car:
		car.taken(false)
	car = null
	in_car = null
	reparent(_street)
	rotation = Vector3(0, rotation.y, 0)
	reset_physics_interpolation()
