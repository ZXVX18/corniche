class_name Person extends CharacterBody3D
## A Rocketbox character with the shared clip library. Faces -Z like everything else in the game.
## People stand by themselves and get out of the way of cars. Walker makes them go places, Player adds the controls.

const HIPS := Vector3(0, 0.59, 0)  ## where the hips are in the sitting clip

signal stepped  ## a foot lands
signal died(who: Person)

static var _libs := {}
static var _speeds := {}
var anim: AnimationPlayer
var sk: Skeleton3D
var health := 100.0
var dead: bool:
	get: return health <= 0.0
var fall: Fall  ## while they are down
var in_car: Car  ## that they sit in
var wits := randf_range(0.15, 0.95)  ## seconds before they jump out of the way of a car
var _startled := 0.0  ## seconds since they could have seen it
var _sex := "m"
var _clip: String  ## what they do when nothing is wrong
var _alarm := 0.0  ## seconds left of running from a car
var _away: Vector3
var _home: Transform3D
var _displaced := false
var _feet: AudioStreamPlayer3D
var _beat := -1
var _tween: Tween


func setup(id: String, clip: String, offset := 0.0) -> Person:
	var body: Node3D = load("res://assets/people/%s.glb" % id).instantiate()
	body.rotation.y = PI
	add_child(body)
	sk = body.find_children("*", "Skeleton3D", true, false)[0]
	for m: MeshInstance3D in sk.find_children("*", "MeshInstance3D", true, false):
		m.layers = 2 | Mirror.LAYER  # blood and holes land on layer 1 only
	Mats.flesh(sk, id)
	_sex = "f" if id.begins_with("female") else "m"
	_clip = clip
	anim = AnimationPlayer.new()
	body.add_child(anim)
	anim.root_node = NodePath("..")
	anim.add_animation_library("", _library(_sex))
	anim.play(clip)
	anim.seek(offset, true)
	var s := CollisionShape3D.new()
	s.shape = CapsuleShape3D.new()
	s.shape.radius = 0.27
	s.shape.height = 1.74
	s.position.y = 0.88
	add_child(s)
	_bump(true)
	_feet = Sounds.speaker(self, Sounds.any_of("step", 6), -12.0, 3.0)
	return self


## Whether anything can be touched. Off while sitting in a car or lying down.
func _bump(on: bool) -> void:
	collision_layer = Geo.OTHERS if on else 0
	collision_mask = Geo.WORLD | Geo.CARS | Geo.LOOSE if on else 0


static func _library(sex: String) -> AnimationLibrary:
	if not _libs.has(sex):
		var src: Node = load("res://assets/people/anims_%s.glb" % sex).instantiate()
		var player: AnimationPlayer = src.find_children("*", "AnimationPlayer", true, false)[0]
		var lib: AnimationLibrary = player.get_animation_library(player.get_animation_library_list()[0])
		for a in lib.get_animation_list():
			lib.get_animation(a).loop_mode = Animation.LOOP_NONE if a.ends_with("_stop") else Animation.LOOP_LINEAR
		if sex == "f":  # only men were recorded crouching
			lib.add_animation("m_crouch_idle", _library("m").get_animation("m_crouch_idle"))
		_libs[sex] = lib
		_speeds.merge(JSON.parse_string(FileAccess.get_file_as_string("res://assets/people/speeds_%s.json" % sex)))
		src.free()
	return _libs[sex]


## Plays the clip that fits a ground speed, in step with the last one so the feet do not skip.
func gait(speed: float) -> void:
	if fall:
		return
	var clip := _sex + ("_idle_neutral_01" if speed < 0.15 else "_walk_neutral" if speed < 2.3 else "_run_neutral" if speed < 4.4 else "_run_fast_01")
	if anim.current_animation != clip:
		var phase := anim.current_animation_position / anim.current_animation_length if anim.current_animation else 0.0
		anim.play(clip, 0.2)
		anim.seek(phase * anim.current_animation_length, true)
	anim.speed_scale = clampf(speed / _speeds[clip], 0.6, 1.5) if _speeds[clip] > 0.0 else 1.0


## Moves along the ground with gravity, kerbs and walls taken care of.
func step(flat: Vector3, dt: float) -> void:
	velocity = Vector3(flat.x, velocity.y - 14.0 * dt, flat.z)
	move_and_slide()
	_listen()


## Notices when a foot lands: at 0.07 and 0.57 of the way through a walking clip, 0.32 and 0.82 for running.
func _listen() -> void:
	var clip := anim.current_animation
	var running := "_run_" in clip
	if not running and not "_walk_" in clip:
		_beat = -1
		return
	var beat := floori((anim.current_animation_position / anim.current_animation_length + 1.0 - (0.32 if running else 0.07)) * 2.0) % 2
	if _beat >= 0 and beat != _beat and is_on_floor():
		_feet.volume_db = -1.0 if running else -7.0
		_feet.play()
		stepped.emit()
	_beat = beat


func turn_to(dir: Vector3, rate: float, dt: float) -> void:
	rotation.y = lerp_angle(rotation.y, atan2(-dir.x, -dir.z), 1.0 - exp(-rate * dt))


func _physics_process(dt: float) -> void:
	_watch_for_cars()
	if _alarm > 0.0:
		_alarm -= dt
		turn_to(_away, 14.0, dt)
		step(_away * 5.0, dt)
		gait(5.0)
	else:
		_live(dt)


## What they do while no car comes at them: stay where they are, or go back there.
func _live(dt: float) -> void:
	if not _displaced:
		return
	var to := _home.origin - position
	to.y = 0.0
	if to.length() > 0.15:
		gait(1.4)
		turn_to(to, 6.0, dt)
		step(to.normalized() * 1.4, dt)
	else:
		_displaced = false
		transform = _home
		anim.play(_clip, 0.4)
		anim.speed_scale = 1.0


## Cars that come at them. After a moment they jump aside, and whoever is too slow gets hit.
func _watch_for_cars() -> void:
	var seen := false
	for c: RigidBody3D in get_tree().get_nodes_in_group("driven"):
		var v := Vector3(c.linear_velocity.x, 0, c.linear_velocity.z)
		if v.length() < 1.5:
			continue
		var rel := global_position - c.global_position
		rel.y = 0.0
		var ahead := rel.dot(v.normalized())
		var side := rel - v.normalized() * ahead
		if c.gap(global_position) < 0.2 and v.length() > 2.5:
			_run_over(c, v)
			return
		if ahead > -2.6 and ahead < 4.0 + v.length() * 0.9 and side.length() < 2.0:
			seen = true
			if _startled < wits:
				continue
			if _alarm <= 0.0 and not _displaced:
				_home = transform
				_displaced = true
			_away = (side if side.length() > 0.05 else v.cross(Vector3.UP)).normalized()
			_alarm = 0.45
	_startled = _startled + get_physics_process_delta_time() if seen else 0.0


func _run_over(c: Car, v: Vector3) -> void:
	var out := global_position - c.to_global(Vector3(0, 0, c.middle))
	out.y = 0.0
	var force := 0.9 * (v.length() - 1.0) ** 2
	if v.length() < 4.5:  # a shove
		_away = out.normalized()
		_alarm = 0.4
	else:  # onto the bonnet and off to one side
		topple(v)
		for b: PhysicalBone3D in fall.parts.values():  # the legs go first, the head last
			var high := clampf((b.global_position.y - global_position.y) / 1.6, 0.0, 1.0)
			b.linear_velocity = v * lerpf(1.15, 0.45, high) + out.normalized() * 1.2 + Vector3.UP * minf(v.length() * lerpf(0.36, 0.12, high), 5.0)
	hurt(force)


# ---------- hurt ----------

## push: in kg m/s. at: where it hits them.
func hurt(amount: float, push := Vector3.ZERO, at := global_position + Vector3.UP) -> void:
	var was := dead
	health = maxf(health - amount, 0.0)
	if dead and not was:
		if _tween:
			_tween.kill()
		if in_car:
			_slump()
		else:
			topple(velocity)
		died.emit(self)
	if fall and push:
		fall.hit(at, push)
	elif push and not dead and not in_car:
		var f := Flinch.new()
		f.axis = Vector3.UP.cross(push).normalized() * minf(push.length() / 100.0, 0.5) + Vector3.UP * randf_range(-0.3, 0.3)
		sk.add_child(f)


## Loses control of the body. Who is still alive gets up again after a while.
func topple(v: Vector3) -> void:
	if fall:
		return
	set_physics_process(false)
	_bump(false)
	anim.pause()
	fall = Fall.of(sk, v)
	await _seconds(randf_range(1.8, 2.8))
	while fall and not dead and fall.parts.Pelvis.linear_velocity.length() > 0.4:
		await _seconds(0.2)
	if fall and not dead:
		_rise()


func _seconds(s: float) -> void:
	await get_tree().create_timer(s, false, true).timeout


## Gets up where the body lies: from the pose of the fall over a crouch, facing the feet after lying on the back.
func _rise() -> void:
	var at := fall.middle()
	var way: Vector3 = fall.parts.Spine2.global_position - at
	if fall.parts.Spine2.global_basis.y.y > 0.0:
		way = -way
	var down := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 2.0, Geo.WORLD)
	var ground := get_world_3d().direct_space_state.intersect_ray(down)
	global_position = ground.position if ground else at
	rotation.y = atan2(-way.x, -way.z)
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	var was := Pose.new()
	was.bones = fall.let_go()
	fall = null
	sk.add_child(was)
	_bump(true)
	anim.play("m_crouch_idle")
	await create_tween().set_trans(Tween.TRANS_SINE).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_property(was, "influence", 0.0, 0.8).finished
	was.queue_free()
	if fall:
		return
	anim.play(_sex + "_idle_neutral_01", 0.5)
	await _seconds(0.5)
	if fall:
		return
	set_physics_process(true)
	_got_up()


## The body gives way for a moment where it was hit.
class Flinch extends SkeletonModifier3D:
	var axis: Vector3  ## in the world, its length is the angle
	var _t := 0.0

	func _process_modification_with_delta(dt: float) -> void:
		_t += dt
		var sk := get_skeleton()
		var much := sin(minf(sqrt(_t / 0.42), 1.0) * PI)
		var local := sk.global_basis.inverse() * axis
		for b in ["Bip01 Spine1", "Bip01 Spine2", "Bip01 Neck"]:
			var i := sk.find_bone(b)
			var over := sk.get_bone_global_pose(sk.get_bone_parent(i)).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(i, over.inverse() * Quaternion(local.normalized(), local.length() * much * 0.4) * over * sk.get_bone_pose_rotation(i))
		if _t > 0.42:
			queue_free()


## Holds the skeleton in a pose, as far as its influence goes.
class Pose extends SkeletonModifier3D:
	var bones: Array

	func _process_modification_with_delta(_dt: float) -> void:
		for i in bones.size():
			get_skeleton().set_bone_pose(i, bones[i])


## What to do after getting up.
func _got_up() -> void:
	pass


## Dies at the wheel.
func _slump() -> void:
	var over := sk.global_transform.basis.inverse() * in_car.global_basis.x
	for b in ["Bip01 Spine", "Bip01 Spine1", "Bip01 Neck"]:
		_turn_bone(sk, sk.find_bone(b), Quaternion(over.normalized(), -0.32))


# ---------- in a car ----------

## Where somebody at the wheel has their feet, measured in the car.
func seat(c: Car) -> Vector3:
	return c.hip - Basis(Vector3.RIGHT, c.spec.lean) * HIPS


## Freezes the sitting pose and bends arms and legs so the hands hold the wheel and the feet reach the pedals.
func _hold_wheel(c: Car) -> void:
	anim.advance(0.0)
	anim.stop(true)
	var into := sk.global_transform.affine_inverse() * c.global_transform
	var drop := c.deck + 0.09 - c.hip.y  # ankles just above the cabin floor
	for side in [-1.0, 1.0]:
		var s := "Bip01 L " if side < 0 else "Bip01 R "
		_bend(sk, [s + "Thigh", s + "Calf", s + "Foot"], into * (c.hip + Vector3(0.11 * side, drop, -sqrt(0.55 - drop * drop))), into.basis * Vector3(0.2 * side, 1, 0))
		_bend(sk, [s + "UpperArm", s + "Forearm", s + "Hand"], into * (c.wheel + Vector3(0.17 * side, 0.02, 0.08)), into.basis * Vector3(0.7 * side, -1, 0))
	var head := sk.find_bone("Bip01 Head")  # eyes on the road, not on the roof
	_turn_bone(sk, head, Quaternion((into.basis * Vector3.RIGHT).normalized(), -0.85 * c.spec.lean))


## Two-bone reach: puts the end of a limb on a spot, with the joint pushed towards `pole`. All in skeleton space.
func _bend(sk: Skeleton3D, names: Array, to: Vector3, pole: Vector3) -> void:
	var b: Array = names.map(sk.find_bone)
	var at := func(i: int) -> Vector3: return sk.get_bone_global_pose(b[i]).origin
	var a: Vector3 = at.call(0)
	var upper := a.distance_to(at.call(1))
	var lower: float = at.call(1).distance_to(at.call(2))
	var far := clampf(a.distance_to(to), absf(upper - lower) + 0.02, (upper + lower) * 0.995)
	var dir := (to - a).normalized()
	var along := (upper * upper - lower * lower + far * far) / (2.0 * far)
	var joint := a + dir * along + (pole - dir * pole.dot(dir)).normalized() * sqrt(maxf(upper * upper - along * along, 0.0))
	_turn_bone(sk, b[0], Quaternion((at.call(1) - a).normalized(), (joint - a).normalized()))
	_turn_bone(sk, b[1], Quaternion((at.call(2) - at.call(1)).normalized(), (a + dir * far - at.call(1)).normalized()))


func _turn_bone(sk: Skeleton3D, bone: int, by: Quaternion) -> void:
	var over := sk.get_bone_global_pose(sk.get_bone_parent(bone)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(bone, over.inverse() * by * over * sk.get_bone_pose_rotation(bone))


## From the seat to a spot beside the car. Gets up only when the roof is no longer overhead.
func _alight(spot: Vector3, heading: float, seconds: float, pace: float) -> void:
	anim.play(_sex + "_sit_chair_idle_neutral_01")
	create_tween().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).tween_callback(gait.bind(pace)).set_delay(seconds * 0.55)
	await _glide(spot, heading, seconds)


## Slides to a spot without physics, turning on the way.
func _glide(to: Vector3, heading: float, seconds: float, world := true) -> void:
	_tween = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(self, "global_position" if world else "position", to, seconds)
	_tween.tween_property(self, "rotation:y", rotation.y + angle_difference(rotation.y, heading), seconds)
	await _tween.finished
