class_name Cash extends Node3D
## Money somebody dropped. Walk over it to pick it up.

var worth: int  ## pounds
var _left := 90.0  ## seconds before it blows away


func _init(pounds: int, at: Vector3) -> void:
	worth = pounds
	position = at
	add_to_group("cash")
	for i in 4:  # a bundle and a few loose notes
		var m := MeshInstance3D.new()
		m.mesh = BoxMesh.new()
		m.mesh.size = Vector3(0.17, 0.035 if i == 0 else 0.003, 0.08)
		m.material_override = Mats.keep("note", func() -> Material:
			var paper := StandardMaterial3D.new()
			paper.albedo_texture = load("res://assets/fx/note.png")
			paper.uv1_scale = Vector3(3, 2, 1)  # a box shows a third of the picture on each side
			paper.roughness = 0.8
			paper.emission_enabled = true  # easy to spot at night
			paper.emission_texture = paper.albedo_texture
			paper.emission_energy_multiplier = 0.25
			return paper)
		m.position = Vector3(randf_range(-0.16, 0.16), 0.02 + i * 0.004, randf_range(-0.16, 0.16)) if i else Vector3(0, 0.02, 0)
		m.rotation.y = randf() * TAU
		add_child(m)


func _physics_process(dt: float) -> void:
	_left -= dt
	var you: Player = get_tree().get_first_node_in_group("you")
	if _left < 0.0:
		queue_free()
	elif not you.busy and not you.car and you.global_position.distance_to(global_position) < 1.0:
		you.earn(worth)
		queue_free()
