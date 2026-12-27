class_name MotionBlur extends CompositorEffect
## Runs shaders/motion_blur.glsl on the finished picture. Drawing without a graphics chip (tests) never gets here.

const SHUTTER := 1.0 / 120.0  ## seconds it is open

var dt := 1.0 / 60.0  ## length of this frame on screen
var _rd := RenderingServer.get_rendering_device()
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _was := Projection.IDENTITY
var _stood := Vector3.INF  ## where the camera was


## The part of a frame during which the shutter is open. Long frames move further, so it is smaller there.
static func share(seconds: float) -> float:
	return minf(SHUTTER / seconds, 1.0)


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	if not _rd:
		return
	_shader = _rd.shader_create_from_spirv(load("res://shaders/motion_blur.glsl").get_spirv())
	_pipeline = _rd.compute_pipeline_create(_shader)
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	s.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _rd.sampler_create(s)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _rd:
		for r in [_sampler, _shader]:  # the pipeline goes with its shader
			if r.is_valid():
				_rd.free_rid(r)


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	if not _rd or not buffers:
		return
	var size := buffers.get_internal_size()
	var scene := data.get_render_scene_data()
	var view := scene.get_cam_transform()
	var now := scene.get_cam_projection() * Projection(Transform3D(view.basis.orthonormalized().inverse(), Vector3.ZERO))
	var back := _was * now.inverse()
	_was = now
	var jump := _stood.distance_to(view.origin) > 4.0  # a cut to another place is not a movement
	_stood = view.origin
	if jump or size.x == 0 or size.y == 0:
		return
	if not buffers.has_texture("blur", "copy"):
		buffers.create_texture("blur", "copy", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
			RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var picture := buffers.get_color_layer(0)
	var copy := buffers.get_texture("blur", "copy")
	for pass_no in 2:
		var push := PackedFloat32Array()
		for c in 4:
			push.append_array([back[c].x, back[c].y, back[c].z, back[c].w])
		push.append_array([size.x, size.y, share(dt), 1.0 if pass_no else -float(Engine.get_frames_drawn() % 16)])
		var bytes := push.to_byte_array()
		var list := _rd.compute_list_begin()
		_rd.compute_list_bind_compute_pipeline(list, _pipeline)
		_rd.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, [
			_tex(0, copy if pass_no else picture), _tex(1, buffers.get_velocity_layer(0)), _tex(2, buffers.get_depth_layer(0)), _image(3, picture if pass_no else copy)]), 0)
		_rd.compute_list_set_push_constant(list, bytes, bytes.size())
		_rd.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
		_rd.compute_list_end()


func _tex(slot: int, what: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u.binding = slot
	u.add_id(_sampler)
	u.add_id(what)
	return u


func _image(slot: int, what: RID) -> RDUniform:
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u.binding = slot
	u.add_id(what)
	return u
