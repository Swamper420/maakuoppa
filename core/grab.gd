class_name Grab
extends RefCounted
## Registry of everything a hand can take hold of. Items and handles add themselves.
## A grabbable is any Node3D with: grab_distance(palm: Vector3, hand: int) -> float (INF when not grabbable now),
## grabbed(hand), let_go(hand, velocity, spin), and per-frame held(hand, palm: Transform3D, delta).

static var all: Array[Node3D] = []


static func add(n: Node3D) -> void:
	if n not in all:
		all.append(n)


static func remove(n: Node3D) -> void:
	all.erase(n)


## Closest grabbable whose own distance is under reach. Handles win over loose items at equal distance.
static func nearest(palm: Vector3, hand: int, reach := 0.14, ignore: Node3D = null) -> Node3D:
	var best: Node3D = null
	var best_d := reach
	for n in all:
		if n == ignore or not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		var d: float = n.grab_distance(palm, hand)
		if d < best_d:
			best_d = d
			best = n
	return best
