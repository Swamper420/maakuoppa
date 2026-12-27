extends Node3D
signal uplink_fell()
signal depot_cut()
const Anchor := preload("anchor.gd")
var world: Node3D
var cradles: Array[Transform3D] = []
var _anchors: Array[Node3D] = []
var _cabinet: StaticBody3D
var _wood := StaticBody3D.new()
var _metal := StaticBody3D.new()
var _tower := Node3D.new()
var _tower_rest_xf := Transform3D.IDENTITY
var _tower_beacon: MeshInstance3D
var _tower_falling := false
var _tower_impacted := false
var _tower_fall_t := 0.0
var _tower_fall_dir := Vector3.FORWARD
var _cabin_light: OmniLight3D
var _wood_tex: ImageTexture
var _live_parts: Array[Node3D] = []
var _materials := {}
var _cabin_inv := Transform3D.IDENTITY
var _cabin_pos := Vector3.ZERO
var _stand_inv := Transform3D.IDENTITY
var _stand_pos := Vector3.ZERO
var _ready_floors := false

const TOWER_FALL_DURATION := 2.6
const IRON := Color("38434a")
const WOOD := Color("624532")
const CABIN_INTERIOR := Color("82684f")
const PAINT := Color("b45b2d")
const SNOW := Color("c9d6de")
const SIGNAL := Color("ff9f36")
const CHARGE_LAMP := Color("6ab4e8")
const OBSTACLE_RED := Color("b8221c")


func _plank_texture() -> ImageTexture:
	if _wood_tex != null:
		return _wood_tex
	var w := 128
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9417
	var board_shade: Array[float] = []
	for b in 8:
		board_shade.append(rng.randf_range(0.86, 1.12))
	for y in h:
		var board := y / 16
		var in_board := y % 16
		var seam := 0.52 if in_board == 0 else (0.78 if in_board == 1 or in_board == 15 else 1.0)
		var base := board_shade[board] * seam
		for x in w:
			var grain := 0.94 + 0.06 * sin(float(x) * 0.14 + float(board) * 2.1 + sin(float(y) * 0.35) * 1.4)
			var fine := rng.randf_range(0.95, 1.05)
			var v := clampf(base * grain * fine, 0.35, 1.0)
			img.set_pixel(x, y, Color(v, v * 0.97, v * 0.92, 1.0))
	img.generate_mipmaps()
	_wood_tex = ImageTexture.create_from_image(img)
	return _wood_tex


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.83
		if color == IRON:
			mat.metallic = 0.55
			mat.roughness = 0.48
		elif color == WOOD or color == CABIN_INTERIOR:
			mat.albedo_texture = _plank_texture()
			mat.uv1_triplanar = true
			mat.uv1_world_triplanar = true
			mat.uv1_scale = Vector3(0.55, 0.55, 0.55)
			mat.roughness = 0.92
		elif color == SIGNAL:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 1.8
		elif color == CHARGE_LAMP:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.9
		elif color == OBSTACLE_RED:
			mat.emission_enabled = true
			mat.emission = color
			mat.emission_energy_multiplier = 0.85
		_materials[color] = mat
	return _materials[color]


func _snow_mat() -> Material:
	var sm: Variant = world.snow_material() if world and world.has_method("snow_material") else null
	return sm if sm is Material else _material(SNOW)


func _snow_box_mesh(size: Vector3) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = size
	var arrays := box.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var colors := PackedColorArray()
	colors.resize(verts.size())
	colors.fill(Color(0.55, 0.0, 0.0, 0.15))
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func _snow_cap(parent: Node3D, at: Vector3, size: Vector3, basis_ := Basis.IDENTITY) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = _snow_box_mesh(size)
	piece.material_override = _snow_mat()
	piece.transform = Transform3D(basis_, at)
	piece.visibility_range_end = 200.0 if size.length() > 5.0 else 90.0
	parent.add_child(piece)
	return piece


func _part(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	piece.mesh = mesh
	piece.material_override = _material(color)
	piece.position = at
	piece.visibility_range_end = 200.0 if size.length() > 5.0 else 90.0
	parent.add_child(piece)
	return piece


# A bright band around all four sides identifies the live targets from any approach.
func _target(body: Anchor, size: Vector3) -> Node3D:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	_part(body, Vector3.ZERO, size, IRON)
	_part(body, Vector3.UP * size.y * 0.23, Vector3(size.x + .02, .23, size.z + .02), PAINT)
	_snow_cap(body, Vector3.UP * size.y * 0.5, Vector3(size.x + .07, .065, size.z + .07))
	var live := Node3D.new()
	body.add_child(live)
	_live_parts.append(live)
	_part(live, Vector3.UP * size.y * 0.23, Vector3(size.x + .04, .06, size.z + .04), SIGNAL)
	body.broke.connect(live.hide)
	return live


func _collide_box(site: StringName, at: Vector3, size: Vector3, see := 0.0) -> Transform3D:
	var frame: Transform3D = world.site(site) * Transform3D(Basis.IDENTITY, at)
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.transform = frame
	_wood.add_child(node)
	world.nav.add_box(frame, size, see)
	return frame


func _box(site: StringName, at: Vector3, size: Vector3, see := 0.0) -> void:
	var frame := _collide_box(site, at, size, see)
	var color := IRON if site == &"mast" else (SNOW if at.y == 2.6 else WOOD)
	_part(self, frame.origin, size, color).basis = frame.basis


func _build_cabin(cabin_xf: Transform3D) -> void:
	# Keep full solid collision and nav boxes; doorway at -Z (x in -0.5..0.5) stays open.
	_collide_box(&"cabin", Vector3(0, 0.03, 0), Vector3(5.2, 0.06, 4.8))
	_collide_box(&"cabin", Vector3(-1.95, 0.36, 0.4), Vector3(0.75, 0.72, 1.4))
	_collide_box(&"cabin", Vector3(0, 1.2, 2.5), Vector3(5.6, 2.4, 0.2))
	_collide_box(&"cabin", Vector3(-2.7, 1.2, 0), Vector3(0.2, 2.4, 5.0))
	_collide_box(&"cabin", Vector3(2.7, 1.2, 0), Vector3(0.2, 2.4, 5.0))
	_collide_box(&"cabin", Vector3(-1.6, 1.2, -2.5), Vector3(2.2, 2.4, 0.2))
	_collide_box(&"cabin", Vector3(1.6, 1.2, -2.5), Vector3(2.2, 2.4, 0.2))
	var roof_xf := _collide_box(&"cabin", Vector3(0, 2.6, 0), Vector3(6.4, 0.3, 6.0))
	_snow_cap(self, roof_xf.origin, Vector3(6.4, 0.3, 6.0), roof_xf.basis)

	# Exterior timber shell with west & east window openings (z in -0.4..0.8, y in 1.0..1.84) and mullions.
	var ext_st := SurfaceTool.new()
	ext_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(ext_st, Vector3(0, 1.2, 2.5), Vector3(5.6, 2.4, 0.2))
	_append_box(ext_st, Vector3(-1.6, 1.2, -2.5), Vector3(2.2, 2.4, 0.2))
	_append_box(ext_st, Vector3(1.6, 1.2, -2.5), Vector3(2.2, 2.4, 0.2))
	_append_box(ext_st, Vector3(0, 2.28, -2.5), Vector3(1.0, 0.24, 0.2))
	_append_box(ext_st, Vector3(0, 2.42, 0), Vector3(6.2, 0.08, 5.8))
	for sx: float in [-1.0, 1.0]:
		var x := sx * 2.7
		_append_box(ext_st, Vector3(x, 0.5, 0.0), Vector3(0.2, 1.0, 5.0))
		_append_box(ext_st, Vector3(x, 2.12, 0.0), Vector3(0.2, 0.56, 5.0))
		_append_box(ext_st, Vector3(x, 1.42, -1.45), Vector3(0.2, 0.84, 2.1))
		_append_box(ext_st, Vector3(x, 1.42, 1.65), Vector3(0.2, 0.84, 1.7))
		# Window sill and cross mullions.
		_append_box(ext_st, Vector3(sx * 2.66, 0.99, 0.2), Vector3(0.28, 0.06, 1.26))
		_append_box(ext_st, Vector3(x, 1.42, 0.2), Vector3(0.06, 0.84, 0.05))
		_append_box(ext_st, Vector3(x, 1.42, 0.2), Vector3(0.06, 0.05, 1.2))
	var ext_mi := MeshInstance3D.new()
	ext_mi.name = "CabinExterior"
	ext_mi.mesh = ext_st.commit()
	ext_mi.material_override = _material(WOOD)
	ext_mi.transform = cabin_xf
	ext_mi.visibility_range_end = 200.0
	add_child(ext_mi)

	# Lighter weathered interior timber lining, floor, and table for nocturnal VR readability.
	var int_st := SurfaceTool.new()
	int_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(int_st, Vector3(0, 0.03, 0), Vector3(5.2, 0.06, 4.8))
	_append_box(int_st, Vector3(-1.95, 0.36, 0.4), Vector3(0.75, 0.72, 1.4))
	_append_box(int_st, Vector3(0, 1.22, 2.39), Vector3(5.18, 2.32, 0.02))
	_append_box(int_st, Vector3(-1.55, 1.22, -2.39), Vector3(2.08, 2.32, 0.02))
	_append_box(int_st, Vector3(1.55, 1.22, -2.39), Vector3(2.08, 2.32, 0.02))
	for sx: float in [-1.0, 1.0]:
		var xi := sx * 2.59
		_append_box(int_st, Vector3(xi, 0.51, 0.0), Vector3(0.02, 0.98, 4.78))
		_append_box(int_st, Vector3(xi, 2.11, 0.0), Vector3(0.02, 0.54, 4.78))
		_append_box(int_st, Vector3(xi, 1.42, -1.40), Vector3(0.02, 0.84, 2.00))
		_append_box(int_st, Vector3(xi, 1.42, 1.60), Vector3(0.02, 0.84, 1.60))
	var int_mi := MeshInstance3D.new()
	int_mi.name = "CabinInterior"
	int_mi.mesh = int_st.commit()
	int_mi.material_override = _material(CABIN_INTERIOR)
	int_mi.transform = cabin_xf
	int_mi.visibility_range_end = 90.0
	add_child(int_mi)

	# Subtle shadowless moon-bounce fill, active only while near the cabin.
	_cabin_light = OmniLight3D.new()
	_cabin_light.name = "CabinMoonBounce"
	_cabin_light.transform = cabin_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.55, 0.0))
	_cabin_light.light_color = Color(0.62, 0.74, 0.92)
	_cabin_light.light_energy = 0.30
	_cabin_light.omni_range = 7.5
	_cabin_light.omni_attenuation = 0.85
	_cabin_light.shadow_enabled = false
	_cabin_light.visible = false
	add_child(_cabin_light)


func _build_relay_mast() -> void:
	var mast_xf := _collide_box(&"mast", Vector3(0, 20, 0), Vector3(0.8, 40, 0.8), 0.5)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four corner legs of the 40 m lattice mast.
	for sx: float in [-0.34, 0.34]:
		for sz: float in [-0.34, 0.34]:
			_append_box(st, Vector3(sx, 20.0, sz), Vector3(0.10, 40.0, 0.10))
	# Horizontal struts and diagonal cross-braces in 10 bays (4 m each).
	var bay_h := 4.0
	var span := 0.68
	var diag_len := sqrt(bay_h * bay_h + span * span)
	var diag_ang := atan2(span, bay_h)
	for i in 10:
		var y_top := (i + 1) * bay_h
		var y_mid := (i + 0.5) * bay_h
		for s: float in [-0.34, 0.34]:
			_append_box(st, Vector3(0.0, y_top, s), Vector3(0.76, 0.07, 0.07))
			_append_box(st, Vector3(s, y_top, 0.0), Vector3(0.07, 0.07, 0.76))
		var tilt := diag_ang if i % 2 == 0 else -diag_ang
		_append_box_xf(st, Transform3D(Basis(Vector3.BACK, tilt), Vector3(0.0, y_mid, 0.34)), Vector3(0.05, diag_len, 0.05))
		_append_box_xf(st, Transform3D(Basis(Vector3.BACK, -tilt), Vector3(0.0, y_mid, -0.34)), Vector3(0.05, diag_len, 0.05))
		_append_box_xf(st, Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0.34, y_mid, 0.0)), Vector3(0.05, diag_len, 0.05))
		_append_box_xf(st, Transform3D(Basis(Vector3.RIGHT, -tilt), Vector3(-0.34, y_mid, 0.0)), Vector3(0.05, diag_len, 0.05))
	# Antenna crossbars near the top.
	_append_box(st, Vector3(0.0, 36.0, 0.0), Vector3(2.2, 0.08, 0.08))
	_append_box(st, Vector3(0.0, 39.0, 0.0), Vector3(0.08, 0.08, 2.2))
	var mast_mi := MeshInstance3D.new()
	mast_mi.name = "RelayMast"
	mast_mi.mesh = st.commit()
	mast_mi.material_override = _material(IRON)
	mast_mi.transform = mast_xf * Transform3D(Basis.IDENTITY, Vector3(0, -20, 0))
	mast_mi.visibility_range_end = 260.0
	add_child(mast_mi)

	var beacon := _part(self, mast_xf * Vector3(0, 20.22, 0), Vector3(0.22, 0.28, 0.22), OBSTACLE_RED)
	beacon.name = "RelayMastBeacon"
	beacon.basis = mast_xf.basis
	beacon.visibility_range_end = 260.0


func build() -> void:
	_wood.collision_layer = Defs.L_WORLD
	_wood.collision_mask = 0
	_wood.set_meta("surface", &"wood")
	add_child(_wood)
	_metal.collision_layer = Defs.L_WORLD
	_metal.collision_mask = 0
	_metal.set_meta("surface", &"rock")
	add_child(_metal)
	var cabin_xf: Transform3D = world.site(&"cabin")
	_cabin_pos = cabin_xf.origin
	_cabin_inv = cabin_xf.affine_inverse()
	var stand_xf: Transform3D = world.site(&"stand")
	_stand_pos = stand_xf.origin
	_stand_inv = stand_xf.affine_inverse()
	_ready_floors = true
	set_process(false)
	_build_cabin(cabin_xf)
	_build_relay_mast()
	_box(&"stand", Vector3(0, 4, 0), Vector3(2, .2, 2))
	for x in [-.82, .82]:
		for z in [-.82, .82]:
			_box(&"stand", Vector3(x, 1.95, z), Vector3(.14, 4, .14))
	_tower_rest_xf = world.site(&"uplink")
	_tower.transform = _tower_rest_xf
	add_child(_tower)
	_part(_tower, Vector3(0, 9, 0), Vector3(.55, 18, .55), IRON)
	for y in [13, 15, 17]:
		_part(_tower, Vector3(0, y, 0), Vector3(3.2, .15, .16), PAINT)
	_tower_beacon = _part(_tower, Vector3(0, 18, 0), Vector3(.35, .28, .35), SIGNAL)
	for i in 3:
		var anchor := Anchor.new()
		# Two well-placed basic bolts per anchor fit in the starting quiver.
		anchor.setup(&"anchor", 105, 1.0)
		var turn := TAU * i / 3
		anchor.position = _tower_rest_xf * Vector3(sin(turn) * 11, 0, cos(turn) * 11)
		anchor.position.y = world.ground_height(anchor.position.x, anchor.position.z) + .43
		add_child(anchor)
		var live := _target(anchor, Vector3(.85, .95, .85))
		var wire := _tower_rest_xf * Vector3(0, 13, 0) - anchor.position
		_part(live, wire * .5, Vector3(.046, .046, wire.length()), IRON).basis = Basis.looking_at(wire)
		_anchors.append(anchor)
		anchor.broke.connect(func() -> void:
			if uplink_anchors_left() == 0:
				_start_tower_fall(anchor.global_position)
				uplink_fell.emit())
	_cabinet = Anchor.new()
	(_cabinet as Anchor).setup(&"cabinet", 135, .8)
	_cabinet.transform = world.site(&"depot") * Transform3D(Basis(Vector3.UP, .7), Vector3(4.6, 0, -4.4))
	_cabinet.position.y = world.ground_height(_cabinet.position.x, _cabinet.position.z) + .7
	add_child(_cabinet)
	_target(_cabinet, Vector3(.95, 1.5, .62))
	for i in 5:
		_part(_cabinet, Vector3(0, -.06 - .07 * i, .32), Vector3(.64, .035, .06), Color("171f23"))
	(_cabinet as Anchor).broke.connect(depot_cut.emit)
	_build_cradles()


func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	_append_box_xf(st, Transform3D(Basis.IDENTITY, center), size)


func _append_box_xf(st: SurfaceTool, xf: Transform3D, size: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	st.append_from(box, 0, xf)


func _start_tower_fall(last_anchor_pos: Vector3) -> void:
	var local_anchor := _tower_rest_xf.affine_inverse() * last_anchor_pos
	var away := Vector3(-local_anchor.x, 0.0, -local_anchor.z)
	_tower_fall_dir = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
	_tower_falling = true
	_tower_impacted = false
	_tower_fall_t = 0.0
	set_process(true)


func _process(delta: float) -> void:
	if not _tower_falling:
		set_process(false)
		return
	_tower_fall_t += delta
	var u := clampf(_tower_fall_t / TOWER_FALL_DURATION, 0.0, 1.0)
	var hit_u := 0.90
	var tilt: float
	if u < hit_u:
		tilt = PI * 0.495 * pow(u / hit_u, 2.35)
	else:
		var bounce := sin(((u - hit_u) / (1.0 - hit_u)) * PI)
		tilt = PI * 0.495 - bounce * 0.035
	var axis := Vector3.UP.cross(_tower_fall_dir).normalized()
	_tower.transform = _tower_rest_xf * Transform3D(Basis(axis, tilt), Vector3(0.0, 0.28 * sin(tilt), 0.0))
	if u >= hit_u and not _tower_impacted:
		_tower_impacted = true
		if _tower_beacon:
			_tower_beacon.hide()
		var fall_world := (_tower_rest_xf.basis * _tower_fall_dir).normalized()
		var mid := _tower_rest_xf.origin + fall_world * 10.0
		mid.y = world.ground_height(mid.x, mid.z)
		for dist: float in [5.0, 10.0, 14.5, 18.0]:
			var at := _tower_rest_xf.origin + fall_world * dist
			at.y = world.ground_height(at.x, at.z)
			Game.ask(Game.atmosphere, &"powder", [at, Vector3(0.0, 2.6, 0.0) + fall_world * 1.4, 1.8])
			Game.ask(Game.atmosphere, &"stamp", [at, 1.4, 0.22, fall_world])
		Events.noise.emit(mid, 45.0, &"site_broke")
		Game.ask(Game.audio, &"play", [&"machine/crash", mid, 1.5, 0.72])
		Game.ask(Game.audio, &"play", [&"forest/ice_boom", mid, 0.0, 0.88])
	if u >= 1.0:
		_tower_falling = false
		set_process(false)


func _build_cradles() -> void:
	var depot_xf: Transform3D = world.site(&"depot")
	var bases: Array[Transform3D] = []
	for i in 4:
		var ground_pos: Vector3 = depot_xf * Vector3(-6 + i * 4, 0, 0)
		ground_pos.y = world.ground_height(ground_pos.x, ground_pos.z)
		var base_xf := Transform3D(depot_xf.basis, ground_pos)
		bases.append(base_xf)
		cradles.append(Transform3D(depot_xf.basis, ground_pos + Vector3.UP * 0.5))
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(2.3, 0.24, 2.3)
		cs.shape = shape
		cs.transform = base_xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.12, 0))
		_metal.add_child(cs)

	var frame_st := SurfaceTool.new()
	frame_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(frame_st, Vector3(0, 0.04, 0), Vector3(2.35, 0.14, 2.35))
	for sx: float in [-0.82, 0.82]:
		_append_box(frame_st, Vector3(sx, 0.20, 0), Vector3(0.18, 0.22, 1.95))
	for sz: float in [-0.82, 0.82]:
		_append_box(frame_st, Vector3(0, 0.16, sz), Vector3(1.80, 0.12, 0.16))
	_append_box(frame_st, Vector3(0, 0.14, 0), Vector3(0.76, 0.07, 0.76))
	for sx: float in [-1.04, 1.04]:
		for sz: float in [-1.04, 1.04]:
			_append_box(frame_st, Vector3(sx, 0.26, sz), Vector3(0.09, 0.34, 0.09))
	_append_box(frame_st, Vector3(0, 0.10, 1.18), Vector3(0.20, 0.10, 0.36))
	var frame_mesh := frame_st.commit()

	var frames_mm := MultiMesh.new()
	frames_mm.transform_format = MultiMesh.TRANSFORM_3D
	frames_mm.mesh = frame_mesh
	frames_mm.instance_count = bases.size()
	for i in bases.size():
		frames_mm.set_instance_transform(i, bases[i])
	var frames_mmi := MultiMeshInstance3D.new()
	frames_mmi.name = "DepotCradles"
	frames_mmi.multimesh = frames_mm
	frames_mmi.material_override = _material(IRON)
	frames_mmi.visibility_range_end = 140.0
	add_child(frames_mmi)

	var lamp_st := SurfaceTool.new()
	lamp_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(lamp_st, Vector3(0, 0.23, -0.92), Vector3(0.32, 0.035, 0.045))
	_append_box(lamp_st, Vector3(1.04, 0.45, -1.04), Vector3(0.11, 0.045, 0.11))
	var lamp_mesh := lamp_st.commit()

	var lamps_mm := MultiMesh.new()
	lamps_mm.transform_format = MultiMesh.TRANSFORM_3D
	lamps_mm.mesh = lamp_mesh
	lamps_mm.instance_count = bases.size()
	for i in bases.size():
		lamps_mm.set_instance_transform(i, bases[i])
	var lamps_mmi := MultiMeshInstance3D.new()
	lamps_mmi.name = "DepotCradleLamps"
	lamps_mmi.multimesh = lamps_mm
	lamps_mmi.material_override = _material(CHARGE_LAMP)
	lamps_mmi.visibility_range_end = 140.0
	add_child(lamps_mmi)
	_live_parts.append(lamps_mmi)
	(_cabinet as Anchor).broke.connect(lamps_mmi.hide)


func follow(eye: Vector3) -> void:
	if _cabin_light:
		_cabin_light.visible = eye.distance_squared_to(_cabin_pos) < 400.0


func floor_under(pos: Vector3) -> StringName:
	if not _ready_floors:
		return &""
	if absf(pos.x - _cabin_pos.x) < 4.5 and absf(pos.z - _cabin_pos.z) < 4.5:
		var c := _cabin_inv * pos
		if absf(c.x) <= 2.75 and absf(c.z) <= 2.55 and c.y >= -0.6 and c.y <= 2.2:
			return &"wood"
	if absf(pos.x - _stand_pos.x) < 3.0 and absf(pos.z - _stand_pos.z) < 3.0:
		var s := _stand_inv * pos
		if absf(s.x) <= 1.05 and absf(s.z) <= 1.05 and s.y >= 3.7 and s.y <= 4.8:
			return &"wood"
	return &""


func mast_cabinet_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 3:
		out.append(world.site(&"mast") * Transform3D(Basis.IDENTITY, Vector3(-2 + i * .85, 1.2, -2)))
	return out


func uplink_anchor(i: int) -> Node3D:
	return _anchors[i] if i >= 0 and i < _anchors.size() else null


func uplink_anchors_left() -> int:
	return _anchors.filter(func(a: Node3D) -> bool: return not a.broken).size()


func depot_cabinet() -> Node3D:
	return _cabinet


func repair() -> void:
	_tower_falling = false
	_tower_impacted = false
	_tower_fall_t = 0.0
	set_process(false)
	_tower.transform = _tower_rest_xf
	_tower.show()
	if _tower_beacon:
		_tower_beacon.show()
	for part in _live_parts:
		part.show()
	for a in _anchors:
		a.repair()
	(_cabinet as Anchor).repair()
