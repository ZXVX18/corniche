class_name Geo
## Tiny mesh builder: flat floors, boxes and fans with UVs in metres, grouped by material. Also makes invisible collision.

enum { WORLD = 1, CARS = 2, PEOPLE = 4, LOOSE = 8, OTHERS = 16, FALLEN = 32 }  ## collision layers. PEOPLE is you, OTHERS is everybody else, who cannot push things around. FALLEN lie on the ground

var _st := {}


func _tri(mat: Material, n: Vector3, p: Array[Vector3], uv: Array[Vector2]) -> void:
	if not _st.has(mat):
		_st[mat] = SurfaceTool.new()
		_st[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
		_st[mat].set_material(mat)
	var st: SurfaceTool = _st[mat]
	for i in [0, 2, 1]:  # inputs are counter-clockwise from outside; Godot wants clockwise
		st.set_normal(n)
		st.set_uv(uv[i])
		st.add_vertex(p[i])


func quad(mat: Material, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2) -> void:
	var n := (b - a).cross(c - a).normalized()
	_tri(mat, n, [a, b, c], [ua, ub, uc])
	_tri(mat, n, [a, c, d], [ua, uc, ud])


## Horizontal rectangle facing up. UV.x runs across from `base`, UV.y along the road.
func ground(mat: Material, x0: float, z0: float, x1: float, z1: float, y: float, along_x := true, base := 0.0) -> void:
	var uv := func(p: Vector3) -> Vector2: return Vector2(p.z - base, p.x) if along_x else Vector2(p.x - base, p.z)
	var p: Array[Vector3] = [Vector3(x0, y, z1), Vector3(x1, y, z1), Vector3(x1, y, z0), Vector3(x0, y, z0)]
	quad(mat, p[0], p[1], p[2], p[3], uv.call(p[0]), uv.call(p[1]), uv.call(p[2]), uv.call(p[3]))


func box(mat: Material, lo: Vector3, hi: Vector3) -> void:
	var c := func(x: int, y: int, z: int) -> Vector3: return Vector3(hi.x if x else lo.x, hi.y if y else lo.y, hi.z if z else lo.z)
	for f in [[[0, 0, 1], [1, 0, 1], [1, 1, 1], [0, 1, 1], 0], [[1, 0, 0], [0, 0, 0], [0, 1, 0], [1, 1, 0], 0],
			[[1, 0, 1], [1, 0, 0], [1, 1, 0], [1, 1, 1], 1], [[0, 0, 0], [0, 0, 1], [0, 1, 1], [0, 1, 0], 1],
			[[0, 1, 1], [1, 1, 1], [1, 1, 0], [0, 1, 0], 2], [[0, 0, 0], [1, 0, 0], [1, 0, 1], [0, 0, 1], 2]]:
		var p: Array[Vector3] = []
		var u: Array[Vector2] = []
		for i in 4:
			var v: Vector3 = c.callv(f[i])
			p.append(v)
			u.append([Vector2(v.x, -v.y), Vector2(v.z, -v.y), Vector2(v.x, v.z)][f[4]])
		quad(mat, p[0], p[1], p[2], p[3], u[0], u[1], u[2], u[3])


## Flat pie slice facing up, angles in degrees measured from +x towards +z.
func pie(mat: Material, centre: Vector3, r: float, a0: float, a1: float, steps := 12) -> void:
	for i in steps:
		var p: Array[Vector3] = [centre]
		for k in [1, 0]:
			var a := deg_to_rad(lerpf(a0, a1, float(i + k) / steps))
			p.append(centre + Vector3(cos(a), 0, sin(a)) * r)
		_tri(mat, Vector3.UP, p, [Vector2(p[0].z, p[0].x), Vector2(p[1].z, p[1].x), Vector2(p[2].z, p[2].x)])


func commit(parent: Node3D, label: String, solid := true) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	for mat in _st:
		_st[mat].generate_tangents()
		_st[mat].commit(mesh)
	var mi := MeshInstance3D.new()
	mi.name = label
	mi.mesh = mesh
	parent.add_child(mi)
	if solid:
		mi.create_trimesh_collision()
	return mi


## Invisible collision: a Shape3D, a box (Vector3 size) or a post (Vector2 radius, height) standing on `at`.
static func solid(parent: Node3D, what: Variant, at := Vector3.ZERO) -> StaticBody3D:
	var s := CollisionShape3D.new()
	if what is Shape3D:
		s.shape = what
	elif what is Vector3:
		s.shape = BoxShape3D.new()
		s.shape.size = what
		s.position.y = what.y / 2
	else:
		s.shape = CylinderShape3D.new()
		s.shape.radius = what.x
		s.shape.height = what.y
		s.position.y = what.y / 2
	var b := StaticBody3D.new()
	b.position = at
	b.add_child(s)
	parent.add_child(b)
	return b


## Many copies of one mesh in a single draw.
static func scatter(parent: Node3D, mesh: Mesh, at: Array[Transform3D], mat: Material = null, colors := PackedColorArray()) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = not colors.is_empty()
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, at[i])
		if mm.use_colors:
			mm.set_instance_color(i, colors[i])
	var node := MultiMeshInstance3D.new()
	node.multimesh = mm
	node.material_override = mat
	parent.add_child(node)
	return node
