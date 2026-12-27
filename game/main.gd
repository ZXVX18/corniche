extends Node3D

var daylight := Daylight.new()
var city := City.new()
var mirror := Mirror.new()
var sounds: Sounds
var effects: Effects
var hud: Hud
var player: Player
var cam: ChaseCam
var hour := 18.2

const KEYS := {
	"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
	"run": [KEY_SHIFT], "use": [KEY_F], "handbrake": [KEY_SPACE], "reload": [KEY_R], "gun_0": [KEY_1], "gun_1": [KEY_2], "gun_2": [KEY_3], "gun_3": [KEY_4],
}
const BUTTONS := {"shoot": MOUSE_BUTTON_LEFT, "aim": MOUSE_BUTTON_RIGHT, "gun_down": MOUSE_BUTTON_WHEEL_UP, "gun_up": MOUSE_BUTTON_WHEEL_DOWN}


const PIXELS := 1.1e6  ## internal resolution cap; TAA plus MetalFX spatial scaling fill in the rest (MetalFX temporal turns blocky against a bright sky)


func fit_resolution(s := get_window().size) -> void:
	get_viewport().scaling_3d_scale = clampf(sqrt(PIXELS / maxf(s.x * s.y, 1.0)), 0.4, 1.0)


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	get_window().size_changed.connect(fit_resolution)
	fit_resolution()
	get_tree().auto_accept_quit = false  # see leave()
	get_tree().set_meta("lamp_mats", [])
	daylight.mirror = mirror
	add_child(mirror)
	add_child(daylight)
	add_child(city)
	Mirror.show_city(city)
	set_hour(hour)
	print("START engine %d ms, city built in %d ms" % [t0, Time.get_ticks_msec() - t0])
	if "--check" in OS.get_cmdline_user_args():
		var check: Node = load("res://check.gd").new()
		check.shots = city.shots
		check.set_hour = set_hour
		check.fit = fit_resolution
		add_child(check)
	else:
		_play()


func _play() -> void:
	for action in KEYS:
		InputMap.add_action(action)
		for k in KEYS[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	for action in BUTTONS:
		InputMap.add_action(action)
		var e := InputEventMouseButton.new()
		e.button_index = BUTTONS[action]
		InputMap.action_add_event(action, e)
	player = city.player
	sounds = Sounds.new()
	add_child(sounds)
	effects = Effects.new()
	add_child(effects)
	cam = ChaseCam.new()
	add_child(cam)
	cam.yaw = player.rotation.y
	cam.follow(player)
	player.cam = cam
	if not get_tree().has_meta("quiet"):
		city.traffic.start()
	if not OS.has_environment("WINDOWED"):  # set by tools/window.sh
		get_window().mode = Window.MODE_FULLSCREEN
	hud = Hud.new()
	hud.player = player
	add_child(hud)


func _process(dt: float) -> void:
	if player and Input.is_physical_key_pressed(KEY_T):
		set_hour(wrapf(hour + dt * 0.4, 17.0, 21.0))


## Moves the sun, the lamps and the tower clock. The bell rings whenever an hour is full.
func set_hour(h: float) -> void:
	if sounds and floori(h) != floori(hour):
		sounds.bell.play()
	hour = h
	daylight.set_hour(h)
	city.show_hour(h)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		leave()


## Quits once the sound thread has let go of everything. Sounds that still play at the end are reported as errors.
func leave(code := 0) -> void:
	Engine.time_scale = 1.0
	get_tree().paused = true  # so that nothing starts another sound
	for i in 10:
		for p in find_children("*", "AudioStreamPlayer3D", true, false) + find_children("*", "AudioStreamPlayer", true, false):
			p.stop()
		await get_tree().process_frame
		OS.delay_msec(15)
	get_tree().quit(code)
