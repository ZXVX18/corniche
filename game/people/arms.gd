class_name Arms extends SkeletonModifier3D
## Puts a gun into somebody's hands, on top of whatever the body is doing. The gun goes where it should be, and the hands follow it.

const HOLD := {  ## reach = metres from the shoulder to the web of the right hand, left = where the other wrist goes
	"pistol": {"reach": 0.50},
	"smg": {"long": true, "reach": 0.335, "left": Vector3(-0.040, -0.004, -0.215)},
	"shotgun": {"long": true, "reach": 0.375, "left": Vector3(-0.042, -0.034, -0.235)},
}
const GRIP := Transform3D(Vector3(0, -0.243, -0.970), Vector3(-1, 0, 0), Vector3(0, 0.970, -0.243), Vector3(0.028, 0.0, 0.075))  ## the right wrist, seen from the gun

var who: Person
var gun: Gun
var at := Vector3.ZERO  ## what the gun points at, in the world
var up := false  ## raised, or carried
var legs := 0.0  ## which way the hips go while the chest faces the target
var kick := 0.0
var _raised := 0.0
var _sk: Skeleton3D
var _turn: Quaternion  ## from the person to the skeleton


func ready_to_fire() -> bool:
	return _raised > 0.95


func _process_modification_with_delta(dt: float) -> void:
	_sk = get_skeleton()
	_raised = move_toward(_raised, 1.0 if up and gun else 0.0, dt * 6.0)
	kick *= exp(-dt * 13.0)
	if not gun:
		return
	var into := _sk.global_transform.affine_inverse() * who.global_transform
	var out := into.affine_inverse()
	_turn = into.basis.get_rotation_quaternion()
	var k := smoothstep(0.0, 1.0, _raised)
	var hold: Dictionary = HOLD[gun.kind]
	var long: bool = hold.get("long", false)
	if absf(legs) > 0.01:
		_spin("Pelvis", Vector3.UP, legs)
		_spin("Spine1", Vector3.UP, -legs * 0.5)
		_spin("Spine2", Vector3.UP, -legs * 0.5)
	var to := who.global_transform.affine_inverse() * at - Vector3(0.1, 1.45, 0)
	var pitch := atan2(to.y, Vector2(to.x, to.z).length()) * k
	var side := deg_to_rad(-32.0) * k if long else 0.0
	for b in ["Spine", "Spine1", "Spine2"]:
		_spin(b, Vector3.RIGHT, pitch * 0.18)
		_spin(b, Vector3.UP, side / 3.0)
	_spin("Head", Vector3.UP, -side)
	_spin("Head", Vector3.RIGHT, pitch * 0.4 - (0.16 if long else 0.05) * k)
	_spin("Head", Vector3.FORWARD, 0.16 * k if long else 0.0)

	var r := out * _place("R UpperArm")
	var l := out * _place("L UpperArm")
	var spot := r + Basis.from_euler(Vector3(pitch, 0, 0)) * Vector3(-0.075, 0.075, -hold.reach) if long else (r + l) / 2.0 + Basis.from_euler(Vector3(pitch, 0, 0)) * Vector3(0.03, 0.10, -hold.reach)
	var dir := who.global_transform.affine_inverse() * at - spot
	if dir.length() < 1.0 or dir.z > -0.2:
		dir = Vector3(0, tan(pitch), -1)
	var aimed := Transform3D(Basis.looking_at(dir), spot)
	aimed = aimed * Transform3D(Basis.from_euler(Vector3(0.045 * kick, 0, 0)), Vector3(0, 0.004, 0.022) * kick)
	var carried := out * _sk.get_bone_global_pose(_bone("R Hand")).orthonormalized() * GRIP.affine_inverse()
	if long:
		carried = Transform3D(Basis.looking_at(Vector3(-0.72, -0.38, -0.58)), (r + l) / 2.0 + Vector3(0.14, -0.31, -0.17))
	var pose := carried.orthonormalized().interpolate_with(aimed, k)
	var busy: float = sin(PI * clampf(1.0 - gun.reloading / gun.spec.reload, 0.0, 1.0)) if gun.reloading > 0.0 else 0.0
	busy = minf(busy * 1.8, 1.0)
	pose = pose * Transform3D(Basis.from_euler(Vector3(0.25, 0.15, 0.55) * busy), Vector3(-0.02, -0.07, 0.05) * busy)
	gun.transform = pose

	_hand("R", into * pose * GRIP, Vector3(0.55, -1, 0.15), 1.0)
	_curl("R", [10, 20, 20], [22, 38, 20], [62, 80, 40])
	var held: Transform3D
	if long:  # palm up under the fore-end
		held = Transform3D(_basis(Vector3(0.45, 0.10, -0.9), Vector3(-0.15, 1, 0.1)), hold.left)
	else:  # wrapped round the right hand
		held = Transform3D(_basis(Vector3(0.30, -0.35, -1), Vector3(1, 0.1, 0.25)), Vector3(-0.045, -0.035, 0.055))
	held = pose * held
	if busy > 0.0:  # down to the belt for the next magazine and back
		held.origin = held.origin.lerp(Vector3(-0.20, 1.0, -0.16), busy)
	var grab := 1.0 if long else maxf(k, busy)
	_hand("L", into * held, Vector3(-0.5, -1, 0.05), grab)
	if grab > 0.5:
		_curl("L", [5, 15, 15], [44, 56, 30], [46, 58, 30])


func _bone(b: String) -> int:
	return _sk.find_bone("Bip01 " + b)


func _place(b: String) -> Vector3:
	return _sk.get_bone_global_pose(_bone(b)).origin


## Turns a bone about an axis of the person.
func _spin(b: String, axis: Vector3, angle: float) -> void:
	who._turn_bone(_sk, _bone(b), Quaternion(_turn * axis, angle))


## A hand with its fingers along x and its palm towards y.
func _basis(x: Vector3, y: Vector3) -> Basis:
	x = x.normalized()
	y = (y - x * y.dot(x)).normalized()
	return Basis(x, y, x.cross(y))


## Brings a hand to a place in the skeleton. much: 0 leaves it to the clip that plays.
func _hand(side: String, to: Transform3D, elbow: Vector3, much: float) -> void:
	if much <= 0.0:
		return
	var names := ["UpperArm", "Forearm", "Hand"].map(func(b: String) -> String: return "Bip01 %s %s" % [side, b])
	var b := _sk.find_bone(names[2])
	to = _sk.get_bone_global_pose(b).orthonormalized().interpolate_with(to.orthonormalized(), much)
	var natural := _place(side + " Forearm") - (_place(side + " UpperArm") + _place(side + " Hand")) / 2.0
	who._bend(_sk, names, to.origin, natural.normalized().lerp((_turn * elbow).normalized(), clampf(much * maxf(_raised, 0.35) * 1.5, 0.0, 1.0)))
	_sk.set_bone_pose_rotation(b, _sk.get_bone_global_pose(_sk.get_bone_parent(b)).basis.get_rotation_quaternion().inverse() * to.basis.get_rotation_quaternion())


## Bends the fingers, in degrees for each joint.
func _curl(side: String, thumb: Array, index: Array, others: Array) -> void:
	for f in 5:
		var bend: Array = thumb if f == 0 else index if f == 1 else others
		for j in 3:
			var b := _bone("%s Finger%d%s" % [side, f, ["", "1", "2"][j]])
			_sk.set_bone_pose_rotation(b, _sk.get_bone_rest(b).basis.get_rotation_quaternion() * Quaternion(Vector3.BACK, deg_to_rad(bend[j])))
