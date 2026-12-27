extends SceneTree
## First half of the manual's line drawings: photographs of the real models as normals and as depth plus tone, for ink.py.
##   tools/run.sh --size 640x360 --script res://ui/tools/plates.gd -- --out=/abs/dir [--only=hunter_back]
## then  python ui/tools/ink.py /abs/dir ui/manual/plates

const SIZE := 2048
## name: [meshes, yaw, pitch of the camera in degrees (0 stands behind the machine, on +Z), {named points of the model}]
const FIGURES := {
	"hunter_back": [["res://machines/gen/hunter_0.res"], 28.0, 6.0,
		{umbilical = Vector3(0.115, 0.575, 0.165), optics = Vector3(0.05, 1.735, -0.10), antenna = Vector3(-0.135, 1.95, 0.135), dome = Vector3(0, 1.88, 0.03), door = Vector3(0.0, 1.37, 0.18)}],
	"bow": [["res://arms/assets/models/crossbow.res"], 62.0, 26.0, {string = Vector3(-0.21, 0.08, -0.445), groove = Vector3(0, 0.09, -0.20), trigger = Vector3(0, 0.035, -0.03)}],
	"drone": [["res://machines/gen/drone_0.res"], 215.0, -24.0, {rotor = Vector3(0, 0, 0), gimbal = Vector3(0, -0.17, -0.12)}],
}
const NORMALS := "shader_type spatial; render_mode unshaded, cull_disabled, fog_disabled; void fragment() { vec3 n = normalize(NORMAL); if (!FRONT_FACING) n = -n; ALBEDO = pow(n * 0.5 + 0.5, vec3(2.2)); }"
const DEPTH := "shader_type spatial; render_mode unshaded, cull_disabled, fog_disabled; uniform float near_z; uniform float span; void fragment() { float d = clamp((-VERTEX.z - near_z) / span, 0.0, 1.0); float a = floor(d * 255.0) / 255.0; ALBEDO = pow(vec3(a, fract(d * 255.0), dot(COLOR.rgb, vec3(0.33))), vec3(2.2)); }"

var _started := false


func _process(_d: float) -> bool:
	if not _started:
		_started = true
		_run()
	return false


func _run() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		args[a.trim_prefix("--").get_slice("=", 0)] = a.get_slice("=", 1)
	var out: String = args.out
	DirAccess.make_dir_recursive_absolute(out)
	var vp := SubViewport.new()
	vp.size = Vector2i(SIZE, SIZE)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_DISABLED
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	cam.make_current()
	var anchors := {}
	for name: String in FIGURES:
		if args.has("only") and args.only != name:
			continue
		var f: Array = FIGURES[name]
		var holder := Node3D.new()
		vp.add_child(holder)
		var box := AABB()
		for p: String in f[0]:
			if not ResourceLoader.exists(p):
				continue
			var mi := MeshInstance3D.new()
			mi.mesh = load(p)
			holder.add_child(mi)
			box = mi.mesh.get_aabb() if box.size == Vector3.ZERO else box.merge(mi.mesh.get_aabb())
		if holder.get_child_count() == 0:
			print("no model for ", name)
			holder.queue_free()
			continue
		if name == "bow":        # the ski is bent and the string hung by the shader of arms/
			box = AABB(Vector3(-0.44, -0.12, -0.60), Vector3(0.88, 0.30, 0.75))
		var b := Basis.from_euler(Vector3(deg_to_rad(-float(f[2])), deg_to_rad(float(f[1])), 0))
		var r := Rect2()
		for i in 8:
			var c := b.inverse() * (box.get_endpoint(i) - box.get_center())
			r = Rect2(Vector2(c.x, c.y), Vector2.ZERO) if i == 0 else r.expand(Vector2(c.x, c.y))
		cam.size = maxf(r.size.x, r.size.y) * 1.03
		cam.near = 0.05
		cam.far = 40.0
		var reach := box.size.length() * 0.5 + 0.1
		cam.global_transform = Transform3D(b, box.get_center() + b.z * (reach + 0.1) + b * Vector3(r.get_center().x, r.get_center().y, 0))
		var pts: Dictionary = f[3].duplicate()
		if name == "drone": pts.rotor = (load("res://machines/drone.gd") as GDScript).rotor(2) + Vector3(0, 0.02, 0)
		if name == "bow":
			var g: GDScript = load("res://arms/geo.gd")
			pts.merge({tip_l = g.tip(g.bend(0.0), -1.0), tip_r = g.tip(g.bend(0.0), 1.0), nock = g.nock(0.0)})
			pts.string = (pts.tip_l as Vector3).lerp(pts.nock, 0.5)
		for pass_: Array in [["n", NORMALS], ["d", DEPTH]]:
			var m := ShaderMaterial.new()
			m.shader = Shader.new()
			m.shader.code = pass_[1]
			if name == "bow":
				var own := (load("res://arms/shaders/bow.gdshader") as Shader).code
				var geo: GDScript = load("res://arms/geo.gd")
				m.shader.code = own.left(own.find("void fragment")).replace("shader_type spatial;", pass_[1].left(pass_[1].find("void fragment"))) + pass_[1].substr(pass_[1].find("void fragment"))
				var th: float = geo.bend(0.0)
				m.set_shader_parameter("theta", th)
				m.set_shader_parameter("tip_l", geo.tip(th, -1.0))
				m.set_shader_parameter("tip_r", geo.tip(th, 1.0))
				m.set_shader_parameter("nock", geo.nock(0.0))
			m.set_shader_parameter("near_z", 0.1)
			m.set_shader_parameter("span", reach * 2.0)
			for mi: MeshInstance3D in holder.get_children():
				mi.material_override = m
			for i in 4:
				await RenderingServer.frame_post_draw
			vp.get_texture().get_image().save_png("%s/%s_%s.png" % [out, name, pass_[0]])
		anchors[name] = {}
		for a: String in pts:
			var q := cam.unproject_position(pts[a]) / float(SIZE)
			anchors[name][a] = [q.x, q.y]
		print("plate ", name, " scale ", cam.size)
		holder.free()
	FileAccess.open(out + "/anchors.json", FileAccess.WRITE).store_string(JSON.stringify(anchors))
	quit()
