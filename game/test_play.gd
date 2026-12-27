extends SceneTree
## Plays the real game with simulated key presses, without a window and faster than real time. Run by tools/test.sh.
## Every test_ function returns "" when it passes, or what went wrong.

const INLAND := 0.0  ## headings, in radians
const WEST := PI / 2
const SEA := PI
const EAST := -PI / 2
var main: Node
var player: Node3D
var cam: Node3D
var paused_at_start := false  ## macOS takes the focus away for a moment while a game goes full screen
var first_look := 0.0  ## camera distance before any key was pressed


func _initialize() -> void:
	set_meta("quiet", true)  # empty streets, only the traffic tests let the traffic start
	seed(1 + OS.get_environment("SEED").to_int())  # SEED=3 tools/test.sh ... plays it with other luck
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _run() -> void:
	await _wait(0.6)
	main = current_scene
	player = main.get("player")
	cam = main.get("cam")
	main.hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	paused_at_start = paused
	paused = false
	first_look = cam.global_position.distance_to(player.global_position) if player else 0.0
	var homes := {}
	for c in main.city.cars + main.city.loose if player else []:
		homes[c] = c.global_transform
	var want := OS.get_cmdline_user_args()
	var bad := 0
	var n := 0
	for m in get_script().get_script_method_list():
		var t: String = m.name
		if not t.begins_with("test_"):
			continue
		n += 1
		if not (want.is_empty() or (n % int(want[0].get_slice("/", 1)) == int(want[0].get_slice("/", 0)) - 1 if "/" in want[0] else want[0] in t)):
			continue
		for c in homes:  # every test starts from the same street
			if c is Car:
				c.mend()
				c.place(homes[c])
			else:
				c.global_transform = homes[c]
				c.linear_velocity = Vector3.ZERO
				c.angular_velocity = Vector3.ZERO
				c.sleeping = true
		var why: String = "there is no player to control" if player == null else await call(t)
		for k in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_SHIFT, KEY_SPACE, KEY_F, KEY_R, KEY_1, KEY_2, KEY_3, KEY_4]:
			_key(k, false)
		_button(MOUSE_BUTTON_LEFT, false)
		_button(MOUSE_BUTTON_RIGHT, false)
		while player.dying >= 0.0:  # some tests are deadly
			await physics_frame
		if player.gun:
			player.take("")
		for g in player._guns.values():
			g.rounds = g.spec.size
		player.health = 100.0
		player.money = 0
		bad += int(why != "")
		print("%s  %s%s" % ["FAIL" if why else "PASS", t.trim_prefix("test_").replace("_", " "), "   -> " + why if why else ""])
	main.leave(1 if bad else 0)


# ---------- helpers ----------

func _wait(seconds: float) -> void:
	for i in maxi(1, roundi(seconds * 60.0)):
		await physics_frame


func _key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func _button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


## Turns the camera until this spot is in the middle of the picture.
func _look(at: Vector3) -> void:
	for i in 40:
		var to: Vector3 = at - cam.global_position
		cam.yaw = atan2(-to.x, -to.z)
		cam.pitch = asin(to.y / to.length())
		await physics_frame


## Takes a gun in hand and raises it at this spot.
func _aim(key: Key, at: Vector3) -> void:
	await _tap(key)
	_button(MOUSE_BUTTON_RIGHT, true)
	await _wait(0.5)
	await _look(at)


func _click(seconds := 0.05) -> void:
	_button(MOUSE_BUTTON_LEFT, true)
	await _wait(seconds)
	_button(MOUSE_BUTTON_LEFT, false)


## Holds keys for a while and returns the velocity of whatever moves, measured over the last tenth of a second.
func _hold(keys: Array, seconds: float) -> Vector3:
	var who: Node3D = player.car if player.car else player
	for k in keys:
		_key(k, true)
	await _wait(seconds - 0.1)
	var from := who.global_position
	await _wait(0.1)
	var v := (who.global_position - from) / 0.1
	for k in keys:
		_key(k, false)
	return v


func _tap(k: Key) -> void:
	_key(k, true)
	await _wait(0.05)
	_key(k, false)


func _stand(at: Vector3, heading: float) -> void:
	player.place(at, heading)
	cam.yaw = heading
	await _wait(0.3)


func _car(id: String) -> Node3D:
	return main.city.cars.filter(func(c: Node3D) -> bool: return c.id == id)[0]


## Puts a car somewhere with the player already at the wheel.
func _drive(id: String, at: Vector3, heading: float) -> Node3D:
	var c := _car(id)
	c.place(Transform3D(Basis(Vector3.UP, heading), at))
	await _stand(at + Basis(Vector3.UP, heading) * Vector3(-1.9, 0, 0), heading)
	await _tap(KEY_F)
	for i in 30:
		if player.car == c:
			break
		await _wait(0.1)
	await _wait(0.4)
	return c


## Volume of a sound in dB, or -80 when it is not playing.
func _loud(p: AudioStreamPlayer3D) -> float:
	return p.volume_db if p.playing else -80.0


## Drives through points on the map (x, z) with W, A, S and D, the way a careful person would.
func _follow(points: Array, top: float) -> void:
	var c: Node3D = player.car
	for p: Vector2 in points:
		for i in 1200:
			var to := c.to_local(Vector3(p.x, c.global_position.y, p.y))
			if Vector2(to.x, to.z).length() < 5.0:
				break
			var a: float = atan2(-to.x, -to.z) - c.steering * 0.35
			_key(KEY_A, a > 0.05)
			_key(KEY_D, a < -0.05)
			var want := top * clampf(1.4 - absf(a) * 1.6, 0.3, 1.0)
			_key(KEY_W, c.speed() < want)
			_key(KEY_S, c.speed() > want + 4.0)
			await physics_frame
	for k in [KEY_W, KEY_A, KEY_S, KEY_D]:
		_key(k, false)


func _between(x: float, lo: float, hi: float, what: String) -> String:
	return "" if x >= lo and x <= hi else "%s is %.2f, wanted %.2f to %.2f" % [what, x, lo, hi]


func _first(checks: Array) -> String:
	for c: String in checks:
		if c:
			return c
	return ""


func _upright(c: Node3D) -> String:
	return _between(c.global_basis.y.y, 0.85, 1.01, "uprightness")


# ---------- on foot ----------

func test_losing_focus_pauses_but_not_while_starting() -> String:
	await _wait(2.0)
	main.hud.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var later := paused
	main.hud.pause(false)
	return _first(["the game starts paused" if paused_at_start else "", "" if later else "switching to another app does not pause"])


func test_a_click_goes_on_after_a_pause() -> String:
	main.hud.pause(true)
	await process_frame
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = root.get_visible_rect().size / 2
	root.push_input(e)
	await process_frame
	var stuck := paused
	main.hud.pause(false)
	return "still paused after a click" if stuck else ""


func test_stands_on_the_road() -> String:
	await _stand(Vector3(-3.2, 0, 8.9), WEST)
	return _between(player.global_position.y, -0.03, 0.03, "height")


func test_walks_at_a_walking_pace() -> String:
	await _stand(Vector3(-60, 0, 9), WEST)
	var v := await _hold([KEY_W], 2.0)
	return _first([_between(-v.x, 1.3, 2.0, "speed west"), _between(absf(v.z), 0, 0.1, "sideways speed")])


func test_runs_with_shift() -> String:
	await _stand(Vector3(-60, 0, 9), WEST)
	return _between(-(await _hold([KEY_W, KEY_SHIFT], 2.0)).x, 5.0, 6.3, "speed west")


func test_feet_touch_the_ground() -> String:
	var sk: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
	for gait in [[KEY_W], [KEY_W, KEY_SHIFT]]:
		await _stand(Vector3(60, 0.05, 9), WEST)
		for k in gait:
			_key(k, true)
		await _wait(1.2)
		var low := 9.0
		for i in 45:
			await _wait(0.02)
			for side in ["L", "R"]:
				low = minf(low, (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 %s Toe0" % side))).origin.y - player.global_position.y)
		for k in gait:
			_key(k, false)
		if low < -0.04 or low > 0.04:
			return "lowest toe is %.2f m from the ground while %s" % [low, "running" if gait.size() > 1 else "walking"]
	return ""


func test_walks_where_the_camera_looks() -> String:
	await _stand(Vector3(-60, 0, 9), EAST)
	return _between((await _hold([KEY_W], 1.5)).x, 1.3, 2.0, "speed east")


func test_steps_up_the_kerb() -> String:
	await _stand(Vector3(-40, 0, 6.2), INLAND)
	await _hold([KEY_W], 2.4)
	return _first([_between(player.global_position.z, 1.0, 3.9, "z"), _between(player.global_position.y, 0.14, 0.21, "height")])


func test_is_stopped_by_a_building() -> String:
	await _stand(Vector3(-40, 0.17, 3), INLAND)
	await _hold([KEY_W, KEY_SHIFT], 2.0)
	return _between(player.global_position.z, -0.1, 1.5, "z")


func test_is_stopped_by_the_sea_wall() -> String:
	await _stand(Vector3(-40, 0.17, 27), SEA)
	await _hold([KEY_W, KEY_SHIFT], 2.0)
	return _between(player.global_position.z, 28.0, 30.0, "z")


func test_cannot_walk_off_the_edge_of_the_world() -> String:
	await _stand(Vector3(-155, 0, 9), WEST)
	await _hold([KEY_W, KEY_SHIFT], 3.0)
	return _first([_between(player.global_position.x, -166, -161, "x"), _between(player.global_position.y, -0.1, 0.3, "height")])


func test_is_stopped_by_a_palm() -> String:
	var palm: Vector3 = main.city.palms[10]
	await _stand(Vector3(palm.x + 1.5, 0.17, palm.z), WEST)
	await _hold([KEY_W], 2.5)
	return _between(player.global_position.x - palm.x, 0.0, 1.5, "distance from the trunk") if absf(player.global_position.z - palm.z) < 0.2 else ""


func test_camera_stays_out_of_buildings() -> String:
	await _stand(Vector3(-40, 0.17, 0.9), SEA)  # back against the wall
	await _wait(0.5)
	return _between(cam.global_position.z, -0.2, 0.9, "camera z")  # windows sit 0.28 back


# ---------- in a car ----------

func test_gets_in_and_the_camera_follows() -> String:
	var c := await _drive("hero", Vector3(-60, 0.05, 9), WEST)
	return "still on foot" if player.car != c else "" if cam.target == c else "camera did not switch"


func test_camera_starts_behind_the_player() -> String:
	return _between(first_look, 2.0, 4.0, "camera distance at the start")


func test_gets_in_from_two_metres_away() -> String:
	var c := _car("hero")
	await _stand(c.to_global(Vector3(-c.half.x - 2.0, 0, 0)), INLAND)
	await _tap(KEY_F)
	await _wait(2.5)
	return "" if player.car == c else "still on foot"


func test_cars_stand_at_their_modelled_height() -> String:
	for id in ["hero", "sedan", "wagon", "van"]:
		var c := _car(id)
		c.place(Transform3D(Basis(Vector3.UP, WEST), Vector3(150, 0.02, 9)))
		await _wait(2.5)
		var why := _between(c.global_position.y, -0.012, 0.012, id + " height")
		c.place(Transform3D(Basis(), Vector3(100, 0.1, 19.5)))
		if why:
			return why
	return ""


func test_driver_fits_in_every_car() -> String:
	for spec in [["hero", 1.15], ["sedan", 1.41], ["wagon", 1.43], ["van", 1.90]]:
		var c := await _drive(spec[0], Vector3(150, 0.05, 9), WEST)
		var sk: Skeleton3D = player.find_children("*", "Skeleton3D", true, false)[0]
		var at := func(bone: String) -> Vector3: return c.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 " + bone)).origin)
		var head: Vector3 = at.call("Head")
		var why := _first([_between(head.y + 0.18, spec[1] - 0.35, spec[1] - 0.02, spec[0] + " top of the head"),
			_between(minf(at.call("L Foot").y, at.call("R Foot").y) - c.deck, 0.05, 0.16, spec[0] + " ankle above the cabin floor"),
			_between(at.call("L Hand").distance_to(c.wheel), 0.0, 0.26, spec[0] + " left hand to steering wheel"),
			_between(at.call("R Hand").distance_to(c.wheel), 0.0, 0.26, spec[0] + " right hand to steering wheel")])
		c.place(Transform3D(Basis(), Vector3(100, 0.1, 19.5)))
		if why:
			return why
	return ""


func test_first_car_pulls_out_and_keeps_its_lane() -> String:
	var c := _car("hero")
	await _stand(c.to_global(Vector3(-c.half.x - 0.5, 0, 0)), WEST)
	await _tap(KEY_F)
	await _wait(1.8)
	var hits := []
	c.crashed.connect(hits.append)
	await _follow([Vector2(-23, 9.4), Vector2(-42, 11.4), Vector2(-60, 11.4)], 16.0)  # a van stands in the lane at -52
	var off := 0.0
	await _follow([Vector2(-85, 9)], 24.0)
	for x in [-100, -120, -140]:
		await _follow([Vector2(x, 9)], 24.0)
		off = maxf(off, absf(c.global_position.z - 9.0))
	return _first(["ran into something at %s" % c.global_position if hits else "", _between(c.global_position.x, -150, -130, "x at the end of the drive"), _between(off, 0, 0.8, "metres off the lane")])


func test_does_nothing_with_no_car_near() -> String:
	await _stand(Vector3(-100, 0, 9), WEST)
	await _tap(KEY_F)
	await _wait(1.0)
	return "got into a car from far away" if player.car else ""


func test_hero_car_is_quick() -> String:
	var c := await _drive("hero", Vector3(150, 0.05, 9), WEST)
	var v := await _hold([KEY_W], 4.0)
	return _first([_between(-v.x, 22, 40, "speed after 4 s"), _upright(c), _between(c.global_position.z, 8, 10, "drift off a straight line")])


func test_old_cars_can_be_driven() -> String:
	for id in ["sedan", "wagon", "van"]:
		var c := await _drive(id, Vector3(150, 0.05, 9), WEST)
		var v := await _hold([KEY_W], 4.0)
		var why := _first([_between(-v.x, 9, 20, id + " speed after 4 s"), _upright(c)])
		c.place(Transform3D(Basis(), Vector3(100, 0.1, 19.5)))  # out of the next one's way
		if why:
			return why
	return ""


func test_a_steers_left_and_d_steers_right() -> String:
	for side in [[KEY_A, 1.0], [KEY_D, -1.0]]:
		var c := await _drive("hero", Vector3(0, 0.05, 9), INLAND)
		c.place(Transform3D(Basis(Vector3.UP, EAST), Vector3(-8, 0.05, 11 if side[0] == KEY_A else 7)))
		await _wait(0.2)
		await _hold([KEY_W], 0.9)
		await _hold([KEY_W, side[0]], 0.7)
		var turned: float = angle_difference(EAST, c.global_rotation.y) * side[1]
		if turned < 0.25:
			return "turned %.2f rad with %s, wanted at least 0.25" % [turned, OS.get_keycode_string(side[0])]
	return ""


func test_brakes_then_reverses() -> String:
	var c := await _drive("hero", Vector3(-30, 0.05, 9), WEST)
	await _hold([KEY_W], 2.0)
	var from := c.global_position.x
	_key(KEY_S, true)
	var t := 0.0
	while -c.linear_velocity.x > 0.5 and t < 5.0:
		await _wait(0.05)
		t += 0.05
	var stopped := absf(c.global_position.x - from)
	await _wait(1.6)
	var back: float = c.linear_velocity.x
	_key(KEY_S, false)
	return _first([_between(stopped, 3, 28, "braking distance"), _between(back, 2, 12, "reverse speed"), _upright(c)])


func test_survives_a_crash_into_a_building() -> String:
	var c := await _drive("hero", Vector3(-60, 0.05, 11.5), INLAND)
	await _hold([KEY_W], 2.5)
	var z := c.global_position.z
	await _wait(1.0)
	var why := _first([_between(z, 0, 8, "z after the crash"), _upright(c)])
	await _hold([KEY_S], 2.0)
	return why if why else _between(c.global_position.z - z, 1.0, 14.0, "distance reversed out")


func test_gets_out_on_the_drivers_side() -> String:
	var c := await _drive("hero", Vector3(-60, 0.05, 9), WEST)
	await _tap(KEY_F)
	await _wait(2.0)
	var at: Vector3 = c.global_transform.affine_inverse() * player.global_position
	return _first(["still in the car" if player.car else "", _between(at.x, -2.6, -1.0, "side offset"), _between(player.global_position.y, -0.05, 0.2, "height"), "camera did not switch" if cam.target != player else ""])


func test_gets_out_on_the_free_side_when_blocked() -> String:
	var c := await _drive("sedan", Vector3(-60, 0.05, 9), EAST)
	c.place(Transform3D(Basis(Vector3.UP, EAST), Vector3(-60, 0.2, 1.05)))  # driver's door against the building
	await _wait(0.5)
	await _tap(KEY_F)
	await _wait(2.0)
	return _first(["still in the car" if player.car else "", _between(player.global_position.z, 1.6, 5.0, "z"), _between(player.global_position.y, -0.05, 0.3, "height")])


func test_stops_the_car_before_getting_out() -> String:
	var c := await _drive("hero", Vector3(-20, 0.05, 9), WEST)
	await _hold([KEY_W], 2.0)
	await _tap(KEY_F)
	await _wait(4.0)
	return _first(["still in the car" if player.car else "", _between(c.linear_velocity.length(), 0, 0.5, "car speed"), _between(player.global_position.distance_to(c.global_position), 0.8, 4.0, "distance to the car")])


func test_turns_upright_after_rolling_over() -> String:
	var c := await _drive("hero", Vector3(-60, 0.05, 9), WEST)
	c.place(Transform3D(Basis(Vector3.UP, WEST) * Basis(Vector3.BACK, PI), Vector3(-60, 1.6, 9)))
	await _wait(5.0)
	return _upright(c)


func test_comes_back_from_the_sea() -> String:
	var c := await _drive("hero", Vector3(-60, 0.05, 9), WEST)
	await _hold([KEY_W], 1.0)
	c.place(Transform3D(Basis(Vector3.UP, WEST), Vector3(-70, 1, 45)))
	await _wait(5.0)
	return _first([_between(c.global_position.z, 4, 23, "z"), _between(c.global_position.y, -0.2, 0.5, "height"), _upright(c)])


func test_every_car_climbs_the_kerb() -> String:
	for id in ["hero", "sedan", "wagon", "van"]:
		var c := await _drive(id, Vector3(-1, 0.25, 2.4), WEST)
		await _hold([KEY_W], 2.2)
		var why := _first([_between(c.global_position.x, -30.0, -6.5, id + " x"), _between(c.global_position.y, 0.1, 0.3, id + " height"), _upright(c)])
		c.place(Transform3D(Basis(), Vector3(100, 0.1, 19.5)))
		if why:
			return why
	return ""


func test_people_get_out_of_the_way() -> String:
	var c := await _drive("hero", Vector3(60, 0.05, 9), EAST)
	var who: Node3D = main.city.people.filter(func(p: Node3D) -> bool: return not p._going)[0]
	who.wits = 0.3
	var home := who.position
	who.position = Vector3(85, 0, 9)
	_key(KEY_W, true)
	var closest := 99.0
	for i in 220:
		await physics_frame
		closest = minf(closest, absf(c.global_transform.affine_inverse().basis.x.dot(who.position - c.global_position)) if (who.position - c.global_position).length() < 2.6 else 99.0)
	_key(KEY_W, false)
	var passed: bool = c.global_position.x > 87.0
	who.position = home
	who._displaced = false
	return _first(["" if passed else "the car never got there", _between(closest, 1.3, 99.0, "gap to the car's centre line")])


func test_knocks_over_cafe_chairs() -> String:
	var chair: Node3D = main.city.loose[0]
	var from := chair.global_position
	var c := await _drive("van", from + Vector3(9, 0, 0), WEST)
	await _hold([KEY_W], 3.0)
	return _between(chair.global_position.distance_to(from), 0.4, 60.0, "distance the chair moved, van at %s, driving %s," % [c.global_position, player.car == c])


func test_engine_runs_only_with_a_driver() -> String:
	var c := await _drive("sedan", Vector3(150, 0.05, 9), WEST)
	await _wait(1.2)
	var idle := _loud(c.engine)
	var idle_pitch: float = c.engine.pitch_scale
	var others: Array = main.city.cars.filter(func(x: Node3D) -> bool: return x != c and _loud(x.engine) > -60.0)
	await _hold([KEY_W], 2.0)
	var rise: float = c.engine.pitch_scale / idle_pitch
	var rolling := _loud(c.road)
	await _tap(KEY_F)
	await _wait(5.0)
	return _first([_between(idle, -40, 0, "engine volume at the wheel"), "a parked car is running" if others else "",
		_between(rise, 1.5, 8.0, "rise in revs when pulling away"), _between(rolling, -40, 0, "road noise at speed"), _between(_loud(c.engine), -80, -60, "engine volume after getting out")])


func test_tyres_squeal_when_sliding() -> String:
	var c := await _drive("hero", Vector3(150, 0.05, 9), WEST)
	await _hold([KEY_W], 1.6)
	await _wait(0.5)
	var rolling := _loud(c.tyres)
	await _hold([KEY_SPACE, KEY_A], 0.6)
	return _first([_between(rolling, -80, -40, "tyre volume rolling straight"), _between(_loud(c.tyres), -24, 6, "tyre volume in a handbrake turn")])


func test_a_crash_is_heard_and_a_kerb_is_not() -> String:
	var c := await _drive("sedan", Vector3(-1, 0.25, 2.4), WEST)
	var hits := []
	c.crashed.connect(hits.append)
	await _hold([KEY_W], 1.5)
	var kerb := hits.size()
	c.place(Transform3D(Basis(Vector3.UP, INLAND), Vector3(-40, 0.05, 22)))
	await _hold([KEY_W], 3.5)
	var why := _first(["the kerb sounded like a crash (%s)" % [hits] if kerb else "", "no crash was heard" if hits.is_empty() else "", _between(hits.size(), 1, 6, "crashes from one wall")])
	return why


func test_chairs_clatter_when_hit() -> String:
	var c := await _drive("van", Vector3(-1, 0.25, 2.4), WEST)
	c.clatter.stop()  # it may still ring from an earlier test, which took no real time
	await _wait(0.2)
	var before := _loud(c.clatter)
	await _hold([KEY_W], 3.0)
	return _first([_between(before, -80, -80, "clatter before anything was hit"), "" if c.clatter.playing else "chairs fell over in silence"])


func test_doors_are_heard() -> String:
	var c := _car("sedan")
	await _stand(c.to_global(Vector3(-1.7, 0, 0)), INLAND)
	await _tap(KEY_F)
	await _wait(0.9)
	return "" if c.latch.playing else "getting in is silent"


func test_footsteps_follow_the_feet() -> String:
	await _stand(Vector3(60, 0.05, 9), WEST)
	var n := [0]
	player.stepped.connect(func() -> void: n[0] += 1)
	await _wait(2.0)
	var standing: int = n[0]
	await _hold([KEY_W], 4.0)
	await _wait(0.5)
	var walking: int = n[0]
	await _hold([KEY_W, KEY_SHIFT], 3.0)
	return _first([_between(standing, 0, 0, "steps while standing"), _between(walking, 6, 10, "steps in 4 s of walking"), _between(n[0] - walking, 8, 14, "steps in 3 s of running")])


func test_sea_is_heard_from_the_shore() -> String:
	await _stand(Vector3(100, 0.2, 27), SEA)
	await _wait(0.3)
	var sea: AudioStreamPlayer3D = main.sounds.sea
	return _first([_between(_loud(sea), -30, 0, "sea volume"), _between(sea.global_position.x, 95, 105, "where along the shore it comes from"), _between(sea.global_position.z, 30, 60, "distance out")])


func test_the_game_does_not_start_with_a_bang() -> String:
	var s := Sounds.new()
	main.add_child(s)
	var wrong := ""
	for i in 5:
		for p in [s.sea, s.traffic, s.crickets]:
			if p.playing and p.global_position == Vector3.ZERO:
				wrong = "a street sound plays from the middle of the map before it is put in place"
		await process_frame
	s.free()
	return wrong


func test_gulls_by_day_and_crickets_by_night() -> String:
	var night := func(h: float) -> float:
		main.daylight.set_hour(h)
		await _wait(3.0)
		return _loud(main.sounds.crickets)
	var day: float = await night.call(17.5)
	var gulls: bool = main.sounds.gulls_awake()
	var dark: float = await night.call(20.9)
	var asleep: bool = not main.sounds.gulls_awake()
	main.daylight.set_hour(18.2)
	return _first([_between(day, -80, -50, "crickets by day"), _between(dark, -40, 0, "crickets by night"), "" if gulls and asleep else "gulls at the wrong time"])


# ---------- the map ----------

const UP := [-90.0, 0.0, 90.0]  ## x of the streets that run inland
const ALONG := [-52.5, -111.5]  ## z of the streets behind the seafront
const ALLEYS := [-23.0, -82.0]


## Walks everywhere a person could go, a metre at a time.
func test_every_street_is_reachable_and_none_leads_out_of_the_city() -> String:
	await _wait(0.1)
	var space := player.get_world_3d().direct_space_state
	var seen := {Vector2i(0, 9): true}
	var todo: Array[Vector2i] = [Vector2i(0, 9)]
	while todo:
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n := c + d
			var here := Vector3(c.x + 0.37, 0.9, c.y + 0.41)  # not on whole metres, where the joints between houses are
			var there := Vector3(n.x + 0.37, 0.9, n.y + 0.41)
			if seen.has(n) or space.intersect_ray(PhysicsRayQueryParameters3D.create(here, there, 1)):
				continue
			var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(there, there + Vector3.DOWN * 1.9, 1))
			if down.is_empty() or down.position.y < -0.05:
				return "you can walk off the ground at %s" % n
			seen[n] = true
			todo.append(n)
	var places := [Vector2i(0, -126 + 6), Vector2i(-155, 9), Vector2i(155, 20)]
	for x: float in UP:
		places += [Vector2i(int(x), -30), Vector2i(int(x), -80), Vector2i(int(x), -111)]
	for x in [-45, 45]:
		places += [Vector2i(x, -52), Vector2i(x, -111), Vector2i(x, -23), Vector2i(x, -82)]
	for p: Vector2i in places:
		if not seen.has(p):
			return "cannot get to %s" % p
	return ""


## Clockwise, in the right-hand lane.
func test_can_drive_round_every_block() -> String:
	for x in [[UP[0], UP[1]], [UP[1], UP[2]]]:
		for z in [[ALONG[0], 0.0], [ALONG[1], ALONG[0]]]:
			var start := Vector2(x[0] + 1.5, z[0] + 25.0)
			var c := await _drive("sedan", Vector3(start.x, 0.05, start.y), INLAND)
			var hits := []
			c.crashed.connect(func(_force: float) -> void: hits.append(c.global_position.snapped(Vector3.ONE * 0.1)))
			var back := [Vector2(x[1] - 1.5, z[1] - 1.5), Vector2(start.x, z[1] - 1.5)]
			if z[1] == 0.0:  # along the seafront, past the parked cars
				back = [Vector2(x[1] - 1.5, 9), Vector2(x[1] - 22, 11), Vector2(start.x + 14, 11), Vector2(start.x, 8)]
			await _follow([Vector2(start.x, z[0] + 1.5), Vector2(x[1] - 1.5, z[0] + 1.5)] + back + [start], 11.0)
			var left := Vector2(c.global_position.x, c.global_position.z).distance_to(start)
			if hits or left > 9.0 or player.car != c:
				return "block at %s, %s: %s" % [x, z, "ran into something at %s" % [hits] if hits else "ended up %.0f m from the start at %s" % [left, c.global_position]]
	return ""


func test_alleys_lead_from_street_to_street() -> String:
	for x in [-45.0, 45.0]:
		for z: float in ALLEYS:
			var c := await _drive("hero", Vector3(x - 40.5, 0.3, z), EAST)
			var hits := []
			c.crashed.connect(func(_force: float) -> void: hits.append(c.global_position.snapped(Vector3.ONE * 0.1)))
			await _follow([Vector2(x + 44.0, z)], 13.0)
			if hits or c.global_position.x < x + 36.0:
				return "alley at %s, %s: stopped at %s, ran into something at %s" % [x, z, c.global_position, hits]
	return ""


func test_can_turn_round_at_both_ends_of_the_seafront() -> String:
	for s in [[-1.0, WEST, 9.4, 19.6], [1.0, EAST, 19.6, 9.4]]:
		var c := await _drive("sedan", Vector3(s[0] * 122.0, 0.05, s[2]), s[1])
		var hits := []
		c.crashed.connect(func(_force: float) -> void: hits.append(c.global_position.snapped(Vector3.ONE * 0.1)))
		var out: float = signf(s[2] - 14.8)
		await _follow([Vector2(s[0] * 146, s[2] + out * 1.6), Vector2(s[0] * 156, 14.8 + out * 3.0), Vector2(s[0] * 156, 14.8 - out * 3.0), Vector2(s[0] * 144, s[3]), Vector2(s[0] * 122, s[3])], 9.0)
		if hits or absf(c.global_position.x - s[0] * 122.0) > 8.0:
			return "at the %s end: got to %s, ran into something at %s" % ["west" if s[0] < 0 else "east", c.global_position, hits]
	return ""


func test_street_lights_reach_every_street_and_alley() -> String:
	var lamps := get_nodes_in_group("street_lights").map(func(l: Node3D) -> Vector2: return Vector2(l.global_position.x, l.global_position.z))
	var spots := []
	for x: float in UP:
		for i in 28:
			spots.append(Vector2(x, -4.0 - i * 4.0))
	for z: float in ALONG + ALLEYS:
		for i in 42:
			spots.append(Vector2(-84.0 + i * 4.0, z))
	var dark := spots.filter(func(p: Vector2) -> bool: return lamps.all(func(l: Vector2) -> bool: return l.distance_to(p) > (18.0 if p.y in ALLEYS else 13.0)))
	return "no lamp near %s" % [dark.slice(0, 6)] if dark else ""


func test_nothing_moves_until_it_is_touched() -> String:
	await _stand(Vector3(-100, 0, 9), WEST)
	var from := {}
	for c in main.city.cars + main.city.loose:
		from[c] = c.global_position
		c.sleeping = false
	await _wait(1.5)
	for c in from:
		if c.global_position.distance_to(from[c]) > 0.25:
			return "%s slid from %s to %s" % [c.name, from[c], c.global_position]
	return ""


func test_a_car_goes_through_a_market_stall() -> String:
	var stall: Node3D = main.city.stalls[3]
	var from := stall.global_position
	var c := await _drive("sedan", from + Vector3(4.8, 0.1, 0), WEST)
	await _hold([KEY_W], 3.2)
	return _first([_between(stall.global_position.distance_to(from), 0.5, 60.0, "distance the stall moved"), _between(from.x - c.global_position.x, 0.0, 40.0, "how far past it the car got"), _upright(c)])


func test_tower_clock_shows_the_hour() -> String:
	main.set_hour(15.0)
	var hands: Array = main.city.hands[0]  # the face that looks at the sea
	var hour: Vector3 = hands[0].global_basis.y.normalized()
	var minute: Vector3 = hands[1].global_basis.y.normalized()
	main.set_hour(18.2)
	return _first([_between(hour.x, 0.99, 1.01, "how far right the hour hand points at three"), _between(minute.y, 0.99, 1.01, "how far up the minute hand points")])


func test_the_bell_rings_when_the_hour_is_full() -> String:
	main.set_hour(18.2)
	main.sounds.bell.stop()
	main.set_hour(18.9)
	var early: bool = main.sounds.bell.playing
	main.set_hour(19.0)
	var rang: bool = main.sounds.bell.playing
	main.set_hour(18.2)
	return "rang too early" if early else "" if rang else "the bell stayed silent"


func test_far_traffic_stays_far_away() -> String:
	await _stand(Vector3(40, 0.05, ALONG[1]), WEST)
	await _wait(0.2)
	return _between(main.sounds.traffic.global_position.distance_to(player.global_position), 100, 300, "distance to the far traffic")


func test_eyes_get_used_to_the_shade() -> String:
	await _stand(Vector3(40, 0.05, 9), WEST)
	await _wait(2.0)
	var sun: float = main.daylight.env.tonemap_exposure
	await _stand(Vector3(40, 0.05, ALONG[0]), WEST)
	await _wait(2.0)
	return _between(main.daylight.env.tonemap_exposure / sun, 1.3, 3.0, "how much brighter the camera gets in a narrow street")


# ---------- traffic ----------

func test_nothing_stands_on_the_lanes_and_pavements() -> String:
	var roads: Object = main.city.get("roads")
	if not roads:
		return "there are no lanes"
	await _wait(0.1)
	var space := player.get_world_3d().direct_space_state
	var car := PhysicsShapeQueryParameters3D.new()
	car.shape = BoxShape3D.new()
	car.shape.size = Vector3(2.1, 1.0, 1.0)
	car.collision_mask = Geo.WORLD | Geo.CARS | Geo.LOOSE
	car.exclude = main.city.moving.map(func(c: Car) -> RID: return c.get_rid())  # these drive off when traffic starts
	for way in roads.lanes + roads.turns:
		for i in int(way.length):
			var at: Vector3 = way.at(i)
			car.transform = Transform3D(Basis.looking_at(way.at(i + 1.0) - at), at + Vector3.UP * 0.85)
			for hit in space.intersect_shape(car, 1):
				return "%s stands on a lane at %s" % [hit.collider.name, at.snapped(Vector3.ONE * 0.1)]
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = CapsuleShape3D.new()
	body.shape.radius = 0.45
	body.shape.height = 1.6
	body.collision_mask = Geo.WORLD | Geo.CARS | Geo.LOOSE
	for a: int in roads.pavement.get_point_ids():
		for b: int in roads.pavement.get_point_connections(a):
			var from: Vector3 = roads.pavement.get_point_position(a)
			var to: Vector3 = roads.pavement.get_point_position(b)
			for i in int(from.distance_to(to) / 0.5) + 1:
				body.transform.origin = from.move_toward(to, i * 0.5) + Vector3.UP * 1.05
				for hit in space.intersect_shape(body, 1):
					return "%s stands on a pavement line at %s" % [hit.collider.name, body.transform.origin.snapped(Vector3.ONE * 0.1)]
	return ""


func test_every_lane_can_be_reached_and_none_ends() -> String:
	var roads: Object = main.city.get("roads")
	if not roads:
		return "there are no lanes"
	for start in roads.lanes:
		var seen := {start: true}
		var todo := [start]
		while todo:
			for n in todo.pop_back().next:
				if not seen.has(n):
					seen[n] = true
					todo.append(n)
		var through: bool = absf(start.at(1.0).z - 11.55) < 0.1 or absf(start.at(1.0).z - 21.15) < 0.1  # these two only go round and round
		if seen.size() < (12 if through else 60):
			return "from the lane at %s a car only gets to %d places" % [start.at(1.0), seen.size()]
	return "" if roads.lanes.size() == 36 else "%d lanes, wanted 36" % roads.lanes.size()


## What a driver is waiting for.
func _why_it_stands(d: Object, deep := true) -> String:
	var place := func(v: Vector3) -> Vector2i: return Vector2i(roundi(v.x), roundi(v.z))
	var text := "%s at %s goes to %s, something %.1f m ahead: %s" % [d.car.id, place.call(d.car.global_position), place.call(d.then.at(d.then.length)), d._free,
		"nothing" if not d.blocker else "%s at %s" % [d.blocker.name, place.call(d.blocker.global_position)]]
	text += ", pause %.1f back %.1f aside %.1f dodge %.1f lost %.1f angry %.1f v %.2f steering %.2f asleep %s" % [d._pause, d._back, d._aside, d._dodge, d.lost, d._angry, d.car.speed(), d.car.steering, d.car.sleeping]
	for who in d.traffic.roads.claims:
		if d.then.touches.has(d.traffic.roads.claims[who]):
			text += ", %s has the junction" % ("a ghost" if not is_instance_valid(who) else "itself" if who == d else "somebody at %s" % place.call(who.global_position) if who is Node3D else "%s at %s" % [who.car.id, place.call(who.car.global_position)])
	if deep:
		for who in d.traffic.roads.claims:
			if who is Driver and who != d and d.then.touches.has(d.traffic.roads.claims[who]) and who.standing > 5.0:
				text += "\n      which stands because: " + _why_it_stands(who, false)
	return text


## Lets the city live for a while. No car may touch anything, stand still for long, leave its lane or need rescuing.
func _city_life(seed_: int, seconds: float) -> String:
	var traffic: Object = main.city.get("traffic")
	if not traffic:
		return "there is no traffic"
	await _stand(Vector3(0, 0.17, -132), SEA)  # on the square, behind the tower
	traffic.start(seed_)
	var bumps := []
	var log := {}  # driver -> [last place, metres driven, seconds standing, longest stand, furthest off its lane]
	for d in traffic.drivers:
		var c: Car = d.car
		c.contact_monitor = true
		c.max_contacts_reported = 4
		c.body_entered.connect(func(what: Node) -> void: bumps.append("%s hit %s %s at %s" % [c.id, what.name, what.get("id"), c.global_position.snapped(Vector3.ONE * 0.1)]))
		log[d] = [c.global_position, 0.0, 0.0, 0.0, 0.0]
	for i in roundi(seconds * 6.0):
		await _wait(0.1)
		await _wait(0.0666)
		for d in log:
			var l: Array = log[d]
			var at: Vector3 = d.car.global_position
			l[1] += at.distance_to(l[0])
			l[2] = l[2] + 1.0 / 6.0 if at.distance_to(l[0]) < 0.03 else 0.0
			l[3] = maxf(l[3], l[2])
			if l[2] > 24.0 and l[2] < 24.2:
				print("NOTE  seed %d, %.0f s: %s" % [seed_, i / 6.0, _why_it_stands(d)])
			l[4] = maxf(l[4], Vector2(at.x, at.z).distance_to(Vector2(d.way.at(d.s).x, d.way.at(d.s).z)))
			l[0] = at
			for w in traffic.walkers:
				if d.car.gap(w.global_position) < 0.05:
					bumps.append("%s drove into somebody at %s" % [d.car.id, at])
		if bumps:
			break
	var slowest: float = log.values().map(func(l: Array) -> float: return l[1]).min() / seconds
	var longest: float = log.values().map(func(l: Array) -> float: return l[3]).max()
	var widest: float = log.values().map(func(l: Array) -> float: return l[4]).max()
	var mean: float = log.values().reduce(func(sum: float, l: Array) -> float: return sum + l[1], 0.0) / log.size() / seconds
	print("NOTE  seed %d: %d cars, mean %.1f m/s, slowest %.1f m/s, longest stand %.0f s, furthest off the lane %.2f m, %d rescues" % [seed_, log.size(), mean, slowest, longest, widest, traffic.rescues])
	var count := log.size()
	var rescues: int = traffic.rescues
	traffic.stop()
	return _first(["%s" % [bumps[0]] if bumps else "", _between(count, 30, 40, "number of cars"), _between(slowest, 1.5, 13, "average speed of the slowest car"),
		_between(longest, 0, 45, "longest stand"), _between(widest, 0, 0.9, "metres off the lane"), _between(rescues, 0, 0, "rescues")])


## A driver in the traffic, on the lane next to this place and heading this way.
func _someone(id: String, at: Vector3, heading: float) -> Object:
	var traffic: Object = main.city.traffic
	var c := _car(id)
	var lane: Object = traffic.roads.nearest(at, -Basis(Vector3.UP, heading).z)
	var s: float = lane.line.get_closest_offset(at)
	c.place(Transform3D(Basis(Vector3.UP, heading), lane.at(s) + Vector3.UP * 0.05))
	traffic._hire(c, lane, s)
	return traffic.drivers[-1]


func test_a_driver_stops_for_you_honks_and_goes_round() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	for place in [[Vector3(140, 0, 8.35), WEST, 11.0], [Vector3(104, 0, 18.05), EAST, 11.0], [Vector3(1.4, 0, -8), INLAND, 11.0], [Vector3(108, 0, 8.35), WEST, 18.0]]:  # with a lane beside it, with the median beside it, with oncoming traffic, in the middle of a junction
		var d := _someone("sedan", place[0], place[1])
		var ahead := -Basis(Vector3.UP, place[1]).z
		for w in d.way.next:  # straight on, if there is such a way
			if w.toward(w.length).dot(ahead) > 0.9:
				d.then = w
		await _stand(d.car.global_position + ahead * place[2], place[1])
		var you := player.global_position
		var closest := 99.0
		var honked := false
		for i in 40 * 60:
			await physics_frame
			closest = minf(closest, d.car.gap(you) - 0.27)
			honked = honked or (d.car.get("horn") and d.car.horn.playing)
			if (d.car.global_position - you).dot(ahead) > 6.0:
				break
		var past: bool = (d.car.global_position - you).dot(ahead) > 6.0
		var where: Vector3 = d.car.global_position
		traffic.stop()
		var why := _first([_between(closest, 0.15, 90, "metres between you and the car"), "" if honked else "nobody honked", "" if past else "the car never got past you, it is at %s" % where])
		if why:
			return "at %s: %s" % [place[0], why]
	return ""


func test_a_driver_goes_round_a_car_you_left_in_the_lane() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	_car("wagon").place(Transform3D(Basis(Vector3.UP, WEST + 0.2), Vector3(120, 0.05, 8.5)))
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	await _stand(Vector3(136, 0.17, 2), WEST)
	var hits := []
	d.car.crashed.connect(hits.append)
	for i in 40 * 60:
		await physics_frame
		if d.car.global_position.x < 113.0:
			break
	var where: Vector3 = d.car.global_position
	traffic.stop()
	return _first(["it ran into something" if hits else "", _between(where.x, 0, 113.1, "x of the car that wants to pass")])


## A driver comes from `from`, takes the way out that leads along `out`, and finds a car you left at `at`. Empty if they get past it.
func _past_a_car_you_left(from: Vector3, heading: float, out: Vector3, at: Vector3, turned: float) -> String:
	var traffic: Object = main.city.traffic
	await _stand(at + Vector3(0, 0.17, -5.8 if at.z > 0.0 else 4.4), SEA)  # on the pavement beside it, or the car goes home while you do not see it
	traffic.start(5, 0, 0)
	var left := _car("wagon")
	left.place(Transform3D(Basis(Vector3.UP, turned), at + Vector3.UP * 0.05))
	var d := _someone("sedan", from, heading)
	for w in d.way.next:
		if w.toward(w.length).dot(out) > 0.9:
			d.then = w
	var hits := []
	d.car.crashed.connect(func(force: float) -> void: hits.append(force))
	var ahead := -Basis(Vector3.UP, turned).z
	var past := false
	for i in 45 * 60:
		await physics_frame
		past = past or (d.car.global_position - at).dot(ahead) > 6.0
		if past:
			break
	var why := _why_it_stands(d)
	traffic.stop()
	if left.global_position.distance_to(at) > 1.0:
		return "the car you left is gone"
	return "it ran into something" if hits else "" if past else "after 45 s it is still behind the car: " + why


func test_a_car_left_behind_a_junction_does_not_block_it() -> String:
	return _first([await _past_a_car_you_left(Vector3(40, 0, 8.35), WEST, Vector3.LEFT, Vector3(-14.5, 0, 8.35), WEST),
		await _past_a_car_you_left(Vector3(-50, 0, -51.1), EAST, Vector3.RIGHT, Vector3(14.5, 0, -51.1), EAST)])


func test_a_car_left_before_a_stop_line_on_the_seafront_does_not_block_it() -> String:
	return _first([await _past_a_car_you_left(Vector3(60, 0, 8.35), WEST, Vector3.LEFT, Vector3(18, 0, 8.35), WEST),
		await _past_a_car_you_left(Vector3(40, 0, 18.05), EAST, Vector3.RIGHT, Vector3(72, 0, 18.05), EAST)])


func test_a_car_can_be_stolen_from_the_traffic() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	var c: Car = d.car
	var who: Node3D = d.get("rider")
	await _stand(Vector3(130, 0, 8.35), EAST)
	for i in 600:
		await physics_frame
		if d.standing > 0.5:
			break
	if not who:
		return "nobody sits at the wheel"
	var seat := who.global_position.distance_to(c.to_global(c.hip))
	await _stand(c.to_global(Vector3(-1.9, 0, 0)), WEST)
	await _tap(KEY_F)
	await _wait(3.0)
	var got: bool = player.car == c
	var out := who.global_position.distance_to(c.global_position)
	var claims: bool = traffic.roads.claims.has(d) or traffic.drivers.has(d)
	var v := await _hold([KEY_W], 2.0)
	traffic.stop()
	return _first(["" if got else "you are not in the car", _between(seat, 0, 0.7, "metres from the driver to the seat"), _between(out, 4, 40, "metres the driver ran in 3 s"),
		"the driver still drives the car" if claims else "", _between(v.length(), 4, 20, "speed after 2 s")])


func test_nobody_gets_up_through_the_roof() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	var c: Car = d.car
	var who: Node3D = d.rider
	await _stand(Vector3(130, 0, 8.35), EAST)
	for i in 600:
		await physics_frame
		if d.standing > 0.5:
			break
	await _stand(c.to_global(Vector3(-1.9, 0, 0)), WEST)
	await _tap(KEY_F)
	var robbed := await _head_in_the_roof(who, c, 1.0)
	await _wait(2.0)
	await _tap(KEY_F)
	var leaving := await _head_in_the_roof(player, c, 1.0)
	var on_foot: bool = not player.car
	traffic.stop()
	return _first(["" if on_foot else "you are still in the car", _between(robbed, -1, 0.05, "metres the driver's head is above the roof"), _between(leaving, -1, 0.05, "metres your head is above the roof")])


## How far somebody's head comes out of the roof within some seconds.
func _head_in_the_roof(who: Node3D, c: Car, seconds: float) -> float:
	var sk: Skeleton3D = who.find_children("*", "Skeleton3D", true, false)[0]
	var most := -1.0
	for i in int(seconds * 60.0):
		await physics_frame
		var head := c.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 Head")).origin)
		if absf(head.x) < c.half.x - 0.1:
			most = maxf(most, head.y - c.half.y * 2.0)
	return most


func test_a_lost_car_gets_back_on_the_road() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	await _stand(Vector3(0, 0.17, -132), SEA)
	for place in [Transform3D(Basis(Vector3.UP, -1.2), Vector3(120, 0.4, 2.4)), Transform3D(Basis(Vector3.UP, 0.4), Vector3(90, 0.4, -30))]:  # nose to the houses, the wrong way in a narrow street
		d.car.place(place)
		var ok := 0
		for i in 60 * 60:
			await physics_frame
			ok = ok + 1 if d.car.speed() > 2.0 and d.car.global_position.distance_to(d.way.at(d.s)) < 0.8 else 0
			if ok > 90:
				break
		if ok <= 90:
			var where: Vector3 = d.car.global_position
			traffic.stop()
			return "a minute after it was thrown to %s it is at %s, speed %.1f" % [place.origin, where, d.car.speed()]
	traffic.stop()
	return ""


func test_a_car_you_leave_goes_home_when_you_are_away() -> String:
	var home := _car("hero").global_position
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var c := await _drive("hero", Vector3(60, 0.05, 8.35), WEST)
	await _tap(KEY_F)
	await _wait(1.5)
	var there := c.global_position
	if player.car:
		return "you are still in the car"
	await _wait(4.0)
	var stayed := c.global_position.distance_to(there)
	await _stand(Vector3(0, 0.17, -132), SEA)
	await _wait(6.0)
	var left := c.global_position.distance_to(home)
	traffic.stop()
	return _first([_between(stayed, 0, 0.3, "metres it moved while you stood next to it"), _between(left, 0, 0.5, "metres from its parking place")])


func test_people_walk_round_the_blocks_and_cross_at_the_zebras() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(9)
	var walkers: Array = traffic.get("walkers") if traffic.get("walkers") else []
	var log := {}
	for w in walkers:
		log[w] = [w.global_position, 0.0]
	var crossed := {}
	for i in 60 * 5:
		await _wait(0.2)
		for w in log:
			var at: Vector3 = w.global_position
			log[w][1] += at.distance_to(log[w][0])
			log[w][0] = at
			var zebra: Object = traffic.roads.claims.get(w)
			if zebra:
				crossed[w] = true
			if at.y < 0.02 and not zebra:
				traffic.stop()
				return "somebody walks on the road at %s" % at
			for d in traffic.drivers:
				if d.car.gap(at) < 0.1:
					traffic.stop()
					return "%s drives into somebody at %s" % [d.car.id, at]
	var least: float = log.values().map(func(l: Array) -> float: return l[1]).min() if log else 0.0
	print("NOTE  %d walkers, the slowest got %.0f m far in a minute, %d of them crossed a street" % [log.size(), least, crossed.size()])
	var count := walkers.size()
	traffic.stop()
	return _first([_between(count, 20, 40, "number of walkers"), _between(least, 15, 110, "metres the slowest one walked"), _between(crossed.size(), 4, 40, "people who crossed a street")])


func test_turning_cars_do_not_brush_you() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	for c in main.city.cars:  # nobody else on the seafront
		if c.global_position.z > 4.0:
			c.place(Transform3D(Basis(), Vector3(-140 + main.city.cars.find(c) * 5, 0.2, 27)))
	var bad := []
	for trip in [[Vector3(-1.4, 0, -16), SEA, Vector3.LEFT], [Vector3(-1.4, 0, -16), SEA, Vector3.RIGHT], [Vector3(24, 0, 8.35), WEST, Vector3.FORWARD], [Vector3(-24, 0, 18.05), EAST, Vector3.FORWARD]]:
		var d := _someone("van", trip[0], trip[1])
		for w in d.way.next:
			if w.toward(w.length).dot(trip[2]) > 0.9:
				d.then = w
		var turn: Object = d.then
		var mid: float = turn.length * 0.6
		var out: Vector3 = turn.toward(mid).cross(Vector3.UP) * (1.0 if turn.toward(0).cross(turn.toward(turn.length)).y > 0.0 else -1.0)
		var spot: Vector3 = turn.at(mid) + out * 1.8  # beside the line, on the outside of the bend
		await _stand(spot, SEA)
		var least := 99.0
		var turned := false
		var past := false
		for i in 30 * 60:
			await physics_frame
			least = minf(least, d.car.gap(player.global_position))
			turned = turned or d.way == turn
			past = turned and d.way != turn and d.s > 3.0
			if past:
				break
		var moved := Vector2(player.global_position.x - spot.x, player.global_position.z - spot.z).length()
		if least < 0.4 or moved > 0.1 or not past:
			bad.append("from %s to %s: %.2f m from you, you were moved %.2f m, %s" % [trip[0], trip[2], least - 0.27, moved, "went on" if past else "still there: " + _why_it_stands(d)])
		traffic.drivers.erase(d)
		d.quit()
		d.rider.queue_free()
	traffic.stop()
	return "" if not bad else "; ".join(bad)


func test_there_is_time_to_walk_from_the_bumper_to_the_door() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	await _stand(Vector3(130, 0, 8.35), EAST)
	for i in 600:
		await physics_frame
		if d.standing > 1.0:
			break
	for spot: Vector3 in [Vector3(-1.6, 0, -4.4), Vector3(-1.6, 0, -0.4)]:  # past the headlight, along the side
		var to: Vector3 = d.car.to_global(spot)
		for i in 240:
			var way := to - player.global_position
			way.y = 0.0
			if way.length() < 0.3:
				break
			cam.yaw = atan2(-way.x, -way.z)
			_key(KEY_W, true)
			await physics_frame
	_key(KEY_W, false)
	await _tap(KEY_F)
	await _wait(2.0)
	var got: bool = player.car == d.car
	traffic.stop()
	return "" if got else "the car was gone, it is %.0f m away" % player.global_position.distance_to(d.car.global_position)


func test_nobody_waits_for_ever_when_you_stand_at_the_door() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	await _stand(Vector3(130, 0, 8.35), EAST)
	for i in 600:
		await physics_frame
		if d.standing > 1.0:
			break
	player.place(d.car.to_global(Vector3(-1.5, 0, -0.4)), EAST)
	var waited := 0.0
	while waited < 20.0 and d.car.gap(player.global_position) < 2.0:
		await physics_frame
		waited += 1.0 / 60.0
	traffic.stop()
	return _between(waited, 3.0, 12.0, "seconds the driver waits for somebody at the door")


func test_nobody_honks_at_people_on_a_zebra() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(1.4, 0, -30), INLAND)
	var zebra: Object = null
	for z in traffic.roads.zebras.values():
		if z.at(0).distance_to(Vector3(-4.3, 0.17, -44.2)) < 0.2:
			zebra = z
	var slow: Node3D = main.city.people.filter(func(p: Node3D) -> bool: return p._going)[0]
	var home := slow.position
	slow.set_physics_process(false)  # somebody stops in the middle to look at the phone
	slow.position = Vector3(1.4, 0, -44.2)
	traffic.roads.claims[slow] = zebra
	var honked := false
	for i in 9 * 60:
		await physics_frame
		honked = honked or d.car.horn.playing
	var at: float = d.car.global_position.z
	traffic.roads.release(slow)
	slow.position = home
	slow.set_physics_process(true)
	traffic.stop()
	return _first(["the driver honked" if honked else "", _between(at, -41, -36, "z of the car that waits at the line")])


func test_drivers_leave_room_at_speed() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(5, 0, 0)
	var first := _someone("sedan", Vector3(76, 0, 11.55), WEST)
	first.way.limit = 8.0  # somebody slow, with somebody fast behind
	var second := _someone("wagon", Vector3(81, 0, 11.55), WEST)
	var least := 99.0
	for i in 8 * 60:
		await physics_frame
		if i > 120 and first.car.speed() > 6.0:
			least = minf(least, second._free)
	first.way.limit = Roads.HURRY
	traffic.stop()
	return _between(least, 5.0, 20.0, "metres between two cars at 30 km/h")


func test_the_first_cars_do_not_drive_at_you() -> String:
	await _stand(Vector3(-3.2, 0, 8.9), WEST)  # where the game starts
	var traffic: Object = main.city.traffic
	traffic.start(5)
	for i in 8 * 60:
		await physics_frame
		for d in traffic.drivers:
			if d.car.gap(player.global_position) < (30.0 if d.car.horn.playing else 1.0):
				var what := "%s at %s bothers you after %.1f s" % [d.car.id, d.car.global_position, i / 60.0]
				traffic.stop()
				return what
	traffic.stop()
	return ""


func test_a_driver_goes_on_when_what_was_in_the_way_is_gone() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(130, 0.17, 4), SEA)
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	var w: Node3D = traffic._somebody(traffic.MEN)
	traffic.add_child(w)
	w.global_position = d.car.global_position + Vector3(-9, 0, 0)
	for i in 600:
		await physics_frame
		if d.blocker == w and d._tick % d.EVERY == 0:  # it has just looked, so it remembers for three more ticks
			break
	var seen: bool = d.blocker == w
	w.free()
	await _wait(3.0)
	var v: float = d.car.speed()
	traffic.stop()
	return _first(["" if seen else "the driver never saw anybody", _between(v, 2, 14, "speed once the road is free")])


func test_traffic_is_heard_near_you_only() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(-40, 0.17, 3), SEA)
	traffic.start(5)
	await _wait(4.0)
	var near := 0
	var wrong := ""
	for d in traffic.drivers:
		var far: float = d.car.global_position.distance_to(cam.global_position)
		if d.car.engine.playing:
			near += 1
			if far > 80.0:
				wrong = "an engine %.0f m away runs" % far
	traffic.stop()
	return _first([wrong, _between(near, 1, 5, "number of engines you hear")])


# ---------- hurt, dead, afraid ----------

## Somebody who stands here and belongs to the city. The traffic has to be started first, stop() takes them away again.
func _bystander(at: Vector3, heading := 0.0, id := "male_adult_12") -> Node3D:
	var traffic: Object = main.city.traffic
	var w: Node3D = traffic._somebody([id])
	w._clip = id[0] + "_idle_neutral_01"
	w.anim.play(w._clip)
	traffic._place(w, at, heading)
	traffic.walkers.append(w)
	return w


func test_somebody_hurt_too_much_falls_and_lies_still() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(66, 0.17, 27), WEST)
	traffic.start(5, 0, 0)
	for id in ["male_adult_12", "female_adult_15"]:
		var spot := Vector3(58, 0.17, 27)
		var w := _bystander(spot, EAST, id)
		await _wait(0.2)
		w.hurt(60, Vector3.ZERO, spot + Vector3.UP * 1.3)
		await _wait(0.5)
		var early: bool = w.dead
		w.hurt(60, Vector3(-45, 0, 0), spot + Vector3.UP * 1.3)
		var late: bool = w.dead
		await _wait(4.0)
		var hips: Vector3 = w.fall.middle()
		var head: float = w.fall.parts["Head"].global_position.y - spot.y
		await _wait(2.0)
		var why := _first(["dead at 40 health" if early else "", "" if late else "still alive at 0 health", _between(hips.y - spot.y, 0.03, 0.45, "height of the hips"), _between(head, 0.03, 0.75, "height of the head"),
			_between(Vector2(hips.x - spot.x, hips.z - spot.z).length(), 0.05, 2.5, "metres the body fell away"), _between(hips.distance_to(w.fall.middle()), 0, 0.03, "metres it still moved after four seconds")])
		if why:
			traffic.stop()
			return "%s: %s" % [id, why]
	traffic.stop()
	return ""


func test_the_dead_are_in_nobodys_way() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(5, 0, 8)
	var w: Node3D = traffic.walkers[0]
	var zebra: Object = traffic.roads.zebras.values()[0]
	traffic.roads.claim(w, zebra, true, 0.1)
	var had: bool = traffic.roads.claims.has(w)
	w.hurt(200)
	var why := _first(["" if had else "the test could not claim a zebra", "a dead man keeps a zebra closed" if traffic.roads.claims.has(w) else "", "still counted as a walker" if traffic.walkers.has(w) else "",
		"others still walk around him" if traffic.crowd().has(w) else "", "cars can still hit the standing shape" if w.collision_layer else "", "" if traffic.fallen.has(w) else "nobody will ever clear the body away"])
	traffic.stop()
	return why


func test_new_people_come_and_the_dead_go_while_you_look_away() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(9)
	for w in traffic.walkers.slice(0, 20):
		w.hurt(200)
	await _wait(0.1)
	var left: int = traffic.walkers.size()
	await _wait(25.0)
	var back: int = traffic.walkers.size()
	var bodies: int = traffic.fallen.size()
	for i in 14:  # and now more than fit, right in front of you
		_bystander(Vector3(-6.0 + i, 0.17, -128), SEA).hurt(200)
	await _wait(1.0)
	var many: int = traffic.fallen.size()
	traffic.stop()
	return _first([_between(left, 16, 18, "walkers left"), _between(back, 36, 36, "walkers half a minute later"), _between(bodies, 0, 3, "bodies still lying about unseen"), _between(many, 8, 10, "bodies in view"),
		_between(traffic.fallen.size(), 0, 0, "bodies after the city was emptied")])


func test_a_driver_who_dies_getting_out_stays_down() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	var c: Car = d.car
	var who: Node3D = d.rider
	await _stand(Vector3(130, 0, 8.35), EAST)
	for i in 600:
		await physics_frame
		if d.standing > 0.5:
			break
	await _stand(c.to_global(Vector3(-1.9, 0, 0)), WEST)
	await _tap(KEY_F)
	await _wait(0.45)
	who.hurt(200)
	await _wait(4.0)
	var got: bool = player.car == c
	var why := _first(["" if got else "you did not get the car", "" if who.dead else "he came back to life", "he got up and walked on" if traffic.walkers.has(who) else "", "" if who.fall else "he is not lying down",
		_between(who.fall.middle().y if who.fall else 9.0, 0.0, 0.7, "height of his hips")])
	traffic.stop()
	return why


func test_a_dead_driver_lets_the_car_stand_and_falls_out_when_you_take_it() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	var c: Car = d.car
	var who: Node3D = d.rider
	await _stand(Vector3(118, 0.17, 3), EAST)
	await _wait(1.5)
	who.hurt(200)
	var drives: bool = traffic.drivers.has(d) or c.driver != null
	await _wait(6.0)
	var v := c.linear_velocity.length()
	var inside: bool = who.get_parent() == c
	await _stand(c.to_global(Vector3(-1.9, 0, 0)), c.rotation.y - PI / 2)
	await _tap(KEY_F)
	await _wait(4.0)
	var got: bool = player.car == c
	var gone: bool = who.get_parent() != c and who.fall != null and c.gap(who.fall.middle()) > 0.0
	traffic.stop()
	return _first(["a dead man drives on" if drives else "", _between(v, 0, 0.2, "speed of the car 6 s later"), "" if inside else "he left the car although nobody pulled him out", "" if got else "you could not take the car", "" if gone else "you sit on his lap"])


func test_somebody_knocked_down_gets_up_again() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(66, 0.17, 27), WEST)
	traffic.start(5, 0, 0)
	for id in ["male_adult_08", "female_adult_05"]:
		var w := _bystander(Vector3(58, 0.17, 27), EAST, id)
		await _wait(0.2)
		w.topple(Vector3(-4, 1.5, 0))
		await _wait(1.2)
		var low: float = w.fall.middle().y if w.fall else 9.0
		var sk: Skeleton3D = w.sk
		var hips := []
		var watch := func() -> void: hips.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 Pelvis")))
		sk.skeleton_updated.connect(watch)
		await _wait(5.0)
		sk.skeleton_updated.disconnect(watch)
		var jump := 0.0
		var spin := 0.0
		for i in range(1, hips.size()):
			jump = maxf(jump, hips[i].origin.distance_to(hips[i - 1].origin))
			spin = maxf(spin, hips[i].basis.get_rotation_quaternion().angle_to(hips[i - 1].basis.get_rotation_quaternion()))
		var head: float = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 Head"))).origin.y - 0.17
		var why := _first([_between(low, 0, 0.9, "height of the hips while down"), "still lying" if w.fall else "", _between(jump, 0, 0.12, "biggest jump of the hips from one frame to the next"), _between(spin, 0, 0.5, "biggest turn of the hips from one frame to the next"), _between(head, 1.35, 1.8, "height of the head afterwards"), "" if w.collision_layer else "you can walk through them now", _between(w.global_position.y, 0.1, 0.25, "height of the feet")])
		if why:
			traffic.stop()
			return "%s: %s" % [id, why]
	traffic.stop()
	return ""


func test_a_fast_car_runs_over_somebody_slow() -> String:
	main.city.traffic.start(5, 0, 0)
	var c := await _drive("hero", Vector3(60, 0.05, 9), EAST)
	var w := _bystander(Vector3(85, 0, 9), WEST)
	w.wits = 5.0
	_key(KEY_W, true)
	for i in 300:
		await physics_frame
		if w.dead:
			break
	var v: float = c.speed()
	_key(KEY_W, false)
	await _wait(3.0)
	var dead: bool = w.dead
	var flew: float = w.fall.middle().distance_to(Vector3(85, 0.2, 9)) if w.fall else 0.0
	main.city.traffic.stop()
	return _first(["" if dead else "unhurt", _between(v, 10, 30, "speed of the car after the hit"), _between(flew, 3, 45, "metres the body flew")])


func test_a_slow_car_only_pushes_people_aside() -> String:
	main.city.traffic.start(5, 0, 0)
	var c := await _drive("van", Vector3(60, 0.05, 9), EAST)
	var w := _bystander(Vector3(68, 0, 9), WEST)
	w.wits = 5.0
	for i in 420:
		_key(KEY_W, c.speed() < 2.6)
		await physics_frame
	_key(KEY_W, false)
	var passed: bool = c.global_position.x > 70.0
	var health: float = w.health
	var gap: float = c.gap(w.global_position)
	main.city.traffic.stop()
	return _first(["" if passed else "the van never got there, it is at %.1f" % c.global_position.x, _between(health, 60, 100, "health"), _between(gap, 0.1, 30, "metres between the van and them")])


func test_people_run_from_a_shot() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(9)
	await _wait(2.0)
	var at: Vector3 = traffic.walkers[3].global_position + Vector3(3, 0, 0)
	var far := func(w: Node3D) -> float: return w.global_position.distance_to(at)
	var near: Array = traffic.walkers.filter(func(w: Node3D) -> bool: return far.call(w) < 30.0)
	var calm: Array = traffic.walkers.filter(func(w: Node3D) -> bool: return far.call(w) > 90.0)
	var before := near.map(far)
	var there := calm.map(func(w: Node3D) -> Vector3: return w.global_position)
	traffic.alarm(at)
	var road := ""
	for i in 50:
		await _wait(0.1)
		for w: Variant in near:
			if is_instance_valid(w) and w.global_position.y < 0.02 and not traffic.roads.claims.get(w):
				road = "somebody ran onto the road at %s" % w.global_position
	var away := 0
	for i in near.size():
		away += int(not is_instance_valid(near[i]) or far.call(near[i]) > before[i] + 5.0)  # who got out of sight may be gone
	var hurried := 0.0
	for i in calm.size():
		if is_instance_valid(calm[i]):
			hurried = maxf(hurried, calm[i].global_position.distance_to(there[i]) / 5.0)
	var count := near.size()
	traffic.stop()
	return _first([_between(count, 2, 36, "people near the shot"), _between(float(away) / maxi(count, 1), 0.7, 1.0, "share of them that ran away"), _between(hurried, 0, 2.3, "speed of somebody too far away to hear it"), road])


# ---------- guns ----------

const CHEST := Vector3(0, 1.25, 0)


func test_aiming_raises_the_gun_with_both_hands_on_it() -> String:
	var sk: Skeleton3D = player.sk
	var hands := {}
	var watch := func() -> void:
		for side in ["R", "L"]:
			hands[side] = player.to_local(sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Bip01 %s Hand" % side)).origin)
	await _stand(Vector3(70, 0.17, 27), SEA)
	sk.skeleton_updated.connect(watch)
	var why := ""
	for g in [[KEY_2, "pistol", 0.16], [KEY_3, "smg", 0.36], [KEY_4, "shotgun", 0.36]]:
		var spot := Vector3(50, 3.0, 24)
		await _aim(g[0], spot)
		await _wait(0.4)
		var gun: Node3D = player.gun
		if not gun or gun.kind != g[1]:
			why = "key for the %s gives you %s" % [g[1], gun.kind if gun else "nothing"]
			break
		var off := rad_to_deg((-gun.global_basis.z).angle_to(spot - gun.global_position))
		var grip: Vector3 = player.to_local(gun.global_position)
		why = _first([_between(off, 0, 3, g[1] + ": degrees the barrel points past the target"), _between(hands.R.distance_to(grip), 0, 0.11, g[1] + ": metres from the right hand to the grip"),
			_between(hands.L.distance_to(grip), 0, g[2], g[1] + ": metres from the left hand to the grip"), _between(grip.y, 1.3, 1.75, g[1] + ": height of the gun"),
			_between(cam.fov, 30, 50, "field of view while aiming")])
		_button(MOUSE_BUTTON_RIGHT, false)
		if why:
			break
	if not why:
		await _wait(0.8)
		why = _between(player.to_local(player.gun.global_position).y, 0.7, 1.3, "height of the lowered gun")
	sk.skeleton_updated.disconnect(watch)
	return why


func test_a_shot_hits_what_is_in_the_middle_of_the_picture() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), WEST)
	var w := _bystander(Vector3(57, 0.17, 26), EAST)
	var beside := _bystander(Vector3(57, 0.17, 27.4), EAST)
	await _aim(KEY_2, w.global_position + CHEST)
	var full: int = player.gun.rounds
	await _click()
	await _wait(0.3)
	var why := _first([_between(w.health, 40, 80, "health after one pistol shot in the chest"), _between(beside.health, 100, 100, "health of the one next to them"), _between(full - player.gun.rounds, 1, 1, "rounds used")])
	traffic.stop()
	return why


func test_somebody_who_is_hit_flinches() -> String:
	main.city.traffic.start(5, 0, 0)
	await _stand(Vector3(66, 0.17, 27), WEST)
	var w := _bystander(Vector3(58, 0.17, 27), EAST)
	await _wait(0.2)
	w.set_physics_process(false)
	var necks: Array[Vector3] = []
	w.sk.skeleton_updated.connect(func() -> void: necks.append(w.sk.global_basis * w.sk.get_bone_global_pose(w.sk.find_bone("Bip01 Neck")).basis.x))
	await _wait(0.2)
	var calm := necks[-1]
	necks.clear()
	w.hurt(20, Vector3(-40, 0, 0), w.global_position + CHEST)
	await _wait(0.8)
	var bent: Array = necks.map(func(n: Vector3) -> float: return rad_to_deg(n.angle_to(calm)))
	main.city.traffic.stop()
	return _first([_between(bent.max(), 8, 45, "degrees the body bends"), _between(bent[-1], 0, 6, "degrees it stays bent")])


func test_a_pistol_shot_in_the_head_kills() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), WEST)
	var w := _bystander(Vector3(60, 0.17, 26), EAST)
	await _aim(KEY_2, w.global_position + Vector3(0, 1.66, 0))
	await _click()
	await _wait(0.3)
	var dead: bool = w.dead
	traffic.stop()
	return "" if dead else "health is %.0f" % w.health


func test_walls_stop_bullets() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	await _stand(Vector3(-20, 0.17, 3.2), INLAND)  # in front of a house, and somebody right behind its wall
	var w := _bystander(Vector3(-20, 0.17, -4), SEA)
	w.set_physics_process(false)
	await _aim(KEY_3, w.global_position + CHEST)
	await _click(1.0)
	var fired: int = 30 - player.gun.rounds
	var health: float = w.health
	traffic.stop()
	return _first([_between(fired, 5, 20, "shots fired"), _between(health, 100, 100, "health of somebody behind a wall")])


func test_a_held_trigger_fires_once_or_goes_on() -> String:
	main.city.traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), SEA)
	var used := []
	for k in [KEY_2, KEY_3, KEY_4]:
		await _aim(k, Vector3(70, 1.5, 200))
		var before: int = player.gun.rounds
		await _click(1.0)
		used.append(before - player.gun.rounds)
	main.city.traffic.stop()
	return _first([_between(used[0], 1, 1, "pistol shots in a second"), _between(used[1], 9, 15, "submachine gun shots in a second"), _between(used[2], 1, 2, "shotgun shots in a second")])


func test_an_empty_gun_is_reloaded() -> String:
	main.city.traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), SEA)
	await _aim(KEY_3, Vector3(70, 1.5, 200))
	await _click(3.6)  # longer than one magazine lasts
	var empty: int = player.gun.rounds
	await _wait(3.0)
	var full: int = player.gun.rounds
	await _click(0.5)
	var some: int = player.gun.rounds
	await _tap(KEY_R)
	await _click(0.3)
	var busy: int = player.gun.rounds
	await _wait(3.0)
	main.city.traffic.stop()
	return _first([_between(empty, 0, 0, "rounds left after 3.6 s"), _between(full, 30, 30, "rounds a while later"), _between(some, 20, 28, "rounds after another half second"),
		_between(some - busy, 0, 0, "shots fired while reloading"), _between(player.gun.rounds, 30, 30, "rounds after pressing R")])


func test_a_shotgun_is_deadly_close_up_only() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), WEST)
	var near := _bystander(Vector3(65.5, 0.17, 26), EAST)
	await _aim(KEY_4, near.global_position + CHEST)
	await _click()
	await _wait(0.3)
	var dead: bool = near.dead
	var far := _bystander(Vector3(35, 0.17, 25), EAST)
	await _wait(1.0)
	await _look(far.global_position + CHEST)
	await _click()
	await _wait(0.3)
	var health: float = far.health
	traffic.stop()
	return _first(["" if dead else "somebody 5 m away survives with %.0f" % near.health, _between(health, 30, 100, "health of somebody 35 m away")])


func test_a_click_without_aiming_raises_the_gun_and_shoots() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), WEST)
	var w := _bystander(Vector3(62, 0.17, 27), EAST)
	await _tap(KEY_2)
	await _wait(0.5)
	await _look(w.global_position + CHEST)
	await _click()
	await _wait(0.4)
	var hurt: bool = w.health < 100.0
	traffic.stop()
	return "" if hurt else "nothing happened"


func test_the_click_that_ends_a_pause_does_not_shoot() -> String:
	await _stand(Vector3(70, 0.17, 27), SEA)
	await _tap(KEY_2)
	await _wait(0.5)
	var before: int = player.gun.rounds
	main.hud.pause(true)
	await process_frame
	_button(MOUSE_BUTTON_LEFT, true)
	for i in 20:
		await physics_frame
	var going := not paused
	_button(MOUSE_BUTTON_LEFT, false)
	main.hud.pause(false)
	await _wait(0.2)
	return _first(["" if going else "still paused", _between(before - player.gun.rounds, 0, 0, "shots fired")])


func test_no_gun_in_your_hands_when_you_put_it_away_or_drive() -> String:
	await _drive("hero", Vector3(60, 0.05, 9), EAST)
	await _tap(KEY_F)
	await _wait(1.6)
	await _tap(KEY_3)
	await _wait(0.3)
	var out: bool = player.gun != null and player.gun.visible
	await _tap(KEY_1)
	await _wait(0.3)
	var away: bool = player.gun == null
	await _tap(KEY_3)
	await _wait(0.2)
	await _tap(KEY_F)
	await _wait(2.5)
	var driving: bool = player.car != null and not (player.gun and player.gun.visible)
	return _first(["" if out else "no gun in your hands", "" if away else "you still hold it", "" if driving else "you hold a gun at the wheel"])


func test_the_mouse_wheel_changes_guns() -> String:
	await _stand(Vector3(66, 0.17, 27), WEST)
	var seen := []
	for b in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_UP]:
		_button(b, true)
		_button(b, false)
		await _wait(0.1)
		seen.append(player.gun.kind if player.gun else "none")
	return "" if seen == ["pistol", "smg", "pistol", "none", "shotgun"] else str(seen)


func test_a_driver_can_be_shot_through_the_window() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	var d := _someone("sedan", Vector3(140, 0, 8.35), WEST)
	var c: Car = d.car
	var who: Node3D = d.rider
	traffic.set_physics_process(false)  # it waits
	await _stand(c.to_global(Vector3(-6, 0, -1.5)), 0.0)
	await _aim(KEY_2, who.sk.global_transform * who.sk.get_bone_global_pose(who.sk.find_bone("Bip01 Head")).origin)
	await _click()
	await _wait(0.3)
	var dead: bool = who.dead
	await _look(c.to_global(Vector3(0, 0.6, 1.4)))
	await _click()
	await _wait(0.2)
	traffic.set_physics_process(true)
	var why := _first(["" if dead else "the driver is unhurt, health %.0f" % who.health, "a dead man still drives" if c.driver else ""])
	traffic.stop()
	return why


func test_shots_scare_people_and_push_bodies() -> String:
	var traffic: Object = main.city.traffic
	traffic.start(5, 0, 0)
	await _stand(Vector3(67.5, 0.17, 27), WEST)
	var w := _bystander(Vector3(64, 0.17, 27), EAST)
	var other := _bystander(Vector3(52, 0.17, 26), EAST)
	w.hurt(200)
	await _wait(3.0)
	var lay: Vector3 = w.fall.middle()
	await _aim(KEY_4, lay)
	await _click()
	await _wait(1.0)
	var moved := lay.distance_to(w.fall.middle())
	await _wait(3.0)
	var ran := other.global_position.distance_to(Vector3(52, 0.17, 26))
	traffic.stop()
	return _first([_between(moved, 0.05, 3.0, "metres the shot pushed the body"), _between(ran, 5, 40, "metres somebody ran from the shot")])


func test_a_body_lands_with_a_thud() -> String:
	main.city.traffic.start(5, 0, 0)
	await _stand(Vector3(70, 0.17, 27), WEST)
	var w := _bystander(Vector3(64, 0.17, 27), EAST)
	w.topple(Vector3(-3, 1, 0))
	var early: bool = main.effects._sounds["thud"].playing
	var heard := false
	for i in 120:
		await physics_frame
		heard = heard or main.effects._sounds["thud"].playing
	main.city.traffic.stop()
	return "the thud came before the fall" if early else "" if heard else "nothing was heard"


func test_everything_is_written_in_english() -> String:
	var words: Array = main.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	var foreign := words.filter(func(w: String) -> bool: return range(w.length()).any(func(i: int) -> bool: return w.unicode_at(i) > 0x24f))
	return _first(["" if "SEA CAFÉ" in words else "the test does not see the shop signs", "not English: %s" % [foreign] if foreign else ""])


## Nothing in the game may talk to the internet, start other programs, or run code that comes from outside.
func test_the_game_has_no_door_to_the_outside() -> String:
	var found := []
	for dir in ["res://", "res://cars", "res://people", "res://world"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd") and f != "test_play.gd":
				var code := FileAccess.get_file_as_string(dir.path_join(f))
				for word in ["HTTP", "TCP", "UDP", "WebSocket", "ENet", "Multiplayer", "StreamPeer", "OS.execute", "create_process", "shell_open", "Expression", "bytes_to_var", "str_to_var", "load_resource_pack", "user://"]:
					if word in code:
						found.append("%s in %s" % [word, f])
	return "" if found.is_empty() else str(found)


# ---------- cars that break ----------

func test_a_shot_up_car_smokes_burns_and_explodes() -> String:
	var fires: Dictionary = main.effects.blazes
	main.city.traffic.start(5, 0, 0)
	await _stand(Vector3(66, 0.17, 27), WEST)
	var c := _car("sedan")
	c.place(Transform3D(Basis(Vector3.UP, WEST), Vector3(40, 0.2, 27)))
	var other := _car("van")
	other.place(Transform3D(Basis(Vector3.UP, WEST), Vector3(46, 0.2, 27)))
	var near := _bystander(Vector3(40, 0.17, 24), SEA)
	near.traffic = null  # or they run in time
	await _wait(0.5)
	c.hurt(40)
	await _wait(0.5)
	var early := fires.has(c)
	c.hurt(30)
	await _wait(0.5)
	var smoke: bool = fires.has(c) and fires[c].smoke.emitting and not fires[c].flames.emitting
	c.hurt(40)
	await _wait(2.0)
	var flames: bool = fires.has(c) and fires[c].flames.emitting
	var soon: bool = c.wreck
	var ground := c.global_position.y
	var t := 2.0
	while not c.wreck and t < 12.0:
		await _wait(0.1)
		t += 0.1
	var loud := _loud(main.effects.boom)
	var top := 0.0
	for i in 60:
		await physics_frame
		top = maxf(top, c.global_position.y - ground)
	var why := _first(["it smokes after a few hits" if early else "", "" if smoke else "no smoke, or flames too early", "" if flames else "no flames", "it explodes at once" if soon else "", _between(t, 3.5, 8.0, "seconds until it explodes"),
		_between(loud, -5, 20, "dB of the explosion"), _between(top, 0.3, 3.0, "metres the car jumps"), "" if near.dead else "somebody beside it survives", _between(other.health, 5, 80, "health of the car next to it"),
		_between(player.health, 100, 100, "your health 26 m away")])
	c.mend()
	main.city.traffic.stop()
	return _first([why, "" if not c.wreck and c.health == 100.0 and not fires.has(c) else "mending does not make it new"])


func test_nobody_gets_into_a_wreck() -> String:
	await _stand(Vector3(41.8, 0.17, 27), WEST)
	var c := _car("sedan")
	c.place(Transform3D(Basis(Vector3.UP, INLAND), Vector3(40, 0.2, 27)))
	await _wait(0.3)
	var before: bool = player.car_in_reach() == c
	c.explode()
	return _first(["" if before else "the test car is out of reach", "you can get into a wreck" if player.car_in_reach() else ""])


func test_crashes_damage_the_car_and_you() -> String:
	var c := await _drive("sedan", Vector3(-60, 0.05, 11.5), INLAND)
	c.place(Transform3D(Basis(), Vector3(-60, 0.05, 11.5)), Vector3(0, 0, -17))
	await _wait(1.5)
	var hard := [c.health, player.health]
	c.mend()
	player.health = 100.0
	c.place(Transform3D(Basis(), Vector3(-60, 0.2, 4.0)), Vector3(0, 0, -3))
	await _wait(1.0)
	return _first([_between(hard[0], 35, 80, "health of the car after a crash"), _between(hard[1], 60, 97, "your health after a crash"), _between(c.health, 98, 100, "health of the car after a bump"), _between(player.health, 100, 100, "your health after a bump")])


func test_a_driver_leaves_a_burning_car() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, 27), WEST)
	traffic.start(5, 8, 0)
	var d: Object = traffic.drivers[0]
	var c: Node3D = d.car
	var who: Node3D = d.rider
	c.hurt(110)
	await _wait(0.1)
	var out := who.global_position
	await _wait(2.9)
	var ran := who.global_position.distance_to(out)  # not from the car, that may still roll along beside them
	while not c.wreck:
		await _wait(0.1)
	await _wait(0.5)
	var why := _first(["the driver stays" if c.driver else "", _between(ran, 3.0, 30, "metres the driver ran"), "the driver dies" if who.dead else ""])
	traffic.stop()
	return why


## The pavement is on the other side of the car they got out of.
func test_a_driver_runs_around_the_burning_car() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(66, 0.17, 27), WEST)
	traffic.start(5, 0, 0)
	var c := _car("sedan")
	c.place(Transform3D(Basis(Vector3.UP, EAST), Vector3(44, 0.05, 18.05)))
	var lane: Object = traffic.roads.nearest(c.global_position, -c.global_basis.z)
	traffic._hire(c, lane, lane.line.get_closest_offset(c.global_position))
	var who: Node3D = traffic.drivers[-1].rider
	await _wait(0.1)
	c.hurt(110)
	await _wait(4.2)
	var why := _first([_between(who.global_position.distance_to(c.global_position), 4.0, 40, "metres between them and the fire"), _between(who.global_position.z, 23.0, 40, "z, the promenade starts at 24")])
	traffic.stop()
	return why


func test_wrecks_go_and_the_traffic_stays_the_same() -> String:
	var traffic: Object = main.city.traffic
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(9)
	var parked := _car("wagon")
	for c in [traffic.drivers[0].car, traffic.drivers[5].car, traffic.drivers[9].car, parked]:
		c.explode()
	var fewer: int = traffic.drivers.size()
	await _wait(30.0)
	var wrecks := get_nodes_in_group("cars").filter(func(c: Node3D) -> bool: return c.wreck and traffic.unseen(c.global_position)).size()
	var why := _first([_between(fewer, 27, 29, "drivers left"), _between(traffic.drivers.size(), 31, 32, "drivers half a minute later"), _between(wrecks, 0, 0, "wrecks still lying about unseen"), "the parked car stays a wreck" if parked.wreck else ""])
	traffic.stop()
	return why


# ---------- your own health ----------

func test_you_die_and_wake_up_at_the_hospital() -> String:
	await _stand(Vector3(40, 0.17, 27), WEST)
	player.money = 1000
	await _tap(KEY_2)
	player.hurt(100)
	var once: float = player.health
	await _wait(9.0)
	var healed: float = player.health
	player.hurt(200, Vector3(-60, 0, 0), player.global_position + CHEST)
	await _wait(1.6)
	var lies: bool = player.dead and player.fall != null
	var slow := Engine.time_scale
	var told: bool = main.hud.farewell.modulate.a > 0.3
	var far: float = cam.global_position.distance_to(player.fall.middle()) if player.fall else 99.0
	_key(KEY_W, true)
	await _wait(5.5)
	_key(KEY_W, false)
	await _wait(0.5)
	var why := _first([_between(once, 30, 50, "health after one blow"), _between(healed, 45, 50, "health after a rest"), "" if lies else "you do not fall", _between(slow, 0.1, 0.6, "speed of time while dying"),
		"" if told else "nothing on the screen says so", _between(far, 1, 6, "metres from the camera to the body"), "still dead" if player.dead or player.fall else "", _between(player.health, 100, 100, "health at the hospital"),
		_between(Engine.time_scale, 1, 1, "speed of time afterwards"), _between(player.global_position.distance_to(City.HOSPITAL), 0, 6, "metres from the hospital"), _between(player.money, 850, 950, "money left")])
	var at := player.global_position
	cam.yaw = SEA
	await _hold([KEY_W], 1.0)
	return _first([why, _between(player.global_position.distance_to(at), 0.8, 2.5, "metres walked afterwards"), "" if player.gun and player.gun.visible else "the gun is gone"])


func test_dying_while_getting_in_or_out() -> String:
	for when in ["in", "out", "driving"]:
		var c: Node3D = _car("sedan")
		if when == "in":
			c.place(Transform3D(Basis(Vector3.UP, WEST), Vector3(40, 0.05, 27)))
			await _stand(Vector3(40, 0.17, 29.3), WEST)
			await _tap(KEY_F)
			await _wait(0.35)
		else:
			await _drive("sedan", Vector3(40, 0.05, 27), WEST)
			if when == "out":
				await _tap(KEY_F)
				await _wait(0.2)
		player.hurt(400)
		var dead: bool = player.dead
		await _wait(6.5)
		var why := _first(["" if dead else "did not die", _between(player.global_position.distance_to(City.HOSPITAL), 0, 3, "metres from the hospital"), "" if player.get_parent() == main.city else "still inside the car",
			"the car thinks somebody drives it" if c.is_in_group("driven") else "", "still busy" if player.busy else "", _between(player.global_basis.y.y, 0.99, 1.01, "uprightness"), "health %.0f" % player.health if player.health < 100.0 else ""])
		if why:
			return "%s: %s" % [when, why]
		var at := player.global_position
		cam.yaw = SEA
		await _hold([KEY_W], 0.8)
		why = _between(player.global_position.distance_to(at), 0.5, 2.0, "metres walked afterwards")
		if why:
			return "%s: %s" % [when, why]
	return ""


func test_a_car_that_hits_you_hurts() -> String:
	await _stand(Vector3(40, 0.17, 27), WEST)
	await _tap(KEY_2)
	_car("sedan").place(Transform3D(Basis(Vector3.UP, WEST), Vector3(45, 0.2, 27)), Vector3(-12, 0, 0))
	await _wait(0.9)
	var down: bool = player.fall != null
	var hurt: float = player.health
	var hidden: bool = not player.gun.visible
	await _wait(6.0)
	var up: bool = player.fall == null
	var at := player.global_position
	cam.yaw = SEA
	await _hold([KEY_W], 0.8)
	return _first(["" if down else "you stay on your feet", _between(hurt, 30, 90, "health"), "" if hidden else "the gun floats in the air", "" if up else "still down", _between(player.global_position.distance_to(at), 0.5, 2.0, "metres walked afterwards"), "" if player.gun.visible else "the gun is gone"])


func test_the_dead_drop_money() -> String:
	main.city.traffic.start(5, 0, 0)
	await _stand(Vector3(66, 0.17, 27), WEST)
	var w := _bystander(Vector3(58, 0.17, 27), EAST)
	await _wait(0.2)
	w.hurt(200, Vector3(-40, 0, 0), w.global_position + CHEST)
	await _wait(3.0)
	var lying := get_nodes_in_group("cash")
	if lying.size() != 1:
		main.city.traffic.stop()
		return "%d bundles of money" % lying.size()
	var worth: int = lying[0].worth
	var high: float = lying[0].global_position.y - 0.17
	var had: int = player.money
	player.place(lying[0].global_position + Vector3(2.0, 0.1, 0), WEST)
	cam.yaw = WEST
	await _hold([KEY_W], 1.3)
	var got: int = player.money - had
	var left := get_nodes_in_group("cash").size()
	main.city.traffic.stop()
	return _first([_between(worth, 20, 200, "pounds on the ground"), _between(high, -0.01, 0.2, "height it lies at"), _between(got, worth, worth, "pounds picked up"), _between(left, 0, 0, "bundles left")])


func test_somebody_new_stands_where_somebody_died() -> String:
	var traffic: Object = main.city.traffic
	var all: int = main.city.people.size()
	await _stand(Vector3(0, 0.17, -132), SEA)
	traffic.start(9, 0, 6)
	var talker: Node3D = main.city.posts[0][5]
	var spot: Vector3 = main.city.posts[0][2]  # an earlier test may have chased them away from it
	talker.hurt(200)
	var fewer: int = main.city.people.size()
	await _wait(8.0)  # one place after the other
	var there: Array = main.city.people.filter(func(p: Node3D) -> bool: return p.global_position.distance_to(spot) < 0.5 and not p.dead)
	var now: int = main.city.people.size()
	traffic.stop()
	return _first([_between(fewer, all - 1, all - 1, "people left"), _between(there.size(), 1, 1, "people at the empty place"), _between(now, all, all, "people in the end")])


func test_the_screen_shows_rounds_money_and_where_you_aim() -> String:
	await _stand(Vector3(66, 0.17, 27), WEST)
	player.money = 1234
	await _wait(0.1)
	var bare: String = main.hud.rounds.text
	await _aim(KEY_2, Vector3(20, 4, 27))
	var full: String = main.hud.rounds.text
	await _click()
	await _wait(0.2)
	return _first(["rounds without a gun: " + bare if bare else "", "" if "12" in full else "full magazine: " + full, "" if "11" in main.hud.rounds.text else "after a shot: " + main.hud.rounds.text, "" if "1,234" in main.hud.cash.text else "money: " + main.hud.cash.text])


# ---------- how it looks ----------

## Everything that is drawn under this node, with each of its materials.
func _surfaces(root: Node) -> Array:
	var out := []
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh if g is MultiMeshInstance3D else null
		for i in mesh.get_surface_count() if mesh else 0:
			var m: Material = g.material_override
			if not m and g is MeshInstance3D:
				m = g.get_active_material(i)
			out.append([g, m if m else mesh.surface_get_material(i)])
	return out


func _uses(m: Material, file: String) -> bool:
	return m is ShaderMaterial and m.shader.resource_path.get_file() == file + ".gdshader"


## A puddle shows what stands above it, also when that is outside the picture.
func test_puddles_mirror_the_street() -> String:
	await _stand(Vector3(1.6, 0.17, 9.9), WEST)
	cam.pitch = -0.3
	await _wait(0.3)
	var glass: Camera3D = main.mirror.cam
	var off := 0.0
	for p: Vector3 in [Vector3(-14, 6, 7), Vector3(-30, 2, 12), Vector3(-9, 0.5, 4)]:
		var real: Vector2 = cam.unproject_position(p * Vector3(1, -1, 1)) / Vector2(cam.get_viewport().get_visible_rect().size)
		var seen: Vector2 = glass.unproject_position(p) / Vector2(main.mirror.size)
		off = maxf(off, real.distance_to(Vector2(seen.x, 1.0 - seen.y)))
	var in_it := 0
	var ground := 0
	for s in _surfaces(main.city):
		if s[0].layers & Mirror.LAYER:
			in_it += 1
			ground += int(_uses(s[1], "road") or _uses(s[1], "sea"))
	var all_in := func(root: Node) -> bool: return root.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.layers & Mirror.LAYER != 0)
	return _first([_between(off, 0.0, 0.01, "how far the reflection is off, in pictures"), _between(in_it, 100, 1e5, "things in the mirror"), _between(ground, 0, 0, "roads in their own mirror"),
		"" if all_in.call(player) else "you have no reflection", "" if all_in.call(_car("sedan")) else "cars have no reflection", "" if glass.cull_mask == Mirror.LAYER else "the mirror shows too much"])


func test_motion_blur_does_not_depend_on_the_frame_rate() -> String:
	var fast := MotionBlur.share(1.0 / 60.0) / 60.0  # what one frame moves is proportional to its length
	var slow := MotionBlur.share(1.0 / 30.0) / 30.0
	var on: bool = main.daylight.blur.enabled and main.daylight.blur.needs_motion_vectors
	return _first(["" if on else "it is off", _between(fast / slow, 0.99, 1.01, "blur at 60 frames compared with 30"), _between(MotionBlur.share(1.0 / 60.0), 0.2, 1.0, "part of a frame the shutter is open"),
		_between(MotionBlur.share(0.0001), 0.0, 1.0, "part of a very short frame")])


func test_light_shines_through_skin_but_not_through_clothes() -> String:
	for p in [player] + main.city.people:
		var body: Array = _surfaces(p).filter(func(s: Array) -> bool: return _uses(s[1], "person"))
		if body.size() < 2:
			return "%s has no skin" % p.name
		for s in body:
			var tone: Vector3 = s[1].get_shader_parameter("skin")
			if tone.length() < 0.02 or tone.x <= tone.z:
				return "skin colour %s" % tone
	return ""


func test_no_large_surface_is_plain() -> String:
	var plain := {}
	for s in _surfaces(main.city.get_node("Ground")) + _surfaces(main.city.get_node("SeaWall")) + main.city.find_children("Ground", "MeshInstance3D", false, false).map(func(m: MeshInstance3D) -> Array: return [m, m.mesh.surface_get_material(0)]):
		var m: Material = s[1]
		if not (_uses(m, "road") or _uses(m, "paving") or (m is ORMMaterial3D and m.normal_texture and m.orm_texture)):
			plain[m] = true
	var g: MeshInstance3D = main.city.get_node("Ground")
	var paved := range(g.mesh.get_surface_count()).filter(func(i: int) -> bool: return _uses(g.mesh.surface_get_material(i), "paving")).size()
	return _first(["%d surfaces without photo, bumps and shine" % plain.size() if plain else "", _between(paved, 3, 20, "kinds of pavement with stains")])


func test_the_sky_has_air_and_clouds_that_drift() -> String:
	var sky: ShaderMaterial = main.daylight.sky_mat
	var was: Vector2 = main.daylight.drift
	await _wait(1.0)
	var moved: float = main.daylight.drift.distance_to(was)
	var noon: Vector3 = sky.get_shader_parameter("sun_dir")
	main.set_hour(17.0)
	var early: Vector3 = sky.get_shader_parameter("sun_dir")
	main.set_hour(18.2)
	return _first(["" if sky.get_shader_parameter("puffs") is Texture3D else "no clouds", _between(moved, 0.0001, 1.0, "drift of the clouds in a second"), _between(early.y - noon.y, 0.05, 0.5, "how much higher the sun is at 17:00")])


func test_colours_are_graded_by_the_hour() -> String:
	var look := func(h: float) -> Array:
		main.set_hour(h)
		var g: Gradient = main.daylight.env.adjustment_color_correction.gradient
		return [g.sample(0.0), g.sample(0.25), g.sample(0.8), g.sample(1.0)]
	var night: Array = look.call(21.0)
	var day: Array = look.call(18.2)
	return _first([_between(maxf(day[0].get_luminance(), night[0].get_luminance()), 0.0, 0.03, "black"), _between(minf(day[3].get_luminance(), night[3].get_luminance()), 0.95, 1.0, "white"),
		_between(night[1].b - night[1].r, 0.02, 0.2, "blue in the shadows at night"), _between(day[2].r - day[2].b, 0.01, 0.15, "warmth of the light by day"),
		"" if day[1].b - day[1].r < night[1].b - night[1].r else "day and night look the same"])


func test_plants_climb_the_houses_and_each_is_different() -> String:
	var sizes := {}
	for v: MeshInstance3D in main.city.vines:
		var box := v.get_aabb()
		sizes[box.size.snappedf(0.001)] = true
		if box.size.y < 2.0 or box.size.z > 1.2 or v.global_position.y > 0.3:
			return "a plant of %s at %s" % [box.size, v.global_position]
	return _first([_between(main.city.vines.size(), 8, 40, "plants"), _between(sizes.size(), main.city.vines.size(), main.city.vines.size(), "different ones")])


func test_dust_hangs_in_the_air_where_you_are() -> String:
	await _stand(Vector3(66, 0.17, 27), WEST)
	var here: float = main.effects.air.global_position.distance_to(cam.global_position)
	var at_sea: bool = main.effects.spray.emitting
	var along: float = absf(main.effects.spray.global_position.x - cam.global_position.x)
	await _stand(Vector3(-60, 0.17, -52), WEST)
	return _first(["" if main.effects.air.emitting else "no dust", _between(maxf(here, main.effects.air.global_position.distance_to(cam.global_position)), 0.0, 6.0, "metres from you to the dust"),
		"" if at_sea else "no spray at the sea wall", "" if not main.effects.spray.emitting else "spray behind the houses", _between(along, 0.0, 6.0, "metres along the shore from you to the spray")])


func test_tyres_smoke_in_a_handbrake_turn_only() -> String:
	await _drive("hero", Vector3(150, 0.05, 9), WEST)
	var puffs := func() -> int: return main.effects._bursts.rubber[1]
	await _hold([KEY_W], 1.6)
	await _wait(0.5)
	var before: int = puffs.call()  # pulling away may spin the wheels
	await _wait(0.4)
	var rolling: int = puffs.call()
	await _hold([KEY_SPACE, KEY_A], 0.7)
	return _first([_between(rolling, before, before, "puffs while rolling straight"), "" if puffs.call() != rolling else "no smoke"])


func test_city_life_first() -> String:
	return await _city_life(1, 150)


func test_city_life_second() -> String:
	return await _city_life(2, 150)


func test_city_life_third() -> String:
	return await _city_life(3, 150)


func test_city_life_fourth() -> String:
	return await _city_life(4, 150)
