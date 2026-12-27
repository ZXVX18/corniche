class_name Mirror extends SubViewport
## What puddles reflect: the street seen from below the road, as if the road were a mirror. Unlike screen-space reflections
## it also shows what is outside the picture. Shaders read it as the global texture "mirror". It is drawn every second frame;
## "mirror_view" says where each point of the street was in it, so nothing trails behind when you move.

const LAYER := 1 << 19  ## only things on this layer are drawn, see show_in()
const SHARE := 0.22  ## of the window's width and height

var on := true
var cam := Camera3D.new()
var _env := Environment.new()


func _ready() -> void:
	use_hdr_2d = true  # or lamps are cut off at white before the street gets them
	positional_shadow_atlas_size = 0
	mesh_lod_threshold = 20.0  # it is small, bent and mostly in motion
	use_occlusion_culling = true
	process_priority = 100  # after the camera has moved
	cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	cam.cull_mask = LAYER
	cam.far = 1500.0
	cam.compositor = Compositor.new()  # no motion blur in here
	cam.environment = _env
	add_child(cam)
	cam.current = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	RenderingServer.global_shader_parameter_set("mirror", get_texture())


## The same sky and haze as outside, without everything that is expensive.
func match_air(env: Environment) -> void:
	for what in ["background_mode", "sky", "ambient_light_source", "fog_enabled", "fog_sun_scatter", "fog_aerial_perspective", "fog_sky_affect", "fog_light_color", "fog_light_energy", "fog_density"]:
		_env.set(what, env.get(what))
	_env.ambient_light_energy = 0.7  # nothing holds the sky back in here


static func show_in(root: Node) -> void:
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		g.layers |= LAYER


## Everything in the city that is tall enough to notice. The ground must not see itself.
static func show_city(city: Node3D) -> void:
	for g: GeometryInstance3D in city.find_children("*", "GeometryInstance3D", true, false):
		var box := g.global_transform * g.get_aabb()
		if box.end.y > 1.6 and box.size.y > 1.4 and box.position.y > -1.5:
			g.layers |= LAYER
	for l: Light3D in city.find_children("*", "SpotLight3D", true, false):  # shop lamps are too weak to matter in here
		l.layers |= LAYER


func _process(_dt: float) -> void:
	var eye := get_tree().root.get_camera_3d()
	if not eye or not on or Engine.get_frames_drawn() % 2:
		return
	var view := Vector2i(get_tree().root.get_visible_rect().size * SHARE)
	if size != view:
		size = view
	var t := eye.get_global_transform_interpolated()
	var flip := Vector3(1, -1, 1)
	cam.global_transform = Transform3D(Basis(t.basis.x * flip, -t.basis.y * flip, t.basis.z * flip), t.origin * flip)
	cam.fov = eye.fov
	cam.near = eye.near
	RenderingServer.global_shader_parameter_set("mirror_view", cam.get_camera_projection() * Projection(cam.global_transform.affine_inverse()))
	render_target_update_mode = SubViewport.UPDATE_ONCE
