class_name Sounds extends Node
## Everything you hear that does not belong to one person or car: sea, far traffic, gulls, crickets.
## Also where every sound file is loaded. The files are made by tools/sounds.py.

const SHORE := 34.0
const MEDIAN := 14.8
var sea := speaker(self, looped("sea"), -3.0, 14.0)
var traffic := speaker(self, looped("traffic"), -12.0, 45.0)
var crickets := speaker(self, looped("crickets"), -60.0, 7.0)
var gulls := speaker(self, any_of("gull", 7), -9.0, 16.0)
var bell := speaker(self, load("res://assets/sounds/bell.wav"), 2.0, 45.0)  ## in the clock tower
var _next_gull := 3.0
var _started := false


## A sound that repeats without a gap.
static func looped(file: String) -> AudioStreamWAV:
	var s: AudioStreamWAV = load("res://assets/sounds/%s.wav" % file)
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_end = roundi(s.get_length() * s.mix_rate)
	return s


## A different one of file_1, file_2 ... every time it plays.
static func any_of(file: String, count: int, pitch := 1.08) -> AudioStreamRandomizer:
	var r := AudioStreamRandomizer.new()
	for i in count:
		r.add_stream(-1, load("res://assets/sounds/%s_%d.wav" % [file, i + 1]))
	r.random_pitch = pitch
	r.random_volume_offset_db = 2.0
	return r


## size: how far the sound carries, in metres.
static func speaker(parent: Node, stream: AudioStream, db: float, size: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream
	p.volume_db = db
	p.unit_size = size
	p.panning_strength = 0.7
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	parent.add_child(p)
	return p


func _ready() -> void:
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())  # many loud sounds at once must not distort
	bell.global_position = City.TOWER + Vector3.UP * 20.0


func gulls_awake() -> bool:
	return not Car.dark


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return
	var at := cam.global_position
	sea.global_position = Vector3(at.x, 0.0, SHORE)  # always straight across from you
	traffic.global_position = Vector3(at.x, 10.0, minf(-110.0, at.z - 120.0))  # always beyond the last houses
	crickets.global_position = Vector3(at.x, 0.5, MEDIAN)
	if not _started:  # only now that they are in place, or the game starts with a bang
		_started = true
		for p in [sea, traffic, crickets]:
			p.play(randf() * p.stream.get_length())
	crickets.volume_db = move_toward(crickets.volume_db, -60.0 if gulls_awake() else -20.0, dt * 25.0)
	_next_gull -= dt
	if _next_gull < 0.0:
		_next_gull = randf_range(4.0, 15.0)
		if gulls_awake():
			gulls.global_position = Vector3(at.x + randf_range(-45, 45), randf_range(10, 24), randf_range(30, 60))
			gulls.play()
