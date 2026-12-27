extends Node3D
## What people left behind and what the machines brought: the look of every named place, the landmarks between them, blazes on the trunks and
## old trails in the snow. One mesh per place. The parts that break (anchors, cabinet, lamps, tower) are in places.gd.

const Kit := preload("kit.gd")
const Forest := preload("forest.gd")
const TAR := Color(.115, .080, .055)          # tarred logs
const GREY := Color(.30, .285, .26)           # boards after forty winters
const PALE := Color(.62, .54, .42)            # sawn or freshly cut
const WHITE := Color(.60, .60, .57)
const STEEL := Color(.20, .23, .25)
const DARK := Color(.050, .056, .064)
const RUST := Color(.24, .115, .065)
const COPPER := Color(.62, .27, .13)
const GREEN := Color(.075, .115, .085)        # utility paint
const BLOCK := Color(.42, .43, .43)
const BRICKS := Color(.34, .17, .12)
const ORANGE := Color(.52, .17, .045)
const ICE := Color(.50, .62, .70)
## Old logging marks: how many cuts one above the other lead where. An axe takes the bark off, the wood under it stays pale for decades.
const WAYS := {&"start": 1, &"cabin": 1, &"stand": 2, &"mast": 3, &"depot": 2, &"bog": 1}

var world: Node3D
var shore := Vector3.ZERO                     # where the cabin's boat lies
var blazes := PackedVector3Array()            # on the trunks, for tests and for whoever wants to point one out
var sizes := {}                               # name of a place -> triangles
var _wood := StaticBody3D.new()
var _metal := StaticBody3D.new()
var _stone := StaticBody3D.new()
var _kits: Array = []                         # [name, frame, kit, range]
var _life := 9.0                              # seconds until a branch lets go of its snow
var _dice := RandomNumberGenerator.new()
var _trails := PackedFloat32Array()           # x, z, radius, depth, dir x, dir z


func build() -> void:
	for body: StaticBody3D in [_wood, _metal, _stone]:
		body.collision_layer = Defs.L_WORLD
		body.collision_mask = 0
		body.set_meta("surface", {_wood: &"wood", _metal: &"metal", _stone: &"rock"}[body])
		add_child(body)
	var jobs: Array[Callable] = [_cabin, _cabin_yard, _shore, _mast, _depot, _ice, _stand, _bog, _home, _old_start, _ridge]
	for job in jobs:
		job.call()
		await get_tree().process_frame
	for row: Array in _kits:
		sizes[row[0]] = (row[2] as Kit).triangles()
	if DisplayServer.get_name() != "headless":
		for row: Array in _kits:
			var node := MeshInstance3D.new()
			node.name = row[0]
			node.mesh = (row[2] as Kit).mesh()
			node.material_override = Kit.paint()
			node.transform = row[1]
			node.visibility_range_end = row[3]
			add_child(node)
	_kits.clear()


func _kit(name_: String, frame: Transform3D, reach := 200.0) -> Kit:
	var kit := Kit.new()
	_kits.append([name_, frame, kit, reach])
	return kit


## Height of the snow at a point of a frame, in that frame.
func _up(frame: Transform3D, x: float, z: float) -> float:
	var p := frame * Vector3(x, 0, z)
	return world.ground_height(p.x, p.z) - frame.origin.y


func _at(frame: Transform3D, x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x, _up(frame, x, z) + up, z)


func _free(frame: Transform3D, p: Vector3, room: float) -> bool:
	return world.trees_near(frame * p, room).is_empty()


## Something to bump into. nav: walkers go around it and cannot see through it.
func _solid(body: StaticBody3D, frame: Transform3D, size: Vector3, nav := true, see := 0.0) -> void:
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.transform = frame
	body.add_child(node)
	if nav:
		world.nav.add_box(frame, size, see)


func _pole(frame: Transform3D, foot: Vector3, tall: float, radius: float, nav := false) -> void:
	_solid(_wood, frame * Transform3D(Basis.IDENTITY, foot + Vector3.UP * tall * .5), Vector3(radius * 2, tall, radius * 2), nav)


## Text painted on a board. Drawn only close by.
func _sign(frame: Transform3D, at: Vector3, turn: float, text: String, height: float, ink := Color(.03, .03, .03)) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 64
	label.pixel_size = height / 64.0
	label.modulate = ink
	label.outline_size = 0
	label.shaded = true
	label.double_sided = false
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.transform = frame * Transform3D(Basis(Vector3.UP, turn), at)
	label.visibility_range_end = 16.0
	add_child(label)


# ---------------------------------------------------------------- the cabin on the lake shore

func _cabin() -> void:
	var xf: Transform3D = world.site(&"cabin")
	var k := _kit("Cabin", xf)
	# Eleven courses of round logs, crossed at the corners.
	var r := .118
	for c in 11:
		var y := .10 + c * .222
		var worn := TAR * (.85 + .3 * fmod(c * .618, 1.0))
		for side: float in [-1.0, 1.0]:
			var gap := y > .95 and y < 1.90
			for part: Vector2 in ([Vector2(-2.95, -.42), Vector2(.82, 2.95)] if gap else [Vector2(-2.95, 2.95)]):
				k.rod(Vector3(side * 2.722, y, part.x), Vector3(side * 2.722, y, part.y), r, r, Kit.PLANK, worn, 8, true, GREY)
		var z := y + .111
		k.rod(Vector3(-3.15, z, 2.52), Vector3(3.15, z, 2.52), r, r, Kit.PLANK, worn, 8, true, GREY)
		for part: Vector2 in ([Vector2(-3.15, -.55), Vector2(.55, 3.15)] if z < 2.15 else [Vector2(-3.15, 3.15)]):
			k.rod(Vector3(part.x, z, -2.52), Vector3(part.y, z, -2.52), r, r, Kit.PLANK, worn, 8, true, GREY)
	k.settle = .35
	# Gables of upright boards, over the porch and at the back.
	for end: float in [-1.0, 1.0]:
		var z := 2.50 * end
		for i in 14:
			var x0 := -3.0 + i * 6.0 / 14
			var x1 := x0 + .41
			var top := func(x: float) -> float: return 2.45 + (3.35 - absf(x)) * .50
			var a := Vector3(x0, 2.45, z + .06 * end)
			var b := Vector3(x1, 2.45, z + .06 * end)
			var up0 := Vector3(x0, top.call(x0), a.z)
			var up1 := Vector3(x1, top.call(x1), a.z)
			var tint := GREY * (.75 + .35 * fmod(i * .618, 1.0))
			if end > 0:
				k.quad(a, up0, up1, b, Kit.PLANK, tint)
			else:
				k.quad(b, up1, up0, a, Kit.PLANK, tint)
	# Frames round the openings: the light parts that say from afar that this is a house.
	for side: float in [-1.0, 1.0]:
		var x := side * 2.80
		for z: float in [-.46, .86]:
			k.box(Vector3(side * 2.73, 1.42, z), Vector3(.32, 1.10, .12), Kit.PLANK, WHITE)
		k.box(Vector3(x, 1.93, .2), Vector3(.16, .12, 1.50), Kit.PLANK, WHITE)
		k.box(Vector3(x, .93, .2), Vector3(.20, .08, 1.50), Kit.PLANK, WHITE)
		k.box(Vector3(side * 2.7, 1.42, .2), Vector3(.05, .86, .045), Kit.PLANK, WHITE)
		k.box(Vector3(side * 2.7, 1.42, .2), Vector3(.05, .045, 1.2), Kit.PLANK, WHITE)
	for x: float in [-.56, .56]:
		k.box(Vector3(x, 1.08, -2.58), Vector3(.12, 2.16, .30), Kit.PLANK, WHITE)
	k.box(Vector3(0, 2.20, -2.58), Vector3(1.24, .12, .30), Kit.PLANK, WHITE)
	# The door stands open against the wall, as the last one out left it.
	var hinge := Transform3D(Basis(Vector3.UP, -1.95), Vector3(.52, 0, -2.74))
	k.box(hinge * Vector3(-.48, 1.08, 0), Vector3(.94, 2.02, .05), Kit.PLANK, GREY * .8, hinge.basis)
	for y: float in [.5, 1.6]:
		k.box(hinge * Vector3(-.48, y, -.035), Vector3(.86, .10, .03), Kit.PLANK, GREY * .65, hinge.basis)
	_solid(_wood, xf * hinge * Transform3D(Basis.IDENTITY, Vector3(-.48, 1.08, 0)), Vector3(.94, 2.02, .06), false)
	# Roof: boards on purlins, out over the porch, and a winter of snow on it.
	k.settle = 0.0
	k.shade = .6
	var pitch := atan(.50)
	for side: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.BACK, -pitch * side)
		k.box(Vector3(side * 1.70, 3.35, -.45), Vector3(3.92, .07, 7.0), Kit.PLANK, GREY * .55, turn)
		k.shade = 1.0
		k.snow(Vector3(side * 1.68, 3.40, -.45), Vector3(3.95, .46, 7.05), turn)
		k.shade = .6
		k.rod(Vector3(side * 2.9, 2.50, -3.85), Vector3(side * 2.9, 2.50, 2.95), .09, .09, Kit.PLANK, TAR, 6)
		_solid(_wood, xf * Transform3D(turn, Vector3(side * 1.70, 3.40, -.45)), Vector3(3.9, .16, 7.0))
	k.shade = 1.0
	k.snow(Vector3(0, 4.10, -.45), Vector3(1.1, .42, 7.05))
	k.rod(Vector3(0, 4.05, -3.9), Vector3(0, 4.05, 3.0), .10, .10, Kit.PLANK, TAR, 6)
	k.settle = 1.0
	for x: float in [-2.9, 2.9]:
		var foot := _up(xf, x, -3.75)
		k.rod(Vector3(x, foot - .3, -3.75), Vector3(x, 2.55, -3.75), .085, .075, Kit.PLANK, GREY * .8, 7)
		_pole(xf, Vector3(x, foot, -3.75), 2.4, .09)
	k.box(Vector3(0, .02, -3.15), Vector3(2.4, .10, 1.1), Kit.PLANK, GREY * .7)
	# Chimney over the stove.
	k.box(Vector3(1.75, 3.95, -1.55), Vector3(.56, 1.9, .56), Kit.BRICK, BRICKS)
	k.box(Vector3(1.75, 4.92, -1.55), Vector3(.70, .10, .70), Kit.BRICK, BRICKS * .8)
	k.snow(Vector3(1.75, 4.97, -1.55), Vector3(.72, .26, .72))
	# Icicles along the eaves.
	k.settle = 0.0
	for i in 26:
		var side := -1.0 if i % 2 else 1.0
		var z := -3.8 + i * .26 + .1 * sin(i * 2.4)
		var long := .10 + .32 * absf(sin(i * 1.93))
		k.rod(Vector3(side * 3.44, 2.50, z), Vector3(side * 3.44, 2.50 - long, z), .016, .002, Kit.PLAIN, ICE * 1.2, 4, false)

	var in_ := _kit("CabinInterior", xf, 60.0)
	in_.settle = 0.0
	in_.shade = .75
	var board := Color(.42, .335, .25)
	in_.box(Vector3(0, .03, 0), Vector3(5.2, .06, 4.8), Kit.PLANK, board * .8)
	in_.box(Vector3(0, 2.41, 0), Vector3(5.3, .05, 5.0), Kit.PLANK, board * .7)
	for z: float in [-1.4, 0, 1.4]:
		in_.box(Vector3(0, 2.32, z), Vector3(5.2, .16, .14), Kit.PLANK, board * .55)
	in_.box(Vector3(0, 1.22, 2.39), Vector3(5.18, 2.32, .02), Kit.PLANK, board)
	for x: float in [-1.55, 1.55]:
		in_.box(Vector3(x, 1.22, -2.39), Vector3(2.08, 2.32, .02), Kit.PLANK, board)
	in_.box(Vector3(0, 2.28, -2.39), Vector3(1.04, .24, .02), Kit.PLANK, board)
	for side: float in [-1.0, 1.0]:
		var x := side * 2.59
		in_.box(Vector3(x, .51, 0), Vector3(.02, .98, 4.78), Kit.PLANK, board)
		in_.box(Vector3(x, 2.11, 0), Vector3(.02, .54, 4.78), Kit.PLANK, board)
		in_.box(Vector3(x, 1.42, -1.40), Vector3(.02, .84, 2.0), Kit.PLANK, board)
		in_.box(Vector3(x, 1.42, 1.60), Vector3(.02, .84, 1.6), Kit.PLANK, board)
		in_.box(Vector3(side * 2.58, .985, .2), Vector3(.24, .04, 1.3), Kit.PLANK, WHITE)
	# Table under the west window, with a stool; the mittens and the cells lie on it.
	in_.box(Vector3(-1.95, .70, .4), Vector3(.75, .04, 1.4), Kit.PLANK, board * 1.25)
	for x: float in [-2.26, -1.64]:
		for z: float in [-.22, 1.02]:
			in_.box(Vector3(x, .37, z), Vector3(.06, .62, .06), Kit.PLANK, board * .8)
	in_.box(Vector3(-1.95, .62, .4), Vector3(.62, .10, 1.26), Kit.PLANK, board * .7)
	in_.rod(Vector3(-1.15, .06, .55), Vector3(-1.15, .46, .55), .15, .16, Kit.BARK, GREY * .8, 9, true, PALE * .8)
	# Bunk under the east window: slats, a sack of straw, a grey blanket folded once.
	in_.box(Vector3(2.12, .40, .15), Vector3(.86, .07, 1.7), Kit.PLANK, board * .8)
	for z: float in [-.66, .96]:
		in_.box(Vector3(2.12, .36, z), Vector3(.86, .60, .06), Kit.PLANK, board * .9)
	in_.box(Vector3(2.12, .49, .15), Vector3(.76, .12, 1.52), Kit.PLAIN, Color(.33, .31, .26))
	in_.box(Vector3(2.12, .575, .60), Vector3(.78, .06, .56), Kit.PLAIN, Color(.16, .17, .19))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(2.12, .33, .15)), Vector3(.86, .60, 1.7), false)
	# Iron stove on a brick hearth, cold since autumn.
	in_.box(Vector3(1.85, .10, -1.65), Vector3(1.0, .10, 1.0), Kit.BRICK, BRICKS)
	in_.box(Vector3(1.85, .48, -1.62), Vector3(.52, .56, .62), Kit.METAL, DARK)
	in_.box(Vector3(1.85, .79, -1.62), Vector3(.60, .05, .70), Kit.METAL, DARK * 1.3)
	in_.box(Vector3(1.585, .46, -1.62), Vector3(.02, .26, .30), Kit.METAL, STEEL)
	in_.rod(Vector3(1.85, .80, -1.72), Vector3(1.85, 2.42, -1.72), .065, .065, Kit.METAL, DARK * 1.2, 8, false)
	_solid(_metal, xf * Transform3D(Basis.IDENTITY, Vector3(1.85, .42, -1.65)), Vector3(.62, .80, .74), false)
	for i in 7:
		var x := 2.32 + .09 * (i % 2)
		in_.rod(Vector3(x, .13 + .07 * (i / 2), -1.0 + .03 * (i % 3)), Vector3(x, .13 + .07 * (i / 2), -.78), .05, .045, Kit.BARK, GREY, 6, true, PALE)
	# Shelf with tins and jars along the back wall, coat pegs, and what a fisherman hangs up for the winter.
	for y: float in [1.35, 1.72]:
		in_.box(Vector3(-.6, y, 2.27), Vector3(2.3, .035, .22), Kit.PLANK, board * 1.1)
	for i in 13:
		var y := 1.37 if i < 7 else 1.74
		var x := -1.62 + (i % 7) * .32 + .05 * sin(i * 3.1)
		var tall := .09 + .09 * absf(sin(i * 2.7))
		in_.rod(Vector3(x, y, 2.27), Vector3(x, y + tall, 2.27), .045, .045, Kit.METAL if i % 3 else Kit.PLAIN, [STEEL * 1.6, RUST, WHITE * .8, Color(.10, .16, .20)][i % 4], 8)
	for i in 9:
		var x := .95 + i * .075
		in_.wire(Vector3(x, 2.15, 2.34), Vector3(x + .22, 1.05 + .1 * sin(i * 1.7), 2.33), .006, 0, GREY * .7)
		in_.wire(Vector3(x + .22, 2.12, 2.34), Vector3(x, 1.10 + .1 * cos(i * 1.7), 2.33), .006, 0, GREY * .7)
		in_.rod(Vector3(x - .03, 2.16, 2.32), Vector3(x + .03, 2.16, 2.32), .028, .028, Kit.BARK, PALE, 6)
	for side: float in [-1.0, 1.0]:                         # a pair of old forest skis beside the door
		in_.box(Vector3(-1.05 + side * .06, 1.16, -2.33), Vector3(.075, 2.05, .02), Kit.PLANK, PALE * .7, Basis(Vector3.BACK, .04 * side))
	in_.rod(Vector3(-1.45, .06, -2.28), Vector3(-1.38, 1.5, -2.34), .012, .010, Kit.PLANK, PALE * .8, 5)
	in_.box(Vector3(-1.45, 1.52, -2.32), Vector3(.30, .05, .05), Kit.PLANK, PALE * .8)


func _cabin_yard() -> void:
	var xf: Transform3D = world.site(&"cabin")
	var k := _kit("CabinYard", xf, 160.0)
	# Woodpile under the east eave.
	var foot := maxf(_up(xf, 3.2, 1.4), -.1)
	for row in 6:
		for i in 15 - row % 2:
			var z := -.55 + i * .185 + (row % 2) * .09 + .02 * sin(i * 5.1 + row)
			if row > 3 and i < 4 + row:
				continue
			var r := .080 + .014 * sin(i * 2.3 + row * 1.9)
			k.rod(Vector3(2.90 + .03 * sin(i * 1.7 + row), foot + .08 + row * .152, z), Vector3(3.34 + .04 * cos(i * 2.9), foot + .08 + row * .152, z), r, r, Kit.BARK, [WHITE * .9, GREY * .8, GREY][(i * 7 + row * 3) % 3], 6, true, PALE)
	k.snow(Vector3(3.14, foot + .93, .95), Vector3(.62, .16, 1.75))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(3.12, foot + .42, .75)), Vector3(.56, .95, 2.7))
	# Chopping block with the axe still in it.
	var block := _at(xf, 4.6, -.6)
	k.rod(block - Vector3.UP * .3, block + Vector3.UP * .42, .24, .22, Kit.BARK, GREY, 11, true, PALE)
	k.rod(block + Vector3(.02, .46, 0), block + Vector3(.44, .93, .06), .017, .020, Kit.PLANK, PALE * .8, 6)
	k.box(block + Vector3(-.01, .46, 0), Vector3(.17, .11, .03), Kit.METAL, STEEL, Basis(Vector3.BACK, .84))
	_pole(xf, block, .42, .22)
	# The well sweep. Nothing else in the forest has that outline.
	var well := _at(xf, -6.2, -5.4)
	var post := well + Vector3(-2.5, 0, .3)
	k.rod(post - Vector3.UP * .4, post + Vector3(0, 3.0, 0), .13, .10, Kit.PLANK, GREY * .7, 8)
	k.rod(post + Vector3(0, 2.8, 0), post + Vector3(.02, 3.7, .24), .07, .05, Kit.PLANK, GREY * .7, 6)
	k.rod(post + Vector3(0, 2.8, 0), post + Vector3(.02, 3.7, -.24), .07, .05, Kit.PLANK, GREY * .7, 6)
	var tip := well + Vector3(.1, 5.7, 0)
	var tail := post + (post + Vector3.UP * 3.15 - tip) * .75 + Vector3.UP * 3.15
	k.rod(tail, tip, .095, .04, Kit.PLANK, GREY * .75, 7)
	k.rod(tail + Vector3(.25, .05, .12), tail + Vector3(.25, .05, -.12), .20, .20, Kit.ROCK, BLOCK * .8, 8)
	k.rod(tip, well + Vector3(0, 1.15, 0), .016, .016, Kit.PLANK, GREY * .8, 4, false)
	for i in 4:
		for side: float in [-1.0, 1.0]:
			k.rod(well + Vector3(-.62, -.2 + i * .24, .5 * side), well + Vector3(.62, -.2 + i * .24, .5 * side), .10, .10, Kit.PLANK, TAR * 1.2, 7, true, GREY)
			k.rod(well + Vector3(.5 * side, -.08 + i * .24, -.62), well + Vector3(.5 * side, -.08 + i * .24, .62), .10, .10, Kit.PLANK, TAR * 1.2, 7, true, GREY)
	k.box(well + Vector3(0, .82, 0), Vector3(1.05, .05, 1.05), Kit.PLANK, GREY * .8)
	k.snow(well + Vector3(0, .84, 0), Vector3(1.2, .34, 1.2))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, well + Vector3(0, .35, 0)), Vector3(1.2, 1.1, 1.2))
	_pole(xf, post, 3.0, .14)
	# Outhouse at the edge of the trees.
	var hut := Transform3D(Basis(Vector3.UP, .5), _at(xf, 6.9, 5.2))
	k.box(hut * Vector3(0, 1.0, 0), Vector3(1.15, 2.3, 1.25), Kit.PLANK, GREY * .7, hut.basis * Basis(Vector3.BACK, .03))
	k.box(hut * Vector3(.02, 1.0, -.64), Vector3(.72, 1.75, .04), Kit.PLANK, GREY, hut.basis)
	k.box(hut * Vector3(.02, 1.62, -.665), Vector3(.14, .14, .01), Kit.PLAIN, DARK * .3, hut.basis)
	k.snow(hut * Vector3(0, 2.18, -.05), Vector3(1.5, .40, 1.7), hut.basis * Basis(Vector3.RIGHT, -.12))
	_solid(_wood, xf * hut * Transform3D(Basis.IDENTITY, Vector3(0, 1.0, 0)), Vector3(1.15, 2.3, 1.25))
	# Rail fence, half under the snow, open in front of the door.
	_fence(k, xf, [Vector2(-10.5, 5), Vector2(-10.6, -2), Vector2(-9.8, -8.6), Vector2(-5.4, -9.8), Vector2(-1.9, -10.0)])
	_fence(k, xf, [Vector2(2.1, -9.6), Vector2(5.8, -8.6), Vector2(9.6, -6.2), Vector2(10.8, 0)])


## Posts in pairs with slanting rails between them, the way fields are fenced here.
func _fence(k: Kit, xf: Transform3D, line: Array[Vector2]) -> void:
	for i in line.size() - 1:
		var long := line[i].distance_to(line[i + 1])
		var parts := maxi(roundi(long / 2.1), 1)
		for n in parts:
			var p := line[i].lerp(line[i + 1], n / float(parts))
			var q := line[i].lerp(line[i + 1], (n + 1) / float(parts))
			var a := _at(xf, p.x, p.y)
			var b := _at(xf, q.x, q.y)
			var way := Vector3(q.x - p.x, 0, q.y - p.y).normalized()
			var side := Vector3(-way.z, 0, way.x) * .09
			if not _free(xf, a, .45):
				continue
			var lean := side * .7 * sin(p.x * 1.3 + p.y)
			for s: float in [-1.0, 1.0]:
				k.rod(a + side * s - Vector3.UP * .3, a + side * s + lean + Vector3.UP * (1.12 + .1 * sin(p.x * 3.1 + s)), .042, .035, Kit.PLANK, GREY * .8, 5)
			if fmod(absf(p.x * 1.7 + p.y * 2.9), 1.0) > .16:
				for rail in 3:
					var y := .16 + rail * .34
					k.rod(a + lean * .6 + Vector3.UP * (y - .10), b + Vector3.UP * (y + .30 + .05 * sin(n * 2.0 + rail)), .045, .036, Kit.PLANK, GREY * (.75 + .12 * rail), 5)
				var middle := (a + b) * .5 + Vector3.UP * .5
				_solid(_wood, xf * Transform3D(Basis.looking_at(way), middle), Vector3(.22, 1.0, p.distance_to(q)), true, .75)


## Boat bottom up on the shore, a jetty frozen in, poles where the nets go under the ice.
func _shore() -> void:
	var cabin: Vector3 = world.site(&"cabin").origin
	var best := INF
	for j in range(-60, 61, 2):
		for i in range(-60, 61, 2):
			var p := cabin + Vector3(i, 0, j)
			var d := i * i + j * j
			if d < best and world.on_lake(p):
				best = d
				shore = p
	var out: Vector3 = ((world.site(&"lake").origin - shore) * Vector3(1, 0, 1)).normalized()
	shore.y = world.ground_height(shore.x, shore.z)
	var xf := Transform3D(Basis.looking_at(out), shore)
	var k := _kit("Shore", xf, 170.0)
	var boat := Transform3D(Basis(Vector3.UP, 1.15), _at(xf, -4.0, 4.2) + Vector3.UP * .50)
	# Hull: ribs of a five metre rowing boat, upside down.
	var ribs := []
	for i in 9:
		var t := i / 8.0 * 2 - 1
		var wide := .68 * pow(maxf(1.0 - t * t * (1.0 if t < 0 else .82), 0), .62)
		var keel := .52 - .12 * t * t
		var hem := -.02 + .16 * t * t
		ribs.append([Vector3(-wide, hem - .28, t * 2.5), Vector3(-wide * .86, hem + .06, t * 2.5), Vector3(-wide * .45, keel - .10, t * 2.5), Vector3(0, keel, t * 2.5),
			Vector3(wide * .45, keel - .10, t * 2.5), Vector3(wide * .86, hem + .06, t * 2.5), Vector3(wide, hem - .28, t * 2.5)])
	for i in 8:
		for s in 6:
			k.quad(boat * ribs[i][s], boat * ribs[i + 1][s], boat * ribs[i + 1][s + 1], boat * ribs[i][s + 1], Kit.PLANK, TAR * (1.3 if s % 2 else 1.0), true)
	k.rod(boat * Vector3(0, .55, -2.2), boat * Vector3(0, .55, 2.2), .035, .035, Kit.PLANK, TAR, 5)
	k.snow(boat * Vector3(0, .40, 0), Vector3(.85, .30, 3.9), boat.basis)
	for z: float in [-1.5, 1.5]:
		k.rod(boat * Vector3(-.95, -.28, z), boat * Vector3(.95, -.28, z), .08, .07, Kit.BARK, GREY, 6)
	_solid(_wood, xf * boat * Transform3D(Basis.IDENTITY, Vector3(0, .02, 0)), Vector3(1.25, .95, 4.6))
	# Jetty.
	for i in 17:
		var z := 2.4 - i * .42
		k.box(Vector3(1.4 + .02 * sin(i * 3.0), .40, z), Vector3(1.15, .045, .36), Kit.PLANK, GREY * (.7 + .3 * fmod(i * .618, 1)))
	for z: float in [1.8, -.6, -3.0, -4.1]:
		for x: float in [.78, 2.02]:
			k.rod(Vector3(x, _up(xf, x, z) - .3, z), Vector3(x, .62 + .1 * sin(z * 3 + x), z), .06, .055, Kit.PLANK, GREY * .6, 7)
	k.snow(Vector3(1.4, .42, -.95), Vector3(1.1, .16, 6.9))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(1.4, .22, -.96)), Vector3(1.15, .42, 7.1), false)
	# Net poles across the ice, and a bucket on the edge of the jetty.
	for i in 5:
		var p := _at(xf, 5.0 + i * 2.1, -9.0 - i * 3.4)
		k.rod(p - Vector3.UP * .2, p + Vector3(.10 * sin(i * 2.2), 1.5, .1 * cos(i * 1.7)), .028, .020, Kit.PLANK, GREY * .6, 5)
		k.box(p + Vector3(.1, 1.36, 0), Vector3(.30, .18, .015), Kit.PLAIN, ORANGE * .5, Basis(Vector3.UP, i * .7))
	k.rod(Vector3(1.75, .56, -3.7), Vector3(1.75, .82, -3.7), .11, .14, Kit.METAL, STEEL * 1.4, 10)


# ---------------------------------------------------------------- the relay mast

func _mast() -> void:
	var xf: Transform3D = world.site(&"mast")
	var tower := _kit("RelayMast", xf, 270.0)
	tower.settle = .25
	tower.lattice(.2, 40, .80, .62, 1.0, .042, .020, STEEL * .9)
	tower.box(Vector3(0, .12, 0), Vector3(1.7, .7, 1.7), Kit.CONCRETE, BLOCK)
	# Dishes, panels and arms stand out against the sky.
	tower.rod(Vector3(.45, 33, .1), Vector3(.95, 33, .1), 1.15, 1.15, Kit.METAL, WHITE * .7, 16)
	tower.rod(Vector3(-.40, 27.5, -.2), Vector3(-.85, 27.5, -.2), .85, .85, Kit.METAL, WHITE * .6, 16)
	tower.dish(Vector3(.1, 22, -.55), Vector3(.2, .1, -1), 1.0, .28, Kit.METAL, WHITE * .7)
	for k_ in 3:
		var a := TAU * k_ / 3 + .3
		var out := Vector3(cos(a), 0, sin(a))
		tower.rod(Vector3(0, 37.2, 0), out * 1.7 + Vector3.UP * 37.2, .04, .04, Kit.METAL, STEEL, 5)
		tower.box(out * 1.7 + Vector3.UP * 37.2, Vector3(.30, 2.1, .14), Kit.METAL, WHITE * .65, Basis(Vector3.UP, -a + PI * .5))
	# A torn feeder hangs down the west side.
	tower.wire(Vector3(.36, 31, .36), Vector3(.75, 9, .55), .025, -.4, DARK)
	tower.wire(Vector3(-.36, 26, .3), Vector3(-1.6, 6.5, .9), .02, -.8, DARK)
	# Guys: three directions, three heights each.
	for g in 3:
		var a := TAU * g / 3 + .5
		var foot := _at(xf, sin(a) * 11.5, cos(a) * 11.5)
		tower.box(foot + Vector3.UP * .05, Vector3(.9, .8, .9), Kit.CONCRETE, BLOCK, Basis(Vector3.UP, a))
		_solid(_stone, xf * Transform3D(Basis(Vector3.UP, a), foot + Vector3.UP * .05), Vector3(.9, .8, .9))
		for y: float in [12.0, 24.0, 35.5]:
			tower.wire(foot + Vector3.UP * .45, Vector3(sin(a) * .35, y, cos(a) * .35), .014, y * .012, STEEL * .6, 5)
		for i in 2:                                    # a yellow sleeve where a man would ride into the wire
			var p := foot + Vector3.UP * .45
			var up := (Vector3(sin(a) * .35, 12.0 + 12 * i, cos(a) * .35) - p).normalized()
			tower.rod(p + up * .6, p + up * 2.3, .035, .035, Kit.PLAIN, Color(.50, .36, .05), 6)
	var k := _kit("MastYard", xf, 150.0)
	# Feeder hut behind the spools; the ladder of cables runs from it to the mast.
	var hut := Vector3(-1.15, 0, -3.62)
	k.box(hut + Vector3(0, 1.22, 0), Vector3(3.3, 2.34, 1.9), Kit.METAL, GREEN * 1.8)
	k.box(hut + Vector3(0, .02, 0), Vector3(3.6, .30, 2.2), Kit.CONCRETE, BLOCK)
	k.box(hut + Vector3(0, 2.44, .08), Vector3(3.6, .08, 2.3), Kit.METAL, GREEN * 1.2)
	k.snow(hut + Vector3(0, 2.48, .06), Vector3(3.62, .42, 2.32))
	for i in 3:                                        # open feeder boxes, one behind each spool
		var x := -2.0 + i * .85
		k.settle = 0.0
		k.box(Vector3(x, 1.62, -2.62), Vector3(.62, .80, .12), Kit.METAL, STEEL)
		k.box(Vector3(x, 1.62, -2.555), Vector3(.52, .70, .012), Kit.PLAIN, DARK * .5)
		for c in 4:
			k.rod(Vector3(x - .18 + c * .12, 1.94, -2.53), Vector3(x - .16 + c * .10, 1.32 - .05 * c, -2.50), .016, .014, Kit.PLAIN, COPPER if c % 2 else DARK, 5)
		k.settle = 1.0
		k.box(Vector3(x + .42, 1.62, -2.42), Vector3(.03, .82, .36), Kit.METAL, STEEL * 1.2, Basis(Vector3.UP, .35))
	k.box(hut + Vector3(1.665, 1.12, .1), Vector3(.03, 1.9, .85), Kit.METAL, GREEN * 2.4)
	_solid(_metal, xf * Transform3D(Basis.IDENTITY, hut + Vector3(0, 1.22, 0)), Vector3(3.3, 2.5, 1.9))
	for x: float in [-.22, .22]:
		k.box(Vector3(.1 + x, 2.72, -1.5), Vector3(.05, .07, 2.9), Kit.METAL, STEEL)
	for i in 8:
		k.box(Vector3(.1, 2.72, -2.8 + i * .36), Vector3(.44, .04, .04), Kit.METAL, STEEL)
	k.rod(Vector3(.1, _up(xf, .1, -1.35) - .2, -1.35), Vector3(.1, 2.7, -1.35), .045, .045, Kit.METAL, STEEL, 6)
	for x: float in [-.1, .02, .14]:
		k.wire(Vector3(.1 + x, 2.78, -2.9), Vector3(.1 + x * .8, 2.80, -.3), .028, .03, DARK, 4)
	# Cable drums: one on its rim, one on its side, one stripped.
	_drum(k, xf, Vector2(4.6, -2.4), .82, true, .4)
	_drum(k, xf, Vector2(5.7, .1), .62, false, 0)
	_drum(k, xf, Vector2(-5.0, 1.8), .70, true, 1.9)
	# What is left of the fence, and its sign.
	var ring := []
	for i in 15:
		var a := TAU * i / 15 + .2
		ring.append(_at(xf, sin(a) * 9.0, cos(a) * 9.0))
	for i in 15:
		var p: Vector3 = ring[i]
		if i in [4, 9]:
			continue
		var lean := Vector3(sin(i * 2.1), 0, cos(i * 1.3)) * (.05 if i % 4 else .45)
		k.rod(p - Vector3.UP * .2, p + Vector3.UP * 1.75 + lean, .035, .035, Kit.METAL, STEEL, 6)
		_solid(_metal, xf * Transform3D(Basis.IDENTITY, p + Vector3.UP * .8), Vector3(.09, 1.6, .09), false)
		if i in [3, 4, 8, 9, 13] or i == 14:
			continue
		var q: Vector3 = ring[i + 1]
		var lean2 := Vector3(sin((i + 1) * 2.1), 0, cos((i + 1) * 1.3)) * (.05 if (i + 1) % 4 else .45)
		for w in 3:
			var y := .55 + w * .55
			k.wire(p + Vector3.UP * y + lean * y / 1.75, q + Vector3.UP * y + lean2 * y / 1.75, .006, .05 + .04 * w, STEEL * .7, 3)
	var board: Vector3 = ring[0].lerp(ring[1], .5) + Vector3.UP * 1.25
	var turn := atan2(-board.x, -board.z) + PI
	k.box(board, Vector3(.72, .46, .02), Kit.METAL, Color(.62, .46, .06), Basis(Vector3.UP, turn))
	_sign(xf, board + Basis(Vector3.UP, turn) * Vector3(0, 0, .016), turn, "HENGENVAARA\nLIVSFARA", .13)


func _drum(k: Kit, xf: Transform3D, p: Vector2, r: float, rim: bool, yaw: float) -> void:
	var at := _at(xf, p.x, p.y)
	var axis := Basis(Vector3.UP, yaw) * Vector3.RIGHT if rim else Vector3.UP
	var middle := at + (Vector3.UP * (r - .10) if rim else Vector3.UP * .36)
	for side: float in [-1.0, 1.0]:
		k.rod(middle + axis * side * .36, middle + axis * side * .43, r, r, Kit.PLANK, GREY * .9, 16)
	k.rod(middle - axis * .36, middle + axis * .36, r * .55, r * .55, Kit.PLAIN, DARK * 1.2 if rim else COPPER * .5, 14, false)
	if rim:
		k.snow(at + Vector3.UP * (r * 2 - .16), Vector3(.8, .16, r * .8), Basis(Vector3.UP, yaw))
	else:
		k.snow(at + Vector3.UP * .78, Vector3(r * 1.6, .24, r * 1.6))
	_solid(_wood, xf * Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * (r - .1 if rim else .38)), Vector3(.86, r * 1.8, r * 1.8) if rim else Vector3(r * 1.7, .8, r * 1.7))


# ---------------------------------------------------------------- the charging yard

func _depot() -> void:
	var xf: Transform3D = world.site(&"depot")
	var k := _kit("DepotYard", xf, 220.0)
	# Four light masts mark the corners from across the clear-cut.
	for x: float in [-10.6, 10.6]:
		for z: float in [-7.4, 7.6]:
			var p := _at(xf, x, z)
			k.box(p + Vector3.UP * .1, Vector3(.55, .5, .55), Kit.CONCRETE, BLOCK)
			k.rod(p, p + Vector3.UP * 6.2, .075, .050, Kit.METAL, STEEL, 8)
			k.rod(p + Vector3.UP * 6.1, p + Vector3(-signf(x) * .95, 6.35, 0), .04, .035, Kit.METAL, STEEL, 6)
			k.box(p + Vector3(-signf(x) * 1.05, 6.36, 0), Vector3(.62, .08, .26), Kit.METAL, DARK)
			_solid(_metal, xf * Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.5), Vector3(.5, 3, .5))
	# Control container with an antenna, and spare hulls in crates.
	var box := Vector3(-4.2, _up(xf, -4.2, 7.0), 7.0)
	k.box(box + Vector3(0, 1.36, 0), Vector3(6.05, 2.45, 2.40), Kit.METAL, STEEL * 1.25)
	k.settle = .3
	for i in 23:
		for side: float in [-1.0, 1.0]:
			if side < 0 and i in [4, 5, 6, 7]:
				continue
			k.box(box + Vector3(-2.86 + i * .26, 1.36, side * 1.22), Vector3(.12, 2.25, .05), Kit.METAL, STEEL * 1.1)
	k.settle = 1.0
	k.box(box + Vector3(-1.42, 1.22, -1.235), Vector3(.95, 2.0, .04), Kit.METAL, DARK * 1.6)
	for x: float in [-2.4, 2.4]:
		k.box(box + Vector3(x, .08, 0), Vector3(.30, .20, 2.5), Kit.PLANK, GREY * .6)
	k.snow(box + Vector3(0, 2.58, 0), Vector3(6.1, .30, 2.46))
	k.rod(box + Vector3(2.5, 2.5, .6), box + Vector3(2.5, 5.6, .6), .035, .025, Kit.METAL, STEEL, 6)
	k.dish(box + Vector3(2.5, 4.4, .45), Vector3(-.4, .5, -1), .55, .16, Kit.METAL, WHITE)
	_solid(_metal, xf * Transform3D(Basis.IDENTITY, box + Vector3(0, 1.3, 0)), Vector3(6.05, 2.6, 2.4))
	for c: Array in [[8.6, 6.6, 0.0, 1.0], [8.7, 6.5, 1.0, .9], [7.0, 7.0, 0.0, .8], [-9.4, 2.2, 0.0, 1.0], [-9.5, .8, 0.0, .8]]:
		var size := Vector3(1.25, .92, .92) * (c[3] as float)
		var turn := Basis(Vector3.UP, c[0] * .37 + c[2])
		var p := _at(xf, c[0], c[1]) + Vector3.UP * ((c[2] as float) * .93 + size.y * .5)
		k.box(p, size, Kit.METAL, DARK * 2.2, turn)
		for x: float in [-.32, .32]:
			k.box(p + turn * Vector3(x * size.x, 0, 0), size * Vector3(.07, 1.03, 1.03), Kit.METAL, ORANGE if x < 0 else STEEL, turn)
		if not (c[2] == 0.0 and c[0] == 8.6):
			k.snow(p + Vector3.UP * size.y * .5, Vector3(size.x, .16, size.z), turn)
		_solid(_metal, xf * Transform3D(turn, p), size, c[2] == 0.0)
	k.settle = .12
	# The feed: a trunk from the cabinet, a branch to every cradle. Whoever follows it finds what to break.
	var cabinet := _at(xf, 4.45, -4.15, .06)
	var trunk := [cabinet, _at(xf, 3.4, -2.6, .06), _at(xf, 1.6, -2.1, .05), _at(xf, -6.0, -2.0, .05)]
	for i in 3:
		for w: float in [-.07, .07]:
			k.rod(trunk[i] + Vector3(0, 0, w), trunk[i + 1] + Vector3(0, 0, w), .045, .045, Kit.PLAIN, DARK * .7, 6)
	for i in 4:
		var x := -6.0 + i * 4
		var from := _at(xf, x, -2.02, .05) if x < 3 else _at(xf, 3.4, -2.6, .05)
		k.rod(from, _at(xf, x, -1.05, .10), .035, .035, Kit.PLAIN, DARK * .7, 6)
	k.rod(cabinet + Vector3(.5, 0, -.2), _at(xf, 10.4, -7.0, .05), .045, .045, Kit.PLAIN, DARK * .7, 6)
	k.settle = 1.0
	# Barriers at the way in.
	for c: Array in [[-6.4, -9.9, .15], [6.6, -10.2, -.2], [9.4, -9.7, .1]]:
		var turn := Basis(Vector3.UP, c[2])
		var p := _at(xf, c[0], c[1])
		k.box(p + Vector3.UP * .18, Vector3(2.4, .5, .60), Kit.CONCRETE, BLOCK, turn)
		k.box(p + Vector3.UP * .58, Vector3(2.4, .42, .26), Kit.CONCRETE, BLOCK, turn)
		k.box(p + Vector3.UP * .62 + turn * Vector3(0, 0, -.135), Vector3(1.9, .16, .012), Kit.PLAIN, ORANGE, turn)
		k.snow(p + Vector3.UP * .79, Vector3(2.35, .13, .30), turn)
		_solid(_stone, xf * Transform3D(turn, p + Vector3.UP * .4), Vector3(2.4, .85, .5))
	var plate := _at(xf, -6.4, -9.9) + Vector3(0, 1.55, 0)
	k.rod(plate - Vector3.UP * 1.6, plate + Vector3.UP * .3, .03, .03, Kit.METAL, STEEL, 6)
	k.box(plate + Vector3(0, 0, -.045), Vector3(1.0, .56, .02), Kit.METAL, WHITE)
	_sign(xf, plate + Vector3(0, 0, -.06), PI, "LATAUSASEMA 14\nALUE ON REKISTERÖITY\nPYSÄHDY JA ODOTA", .085)


# ---------------------------------------------------------------- the uplink on the ice

## Ice pressed up in a broken line where the lake has worked. The only cover out there.
func _ice() -> void:
	var up: Transform3D = world.site(&"uplink")
	var line := [Vector3(-66, 0, -62), Vector3(-52, 0, -70), Vector3(-38, 0, -68), Vector3(-22, 0, -73), Vector3(-8, 0, -70), Vector3(4, 0, -76)]
	var frame := Transform3D(Basis.IDENTITY, Vector3(-32, 0, -72))
	var k := _kit("PressureRidge", frame, 160.0)
	k.settle = .30
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in line.size() - 1:
		var a: Vector3 = line[i]
		var b: Vector3 = line[i + 1]
		var way := (b - a).normalized()
		var across := Vector3(-way.z, 0, way.x)
		var yaw := atan2(way.x, way.z)
		var n := int(a.distance_to(b) / .42)
		for s in n:
			var t := (s + rng.randf()) / n
			# It swells and dies away along its length; walkers cross in the gaps.
			var high := .5 + .5 * sin((i + t) * 5.2)
			if high < .22:
				continue
			var p := a.lerp(b, t) + across * rng.randfn(0, .42)
			if not world.on_lake(p):
				continue
			p.y = world.ground_height(p.x, p.z)
			var wide := rng.randf_range(.35, .95) * lerpf(.6, 1.2, high)
			var tall := rng.randf_range(.35, .95) * lerpf(.5, 1.1, high)
			var turn := Basis(Vector3.UP, yaw + rng.randfn(0, .7)) * Basis(Vector3.RIGHT, rng.randf_range(.25, 1.25) * (1 if rng.randf() < .5 else -1)) * Basis(Vector3.UP, rng.randf() * TAU)
			_floe(k, p - frame.origin + Vector3.UP * tall * .10, wide, tall, rng.randf_range(.03, .075), turn, rng)
			if s % 5 == 0:
				k.snow(p - frame.origin - Vector3.UP * .05 + across * .3, Vector3(2.6, .26 + .24 * high, 4.4), Basis(Vector3.UP, yaw), true)
			if high > .55 and s % 4 == 0:
				_solid(_stone, Transform3D(Basis(Vector3.UP, yaw), p + Vector3.UP * .24), Vector3(1.0, .62, 1.7))
	# Drifts pressed around the anchors and the foot of the mast.
	var d := _kit("UplinkIce", up, 140.0)
	d.settle = .3
	for i in 34:
		var a := TAU * i / 34 + rng.randf() * .2
		var r := rng.randf_range(1.3, 2.4)
		_floe(d, _at(up, sin(a) * r, cos(a) * r, .02), rng.randf_range(.3, .8), rng.randf_range(.3, .7), .07, Basis(Vector3.UP, a) * Basis(Vector3.RIGHT, rng.randf_range(-.1, .7)), rng)


## A broken plate of lake ice: five uneven corners, clear edges.
func _floe(k: Kit, at: Vector3, wide: float, tall: float, thick: float, turn: Basis, rng: RandomNumberGenerator) -> void:
	var rim := []
	var from := rng.randf() * TAU
	for i in 5:
		var a := from - TAU * (i + rng.randf_range(-.25, .25)) / 5
		rim.append(Vector3(cos(a) * wide * .6, thick * .5, sin(a) * tall * .6))
	var tint := ICE * rng.randf_range(.75, 1.05)
	var down := Vector3.DOWN * thick
	var corner := func(i: int, low := false) -> Vector3: return at + turn * (rim[i % 5] + (down if low else Vector3.ZERO))
	k.quad(corner.call(3), corner.call(2), corner.call(1), corner.call(0), Kit.CONCRETE, tint)
	k.quad(corner.call(0), corner.call(4), corner.call(4), corner.call(3), Kit.CONCRETE, tint)
	k.quad(corner.call(0, true), corner.call(1, true), corner.call(2, true), corner.call(3, true), Kit.CONCRETE, tint * .7)
	k.quad(corner.call(3, true), corner.call(4, true), corner.call(4, true), corner.call(0, true), Kit.CONCRETE, tint * .7)
	for i in 5:
		k.quad(corner.call(i), corner.call(i + 1), corner.call(i + 1, true), corner.call(i, true), Kit.PLAIN, tint * .8)


# ---------------------------------------------------------------- the hunting stand

func _stand() -> void:
	var xf: Transform3D = world.site(&"stand")
	var k := _kit("HuntingStand", xf, 190.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			k.rod(Vector3(x * 1.12, _up(xf, x * 1.12, z * 1.12) - .4, z * 1.12), Vector3(x * .84, 5.9 + (.0 if z < 0 else .4), z * .84), .10, .07, Kit.BARK, GREY * .9, 7, true, PALE)
	for s: float in [-1.0, 1.0]:
		k.rod(Vector3(s * 1.10, .5, -1.10), Vector3(s * .92, 3.7, .92), .05, .04, Kit.BARK, GREY, 6)
		k.rod(Vector3(s * 1.10, .5, 1.10), Vector3(s * .92, 3.7, -.92), .05, .04, Kit.BARK, GREY, 6)
		k.rod(Vector3(-1.10, .6, s * 1.10), Vector3(.92, 3.6, s * .92), .05, .04, Kit.BARK, GREY, 6)
		k.rod(Vector3(-1.05, 3.86, s * .9), Vector3(1.05, 3.86, s * .9), .08, .08, Kit.BARK, GREY, 7, true, PALE)
	for i in 10:
		k.box(Vector3(0, 4.06, -.92 + i * .205), Vector3(2.15, .05, .185), Kit.PLANK, GREY * (.7 + .3 * fmod(i * .618, 1.0)))
	# Breast boards on three sides, open to the ladder; a bench; a roof that slopes back.
	for y: float in [4.42, 4.68, 4.94]:
		k.box(Vector3(0, y, -.98), Vector3(2.1, .20, .03), Kit.PLANK, GREY * .8)
		for x: float in [-.98, .98]:
			k.box(Vector3(x, y, 0), Vector3(.03, .20, 1.95), Kit.PLANK, GREY * .85)
	k.box(Vector3(0, 4.50, .70), Vector3(1.6, .05, .32), Kit.PLANK, GREY)
	k.settle = 0.0
	var tilt := Basis(Vector3.RIGHT, -.20)
	k.box(Vector3(0, 6.14, 0), Vector3(2.7, .06, 2.7), Kit.PLANK, GREY * .6, tilt)
	k.settle = 1.0
	k.snow(Vector3(0, 6.17, 0), Vector3(2.75, .42, 2.75), tilt)
	# The ladder has come away. Two rungs still hang from the platform; the rest lies in the snow.
	for x: float in [-.24, .24]:
		k.rod(Vector3(x, 4.1, 1.10), Vector3(x, 3.0 - x * .6, 1.30), .035, .03, Kit.PLANK, GREY * .8, 6)
		k.rod(_at(xf, x - 1.3, 1.9, .10), _at(xf, x - .5, 4.7, .22), .035, .035, Kit.PLANK, GREY * .8, 6)
	for y: float in [3.75, 3.35]:
		k.rod(Vector3(-.28, y, 1.19), Vector3(.28, y, 1.19), .025, .025, Kit.PLANK, GREY, 5)
	for i in 6:
		var t := i / 6.0 + .08
		k.rod(_at(xf, -1.58 + .8 * t, 1.9 + 2.8 * t, .13), _at(xf, -1.02 + .8 * t, 1.9 + 2.8 * t, .13), .025, .025, Kit.PLANK, GREY, 5)
	# Salt lick for the moose, on a split stump, and a number plate of the hunting club.
	var lick := _at(xf, 3.4, -5.6)
	k.rod(lick - Vector3.UP * .3, lick + Vector3.UP * 1.25, .12, .10, Kit.BARK, GREY, 8, true, PALE)
	k.box(lick + Vector3.UP * 1.36, Vector3(.20, .20, .16), Kit.PLAIN, Color(.62, .52, .47), Basis(Vector3.UP, .4))
	k.snow(lick + Vector3.UP * 1.46, Vector3(.24, .08, .20))
	_pole(xf, lick, 1.3, .12)
	k.box(Vector3(.55, 4.70, -1.005), Vector3(.40, .30, .02), Kit.METAL, WHITE)
	_sign(xf, Vector3(.55, 4.70, -1.022), PI, "7", .24, Color(.35, .04, .03))


# ---------------------------------------------------------------- the bog

## Grey hay barn at the edge, and the poles the hay was dried on. Nobody has mown here since the seventies.
func _bog() -> void:
	var site: Transform3D = world.site(&"bog")
	var spot := _clearing(site.origin, 6.0, 40.0, 3.4)
	var way := (site.origin - spot) * Vector3(1, 0, 1)
	var xf := Transform3D(Basis.looking_at(way.normalized()), Vector3(spot.x, world.ground_height(spot.x, spot.z), spot.z))
	var k := _kit("HayBarn", xf, 190.0)
	# Leaning as a whole: a barn like this goes over slowly.
	var lean := func(p: Vector3) -> Vector3: return p + Vector3(p.y * .07, 0, p.y * .02)
	for c in 10:
		var y := .02 + c * .235
		var out := 1.75 + c * .028
		var worn := GREY * (.6 + .3 * fmod(c * .618, 1.0))
		for s: float in [-1.0, 1.0]:
			k.rod(lean.call(Vector3(s * out, y, -2.2)), lean.call(Vector3(s * out, y, 2.2)), .095, .085, Kit.PLANK, worn, 7, true, GREY * .6)
		k.rod(lean.call(Vector3(-out - .3, y + .117, 1.9)), lean.call(Vector3(out + .3, y + .117, 1.9)), .095, .085, Kit.PLANK, worn, 7, true, GREY * .6)
		if c > 7:
			k.rod(lean.call(Vector3(-out - .3, y + .117, -1.9)), lean.call(Vector3(out + .3, y + .117, -1.9)), .095, .085, Kit.PLANK, worn, 7, true, GREY * .6)
		elif c < 7:
			for s: float in [-1.0, 1.0]:
				k.rod(lean.call(Vector3(s * (out + .3), y + .117, -1.9)), lean.call(Vector3(s * .62, y + .117, -1.9)), .095, .085, Kit.PLANK, worn, 7, true, GREY * .6)
	for s: float in [-1.0, 1.0]:
		var turn := Basis(Vector3.BACK, -.42 * s + .02)
		k.settle = 0.0
		k.box(lean.call(Vector3(s * 1.12, 2.86, 0)), Vector3(2.6, .06, 5.1), Kit.PLANK, GREY * .5, turn)
		k.settle = 1.0
		k.snow(lean.call(Vector3(s * 1.12, 2.90, 0)), Vector3(2.62, .42, 5.15), turn)
		k.box(lean.call(Vector3(s * 1.0, 2.55, 1.9 * s)), Vector3(1.6, .5, .05), Kit.PLANK, GREY * .6)
	k.snow(lean.call(Vector3(0, 3.32, 0)), Vector3(.8, .36, 5.15))
	k.box(Vector3(0, .25, .4), Vector3(3.0, .5, 2.4), Kit.PLAIN, Color(.30, .25, .15))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(-1.95, 1.2, 0)), Vector3(.2, 2.4, 4.3))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(2.05, 1.2, 0)), Vector3(.2, 2.4, 4.3))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(.05, 1.2, 1.9)), Vector3(4.2, 2.4, .2))
	for s: float in [-1.0, 1.0]:
		_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(1.3 * s + .05, 1.2, -1.9)), Vector3(1.3, 2.4, .2))
	_solid(_wood, xf * Transform3D(Basis.IDENTITY, Vector3(.1, 2.95, 0)), Vector3(4.6, .4, 5.0))
	# Drying poles in a crooked row towards the middle of the bog.
	for i in 9:
		var p := _at(xf, -4.5 + 1.1 * sin(i * 1.9), -3.0 - i * 2.4)
		if not _free(xf, p, .5):
			continue
		k.rod(p - Vector3.UP * .3, p + Vector3(.18 * sin(i * 2.7), 1.9 + .3 * sin(i * 1.1), .15 * cos(i * 2.1)), .035, .022, Kit.PLANK, GREY * .6, 5)
		for peg in 2:
			var y := .8 + peg * .5
			k.rod(p + Vector3(-.28, y + .1, .02), p + Vector3(.28, y - .02, -.02), .014, .012, Kit.PLANK, GREY * .6, 4)


## An open place of the given radius, nearest to from + away.
func _clearing(from: Vector3, near: float, far: float, room: float) -> Vector3:
	for r in range(int(near), int(far), 2):
		for s in 20:
			var a := TAU * s / 20 + r
			var p := from + Vector3(cos(a), 0, sin(a)) * r
			if world.on_lake(p) or not world.trees_near(p, room).is_empty():
				continue
			if absf(world.ground_height(p.x + 2, p.z) - world.ground_height(p.x - 2, p.z)) + absf(world.ground_height(p.x, p.z + 2) - world.ground_height(p.x, p.z - 2)) < .7:
				return Vector3(p.x, 0, p.z)
	return from


# ---------------------------------------------------------------- around home

## Two things a hunter steers by and a machine has no word for: a silver dead pine with a forked crown, and a spruce the wind has pulled over
## with its roots in the air. Between them, twenty steps from either, is the hatch.
func _home() -> void:
	var xf: Transform3D = world.site(&"dugout")
	var pine := _near_free(xf, Vector3(10.5, 0, 2.5), 1.7)
	var k := _kit("SilverPine", Transform3D(Basis.IDENTITY, pine), 230.0)
	k.settle = .5
	_dead_pine(k, 15.5, 4)
	_solid(_wood, Transform3D(Basis.IDENTITY, pine + Vector3.UP * 3), Vector3(.52, 7, .52))
	var fallen := _near_free(xf, Vector3(-10.5, 0, 4.5), 1.6)
	var away := (fallen - xf.origin) * Vector3(1, 0, 1)
	var f := Transform3D(Basis.looking_at((away.normalized() + Vector3(0, 0, .55)).normalized()), fallen)
	var w := _kit("FallenSpruce", f, 190.0)
	_windfall(w, f, 11.0)


func _near_free(xf: Transform3D, want: Vector3, room: float) -> Vector3:
	for r in 16:
		for s in 12:
			var p := want + Vector3(cos(TAU * s / 12), 0, sin(TAU * s / 12)) * r * .4
			if Vector2(p.x, p.z - .5).length() > 8.2 and p.z > -3.4 and _free(xf, p, room):
				var g := xf * p
				return Vector3(g.x, world.ground_height(g.x, g.z), g.z)
	var g := xf * want
	return Vector3(g.x, world.ground_height(g.x, g.z), g.z)


## Kelo: no bark, no needles, grey as bone, forked where the top once broke.
func _dead_pine(k: Kit, tall: float, seed_: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	var silver := Color(.52, .52, .50)
	var p := Vector3(0, -.4, 0)
	var parts := 6
	var fork := Vector3.ZERO
	for i in parts:
		var q := Vector3(rng.randfn(0, .16), tall * .66 * (i + 1) / parts, rng.randfn(0, .16))
		k.rod(p, q, .27 - i * .022, .27 - (i + 1) * .022, Kit.PLANK, silver, 9, false)
		p = q
	fork = p
	for side: float in [-1.0, 1.0]:
		p = fork
		for i in 3:
			var q := p + Vector3(side * (.85 - i * .30), tall * .115, rng.randfn(0, .22))
			k.rod(p, q, .14 - i * .035, .105 - i * .035, Kit.PLANK, silver, 7, i == 2)
			p = q
	for i in 15:
		var y := lerpf(tall * .26, tall * .86, i / 14.0)
		var a := i * 2.4 + rng.randf()
		var side := signf(cos(a)) if y > tall * .66 else 0.0
		var from := Vector3(side * (y - tall * .66) * .26, y, 0)
		var out := Vector3(cos(a), rng.randf_range(-.25, .15), sin(a))
		var long := rng.randf_range(.7, 2.1) * (1.15 - y / tall * .5)
		var elbow := from + out * long * .55
		k.rod(from, elbow, .050, .032, Kit.PLANK, silver * .9, 5, false)
		k.rod(elbow, elbow + (out + Vector3(rng.randfn(0, .5), rng.randf_range(.1, .7), rng.randfn(0, .5))) * long * .5, .032, .010, Kit.PLANK, silver * .9, 4, false)


## A spruce that has gone over: the plate of roots stands up, the trunk lies away along -Z with broken branches.
func _windfall(k: Kit, f: Transform3D, long: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var earth := Color(.24, .18, .135)
	var bark := Color(.26, .21, .18)
	var plate := Vector3(0, .52, 0)
	k.settle = .6
	k.clod(plate + Vector3(0, .15, .05), Vector3(.1, .12, 1), 1.30, .26, Kit.ROCK, earth, rng)
	k.clod(plate + Vector3(.35, -.35, .12), Vector3(-.3, .2, 1), .85, .32, Kit.ROCK, earth * .8, rng)
	for i in 27:
		var a := TAU * i / 27 + rng.randf() * .2
		var out := Vector3(cos(a), sin(a), 0)
		var r := rng.randf_range(1.35, 2.45)
		if out.y < -.35:
			continue
		var elbow := plate + out * r * .55 + Vector3(rng.randfn(0, .10), rng.randfn(0, .10), .18 + rng.randf() * .2)
		k.rod(plate + out * .3 + Vector3(0, 0, .1), elbow, .10, .06, Kit.BARK, bark * .8, 5, false)
		k.rod(elbow, plate + out * r * .92 + Vector3(rng.randfn(0, .34), rng.randfn(-.1, .30), .1 + rng.randf() * .5), .06, .016, Kit.BARK, bark * .8, 4, false)
	var tip := _at(f, 0, -long, .30)
	var foot := Vector3(0, .62, 0)
	k.settle = 1.0
	k.rod(foot, tip, .24, .07, Kit.BARK, bark, 9)
	for i in 26:
		var t := .22 + .76 * i / 26.0
		var a := rng.randf_range(-.4, PI + .4)
		var p := foot.lerp(tip, t)
		var out := Vector3(cos(a), sin(a), -.35).normalized()
		var reach := rng.randf_range(.5, 1.5) * (1.2 - t * .6)
		k.rod(p, p + out * reach, .026, .008, Kit.BARK, bark * .8, 4, false)
		if out.y < .5 and i % 2:
			k.rod(p + out * reach * .5, p + out * reach * .8 + Vector3(0, .12, -.4), .014, .005, Kit.BARK, bark * .8, 3, false)
	k.snow(foot.lerp(tip, .45) + Vector3.UP * .15, Vector3(.34, .13, long * .62), Basis.looking_at(tip - foot))
	_solid(_wood, f * Transform3D(Basis.IDENTITY, plate), Vector3(1.9, 1.9, .45))
	var axis := tip - foot
	_solid(_wood, f * Transform3D(Basis.looking_at(axis), (foot + tip) * .5), Vector3(.40, .42, axis.length()), true, .6)


# ---------------------------------------------------------------- between places

## Where he lay down: the edge of an old logging road with its board, seen as soon as he stands up.
func _old_start() -> void:
	var way: Vector3 = (world.site(&"dugout").origin - world.site(&"start").origin) * Vector3(1, 0, 1)
	var a: Vector3 = world.site(&"start").origin + way.normalized() * 10.0 + way.normalized().cross(Vector3.UP) * 2.8
	var p := _clearing(a, 0, 8, .9)
	p.y = world.ground_height(p.x, p.z)
	var f := Transform3D(Basis.looking_at(-way.normalized()), p)
	var k := _kit("RoadBoard", f, 120.0)
	for x: float in [-.62, .62]:
		k.rod(Vector3(x, -.4, 0), Vector3(x + .05, 1.62, .03), .055, .050, Kit.PLANK, GREY * .8, 6, true, PALE)
	k.box(Vector3(.03, 1.28, -.05), Vector3(1.55, .30, .035), Kit.PLANK, GREY * 1.5, Basis(Vector3.BACK, .035))
	k.box(Vector3(.03, .94, -.05), Vector3(1.40, .24, .035), Kit.PLANK, GREY * 1.3, Basis(Vector3.BACK, -.05))
	k.snow(Vector3(.03, 1.44, -.04), Vector3(1.5, .15, .14), Basis(Vector3.BACK, .035))
	_sign(f, Vector3(.03, 1.28, -.072), PI, "METSÄTIE PÄÄTTYY", .15)
	_sign(f, Vector3(.03, .94, -.072), PI, "Valtion metsää", .11)
	_solid(_wood, f * Transform3D(Basis.IDENTITY, Vector3(0, .8, 0)), Vector3(1.5, 1.6, .16), false)


## On top of the ridge a triangulation tripod, silver poles against the sky.
func _ridge() -> void:
	var p := _clearing(world.site(&"ridge").origin, 4, 26, 2.4)
	p.y = world.ground_height(p.x, p.z)
	var f := Transform3D(Basis(Vector3.UP, .4), p)
	var k := _kit("SurveyTripod", f, 230.0)
	var top := Vector3(0, 7.6, 0)
	for i in 3:
		var a := TAU * i / 3
		var out := Vector3(sin(a), 0, cos(a))
		var foot := _at(f, out.x * 2.3, out.z * 2.3)
		k.rod(foot - Vector3.UP * .4, top + out * -.12, .10, .06, Kit.PLANK, Color(.46, .46, .44), 7)
		var b := TAU * (i + 1) / 3
		var next := _at(f, sin(b) * 2.3, cos(b) * 2.3)
		k.rod(foot.lerp(top, .42), next.lerp(top, .42), .05, .05, Kit.PLANK, Color(.40, .40, .38), 5)
		_pole(f, foot, 2.0, .12)
	k.rod(top - Vector3.UP * .5, top + Vector3.UP * 1.5, .06, .05, Kit.PLANK, Color(.46, .46, .44), 6)
	for i in 5:                                        # the slatted sight on top
		k.box(top + Vector3.UP * (.55 + i * .20), Vector3(.95, .11, .025), Kit.PLANK, DARK * 1.5, Basis(Vector3.UP, .6 if i % 2 else 2.17))
	var stone := _at(f, 0, 0)
	k.box(stone + Vector3.UP * .16, Vector3(.42, .5, .42), Kit.ROCK, BLOCK, Basis(Vector3.UP, .3))
	k.snow(stone + Vector3.UP * .40, Vector3(.44, .14, .44), Basis(Vector3.UP, .3))
	_solid(_stone, f * Transform3D(Basis.IDENTITY, stone + Vector3.UP * .16), Vector3(.42, .5, .42), false)


## Axe marks on trunks beside the ways from home. After nav.build().
func blaze() -> void:
	var data: PackedFloat32Array = world.forest.data
	var home: Vector3 = world.site(&"dugout") * Vector3(0, 0, -7)
	var rows: Array[Transform3D] = []
	var used := {}
	for name_: StringName in WAYS:
		var way: PackedVector3Array = world.path(home, world.site(name_).origin)
		var since := 9.0
		for i in way.size() - 1:
			var step := way[i].distance_to(way[i + 1])
			var dir := (way[i + 1] - way[i]) * Vector3(1, 0, 1) / maxf(step, .01)
			var s := 0.0
			while s < step:
				s += 1.5
				since += 1.5
				if since < 12:
					continue
				var at := way[i] + dir * minf(s, step)
				var best := -1
				var least := 7.0
				for t: int in world.forest._around(at, 8):
					var a: int = t * Forest.STRIDE
					# Only pines: straight, and bare at breast height.
					if used.has(t) or int(data[a + 4]) != 4 or data[a + 2] < 7 or data[a + 8] < .09:
						continue
					var d := Vector2(data[a] - at.x, data[a + 1] - at.z).length()
					if d < least:
						least = d
						best = t
				if best < 0:
					continue
				used[best] = true
				since = 0
				var a: int = best * Forest.STRIDE
				for cut: int in WAYS[name_]:
					var up := 1.75 - cut * .42
					var ground: float = world.ground_height(data[a], data[a + 1])
					var r := data[a + 8] * (1.0 - .9 * (ground + up - data[a + 9]) / data[a + 2])
					for face: float in [-1.0, 1.0]:      # one to go by, one to come home by
						var p := Vector3(data[a], ground + up, data[a + 1])
						rows.append(Transform3D(Basis.looking_at(-dir * face) * Basis(Vector3.BACK, .08 * sin(best * 1.7 + cut)).scaled(Vector3(r * 10, 1, r * 10)), p))
				blazes.append(Vector3(data[a], world.ground_height(data[a], data[a + 1]) + 1.6, data[a + 1]))
	if DisplayServer.get_name() == "headless":
		return
	# A chip as wide as the trunk at radius .1, curved round it, darker where the resin has run.
	var k := Kit.new()
	k.settle = 0.0
	for i in 4:
		var a0 := -.85 + i * .425
		var a1 := a0 + .425
		var p := func(a: float, y: float) -> Vector3: return Vector3(sin(a) * .110, y, cos(a) * .110)
		var top := .165 - .06 * absf(i - 1.5)
		k.quad(p.call(a0, top), p.call(a1, top), p.call(a1, -.15), p.call(a0, -.15), Kit.PLANK, Color(.95, .83, .62))
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.mesh = k.mesh()
	many.instance_count = rows.size()
	for i in rows.size():
		many.set_instance_transform(i, rows[i])
	var node := MultiMeshInstance3D.new()
	node.name = "Blazes"
	node.multimesh = many
	var bare := Kit.paint().duplicate() as ShaderMaterial
	bare.set_shader_parameter("lift", 2.6)
	node.material_override = bare
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


# ---------------------------------------------------------------- old trails

func _print(p: Vector3, r: float, depth: float, dir := Vector3.ZERO) -> void:
	_trails.append_array([p.x, p.z, r, depth, dir.x, dir.z])


## Walks along a way and calls put(position, direction, right, number) every step metres.
func _along(way: PackedVector3Array, step: float, wander: float, put: Callable) -> void:
	var left := 0.0
	var n := 0
	for i in way.size() - 1:
		var long := way[i].distance_to(way[i + 1])
		var dir := ((way[i + 1] - way[i]) * Vector3(1, 0, 1)).normalized()
		var right := Vector3(-dir.z, 0, dir.x)
		while left < long:
			var p := way[i].lerp(way[i + 1], left / long) + right * sin(n * step * .23) * wander
			put.call(p, dir, right, n)
			n += 1
			left += step
		left -= long


func _plan_trails() -> void:
	var home: Transform3D = world.site(&"dugout")
	var start: Transform3D = world.site(&"start")
	var stand: Transform3D = world.site(&"stand")
	# His own boots: the way he came out this morning, half blown in. It leads back to the hatch.
	var out: PackedVector3Array = world.path(start * Vector3(0, 0, 3), home * Vector3(3.4, 0, 9.0))
	out.append(home * Vector3(0, 0, 6.6))
	_along(out, .64, .35, func(p: Vector3, dir: Vector3, right: Vector3, n: int) -> void:
		_print(p + right * (.12 if n % 2 else -.12), .155, .10, -dir))
	# A moose has crossed: long deep holes, from the salt lick over the ridge and down past where he lay.
	var moose: PackedVector3Array = world.path(stand * Vector3(3.4, 0, -4.6), start.origin + Vector3(9, 0, -9))
	moose.append_array(world.path(moose[-1], world.site(&"bog").origin).slice(1))
	_along(moose, .92, .8, func(p: Vector3, dir: Vector3, right: Vector3, n: int) -> void:
		p += right * (.17 if n % 2 else -.17)
		_print(p, .10, .30, Vector3.ZERO)
		if n % 3 == 0: _print(p + dir * .20, .2, .07, dir))
	for i in 26:                                       # and stood about at the lick
		var a := i * 2.4
		_print(stand * Vector3(3.4 + cos(a) * (.6 + i * .05), 0, -5.6 + sin(a) * (.6 + i * .05)), .12, .22)
	# A fox over the ice, straight as a string.
	var ice := PackedVector3Array([Vector3(-88, 0, -52), Vector3(-60, 0, -60), Vector3(-34, 0, -58), Vector3(-12, 0, -52)])
	_along(ice, .42, .5, func(p: Vector3, _dir: Vector3, right: Vector3, n: int) -> void:
		_print(p + right * (.03 if n % 2 else -.03), .042, .06))
	# Walkers: a ring worn round the yard, heavy and exactly spaced.
	var ring := PackedVector3Array()
	for i in 25:
		var a := TAU * i / 24
		ring.append(world.site(&"depot").origin + Vector3(cos(a) * 19, 0, sin(a) * 19))
	_along(ring, 1.05, 0, func(p: Vector3, dir: Vector3, right: Vector3, n: int) -> void:
		_print(p + right * (.2 if n % 2 else -.2), .22, .16, dir))


## Hare: four prints to a bound, the long hind feet in front.
func _hare(from: Vector3, to: Vector3, seed_: int) -> void:
	var flat := (to - from) * Vector3(1, 0, 1)
	var side := flat.cross(Vector3.UP).normalized() * sin(seed_ * 1.7) * flat.length() * .16
	var way := PackedVector3Array([from, from.lerp(to, .35) + side, from.lerp(to, .7) + side * .8, to])
	_along(way, 1.15, .1, func(p: Vector3, dir: Vector3, right: Vector3, _n: int) -> void:
		_print(p + dir * .22 + right * .075, .065, .055, Vector3.ZERO)
		_print(p + dir * .20 - right * .075, .065, .055, Vector3.ZERO)
		_print(p - dir * .06, .038, .05)
		_print(p - dir * .24, .038, .05))


## Presses the old trails into clean snow. Atmosphere calls this whenever it has cleared the snow; nothing here counts as a track for machines.
func lay_trails() -> void:
	if _trails.is_empty():
		_plan_trails()
	var fixed := _trails.size()
	# Hares know where the berries are. Tonight's runs go from patch to patch near where he starts out.
	var home: Transform3D = world.site(&"dugout")
	var from: Vector3 = world.site(&"start").origin
	for run in 2:
		var middle := from if run == 0 else home * Vector3(6, 0, 12)
		var at := middle + Vector3(6, 0, -5)
		var left: Array = world.forage_near(middle, 26.0).filter(func(s: Dictionary) -> bool: return s.kind == &"puolukka")
		for i in mini(left.size(), 5):
			var pick := 0
			for j in left.size():
				if at.distance_squared_to(left[j].pos) < at.distance_squared_to(left[pick].pos):
					pick = j
			var spot: Vector3 = left[pick].pos
			left.remove_at(pick)
			_hare(at, spot + (at - spot).normalized() * .4, i + run * 7)
			# Scraped here and there with the forepaws, without getting through.
			_print(spot + Vector3(.30, 0, .12), .15, .07)
			_print(spot + Vector3(-.12, 0, .30), .12, .05)
			at = spot
	for i in _trails.size() / 6:
		var a := i * 6
		var p := Vector3(_trails[a], 0, _trails[a + 1])
		if world.pit_rect().has_point(Vector2(p.x, p.z)):
			continue
		p.y = world.ground_height(p.x, p.z)
		Game.ask(Game.atmosphere, &"stamp", [p, _trails[a + 2], _trails[a + 3], Vector3(_trails[a + 4], 0, _trails[a + 5])])
	_trails.resize(fixed)


# ---------------------------------------------------------------- quiet life

## Now and then a spruce near the walker lets go of a load of snow: powder comes down through the crown and marks the drift under it.
## More often in wind and thaw, never in the dead cold. Not a noise that machines hear.
func _process(delta: float) -> void:
	_life -= delta
	if _life > 0:
		return
	var air: Dictionary = Game.ask(Game.atmosphere, &"weather", [], {})
	var wind := float(air.get("wind", .1))
	_life = _dice.randf_range(16, 48) * lerpf(1.2, .5, wind)
	var camera := get_viewport().get_camera_3d()
	if camera == null or float(air.get("temperature", -14)) < -30 or not (Game.playing() or Game.state == Game.State.MENU):
		return
	shed(camera.global_position, -camera.global_basis.z)


## Picks a laden spruce 7 to 24 m away, rather in view than behind, and drops its snow. Returns where, or Vector3.INF.
func shed(eye: Vector3, look: Vector3) -> Vector3:
	var data: PackedFloat32Array = world.forest.data
	var best := -1
	var most := -INF
	for t: int in world.forest._around(eye, 24):
		var a: int = t * Forest.STRIDE
		var d := Vector2(data[a] - eye.x, data[a + 1] - eye.z)
		var far := d.length()
		if far < 7 or far > 24 or data[a + 4] > 3 or data[a + 2] < 6 or data[a + 6] < .3:
			continue
		var worth := _dice.randf() * 1.5 + (d.x * look.x + d.y * look.z) / far
		if worth > most:
			most = worth
			best = t
	if best < 0:
		return Vector3.INF
	var a := best * Forest.STRIDE
	var turn := _dice.randf() * TAU
	var out := Vector3(cos(turn), 0, sin(turn))
	var root := Vector3(data[a], data[a + 9], data[a + 1])
	var tall := data[a + 2]
	var under := root
	for k in 4:
		var up := .66 - k * .16
		var reach: float = Forest.CROWN[int(data[a + 4])] * data[a + 3] * (1.0 - up)
		under = root + out * reach * .8
		Game.ask(Game.atmosphere, &"powder", [under + Vector3.UP * tall * up, out * .5 + Vector3.DOWN * (1.0 + k * .5), .7 + k * .2])
	Game.ask(Game.atmosphere, &"sift", [under + Vector3.UP * tall * .30, 2.6])
	under.y = world.ground_height(under.x, under.z)
	Game.ask(Game.atmosphere, &"stamp", [under, .34, .07])
	Game.ask(Game.audio, &"play", [&"forest/branch", under + Vector3.UP * 3, -16.0, .7])
	return under
