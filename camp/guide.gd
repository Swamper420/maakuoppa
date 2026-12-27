extends RefCounted
## Where the current task is and what the hand has to do next, worked out from how things stand at this moment. Because it is worked
## out and not triggered, nothing can be missed: the wrist shows it at any time, and it is said again to a man who gets nowhere.
##
## In the field a line is written when a step is new to him (the first two nights he meets it), and again when nothing has
## happened for a while. Three times, further and further apart; then he is left alone with it. aid/prompts: 0 never, 1 this, 2 every night.

const Writing := preload("res://camp/writing.gd")
const Plan := preload("res://camp/plan.gd")

const NEW_FOR := 2               # nights a step counts as new
const STALL := 38.0              # seconds without getting anywhere
const STALL_KNOWN := 80.0        # the same, for what he has done before
const TIMES := 3
## What cannot wait: seconds to the reminder.
const URGENT := {&"wreck": 14.0, &"skillet": 9.0, &"strike": 12.0, &"slit": 24.0, &"bow": 16.0, &"load": 18.0, &"shot": 26.0, &"eat": 14.0, &"pick": 16.0, &"shut": 16.0, &"down": 14.0}
const HATCH := Vector3(0.0, 0.0, Plan.LID_B.y + 0.65)      # where he stands to open it, in the frame of the dugout

var camp: Node
var _key := ""
var _age := 0.0
var _stall := 0.0
var _next := STALL
var _times := 0
var _said_first := false
var _mark := []
var _best := INF
var _last := {}                  # step -> clock of this helper when it was last written
var _now := 0.0
var _mine := ""                  # the text of ours that is still up, and until when
var _until := 0.0
var _warned := {}
var _forage := {}
var _look := 0.0
var _watch_t := 0.0             # how long he has been asked to look at the watch


func reset() -> void:
	_key = ""
	_mark = []
	_last.clear()
	_warned.clear()
	_forage = {}
	_now = 0.0
	_mine = ""
	_until = 0.0
	_watch_t = 0.0


# ------------------------------------------------------------------ where

## {name, pos}: the thing the current task is about. pos is Vector3.INF when there is nowhere to go.
func target(t: Dictionary) -> Dictionary:
	var home := {name = "The dugout", pos = camp.dugout.global_transform * HATCH}
	match t.get("type", &"sleep"):
		&"eat":
			var f := _food()
			return f if not f.is_empty() else {name = "Food", pos = Vector3.INF}
		&"reach":
			return {name = Writing.place(t.site), pos = camp._site(t.site).origin}
		&"take", &"break":
			var n := next_thing(t.get("what", &""))
			return {name = Writing.THINGS.get(t.get("what", &""), "It"), pos = n.global_position if n else camp._site(t.site).origin}
		&"bring":
			if carried(t.kind) >= int(t.goal - t.progress):
				return home
			var i := _loose(t.kind, 150.0)
			if i:
				return {name = Writing.ITEMS.get(t.kind, "It"), pos = i.global_position}
			if camp.director.walker_dead():
				return {name = "The wreck", pos = camp.director.unit().global_position}
			if t.has("from"):
				return {name = Writing.place(t["from"]), pos = camp._site(t["from"]).origin}
			return home
		&"wreck":
			var w: Node3D = camp.director.unit()
			return {name = "The unit", pos = w.global_position if w else home.pos}
		&"shot", &"wait":
			return home if not camp._is_in() else {name = "", pos = Vector3.INF}
	return home


## Nearest of what still has to be pulled loose or broken.
func next_thing(what: StringName) -> Node3D:
	var best: Node3D = null
	var me: Vector3 = camp.player_pos()
	var all: Array = []
	for n: Variant in camp.things._all:
		if is_instance_valid(n) and not n.done and n.what == what:
			all.append(n)
	for n: Variant in camp.things._site_handles:
		var h: Variant = camp.things._site_handles[n]
		if is_instance_valid(n) and is_instance_valid(h) and h.enabled and h.get_meta("what", &"") == what:
			all.append(n)
	for n: Node3D in all:
		if best == null or n.global_position.distance_to(me) < best.global_position.distance_to(me):
			best = n
	return best


func carried(kind: StringName) -> int:
	var n := 0
	for i: Variant in Game.ask(Game.player, &"carried", [], []):
		if is_instance_valid(i) and i.get("kind") == kind:
			n += 1
	return n


## A thing lying about that he could pick up.
func _loose(kind: StringName, radius: float) -> Node3D:
	var best: Node3D = null
	var me: Vector3 = camp.player_pos()
	for n in Grab.all:
		if not is_instance_valid(n) or not n is Item or n.kind != kind or n.stowed or n.hand >= 0 or not n.is_visible_in_tree():
			continue
		var d: float = n.global_position.distance_to(me)
		if d < radius:
			radius = d
			best = n
	return best


func _loose_food(radius: float) -> Node3D:
	var best: Node3D = null
	for kind: StringName in camp.TIN_FOOD:
		var n := _loose(kind, radius)
		if n:
			best = n
			radius = n.global_position.distance_to(camp.player_pos())
	return best


## The best food near him: uncovered already, or where he knows it grows. He keeps to one place until it is empty.
func _food() -> Dictionary:
	var seen := _loose_food(4.0)
	if seen:
		return {name = Writing.ITEMS.get(seen.kind, "Food"), pos = seen.global_position, open = true}
	var me: Vector3 = camp.player_pos()
	for radius: float in [30.0, 80.0, 240.0]:
		var best := {}
		var cost := INF
		for f: Dictionary in Game.ask(Game.world, &"forage_near", [me, radius], []):
			var c: float = camp._flat(f.pos, me) - 0.08 * float(f.amount) * float(Defs.item(f.kind).get("kcal", 0.0))
			if f.id == _forage.get("id", -1):
				c -= 8.0
			if c < cost:
				cost = c
				best = f
		if not best.is_empty():
			_forage = best
			return {name = Writing.FORAGE.get(best.kind, "Food under the snow"), pos = best.pos}
	return {}


func metres(pos: Vector3) -> float:
	return camp._flat(camp.player_pos(), pos)


## "The dugout, 140 m south-west", or "" when he is there.
func where(t: Dictionary) -> String:
	var g := target(t)
	if g.pos == Vector3.INF or (camp._is_in() and _at_home(t)):
		return ""
	return "%s, %s" % [g.name, way(g.pos)]


## Far things by the compass, near things by his own left and right.
func way(pos: Vector3) -> String:
	var to: Vector3 = pos - camp.player_pos()
	var d := Vector2(to.x, to.z).length()
	if d < 8.0:
		var ahead: Vector3 = Game.ask(Game.player, &"look_dir", [], Vector3.FORWARD)
		return Writing.near(to, ahead, d)
	return "%s %s" % [Writing.metres(d), Writing.compass(to)]


func _at_home(t: Dictionary) -> bool:
	if t.get("type", &"sleep") == &"bring":
		return carried(t.kind) >= int(t.goal - t.progress)
	return t.get("type", &"sleep") in [&"home", &"shot", &"wait", &"survive", &"sweep", &"sleep"]


# ------------------------------------------------------------------ how

## The step that comes next: {id, vars}, or {} when there is nothing to say.
func step() -> Dictionary:
	var t: Dictionary = camp.tasks.current()
	var type: StringName = t.get("type", &"sleep")
	var inside: bool = camp._is_in()
	var act: int = camp.director.act
	var D: GDScript = camp.Director
	if act in [D.Act.DRIFT, D.Act.ROOF, D.Act.STEP_DOWN]:
		return {}                                       # the director has the word
	if act == D.Act.FORAGE and int(Game.player.get("stance") if Game.player.get("stance") != null else 0) == Defs.Stance.PRONE:
		return _s(&"stand")
	if act == D.Act.FORAGE and _watch_t < 15.0 and not camp.campaign.taught.has(&"wrist"):
		return _s(&"watch")                             # while it is quiet
	match type:
		&"eat": return _eat(inside)
		&"reach": return _out_first(inside, &"go", t)
		&"take", &"break":
			if inside:
				return _out_first(true, &"go", t)
			var what: StringName = t.get("what", &"")
			var n := next_thing(what)
			if n == null or metres(n.global_position) > 3.2:
				return _s(&"go", {where = where(t)})
			return _s(what, {left = Writing.count(int(t.goal - t.progress))})
		&"bring":
			if carried(t.kind) >= int(t.goal - t.progress):
				return _homeward(&"")
			if inside:
				return _out_first(true, &"go", t)
			var i := _loose(t.kind, 2.6)
			if i:
				return _s(&"take")
			if camp.director.walker_dead() and metres(camp.director.unit().global_position) < 3.0:
				return _s(&"harvest")
			return _s(&"go", {where = where(t)})
		&"home":
			return _homeward(&"")
		&"shot": return _shot(inside)
		&"wreck": return _wreck(inside)
		&"wait": return {}
		&"survive":
			if inside:
				return _s(&"survive_in") if camp.dugout.hatch_open < 0.05 else _s(&"shut")
			return _s(&"survive_out", {where = _home_way()})
		&"sweep":
			if inside:
				return _s(&"sweep_in") if camp.sealed() > 0.9 else _s(&"shut") if camp.dugout.hatch_open > 0.02 else _s(&"shut_slit")
			return _s(&"sweep_home", {where = _home_way()}) if not camp.director._was_line else _s(&"sweep_out", {where = _home_way()})
	return _homeward(&"bunk")


static func _s(id: StringName, vars := {}) -> Dictionary:
	return {id = id, vars = vars}


func _home_way() -> String:
	return "The dugout, " + way(camp.dugout.global_transform * HATCH)


func _out_first(inside: bool, then: StringName, t: Dictionary) -> Dictionary:
	if inside:
		return _s(&"up") if camp.dugout.hatch_open > 0.6 else _s(&"out")
	return _s(then, {where = where(t)})


## To the hatch, through it, and shut it. `then` is what he does once inside.
func _homeward(then: StringName) -> Dictionary:
	if camp._is_in():
		if camp.dugout.hatch_open > 0.02:
			var l: Vector3 = camp.dugout.to_local(camp.player_pos())
			return _s(&"down") if l.z > 2.3 else _s(&"shut")
		return _s(then) if then != &"" else {}
	if metres(camp.dugout.global_transform * HATCH) < 7.0:
		return _s(&"down") if camp.dugout.hatch_open > 0.6 else _s(&"hatch")
	return _s(&"go", {where = _home_way()})


func _eat(inside: bool) -> Dictionary:
	for i in 2:
		var h: Variant = Game.ask(Game.player, &"held", [i], null)
		if h is Node3D and Defs.item(h.get("kind")).get("use", "") == "food":
			return _s(&"eat")
	if inside:
		for kind: StringName in camp.TIN_FOOD:
			if int(camp.campaign.stash.get(kind, 0)) > 0:
				return _s(&"tin")
		return _out_first(true, &"go", camp.tasks.current())
	for i: Variant in Game.ask(Game.player, &"carried", [], []):
		if is_instance_valid(i) and Defs.item(i.get("kind")).get("use", "") == "food":
			return _s(&"coat")
	var f := _food()
	if f.is_empty():
		return _s(&"no_food")
	if f.has("open"):
		return _s(&"pick")
	return _s(&"dig" if metres(f.pos) < 2.2 else &"forage", {where = "%s, %s" % [f.name, way(f.pos)]})


func _hand_kind(i: int) -> StringName:
	var h: Variant = Game.ask(Game.player, &"held", [i], null)
	return StringName(str(h.get("kind"))) if h is Node3D and h.get("kind") != null else &""


func _shot(inside: bool) -> Dictionary:
	if not camp.director.at_slit():
		return _s(&"loose")
	if not inside:
		return _homeward(&"")
	var bow: Variant = Game.ask(Game.arms, &"crossbow", [], null)
	if bow is Node3D and bow.has_method(&"broken") and bow.broken():
		return _s(&"mend")
	var main := int(Settings.value("vr/dominant_hand"))
	var ready: bool = bow is Node3D and bow.has_method(&"ready_to_fire") and bow.ready_to_fire()
	if not ready and bow is Node3D:
		var n := 0
		var q: Dictionary = Game.ask(Game.arms, &"bolts", [], {})
		for k: Variant in q:
			n += int(q[k])
		if n == 0:
			return _s(&"no_bolts")
	if camp.dugout.shutter_open < 0.5:
		return _s(&"slit")
	if _hand_kind(main) != &"crossbow":
		return _s(&"bow")
	return _s(&"shot") if ready else _s(&"load")


func _wreck(inside: bool) -> Dictionary:
	var w: Node3D = camp.director.unit()
	if w == null or w.get("downed") != true:
		return _s(&"loose")
	if inside:
		return _s(&"up") if camp.dugout.hatch_open > 0.6 else _s(&"out")
	if metres(w.global_position) > 3.5:
		return _s(&"wreck", {where = way(w.global_position)})
	if _hand_kind(int(Settings.value("vr/dominant_hand"))) != &"skillet":
		return _s(&"skillet")
	return _s(&"strike")


## The next step in words, for the wrist. "" when prompts are off or there is nothing to do but wait.
func how() -> String:
	if camp._prompts == 0:
		return ""
	var s := step()
	# The way and the distance stand right above it on the card.
	if s.is_empty() or s.id in [&"go", &"watch"]:
		return ""
	return Writing.prompt(s.id, words(s.vars))


## Every {word} the texts may use, named after the bindings as they are set now.
func words(vars := {}) -> Dictionary:
	var main := int(Settings.value("vr/dominant_hand"))
	var move := int(Settings.value("ctl/move_hand"))
	var side := ["left", "right"]
	var d := {
		weapon = Game.ask(Game.ui, &"control", [&"weapon"], "A" if main == 1 else "X"),
		stance = Game.ask(Game.ui, &"control", [&"stance"], "B" if move == 0 else "Y"),
		wrist = side[1 - main], move = side[move], turn = side[1 - move],
		grip = "press Grip" if int(Settings.value("ctl/grab_mode")) == 1 else "hold Grip",
		stow = "Press Grip again" if int(Settings.value("ctl/grab_mode")) == 1 else "Let go",
		shiver = "hold both grips still, hands empty" if Settings.value("access/no_shake") else "hold both grips and shake your arms",
	}
	d.merge(vars, true)
	return d


# ------------------------------------------------------------------ when

func say(id: StringName, vars := {}, times_known := true) -> void:
	if camp._prompts == 0:
		return
	_mine = Writing.prompt(id, words(vars))
	if _mine == "":
		return
	var secs := Writing.seconds(_mine)
	_until = _now + secs
	_last[id] = _now
	if times_known and not camp._prompted.has(id):
		camp.campaign.taught[id] = int(camp.campaign.taught.get(id, 0)) + 1
	camp._prompted[id] = true
	Events.prompt.emit(_mine, secs)


func is_new(id: StringName) -> bool:
	return camp._prompts == 2 or int(camp.campaign.taught.get(id, 0)) < NEW_FOR


func tick(delta: float) -> void:
	_now += delta
	if camp._prompts == 0 or camp._ending:
		return
	if Game.ask(Game.player, &"is_pinned", [], false):
		_stall = 0.0
		return
	if _warn() or _dusk():
		return
	var s := step()
	var id: StringName = s.get("id", &"")
	var t: Dictionary = camp.tasks.current()
	var key := "%s %s" % [t.get("id", &"sleep"), id]
	if key != _key:
		if _until > _now and _mine != "" and id != &"" and not _warned.has(_mine):   # done, or no longer true
			Events.prompt.emit("", 0.0)
			_until = _now
		_key = key
		_age = 0.0
		_stall = 0.0
		_times = 0
		_said_first = false
		_best = INF
		_mark = []
	if id == &"":
		return
	_age += delta
	_stall += delta
	if id == &"watch":
		_watch_t += delta
	_progress(t)
	if _age < 0.6 or _until > _now:
		if _until > _now:
			_stall = 0.0
		return
	if not _said_first:
		_said_first = true
		_next = float(URGENT.get(id, STALL)) if is_new(id) else STALL_KNOWN
		if id in [&"go", &"forage"] and not camp.campaign.taught.has(&"wrist") and _far(t):
			say(&"watch", {}, false)
			_next = 12.0
			return
		# Not the same thing twice within half a minute because he took a step back.
		if is_new(id) and _now - float(_last.get(id, -99.0)) > 30.0 and not (id == &"go" and camp._prompted.has(id)):
			say(id, s.vars)
		return
	if _stall >= _next and _times < TIMES:
		_times += 1
		_stall = 0.0
		_next = maxf(_next * 1.7, STALL)
		say(id, s.vars)


func _far(t: Dictionary) -> bool:
	var g := target(t)
	return g.pos != Vector3.INF and metres(g.pos) > 6.0


## Getting somewhere: figures that rise, metres that shrink, snow that leaves the hole.
func _progress(t: Dictionary) -> void:
	var g := target(t) if t.get("type", &"") != &"" else {pos = Vector3.INF}
	var m := [t.get("progress", 0.0), int(camp._led.get("digs", 0)) / 6 if t.get("type", &"") == &"eat" else 0]
	if m != _mark:
		_mark = m
		_stall = 0.0
	if g.pos != Vector3.INF:
		var d := metres(g.pos)
		if d < _best - 10.0:
			_best = d
			_stall = 0.0


## Before he goes out: is there something to spend? Said once, and before the way out.
func _dusk() -> bool:
	if camp._prompted.has(&"dusk"):
		return _until > _now and _warned.has(_mine)
	if camp.night() < 2 or not camp._is_in() or camp._clock > 20.2:
		return false
	camp._prompted[&"dusk"] = true
	var what: String = camp.affordable()
	if what != "":
		say(&"afford", {what = what}, false)
	elif is_new(&"bench"):
		say(&"bench")
	else:
		return false
	_warned[_mine] = true
	return true


## What does not belong to the task but to staying alive. True while such a line is up.
func _warn() -> bool:
	if _until > _now and _warned.has(_mine):
		return true
	_look += 0.1
	if _look < 0.5 or camp._is_in() or camp.director.act != camp.Director.Act.NONE:
		return false
	_look = 0.0
	var me: Vector3 = camp.player_pos()
	var id: StringName = &""
	for m: Variant in Game.ask(Game.machines, &"all", [], []):
		if not is_instance_valid(m) or m.get("alive") == false or m.get("downed") == true:
			continue
		var d: float = camp._flat(m.global_position, me)
		if m.get("kind") == &"drone":
			if d < 60.0 and float(Game.ask(Game.player, &"buried", [], 0.0)) < 0.4:
				id = &"drone"
		elif d < 34.0 and id == &"":
			id = &"hunter"
	var body: Variant = Game.player.get("body") if Game.player else null
	var core := float(body.get("core")) if body and body.get("core") != null else 37.0
	if id == &"" and core < 35.4:
		id = &"cold"
	if id == &"" or (id != &"cold" and not is_new(id)) or _now - float(_last.get(id, -999.0)) < 150.0:
		return false
	if id != &"cold" and camp._prompts == 1 and camp._prompted.has(id):
		return false
	if _until > _now and id == &"cold":
		return false
	say(id, {where = _home_way()})
	_warned[_mine] = true
	return true


func wrist_read() -> void:
	camp.campaign.taught[&"wrist"] = 1
	if _until > _now and _mine == Writing.prompt(&"watch", words()):
		Events.prompt.emit("", 0.0)
		_until = _now
