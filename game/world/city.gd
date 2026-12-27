class_name City extends Node3D
## Port Asal: a seafront boulevard and four blocks behind it. +Z is the sea, -Z is inland, the sun sets towards -X.
## Cars keep right, so the boulevard lanes next to the houses run west (-X).

const WEST := Vector2(4.5, 13.3)  ## z-range of each strip of the boulevard, building line at z = 0
const MEDIAN := Vector2(13.3, 16.3)
const EAST := Vector2(16.3, 22.9)
const PROM := Vector2(22.9, 30.0)
const UP := [-90.0, 0.0, 90.0]  ## x of the streets that run inland
const ALONG := [-52.5, -111.5]  ## z of the streets behind the seafront
const ALLEYS := [-23.0, -82.0]  ## z of the back alleys, each runs through two blocks
const ROAD := 3.5  ## half width of the carriageway in those streets
const LOT := 6.5  ## from the middle of such a street to the houses
const ZONE := 10.2  ## from the middle of a junction to the far side of its zebra crossings
const EDGE := 96.5  ## houses on the far side of the outer streets
const TOP := -118.0  ## houses on the far side of the last street
const TOWER := Vector3(0, 0.17, -127.5)
const TURN := 150.0  ## the median ends here, so there is room to turn round
const GATE := 165.0  ## the old town wall
const REACH := 190.0
const HOSPITAL := Vector3(114, 0.17, 3.2)  ## where you wake up after you died
const STEP := 0.17  ## pavement height
const SEA_LEVEL := -2.4
const SIZE := {"corner_a": Vector2(22, 20), "corner_b": Vector2(24, 20), "row_a": Vector2(17, 17), "row_b": Vector2(14, 16), "row_c": Vector2(20, 18), "row_d": Vector2(11, 15)}

const LOOKS := [
	{"wall": "painted_plaster_wall", "tint": "d2b482", "trim": "ddd0b4", "wood": "2d5f58", "frame": "e6dfcf", "grime": 0.75},
	{"wall": "white_stucco", "tint": "d3c8b2", "trim": "bdb19c", "wood": "6e4d35", "frame": "4a4038", "grime": 0.85},
	{"wall": "painted_plaster_wall", "tint": "c49a80", "trim": "ddd2bc", "wood": "35594a", "frame": "e9e2d2", "grime": 0.7},
	{"wall": "yellow_plaster", "tint": "cbb48a", "trim": "cfc4ac", "wood": "426c86", "frame": "dcd8cc", "grime": 0.9},
	{"wall": "white_stucco", "tint": "a7b2a8", "trim": "cbc6b4", "wood": "7d3a28", "frame": "e2ddd0", "grime": 0.8},
	{"wall": "painted_plaster_wall", "tint": "d9c7a0", "trim": "e2d8c0", "wood": "3c4f5e", "frame": "ddd6c6", "grime": 0.65},
]

var shots := [
	{"name": "hero", "from": Vector3(1.6, 1.85, 9.9), "to": Vector3(-14, 2.3, 7.6), "fov": 58.0, "hour": 18.2},
	{"name": "corner", "from": Vector3(12.5, 1.7, 21.8), "to": Vector3(-9.5, 8.2, 0), "fov": 60.0, "hour": 18.2},
	{"name": "car", "from": Vector3(-16.4, 0.95, 9.0), "to": Vector3(-10.6, 0.72, 5.7), "fov": 40.0, "hour": 18.2},
	{"name": "sea", "from": Vector3(-5, 1.8, 27.2), "to": Vector3(-40, 2.0, 37), "fov": 58.0, "hour": 18.2},
	{"name": "dusk", "from": Vector3(12.5, 1.7, 21.8), "to": Vector3(-9.5, 7.2, 0), "fov": 60.0, "hour": 19.2},
	{"name": "night", "from": Vector3(1.6, 1.85, 9.9), "to": Vector3(-14, 2.6, 7.0), "fov": 58.0, "hour": 21.0},
	{"name": "street", "from": Vector3(-1.2, 1.7, -30), "to": Vector3(0.4, 7.5, -127), "fov": 50.0, "hour": 18.2},
	{"name": "market", "from": Vector3(-10, 1.9, -51.5), "to": Vector3(-60, 2.6, -53), "fov": 58.0, "hour": 18.2},
	{"name": "square", "from": Vector3(8.5, 1.6, -108.5), "to": Vector3(-0.5, 11.0, -127), "fov": 62.0, "hour": 18.2},
	{"name": "laundry", "from": Vector3(91, 1.7, -24), "to": Vector3(89.5, 7.0, -80), "fov": 58.0, "hour": 18.2},
	{"name": "alley", "from": Vector3(-79, 1.7, -23.4), "to": Vector3(-40, 2.6, -22.8), "fov": 58.0, "hour": 18.2},
	{"name": "gate", "from": Vector3(-128, 1.8, 9.5), "to": Vector3(-165, 4.6, 16), "fov": 50.0, "hour": 18.2},
	{"name": "market_night", "from": Vector3(-10, 1.9, -51.5), "to": Vector3(-60, 2.6, -53), "fov": 58.0, "hour": 21.0},
	{"name": "square_night", "from": Vector3(8.5, 1.6, -108.5), "to": Vector3(-0.5, 11.0, -127), "fov": 62.0, "hour": 21.0},
]
var rng := RandomNumberGenerator.new()
var dice := RandomNumberGenerator.new()  ## for everything that is not the seafront
var player: Player
var people: Array[Person] = []
var posts: Array[Array] = []  ## everybody who stands somewhere: what _person() needs to know, and who it is now
var cars: Array[Car] = []
var moving: Array[Car] = []  ## those that stand in a lane until the traffic starts
var roads: Roads
var traffic: Traffic
var loose: Array[RigidBody3D] = []  ## things a car can knock over
var palms: Array[Vector3] = []
var vines: Array[MeshInstance3D] = []
var stalls: Array[RigidBody3D] = []
var hands: Array = []  ## of the tower clock, [hour, minute] for each side
var _atlas: Texture2D
var _slots := {}
var _ramps := PackedVector3Array()
var _shapes := {}
var _aircon: Array = []  ## where, and whether the sun gets there
var _shop_lights: Array[Transform3D] = []
var _lanterns: Array[Transform3D] = []
var _bulbs: Array[Transform3D] = []
var _cables: Array[Transform3D] = []


func _ready() -> void:
	rng.seed = 5
	rng.state = -5947623520511753237  # keeps every palm, rock and chair on the seafront where it was approved
	dice.seed = 11
	_atlas = Signs.atlas(self)
	_streets()
	_sea()
	_buildings()
	_clock()
	_planting()
	_climbers()
	_lamps()
	_props()
	_market()
	_alleys()
	_overhead()
	_far_shore()
	_hospital()
	_cars()
	roads = Roads.new()
	traffic = Traffic.new()
	traffic.city = self
	traffic.roads = roads
	add_child(traffic)
	_people()


# ---------- ground ----------

## zebras: [area in world metres x0, z0, x1, z1, whether traffic there runs along x], four at most.
func _road(solid: Vector4, dashed: Vector2, zebras := [], base := "worn_asphalt") -> ShaderMaterial:
	var area := PackedVector4Array()
	var along := PackedFloat32Array()
	for i in 4:
		area.append(zebras[i][0] if i < zebras.size() else Vector4.ONE * -999.0)
		along.append(zebras[i][1] if i < zebras.size() else 0.0)
	return Mats.shader("road", {
		"albedo_tex": Mats.tex(base), "normal_tex": Mats.tex(base, "n"), "arm_tex": Mats.tex(base, "arm"), "solid": solid, "dashed": dashed,
		"zebra": area, "zebra_along_x": along,
	})


func _streets() -> void:
	var none := Vector4.ONE * -99.0
	var bare := _road(none, Vector2.ONE * -99.0)
	var west := _road(Vector4(2.2, 8.6, -99, -99), Vector2(5.5, -99))
	var east := _road(Vector4(0.2, 6.4, -99, -99), Vector2(3.3, -99))
	var side := _road(none, Vector2(ROAD, -99), [], "asphalt_02")
	var pave := Mats.paving("square_concrete_pavers", 2.0, Color(1.05, 1.16, 1.26))
	var prom := Mats.paving("concrete_pavers_02", 1.9, Color(1.35, 1.38, 1.36))
	var band := Mats.paving("patterned_paving_02", 1.6)
	var soil := Mats.pbr("coast_sand_01", 2.6, Color(0.62, 0.55, 0.46))
	var yard := Mats.paving("concrete_floor_worn_001", 3.0, Color(0.86, 0.84, 0.80))
	var g := Geo.new()

	var from := -REACH  # the boulevard, from junction to junction
	for x: float in UP + [REACH + 9.0]:
		g.ground(west, from, WEST.x, x - 9.0, WEST.y, 0, true, WEST.x)
		g.ground(bare, from, MEDIAN.x, x - 9.0, MEDIAN.y, 0)
		g.ground(east, from, EAST.x, x - 9.0, EAST.y, 0, true, EAST.x)
		from = x + 9.0
	for x: float in UP:
		var front := _road(none, Vector2.ONE * -99.0, [[Vector4(x - 6.9, 4.8, x - 4.1, 13.1), 1.0], [Vector4(x - 6.9, 16.5, x - 4.1, 22.7), 1.0],
			[Vector4(x - 3.3, -2.6, x + 3.3, 0.2), 0.0], [Vector4(x + 4.1, 4.8, x + 6.9, 13.1), 1.0]])
		g.ground(front, x - 9.0, WEST.x, x + 9.0, EAST.y, 0)
		g.ground(front, x - LOT, -4, x + LOT, WEST.x, 0)
		var south := -4.0
		for z: float in ALONG:
			g.ground(side, x - ROAD, z + ZONE, x + ROAD, south, 0, false, x - ROAD)
			south = z - ZONE
			var zebras := [[Vector4(x - 3.3, z + 6.9, x + 3.3, z + 9.7), 0.0]]
			if z > ALONG[-1]:
				zebras.append([Vector4(x - 3.3, z - 9.7, x + 3.3, z - 6.9), 0.0])
			for s in [-8.3, 8.3]:
				if absf(x + s) < 90.0:
					zebras.append([Vector4(x + s - 1.4, z - 3.3, x + s + 1.4, z + 3.3), 1.0])
			g.ground(_road(none, Vector2.ONE * -99.0, zebras), x - ZONE, z - ZONE, x + ZONE, z + ZONE, 0)
	for z: float in ALONG:
		for i in 2:
			g.ground(side, UP[i] + ZONE, z - ROAD, UP[i + 1] - ZONE, z + ROAD, 0, true, z - ROAD)

	var kerbs: Array[Transform3D] = []
	var paint := PackedColorArray()
	for i in 2:
		for z in [[ALONG[0] + ROAD, WEST.x], [ALONG[1] + ROAD, ALONG[0] - ROAD]]:
			var a := Vector2(UP[i] + ROAD, z[0])
			var b := Vector2(UP[i + 1] - ROAD, z[1])
			_kerb(_island(g, pave, a, b, 3.0, yard), kerbs, paint)
	for m in [[-TURN, -82.5 - 15.0], [-82.5, -7.5], [7.5, 82.5], [82.5 + 15.0, TURN]]:
		_kerb(_island(g, soil, Vector2(m[0], MEDIAN.x), Vector2(m[1], MEDIAN.y), 1.5), kerbs, paint)
	for s in [-1.0, 1.0]:  # pavement on the far side of the outer streets, round the corner from the boulevard
		g.ground(pave, minf(s * REACH, s * EDGE), 0, maxf(s * REACH, s * EDGE), WEST.x, STEP)
		g.ground(pave, minf(s * EDGE, s * (EDGE - 3.0)), TOP + 3.0, maxf(s * EDGE, s * (EDGE - 3.0)), 1.5, STEP)
		g.pie(pave, Vector3(s * EDGE, STEP, 1.5), 3.0, 0.0 if s < 0 else 90.0, 90.0 if s < 0 else 180.0)
		g.ground(pave, minf(s * EDGE, s * (EDGE + 4.0)), -4.0, maxf(s * EDGE, s * (EDGE + 4.0)), 0, STEP)  # under the cut-off corner
		g.ground(pave, minf(s * 12.5, s * 16.5), TOP - 4.0, maxf(s * 12.5, s * 16.5), TOP, STEP)
	g.ground(pave, -EDGE, TOP, EDGE, TOP + 3.0, STEP)
	g.ground(band, -12.5, TOP - 20.0, 12.5, TOP, STEP)  # the square with the clock tower
	var inner := EDGE - 3.0
	_kerb(bend([Vector2(-REACH, WEST.x), Vector2(-inner, WEST.x), Vector2(-inner, TOP + 3.0), Vector2(inner, TOP + 3.0), Vector2(inner, WEST.x), Vector2(REACH, WEST.x)], [3.0, 0.0, 0.0, 3.0]), kerbs, paint)
	g.ground(prom, -REACH, PROM.x + 0.9, REACH, PROM.y, STEP)
	g.ground(band, -REACH, PROM.x, REACH, PROM.x + 0.9, STEP)
	_kerb([Vector3(-REACH, 0, PROM.x), Vector3(REACH, 0, PROM.x)], kerbs, paint)
	g.commit(self, "Ground")

	var stone := BoxMesh.new()
	stone.size = Vector3(0.985, 0.30, 0.26)
	var km := Mats.pbr("concrete_wall_008", 1.0).duplicate() as ORMMaterial3D
	km.vertex_color_use_as_albedo = true
	km.uv1_scale = Vector3(1.2, 0.5, 1)
	Geo.scatter(self, stone, kerbs, km, paint)
	var slope := ConcavePolygonShape3D.new()  # feet and wheels ride up a gentle invisible slope, not a step
	slope.backface_collision = true
	slope.set_faces(_ramps)
	Geo.solid(self, slope)


## A raised patch with round corners, a and b are opposite corners (x, z). With `middle` it is a city block, and that is the floor of its alley.
## Returns the line its kerb follows.
func _island(g: Geo, mat: Material, a: Vector2, b: Vector2, r: float, middle: Material = null) -> Array[Vector3]:
	var cuts := [a.y, b.y]
	if middle:
		cuts = [a.y, a.y + 18.0, a.y + 34.0, b.y]  # houses are 15 to 20 m deep
	for i in cuts.size() - 1:
		g.ground(middle if i == 1 else mat, a.x + r, cuts[i], b.x - r, cuts[i + 1], STEP)
	for x in [a.x, b.x - r]:
		if b.y - a.y > r * 2.0 + 0.01:
			g.ground(mat, x, a.y + r, x + r, b.y - r, STEP)
	g.pie(mat, Vector3(b.x - r, STEP, b.y - r), r, 0, 90)
	g.pie(mat, Vector3(a.x + r, STEP, b.y - r), r, 90, 180)
	g.pie(mat, Vector3(a.x + r, STEP, a.y + r), r, 180, 270)
	g.pie(mat, Vector3(b.x - r, STEP, a.y + r), r, 270, 360)
	var start := Vector2((a.x + b.x) / 2.0, b.y)
	return bend([start, b, Vector2(b.x, a.y), a, Vector2(a.x, b.y), start], [r, r, r, r])


## A line on the ground (x, z) with its inner corners rounded off. Radius 0 keeps a corner sharp.
static func bend(line: Array, radius: Array) -> Array[Vector3]:
	var out: Array[Vector3] = [Vector3(line[0].x, 0, line[0].y)]
	for i in range(1, line.size() - 1):
		var a: Vector2 = (line[i] - line[i - 1]).normalized()
		var b: Vector2 = (line[i + 1] - line[i]).normalized()
		var r: float = radius[i - 1]
		for k in (9 if r > 0.0 else 1):
			var t := k * PI / 16.0
			var p: Vector2 = line[i] + (b - a) * r + (a * sin(t) - b * cos(t)) * r
			out.append(Vector3(p.x, 0, p.y))
	out.append(Vector3(line[-1].x, 0, line[-1].y))
	return out


## Whether the median is open here, so nothing may stand on it.
func _open(x: float, margin := 0.0) -> bool:
	return absf(x) > TURN - margin or UP.any(func(c: float) -> bool: return absf(x - c) < 7.5 + margin)


func _kerb(path: Array[Vector3], out: Array[Transform3D], paint: PackedColorArray) -> void:
	for i in path.size() - 1:
		var d := path[i + 1] - path[i]
		if d.length() < 0.01:
			continue
		for side: Vector3 in [d.cross(Vector3.UP).normalized() * 0.36, d.cross(Vector3.DOWN).normalized() * 0.36]:
			var low := side + Vector3.DOWN * 0.02
			var top := Vector3.UP * STEP
			_ramps.append_array([path[i] + low, path[i + 1] + low, path[i + 1] + top, path[i] + low, path[i + 1] + top, path[i] + top])
		var n := maxi(1, roundi(d.length()))
		for k in n:
			var t := Transform3D(Basis.looking_at(d.cross(Vector3.UP)), path[i] + d * (k + 0.5) / n + Vector3(0, 0.035, 0))
			out.append(t.scaled_local(Vector3(d.length() / n, 1, 1)))
			var c := Color(1.45, 1.42, 1.35) if (out.size() / 2) % 2 else Color(0.10, 0.10, 0.10)
			paint.append(c * dice.randf_range(0.8, 1.05))


func _sea() -> void:
	var stone := Mats.pbr("seaworn_sandstone_brick", 2.2, Color(1.1, 1.02, 0.92))
	var cap := Mats.pbr("white_stucco", 2.0, Color(0.72, 0.65, 0.55))
	var g := Geo.new()
	g.box(stone, Vector3(-REACH, SEA_LEVEL - 1, PROM.y), Vector3(REACH, STEP + 0.72, PROM.y + 0.55))
	g.box(cap, Vector3(-REACH, STEP + 0.72, PROM.y - 0.07), Vector3(REACH, STEP + 0.86, PROM.y + 0.62))
	g.commit(self, "SeaWall")
	var blocks: Array[Transform3D] = []
	for i in 260:
		var p := Vector3(rng.randf_range(-REACH, REACH), 0, PROM.y + 1.6 + absf(rng.randfn(0, 1.7)))
		p.y = SEA_LEVEL + 0.55 - (p.z - PROM.y) * 0.22 + rng.randf_range(-0.3, 0.3)
		blocks.append(Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.8, 1.15)), p))
	var cube := BoxMesh.new()
	cube.size = Vector3.ONE * 1.7
	var bm := Mats.pbr("concrete_wall_008", 1.0).duplicate() as ORMMaterial3D
	bm.uv1_scale = Vector3(3, 2, 1)
	Geo.scatter(self, cube, blocks, bm)
	var ra := Mats.ripples(3)
	var rb := Mats.ripples(11)
	# waves near the street, then flat water a little lower that runs under everything (the last number is where foam starts)
	for spec in [[Vector2(420, 130), Vector2i(340, 106), Vector3(0, SEA_LEVEL, 95), PROM.y + 4.0], [Vector2(6000, 3600), Vector2i(8, 4), Vector3(0, SEA_LEVEL - 0.35, 1200), -9999.0]]:
		var plane := PlaneMesh.new()
		plane.size = spec[0]
		plane.subdivide_width = spec[1].x
		plane.subdivide_depth = spec[1].y
		var mi := MeshInstance3D.new()
		mi.mesh = plane
		mi.material_override = Mats.shader("sea", {"ripple_a": ra, "ripple_b": rb, "shore_z": spec[3]})
		mi.position = spec[2]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)


# ---------- buildings ----------

func _look(i: int, info: Dictionary) -> Dictionary:
	var key := [i, info.ground, info.floor]
	if not _slots.has(key):
		var k: Dictionary = LOOKS[i]
		_slots[key] = {
			"wall": Mats.wall(k.wall, Color(k.tint), 3.2, k.grime, info.ground, info.floor),
			"stone": Mats.wall("white_stucco", Color(k.trim), 2.4, k.grime * 0.8, info.ground, info.floor, 0.7),
			"wood": Mats.painted("wood_shutter", 1.1, Color(k.wood), 0.7), "frame": Mats.painted("wood_shutter", 0.9, Color(k.frame), 0.5),
			"glass": _shared("glass", func() -> Material: return Mats.shader("window")),
			"shopglass": _shared("shop", func() -> Material: return Mats.shader("window", {"shop": true})),
			"metal": Mats.flat(Color(0.035, 0.035, 0.038), 0.5, 0.4), "roof": Mats.pbr("concrete_floor_worn_001", 3.0),
			"awning": _shared("awning", func() -> Material: return Mats.shader("fabric")),
			"cloth": _shared("cloth", func() -> Material: return Mats.shader("fabric", {"striped": false})),
			"roller": Mats.pbr("painted_metal_shutter", 1.6, Color(k.wood).lerp(Color(0.8, 0.8, 0.8), 0.45)),
			"sign": _shared("sign", func() -> Material: return Mats.shader("sign", {"atlas": _atlas})),
			"door": Mats.pbr("wood_shutter", 1.4, Color(0.55, 0.45, 0.4)), "tank": Mats.flat(Color(0.60, 0.60, 0.58), 0.45),
		}
	return _slots[key]


## A one-off made of old stone. Returns the node.
func _landmark(id: String, at: Vector3, turn: float, extra := {}) -> Node3D:
	var node: Node3D = load("res://assets/buildings/%s.glb" % id).instantiate()
	node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), at)
	add_child(node)
	var slots: Dictionary = _look(0, {"ground": 4.7, "floor": 3.7}).duplicate()
	slots.wall = Mats.pbr("seaworn_sandstone_brick", 2.4, Color(1.18, 1.08, 0.94))
	slots.stone = Mats.pbr("white_stucco", 2.0, Color(0.80, 0.72, 0.60))
	slots.roof = slots.stone
	slots.merge(extra, true)
	Mats.apply(node, slots)
	for m: MeshInstance3D in [node.get_node("Shell"), node.get_node("Detail")]:
		Geo.solid(m, m.mesh.create_trimesh_shape())
	return node


## The tower on the square, with hands that show the hour of the game.
func _clock() -> void:
	var face := Car.lamp(Color(0.78, 0.74, 0.64), Color(1.0, 0.86, 0.62), 1.5)
	face.roughness = 0.4
	get_tree().get_meta("lamp_mats").append(face)
	_landmark("clock", TOWER, 0, {"dial": face})
	for side in 4:
		var pair: Array[Node3D] = []
		for size: Vector3 in [Vector3(0.11, 0.86, 0.03), Vector3(0.07, 1.26, 0.03)]:  # hour, minute
			var hub := Node3D.new()
			hub.transform = Transform3D(Basis(Vector3.UP, side * PI / 2.0), TOWER).translated_local(Vector3(0, 17.3, 2.22 + 0.04 * pair.size()))
			var m := MeshInstance3D.new()
			m.mesh = BoxMesh.new()
			m.mesh.size = size
			m.position.y = size.y * 0.40
			m.material_override = Mats.flat(Color(0.02, 0.02, 0.022), 0.45, 0.3)
			hub.add_child(m)
			add_child(hub)
			pair.append(hub)
		hands.append(pair)


## Sets the tower clock.
func show_hour(h: float) -> void:
	for pair: Array in hands:
		pair[0].rotation.z = -TAU * fmod(h, 12.0) / 12.0
		pair[1].rotation.z = -TAU * fmod(h, 1.0)


func _shared(key: String, make: Callable) -> Material:
	if not _slots.has(key):
		_slots[key] = make.call()
	return _slots[key]


## block: the house stands back to back with another one, with an alley in between.
func _building(id: String, at: Vector3, turn: float, look: int, block: bool) -> void:
	if not _slots.has(id):
		_slots[id] = JSON.parse_string(FileAccess.get_file_as_string("res://assets/buildings/%s.json" % id))
	var info: Dictionary = _slots[id]
	var node: Node3D = load("res://assets/buildings/%s.glb" % id).instantiate()
	node.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(turn)), at)
	add_child(node)
	Mats.apply(node, _look(look, info))
	var sunny := turn == 0.0 and at.z > -1.0  # only the seafront sees the sun, elsewhere small parts need no shadow
	var detail: MeshInstance3D = node.get_node("Detail")
	if sunny:
		_shade(detail, detail, 50.0)
	detail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	detail.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	var shell: MeshInstance3D = node.get_node("Shell")
	if not _shapes.has(id):
		var faces := shell.mesh.get_faces()
		for i in detail.mesh.get_surface_count():  # doors and glass close the openings in the walls
			if detail.mesh.surface_get_material(i).resource_name in ["b_door", "b_roller", "b_glass", "b_shopglass"]:
				var a: Array = detail.mesh.surface_get_arrays(i)
				var points: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				for k: int in a[Mesh.ARRAY_INDEX]:
					faces.append(points[k])
		_shapes[id] = ConcavePolygonShape3D.new()
		_shapes[id].set_faces(faces)
	Geo.solid(shell, _shapes[id])

	var size: Vector2 = SIZE[id]
	var cut := 1.7 if id.begins_with("corner") else 0.0  # their corner is cut off
	var solid := OccluderInstance3D.new()  # whatever is behind this box is not drawn
	solid.occluder = BoxOccluder3D.new()
	solid.occluder.size = Vector3(size.x - cut, info.height, size.y - 0.9 - cut)
	solid.position = Vector3((size.x + cut) / 2.0 * (-1.0 if id == "corner_a" else 1.0), info.height / 2.0, -(size.y + 0.3 + cut) / 2.0)
	node.add_child(solid)
	for p: Array in info.props:
		var t := node.transform * Transform3D(Basis(Vector3.UP, deg_to_rad(p[4])), Vector3(p[1], p[2], p[3]))
		var seafront := t.origin.z > -1.0
		if p[0] == "ac" or (p[0] == "vent" and block):
			_aircon.append([t, sunny and p[0] == "ac"])
		elif p[0] == "lamp" and not seafront:
			_lanterns.append(t)
		elif p[0] in ["sign", "lantern"] and absf(t.origin.x) < (60.0 if seafront else 100.0):
			_shop_lights.append(t)


## Houses side by side, from left to right as seen from the street.
func _row(from: Vector3, turn: float, houses: Array, block := false) -> void:
	var along := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(turn))
	for h: Array in houses:
		var width: Vector3 = along * SIZE[h[0]].x
		_building(h[0], from + (width if h[0] == "corner_a" else Vector3.ZERO), turn, h[1], block)
		from += width


## Gives a detailed mesh a stand-in that casts its shadow, up to a distance (0 = always).
func _shade(detailed: MeshInstance3D, caster: MeshInstance3D, until: float) -> void:
	var s: MeshInstance3D = caster.duplicate()
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	s.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	s.visibility_range_end = until
	detailed.get_parent().add_child(s)
	detailed.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	detailed.gi_mode = GeometryInstance3D.GI_MODE_DISABLED


func _buildings() -> void:
	# Four blocks. Each has two rows back to back: a corner house, two others and a corner house are always 77 m.
	_row(Vector3(-83.5, STEP, 0), 0, [["corner_b", 1], ["row_a", 2], ["row_b", 3], ["corner_a", 0]], true)
	_row(Vector3(-6.5, STEP, -46), 180, [["corner_b", 3], ["row_c", 5], ["row_d", 0], ["corner_a", 2]], true)
	_row(Vector3(6.5, STEP, 0), 0, [["corner_b", 1], ["row_a", 0], ["row_b", 4], ["corner_a", 5]], true)
	_row(Vector3(83.5, STEP, -46), 180, [["corner_b", 4], ["row_b", 2], ["row_a", 1], ["corner_a", 3]], true)
	_row(Vector3(-83.5, STEP, -59), 0, [["corner_b", 5], ["row_d", 3], ["row_c", 4], ["corner_a", 1]], true)
	_row(Vector3(-6.5, STEP, -105), 180, [["corner_b", 0], ["row_b", 1], ["row_a", 4], ["corner_a", 5]], true)
	_row(Vector3(6.5, STEP, -59), 0, [["corner_b", 2], ["row_a", 5], ["row_b", 0], ["corner_a", 4]], true)
	_row(Vector3(83.5, STEP, -105), 180, [["corner_b", 5], ["row_c", 3], ["row_d", 2], ["corner_a", 0]], true)
	# Houses that close the view on the other side of the outer streets.
	_row(Vector3(-EDGE, STEP, -20), 90, [["row_a", 3], ["row_b", 5], ["row_c", 0], ["row_d", 4], ["row_a", 1], ["row_c", 2]])
	_row(Vector3(EDGE, STEP, -119), -90, [["row_c", 4], ["row_a", 2], ["row_d", 5], ["row_b", 1], ["row_a", 3], ["row_c", 0]])
	_row(Vector3(-EDGE, STEP, TOP), 0, [["row_a", 0], ["row_c", 3], ["row_b", 5], ["row_d", 1], ["corner_a", 2]])
	_row(Vector3(12.5, STEP, TOP), 0, [["corner_b", 3], ["row_d", 0], ["row_a", 4], ["row_c", 1], ["row_b", 5]])
	_row(Vector3(-12.5, STEP, TOP - 20), 0, [["row_b", 1], ["row_d", 5]])  # behind the clock tower
	# The seafront goes on to the old town wall.
	_row(Vector3(-180.5, STEP, 0), 0, [["row_b", 0], ["row_a", 5], ["row_d", 4], ["row_c", 3], ["corner_a", 1]])
	_row(Vector3(EDGE, STEP, 0), 0, [["corner_b", 0], ["row_d", 2], ["row_c", 5], ["row_a", 3], ["row_b", 1]])
	_landmark("gate", Vector3(-GATE, 0, 30.5), 90)
	_landmark("gate", Vector3(GATE, 0, -2), -90)
	var unit: Node3D = load("res://assets/props/exterior_aircon_unit/exterior_aircon_unit.gltf").instantiate()
	var kinds := unit.find_children("*", "MeshInstance3D", true, false)
	for i in _aircon.size():  # separate nodes, not one batch: the scan is heavy and each must simplify with distance
		var m: MeshInstance3D = kinds[i % kinds.size()].duplicate()
		m.transform = _aircon[i][0].translated_local(Vector3(0, 0, 0.2))
		m.visibility_range_end = 160.0 if _aircon[i][1] else 60.0  # there are 1600 of them, each a heavy scan
		add_child(m)
		if _aircon[i][1]:
			_shade(m, m, 40.0)
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	unit.free()
	for i in _shop_lights.size():
		_glow(_shop_lights[i].origin + Vector3(0, -0.5, 0), 6.5, 1.5, 45.0,
			[Color(1.0, 0.74, 0.47), Color(1.0, 0.68, 0.40), Color(0.80, 0.92, 1.0), Color(1.0, 0.82, 0.60), Color(1.0, 0.60, 0.46)][i % 5])
	var lantern: Node3D = load("res://assets/props/street_lamp_02/street_lamp_02.gltf").instantiate()
	for t in _lanterns:
		var l: Node3D = lantern.duplicate()
		l.transform = t
		add_child(l)
		for m: MeshInstance3D in l.find_children("*", "MeshInstance3D", true, false):
			m.visibility_range_end = 90.0
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_glow(t * Vector3(0, 0.55, 0.75), 11.0, 2.6, 60.0)
		_bulbs.append(Transform3D(Basis(), t * Vector3(0, 0.62, 0.55)))
	lantern.free()


## A street light without a shadow, on after dark, up to a distance.
func _glow(at: Vector3, reach: float, power: float, until: float, tint := Color(1.0, 0.76, 0.48)) -> void:
	var o := OmniLight3D.new()
	o.position = at
	o.omni_range = reach
	o.light_energy = power
	o.light_color = tint
	o.light_volumetric_fog_energy = 0.0  # hundreds of them, and no beam to see
	o.distance_fade_enabled = true
	o.distance_fade_begin = until
	o.add_to_group("street_lights")
	add_child(o)


# ---------- things on the street ----------

## kg: 0 = fixed in place, more = a loose object that cars knock around, less = no collision at all. Returns the last part it made.
func _prop(id: String, at: Vector3, turn := 0.0, size := 1.0, kg := 0.0) -> PhysicsBody3D:
	var body: PhysicsBody3D
	var n: Node3D = load("res://assets/props/%s/%s.gltf" % [id, id]).instantiate()
	var parts: Array = [n]
	if "_set_" in id:  # tables and chairs move separately
		parts = n.get_children()
		for p: Node in parts:
			n.remove_child(p)
		n.free()
	for part: Node3D in parts:
		body = RigidBody3D.new() if kg > 0.0 else StaticBody3D.new()
		body.position = at
		body.rotation_degrees.y = turn
		body.collision_layer = Geo.LOOSE if kg > 0.0 else Geo.WORLD
		body.collision_mask = 15
		if at.z < -4.0:  # never in the sun
			for m: GeometryInstance3D in part.find_children("*", "GeometryInstance3D", true, false) + ([part] if part is GeometryInstance3D else []):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.transform = Transform3D(Basis().scaled(Vector3.ONE * size)) * part.transform
		body.add_child(part)
		if kg >= 0.0:
			var box := AABB()
			for m: MeshInstance3D in part.find_children("*", "MeshInstance3D", true, false) + ([part] if part is MeshInstance3D else []):
				var t := m.transform
				var up := m.get_parent()
				while up != body:
					t = up.transform * t
					up = up.get_parent()
				var b := t * m.get_aabb()
				box = b if box.size == Vector3.ZERO else box.merge(b)
			var s := CollisionShape3D.new()
			s.shape = BoxShape3D.new()
			s.shape.size = box.size * 0.96
			s.position = box.get_center()
			body.add_child(s)
		if body is RigidBody3D:
			body.mass = kg
			body.sleeping = true
			loose.append(body)
		add_child(body)
	return body


func _planting() -> void:
	var slots := {
		"palm_trunk": Mats.pbr("palm_bark", 1.1, Color(0.9, 0.82, 0.74), 1.6), "palm_leaf": Mats.shader("leaf"),
		"palm_dates": Mats.flat(Color(0.42, 0.17, 0.03), 0.5),
	}
	var kinds := range(3).map(func(i: int) -> PackedScene: return load("res://assets/nature/palm_%d.glb" % i))
	var spots: Array[Vector3] = []
	for i in 17:
		for s in [-1.0, 1.0]:
			spots.append(Vector3(s * (12.5 + i * 10.5), STEP, 14.8))
	for i in 9:
		spots.append(Vector3(-32.0 - i * 17.0, STEP, 24.6))
		spots.append(Vector3(24.0 + i * 17.0, STEP, 24.6))
	var palm := func(kind: int, at: Vector3, turn: float, size: float) -> void:
		var p: Node3D = kinds[kind].instantiate()
		p.position = at
		palms.append(p.position)
		Geo.solid(self, Vector2(0.24, 6.0), p.position)
		p.rotation.y = turn
		p.scale = Vector3.ONE * size
		add_child(p)
		Mats.apply(p, slots)
		var full: MeshInstance3D = p.get_node("Full")
		var lite: MeshInstance3D = p.get_node("Lite")
		full.lod_bias = 4.0  # fronds turn to specks if simplified
		lite.lod_bias = 4.0
		_shade(full, lite, 0.0)
		lite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lite.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		full.visibility_range_end = 38.0
		lite.visibility_range_begin = 38.0
	for i in spots.size():
		var p := spots[i] + Vector3(rng.randf_range(-0.5, 0.5), -0.05, rng.randf_range(-0.25, 0.25))
		var turn := rng.randf() * TAU
		var size := rng.randf_range(0.88, 1.12)
		if absf(p.x) < GATE - 4.0 and (p.z > EAST.y or not _open(p.x, 1.0)):
			palm.call((i * 7 + i / 3) % 3, p, turn, size)
	for i in 4:  # on the square
		palm.call(i % 3, Vector3(-9.3 if i % 2 else 9.3, STEP - 0.05, TOP - (3.6 if i < 2 else 15.5)), dice.randf() * TAU, dice.randf_range(0.8, 0.95))

	# dusty ground cover on the central strip
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 22:
		var a := rng.randf() * TAU
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * rng.randf_range(0.012, 0.024)
		var root := out * rng.randf_range(0.0, 0.10)
		var tip := root + out * rng.randf_range(0.06, 0.24) + Vector3.UP * rng.randf_range(0.14, 0.42)
		var tone := rng.randf()
		for v in [[root - side, 0.0], [tip, 0.35], [root + side, 0.0]]:
			st.set_color(Color(v[1], tone, 0.25 * tone))
			st.set_normal((Vector3.UP + out * 0.4).normalized())
			st.set_uv(Vector2(0, v[1] * 2.0))
			st.add_vertex(v[0])
	var tuft := st.commit()
	for s in [-1.0, 1.0]:
		for section in 5:
			var at: Array[Transform3D] = []
			for i in 620:
				var x: float = s * (8.6 + (section + rng.randf()) * 36.0)
				var p := Vector3(x, STEP - 0.01, 14.8 + clampf(rng.randfn(0, 0.62), -1.25, 1.25))
				var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.5)), p)
				if not _open(x, 0.4):
					at.append(t)
			var m := Geo.scatter(self, tuft, at, slots.palm_leaf)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = 95.0


## Bougainvillea and ivy that grow where two houses meet. Each one is grown by a few rules, so no two are the same.
func _climbers() -> void:
	var leaf := Mats.shader("leaf", {"petals": true})
	var bark := Mats.pbr("palm_bark", 0.5, Color(0.55, 0.46, 0.38))
	# x and z of the wall, and which way it faces in degrees
	for spot in [[-42.5, 0, 0], [-28.5, 0, 0], [30.5, 0, 0], [47.5, 0, 0], [120.5, 0, 0], [-138.5, 0, 0], [-30.5, -46, 180], [-50.5, -46, 180], [45.5, -46, 180], [59.5, -46, 180],
			[-48.5, -59, 0], [47.5, -59, 0], [-44.5, -105, 180], [39.5, -105, 180], [-EDGE, -37, 90], [EDGE, -71, -90]]:
		var plant := MeshInstance3D.new()
		plant.mesh = _grow(bark, leaf, dice.randf_range(4.0, 8.5), dice.randf())
		plant.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(spot[2])), Vector3(spot[0], STEP, spot[1])).translated_local(Vector3(0, 0, 0.06))
		plant.visibility_range_end = 140.0
		plant.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(plant)
		vines.append(plant)


## One climbing plant against a wall that faces +Z. Shoots wander upwards, split, and carry leaves; the ends hang over.
func _grow(bark: Material, leaf: Material, tall: float, bloom: float) -> ArrayMesh:
	var wood := SurfaceTool.new()
	var green := SurfaceTool.new()
	for st: SurfaceTool in [wood, green]:
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shoots: Array = []  # [where, heading, thickness, metres left]
	for i in 3:
		shoots.append([Vector3(dice.randf_range(-0.16, 0.16), 0, 0.03), dice.randf_range(-0.25, 0.25), 0.030, tall * dice.randf_range(0.75, 1.0)])
	while shoots:
		var s: Array = shoots.pop_back()
		var p: Vector3 = s[0]
		while s[3] > 0.0:
			s[1] = clampf(s[1] + dice.randfn(0, 0.34) - p.x * 0.30, -1.25, 1.25)  # wanders, but turns back to where it came from
			var tip: bool = s[3] < 0.5 and p.y > 2.0
			var to := p + Vector3(sin(s[1]) * 0.24, cos(s[1]) * 0.24 * (-0.5 if tip else 1.0), 0.05 if tip else dice.randfn(0, 0.012))
			to.z = clampf(to.z, 0.02, 0.45)
			_twig(wood, p, to, s[2], s[2] * 0.94)
			if p.y > 0.7:
				for k in roundi(lerpf(5.0, 13.0, smoothstep(0.7, 3.0, p.y))):
					_leaf(green, p.lerp(to, dice.randf()) + Vector3(dice.randfn(0, 0.13), dice.randfn(0, 0.11), absf(dice.randfn(0, 0.09))), bloom if dice.randf() < smoothstep(0.25, 0.9, p.y / tall) * 0.75 else -1.0)
			if s[2] > 0.009 and dice.randf() < 0.17 and p.y > 0.9:
				shoots.append([to, s[1] + (0.9 if dice.randf() < 0.5 else -0.9), s[2] * 0.6, s[3] * dice.randf_range(0.35, 0.7)])
			s[2] *= 0.94
			s[3] -= 0.24
			p = to
	var mesh := ArrayMesh.new()
	wood.generate_tangents()
	wood.set_material(bark)
	wood.commit(mesh)
	green.set_material(leaf)
	green.commit(mesh)
	return mesh


## A piece of a branch with three sides.
func _twig(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var up := (b - a).normalized()
	var u := up.cross(Vector3.BACK).normalized()
	var v := up.cross(u)
	for i in 3:
		var n := [u * cos(i * TAU / 3) + v * sin(i * TAU / 3), u * cos((i + 1) * TAU / 3) + v * sin((i + 1) * TAU / 3)]
		for k in [[0, 0], [1, 1], [0, 1], [0, 0], [1, 0], [1, 1]]:  # [which side, bottom or top]
			st.set_normal(n[k[0]])
			st.set_uv(Vector2((i + k[0]) * 0.08, b.y if k[1] else a.y))
			st.add_vertex((b if k[1] else a) + n[k[0]] * (rb if k[1] else ra))


## Two triangles, folded along the middle. bloom: colour of a petal, below 0 for a green leaf.
func _leaf(st: SurfaceTool, at: Vector3, bloom: float) -> void:
	var b := Basis.from_euler(Vector3(dice.randf_range(-1.1, 0.3), dice.randf_range(-1.0, 1.0), dice.randf_range(-2.4, 2.4))) * dice.randf_range(0.055, 0.105)
	var tone := dice.randf()
	st.set_color(Color(0.10, tone, 0.10 * dice.randf(), 1.0 if bloom < 0.0 else bloom * 0.8))
	for side in [-1.0, 1.0]:
		st.set_normal((b * Vector3(-0.35 * side, 0, 1) + Vector3(0, 0, 0.05)).normalized())
		for p in ([Vector3(0, 0, 0), Vector3(0, 1.5, 0), Vector3(0.55 * side, 0.65, 0.22)] if side < 0 else [Vector3(0, 0, 0), Vector3(0.55, 0.65, 0.22), Vector3(0, 1.5, 0)]):
			st.set_uv(Vector2(0, p.y))
			st.add_vertex(at + b * p)


func _lamps() -> void:
	var bulb := Car.lamp(Color(0.75, 0.70, 0.60), Color(1.0, 0.72, 0.42), 16.0)
	get_tree().get_meta("lamp_mats").append(bulb)
	var iron := Mats.flat(Color(0.055, 0.075, 0.072), 0.45, 0.5)
	var part := func(parent: Node3D, mesh: Mesh, pos: Vector3, rot: Vector3, mat: Material) -> void:
		var m := MeshInstance3D.new()
		m.mesh = mesh
		m.position = pos
		m.rotation_degrees = rot
		m.material_override = mat
		parent.add_child(m)
	var pole := CylinderMesh.new()
	pole.top_radius = 0.05
	pole.bottom_radius = 0.10
	pole.height = 8.4
	var base := CylinderMesh.new()
	base.top_radius = 0.13
	base.bottom_radius = 0.2
	base.height = 0.9
	var arm := CylinderMesh.new()
	arm.top_radius = 0.032
	arm.bottom_radius = 0.045
	arm.height = 2.5
	var head := BoxMesh.new()
	head.size = Vector3(0.26, 0.09, 0.72)
	var glow := BoxMesh.new()
	glow.size = Vector3(0.20, 0.03, 0.56)
	for x: float in [-9.5, 9.5, -19.0, 17.8, -45.0, 43.8, -63.0, 62.0, -80.5, 80.5, -99.5, 99.5, -123.0, 121.8, -147.0, 147.0]:  # a pair at every junction
		var post := Node3D.new()
		post.position = Vector3(x, STEP, 14.8)
		Geo.solid(post, Vector2(0.12, 6.0))
		add_child(post)
		part.call(post, pole, Vector3(0, 4.2, 0), Vector3.ZERO, iron)
		part.call(post, base, Vector3(0, 0.45, 0), Vector3.ZERO, iron)
		for side in [-1.0, 1.0]:
			part.call(post, arm, Vector3(0, 8.55, 1.17 * side), Vector3(78.0 * side, 0, 0), iron)
			part.call(post, head, Vector3(0, 8.82, 2.55 * side), Vector3(-8.0 * side, 0, 0), iron)
			part.call(post, glow, Vector3(0, 8.765, 2.55 * side), Vector3(-8.0 * side, 0, 0), bulb)
			var l := SpotLight3D.new()
			l.position = Vector3(0, 8.7, 2.7 * side)
			l.rotation_degrees = Vector3(-90, 0, 0)
			l.spot_range = 15.0
			l.spot_angle = 66.0
			l.spot_attenuation = 0.8
			l.light_energy = 13.0
			l.light_color = Color(1.0, 0.70, 0.40)
			l.shadow_enabled = x in [-19.0, 17.8]
			l.light_size = 0.12  # soft edges that get wider further from what casts them
			l.light_volumetric_fog_energy = 3.5  # a cone of light in the haze
			l.distance_fade_enabled = true
			l.distance_fade_begin = 90.0
			l.add_to_group("street_lights")
			post.add_child(l)
	for i in 16:
		_post(Vector3(-150.0 + i * 20.0, STEP, 28.9))
	for i in 4:
		_post(Vector3(-5.6 if i % 2 else 5.6, STEP, TOP - (4.4 if i < 2 else 14.6)))


## A lantern on a post.
func _post(at: Vector3) -> void:
	_prop("street_lamp_01", at, 0, 1.0, -1.0)
	Geo.solid(self, Vector2(0.12, 4.0), at)
	_glow(at + Vector3.UP * 3.45, 9.0, 3.0, 70.0)


func _props() -> void:
	for i in 4:  # cafe terrace
		_prop("outdoor_table_chair_set_01", Vector3(-12.2 - i * 2.9, STEP, 2.35 + 0.25 * (i % 2)), 90 + rng.randf_range(-14, 14), 1.0, 7.0)
	for p in [[-10.4, 0.75], [-27.6, 0.7], [-19.8, 0.7]]:
		_prop("potted_plant_01", Vector3(p[0], STEP, p[1]), rng.randf() * 360, 1.0, 30.0)
	for p in [[8.9, 0.8, 20.0], [-35.6, 0.8, 0.0], [31.0, 0.8, 0.0], [-24.0, 24.2, 0.0], [12.0, 24.2, 0.0]]:
		_prop("metal_trash_can", Vector3(p[0], STEP, p[1]), p[2], 1.0, 14.0)
	for p in [[31.8, 0.8], [32.4, 0.7], [32.1, 1.2], [-36.5, 0.8]]:
		_prop("trashbag", Vector3(p[0], STEP, p[1]), rng.randf() * 360, rng.randf_range(0.9, 1.25), 6.0)
	for i in 5:
		_prop("plastic_crate_01", Vector3(15.6 + (i % 3) * 0.36, STEP + 0.26 * (i / 3), 0.75), 90 + rng.randf_range(-6, 6), 1.0, 5.0)
	_prop("utility_box_01", Vector3(-LOT - 22.4, STEP, 0.4), 0)
	_prop("cardboard_box_01", Vector3(17.6, STEP + 0.18, 0.8), 25, 1.0, 3.0)
	_prop("cardboard_box_01", Vector3(18.1, STEP + 0.18, 0.95), -10, 1.0, 3.0)
	for p in [[-1.4, 9.0], [15.0, 6.9], [1.2, -18.0]]:
		_prop("water_manhole_cover", Vector3(p[0], 0.002, p[1]), rng.randf() * 90, 1.0, -1.0)
	var seat := Mats.pbr("white_stucco", 1.6, Color(0.78, 0.73, 0.64))
	var g := Geo.new()
	for i in 9:  # stone benches looking out to sea
		var x := -84.0 + i * 20.0
		g.box(seat, Vector3(x - 1.05, STEP + 0.38, 27.9), Vector3(x + 1.05, STEP + 0.48, 28.42))
		for s in [-0.75, 0.75]:
			g.box(seat, Vector3(x + s - 0.09, STEP, 27.98), Vector3(x + s + 0.09, STEP + 0.38, 28.34))
	g.commit(self, "Benches")
	_prop("CoffeeCart_01", Vector3(-15.5, STEP, 26.4), 160)
	for p in [[-13.6, 26.0, 40], [-12.7, 27.1, 200]]:
		_prop("plastic_monobloc_chair_01", Vector3(p[0], STEP, p[1]), p[2], 1.0, 3.0)


## Fruit stalls under strings of lamps, on both sides of the street behind the seafront.
func _market() -> void:
	var wood := Mats.flat(Color(0.27, 0.18, 0.11), 0.8)
	var ball := SphereMesh.new()
	ball.radius = 0.043
	ball.height = 0.086
	ball.radial_segments = 8
	ball.rings = 4
	var heap := SurfaceTool.new()  # one crate of fruit, a metre wide and long, scaled to the crate
	for i in 64:
		var at := Vector3(dice.randf_range(-0.42, 0.42), 0, dice.randf_range(-0.40, 0.40))
		at.y = 0.30 * (1.0 - 1.7 * maxf(absf(at.x), absf(at.z)) ** 2)
		heap.append_from(ball, 0, Transform3D(Basis().scaled(Vector3(2.1, 3.6, 3.1)), at))
	var fruit := heap.commit()
	var colours := [Color(0.80, 0.27, 0.02), Color(0.78, 0.56, 0.04), Color(0.55, 0.05, 0.03), Color(0.26, 0.38, 0.05), Color(0.30, 0.05, 0.12)]
	for i in 14:
		var north := i % 2 == 1
		var at := Vector3(-75.0 + (i / 2) * 9.6 + (4.8 if north else 0.0), STEP, ALONG[0] + (-4.4 if north else 4.4))
		var g := Geo.new()
		for x in [-1.15, 1.15]:
			for z in [-0.6, 0.6]:
				g.box(wood, Vector3(x - 0.025, 0, z - 0.025), Vector3(x + 0.025, 2.2 if z > 0 else 2.5, z + 0.025))
		g.box(wood, Vector3(-1.2, 0.80, -0.65), Vector3(1.2, 0.85, 0.65))
		g.box(wood, Vector3(-1.2, 0.35, 0.61), Vector3(1.2, 0.80, 0.65))
		var body := RigidBody3D.new()
		body.position = at
		body.rotation.y = 0.0 if north else PI
		body.collision_layer = Geo.LOOSE
		body.collision_mask = 15
		body.mass = 40.0
		body.sleeping = true
		for part in [[Vector3(2.4, 0.85, 1.3), 0.425], [Vector3(2.5, 0.08, 1.8), 2.4]]:
			var c := CollisionShape3D.new()
			c.shape = BoxShape3D.new()
			c.shape.size = part[0]
			c.position.y = part[1]
			body.add_child(c)
		g.commit(body, "Frame", false)
		var roof := SurfaceTool.new()
		roof.begin(Mesh.PRIMITIVE_TRIANGLES)
		roof.set_color(Color(dice.randf(), 0, 0))
		var fold := [Vector2(-0.95, 2.62), Vector2(0.95, 2.24), Vector2(0.99, 2.02)]  # z and height
		for k in 2:
			for v in [[-1.3, k], [1.3, k], [1.3, k + 1], [-1.3, k], [1.3, k + 1], [-1.3, k + 1]]:
				roof.set_uv(Vector2(v[0] + 1.3, fold[v[1]].x + float(v[1])))
				roof.add_vertex(Vector3(v[0], fold[v[1]].y, fold[v[1]].x))
		roof.generate_normals()
		for k in 4:  # loose heaps behind the crates
			var pile := MeshInstance3D.new()
			pile.mesh = fruit
			pile.material_override = Mats.flat(colours[(i * 2 + k + 2) % 5], 0.45)
			pile.position = Vector3(-0.87 + k * 0.58, 0.86, -0.34)
			pile.scale = Vector3(0.56, 0.42, 0.46)
			pile.visibility_range_end = 60.0
			pile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(pile)
		var cloth := MeshInstance3D.new()
		cloth.mesh = roof.commit()
		cloth.material_override = _shared("awning", Callable())
		body.add_child(cloth)
		add_child(body)
		stalls.append(body)
		loose.append(body)
		for k in 4:
			var crate := _prop("plastic_crate_01", body.transform * Vector3(-0.87 + k * 0.58, 0.86, 0.08), body.rotation_degrees.y + 90.0 + dice.randf_range(-4, 4), 1.0, 3.0)
			var box: CollisionShape3D = crate.get_child(1)
			var m := MeshInstance3D.new()
			m.mesh = fruit
			m.material_override = Mats.flat(colours[(i * 3 + k * (1 + i % 2)) % 5], 0.45)
			m.position = box.position + Vector3.UP * box.shape.size.y * 0.34
			m.scale = box.shape.size * Vector3(0.98, 1.0, 0.98)
			m.visibility_range_end = 60.0
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			crate.add_child(m)


## Rubbish, boxes and wall lamps between the backs of the houses. The middle stays free for a car.
func _alleys() -> void:
	for z: float in ALLEYS:
		for x in [-45.0, 45.0]:
			for i in 10:
				var side := 1.0 if i % 2 else -1.0
				var at := Vector3(x + (i - 4.5) * 7.4 + dice.randf_range(-1.6, 1.6), STEP, z + side * dice.randf_range(2.3, 2.6))
				var turn := dice.randf() * 360.0
				match (i + dice.randi() % 2) % 5:
					0:
						_prop("metal_trash_can", at, turn, 1.0, 14.0)
						_prop("trashbag", at + Vector3(0.7, 0, 0.1), turn, 1.1, 6.0)
					1:
						for k in 3:
							_prop("trashbag", at + Vector3(k * 0.62, 0, dice.randf_range(-0.15, 0.15)), turn + k * 90.0, dice.randf_range(0.9, 1.25), 6.0)
					2:
						for k in 4:
							_prop("plastic_crate_01", at + Vector3(0.4 * (k % 2), 0.26 * (k / 2), 0), 90.0 + dice.randf_range(-5, 5), 1.0, 5.0)
					3:
						for k in 3:
							_prop("cardboard_box_01", at + Vector3(k * 0.6, 0.18, 0), dice.randf_range(-25, 25), 1.0, 3.0)
					4:
						_prop("utility_box_01", Vector3(at.x, STEP, z + side * 2.7), 0.0 if side < 0.0 else 180.0)
			for k in [-26.0, 0.0, 26.0]:
				_glow(Vector3(x + k, 4.4, z), 11.0, 3.4, 45.0, Color(0.86, 1.0, 0.80))
	_prop("covered_car", Vector3(-52.0, STEP + 0.3, ALLEYS[0] - 4.4), 90)
	_prop("covered_car", Vector3(36.0, STEP + 0.3, ALLEYS[1] + 4.4), -90)


## A sagging cable between two walls. Returns the places where things can hang from it.
func _cable(a: Vector3, b: Vector3, sag: float, gap: float) -> Array[Vector3]:
	var at := func(t: float) -> Vector3: return a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t)
	for i in 8:
		var p: Vector3 = at.call(i / 8.0)
		var d: Vector3 = at.call((i + 1) / 8.0) - p
		_cables.append(Transform3D(Basis.looking_at(d), p + d / 2.0).scaled_local(Vector3(1, 1, d.length())))
	var out: Array[Vector3] = []
	var n := int(a.distance_to(b) / gap)
	for i in n:
		out.append(at.call((i + 0.5) / n))
	return out


## Lamps over the market, washing over the alleys and the east street, power lines over the west street.
func _overhead() -> void:
	for i in 15:
		var x := -80.0 + i * 5.0
		for p in _cable(Vector3(x, 4.35, ALONG[0] - 6.4), Vector3(x + (2.5 if i % 2 else -2.5), 4.35, ALONG[0] + 6.4), 0.55, 0.62):
			_bulbs.append(Transform3D(Basis(), p + Vector3.DOWN * 0.06))
	for i in 9:
		_cable(Vector3(-96.4, dice.randf_range(6.5, 9.0), -10.0 - i * 11.0), Vector3(-83.6, dice.randf_range(6.5, 9.0), -10.0 - i * 11.0 + dice.randf_range(-6, 6)), 0.5, 1.0)
	var wash: Array[Transform3D] = []
	var dyes := PackedColorArray()
	var hang := func(a: Vector3, b: Vector3) -> void:
		for p in _cable(a, b, 0.35, 0.78):
			if dice.randf() < 0.86:
				wash.append(Transform3D(Basis.looking_at((b - a).cross(Vector3.UP)).scaled_local(Vector3(dice.randf_range(0.42, 0.72), dice.randf_range(0.5, 1.05), 1)), p))
				dyes.append(Color(dice.randf(), dice.randf(), 0))
	for i in 11:
		var z := -14.0 - i * 9.0
		if absf(z - ALONG[0]) > 8.0:
			hang.call(Vector3(83.6, 8.2 + (i * 5 % 4) * 1.6, z), Vector3(96.4, 8.2 + (i * 5 % 4) * 1.6 + 0.4, z + dice.randf_range(-1.5, 1.5)))
	for z: float in ALLEYS:
		for x in [-68.0, -48.0, -30.0, 24.0, 44.0, 64.0]:
			var deep := 3.0 if absf(absf(x) - 45.0) > 15.0 else 6.0
			hang.call(Vector3(x, 6.4, z - deep), Vector3(x + dice.randf_range(-2, 2), 6.2, z + deep))
	var line := BoxMesh.new()
	line.size = Vector3(0.022, 0.022, 1.0)
	Geo.scatter(self, line, _cables, Mats.flat(Color(0.02, 0.02, 0.02), 0.7)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var bulb := SphereMesh.new()
	bulb.radius = 0.055
	bulb.height = 0.12
	bulb.radial_segments = 8
	bulb.rings = 4
	var lit := Car.lamp(Color(0.8, 0.7, 0.5), Color(1.0, 0.70, 0.36), 7.0)
	lit.set_meta("always", 1.6)
	get_tree().get_meta("lamp_mats").append(lit)
	Geo.scatter(self, bulb, _bulbs, lit).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var piece := SurfaceTool.new()  # one garment, hanging from its top edge and slightly bent
	piece.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x in 4:
		for v in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
			var u: float = (x + v[0]) / 4.0
			piece.set_uv(Vector2(u, v[1]))
			piece.set_normal(Vector3(0.5 * cos(u * 8.0), 0, 1).normalized())
			piece.add_vertex(Vector3(u - 0.5, -v[1], 0.06 * sin(u * 8.0) * (0.4 + v[1])))
	Geo.scatter(self, piece.commit(), wash, _shared("cloth", Callable()), dyes)


func _far_shore() -> void:
	var g: Array[Transform3D] = []
	for i in 190:  # the bay curves round to the west and ends in a headland
		var t := rng.randf()
		var base := Vector3(-420.0 - 760.0 * t, 0, -90.0 + 720.0 * t * t).lerp(Vector3(-1180, 0, 620), t * 0.2)
		var h := rng.randf_range(12, 34) * (1.7 if rng.randf() < 0.12 else 1.0)
		var w := rng.randf_range(12, 26)
		base += Vector3(rng.randf_range(-70, 20), h * 0.5 - 2.0, rng.randf_range(-90, 20))
		g.append(Transform3D(Basis(Vector3.UP, rng.randf_range(-0.4, 0.4)).scaled(Vector3(w, h, rng.randf_range(12, 24))), base))
	var block := BoxMesh.new()
	var mat := Mats.shader("skyline")
	Geo.scatter(self, block, g, mat).gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	# lighthouse on its rock
	var stone := Mats.flat(Color(0.62, 0.55, 0.44), 0.9)
	var y := SEA_LEVEL
	for s in [[26.0, 30.0, 5.0], [9.5, 10.5, 16.0], [6.6, 7.4, 15.0], [4.0, 4.6, 8.0], [5.0, 5.0, 0.8], [2.6, 2.6, 3.4], [0.2, 3.1, 3.0]]:
		var c := CylinderMesh.new()
		c.top_radius = s[0]
		c.bottom_radius = s[1]
		c.height = s[2]
		c.radial_segments = 8 if s[0] > 4.5 else 16
		var m := MeshInstance3D.new()
		m.mesh = c
		m.material_override = stone
		m.position = Vector3(-560, y + s[2] * 0.5, 300)
		m.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(m)
		y += s[2]


# ---------- cars and people ----------

## Its sign sticks out from the wall over the pavement, lit at night.
func _hospital() -> void:
	var at := Vector3(116.85, 5.7, 0.95)  # between a balcony and a window
	var frame := MeshInstance3D.new()
	frame.mesh = BoxMesh.new()
	frame.mesh.size = Vector3(0.12, 2.6, 1.6)
	frame.material_override = Mats.flat(Color(0.75, 0.75, 0.73), 0.5)
	frame.position = at
	add_child(frame)
	var face := StandardMaterial3D.new()
	face.albedo_texture = Signs.hospital(self)
	face.roughness = 0.4
	face.emission_enabled = true
	face.emission_texture = face.albedo_texture
	face.emission_energy_multiplier = 0.0
	face.set_meta("power", 2.2)
	get_tree().get_meta("lamp_mats").append(face)
	for side in [-1.0, 1.0]:
		var m := MeshInstance3D.new()
		m.mesh = QuadMesh.new()
		m.mesh.size = Vector2(1.5, 2.5)
		m.material_override = face
		m.position = at + Vector3(side * 0.065, 0, 0)
		m.rotation.y = side * PI / 2
		add_child(m)
	_glow(at + Vector3(-1.2, -1.0, 1.0), 7.0, 1.6, 60.0, Color(0.75, 0.88, 1.0))


func _car(id: String, at: Vector3, turn: float, paint: Color, second := Color.TRANSPARENT, lit := false) -> void:
	var c := Car.create(id, paint, second)
	c.position = at
	c.rotation_degrees.y = turn
	add_child(c)
	cars.append(c)
	if lit:
		c.add_to_group("lit_cars")
		moving.append(c)


func _cars() -> void:
	const TAXI := Color("23877f")
	const CREAM := Color("e8d6a6")
	_car("hero", Vector3(-10.9, 0, 5.75), 90, Color("0d5a60"))
	_car("wagon", Vector3(-20.6, 0, 5.65), 91, Color("b98a4e"))
	_car("sedan", Vector3(-27.0, 0, 5.7), 89, Color("a3301f"))
	_car("sedan", Vector3(-9.6, 0, 18.0), -90, TAXI, CREAM, true)
	_car("van", Vector3(-31.5, 0, 21.2), -90, Color("4f7f95"), Color("ece4d2"), true)
	_car("sedan", Vector3(-46.0, 0, 18.0), -90, TAXI, CREAM, true)
	_car("sedan", Vector3(23.0, 0, 8.4), 90, Color("d9cfb8"), Color.TRANSPARENT, true)
	_car("van", Vector3(-52.0, 0, 8.3), 90, Color("8f3b2a"), Color("e6dcc6"), true)
	_car("wagon", Vector3(17.0, 0, 5.65), 90, Color("5d6b4a"))
	_car("sedan", Vector3(27.5, 0, 5.7), 90, TAXI, CREAM)
	# behind the seafront people park with two wheels on the pavement, on the right as they drove in, so two cars can still pass
	for c in [["sedan", 0, -16, 0, "7d8a8c"], ["van", 0, -36, 0, "cf9a35"], ["wagon", 0, -76, 180, "7a4a35"], ["sedan", -90, -28, 0, "4d6b78"], ["van", -90, -84, 180, "b9b2a0"],
			["wagon", 90, -34, 180, "8a2f22"], ["sedan", 90, -88, 0, "d8c9a4"], ["sedan", 34, -52.5, 90, "31585a"], ["van", 58, -52.5, -90, "6f7f58"],
			["wagon", -44, -111.5, 90, "c9b27a"], ["sedan", 48, -111.5, -90, "923a28"]]:
		var right := Vector3.RIGHT.rotated(Vector3.UP, deg_to_rad(c[3])) * 3.75
		_car(c[0], Vector3(c[1], 0.12, c[2]) + right, c[3], Color(c[4]))


func _person(id: String, clip: String, at: Vector3, turn: float, offset := 0.0) -> Person:
	var p := (Player.new() if id == "male_adult_20" else Walker.new()).setup(id, clip, offset)
	p.position = at
	p.rotation_degrees.y = turn
	add_child(p)
	if p is Player:
		player = p
	else:
		people.append(p)
		posts.append([id, clip, at, turn, offset, p])
		p.died.connect(traffic.bury)
		(p as Walker).traffic = traffic
	return p


func _people() -> void:
	_person("male_adult_20", "m_idle_neutral_01", Vector3(-3.2, 0, 8.9), 84)
	_person("male_adult_14", "m_gestic_talk_neutral_01", Vector3(-9.1, STEP, 3.5), -60, 1.0)
	_person("female_adult_05", "f_gestic_listen_neutral_01", Vector3(-8.0, STEP, 3.0), 110, 0.5)
	_person("male_adult_12", "m_cell_phone_talk_01", Vector3(9.4, STEP, 3.2), 150, 2.0)
	_person("police_male_05", "m_idle_look_around_01", Vector3(-6.2, STEP, 2.6), 200, 1.5)
	for w in [["female_adult_05", "f_walk_neutral", [Vector3(-60, STEP, 25.6), Vector3(40, STEP, 25.6)], 38.0],
			["male_adult_08", "m_walk_stroll_01", [Vector3(34, STEP, 27.0), Vector3(-60, STEP, 27.0)], 52.0],
			["female_adult_15", "f_walk_stroll_01", [Vector3(-34, STEP, 3.6), Vector3(-7.5, STEP, 3.9)], 3.0]]:
		var from: Vector3 = w[2][0]
		var to: Vector3 = w[2][1]
		var p := _person(w[0], w[1], from.move_toward(to, w[3]), rad_to_deg(atan2(from.x - to.x, from.z - to.z)))
		(p as Walker).set_off(traffic)
		posts.pop_back()
	# market traders and somebody waiting under the clock
	_person("male_adult_08", "m_idle_neutral_01", Vector3(-65.4, STEP, ALONG[0] + 5.5), 0, 0.7)
	_person("female_adult_05", "f_gestic_listen_neutral_01", Vector3(-51.0, STEP, ALONG[0] - 5.6), 180, 1.9)
	_person("male_adult_12", "m_gestic_talk_neutral_01", Vector3(-36.6, STEP, ALONG[0] + 5.5), 0, 2.6)
	_person("male_adult_14", "m_idle_look_around_01", Vector3(5.0, STEP, TOP - 1.0), 200, 0.4)
