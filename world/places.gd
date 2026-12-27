extends Node3D
signal uplink_fell()
signal depot_cut()
const Anchor := preload("anchor.gd")
const Kit := preload("kit.gd")
const Sites := preload("sites.gd")
var world: Node3D
var cradles: Array[Transform3D] = []
var _anchors: Array[Node3D] = []
var _cabinet: StaticBody3D
var _wood := StaticBody3D.new()
var _metal := StaticBody3D.new()
var _tower := Node3D.new()
var _tower_body := StaticBody3D.new()
var _slack: Array[Node3D] = []               # cables on the ice, once their anchor is gone
var _tower_rest_xf := Transform3D.IDENTITY
var _tower_beacon: MeshInstance3D
var _tower_falling := false
var _tower_impacted := false
var _tower_fall_t := 0.0
var _tower_fall_dir := Vector3.FORWARD
var _cabin_light: OmniLight3D
var _live_parts: Array[Node3D] = []
var _materials := {}
var _cabin_inv := Transform3D.IDENTITY
var _cabin_pos := Vector3.ZERO
var _stand_inv := Transform3D.IDENTITY
var _stand_pos := Vector3.ZERO
var _ready_floors := false

const TOWER_FALL_DURATION := 2.6
const IRON := Color("38434a")
const PAINT := Color("b45b2d")
const SIGNAL := Color("ff9f36")
const CHARGE_LAMP := Color("6ab4e8")
const OBSTACLE_RED := Color("b8221c")


func _material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var mat := StandardMaterial3D.new()
		mat.albedo_color = color
		mat.roughness = 0.83
		if color == IRON:
			mat.metallic = 0.55
			mat.roughness = 0.48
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


func _piece(parent: Node3D, kit: Kit, reach := 200.0) -> MeshInstance3D:
	if DisplayServer.get_name() == "headless":
		return null
	var node := MeshInstance3D.new()
	node.mesh = kit.mesh()
	node.material_override = Kit.paint()
	node.visibility_range_end = reach
	parent.add_child(node)
	return node


## A lamp on a short stem, seen from every side, says that the thing is alive.
func _target(body: Anchor, size: Vector3, kit: Kit) -> Node3D:
	var collider := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	collider.shape = box
	body.add_child(collider)
	var top := size.y * .5
	var at := Vector3(-size.x * .5 + .13, top + .16, 0)
	kit.settle = 0.0
	kit.rod(Vector3(at.x, top - .02, 0), Vector3(at.x, top + .10, 0), .035, .035, Kit.METAL, Sites.STEEL, 6)
	kit.box(at + Vector3.UP * .095, Vector3(.17, .02, .17), Kit.METAL, Sites.DARK)
	for x: float in [-.07, .07]:
		for z: float in [-.07, .07]:
			kit.box(at + Vector3(x, .03, z), Vector3(.012, .12, .012), Kit.METAL, Sites.DARK)
	_piece(body, kit)
	var live := Node3D.new()
	body.add_child(live)
	_live_parts.append(live)
	_part(live, at + Vector3.UP * .03, Vector3(.115, .11, .115), SIGNAL).visibility_range_end = 200.0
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


func _build_cabin(cabin_xf: Transform3D) -> void:
	# Walls and table. The doorway at -Z (x in -0.5..0.5) stays open. sites.gd draws it all.
	_collide_box(&"cabin", Vector3(0, 0.03, 0), Vector3(5.2, 0.06, 4.8))
	_collide_box(&"cabin", Vector3(-1.95, 0.36, 0.4), Vector3(0.75, 0.72, 1.4))
	_collide_box(&"cabin", Vector3(0, 1.2, 2.5), Vector3(5.6, 2.4, 0.2))
	_collide_box(&"cabin", Vector3(-2.7, 1.2, 0), Vector3(0.2, 2.4, 5.0))
	_collide_box(&"cabin", Vector3(2.7, 1.2, 0), Vector3(0.2, 2.4, 5.0))
	_collide_box(&"cabin", Vector3(-1.6, 1.2, -2.5), Vector3(2.2, 2.4, 0.2))
	_collide_box(&"cabin", Vector3(1.6, 1.2, -2.5), Vector3(2.2, 2.4, 0.2))
	_collide_box(&"cabin", Vector3(0, 2.6, 0), Vector3(6.0, 0.3, 5.4))

	# Subtle shadowless moon-bounce fill, active only while near the cabin.
	_cabin_light = OmniLight3D.new()
	_cabin_light.name = "CabinMoonBounce"
	_cabin_light.transform = cabin_xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.55, 0.0))
	_cabin_light.light_color = Color(0.62, 0.74, 0.92)
	_cabin_light.light_energy = 0.55
	_cabin_light.omni_range = 7.5
	_cabin_light.omni_attenuation = 0.85
	_cabin_light.shadow_enabled = false
	_cabin_light.visible = false
	add_child(_cabin_light)


func _build_relay_mast() -> void:
	var mast_xf := _collide_box(&"mast", Vector3(0, 20, 0), Vector3(0.8, 40, 0.8), 0.5)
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
	_collide_box(&"stand", Vector3(0, 4, 0), Vector3(2, .2, 2))
	for x: float in [-.95, .95]:
		for z: float in [-.95, .95]:
			_collide_box(&"stand", Vector3(x, 1.95, z), Vector3(.2, 4, .2))
	_tower_rest_xf = world.site(&"uplink")
	_tower.transform = _tower_rest_xf
	add_child(_tower)
	_build_tower()
	for i in 3:
		var anchor := Anchor.new()
		# Two well-placed basic bolts per anchor fit in the starting quiver.
		anchor.setup(&"anchor", 105, 1.0)
		var turn := TAU * i / 3
		anchor.position = _tower_rest_xf * Vector3(sin(turn) * 11, 0, cos(turn) * 11)
		anchor.position.y = world.ground_height(anchor.position.x, anchor.position.z) + .43
		add_child(anchor)
		var block := Kit.new()
		block.settle = .8
		block.box(Vector3(0, -.12, 0), Vector3(.95, .75, .95), Kit.CONCRETE, Sites.BLOCK)
		block.box(Vector3(0, .27, 0), Vector3(.70, .06, .70), Kit.METAL, Sites.STEEL)
		block.box(Vector3(0, .10, 0), Vector3(.97, .12, .97), Kit.PLAIN, Sites.ORANGE)
		for bolt: Vector2 in [Vector2(-.27, -.27), Vector2(.27, -.27), Vector2(.27, .27), Vector2(-.27, .27)]:
			block.rod(Vector3(bolt.x, .28, bolt.y), Vector3(bolt.x, .37, bolt.y), .035, .035, Kit.METAL, Sites.RUST, 6)
		var pull := (_tower_rest_xf * Vector3(0, 13, 0) - anchor.position).normalized()
		block.rod(Vector3(0, .28, 0), pull * .62, .05, .05, Kit.METAL, Sites.STEEL * 1.3, 7)
		var live := _target(anchor, Vector3(.85, .95, .85), block)
		var cables := Kit.new()
		cables.settle = 0.0
		cables.rod(pull * .55, pull * 1.15, .055, .055, Kit.METAL, Sites.ORANGE, 7)
		for high: float in [12.6, 16.6]:
			var up := _tower_rest_xf * Vector3(sin(turn) * .3, high, cos(turn) * .3) - anchor.position
			cables.wire(pull * 1.1, up, .021, .10, Sites.STEEL * .7, 6)
		_piece(live, cables, 160.0)
		var lost := Kit.new()
		var inward := (_tower_rest_xf.origin - anchor.position) * Vector3(1, 0, 1) / 11.0
		var side := inward.cross(Vector3.UP)
		for c in 2:
			var from := Vector3(0, -.30, 0) + inward * .6
			for part in range(1, 8):
				var to := inward * (.6 + part * 1.1) + side * sin(part * 1.4 + c * 2.0) * .8 - Vector3.UP * .36
				lost.rod(from, to, .021, .021, Kit.PLAIN, Sites.STEEL * .7, 5, false)
				from = to
		var slack := _piece(anchor, lost, 60.0)
		if slack:
			slack.hide()
			_slack.append(slack)
			anchor.broke.connect(slack.show)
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
	var case := Kit.new()
	case.box(Vector3(0, -.62, 0), Vector3(1.15, .30, .80), Kit.CONCRETE, Sites.BLOCK)
	case.box(Vector3(0, .10, 0), Vector3(.95, 1.30, .60), Kit.METAL, Sites.STEEL * 1.4)
	case.box(Vector3(0, .77, 0), Vector3(1.05, .05, .72), Kit.METAL, Sites.STEEL)
	case.snow(Vector3(.10, .79, 0), Vector3(.80, .14, .70))
	for side: float in [-1.0, 1.0]:
		case.box(Vector3(-.235, .12, .305 * side), Vector3(.44, 1.16, .025), Kit.METAL, Sites.STEEL * 1.9)
		case.box(Vector3(.235, .12, .305 * side), Vector3(.44, 1.16, .025), Kit.METAL, Sites.STEEL * 1.9)
		case.box(Vector3(.045, .10, .33 * side), Vector3(.03, .22, .04), Kit.METAL, Sites.DARK)
		case.box(Vector3(0, .52, .322 * side), Vector3(.88, .09, .012), Kit.PLAIN, Sites.ORANGE)
		for i in 5:
			case.box(Vector3(-.235, -.12 - .06 * i, .322 * side), Vector3(.32, .025, .02), Kit.METAL, Sites.DARK)
	for x: float in [-.3, 0, .3]:
		case.rod(Vector3(x, -.50, -.30), Vector3(x * 1.2, -.72, -.62), .045, .045, Kit.PLAIN, Sites.DARK * .7, 6)
	_target(_cabinet, Vector3(.95, 1.5, .62), case)
	(_cabinet as Anchor).broke.connect(depot_cut.emit)
	_build_cradles()


## Lattice, arms with panels, dishes, and the case on skids that the machines plugged into it.
func _build_tower() -> void:
	var kit := Kit.new()
	kit.settle = .3
	for i in 5:                                        # in painted bands, as every mast that aircraft must see
		kit.lattice(i * 3.6, (i + 1) * 3.6, lerpf(.85, .55, i / 5.0), lerpf(.85, .55, (i + 1) / 5.0), .9, .045, .020, Sites.STEEL * .9 if i % 2 == 0 else Sites.ORANGE)
	kit.box(Vector3(0, .05, 0), Vector3(1.6, .22, 1.6), Kit.METAL, Sites.STEEL)
	for y: float in [13.0, 15.0, 17.0]:
		kit.box(Vector3(0, y, 0), Vector3(3.2, .09, .09), Kit.METAL, Sites.ORANGE)
		for x: float in [-1.55, -.8, .8, 1.55]:
			kit.box(Vector3(x, y, -.12), Vector3(.24, 1.35, .10), Kit.METAL, Sites.WHITE * .75)
	kit.dish(Vector3(.1, 10.6, -.45), Vector3(.3, .55, -1), 1.05, .32, Kit.METAL, Sites.WHITE)
	kit.rod(Vector3(.1, 10.6, -.45), Vector3(.36, 11.1, -1.35), .03, .03, Kit.METAL, Sites.DARK, 5)
	kit.dish(Vector3(-.4, 8.7, .2), Vector3(-1, .4, .3), .75, .24, Kit.METAL, Sites.WHITE * .9)
	kit.box(Vector3(.95, .62, .1), Vector3(.62, .95, 1.25), Kit.METAL, Sites.STEEL * 1.5)
	kit.snow(Vector3(.95, 1.09, .1), Vector3(.66, .16, 1.3))
	for z: float in [-.3, 0, .3]:
		kit.box(Vector3(1.27, .7, .1 + z), Vector3(.02, .5, .18), Kit.METAL, Sites.DARK)
	kit.wire(Vector3(.70, 1.0, 0), Vector3(.30, 10.4, -.20), .035, 0, Sites.DARK)
	var look := _piece(_tower, kit, 270.0)
	if look:
		look.name = "UplinkTower"
	_tower_beacon = _part(_tower, Vector3(0, 18.25, 0), Vector3(.35, .28, .35), SIGNAL)
	_tower_beacon.visibility_range_end = 270.0
	_tower_body.collision_layer = Defs.L_WORLD
	_tower_body.collision_mask = 0
	_tower_body.set_meta("surface", &"metal")
	_tower.add_child(_tower_body)
	for part: Array in [[Vector3(0, 9, 0), Vector3(.8, 18, .8)], [Vector3(.95, .6, .1), Vector3(.62, .98, 1.25)]]:
		var node := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = part[1]
		node.shape = shape
		node.position = part[0]
		_tower_body.add_child(node)
	world.nav.add_box(_tower_rest_xf * Transform3D(Basis.IDENTITY, Vector3(0, 9, 0)), Vector3(.8, 18, .8), .6)
	world.nav.add_box(_tower_rest_xf * Transform3D(Basis.IDENTITY, Vector3(.95, .6, .1)), Vector3(.62, .98, 1.25))


func _append_box(st: SurfaceTool, center: Vector3, size: Vector3) -> void:
	var box := BoxMesh.new()
	box.size = size
	st.append_from(box, 0, Transform3D(Basis.IDENTITY, center))


func _start_tower_fall(last_anchor_pos: Vector3) -> void:
	var local_anchor := _tower_rest_xf.affine_inverse() * last_anchor_pos
	var away := Vector3(-local_anchor.x, 0.0, -local_anchor.z)
	_tower_fall_dir = away.normalized() if away.length_squared() > 0.01 else Vector3.FORWARD
	_tower_falling = true
	_tower_body.collision_layer = 0                    # nobody is caught inside it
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

	var frame := Kit.new()
	frame.settle = .45
	frame.box(Vector3(0, .05, 0), Vector3(2.35, .12, 2.35), Kit.METAL, Sites.STEEL * .9)
	for s: float in [-1.0, 1.0]:
		# Skids that take the drone's feet, with rubber where it lands, and flared guides.
		frame.box(Vector3(s * .82, .22, 0), Vector3(.16, .22, 1.95), Kit.METAL, Sites.STEEL * 1.3)
		frame.box(Vector3(s * .82, .345, 0), Vector3(.12, .03, 1.7), Kit.PLAIN, Sites.DARK * .6)
		frame.box(Vector3(s * 1.02, .40, 0), Vector3(.04, .30, 1.5), Kit.METAL, Sites.ORANGE, Basis(Vector3.BACK, -.5 * s))
		frame.box(Vector3(0, .17, s * .82), Vector3(1.6, .12, .12), Kit.METAL, Sites.STEEL)
		for t: float in [-1.0, 1.0]:
			frame.rod(Vector3(s * 1.05, .08, t * 1.05), Vector3(s * 1.05, .34, t * 1.05), .05, .05, Kit.METAL, Sites.DARK, 7)
		frame.rod(Vector3(s * .55, .10, 1.12), Vector3(s * .30, 1.45, 1.36), .045, .035, Kit.METAL, Sites.STEEL, 6)
	# The charging arm leans in over the drone from behind; its cable hangs in a loop.
	frame.box(Vector3(0, 1.48, 1.30), Vector3(.86, .16, .26), Kit.METAL, Sites.STEEL * 1.5)
	frame.box(Vector3(0, 1.10, 1.33), Vector3(.46, .60, .16), Kit.METAL, Sites.DARK * 1.6)
	frame.wire(Vector3(.26, 1.40, 1.36), Vector3(.40, .16, 1.10), .03, .22, Sites.DARK * .7, 6)
	frame.wire(Vector3(-.18, 1.40, 1.40), Vector3(-.40, .16, 1.10), .022, .16, Sites.DARK * .7, 6)
	var frames_mm := MultiMesh.new()
	frames_mm.transform_format = MultiMesh.TRANSFORM_3D
	frames_mm.mesh = frame.mesh()
	frames_mm.instance_count = bases.size()
	for i in bases.size():
		frames_mm.set_instance_transform(i, bases[i])
	var frames_mmi := MultiMeshInstance3D.new()
	frames_mmi.name = "DepotCradles"
	frames_mmi.multimesh = frames_mm
	frames_mmi.material_override = Kit.paint()
	frames_mmi.visibility_range_end = 170.0
	add_child(frames_mmi)

	var lamp_st := SurfaceTool.new()
	lamp_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_append_box(lamp_st, Vector3(0, 1.40, 1.165), Vector3(0.62, 0.05, 0.03))
	_append_box(lamp_st, Vector3(0, 1.60, 1.30), Vector3(0.10, 0.09, 0.10))
	_append_box(lamp_st, Vector3(0, 0.24, -0.92), Vector3(0.32, 0.035, 0.045))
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
	lamps_mmi.visibility_range_end = 220.0
	add_child(lamps_mmi)
	_live_parts.append(lamps_mmi)
	(_cabinet as Anchor).broke.connect(lamps_mmi.hide)
	_build_floodlights(depot_xf)


## The heads of the four light masts, and the two of them that still throw light on the snow. Everything goes out with the cabinet.
func _build_floodlights(depot_xf: Transform3D) -> void:
	var heads := SurfaceTool.new()
	heads.begin(Mesh.PRIMITIVE_TRIANGLES)
	for x: float in [-10.6, 10.6]:
		for z: float in [-7.4, 7.6]:
			var at := depot_xf * Vector3(x - signf(x) * 1.05, 0, z)
			var foot := depot_xf * Vector3(x, 0, z)
			at.y = world.ground_height(foot.x, foot.z) + 6.305
			_append_box(heads, at - Vector3.UP * .03, Vector3(.26, .10, .56))
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(.02, .02, .02)
	glow.emission_enabled = true
	glow.emission = Color(.72, .86, 1.0)
	glow.emission_energy_multiplier = 1.7
	var node := MeshInstance3D.new()
	node.name = "DepotFloodlights"
	node.mesh = heads.commit()
	node.material_override = glow
	node.visibility_range_end = 260.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	_live_parts.append(node)
	_cabinet.connect(&"broke", node.hide)
	for corner: Vector2 in [Vector2(-9.5, 7.6), Vector2(9.5, -7.4)]:
		var lamp := SpotLight3D.new()
		var p := depot_xf * Vector3(corner.x, 0, corner.y)
		lamp.position = Vector3(p.x, world.ground_height(p.x, p.z) + 6.25, p.z)
		lamp.basis = Basis.looking_at((depot_xf * Vector3(corner.x * .55, 0, corner.y * .5) - p + Vector3.DOWN * 6.0).normalized(), Vector3.RIGHT)
		lamp.light_color = Color(.70, .85, 1.0)
		lamp.light_energy = 7.0
		lamp.spot_range = 13.0
		lamp.spot_angle = 52.0
		lamp.spot_attenuation = 1.0
		lamp.spot_angle_attenuation = 1.4
		lamp.shadow_enabled = false
		lamp.distance_fade_enabled = true
		lamp.distance_fade_begin = 90.0
		lamp.distance_fade_length = 20.0
		add_child(lamp)
		_live_parts.append(lamp)
		_cabinet.connect(&"broke", lamp.hide)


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
	_tower_body.collision_layer = Defs.L_WORLD
	for cable in _slack:
		cable.hide()
	if _tower_beacon:
		_tower_beacon.show()
	for part in _live_parts:
		part.show()
	for a in _anchors:
		a.repair()
	(_cabinet as Anchor).repair()
