class_name ChaseCam extends Camera3D
## Third-person camera. The mouse turns it; behind a moving car it drifts back by itself; walls push it closer.

var target: Node3D
var yaw := 0.0
var pitch := -0.08
var _idle := 9.0  ## seconds since the mouse last moved
var _arm := 1.0  ## how much of the full distance is free
var _back := 2.7
var _side := 0.42
var _was := Vector3.ZERO  ## target position at the last two physics ticks
var _now := Vector3.ZERO
var _pivot := Vector3.ZERO
var _from := Vector3.ZERO
var _blend := 1.0
var _probe := PhysicsShapeQueryParameters3D.new()
var aiming := false
var _jolt := Vector2.ZERO  ## recoil that settles again
var _shake := 0.0


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	far = 4000.0
	fov = 58.0
	_probe.shape = SphereShape3D.new()
	_probe.shape.radius = 0.16
	_probe.collision_mask = Geo.WORLD


func follow(t: Node3D, at_once := false) -> void:
	_from = _pivot
	_blend = 0.0 if target and not at_once else 1.0
	target = t
	_was = t.global_position
	_now = _was


## A shot throws the picture up and a little to the side.
func recoil(power: float) -> void:
	pitch = minf(pitch + 0.004 * power, 0.6)
	yaw += randf_range(-0.0025, 0.0025) * power
	_jolt += Vector2(randf_range(-0.004, 0.004), 0.011) * power


func shake(power: float) -> void:
	_shake = maxf(_shake, power)


func _physics_process(_dt: float) -> void:
	_was = _now
	_now = target.global_position


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		yaw = wrapf(yaw - e.relative.x * 0.0022, -PI, PI)
		pitch = clampf(pitch - e.relative.y * 0.0022, -1.2, 0.45)
		_idle = 0.0


func _process(dt: float) -> void:
	if not target:
		return
	_idle += dt
	var car := target as Car
	var pace := absf(car.speed()) if car else 0.0
	if car and _idle > 1.0 and pace > 1.5:
		yaw = lerp_angle(yaw, car.global_rotation.y, 1.0 - exp(-dt * minf(pace * 0.3, 3.2)))
		pitch = lerpf(pitch, -0.13, 1.0 - exp(-dt * 1.5))
	var ease_in := 1.0 - exp(-dt * 5.0)
	var ease_aim := 1.0 - exp(-dt * 11.0)
	_back = lerpf(_back, 5.6 + pace * 0.045 if car else 1.35 if aiming else 2.7, ease_aim if aiming else ease_in)
	_side = lerpf(_side, 0.0 if car else 0.50 if aiming else 0.42, ease_aim if aiming else ease_in)
	fov = lerpf(fov, 43.0 if aiming else 58.0 + clampf(pace - 8.0, 0.0, 34.0) * 0.42, ease_aim if aiming or fov < 57.0 else 1.0 - exp(-dt * 2.0))
	_jolt *= exp(-dt * 10.0)
	_shake *= exp(-dt * 3.2)
	_blend = minf(_blend + dt / 0.6, 1.0)
	var feet := _was.lerp(_now, Engine.get_physics_interpolation_fraction())
	_pivot = _from.lerp(feet + Vector3.UP * (car.half.y * 2.0 + 0.25 if car else 1.6 if target is Person else 0.5), smoothstep(0.0, 1.0, _blend))
	var view := Basis.from_euler(Vector3(pitch, yaw, 0))
	var throw := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * _shake * 0.03 if _shake > 0.01 else Vector3.ZERO
	_probe.transform.origin = _pivot
	_probe.motion = view * Vector3(_side, 0, _back)
	var free := get_world_3d().direct_space_state.cast_motion(_probe)[0]
	_arm = minf(free, lerpf(_arm, 1.0, 1.0 - exp(-dt * 4.0)))
	global_transform = Transform3D(Basis.from_euler(Vector3(pitch + _jolt.y, yaw + _jolt.x, 0) + throw), _pivot + _probe.motion * _arm)
