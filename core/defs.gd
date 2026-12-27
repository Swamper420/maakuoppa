class_name Defs
extends RefCounted
## Shared constants. Owned by core. Balance numbers that more than one module needs live here.

# physics layers (bit values)
const L_WORLD := 1      # ground, rocks, buildings, dugout
const L_ITEM := 2
const L_PLAYER := 4
const L_MACHINE := 8
const L_TRUNK := 16     # tree trunks near the player and machines
const L_HANDLE := 32
const L_UI := 64
const L_HEAD := 128     # stops only the player's head: openings one sees and shoots through but does not climb out of
const L_SOLID := L_WORLD | L_TRUNK      # stops walking, bolts and sight

# render layers
const R_WORLD := 1
const R_VIEW := 2       # own hands and held things (no shadow from the moon, always drawn)

enum Stance { STAND, CROUCH, PRONE }
enum Hand { LEFT, RIGHT }

## Items. use: food | ammo | weapon | salvage | tool. kg is what the hand feels.
## kcal and warmth only for food. stash: counts as a stack in the dugout.
const ITEMS := {
	&"puolukka": {name = "Puolukka", gloss = "lingonberries", use = "food", kg = 0.04, kcal = 55.0, water = 0.06},
	&"sammal": {name = "Sammal", gloss = "moss", use = "food", kg = 0.05, kcal = 25.0, water = 0.03},
	&"mushroom": {name = "Kantarelli", gloss = "frozen chanterelle", use = "food", kg = 0.03, kcal = 35.0, water = 0.03},
	&"ration": {name = "Annos 7", gloss = "Directorate ration", use = "food", kg = 0.3, kcal = 420.0, water = 0.0},
	&"twig": {name = "Koivunoksa", gloss = "hollow birch twig", use = "tool", kg = 0.02},
	&"lighter": {name = "Tuohi ja sytytin", gloss = "birch bark and lighter", use = "tool", kg = 0.05},
	&"skillet": {name = "Paistinpannu", gloss = "cast-iron skillet", use = "weapon", kg = 2.4},
	&"crossbow": {name = "Mättääjä-3000", gloss = "crossbow", use = "weapon", kg = 3.1},
	&"bolt": {name = "Nuoli", gloss = "pine bolt", use = "ammo", kg = 0.06},
	&"wire": {name = "Kuparilanka", gloss = "spool of copper wire", use = "salvage", kg = 0.5},
	&"battery": {name = "Akku", gloss = "lithium cell pack", use = "salvage", kg = 1.1},
	&"hydraulic": {name = "Hydrauliikka", gloss = "actuator and hose", use = "salvage", kg = 1.6},
	&"optic": {name = "Optiikka", gloss = "optic sensor", use = "salvage", kg = 0.3},
	&"carbon": {name = "Hiilikuitu", gloss = "carbon-fibre plate", use = "salvage", kg = 0.4},
	&"antenna": {name = "Antenni", gloss = "directional antenna", use = "salvage", kg = 0.2},
	&"wood": {name = "Männynsäle", gloss = "seasoned pine stake", use = "salvage", kg = 0.4},
	&"shard": {name = "Mukinsirpale", gloss = "coffee-mug shards", use = "salvage", kg = 0.1},
	&"wool": {name = "Villalapaset", gloss = "dry wool mittens", use = "tool", kg = 0.15},
}

## Bolt heads. damage in joules at the target scaled by speed, pierce 0..1 against armour.
const HEADS := {
	&"mug": {name = "Mug shard", damage = 1.0, pierce = 0.35, breaks = 0.35},
	&"carbon": {name = "Carbon blade", damage = 1.3, pierce = 0.65, breaks = 0.12},
	&"shock": {name = "Cell head", damage = 0.7, pierce = 0.35, breaks = 1.0, stun = 9.0},
}

## Places on the map. Game.world.site(name) gives their transform (-Z is "front").
const SITES := [&"start", &"dugout", &"ridge", &"mast", &"cabin", &"lake", &"depot", &"uplink", &"stand", &"bog", &"menu"]
const MAP_HALF := 240.0       # playable area is x, z in -240..240, metres

## Dugout, in the frame of site "dugout": origin on the surrounding ground surface above the middle of the
## room, slit faces -Z, hatch and ramp at +Z.
const PIT_HALF := Vector3(1.5, 1.90, 1.7)     # room half width, depth below the surface, half length
const PIT_RAMP := 2.4                          # extra length behind the room for the ramp under the hatch

const NIGHT_MINUTES := 14.0   # real minutes from 20:00 to 06:00


static func item(kind: StringName) -> Dictionary:
	return ITEMS.get(kind, {})


## game/difficulty -> multipliers. senses scales machine detection, cold and hunger scale losses.
const DIFFICULTY := [
	{cold = 0.65, hunger = 0.7, senses = 0.7, reboot = 1.35},
	{cold = 1.0, hunger = 1.0, senses = 1.0, reboot = 1.0},
	{cold = 1.25, hunger = 1.25, senses = 1.3, reboot = 0.8},
	{cold = 1.5, hunger = 1.5, senses = 1.6, reboot = 0.65},
]


static func difficulty() -> Dictionary:
	return DIFFICULTY[int(Settings.value("game/difficulty"))]
