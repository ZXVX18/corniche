extends SceneTree
## Films the scenes of the trailer, one per start: Godot ... --script tools/trailer/film.gd --write-movie x.avi --fixed-fps 30 -- <scene>
## Prints "CUT from to" in seconds for the part worth keeping. See trailer.py, which runs all of this and puts it together.

var m: Node
var p: Player
var t: Traffic
var cam := Camera3D.new()
var _from := 0.0


func _initialize() -> void:
	seed(4)
	set_meta("quiet", true)
	change_scene_to_file("res://main.tscn")
	_run.call_deferred()


func _run() -> void:
	while not current_scene or not current_scene.is_node_ready():
		await process_frame
	m = current_scene
	p = m.player
	t = m.city.traffic
	process_frame.connect(func() -> void:
		if m.hud._pause.visible:
			m.hud.pause(false)
		paused = false
		if not DisplayServer.window_can_draw():
			RenderingServer.force_draw(false, root.get_process_delta_time()))
	root.add_child(cam)
	m.fit_resolution(Vector2i(640, 360))  # no need to hurry here: full resolution
	m.mirror.share = 0.8
	m.mirror.mesh_lod_threshold = 1.0
	RenderingServer.frame_pre_draw.connect(func() -> void: m.daylight.blur.dt = 1.0 / 60.0)  # the shutter of a film camera at 30 frames a second
	root.content_scale_factor = 1.6  # most people will watch this on a phone
	m.hud._show = 0.0
	m.hud._armed = true
	await frames(66)  # until the curtain is gone
	await call(OS.get_cmdline_user_args()[0])
	print("CUT %.3f %.3f" % [_from, now()])
	m.leave()


func now() -> float:
	return Engine.get_process_frames() / 30.0


func action() -> void:
	_from = now()


func frames(n: int) -> void:
	for i in n:
		await process_frame


## Watches with a camera of its own, without anything written on the screen.
func watch(from: Vector3, to: Vector3, fov := 45.0) -> void:
	m.hud.visible = false
	cam.current = true
	cam.fov = fov
	cam.look_at_from_position(from, to)


## Moves the camera from one view to another, easing in and out. views: [from, to]
func glide(a: Array, b: Array, fov: float, n: int, flat := false) -> void:
	for i in n:
		var k := float(i) / n if flat else smoothstep(0.0, 1.0, float(i) / n)
		watch((a[0] as Vector3).lerp(b[0], k), (a[1] as Vector3).lerp(b[1], k), fov)
		await process_frame


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = down
	Input.parse_input_event(e)


func button(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)


func aim_at(at: Vector3, ease := 1.0) -> void:
	var to: Vector3 = at - m.cam.global_position
	m.cam.yaw = lerp_angle(m.cam.yaw, atan2(-to.x, -to.z), ease)
	m.cam.pitch = lerpf(m.cam.pitch, asin(to.y / to.length()), ease)


func car(id: String) -> Car:
	return m.city.cars.filter(func(c: Car) -> bool: return c.id == id and not c.driver)[0]


func put(c: Car, at: Vector3, heading: float, v := 0.0) -> void:
	var b := Basis(Vector3.UP, heading)
	c.place(Transform3D(b, at), -b.z * v)


## Somebody who stands there.
func extra(id: String, at: Vector3, heading: float, stays := false) -> Walker:
	var w: Walker = t._somebody([id])
	w._clip = id[0] + "_idle_neutral_01"
	w.anim.play(w._clip)
	t._place(w, at, heading)
	t.walkers.append(w)
	if stays:
		w.traffic = null
	return w


## The cars that wait in our lanes come towards us on the other side instead.
func oncoming(x: float, step: float) -> void:
	for i in m.city.moving.size():
		var c: Car = m.city.moving[i]
		put(c, Vector3(x - i * step, 0.05, 18.05 + i % 2 * 3.1), -PI / 2, 9.0)
		var lane := t.roads.nearest(c.global_position, -c.global_basis.z)
		t._hire(c, lane, lane.line.get_closest_offset(c.global_position))


## Takes everybody out of the picture who has no part in it.
func nobody(at: Vector3, reach: float) -> void:
	for who in t.crowd():
		if who != p and who.global_position.distance_to(at) < reach:
			who.process_mode = Node.PROCESS_MODE_DISABLED
			who.visible = false
			who.global_position.y -= 30.0


# ---------- scenes ----------

func town() -> void:  # from low over the water up to the seafront
	t.start(5)
	watch(Vector3(26, 0.4, 43), Vector3(-24, 5, 6), 50)
	await frames(60)
	action()
	await glide([Vector3(26, 0.4, 43), Vector3(-24, 5, 6)], [Vector3(6, 9.5, 35), Vector3(-46, 4.5, 4)], 50, 165)


func crossing() -> void:
	t.start(5)
	watch(Vector3(11, 1.6, 4.6), Vector3(-6, 1.7, 9.5), 48)
	Engine.time_scale = 3.0
	await frames(120)
	Engine.time_scale = 1.0
	await frames(10)
	action()
	await glide([Vector3(11, 1.6, 4.6), Vector3(-6, 1.7, 9.5)], [Vector3(8.6, 1.5, 4.8), Vector3(-6, 1.7, 9.0)], 48, 100, true)


func market() -> void:
	m.set_hour(18.9)
	t.start(7)
	for i in 9:
		var w := extra(["female_adult_15", "male_adult_12", "male_adult_08", "female_adult_05", "male_adult_14"][i % 5], Vector3(-24.6 - i * 2.0, 0.17, -46.9 + (i % 3 - 1) * 0.35), -PI / 2)
		w._clip = w._sex + "_walk_neutral"
		w.set_off(t)
	watch(Vector3(-18.6, 1.6, -47.9), Vector3(-60, 2.4, -49.0), 44)
	await frames(30)
	action()
	await glide([Vector3(-18.6, 1.6, -47.9), Vector3(-60, 2.4, -49.0)], [Vector3(-19.4, 1.6, -47.9), Vector3(-60, 2.4, -49.0)], 44, 90, true)


func stroll() -> void:  # people on the promenade, the sun behind them
	m.set_hour(18.55)
	t.start(5, 12, 0)
	for i in 5:
		var w := extra(["male_adult_12", "female_adult_15", "male_adult_08", "female_adult_05", "male_adult_14"][i], Vector3(-34.0 - i * 2.3, 0.17, 25.0 + (i % 3) * 1.1), -PI / 2)
		w._clip = w._sex + "_walk_neutral"
		w.set_off(t)
	watch(Vector3(-24, 1.35, 25.2), Vector3(-40, 1.5, 26.2), 38)
	await frames(50)
	action()
	await glide([Vector3(-24, 1.35, 25.2), Vector3(-40, 1.5, 26.2)], [Vector3(-23, 1.35, 26.0), Vector3(-40, 1.5, 26.2)], 38, 100, true)


func theft() -> void:  # somebody waits at the kerb, and then no longer has a car
	m.set_hour(18.4)
	t.start(5, 0, 0)
	var c := car("sedan")
	put(c, Vector3(-30, 0.05, 11.55), PI / 2)
	var lane := t.roads.nearest(c.global_position, -c.global_basis.z)
	t._hire(c, lane, lane.line.get_closest_offset(c.global_position))
	t.drivers[-1]._pause = 60.0
	p.place(c.to_global(Vector3(-2.1, 0, 4.4)), c.rotation.y)
	m.cam.yaw = p.rotation.y
	var at := c.global_position
	watch(at + Vector3(-4.3, 1.35, 1.9), at + Vector3(0.6, 0.95, 0.75), 48)  # in front of the palms
	await frames(24)
	action()
	key(KEY_W, true)
	for i in 34:
		await process_frame
	key(KEY_W, false)
	key(KEY_F, true)
	await frames(3)
	key(KEY_F, false)
	for i in 60:
		cam.look_at_from_position(at + Vector3(-4.3, 1.35, 1.9), at + Vector3(0.6, 0.95, 0.75))
		await process_frame
	key(KEY_W, true)
	for i in 36:
		cam.look_at_from_position(at + Vector3(-4.3, 1.35, 1.9), (at + Vector3(0.6, 0.95, 0.75)).lerp(c.global_position + Vector3.UP * 0.6, minf(i / 12.0, 1.0)))
		await process_frame
	key(KEY_W, false)


func fast() -> void:  # low behind the hero car, then in front of it
	m.set_hour(18.3)
	t.start(5, 0, 14)
	oncoming(40, 21)
	var c := car("hero")
	put(c, Vector3(82, 0.05, 8.35), PI / 2)
	p.place(c.to_global(Vector3(-1.6, 0, -0.3)), 0.0)
	key(KEY_F, true)
	await frames(3)
	key(KEY_F, false)
	await frames(50)
	c.place(c.global_transform, Vector3(-24, 0, 0))
	key(KEY_W, true)
	action()
	for i in 135:
		var x := c.get_global_transform_interpolated()
		if i < 62:
			watch(x * Vector3(1.9 - i * 0.012, 0.62, 5.0 - i * 0.012), x * Vector3(-0.3, 0.75, -6), 62)
		else:
			watch(x * Vector3(-1.7 + (i - 62) * 0.02, 0.5, -5.4 - (i - 62) * 0.03), x * Vector3(0, 0.7, 0), 52)
		await process_frame
	key(KEY_W, false)


func stall() -> void:  # straight through the market
	m.set_hour(18.9)
	t.start(5, 0, 6)
	var s: Vector3 = m.city.stalls[3].global_position
	var c := car("wagon")
	put(c, s + Vector3(15, 0.1, 0), PI / 2)
	p.place(c.to_global(Vector3(-1.6, 0, -0.3)), 0.0)
	key(KEY_F, true)
	await frames(3)
	key(KEY_F, false)
	watch(s + Vector3(-7.5, 1.3, 3.4), s + Vector3(1, 1.0, 0), 50)
	await frames(50)
	c.place(c.global_transform, Vector3(-13, 0, 0))
	key(KEY_W, true)
	for i in 78:
		if i == 12:
			action()
		if c.global_position.x - s.x < 3.4:
			Engine.time_scale = 0.35
		cam.look_at_from_position(s + Vector3(-7.5, 1.3, 3.4), (s + Vector3(1, 1.0, 0)).lerp(c.global_position + Vector3.UP, 0.5))
		await process_frame
	key(KEY_W, false)


func pistol() -> void:  # face to face with the barrel
	m.set_hour(18.35)
	t.start(5, 0, 0)
	p.place(Vector3(-58, 0.17, 25.2), PI / 2)
	m.cam.yaw = PI / 2
	m.cam.pitch = 0.02
	p.take("pistol")
	await frames(20)
	watch(p.to_global(Vector3(-0.75, 1.62, -2.1)), p.to_global(Vector3(0.05, 1.42, 0)), 34)
	await frames(10)
	action()
	await frames(8)
	button(MOUSE_BUTTON_RIGHT, true)
	await frames(24)
	for i in 3:
		button(MOUSE_BUTTON_LEFT, true)
		await frames(2)
		button(MOUSE_BUTTON_LEFT, false)
		await frames(9)


func trouble() -> void:  # as you play it, with everything on the screen
	m.set_hour(18.3)
	t.start(5, 10, 0)
	p.money = 1240
	m.hud._purse = 1240
	m.hud.cash.text = "£1,240"
	p.place(Vector3(-36, 0.17, 26.5), PI / 2)
	m.cam.yaw = PI / 2
	p.take("smg")
	var foe := extra("male_adult_14", Vector3(-43.5, 0.17, 26.8), -PI / 2, true)
	for i in 4:
		extra(["female_adult_15", "male_adult_08", "male_adult_12", "female_adult_05"][i], Vector3(-46.0 - i * 2.6, 0.17, 24.6 + (i * 7 % 4)), i * 1.7)
	await frames(24)
	cam.current = false
	m.cam.current = true
	m.hud.visible = true
	button(MOUSE_BUTTON_RIGHT, true)
	for i in 30:
		aim_at(foe.global_position + Vector3(0.0, 1.25, 0.1), 0.2)
		if i == 14:
			action()
		await process_frame
	button(MOUSE_BUTTON_LEFT, true)
	for i in 26:
		aim_at(foe.global_position + Vector3(0.0, 1.2, 0.05), 0.25)
		await process_frame
	button(MOUSE_BUTTON_LEFT, false)
	await frames(44)


func shotgun() -> void:  # the flash lights up the night
	m.set_hour(20.9)
	t.start(5, 6, 0)
	nobody(Vector3(-18, 0, 26), 25)
	p.place(Vector3(-18.9, 0.17, 26.2), PI / 2)
	m.cam.yaw = PI / 2
	p.take("shotgun")
	var foe := extra("male_adult_12", Vector3(-23.5, 0.17, 26.0), -PI / 2, true)
	watch(Vector3(-19.5, 1.25, 22.6), Vector3(-21.3, 1.1, 26.4), 50)
	button(MOUSE_BUTTON_RIGHT, true)
	for i in 34:
		aim_at(foe.global_position + Vector3.UP * 1.25)
		await process_frame
	action()
	await frames(9)
	button(MOUSE_BUTTON_LEFT, true)
	await frames(3)
	button(MOUSE_BUTTON_LEFT, false)
	Engine.time_scale = 0.45
	await frames(56)


func walk_away() -> void:  # he does not look back
	m.set_hour(18.7)
	t.start(5, 0, 8)
	var c := car("sedan")
	put(c, Vector3(-44, 0.2, 26.4), 0.5)
	p.place(Vector3(-34.5, 0.17, 26.4), -PI / 2)
	m.cam.yaw = -PI / 2
	p.take("shotgun")
	c.hurt(101)
	c._fuse = 60.0
	key(KEY_W, true)
	await frames(26)
	action()
	for i in 118:
		if i == 34:
			c.explode()
			Engine.time_scale = 0.4
		watch(p.get_global_transform_interpolated().origin + Vector3(3.6, 1.05, -0.5), p.get_global_transform_interpolated().origin + Vector3(-3.0, 1.75, 0.1), 46)
		await process_frame
	key(KEY_W, false)


func chain() -> void:  # one car sets off the next, and they come closer
	m.set_hour(20.7)
	t.start(5, 0, 0)
	oncoming(20, 14)
	var all: Array = get_nodes_in_group("cars").filter(func(c: Car) -> bool: return not c.driver)
	for i in 3:
		put(all[i], Vector3(-33.5 + i * 5.8, 0.1, 9.2 + (i % 2) * 1.8), PI / 2 + i * 0.3)
	p.place(Vector3(20, 0.17, 26), 0.0)
	watch(Vector3(-9.5, 1.7, 12.4), Vector3(-28, 1.9, 9.8), 50)
	await frames(24)
	all[0].hurt(101)
	all[0]._fuse = 60.0
	await frames(16)
	action()
	var shake := 0.0
	for i in 92:
		if i in [6, 30, 52]:
			var n := [6, 30, 52].find(i)
			all[n].explode()
			shake = 0.07 + 0.05 * n
		shake *= 0.9
		cam.look_at_from_position(Vector3(-9.5 + i * 0.012, 1.7, 12.4) + Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * shake, Vector3(-28, 1.9, 9.8))
		await process_frame


func night() -> void:
	m.set_hour(20.9)
	t.start(5, 0, 10)
	oncoming(30, 13)
	var c := car("hero")
	put(c, Vector3(90, 0.05, 11.55), PI / 2)
	p.place(c.to_global(Vector3(-1.6, 0, -0.3)), 0.0)
	key(KEY_F, true)
	await frames(3)
	key(KEY_F, false)
	await frames(50)
	c.place(c.global_transform, Vector3(-17, 0, 0))
	key(KEY_W, true)
	action()
	for i in 90:  # low behind it, so that the wet street shows the shops and the lamps
		var x := c.get_global_transform_interpolated()
		watch(x * Vector3(1.75 + i * 0.004, 0.55, 6.6 - i * 0.012), x * Vector3(0.7, 0.95, -6.0), 50)
		await process_frame
	key(KEY_W, false)


func lights_out() -> void:  # look left and right before you cross
	m.set_hour(18.9)
	t.start(5, 0, 6)
	nobody(Vector3(-20, 0, 20), 30)
	p.money = 1240
	m.hud._purse = 1240
	m.hud.cash.text = "£1,240"
	p.place(Vector3(-20, 0.17, 23.4), 0.0)
	m.cam.yaw = 0.35
	m.cam.pitch = -0.08
	await frames(24)
	cam.current = false
	m.cam.current = true
	m.hud.visible = true
	var c := car("van")
	put(c, Vector3(-40.8, 0.1, 21.15), -PI / 2, 17.0)
	key(KEY_W, true)
	action()
	for i in 134:
		if not p.dead:
			c.drive(0.5, 0.0, false, 1.0 / 60.0)
		elif p.dying < 0.05:
			print("HIT after %d frames" % i)
			key(KEY_W, false)
		await process_frame


func cards() -> void:  # the written words, as pictures with nothing behind them
	var out := OS.get_cmdline_user_args()[1]
	for c in [["1a", "Port Asal.", 100, 830], ["1b", "A quiet town by the sea.", 64, 935], ["2a", "32 cars.", 100, 830], ["2b", "None of them yours.", 64, 935],
			["3a", "36 people.", 100, 830], ["3b", "Just out for a walk.", 64, 935], ["4a", "1 hospital.", 100, 830], ["4b", "You will need it.", 64, 935],
			["ta", "CORNICHE", 270, 500], ["tb", "A little open world. Free on GitHub.", 50, 690],
			["tc", "Car based on Car Concept by Eric Chadwick, CC BY 4.0.   Engine sound by qubodup, tyre sound by Tom Haigh, CC BY 3.0.", 27, 1000]]:
		var vp := SubViewport.new()
		vp.size = Vector2i(1920, 1080)
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		root.add_child(vp)
		var l := Label.new()
		l.text = c[1]
		l.add_theme_font_override("font", load("res://assets/fonts/%s.ttf" % ("Cairo" if c[0] in ["tb", "tc"] else "Lalezar-Regular")))
		l.add_theme_font_size_override("font_size", c[2])
		l.add_theme_color_override("font_color", Hud.SAND)
		l.add_theme_color_override("font_shadow_color", Color(0.03, 0.02, 0.02, 0.75))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 4)
		l.add_theme_constant_override("shadow_outline_size", 22)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.position = Vector2(0, c[3] - 200)
		l.size = Vector2(1920, 400)
		vp.add_child(l)
		await frames(4)
		var img := vp.get_texture().get_image()
		img.convert(Image.FORMAT_RGBA8)
		img.save_png(out.path_join("card_%s.png" % c[0]))
