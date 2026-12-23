class_name Fall extends PhysicalBoneSimulator3D
## A body with nobody in control: eleven stiff parts on joints that start in the pose the body had. Exists only while somebody is down.

const PARTS := [  ## bone, kg, joint: [swing, twist] or [how far a hinge bends] in degrees, then for limbs: the next bone, radius, metres beyond that bone
	["Pelvis", 12.0, []],
	["Spine2", 24.0, [42, 30]],
	["Head", 5.0, [50, 45]],
	["L UpperArm", 2.5, [105, 60], "L Forearm", 0.052, 0.0],
	["R UpperArm", 2.5, [105, 60], "R Forearm", 0.052, 0.0],
	["L Forearm", 2.0, [140], "L Hand", 0.042, 0.10],
	["R Forearm", 2.0, [140], "R Hand", 0.042, 0.10],
	["L Thigh", 9.0, [80, 30], "L Calf", 0.08, 0.0],
	["R Thigh", 9.0, [80, 30], "R Calf", 0.08, 0.0],
	["L Calf", 5.0, [135], "L Foot", 0.055, 0.0],
	["R Calf", 5.0, [135], "R Foot", 0.055, 0.0],
]
var parts := {}  ## name -> PhysicalBone3D
var _speed := 0.0  ## the fastest the chest came down so far


## Lets go of a skeleton while everything moves at v.
static func of(sk: Skeleton3D, v: Vector3) -> Fall:
	var f := Fall.new()
	var pose := range(sk.get_bone_count()).map(sk.get_bone_pose)
	sk.reset_bone_poses()  # joints measure their limits from the pose they are made in
	sk.add_child(f)
	for p in PARTS:
		f.parts[p[0]] = f._part(sk, p)
	for i in pose.size():
		sk.set_bone_pose(i, pose[i])
	f.physical_bones_start_simulation()
	for b: PhysicalBone3D in f.parts.values():
		b.linear_velocity = v
	for side in ["L", "R"]:  # the knees give way, one more than the other
		var give := randf_range(1.5, 6.0)
		f.parts[side + " Calf"].angular_velocity = -f.parts[side + " Calf"].global_basis.z * give
		f.parts[side + " Thigh"].angular_velocity = f.parts[side + " Thigh"].global_basis.z * give * 0.5
	return f


func _physics_process(_dt: float) -> void:
	_speed = maxf(_speed, -parts.Spine2.linear_velocity.y)
	if _speed > 1.5 and -parts.Spine2.linear_velocity.y < _speed * 0.4:  # something stopped it
		get_tree().call_group("effects", "say", "thud", parts.Spine2.global_position)
		_speed = 0.0


func _part(sk: Skeleton3D, p: Array) -> PhysicalBone3D:
	var b := PhysicalBone3D.new()
	b.bone_name = "Bip01 " + p[0]
	b.mass = p[1]
	b.collision_layer = Geo.FALLEN
	b.collision_mask = Geo.WORLD | Geo.CARS  # not each other, or crossed limbs would explode
	b.friction = 0.8
	b.angular_damp = 1.2
	b.linear_damp = 0.05
	if p[2].size() == 2:
		b.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		b.set("joint_constraints/swing_span", p[2][0])
		b.set("joint_constraints/twist_span", p[2][1])
	elif p[2]:
		b.joint_type = PhysicalBone3D.JOINT_TYPE_HINGE
		b.set("joint_constraints/angular_limit_enabled", true)
		b.set("joint_constraints/angular_limit_lower", -p[2][0])
		b.set("joint_constraints/angular_limit_upper", 0.0)
	var box := BoxShape3D.new()
	var pill := CapsuleShape3D.new()
	if p.size() > 3:  # these bones run along their own X
		var end: float = sk.get_bone_rest(sk.find_bone("Bip01 " + p[3])).origin.length() + p[5]
		pill.radius = p[4]
		pill.height = end + p[4]
		_solid(b, pill, Vector3(end / 2, 0, 0), Vector3(0, 0, PI / 2))
		if "Calf" in p[0]:
			box.size = Vector3(0.09, 0.24, 0.085)
			_solid(b, box, Vector3(end + 0.05, 0.06, 0))
	elif p[0] == "Pelvis":
		pill.radius = 0.115
		pill.height = 0.34
		_solid(b, pill, Vector3(0.03, 0, 0), Vector3(PI / 2, 0, 0))
	elif p[0] == "Spine2":
		box.size = Vector3(0.34, 0.19, 0.30)
		_solid(b, box, Vector3(0.01, 0.01, 0))
	else:
		var ball := SphereShape3D.new()
		ball.radius = 0.105
		_solid(b, ball, Vector3(0.085, 0.02, 0))
	add_child(b)
	return b


func _solid(b: PhysicalBone3D, shape: Shape3D, at: Vector3, turn := Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	c.rotation = turn
	b.add_child(c)


## Pushes the part that is nearest to this spot.
func hit(at: Vector3, push: Vector3) -> void:
	var nearest: PhysicalBone3D = parts.Pelvis
	for b: PhysicalBone3D in parts.values():
		if b.global_position.distance_to(at) < nearest.global_position.distance_to(at):
			nearest = b
	nearest.apply_impulse(push, at - nearest.global_position)


## Ends the fall and returns the pose of every bone, as seen from where the person is now.
func let_go() -> Array:
	var sk := get_skeleton()
	var into := sk.global_transform.affine_inverse()
	for p in PARTS:
		sk.set_bone_global_pose(sk.find_bone("Bip01 " + p[0]), into * parts[p[0]].global_transform)
	var pose := range(sk.get_bone_count()).map(sk.get_bone_pose)
	sk.reset_bone_poses()  # clips turn the bones but do not put them back in their places
	queue_free()
	return pose


## Where the hips are. The person itself stays where it stood.
func middle() -> Vector3:
	return parts.Pelvis.global_position
