extends StaticBody3D
## Something built that breaks under enough blows: the ground anchors of the uplink and the power cabinet of the yard.
## Bolts and the skillet call on_hit() as docs/ARCHITECTURE.md describes. energy is in joules; a bolt carries 60 to 115 J.

signal struck(info: Dictionary)
signal broke()

var toughness := 260.0             # joules it takes
var blade := 1.0                   # how well bolts work on it, against the skillet
var surface: StringName = &"metal"
var taken := 0.0
var broken := false


func setup(zone: StringName, joules: float, bolt_share: float) -> void:
	collision_layer = Defs.L_WORLD
	collision_mask = 0
	toughness = joules
	blade = bolt_share
	set_meta("zone", zone)
	set_meta("surface", surface)
	set_meta("hit_owner", self)


func health() -> float:
	return clampf(1.0 - taken / toughness, 0, 1)


func on_hit(info: Dictionary) -> Dictionary:
	var by := str(info.get("by", "bolt"))
	if not broken:
		taken += float(info.get("energy", 60.0)) * (blade * (.7 + float(info.get("pierce", .35))) if by == "bolt" else 1.0)
		struck.emit(info)
		if taken >= toughness:
			broken = true
			broke.emit()
	return {stop = true, stick = by == "bolt" and float(info.get("pierce", 0)) > .5, broke = by == "bolt" and float(info.get("pierce", 0)) < .5, surface = surface}


func repair() -> void:
	taken = 0
	broken = false
