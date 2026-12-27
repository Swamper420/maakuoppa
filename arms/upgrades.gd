extends RefCounted
## Everything that can be fitted at the bench. A Hunter-Killer gives about 2 wire, 1 battery, 1 hydraulic, 1 optic,
## 1 carbon; a drone 1 battery, 1 optic, 1 wire. Seven careful nights pay for most of the list, not for all of it.
## bit: visible part on the bow (see tools/model_bow.py). Numbers are read through Arms.stat().

const LIST := [
	{id = &"sling", name = "Sling", tier = 1, needs = &"", where = "bow", bit = 7,
		cost = {&"wire": 2}, stat = {ready = 0.5, steady = 0.4, span = -0.12, load = -0.25},
		text = "Braided wire faced with birch bark. Braces the stock for steadier aim, quicker handling, and faster loading."},
	{id = &"second_leaf", name = "Second ski leaf", tier = 1, needs = &"", where = "bow", bit = 1,
		cost = {&"wood": 2, &"wire": 3}, stat = {speed = 6.0, pull = 0.15},
		text = "A shorter leaf from the tail of the same ski, lashed in front of the first. The bolt leaves 6 m/s faster; the pull is heavier."},
	{id = &"damping", name = "Damped limbs", tier = 1, needs = &"", where = "bow", bit = 5,
		cost = {&"hydraulic": 1, &"wire": 1}, stat = {loud = -0.45, wear = -0.3},
		text = "Rings of hydraulic hose on the ski and the string. The shot carries about half as far, and the ski suffers less."},
	{id = &"big_quiver", name = "Quiver for ten", tier = 1, needs = &"", where = "body", bit = 0,
		cost = {&"carbon": 1, &"wire": 1}, stat = {quiver = 4},
		text = "A carbon plate rolled into the old quiver. Holds ten bolts instead of six."},
	{id = &"mitten_lining", name = "Mitten linings", tier = 1, needs = &"", where = "body", bit = 0,
		cost = {&"wool": 1}, stat = {},
		text = "Dry wool inside the leather. Fingers stay usable longer, and wet mittens stiffen more slowly."},
	{id = &"bed_warmer", name = "Bed-warmer", tier = 1, needs = &"", where = "dugout", bit = 0,
		cost = {&"battery": 2, &"wire": 1}, stat = {},
		text = "Two cell packs under the reindeer hide, discharging slowly. The bunk returns body heat about twice as fast."},
	{id = &"heavy_string", name = "Heavy string", tier = 2, needs = &"second_leaf", where = "bow", bit = 2,
		cost = {&"wire": 4}, stat = {speed = 5.0, loud = 0.25, pull = 0.1},
		text = "Five strands of relay copper instead of three. Wastes less of the ski's work: 5 m/s more, and a louder release."},
	{id = &"spanner", name = "Hydraulic spanner", tier = 2, needs = &"", where = "bow", bit = 3,
		cost = {&"hydraulic": 2, &"battery": 1, &"wire": 1}, stat = {pull = -0.5, span = -0.4},
		text = "An actuator on the stock shares the pull. Spanning takes a little over half the time and half the strength."},
	{id = &"sight", name = "Optic sight", tier = 2, needs = &"", where = "bow", bit = 4,
		cost = {&"optic": 2, &"battery": 1, &"wire": 1}, stat = {},
		text = "Lens and emitter from a sensor head, marked for 10, 20, 30 and 40 metres. The cell lights it for about eight minutes a night."},
	{id = &"carbon_heads", name = "Carbon heads", tier = 2, needs = &"", where = "bow", bit = 0,
		cost = {&"carbon": 1}, stat = {},
		text = "A jig for grinding armour plate into blades. They cut deeper than ceramic and seldom break."},
	{id = &"cell_heads", name = "Cell heads", tier = 2, needs = &"", where = "bow", bit = 0,
		cost = {&"battery": 1, &"wire": 2}, stat = {},
		text = "One lithium cell behind two copper points. It discharges into whatever it enters and stops a unit for about nine seconds."},
	{id = &"listening_antenna", name = "Listening antenna", tier = 2, needs = &"", where = "dugout", bit = 0,
		cost = {&"antenna": 1, &"wire": 2, &"battery": 1}, stat = {},
		text = "Receives the units' position reports. In the dugout you can hear which way the nearest patrol is moving."},
	{id = &"carbon_back", name = "Carbon backing", tier = 3, needs = &"second_leaf", where = "bow", bit = 6,
		cost = {&"carbon": 3, &"wire": 2}, stat = {speed = 5.0, wear = -0.3},
		text = "Strips of armour plate bound along the front of the ski. Another 5 m/s, and the wood is less likely to split."},
]


static func find(id: StringName) -> Dictionary:
	for u: Dictionary in LIST:
		if u.id == id:
			return u
	return {}


## Recipes for bolts at the bench. needs: upgrade that must be there first.
const BOLTS := {
	&"mug": {cost = {&"wood": 1, &"shard": 1}, n = 3, needs = &""},
	&"carbon": {cost = {&"wood": 1, &"carbon": 1}, n = 3, needs = &"carbon_heads"},
	&"shock": {cost = {&"wood": 1, &"battery": 1}, n = 2, needs = &"cell_heads"},
}
