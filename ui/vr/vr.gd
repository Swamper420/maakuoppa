extends Node3D
## VR host of the menu: curved panel, a laser from either hand, fingertip, stick scrolling. Reads poses and buttons straight from
## the XR trackers, so it works with any player rig, or none, and while the game is paused.

const Look := preload("res://ui/look.gd")
const Widget := preload("res://ui/widgets/widget.gd")
const Bindings := preload("res://ui/bindings.gd")
const PX := Vector2i(1600, 900)
const DENSITY := 1.5
const WIDTH_PER_M := 1.16       # panel width per metre of distance: the menu fills the same angle at any distance
const CURVE := 2.4
const HANDS: Array[StringName] = [&"left_hand", &"right_hand"]

static var simulated := {}      # hand -> {pose: Transform3D, trigger: float, stick: Vector2, back: bool}, for tests

var menu: Control
var vp: SubViewport
var panel: MeshInstance3D
var mat: ShaderMaterial
var width := 2.0
var height := 1.1
var radius := 4.0
var active := 1
var open := false
var hands: Array = []
var _placed_eye := Vector3.ZERO
var _away := 0.0
var _goal := Transform3D()
var _gliding := false
var _press_px := Vector2.ZERO
var _last_px := Vector2(-1, -1)
var _down := false
var _hover: Control
var _alpha := 0.0


static func tracker(hand: int) -> XRPositionalTracker:
	return XRServer.get_tracker(HANDS[hand]) as XRPositionalTracker


static func button(hand: int, action: String) -> bool:
	var t := tracker(hand)
	var v: Variant = t.get_input(action) if t else null
	return v is bool and v


static func pulse(hand: int, strength: float, secs: float) -> void:
	if not Game.xr_active or not Settings.value("ctl/haptics"):
		return
	var xr := XRServer.primary_interface
	if xr:
		xr.trigger_haptic_pulse("haptic", HANDS[hand], 0.0, strength * float(Settings.value("ctl/haptics_strength")), secs, 0.0)


static func camera(from: Node) -> Camera3D:
	var c: Camera3D = Game.ask(Game.player, &"camera")
	return c if c and c.is_inside_tree() else from.get_viewport().get_camera_3d()


func setup(m: Control, viewport: SubViewport) -> void:
	menu = m
	vp = viewport
	top_level = true
	mat = ShaderMaterial.new()
	mat.shader = preload("res://ui/vr/panel.gdshader")
	mat.set_shader_parameter("tex", vp.get_texture())
	mat.render_priority = 100
	panel = _mesh(mat)
	for i in 2:
		var lm := ShaderMaterial.new()
		lm.shader = preload("res://ui/vr/laser.gdshader")
		lm.render_priority = 101
		var laser := _mesh(lm)
		laser.mesh = _laser_mesh()
		var dm := ShaderMaterial.new()
		dm.shader = preload("res://ui/vr/dot.gdshader")
		dm.render_priority = 102
		var dot := _mesh(dm)
		var q := QuadMesh.new()
		q.size = Vector2.ONE * 0.013
		dot.mesh = q
		hands.append({laser = laser, dot = dot, pose = Transform3D(), valid = false, trigger = true, value = 0.0, stick = Vector2.ZERO, back = false, was_back = true,
			poke = false, poke_ready = false})
	active = int(Settings.value("vr/dominant_hand"))
	Settings.watch("ui/menu_distance", self, func(_v: Variant) -> void:
		if open: recenter(false))
	_rebuild(1.6)
	visible = false
	set_process(false)


func _mesh(m: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	add_child(n)
	return n


## Two crossed ribbons, 1 m long along -Z.
func _laser_mesh() -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 2:
		var s := Vector3(0.0012, 0, 0) if k == 0 else Vector3(0, 0.0012, 0)
		var v := [-s, s, s + Vector3(0, 0, -1), -s + Vector3(0, 0, -1)]
		var uv := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
		for i in [0, 1, 2, 0, 2, 3]:
			st.set_uv(uv[i])
			st.add_vertex(v[i])
	return st.commit()


func _rebuild(dist: float) -> void:
	width = WIDTH_PER_M * dist
	height = width * PX.y / PX.x
	radius = maxf(dist * CURVE, width * 0.7)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 28
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var p := func(u: float, y: float) -> Array:
			var a := (u - 0.5) * width / radius
			return [Vector3(sin(a) * radius, y * height, radius * (1.0 - cos(a))), Vector2(u, 0.5 - y)]
		# clockwise seen from +Z, where the reader is: text is never mirrored
		for v: Array in [p.call(u0, 0.5), p.call(u1, 0.5), p.call(u1, -0.5), p.call(u0, 0.5), p.call(u1, -0.5), p.call(u0, -0.5)]:
			st.set_uv(v[1])
			st.add_vertex(v[0])
	panel.mesh = st.commit()


func show_panel() -> void:
	if open:
		return
	open = true
	visible = true
	_alpha = 0.0
	set_process(true)
	recenter(true)
	for h in hands:              # a trigger that was already held does not click
		h.trigger = true
		h.was_back = true


func hide_panel() -> void:
	_release()
	open = false
	visible = false
	set_process(false)


## The panel without hands: a card that is only read, and faded from outside.
func linger() -> void:
	visible = true
	for h in hands:
		h.laser.visible = false
		h.dot.visible = false


func fade_card(a: float) -> void:
	mat.set_shader_parameter("fade", a)


func recenter(instant := true) -> void:
	var cam := camera(self)
	if cam == null:
		return
	var t := cam.global_transform
	var fwd := -t.basis.z
	if Vector2(fwd.x, fwd.z).length() < 0.25:        # looking straight up or down: the top of the head points the way
		fwd = t.basis.y * (1.0 if fwd.y < 0.0 else -1.0)
	fwd.y = 0.0
	fwd = fwd.normalized()
	var want: float = float(Settings.value("ui/menu_distance"))
	var dist := want
	var space := get_world_3d().direct_space_state
	if space:                    # never inside a wall or a trunk: nearer, and smaller to match
		for off in [0.0, -0.3, 0.3]:
			var d := fwd.rotated(Vector3.UP, off)
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(t.origin, t.origin + d * (want + 0.3), Defs.L_SOLID))
			if hit:
				dist = minf(dist, maxf(0.7, t.origin.distance_to(hit.position) * cos(off) - 0.12))
	_rebuild(dist)
	var pos := t.origin + fwd * dist + Vector3.DOWN * 0.08 * dist
	# lying on the belly the lower half would be under the snow
	if not Game.ask(Game.camp, &"inside", [t.origin], false):
		var g: float = Game.ask(Game.world, &"ground_height", [pos.x, pos.z], -INF)
		pos.y = maxf(pos.y, minf(g + height * 0.5 + 0.05, t.origin.y + 0.75 * dist))
	_goal = Transform3D(Basis.looking_at(pos - t.origin, Vector3.UP), pos)
	_placed_eye = t.origin
	_away = 0.0
	_gliding = not instant and not Settings.value("access/reduce_motion")
	if not _gliding:
		panel.global_transform = _goal


## The panel stays where it was put. It comes along only after the head has clearly left it.
func _follow(delta: float) -> void:
	var cam := camera(self)
	if cam == null:
		return
	var c := cam.global_transform
	var moved := c.origin - _placed_eye
	if moved.length() > 4.0:     # teleported
		recenter(true)
	else:
		var to := _goal.origin - c.origin
		var f := -c.basis.z
		var ang := absf(Vector2(f.x, f.z).angle_to(Vector2(to.x, to.z)))
		if ang > 1.05 or absf(moved.y) > 0.35 or Vector2(moved.x, moved.z).length() > 0.7:
			_away += delta
			if _away > 0.6 and not _down:
				recenter(_alpha < 0.99 or moved.y > 0.8)
		else:
			_away = 0.0
	if _gliding:
		panel.global_transform = panel.global_transform.interpolate_with(_goal, 1.0 - exp(-7.0 * delta))
		if panel.global_position.distance_to(_goal.origin) < 0.004:
			_gliding = false


# ---------------------------------------------------------------- pointers

func _read(hand: int, d: Dictionary, delta: float) -> void:
	d.valid = false
	if simulated.has(hand):
		var s: Dictionary = simulated[hand]
		d.pose = s.pose
		d.valid = true
		d.value = s.get("trigger", 0.0)
		d.stick = s.get("stick", Vector2.ZERO)
		d.back = s.get("back", false)
		return
	var t := tracker(hand)
	if t == null:
		return
	var p := t.get_pose("aim") if t.has_pose("aim") else t.get_pose("default")
	if p == null or not p.has_tracking_data:
		return
	var raw := XRServer.world_origin * p.get_adjusted_transform()
	d.valid = true
	# steady aim: heavy smoothing for tremor, none for real movement
	var q := raw.basis.get_rotation_quaternion()
	if d.has("q"):
		var k := clampf(d.q.angle_to(q) / 0.05, 0.12, 1.0)
		q = d.q.slerp(q, 1.0 - pow(1.0 - k, delta * 90.0))
	d.q = q
	d.pose = Transform3D(Basis(q), raw.origin)
	var v: Variant = t.get_input("trigger")
	d.value = float(v) if v is float else (1.0 if v is bool and v else 0.0)
	if t.get_input("trigger_click") is bool and t.get_input("trigger_click"):
		d.value = 1.0
	var st: Variant = t.get_input("primary")
	d.stick = st if st is Vector2 else Vector2.ZERO
	d.back = button(hand, "by_button")


## Ray against the curved panel: {uv, dist, pos, normal} or {}.
func ray_uv(xf: Transform3D) -> Dictionary:
	var inv := panel.global_transform.affine_inverse()
	var o := inv * xf.origin
	var d := (inv.basis * -xf.basis.z).normalized()
	var p := Vector2(o.x, o.z - radius)
	var v := Vector2(d.x, d.z)
	var a := v.length_squared()
	if a < 1e-6:
		return {}
	var b := p.dot(v)
	var disc := b * b - a * (p.length_squared() - radius * radius)
	if disc < 0.0:
		return {}
	for t: float in [(-b - sqrt(disc)) / a, (-b + sqrt(disc)) / a]:
		var h := o + d * t
		if t <= 0.0 or h.z > radius:
			continue
		var uv := Vector2(atan2(h.x, radius - h.z) * radius / width + 0.5, 0.5 - h.y / height)
		if Rect2(-0.01, -0.01, 1.02, 1.02).has_point(uv):
			return {uv = uv, dist = t, pos = panel.global_transform * h, normal = panel.global_basis * Vector3(-h.x, 0, radius - h.z).normalized()}
	return {}


func _tip(i: int) -> Vector3:
	var x: Transform3D = hands[i].pose
	return x.origin - x.basis.z * 0.05


func _process(delta: float) -> void:
	_alpha = move_toward(_alpha, 1.0, delta * 6.0)
	mat.set_shader_parameter("fade", _alpha)
	_follow(delta)
	for i in 2:
		_read(i, hands[i], delta)
	if menu.capture.is_valid():
		_capture()
		return
	for i in 2:                  # the other hand takes over by pulling its trigger
		if i != active and hands[i].valid and not _down and (hands[i].value > 0.6 or not hands[active].valid):
			active = i
	var poked := _poke(0) or _poke(1)
	for i in 2:
		var h: Dictionary = hands[i]
		var hit := ray_uv(h.pose) if h.valid and i == active and not poked else {}
		var on := not hit.is_empty()
		h.laser.visible = on
		h.dot.visible = on
		var pressed: bool = h.value > (0.4 if h.trigger else 0.65)
		if on:
			h.laser.global_transform = Transform3D(h.pose.basis.orthonormalized().scaled_local(Vector3(1, 1, hit.dist)), h.pose.origin)
			h.dot.global_transform = Transform3D(Basis.looking_at(-hit.normal, Vector3.UP), hit.pos + hit.normal * 0.003)
			(h.dot.material_override as ShaderMaterial).set_shader_parameter("press", 1.0 if _down else 0.0)
			_point(hit.uv, pressed, h.trigger, i)
		elif i == active and not poked and _down and not pressed:
			_release()
		h.trigger = pressed
	for i in 2:
		var h: Dictionary = hands[i]
		if not h.valid:
			continue
		if absf(h.stick.y) > 0.25:
			menu.scroll_by(-signf(h.stick.y) * h.stick.y * h.stick.y * 1500.0 * delta, true)
		if h.back and not h.was_back:
			menu.set_device("vr")
			menu.back()
		h.was_back = h.back


func _point(uv: Vector2, pressed: bool, was: bool, hand: int) -> void:
	menu.set_device("vr")
	var px := uv.clamp(Vector2.ZERO, Vector2.ONE) * Vector2(PX)
	if pressed and not was:
		_down = true
		_press_px = px
		_move(px)
		_button(px, true)
		pulse(hand, 0.4, 0.02)
	elif _down and not pressed:
		_button(_press_px if px.distance_to(_press_px) < 26.0 else px, false)
		_down = false
	elif _down:
		if px.distance_to(_press_px) > 16.0 or _last_px != _press_px:   # tremor does not turn a click into a drag
			_move(px)
	elif px.distance_to(_last_px) > 0.6:
		_move(px)
	var c := vp.gui_get_hovered_control()
	if c != _hover:
		_hover = c
		menu.touch()
		if c is Widget:
			pulse(hand, 0.15, 0.012)


func _move(px: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = px
	e.global_position = px
	e.relative = px - _last_px if _last_px.x >= 0 else Vector2.ZERO
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if _down else 0
	_last_px = px
	if _down: menu.touch()
	vp.push_input(e, true)


func _button(px: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = px
	e.global_position = px
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.pressed = down
	menu.touch()
	vp.push_input(e, true)


func _release() -> void:
	if _down:
		_down = false
		_button(_last_px, false)


## A fingertip on the panel, for menus within reach.
func _poke(i: int) -> bool:
	var h: Dictionary = hands[i]
	if not h.valid:
		return false
	var l := panel.global_transform.affine_inverse() * _tip(i)
	var uv := Vector2(atan2(l.x, radius - l.z) * radius / width + 0.5, 0.5 - l.y / height)
	var depth := radius - Vector2(l.x, radius - l.z).length()
	var near := Rect2(0, 0, 1, 1).has_point(uv) and depth < 0.06 and depth > -0.10
	if not near:
		if h.poke:
			_release()
			h.poke = false
		h.poke_ready = depth > 0.0
		return false
	if depth > 0.012:
		h.poke_ready = true
	var on: bool = h.poke_ready and depth < (0.014 if h.poke else 0.0)
	active = i
	_point(uv, on, h.poke, i)
	h.poke = on
	return true


func _capture() -> void:
	for h in hands:
		h.laser.visible = false
		h.dot.visible = false
	for i in 2:
		for b in Bindings.VR_CAPTURE:
			var on := button(i, b)
			var was: bool = hands[i].get("c_" + b, true)
			hands[i]["c_" + b] = on
			if on and not was:
				for h in hands:
					h.trigger = true
					h.was_back = true
					for c in Bindings.VR_CAPTURE: h.erase("c_" + c)
				menu.vr_captured(i, b)
				return
