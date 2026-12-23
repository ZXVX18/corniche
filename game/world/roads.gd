class_name Roads
## The lines that traffic and walkers follow: lanes, the turns between them, pavements and zebra crossings.
## Turns and zebras are claimed before use. Two that touch each other are only free once whoever came first is past the place where they do.

const BOULEVARD := [[8.35, -1.0], [11.55, -1.0], [18.05, 1.0], [21.15, 1.0]]  ## z of each lane, and which way along x it runs
const THROUGH := [11.55, 21.15]  ## nobody turns off these
const OFF := 1.4  ## from the middle of a narrow street to the middle of its lanes
const LINE := 7.4  ## from the middle of a seafront junction to its stop lines
const END := 152.0  ## where cars turn round
const WALK := 5.6  ## from the middle of a street to where people walk
const FRONT := 4.05  ## z of the walk along the seafront houses
const PROMENADE := 25.6
const HURRY := 12.5  ## m/s on the boulevard
const CALM := 8.0  ## and in the narrow streets
const PATIENCE := 3.0  ## seconds after which others have to let you go first


class Way:  ## a lane, a turn or a zebra crossing
	var line := Curve3D.new()
	var length: float
	var limit: float  ## m/s
	var is_turn := false
	var next: Array[Way] = []
	var steps: Array[PackedVector2Array] = []  ## on a turn or zebra: the ground somebody covers at every metre
	var area: PackedVector2Array  ## and all of it together
	var touches := {}  ## other turns and zebras that get in the way -> metres until past them

	func at(s: float) -> Vector3:
		return line.sample_baked(s)

	func toward(s: float) -> Vector3:
		s = clampf(s, 0.05, length - 0.05)
		return (at(s + 0.05) - at(s - 0.05)).normalized()


var lanes: Array[Way] = []
var turns: Array[Way] = []
var pavement := AStar3D.new()
var zebras := {}  ## Vector2i(from, to), points of the pavement -> Way
var claims := {}  ## who -> Way
var _wishes := {}  ## who is waiting for one -> [Way, seconds since they asked, whether there is room on the far side]
var _kerbs := {}
var _ins := {}  ## junction -> lanes that end there
var _outs := {}


func _init() -> void:
	for b: Array in BOULEVARD:
		var way: float = b[1]
		var from := Vector2(-way * END, 0)
		var at: float = from.x
		for x: float in (City.UP if way > 0 else [90.0, 0.0, -90.0]):
			_lane(Vector3(at, 0, b[0]), Vector3(x - way * LINE, 0, b[0]), HURRY, from, Vector2(x, 0))
			at = x + way * LINE
			from = Vector2(x, 0)
		_lane(Vector3(at, 0, b[0]), Vector3(way * END, 0, b[0]), HURRY, from, Vector2(way * END, 0))
	for x: float in City.UP:
		_street(Vector2(x, 0), Vector2(x, City.ALONG[0]), 3.1)
		_street(Vector2(x, City.ALONG[0]), Vector2(x, City.ALONG[1]))
	for z: float in City.ALONG:
		for i in 2:
			_street(Vector2(City.UP[i], z), Vector2(City.UP[i + 1], z))
	for key: Vector2 in _ins:
		for i: Way in _ins[key]:
			for o: Way in _outs[key]:
				_turn(i, o, absf(key.x) == END)
	_pavements()
	for w: Way in turns + zebras.values():
		for o: Way in turns + zebras.values():
			if w.at(0).distance_to(o.at(0)) < 45.0 and (w.is_turn or o.is_turn) and w.at(0) != o.at(0):  # cars from the same lane just follow each other
				for k in range(w.steps.size() - 1, -1, -1):
					if Geometry2D.intersect_polygons(w.steps[k], o.area):
						w.touches[o] = k + 1.0
						break


func _way(points: Array, limit: float) -> Way:
	var w := Way.new()
	w.line.bake_interval = 0.5
	for p: Vector3 in points:
		if w.line.point_count == 0 or p.distance_to(w.line.get_point_position(w.line.point_count - 1)) > 0.01:
			w.line.add_point(p)
	w.length = w.line.get_baked_length()
	w.limit = limit
	return w


func _lane(from: Vector3, to: Vector3, limit: float, a: Vector2, b: Vector2) -> void:
	var w := _way([from, to], limit)
	lanes.append(w)
	_outs.get_or_add(a, []).append(w)
	_ins.get_or_add(b, []).append(w)


## Both lanes of a narrow street between two junctions. `gap`: from the first junction to its stop line.
func _street(a: Vector2, b: Vector2, gap := City.ZONE) -> void:
	var d := (b - a).normalized()
	var from := a + d * gap
	var to := b - d * City.ZONE
	var right := Vector2(-d.y, d.x) * OFF
	_lane(Vector3(from.x + right.x, 0, from.y + right.y), Vector3(to.x + right.x, 0, to.y + right.y), CALM, a, b)
	_lane(Vector3(to.x - right.x, 0, to.y - right.y), Vector3(from.x - right.x, 0, from.y - right.y), CALM, b, a)


## Joins two lanes across a junction, if cars may go that way.
func _turn(i: Way, o: Way, back: bool) -> void:
	var p := i.at(i.length)
	var q := o.at(0)
	var u := i.toward(i.length)
	var w := o.toward(0)
	var flat := func(v: Vector3) -> Vector2: return Vector2(v.x, v.z)
	var line: Array
	var r := absf(q.z - p.z) / 2.0
	if back:
		if absf(r - 4.8) > 0.1:  # any tighter and the wheels cannot do it
			return
		line = [p, p + u * r, q + u * r, q]
	elif u.dot(w) > 0.5 and absf((q - p).cross(u).y) < 0.1:
		line = [p, q]
	elif absf(u.dot(w)) < 0.5 and not [p.z, q.z].any(func(z: float) -> bool: return THROUGH.any(func(t: float) -> bool: return absf(z - t) < 0.1)):
		r = 5.0 if u.cross(w).y < 0.0 else 7.5  # right turns stay close to the kerb
		line = [p, p + u * (q - p).dot(u), q]
	else:
		return
	var straight := line.size() == 2
	var t := _way(line if straight else City.bend(line.map(flat), [r, r]), i.limit if straight else sqrt(3.0 * r))
	t.is_turn = true
	for k in int(t.length) + 2:  # the outline of a car, moved along the turn. Generous, because the front swings wide
		var d := t.toward(minf(k, t.length))
		var side := Vector2(-d.z, d.x) * 1.25
		var front := Vector2(d.x, d.z) * 2.9
		var mid := Vector2(t.at(k).x, t.at(k).z)
		_cover(t, PackedVector2Array([mid + side - front, mid + side + front, mid - side + front, mid - side - front]))
	t.next.append(o)
	i.next.append(t)
	turns.append(t)


func _cover(w: Way, ground: PackedVector2Array) -> void:
	w.steps.append(ground)
	w.area = Geometry2D.merge_polygons(w.area, ground)[0] if w.area else ground


# ---------- pavements ----------

func _pavements() -> void:
	var lines := [[Vector2(-END + 2, FRONT), Vector2(-90 - WALK, FRONT)], [Vector2(90 + WALK, FRONT), Vector2(END - 2, FRONT)],
		[Vector2(-90 - WALK, FRONT), Vector2(-90 - WALK, City.ALONG[1] - WALK)], [Vector2(-90 - WALK, City.ALONG[1] - WALK), Vector2(90 + WALK, City.ALONG[1] - WALK)],
		[Vector2(90 + WALK, City.ALONG[1] - WALK), Vector2(90 + WALK, FRONT)]]
	var sea := [Vector2(-END + 2, PROMENADE), Vector2(-19, PROMENADE), Vector2(-17, 24.8), Vector2(-12.5, 24.8), Vector2(-10.5, PROMENADE), Vector2(END - 2, PROMENADE)]
	for i in sea.size() - 1:  # round the coffee cart
		lines.append([sea[i], sea[i + 1]])
	for i in 2:
		for z in [[City.ALONG[0] + WALK, FRONT], [City.ALONG[1] + WALK, City.ALONG[0] - WALK]]:  # round a block
			var a := Vector2(City.UP[i] + WALK, z[0])
			var b := Vector2(City.UP[i + 1] - WALK, z[1])
			lines += [[a, Vector2(b.x, a.y)], [Vector2(b.x, a.y), b], [b, Vector2(a.x, b.y)], [Vector2(a.x, b.y), a]]
	var across := []  # middle of each zebra, and the way people walk over it
	for x: float in City.UP:
		across.append([Vector2(x, -1.2), Vector2.RIGHT])
		for z: float in City.ALONG:
			across.append([Vector2(x, z + 8.3), Vector2.RIGHT])
			if z > City.ALONG[-1]:
				across.append([Vector2(x, z - 8.3), Vector2.RIGHT])
			for s in [-8.3, 8.3]:
				if absf(x + s) < 90.0:
					across.append([Vector2(x + s, z), Vector2.DOWN])
	for l: Array in lines:
		var on := [l[0], l[1]]
		for z: Array in across:
			for s in [-WALK, WALK]:
				var foot: Vector2 = z[0] + z[1] * s
				if Geometry2D.get_closest_point_to_segment(foot, l[0], l[1]).distance_to(foot) < 0.1:
					on.append(foot)
		on.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(l[0]) < b.distance_to(l[0]))
		for i in on.size() - 1:
			pavement.connect_points(_spot(on[i]), _spot(on[i + 1]))
	for z: Array in across:
		var kerbs := []
		for s in [-1.0, 1.0]:
			kerbs.append(_spot(z[0] + z[1] * s * 4.3))
			pavement.connect_points(kerbs[-1], _spot(z[0] + z[1] * s * WALK))
		pavement.connect_points(kerbs[0], kerbs[1])
		for back in [false, true]:
			if back:
				kerbs.reverse()
			var walk := _way(kerbs.map(pavement.get_point_position), 1.4)
			for k in int(walk.length) + 1:
				var p := walk.at(k)
				_cover(walk, PackedVector2Array([Vector2(p.x - 0.7, p.z - 0.7), Vector2(p.x + 0.7, p.z - 0.7), Vector2(p.x + 0.7, p.z + 0.7), Vector2(p.x - 0.7, p.z + 0.7)]))
			zebras[Vector2i(kerbs[0], kerbs[1])] = walk
		for k: int in kerbs:
			_kerbs[k] = true


## The pavement point at a place, new if there is none yet.
func _spot(at: Vector2) -> int:
	var p := Vector3(at.x, City.STEP, at.y)
	if pavement.get_point_count():
		var near := pavement.get_closest_point(p)
		if pavement.get_point_position(near).distance_to(p) < 0.1:
			return near
	pavement.add_point(pavement.get_point_count(), p)
	return pavement.get_point_count() - 1


## The pavement nearest to a place: [the spot itself, the points at both ends of that stretch].
func pavement_near(at: Vector3) -> Array:
	var best := []
	for a in pavement.get_point_ids():
		for b in pavement.get_point_connections(a):
			if a < b and not zebra(a, b):
				var spot := Geometry3D.get_closest_point_to_segment(at, pavement.get_point_position(a), pavement.get_point_position(b))
				if not best or spot.distance_to(at) < best[0].distance_to(at):
					best = [spot, a, b]
	return best


## Whether people wait here to cross.
func is_kerb(point: int) -> bool:
	return _kerbs.has(point)


## How far to the left (or right, if negative) of a lane a car can pass something that stands on it.
func beside(lane: Way) -> float:
	var from := lane.at(0)
	if lane.limit < HURRY:
		return OFF * 2.0
	return -3.2 if [11.55, 18.05].any(func(z: float) -> bool: return absf(from.z - z) < 0.1) else 3.2


## The zebra between two neighbouring points, or null if it is all pavement.
func zebra(a: int, b: int) -> Way:
	return zebras.get(Vector2i(a, b))


## The lane that suits a car standing here and facing this way.
func nearest(at: Vector3, facing: Vector3) -> Way:
	var cost := func(w: Way) -> float:
		var s := w.line.get_closest_offset(at)
		return w.at(s).distance_to(at) + (0.0 if w.toward(s).dot(facing) > 0.3 else 9.0)
	var best := lanes[0]
	for w in lanes:
		if cost.call(w) < cost.call(best):
			best = w
	return best


# ---------- who goes first ----------

## Asks for a turn or a zebra. Ask again every now and then until it says yes, and release it afterwards.
## Whoever claims has a progress(way), the metres they are along it.
## can_leave: there is room on the far side. Without it nobody gets in, but nobody has to wait for them either.
func claim(who: Object, way: Way, can_leave: bool, dt: float) -> bool:
	var wish: Array = _wishes.get(who, [way, 0.0, true])
	if wish[0] != way:
		wish = [way, 0.0, true]
	wish[1] += dt
	wish[2] = can_leave
	_wishes[who] = wish
	if not can_leave:
		return false
	for other: Object in claims:
		var held: Way = claims[other]
		if held.touches.has(way) and other.progress(held) < held.touches[way]:
			return false
	for other: Object in _wishes:
		if other != who and _wishes[other][2] and _wishes[other][1] > maxf(PATIENCE, wish[1]) and way.touches.has(_wishes[other][0]):
			return false
	_wishes.erase(who)
	claims[who] = way
	return true


func release(who: Object) -> void:
	claims.erase(who)
	_wishes.erase(who)
