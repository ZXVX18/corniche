class_name Walker extends Person
## Somebody on their way: along the pavements, over the zebras when it is their turn, and round the next corner.
## Also sits at the wheel of the cars in the traffic.

const EVERY := 8  ## physics ticks between two looks around

var traffic: Traffic
var purse := randi_range(20, 180)  ## pounds
var _going := false  ## or they stand somewhere
var _from := -1  ## points of the pavement
var _to := -1
var _first := Vector3.INF  ## where to step onto the pavement
var _side := randf_range(0.05, 0.3)  ## metres to the right of the line
var _brisk := randf_range(0.9, 1.15)
var _hurry := 0.0  ## seconds left of running
var _danger := Vector3.INF  ## and from what
var _room := Vector3.ZERO  ## sideways, past somebody in front
var _slow := 1.0  ## behind somebody who goes the same way
var _held_up := 0.0
var _tick := randi() % EVERY


## Goes to the nearest pavement and on from there. hurry: runs for that many seconds.
func set_off(t: Traffic, hurry := 0.0) -> void:
	traffic = t
	_going = true
	_hurry = hurry
	var near := t.roads.pavement_near(global_position)
	_first = near[0]
	var ends := [near[1], near[2]]
	if (t.roads.pavement.get_point_position(near[1]) - global_position).dot(-global_basis.z) < 0.0:  # keep going the way they face
		ends.reverse()
	_to = ends[0]
	_from = ends[1]


## Something terrible happens there: away from it, along the pavement and not across the streets.
func flee(from: Vector3) -> void:
	if _hurry <= 0.0:
		await _seconds(randf_range(0.05, 0.5))
	if fall or in_car or not traffic:
		return
	_danger = from
	if not _going:
		_clip = _sex + "_walk_neutral"
		set_off(traffic)
	_hurry = randf_range(7.0, 14.0)
	if not traffic.roads.zebra(_from, _to) and _far(_from) > _far(_to):
		var back := _from
		_from = _to
		_to = back


## How far a point of the pavement is from the danger.
func _far(point: int) -> float:
	return traffic.roads.pavement.get_point_position(point).distance_to(_danger)


func _got_up() -> void:
	if traffic and _going:
		set_off(traffic, 5.0)


func _live(dt: float) -> void:
	if not traffic or not _going:
		super(dt)
		return
	_tick += 1
	_hurry -= dt
	var points := traffic.roads.pavement
	var goal := _first
	if _first == Vector3.INF:
		goal = points.get_point_position(_to)
		var zebra := traffic.roads.zebra(_from, _to)
		if zebra and traffic.roads.claims.get(self) != zebra and not (_tick % EVERY == 0 and traffic.roads.claim(self, zebra, true, dt * EVERY)):
			gait(0.0)
			turn_to(goal - global_position, 4.0, dt)
			return
		if not zebra and global_position.y < 0.1:  # off the kerb
			_first = Geometry3D.get_closest_point_to_segment(global_position, points.get_point_position(_from), goal)
		goal += (goal - points.get_point_position(_from)).cross(Vector3.UP).normalized() * _side
	var way := goal - global_position
	way.y = 0.0
	if way.length() < 0.4:
		_arrive()
		return
	var dir := way.normalized()
	if _tick % EVERY == 0:
		_room = _make_room(dir)
	dir = (dir + _room).normalized()
	var pace: float = 4.4 if _hurry > 0.0 else _speeds[_clip] * _brisk * _slow
	turn_to(dir, 6.0, dt)
	step(dir * pace, dt)
	if _hurry > 0.0:
		gait(pace)
	else:
		if anim.current_animation != _clip:
			anim.play(_clip, 0.3)
		anim.speed_scale = _brisk * _slow
	var real := get_real_velocity()
	_held_up = _held_up + dt if Vector2(real.x, real.z).length() < pace * 0.25 else 0.0
	if _held_up > 0.2 and _first != Vector3.INF:
		for i in get_slide_collision_count():
			var c := get_slide_collision(i).get_collider() as Car
			if c:  # stands in the way to the pavement: around its nearer end
				_held_up = 0.0
				var me := c.to_local(global_position)
				_first = c.to_global(Vector3(signf(me.x) * (c.half.x + 0.5), 0, c.middle + signf(me.z - c.middle) * (c.half.z + 0.8)))
				break
	if _held_up > 1.5 and _first == Vector3.INF:  # something is in the way: turn back
		_held_up = 0.0
		var back := _from
		_from = _to
		_to = back


## How far they are across a zebra.
func progress(zebra: Roads.Way) -> float:
	return global_position.distance_to(zebra.at(0))


func _exit_tree() -> void:
	if traffic:  # or a zebra stays closed for good
		traffic.roads.release(self)


func _arrive() -> void:
	if _first != Vector3.INF:
		_first = Vector3.INF
		return
	traffic.roads.release(self)
	var on := Array(traffic.roads.pavement.get_point_connections(_to)).filter(func(p: int) -> bool: return p != _from)
	if on.size() > 1:  # do not cross every street, and none while running away
		var straight := on.filter(func(p: int) -> bool: return not traffic.roads.is_kerb(p))
		if straight and (_hurry > 0.0 or traffic.rng.randf() < 0.6):
			on = straight
	if _hurry > 0.0 and _danger != Vector3.INF:
		on.sort_custom(func(a: int, b: int) -> bool: return _far(a) > _far(b))
		on = on.slice(0, 1)
	var next: int = on[traffic.rng.randi() % on.size()] if on else _from
	_from = _to
	_to = next


func _make_room(dir: Vector3) -> Vector3:
	var right := dir.cross(Vector3.UP)
	_slow = 1.0
	for o in traffic.crowd():
		var d := o.global_position - global_position
		d.y = 0.0
		if o == self or d.length() > 1.4 or d.dot(dir) < 0.0:
			continue
		if o is Walker and (-o.global_basis.z).dot(dir) > 0.5:
			_slow = 0.75
		else:
			return right * (1.0 if d.dot(right) < 0.1 else -1.0) * (1.4 - d.length())
	return Vector3.ZERO


## Sits down at the wheel at once.
func sit(c: Car) -> void:
	c.add_child(self)
	in_car = c
	position = seat(c)
	rotation = Vector3(c.spec.lean, 0, 0)
	_seen(35.0)
	anim.play("m_sit_chair_idle_neutral_01")
	_hold_wheel(c)
	process_mode = Node.PROCESS_MODE_DISABLED


## Out of the car on this side if there is room, and away.
func climb_out(c: Car, side: float) -> void:
	process_mode = Node.PROCESS_MODE_INHERIT
	in_car = null
	set_physics_process(false)
	_seen(0.0)
	var spot := c.free_spot(side)
	var out := -1.0 if c.to_local(spot).x < 0.0 else 1.0
	c.door(out, true)
	reparent(traffic)
	rotation = Vector3(0, rotation.y, 0)
	reset_physics_interpolation()
	await _alight(spot, c.global_rotation.y - out * PI / 2, 0.4, 3.0)
	if dead:
		return
	c.door(out, false)
	set_physics_process(true)
	set_off(traffic, 7.0)


## Dead at the wheel, and somebody takes the car.
func pulled_out(side: float) -> void:
	var spot := in_car.free_spot(side)
	in_car.body = null
	in_car = null
	process_mode = Node.PROCESS_MODE_INHERIT
	_seen(0.0)
	reparent(traffic)
	global_position = spot
	rotation = Vector3(0, rotation.y, 0)
	reset_physics_interpolation()
	topple(Vector3.ZERO)
	traffic.lay_down(self)


## Up to how far away they are drawn, 0 = always. Nobody can make out a face behind a windscreen from across the street.
func _seen(until: float) -> void:
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		m.visibility_range_end = until
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if until else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
