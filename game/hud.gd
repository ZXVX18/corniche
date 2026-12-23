class_name Hud extends CanvasLayer
## What you read on the screen: prompts, health, money, rounds, speed, the crosshair, and the end.

const ON_FOOT := "WASD walk     Shift run     Mouse look     F get in a car     2 3 4 take a gun     Hold T change the time     Esc pause"
const ARMED := "Right mouse aim     Left mouse shoot     R reload     1 put it away"
const SAND := Color("f1e3c4")
const RED := Color("d8442e")
const DRIVING := "W S drive and brake     A D steer     Space handbrake     F get out     Esc pause"
var player: Player
var _help := _label(24, Control.PRESET_CENTER_TOP, Vector2(0, 26))
var _prompt := _label(32, Control.PRESET_CENTER_BOTTOM, Vector2(0, -110))
var _speed := _label(46, Control.PRESET_BOTTOM_RIGHT, Vector2(-60, -60))
var _pause := _label(32, Control.PRESET_CENTER, Vector2.ZERO)
var rounds := _label(34, Control.PRESET_BOTTOM_RIGHT, Vector2(-60, -60))
var cash := _label(40, Control.PRESET_TOP_RIGHT, Vector2(-60, 40))
var farewell := _label(150, Control.PRESET_CENTER, Vector2(0, -150))
var _gain := _label(30, Control.PRESET_TOP_RIGHT, Vector2(-60, 100))
var _marks := Control.new()  ## crosshair and health
var _blood := TextureRect.new()  ## red at the edges after a blow
var _black := ColorRect.new()
var _heart := AudioStreamPlayer.new()
var _knell := AudioStreamPlayer.new()
var _had := 100.0
var _purse := -1
var _hit := 0.0  ## seconds the hit mark still shows
var _killed := false
var _armed := false
var _shade := ColorRect.new()
var _show := 14.0
var _was_driving := false
var _open := false  ## the curtain is gone; before that macOS takes the focus away while the game goes full screen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_shade.color = Color(0.02, 0.03, 0.05, 0.55)
	_shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE  # or it swallows the click that should go on
	add_child(_shade)
	_pause.text = "Paused\n\nClick to go on\nF  full screen or window\nCmd Q  quit"
	var edge := GradientTexture2D.new()
	edge.fill = GradientTexture2D.FILL_RADIAL
	edge.fill_from = Vector2(0.5, 0.5)
	edge.fill_to = Vector2(1.05, 0.5)
	edge.gradient = Gradient.new()
	edge.gradient.offsets = [0.45, 1.0]
	edge.gradient.colors = [Color(0.5, 0.0, 0.0, 0.0), Color(0.42, 0.0, 0.0, 0.8)]
	_blood.texture = edge
	_black.color = Color(0, 0, 0, 0)
	for full: Control in [_blood, _marks, _black]:
		full.set_anchors_preset(Control.PRESET_FULL_RECT)
		full.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(full)
	_blood.modulate.a = 0.0
	_marks.draw.connect(_draw_marks)
	farewell.text = "LIGHTS OUT"
	farewell.add_theme_font_override("font", load("res://assets/fonts/Lalezar-Regular.ttf"))
	farewell.add_theme_color_override("font_color", RED)
	farewell.modulate.a = 0.0
	cash.modulate = SAND
	_gain.modulate = Color(0.62, 0.86, 0.5)
	_heart.stream = load("res://assets/sounds/heart.wav")
	_knell.stream = load("res://assets/sounds/death.wav")
	for l in [_help, _prompt, _speed, rounds, cash, _gain, farewell, _pause, _heart, _knell]:
		add_child(l)
	var curtain := ColorRect.new()  # hides the first moments, while the bounce light settles
	curtain.color = Color.BLACK
	curtain.set_anchors_preset(Control.PRESET_FULL_RECT)
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(curtain)
	var t := create_tween()
	t.tween_property(curtain, "color:a", 0.0, 1.2).set_delay(0.8)
	t.tween_callback(func() -> void:
		curtain.queue_free()
		_open = true
		pause(not get_window().has_focus()))
	pause(false)


func _label(size: int, corner: Control.LayoutPreset, offset: Vector2) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", load("res://assets/fonts/Cairo.ttf"))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.06, 0.85))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(corner)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN if corner in [Control.PRESET_BOTTOM_RIGHT, Control.PRESET_TOP_RIGHT] else Control.GROW_DIRECTION_BOTH
	l.grow_vertical = Control.GROW_DIRECTION_BOTH if corner == Control.PRESET_CENTER else Control.GROW_DIRECTION_BEGIN if corner == Control.PRESET_CENTER_BOTTOM or corner == Control.PRESET_BOTTOM_RIGHT else Control.GROW_DIRECTION_END
	l.position += offset
	return l


func pause(on: bool) -> void:
	get_tree().paused = on
	_shade.visible = on
	_pause.visible = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on or not get_window().has_focus() else Input.MOUSE_MODE_CAPTURED


func _notification(what: int) -> void:
	if not is_inside_tree():
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and _open:
		pause(true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		pause(get_tree().paused)  # takes the mouse once the window is really in front


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and get_tree().paused:
		pause(false)
	elif e is InputEventKey and e.pressed and not e.echo:
		if e.physical_keycode == KEY_ESCAPE:
			pause(not get_tree().paused)
		elif e.physical_keycode == KEY_F and get_tree().paused:
			var full := get_window().mode == Window.MODE_FULLSCREEN
			get_window().mode = Window.MODE_WINDOWED if full else Window.MODE_FULLSCREEN


func _process(dt: float) -> void:
	var driving := player.car != null
	if driving != _was_driving:
		_show = 7.0 if driving else 0.0
	_was_driving = driving
	if player.gun and not _armed:  # the first gun you take
		_armed = true
		_show = 9.0
	_show -= dt
	_help.text = DRIVING if driving else ARMED if player.gun else ON_FOOT
	_help.modulate.a = clampf(_show, 0.0, 1.0)
	_speed.text = "%d km/h" % absi(roundi(player.car.speed() * 3.6)) if driving else ""
	_prompt.text = "F  get out!" if driving and player.car.burning else "F  get in" if not driving and not player.busy and player.car_in_reach() else ""
	_prompt.modulate = RED if driving else Color.WHITE
	var gun := player.gun
	rounds.text = "" if driving or not gun else "%s     %s" % [gun.spec.title, "..." if gun.reloading > 0.0 else str(gun.rounds)]
	if gun and not gun.hit.is_connected(_landed):
		gun.hit.connect(_landed)
	if player.money != _purse:
		if player.money > _purse and _purse >= 0:
			_gain.text = "+ " + pounds(player.money - _purse)
			var t := create_tween()
			t.tween_property(_gain, "modulate:a", 0.0, 1.0).from(1.0).set_delay(1.8)
		_purse = player.money
		cash.text = pounds(_purse)
	_feel(dt / Engine.time_scale)
	_marks.queue_redraw()


static func pounds(n: int) -> String:
	var s := str(n)
	for i in range(s.length() - 3, 0, -3):
		s = s.insert(i, ",")
	return "£" + s


func _landed(killed: bool) -> void:
	_hit = 0.25
	_killed = killed


## Blows, a weak heart, and the end. dt: real seconds, also while time runs slowly.
func _feel(dt: float) -> void:
	_hit -= dt
	var red := move_toward(_blood.modulate.a, 0.0, dt * 0.9)
	if player.health < _had:
		red = minf(red + (_had - player.health) / 50.0, 1.0)
	_had = player.health
	var weak := not player.dead and player.health < 25.0
	_blood.modulate.a = maxf(red, 0.35 if weak else 0.6 if player.dead else 0.0)
	if weak and not _heart.playing and not get_tree().paused:
		_heart.play()
	var t := player.dying
	if t >= 0.0 and not _knell.playing and t < 1.0:
		_knell.play()
	farewell.modulate.a = smoothstep(0.4, 1.0, t)
	farewell.pivot_offset = farewell.size / 2.0
	farewell.scale = Vector2.ONE * lerpf(1.25, 1.0, smoothstep(0.4, 1.4, t))
	_black.color.a = maxf(smoothstep(Player.GOODBYE - 0.9, Player.GOODBYE - 0.1, t), move_toward(_black.color.a, 0.0, dt * 0.8) if t < 0.0 else 0.0)


func _draw_marks() -> void:
	var s := _marks.size
	var bar := Rect2(60, s.y - 74, 300, 14)  # health
	_marks.draw_rect(bar.grow(3), Color(0.05, 0.05, 0.06, 0.6))
	_marks.draw_rect(Rect2(bar.position, bar.size * Vector2(player.health / 100.0, 1)), SAND if player.health > 30.0 else RED)
	if not player.arms.up:
		return
	var mid := s / 2.0
	var gap := 7.0 + player.arms.kick * 16.0 + (6.0 if player.gun.kind == "shotgun" else 0.0)
	var color := RED if player.sees is Person else Color.WHITE
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		_marks.draw_line(mid + d * (gap - 1.0), mid + d * (gap + 11.0), Color(0, 0, 0, 0.5), 5.0)
		_marks.draw_line(mid + d * gap, mid + d * (gap + 10.0), color, 2.5)
	_marks.draw_circle(mid, 1.8, color)
	if _hit > 0.0:
		for d: Vector2 in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_marks.draw_line(mid + d * 9.0, mid + d * 18.0, RED if _killed else Color.WHITE, 3.0)
