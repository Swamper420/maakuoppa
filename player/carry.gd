extends RefCounted
## What hangs on Pekka: bow over the shoulder, skillet at the back of the belt, a coat pocket, bolts through Arms.

const LIMIT := 9.0                       # kg in the coat
const POCKET_ORDER := ["food", "tool", "salvage", "ammo"]

var back: Item
var hip: Item
var pocket: Array[Item] = []
var mouth: Item                          # the twig


static func use_of(item: Item) -> String: return Defs.item(item.kind).get("use", "tool")


func load_kg() -> float:
	var s := 0.0
	for it in pocket:
		if is_instance_valid(it): s += float(Defs.item(it.kind).get("kg", 0.2))
	return s


## 1 with an empty coat, about 0.72 with nine kilos in it.
func pace() -> float: return 1.0 - 0.28 * pow(clampf(load_kg() / LIMIT, 0.0, 1.2), 1.4)


func room_for(item: Item) -> bool:
	match item.slot:
		&"back": return not is_instance_valid(back) or back == item
		&"hip": return not is_instance_valid(hip) or hip == item
		&"quiver":
			return true
	return load_kg() + float(Defs.item(item.kind).get("kg", 0.2)) <= LIMIT + 0.001


## Puts a free item (not in a hand) in its place.
func put(item: Item) -> bool:
	if not room_for(item): return false
	match item.slot:
		&"back": back = item
		&"hip": hip = item
		&"quiver":
			if item.kind == &"bolt" and not Game.ask(Game.arms, &"quiver_put", [item], false): return false
			if item.kind == &"bolt": return true          # Arms counts it and takes the item away
			pocket.append(item)
		_: pocket.append(item)
	item.visible = false
	item.stow(item.slot)
	return true


## Takes it off the body, ready to be grabbed.
func take(item: Item) -> void:
	if back == item: back = null
	if hip == item: hip = null
	if mouth == item: mouth = null
	pocket.erase(item)
	item.unstow()
	item.visible = true


func clean() -> void:
	if back and (not is_instance_valid(back) or not back.is_inside_tree()): back = null
	if hip and (not is_instance_valid(hip) or not hip.is_inside_tree()): hip = null
	if mouth and (not is_instance_valid(mouth) or not mouth.is_inside_tree()): mouth = null
	for k in range(pocket.size() - 1, -1, -1):
		if not is_instance_valid(pocket[k]) or not pocket[k].is_inside_tree() or not pocket[k].stowed: pocket.remove_at(k)


## What the hand finds first in the pocket: food, then small things, then metal.
func front(use := "") -> Item:
	var best: Item = null; var score := 99
	for it in pocket:
		if it.kind == &"twig" and use == "": continue
		var u := use_of(it)
		if use != "" and u != use: continue
		var s := POCKET_ORDER.find(u)
		if s <= score: best = it; score = s
	return best


func find(kind: StringName) -> Item:
	for it in pocket:
		if it.kind == kind: return it
	return null


func all() -> Array[Item]:
	clean()
	var out: Array[Item] = []
	for it: Item in [back, hip, mouth]:
		if it: out.append(it)
	out.append_array(pocket)
	return out
