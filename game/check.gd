extends Node
## Visits every check camera, saves a screenshot and prints frame time. Started by tools/check.sh.

const SETTLE := 45  ## frames for temporal upscaling and bounce light to converge
const MEASURE := 60

var shots: Array  ## each: {name, from, to, fov, hour}
var set_hour: Callable
var fit: Callable


## GPU cost of each feature, each against its own fresh baseline because the chip's clock speed drifts.
func _profile() -> void:
	var env := get_viewport().find_world_3d().environment
	var sun: DirectionalLight3D = get_tree().root.find_children("*", "DirectionalLight3D", true, false)[0]
	var tests := {}
	for f in ["ssao_enabled", "ssr_enabled", "volumetric_fog_enabled", "glow_enabled"]:
		tests[f] = func(on: bool) -> void: env.set(f, on)
	tests["contact shadows"] = func(on: bool) -> void: sun.shadow_contact_shadows_allow = on
	if sun.shadow_enabled:
		tests["sun shadows"] = func(on: bool) -> void: sun.shadow_enabled = on
	var mirror: Mirror = get_parent().mirror
	tests["puddle mirror"] = func(on: bool) -> void:
		mirror.on = on
		RenderingServer.viewport_set_measure_render_time(mirror.get_viewport_rid(), on)
	tests["motion blur"] = func(on: bool) -> void: get_parent().daylight.blur.enabled = on
	tests["clouds"] = func(on: bool) -> void: get_parent().daylight.sky_mat.set_shader_parameter("cover", null if on else -9.0)
	tests["shadow split blending"] = func(on: bool) -> void: sun.directional_shadow_blend_splits = on
	var view := get_viewport()
	var scale := view.scaling_3d_scale
	tests["half of all pixels"] = func(on: bool) -> void: view.scaling_3d_scale = scale if on else scale * 0.707
	tests["TAA"] = func(on: bool) -> void: view.use_taa = on
	var lamps := get_tree().root.find_children("*", "Light3D", true, false).filter(func(l: Light3D) -> bool: return l != sun and l.visible)
	tests["%d lamps" % lamps.size()] = func(on: bool) -> void: lamps.map(func(l: Light3D) -> void: l.visible = on)
	for slot in ["palm_leaf", "b_wall", "b_glass"]:
		var group: Array = get_tree().root.find_children("*", "MeshInstance3D", true, false).filter(func(m: MeshInstance3D) -> bool:
			return m.visible and m.mesh and range(m.mesh.get_surface_count()).any(func(i: int) -> bool:
				var mat := m.mesh.surface_get_material(i)
				return mat != null and mat.resource_name == slot))
		tests["%d with %s" % [group.size(), slot]] = func(on: bool) -> void: group.map(func(m: Node3D) -> void: m.visible = on)
	tests["sdfgi_enabled"] = func(on: bool) -> void: env.sdfgi_enabled = on  # last: it needs many frames to rebuild
	for t: String in tests:
		var on := await _gpu()
		tests[t].call(false)
		var off := await _gpu()
		tests[t].call(true)
		print("CHECK perf %-24s costs %5.1f of %.1f ms" % [t, on - off, on])


## The heaviest objects: triangles x copies, and whether they cast shadows (which draws them again).
func _census() -> void:
	var size := {}
	var rows := {}
	for g: GeometryInstance3D in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var mesh: Mesh = g.mesh if g is MeshInstance3D else g.multimesh.mesh if g is MultiMeshInstance3D else null
		if not mesh:
			continue
		if not size.has(mesh):
			size[mesh] = mesh.get_faces().size() / 3
		var key := "%s/%s%s" % [mesh.resource_path.get_file().get_slice("::", 0), g.name.rstrip("0123456789"), "" if g.cast_shadow else " (no shadow)"]
		var row: Array = rows.get_or_add(key, [0, 0])
		var n: int = g.multimesh.instance_count if g is MultiMeshInstance3D else 1
		row[0] += n
		row[1] += n * size[mesh]
	var keys := rows.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return rows[a][1] > rows[b][1])
	for k: String in keys.slice(0, 22):
		print("CHECK heavy %8d tris in %4d  %s" % [rows[k][1], rows[k][0], k])


func _gpu() -> float:
	for i in 8:
		await get_tree().process_frame
	var sum := 0.0
	for i in 16:
		await RenderingServer.frame_post_draw
		sum += _ms()
	return sum / 16.0


## GPU time of the picture and of the mirror below the street.
func _ms() -> float:
	return RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()) + RenderingServer.viewport_get_measured_render_time_gpu(get_parent().mirror.get_viewport_rid()) / 2.0  # every second frame


func _process(dt: float) -> void:
	if not DisplayServer.window_can_draw():  # macOS stops drawing covered windows; drawing anyway lets checks run behind your other windows
		RenderingServer.force_draw(false, dt)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[args.find("--check") + 1]
	var only := args[args.find("--only") + 1].split(",") if "--only" in args else PackedStringArray()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var cam := Camera3D.new()
	add_child(cam)
	cam.current = true
	cam.far = 4000.0
	if "--size" in args:  # render at another screen's resolution, shown shrunk in this window
		var px := args[args.find("--size") + 1].split_floats("x")
		get_window().content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		get_window().content_scale_size = Vector2i(px[0], px[1])
		fit.call(Vector2i(px[0], px[1]))
	for v: Viewport in [get_viewport(), get_parent().mirror]:
		RenderingServer.viewport_set_measure_render_time(v.get_viewport_rid(), true)
	for i in 40:
		await get_tree().process_frame
	print("CHECK first frames after %.1f s" % (Time.get_ticks_msec() / 1000.0))
	if "--at" in args:  # one-off camera: x,y,z,tx,ty,tz,fov,hour
		var v := args[args.find("--at") + 1].split_floats(",")
		shots.append({"name": "at", "from": Vector3(v[0], v[1], v[2]), "to": Vector3(v[3], v[4], v[5]), "fov": v[6], "hour": v[7]})
		only.append("at")
	for s in shots:
		if not only.is_empty() and s.name not in only:
			continue
		set_hour.call(s.hour)
		cam.fov = s.fov
		cam.look_at_from_position(s.from, s.to)
		cam.reset_physics_interpolation()
		for i in SETTLE:
			await get_tree().process_frame
		var t0 := Time.get_ticks_usec()
		var gpu := 0.0
		for i in MEASURE:
			await RenderingServer.frame_post_draw
			gpu += _ms()
		var ms := (Time.get_ticks_usec() - t0) / 1000.0 / MEASURE
		var img := get_viewport().get_texture().get_image()
		var native := img.get_size()
		if "--size" in args:
			img.save_jpg(out.path_join(s.name + "_native.jpg"), 0.92)
		img.resize(1280, 1280 * native.y / native.x, Image.INTERPOLATE_LANCZOS)
		img.save_jpg(out.path_join(s.name + ".jpg"), 0.9)
		print("CHECK %-10s %5.1f ms  %4.0f fps  gpu %5.1f ms  draws %d  tris %.2fM  vram %d MB  output %dx%d at %.2f" % [
			s.name, ms, 1000.0 / ms, gpu / MEASURE,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1e6,
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED) / 1048576,
			native.x, native.y, get_viewport().scaling_3d_scale])
	if "--census" in args:
		_census()
	if "--perf" in args:  # profiles the last camera visited
		await _profile()
	print("CHECK done")
	get_parent().leave()
