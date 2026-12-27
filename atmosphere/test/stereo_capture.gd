extends CompositorEffect
## Test only: dumps both eyes' HDR colour buffers. Root viewport screenshots are black under OpenXR.
## tools: python3 atmosphere/tools/stereo_png.py dump.bin out.png
var path := ""
var want := false


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT


func _render_callback(_type: int, rd_: RenderData) -> void:
	if not want:
		return
	want = false
	var b := rd_.get_render_scene_buffers() as RenderSceneBuffersRD
	var rd := RenderingServer.get_rendering_device()
	var tex := b.get_color_texture()
	var size := b.get_internal_size()
	var n := b.get_view_count()
	var f := RDTextureFormat.new()
	f.format = RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT
	f.width = size.x * n
	f.height = size.y
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
	var out := rd.texture_create(f, RDTextureView.new())
	var sh := rd.shader_create_from_spirv(load("res://atmosphere/test/stereo_copy.glsl").get_spirv())
	var u := RDUniform.new()
	u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	u.add_id(rd.sampler_create(RDSamplerState.new()))
	u.add_id(tex)
	var u2 := RDUniform.new()
	u2.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	u2.binding = 1
	u2.add_id(out)
	var us := rd.uniform_set_create([u, u2], sh, 0)
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, rd.compute_pipeline_create(sh))
	rd.compute_list_bind_uniform_set(cl, us, 0)
	rd.compute_list_dispatch(cl, (size.x * n + 7) / 8, (size.y + 7) / 8, 1)
	rd.compute_list_end()
	var data := rd.texture_get_data(out, 0)
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_32(size.x * n)
	file.store_32(size.y)
	file.store_buffer(data)
	print("STEREO %s %s views %d" % [path, size, n])
