extends "res://arms/thing.gd"
## Loose things: food, salvage, tools. Everything about a kind is in the table.

## box: collision; half/sink: how it lies; hold: position in the palm, turn: degrees there; bites: how many mouthfuls.
const KINDS := {
	&"puolukka": {box = Vector3(0.07, 0.045, 0.06), half = 0.02, sink = 0.012, pose = &"pinch", hold = Vector3(0, -0.035, -0.045), bites = 2, reach = 0.03},
	&"sammal": {box = Vector3(0.09, 0.05, 0.08), half = 0.022, sink = 0.012, pose = &"cradle", hold = Vector3(0, -0.04, -0.035), bites = 2, reach = 0.03},
	&"mushroom": {box = Vector3(0.05, 0.05, 0.06), half = 0.02, sink = 0.012, pose = &"pinch", hold = Vector3(0, -0.035, -0.055), bites = 2, reach = 0.03},
	&"ration": {box = Vector3(0.11, 0.028, 0.062), half = 0.014, sink = 0.016, pose = &"fist", hold = Vector3(0, -0.028, -0.03), turn = Vector3(0, 90, 0), bites = 5},
	&"twig": {box = Vector3(0.014, 0.014, 0.2), half = 0.007, sink = 0.006, pose = &"pinch", hold = Vector3(0, -0.036, -0.075), turn = Vector3(0, 60, 0), reach = 0.03},
	&"lighter": {box = Vector3(0.05, 0.03, 0.085), half = 0.013, sink = 0.01, pose = &"fist", hold = Vector3(0, -0.028, -0.03)},
	&"wire": {box = Vector3(0.075, 0.075, 0.055), half = 0.036, sink = 0.022, pose = &"fist", hold = Vector3(0, -0.055, -0.03), turn = Vector3(0, 90, 0), flat = Vector3.BACK, half_lying = 0.027},
	&"battery": {box = Vector3(0.14, 0.062, 0.095), half = 0.031, sink = 0.035, pose = &"cradle", hold = Vector3(0, -0.055, -0.03), turn = Vector3(0, 90, 0)},
	&"hydraulic": {box = Vector3(0.06, 0.06, 0.29), half = 0.026, sink = 0.032, pose = &"fist", hold = Vector3(0, -0.044, -0.03), turn = Vector3(0, 90, 0)},
	&"optic": {box = Vector3(0.056, 0.056, 0.075), half = 0.027, sink = 0.02, pose = &"cradle", hold = Vector3(0, -0.045, -0.035)},
	&"carbon": {box = Vector3(0.17, 0.02, 0.23), half = 0.01, sink = 0.012, pose = &"flat", hold = Vector3(0, -0.026, -0.05), reach = 0.04},
	&"antenna": {box = Vector3(0.10, 0.03, 0.38), half = 0.012, sink = 0.014, pose = &"fist", hold = Vector3(0, -0.026, -0.03), turn = Vector3(0, 90, 0), reach = 0.03},
	&"wood": {box = Vector3(0.045, 0.04, 0.52), half = 0.019, sink = 0.02, pose = &"fist", hold = Vector3(0, -0.032, -0.03), turn = Vector3(0, 90, 0), reach = 0.05},
	&"shard": {box = Vector3(0.08, 0.03, 0.07), half = 0.01, sink = 0.01, pose = &"cradle", hold = Vector3(0, -0.03, -0.035), reach = 0.02},
	&"wool": {box = Vector3(0.15, 0.045, 0.24), half = 0.02, sink = 0.012, pose = &"fist", hold = Vector3(0, -0.035, -0.03), reach = 0.04},
}

var bites_total := 0
var bites_left := 0
var _bite_shift := Vector3.ZERO


func build(item_kind: StringName) -> void:
	var k: Dictionary = KINDS[item_kind]
	make(item_kind, k.box)
	half = k.get("half_lying", k.half)
	sink = k.sink
	pose = k.pose
	reach = k.get("reach", 0.02)
	flat = k.get("flat", Vector3.UP)
	bites_total = k.get("bites", 0)
	var r: Vector3 = k.get("turn", Vector3.ZERO)
	grip = Transform3D(Basis.from_euler(r * (PI / 180.0)), k.hold)


func fresh(opts: Dictionary) -> void:
	bites_left = int(opts.get("bites", bites_total))
	_show_bites()


## One mouthful. True when nothing is left.
func bite() -> bool:
	bites_left = maxi(bites_left - 1, 0)
	_show_bites()
	return bites_left == 0


## Baked stages where there are any (berries off the clump, the bitten end of the ration), otherwise it gets smaller.
func _show_bites() -> void:
	if bites_total == 0:
		return
	var stage := bites_total - bites_left
	var staged := StringName("%s_%d" % [kind, stage])
	model.visible = bites_left > 0
	if stage == 0 or Models.has(staged):
		model.mesh = Models.mesh(kind if stage == 0 else staged)
		model.scale = Vector3.ONE
	else:
		model.scale = Vector3.ONE * pow(maxf(float(bites_left) / bites_total, 0.05), 0.4)


func save_state() -> Dictionary:
	return {kind = kind, bites = bites_left} if bites_total else {kind = kind}


func load_state(d: Dictionary) -> void:
	bites_left = int(d.get("bites", bites_total))
	_show_bites()
