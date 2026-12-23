class_name Driver extends RefCounted
## Somebody at the wheel of a car in the traffic: follows the lanes, keeps a distance, waits for a turn before using it,
## honks at whoever stands in the way and then goes round them.

const SOFT := 3.0  ## m/s2, how hard they like to brake
const GAP := 1.6  ## metres to the car in front when standing
const HEADWAY := 0.7  ## and seconds behind it when driving
const RESPECT := 4.3  ## metres to people and to cars that nobody drives, enough to pull out
const EVERY := 4  ## physics ticks between two looks at the road
const PASSING := 3.5  ## m/s while going round something

var car: Car
var rider: Walker
var traffic: Traffic
var way: Roads.Way
var then: Roads.Way  ## what comes after it
var s: float  ## metres along the way
var nose: float  ## from the car's origin to its front
var tail: float
var blocker: CollisionObject3D  ## what is in the way
var standing := 0.0  ## seconds
var lost := 0.0  ## seconds away from the lane
var _free := INF  ## metres to the blocker
var _pace := 0.0  ## how fast it moves ahead of us
var _aside := 0.0  ## metres to the left of the lane
var _dodge := 0.0  ## and where it should be
var _angry := 0.0  ## seconds behind something that is not traffic
var _next_honk := 2.0
var _pause := 0.0  ## seconds before going on, after a crash or when somebody just stepped out of the way
var _shove := 0.0  ## seconds of pushing against something
var _back := 0.0  ## seconds left of reversing
var _fear := 0.0  ## seconds of getting away from shots
var _tick: int
var _box := PhysicsShapeQueryParameters3D.new()


func _init(c: Car, t: Traffic, who: Walker, on: Roads.Way, offset: float) -> void:
	car = c
	rider = who
	traffic = t
	_take(on, offset)
	nose = car.half.z - car.middle
	tail = car.half.z + car.middle
	_tick = t.rng.randi() % EVERY
	_box.shape = BoxShape3D.new()
	_box.collision_mask = Geo.CARS | Geo.PEOPLE | Geo.OTHERS
	_box.exclude = [car.get_rid()]
	car.driver = self
	car.manned(true)
	car.crashed.connect(_hit)


func _take(on: Roads.Way, offset: float) -> void:
	way = on
	s = offset
	then = way.next[traffic.rng.randi() % way.next.size()]


## The spot on the road this far ahead of the car's origin.
func ahead(d: float) -> Vector3:
	var w := way
	var at := s + d
	while at > w.length:
		at -= w.length
		w = then if w == way else w.next[0]
	return w.at(at) + w.toward(at) * minf(at, 0.0) + w.toward(at).cross(Vector3.DOWN) * _aside


func drive(dt: float) -> void:
	var v := car.speed()
	s += (car.global_position - way.at(s)).dot(way.toward(s))
	if s > way.length:
		_take(then, s - way.length)
	var mine: Roads.Way = traffic.roads.claims.get(self)
	if mine and mine != way and mine != then and s > tail:
		traffic.roads.release(self)
	standing = standing + dt if absf(v) < 0.3 else 0.0
	_free -= (v - _pace) * dt
	_pause -= dt
	_fear -= dt
	_tick += 1
	var look := _tick % EVERY == 0
	if look:
		_look(v)
		_think(v, dt * EVERY)
	if _back > 0.0:
		_back -= dt
		car.drive(-0.45, -_steer(v), false, dt)
		return

	var want := minf(way.limit * (1.35 if _fear > 0.0 and not way.is_turn else 1.0), sqrt(then.limit ** 2 + 2.0 * SOFT * maxf(way.length - s, 0.0)))
	if _aside or lost > 0.0:
		want = minf(want, PASSING)
	var line := way.length - s - nose - 0.3
	if not way.is_turn and mine != then and line < v * v / (2.0 * SOFT) + 3.0:
		if not (look and _free > line and absf(_aside) < 0.5 and traffic.roads.claim(self, then, _room_after(then), dt * EVERY)):
			want = minf(want, sqrt(2.0 * SOFT * maxf(line, 0.0)))
	want = minf(want, sqrt(maxf(_pace ** 2 + 2.0 * SOFT * (_free - (GAP if _in_traffic() else RESPECT) - HEADWAY * _pace), 0.0)))
	if _pause > 0.0:
		want = 0.0
	_shove = _shove + dt if want > 1.0 and absf(v) < 0.3 else 0.0
	if _shove > 1.5 and _on_road(car.to_global(Vector3(0, 0, tail + 0.3)), car.to_global(Vector3(0, 0, tail + 2.3))).is_empty():
		_shove = 0.0
		_back = 1.6
	var throttle := 0.0
	if want > v:
		throttle = minf((want - v) * 1.2 / car.spec.pull, 0.6) if want > 0.2 else 0.0
	elif v > 0.7 and v > want + 0.4:
		throttle = maxf((want - v) * 0.4, -1.0)
	car.drive(throttle, _steer(v), false, dt)


## Turns the wheel towards a spot a few metres ahead on the lane.
func _steer(v: float) -> float:
	var to := car.to_local(ahead(clampf(1.4 + absf(v) * 0.5, 2.6, 8.0))) - Vector3(0, 0, car.base / 2.0)
	return clampf(atan(car.base * 2.0 * -to.x / (to.x * to.x + to.z * to.z)) / car.lock(), -1.0, 1.0)


## Finds the first thing on the road ahead, as far as it takes to stop.
func _look(v: float) -> void:
	_free = INF
	_pace = 0.0
	blocker = null
	var front := car.to_global(Vector3(0, 0, -nose))
	for place in _path(RESPECT + 2.0 + v * HEADWAY + v * v / (2.0 * SOFT)):
		for who: CollisionObject3D in _on_road(place[1], place[2]):
			var gap: float = who.gap(front) if who is Car else who.global_position.distance_to(front) - 0.4
			gap = maxf(gap, place[0] - 0.3)
			if gap < _free:
				_free = gap
				blocker = who
		if blocker:
			var speed: Vector3 = blocker.linear_velocity if blocker is RigidBody3D else Vector3.ZERO
			_pace = maxf(speed.dot((place[2] - place[1]).normalized()), 0.0)
			return


## Where the whole car will be over the next metres: [metres from now, its back, its front] each time.
## In a bend the nose swings wide and the tail cuts in, so there it is worked out the way _steer() will really drive it.
func _path(metres: float, exact := _bends()) -> Array:
	var places := []
	if not exact:
		for i in ceili(metres / 2.0):
			places.append([i * 2.0] + _outline(i * 2.0 + 2.0))
		return places
	const STEP := 0.5
	var most := tan(car.lock()) / car.base
	var dir := -car.global_basis.z
	var rear := car.global_position - dir * car.base / 2.0
	var k := 0.0
	for i in ceili(metres / STEP):
		var to := ahead(k + 2.8) - rear
		dir = dir.rotated(Vector3.UP, clampf(2.0 * to.dot(dir.cross(Vector3.DOWN)) / to.length_squared(), -most, most) * STEP)
		rear += dir * STEP
		var middle := rear + dir * car.base / 2.0
		k += (middle - ahead(k)).dot((ahead(k + STEP) - ahead(k)).normalized())
		if i % 2:
			places.append([i * STEP - STEP, middle - dir * tail, middle + dir * nose])
	return places


func _bends() -> bool:
	return (way.is_turn and way.limit < Roads.CALM) or (way.length - s < 9.0 and then.limit < Roads.CALM and then.is_turn)


## Back and front of the car when it stands on its lane this far ahead.
func _outline(d: float) -> Array:
	var at := ahead(d)
	var dir := (at - ahead(d - 1.0)).normalized()
	return [at - dir * tail, at + dir * nose]


func _in_traffic() -> bool:
	return is_instance_valid(blocker) and blocker is Car and blocker.driver


## Loses patience, pulls out, gets back in, finds the way again.
func _think(v: float, dt: float) -> void:
	var must_wait: bool = not way.is_turn and traffic.roads.claims.get(self) != then and way.length - s - nose < 4.0
	var blocked: bool = blocker and not _in_traffic() and _free < RESPECT + (4.0 if _angry > 5.0 else 1.5)
	var you: Player = traffic.city.player
	var beside: bool = not you.car and car.gap(you.global_position) < 1.0
	if (blocked or beside) and not must_wait and absf(v) < 0.5:
		_angry += dt
		if _angry > _next_honk:
			if not (blocked and blocker is Car and blocker.wreck):
				honk()
			_next_honk = _angry + traffic.rng.randf_range(2.5, 5.0)
		if blocked and _angry > 0.4 and way.is_turn and _bends() and absf(_dodge) < 1.0 and [0.4, -0.4, 0.8, -0.8].any(_edge_past):
			pass
		elif blocked and _angry > 5.0 and absf(_dodge) < 1.0:
			_pull_out()
	elif _angry > 0.0:
		_angry -= dt
		_next_honk = minf(_next_honk, _angry + 2.0)
	if absf(v) < 0.3 and not _dodge and (blocker == you or beside and _angry < 5.0):
		_pause = 2.0
	if _dodge:
		_aside = 0.0
		var home := _open(nose + 7.0) if _bends() else _clear(-tail - 2.0, nose + 7.0)
		_aside = _dodge
		if home:
			_dodge = 0.0
	elif _aside:
		_aside = move_toward(_aside, 0.0, maxf(v, 1.0) * dt * 0.5)
	var off := car.global_position.distance_to(way.at(s)) - absf(_aside)
	lost = lost + dt if off > 2.0 else 0.0
	if off > 3.5:
		traffic.roads.release(self)
		_aside = 0.0
		_dodge = 0.0
		var lane := traffic.roads.nearest(car.global_position, -car.global_basis.z)
		_take(lane, lane.line.get_closest_offset(car.global_position))


## In a bend a little to the side is often enough.
func _edge_past(side: float) -> bool:
	_aside = side
	if not _open(_free + nose):
		_aside = _dodge
		return false
	_dodge = side
	_pause = 0.0
	return true


## Whether nothing is in the way over the next metres.
func _open(metres: float) -> bool:
	return _path(metres, true).all(func(place: Array) -> bool: return _on_road(place[1], place[2]).is_empty())


## Starts to go round what is in the way, if there is room beside it and nobody comes.
func _pull_out() -> void:
	var near_line: bool = not way.is_turn and way.length - s - nose < 17.0  # no room to get back in before the junction
	if near_line and way.limit < Roads.HURRY:
		return
	_aside = traffic.roads.beside(way)
	var free := _clear(-8.0, 34.0)
	var room := _free > 2.5 and _open(nose + 7.0)
	var side := _aside
	_aside = 0.0
	if not free:
		return
	if not room:  # back up a little first
		if _on_road(car.to_global(Vector3(0, 0, tail + 0.3)), car.to_global(Vector3(0, 0, tail + 2.3))).is_empty():
			_back = 1.4
		return
	_pause = 0.0
	if near_line:  # the lane beside it goes the same way: stay there
		var lane := traffic.roads.nearest(ahead(0.0) + way.toward(s).cross(Vector3.DOWN) * side, way.toward(s))
		_take(lane, lane.line.get_closest_offset(car.global_position))
	else:
		_dodge = side
		_aside = side


## Whether the road is free between two places, measured from the car along its lane. Cars that stand still behind do not matter.
func _clear(from: float, to: float) -> bool:
	var d := maxf(from + tail, 0.1 - s)
	while d < minf(to, way.length - s - 2.0 + (then.length if way.is_turn else 0.0)) - nose:
		var place := _outline(d)
		if _on_road(place[0], place[1]).any(func(who: Object) -> bool: return d > 0.0 or not who is Car or absf(who.speed()) > 0.5):
			return false
		d += 2.0
	return true


func _on_road(a: Vector3, b: Vector3) -> Array:
	_box.shape.size = Vector3(car.half.x * 2.0 + (0.6 if _bends() else 0.2), 1.0, a.distance_to(b))
	_box.transform = Transform3D(Basis.looking_at(b - a), (a + b) / 2.0 + Vector3.UP * 0.9)
	return car.get_world_3d().direct_space_state.intersect_shape(_box, 4).map(func(hit: Dictionary) -> CollisionObject3D: return hit.collider)


## How far along a turn the car is, less than 0 before it.
func progress(turn: Roads.Way) -> float:
	return s if way == turn else -1.0 if then == turn else turn.length + s


## Whether there is a free place at the end of a turn, also for those who are on their way there already.
func _room_after(turn: Roads.Way) -> bool:
	var lane := turn.next[0]
	var cars := 1
	for who: Object in traffic.roads.claims:
		if who is Driver and who != self and traffic.roads.claims[who].next[0] == lane:
			cars += 1
	for i in ceili((nose + tail + GAP) * cars / 2.0):
		if _on_road(lane.at(i * 2.0), lane.at(i * 2.0 + 2.0)).any(func(who: Object) -> bool: return who is Car and who.driver):  # go in and round a car somebody left there
			return false
	return true


func honk() -> void:
	car.horn.pitch_scale = traffic.rng.randf_range(0.97, 1.03)
	car.horn.play()


func _hit(_force: float) -> void:
	if _pause < 0.0:
		_pause = traffic.rng.randf_range(1.5, 3.0)
		honk()


## Shots nearby: gets away, or leaves the car and runs if it stands there anyway.
func scare(from: Vector3) -> void:
	_fear = traffic.rng.randf_range(6.0, 12.0)
	if absf(car.speed()) < 1.5 and car.global_position.distance_to(from) < 16.0 and traffic.rng.randf() < 0.5:
		car.hum(false)
		robbed(-1.0 if car.to_local(from).x > 0.0 else 1.0)
		rider.flee(from)
	elif traffic.rng.randf() < 0.4:
		honk()


## Lets go of the car.
func quit() -> void:
	traffic.roads.release(self)
	car.crashed.disconnect(_hit)
	car.driver = null
	car.manned(false)


## Somebody takes the car. The driver gets out on this side, if there is room, and runs.
func robbed(side: float) -> void:
	quit()
	traffic.drivers.erase(self)
	traffic.walkers.append(rider)
	rider.climb_out(car, side)
