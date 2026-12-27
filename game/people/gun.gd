class_name Gun extends Node3D
## A weapon: its model, its numbers, and what its bullets do.

const KINDS := {  ## hurt = health lost per bullet, pause = seconds between shots, size = rounds, spread in degrees, far = metres at full strength, push in kg m/s
	"pistol": {"title": "Pistol", "hurt": 36.0, "pause": 0.16, "size": 12, "reload": 1.45, "spread": 0.45, "far": 30.0, "push": 45.0, "kick": 1.0, "shots": 3,
		"muzzle": Vector3(0, 0.034, -0.15), "port": Vector3(0.014, 0.042, -0.05)},
	"smg": {"title": "Submachine gun", "hurt": 21.0, "pause": 0.082, "auto": true, "size": 30, "reload": 2.05, "spread": 1.3, "far": 25.0, "push": 26.0, "kick": 0.55, "shots": 3,
		"muzzle": Vector3(0, 0.042, -0.393), "port": Vector3(0.021, 0.046, -0.07)},
	"shotgun": {"title": "Shotgun", "hurt": 16.0, "bullets": 8, "pause": 0.85, "size": 6, "reload": 2.75, "spread": 3.0, "far": 14.0, "push": 32.0, "kick": 2.6, "shots": 2,
		"muzzle": Vector3(0, 0.046, -0.641), "port": Vector3(0.022, 0.04, -0.08)},
}
const REACH := 220.0
const EVERYTHING := Geo.WORLD | Geo.CARS | Geo.LOOSE | Geo.OTHERS | Geo.PEOPLE | Geo.FALLEN

signal hit(killed: bool)  ## somebody was hit

var kind: String
var spec: Dictionary
var rounds: int
var reloading := 0.0  ## seconds left
var _wait := 0.0  ## seconds until the next shot
var _bang: AudioStreamPlayer3D
var _works: AudioStreamPlayer3D  ## reloading and clicks


static func make(what: String) -> Gun:
	var g := Gun.new()
	g.kind = what
	g.spec = KINDS[what]
	g.rounds = g.spec.size
	g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF  # Arms moves it with the hands, every frame
	var model: Node3D = load("res://assets/guns/%s.glb" % what).instantiate()
	Mats.apply(model, {
		"gun_steel": Mats.flat(Color(0.05, 0.052, 0.058), 0.36, 0.85), "gun_worn": Mats.flat(Color(0.42, 0.42, 0.43), 0.3, 1.0),
		"gun_black": Mats.flat(Color(0.02, 0.02, 0.021), 0.55), "gun_wood": Mats.flat(Color(0.17, 0.07, 0.028), 0.42),
		"gun_brass": Mats.flat(Color(0.7, 0.45, 0.12), 0.3, 1.0), "gun_dark": Mats.flat(Color(0.006, 0.006, 0.006), 0.8)})
	g.add_child(model)
	Mirror.show_in(g)
	g._bang = Sounds.speaker(g, Sounds.any_of("shot_" + what, g.spec.shots, 1.04), 4.0, 26.0)
	g._bang.max_polyphony = 6
	g._works = Sounds.speaker(g, null, -6.0, 4.0)
	return g


func say(sound: String) -> void:
	_works.stream = load("res://assets/sounds/%s.wav" % sound)
	_works.play()


func _physics_process(dt: float) -> void:
	_wait -= dt
	if reloading > 0.0:
		reloading -= dt
		if reloading <= 0.0:
			rounds = spec.size


func reload() -> void:
	if reloading <= 0.0 and rounds < spec.size:
		reloading = spec.reload
		say("reload_" + kind)


## Pulls the trigger. True if it went off.
func fire(at: Vector3, by: Person) -> bool:
	if _wait > 0.0 or reloading > 0.0:
		return false
	if rounds == 0:
		_wait = 0.3
		say("click")
		reload()
		return false
	rounds -= 1
	_wait = spec.pause
	var space := get_world_3d().direct_space_state
	var muzzle := to_global(spec.muzzle)
	var chest := by.global_position + Vector3.UP * 1.35
	if space.intersect_ray(PhysicsRayQueryParameters3D.create(chest, muzzle, Geo.WORLD | Geo.CARS)):  # the barrel sticks into a wall
		muzzle = chest
	var to := (at - muzzle).normalized()
	for i in spec.get("bullets", 1):
		var wide := deg_to_rad(spec.spread) * sqrt(randf())
		var dir := to.rotated(to.cross(Vector3(0.1, 1, 0.1)).normalized().rotated(to, randf() * TAU), wide)
		_bullet(space, muzzle, dir, by)
	_bang.play()
	if kind == "shotgun":
		create_tween().tween_callback(say.bind("pump")).set_delay(0.28)
	get_tree().call_group("effects", "flash", muzzle, to, spec.kick)
	get_tree().call_group("effects", "shell", to_global(spec.port), global_basis * Vector3(1.6, 1.9, 0.3), by.global_position.y)
	get_tree().call_group("traffic", "alarm", by.global_position)
	return true


func _bullet(space: PhysicsDirectSpaceState3D, from: Vector3, dir: Vector3, by: Person) -> void:
	var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + dir * REACH, EVERYTHING, [by.get_rid()]))
	var end: Vector3 = h.position if h else from + dir * REACH
	get_tree().call_group("effects", "tracer", from, end)
	if not h:
		return
	var hurt: float = spec.hurt * clampf(remap(from.distance_to(end), spec.far, spec.far * 3.0, 1.0, 0.4), 0.4, 1.0)
	var push: Vector3 = dir * spec.push
	var what: Object = h.collider
	var who := what as Person
	var head := false
	if who:
		var high := end.y - who.global_position.y
		head = high > 1.48
		hurt *= 0.6 if high < 0.75 else 1.0
	elif what is Car:
		var struck: Array = what.in_the_way(from, dir)
		if struck:
			who = struck[0]
			head = struck[1]
	if who:
		var was := who.dead
		who.hurt(hurt * (4.0 if head else 1.0), push, end)
		if not was:
			hit.emit(who.dead)
	elif what is PhysicalBone3D:
		what.apply_impulse(push, end - what.global_position)
	elif what is RigidBody3D:
		what.apply_impulse(push * 0.5, end - what.global_position)
	if what is Car:
		what.hurt(hurt * 0.35)
	var flesh := what is Person or what is PhysicalBone3D
	get_tree().call_group("effects", "struck", what, end, h.normal, dir, "body" if flesh else "metal" if what is Car else "stone")
