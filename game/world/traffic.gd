class_name Traffic extends Node3D
## Keeps the streets busy: always the same number of cars and people, each with a mind of their own.
## Cars that got stuck or were left behind are put back where they belong, but only while you cannot see it.

const CARS := 32
const PEOPLE := 36
const HEARD := 4  ## that many of the nearest cars have a running engine
const FALLEN := 10  ## bodies on the ground, the oldest go first
const PAINTS := ["d9cfb8", "7d8a8c", "cf9a35", "7a4a35", "4d6b78", "b9b2a0", "8a2f22", "d8c9a4", "31585a", "6f7f58", "c9b27a", "923a28", "e4e0d4", "3a3f45"]
const MEN := ["male_adult_08", "male_adult_12", "male_adult_14"]
const WOMEN := ["female_adult_05", "female_adult_15"]
const GAITS := {"m": ["m_walk_neutral", "m_walk_neutral", "m_walk_cool_01"], "f": ["f_walk_neutral", "f_walk_neutral", "f_walk_stroll_01"]}

var city: City
var roads: Roads
var rng := RandomNumberGenerator.new()
var drivers: Array[Driver] = []
var walkers: Array[Walker] = []
var fallen: Array[Person] = []
var rescues := 0  ## cars that got stuck and were put somewhere else
var _want := 0
var _crowd := 0  ## how many people should be walking
var _homes := {}  ## parked car -> where it belongs
var _next_round := 0.0
var _loud := 0.0


func _ready() -> void:
	add_to_group("traffic")


func start(seed_ := randi(), cars := CARS, people := PEOPLE) -> void:
	rng.seed = seed_
	rescues = 0
	_want = cars
	for c in city.cars:
		if not c in city.moving:
			_homes[c] = c.global_transform
		elif cars:
			var lane := roads.nearest(c.global_position, -c.global_basis.z)
			_hire(c, lane, lane.line.get_closest_offset(c.global_position))
			for way in lane.next:  # nobody comes straight at you in the first seconds
				if way.line.get_closest_point(city.player.global_position).distance_to(city.player.global_position) > 3.0:
					drivers[-1].then = way
	for i in cars - drivers.size():
		var c := Car.create(["sedan", "wagon", "sedan", "van"][i % 4], Color(PAINTS[rng.randi() % PAINTS.size()]))
		add_child(c)
		for tries in 200:
			if _enter(c):
				break
	_crowd = people
	while walkers.size() < people:
		_newcomer(false)


func stop() -> void:
	_want = 0
	_crowd = 0
	_homes.clear()
	for d in drivers:
		d.quit()
		d.car.hum(false)
		d.rider.queue_free()
	for c: Car in get_tree().get_nodes_in_group("cars"):
		c.mend()
	for n in fallen + walkers + get_children():
		n.queue_free()
	drivers.clear()
	walkers.clear()
	fallen.clear()


func _somebody(looks: Array) -> Walker:
	var id: String = looks[rng.randi() % looks.size()]
	var gaits: Array = GAITS[id[0]]
	var w: Walker = Walker.new().setup(id, gaits[rng.randi() % gaits.size()], rng.randf())
	w.traffic = self
	w.died.connect(bury)
	return w


func _place(w: Walker, at: Vector3, heading: float) -> void:
	add_child(w)
	w.global_position = at
	w.rotation.y = heading
	w.reset_physics_interpolation()


## Somebody more walks along a pavement, not where you could see them appear.
func _newcomer(hidden := true) -> void:
	var a := rng.randi() % roads.pavement.get_point_count()
	var next := Array(roads.pavement.get_point_connections(a)).filter(func(b: int) -> bool: return not roads.zebra(a, b))
	var from := roads.pavement.get_point_position(a)
	var to: Vector3 = roads.pavement.get_point_position(next[rng.randi() % next.size()])
	var at := from.lerp(to, rng.randf_range(0.1, 0.9))
	if hidden and not unseen(at):
		return
	var w := _somebody(MEN + WOMEN)
	_place(w, at, atan2(from.x - to.x, from.z - to.z))
	w.set_off(self)
	walkers.append(w)


## Somebody died: nobody waits for them any more, and later the body goes.
func bury(who: Person) -> void:
	roads.release(who)
	walkers.erase(who)
	city.people.erase(who)
	for d: Driver in drivers.duplicate():
		if d.rider == who:
			drivers.erase(d)
			d.quit()
			d.car.hum(false)
			d.car.body = who
			return
	lay_down(who)


## Somebody lies on the ground for good, with their money next to them.
func lay_down(who: Walker) -> void:
	fallen.append(who)
	get_tree().call_group("effects", "bleed", who)
	await get_tree().create_timer(1.4, false, true).timeout
	if not is_instance_valid(who) or not who.fall:
		return
	var at := who.fall.middle() + Vector3(randf_range(-0.6, 0.6), 0.5, randf_range(-0.6, 0.6))
	var ground := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + Vector3.DOWN * 2.0, Geo.WORLD))
	if ground:
		add_child(Cash.new(who.purse, ground.position))


## Shots, crashes, explosions: people run and drivers get away.
func alarm(at: Vector3, reach := 40.0) -> void:
	if _loud > 0.0 and reach <= 40.0:  # one burst of shots is one alarm
		return
	_loud = 0.7
	for w: Walker in walkers + city.people:
		if w.global_position.distance_to(at) < reach:
			w.flee(at)
	for d: Driver in drivers.duplicate():
		if d.car.global_position.distance_to(at) < reach:
			d.scare(at)


## Puts somebody at the wheel.
func _hire(c: Car, lane: Roads.Way, at: float) -> void:
	var w := _somebody(MEN)
	w.sit(c)
	drivers.append(Driver.new(c, self, w, lane, at))


## Puts a car on some free stretch of road where nobody is looking, already moving. False if this was no good spot.
func _enter(c: Car) -> bool:
	var lane := roads.lanes[rng.randi() % roads.lanes.size()]
	var at := rng.randf_range(4.0, lane.length - 14.0)
	var spot := lane.at(at)
	if city.player.global_position.distance_to(spot) < 20.0 or (is_physics_processing() and _next_round > 0.0 and not unseen(spot)):
		return false
	if get_tree().get_nodes_in_group("cars").any(func(o: Car) -> bool: return o != c and o.global_position.distance_to(spot) < (11.0 if o.driver else 5.5) and absf(lane.toward(at).cross(o.global_position - spot).y) < 2.0):
		return false
	c.mend()
	c.place(Transform3D(Basis.looking_at(lane.toward(at)), spot + Vector3.UP * 0.05), lane.toward(at) * lane.limit * 0.7)
	_hire(c, lane, at)
	return true


## Everybody on foot.
func crowd() -> Array[Person]:
	var all: Array[Person] = city.people.duplicate()
	all.append_array(walkers)
	if not city.player.car:
		all.append(city.player)
	return all


func _physics_process(dt: float) -> void:
	for d in drivers:
		d.drive(dt)
	_loud -= dt
	_next_round -= dt
	if _next_round < 0.0 and (drivers.size() + _homes.size() + fallen.size()) > 0:
		_next_round = 0.5
		_make_heard()
		_tidy()


func _make_heard() -> void:
	var cam := get_viewport().get_camera_3d()
	var near := drivers.map(func(d: Driver) -> Array: return [d.car.global_position.distance_to(cam.global_position), d.car])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for i in near.size():
		var on: bool = i < HEARD and near[i][0] < 60.0
		if near[i][1].engine.playing != on:
			near[i][1].hum(on)


func _tidy() -> void:
	for d: Driver in drivers.duplicate():
		if (d.standing > 40.0 or d.lost > 15.0) and unseen(d.car.global_position):
			rescues += 1
			drivers.erase(d)
			d.quit()
			d.rider.queue_free()
	for c: Car in get_tree().get_nodes_in_group("cars"):
		if c.driver or not unseen(c.global_position):
			continue
		if _homes.has(c):
			var home: Transform3D = _homes[c]
			if (c.wreck or c.global_position.distance_to(home.origin) > 1.5) and unseen(home.origin) and get_tree().get_nodes_in_group("cars").all(func(o: Car) -> bool: return o == c or o.gap(home.origin) > 2.6):
				c.mend()
				c.place(home)
		elif drivers.size() < _want:
			_enter(c)
	if walkers.size() > _crowd and unseen(walkers[0].global_position):  # drivers who lost their car
		walkers.pop_front().queue_free()
	elif walkers.size() < _crowd:
		_newcomer()
	for post: Array in city.posts:  # somebody new stands where somebody died or ran away
		var who: Variant = post[5]
		var here: bool = is_instance_valid(who) and not who.dead
		if (not here or who._going) and unseen(post[2]):
			if here:
				city.people.erase(who)
				walkers.append(who)
			city.posts.erase(post)
			city._person(post[0], post[1], post[2], post[3], post[4])
			break
	for b: Person in fallen.duplicate():
		if fallen.size() > FALLEN or (b.fall and unseen(b.fall.middle())):
			fallen.erase(b)
			b.queue_free()


## Whether something as big as a car could appear or vanish here without you noticing.
func unseen(at: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	if at.distance_to(cam.global_position) < 35.0:
		return false
	for side in [Vector3(2.4, 1.3, 0), Vector3(-2.4, 1.3, 0), Vector3(0, 1.3, 2.4), Vector3(0, 1.3, -2.4)]:
		if cam.is_position_in_frustum(at + side) and get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(cam.global_position, at + side, Geo.WORLD)).is_empty():
			return false
	return true
