extends Node3D
## Camp: the maakuoppa, the campaign, the clock, the tasks and the save. See docs/ARCHITECTURE.md for the contract.
##
## nights.gd    what each night is           tasks.gd     which written task is current
## director.gd  who walks where and when     writing.gd   every word
## dugout.gd    the place and its handles    bench.gd     papers, shelf, bolts
## save.gd      the file                    guide.gd      where the task is, how it is done, when to say so

const Nights := preload("res://camp/nights.gd")
const Tasks := preload("res://camp/tasks.gd")
const Writing := preload("res://camp/writing.gd")
const Save := preload("res://camp/save.gd")
const Plan := preload("res://camp/plan.gd")
const Dugout := preload("res://camp/dugout.gd")
const Bench := preload("res://camp/bench.gd")
const Director := preload("res://camp/director.gd")
const Things := preload("res://camp/things.gd")
const Guide := preload("res://camp/guide.gd")

const DAY_KCAL := 110.0              # a day under the ground, asleep, beyond what the tin replaces unseen
const FULL := 2300.0
const START_BODY := {core = 36.9, energy = 1800.0, frost = {toes_l = 1, toes_r = 0, fingers_l = 0, fingers_r = 0, nose = 0}}
const START_STASH := {&"shard": 3, &"wood": 2}
const TIN_FOOD: Array[StringName] = [&"puolukka", &"ration", &"sammal", &"mushroom"]

var campaign := {}
var tasks := Tasks.new()
var guide := Guide.new()
var dugout: Dugout
var bench: Bench
var director: Director
var things: Things

var _night := {}                     # data of the current night
var _clock := 20.0
var _hold := 0.0                     # the clock waits at dusk while he is still at the bench
var _hour := 20
var _led := {}                       # ledger of the running night
var _ending := false
var _starting := 0                   # guards against overlapping starts
var _ask_until := 0.0                # second press on the bunk within this time means it
var _pos_last := Vector3.INF
var _slow := 0.0
var _turn := 0
var _inside_for := 0.0
var _prompted := {}
var _night_minutes := 14.0
var _prompts := 1
var _warm := 0.0
var _place_t := 0.0


func _ready() -> void:
	guide.camp = self
	dugout = Dugout.new()
	dugout.name = "Dugout"
	add_child(dugout)
	bench = Bench.new()
	bench.name = "Bench"
	bench.camp = self
	dugout.room.add_child(bench)
	things = Things.new()
	things.name = "Things"
	things.camp = self
	add_child(things)
	director = Director.new()
	director.name = "Director"
	director.camp = self
	add_child(director)
	campaign = _fresh()
	tasks.changed.connect(_task_changed)
	tasks.finished.connect(_task_finished)
	tasks.extra_finished.connect(_extra_finished)
	dugout.bunk_used.connect(_on_bunk)
	dugout.notebook_used.connect(func(_h: int) -> void: Game.ask(Game.ui, &"open_notebook", ["task"]))
	dugout.warmer_used.connect(_on_warmer)
	dugout.tin_used.connect(_on_tin)
	Settings.watch("game/night_length", self, func(v: Variant) -> void: _night_minutes = float(v))
	Settings.watch("aid/prompts", self, func(v: Variant) -> void:
		_prompts = int(v)
		if _prompts == 0:
			Events.prompt.emit("", 0.0))
	_listen()
	Game.state_changed.connect(func(s: int, _p: int) -> void:
		if s == Game.State.MENU:
			place_site())


func _listen() -> void:
	Events.ate.connect(_on_ate)
	Events.wrist_read.connect(func() -> void: guide.wrist_read())
	Events.snow_dug.connect(func(_p: Vector3, _h: int, _d: float, _a: float) -> void: _count(&"digs"))
	Events.bolt_fired.connect(func(_b: Dictionary) -> void: _count(&"shots"))
	Events.machine_destroyed.connect(_on_destroyed)
	Events.machine_down.connect(func(m: Node3D, _s: float) -> void:
		if m.get("kind") != &"drone":
			learn(&"downed"))
	Events.frostbite.connect(func(part: StringName, stage: int) -> void:
		if Game.playing():
			_led.frost.append({part = part, stage = stage}))
	Events.player_down.connect(_on_player_down)
	Events.detection.connect(func(level: float, m: Node3D) -> void:
		if Game.playing():
			_led.seen = maxf(_led.seen, level)
			if level > 0.7 and m:
				learn(&"spotted_drone" if m.get("kind") == &"drone" else &"spotted_hunter"))
	Events.machine_state.connect(func(m: Node3D, s: StringName, was: StringName) -> void:
		if not Game.playing():
			return
		if s == &"follow":
			learn(&"tracked")
		elif s == &"pin":
			_led.captures += 1
			learn(&"captured")
		elif s == &"track" and was != &"track":
			_led.tracked += 1)
	Events.machine_step.connect(func(m: Node3D, _p: Vector3, _w: float) -> void: _met(m))
	Events.spotlight.connect(func(m: Node3D, on: bool) -> void:
		if on:
			_met(m))
	Events.alert_changed.connect(func(l: int) -> void:
		if Game.playing():
			campaign.alert = maxf(campaign.alert, float(l))
			if l >= 2:
				learn(&"alert", 2))


# ================================================================== contract: the campaign

func new_campaign() -> void:
	var old := campaign
	campaign = _fresh()
	campaign.totals.lives = int(old.get("totals", {}).get("lives", 0)) + 1
	Save.erase()
	start_night(1)


func has_save() -> bool:
	return Save.exists()


func continue_campaign() -> void:
	var d := Save.read()
	if d.is_empty():
		new_campaign()
		return
	campaign = _whole(d)
	start_night(int(campaign.night))


func next_night() -> void:
	start_night(int(campaign.night))


func retry_night() -> void:
	var lost: int = campaign.totals.lost
	var d := Save.read()
	if not d.is_empty() and int(d.get("night", 0)) == night():
		campaign = _whole(d)
		campaign.totals.lost = maxi(lost, campaign.totals.lost)
	start_night(night())


func quit_to_menu() -> void:
	_starting += 1
	var ticket := _starting
	_ending = true
	director.stop()
	things.clear()
	Game.paused = false
	Game.ask(Game.ui, &"close")
	Game.ask(Game.player, &"set_control", [false])
	Events.prompt.emit("", 0.0)
	Events.fade.emit(1.0, 0.4)
	await get_tree().create_timer(0.45).timeout
	if ticket != _starting:
		return
	Game.ask(Game.machines, &"clear")
	Game.ask(Game.player, &"strip")
	for f: StringName in [&"crossbow", &"skillet"]:
		var weapon: Variant = Game.ask(Game.arms, f, [], null)
		if weapon is Node3D:
			if weapon.has_method(&"unload"):
				var bolt: Variant = weapon.unload()
				if bolt is Node3D:
					Game.ask(Game.arms, &"remove_item", [bolt])
			if weapon.has_method(&"stow"):
				var slot_val: Variant = weapon.get("slot")
				weapon.stow(slot_val if slot_val != null else &"back")
			weapon.visible = false
	Game.ask(Game.arms, &"clear_loose")
	dugout.set_hatch(false)
	dugout.set_shutter(false)
	_set_in(false)
	_ending = false
	Game.set_state(Game.State.MENU)
	var menu := _site(&"menu")
	Game.ask(Game.player, &"place", [menu, Defs.Stance.STAND])
	Game.ask(Game.player, &"set_control", [true])
	Events.fade.emit(0.0, 0.8)
	Game.ask(Game.ui, &"open_menu", ["main"])


func start_night(n: int) -> void:
	n = maxi(n, 1)
	_starting += 1
	var ticket := _starting
	_ending = false
	Game.paused = false
	if int(campaign.night) != n:                       # --night=N, or a tester
		_pretend(n)
	_night = Nights.get_night(n, campaign.seed)
	Game.set_state(Game.State.LOADING)
	Events.prompt.emit("", 0.0)
	Events.fade.emit(1.0, 0.0 if Game.has_arg("shot") else 0.5)
	Game.ask(Game.player, &"set_control", [false])
	director.stop()
	await get_tree().create_timer(0.1 if Game.has_arg("shot") else 0.55).timeout
	if ticket != _starting:
		return
	Game.ask(Game.ui, &"close")
	_reset_ledger()
	place_site()

	# the forest
	Game.ask(Game.machines, &"clear")
	Game.ask(Game.player, &"strip")
	Game.ask(Game.arms, &"clear_loose")
	Game.ask(Game.world, &"reset_forage", [n + int(campaign.days_extra)])
	Game.ask(Game.atmosphere, &"clear_tracks")
	Game.ask(Game.atmosphere, &"set_weather", [_night.weather, 0.0])
	_clock = 20.0
	_hour = 20
	_turn = 0
	Game.ask(Game.atmosphere, &"set_hour", [_clock])

	# the man and his things
	if not campaign.arms.is_empty():
		Game.ask(Game.arms, &"load_state", [campaign.arms])
	elif Game.arms and Game.arms.has_method(&"reset"):
		Game.arms.reset()
	Game.ask(Game.player, &"load_state", [campaign.player])
	_equip()
	dugout.set_hatch(false)
	dugout.set_shutter(false)
	dugout.reset_handles()
	dugout.has_warmer = _has_warmer()
	dugout.warmer.enabled = dugout.has_warmer
	dugout.warmer_on = false
	dugout.set_weather(_night.weather)
	sync_dugout()
	var waking: bool = _night.get("start", &"dugout") == &"start"
	_set_in(not waking)
	if waking:
		Game.ask(Game.player, &"place", [_site(&"start"), Defs.Stance.PRONE])
		_first_drift()
		_hold = 0.0
	else:
		Game.ask(Game.player, &"place", [wake_place(), Defs.Stance.STAND])
		# Do not leave a player who stays under cover waiting at dusk.
		_hold = 0.0 if _night.tasks[0].type in [&"survive", &"sweep"] else 240.0
	things.place(_night)
	Game.ask(Game.machines, &"set_alert", [int(campaign.alert), &"dusk"])
	tasks.setup(_night.tasks, _night.get("extras", []))
	guide.reset()
	if not Save.write(_dusk()):
		Events.caption.emit("The notebook will not take the pencil. This night is not saved.", &"note", 6.0)
	if Game.machines and Game.machines.has_method(&"warm_up") and not Game.has_arg("no-warm"):
		await Game.machines.warm_up()
	for i in 4:
		await get_tree().physics_frame
	if ticket != _starting:
		return
	director.begin(_night)
	Game.set_state(Game.State.PLAYING)
	Game.ask(Game.player, &"set_control", [true])
	Events.night_started.emit(n)
	Events.objective_changed.emit(objective())
	Events.fade.emit(0.0, 0.2 if Game.has_arg("shot") else 3.0)
	if Game.has_arg("skip-to"):
		skip_to(Game.arg("skip-to"))


## The night is over, one way or the other. result: {survived, reason}; Camp adds the ledger.
func end_night(result: Dictionary) -> void:
	if _ending or not Game.playing():
		return
	_ending = true
	var r := _result(result)
	director.stop()
	Events.prompt.emit("", 0.0)
	Game.ask(Game.player, &"set_control", [false])
	if r.survived:
		_settle(r)
	else:
		campaign.totals.lost += 1
		var kept := Save.read()
		if not kept.is_empty():                        # he keeps the count, nothing else
			kept.totals.lost = campaign.totals.lost
			Save.write(kept)
		r.text = Writing.lost(r.reason, _clock)
		r.lesson = Writing.lesson(r.reason, guide.words())
	Events.night_over.emit(r.night, r)
	Events.fade.emit(1.0, 2.2 if r.survived else 1.4)
	var ticket := _starting
	Game.set_state(Game.State.NIGHT_END if r.survived else Game.State.DEAD)
	await get_tree().create_timer(2.6).timeout
	if ticket != _starting:
		return
	Game.ask(Game.machines, &"clear")
	if Game.ui and Game.ui.has_method(&"night_report"):
		Events.fade.emit(0.35, 0.8)
		Game.ui.night_report(r)
	else:                                              # nobody to show it to
		if r.survived:
			next_night()
		else:
			retry_night()


func night() -> int:
	return int(_night.get("night", campaign.night))


func clock() -> float:
	return _clock


func night_info(n: int) -> Dictionary:
	var d := Nights.get_night(n, campaign.seed)
	return {
		night = n, name = d.name, gloss = d.gloss, weather = d.weather, brief = d.brief, tasks = d.tasks,
		site = d.tasks[0].get("site", &"") if d.tasks.size() > 0 else &"", winter = n > Nights.STORY,
	}


func objective() -> Dictionary:
	var o := tasks.objective()
	var t := tasks.current()
	o.night = night()
	o.state = Writing.progress(t, guide.carried(t.kind) if t.get("type", &"") == &"bring" and Game.playing() else 0)
	o.where = ""
	o.how = ""
	o.pos = Vector3.INF
	if not Game.playing():
		return o
	if tasks.complete():
		var need := Nights.needed_kcal(night(), campaign.seed)
		o.text = "The work is done. Go home, shut the hatch and lie down on the bunk."
		if _led.eaten_kcal < need * 0.6 and _clock < 27.5:
			o.text = "The work is done. Look for more food, or go home and sleep."
	o.where = guide.where(t)
	if o.where != "":
		o.pos = guide.target(t).pos
	o.how = guide.how()
	return o


## The night's tasks as they stand, for the notebook and the report: [{id, label, text, state, done, skipped, now}], and the same
## for what was worth doing on the way.
func task_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in tasks.list.size():
		var t: Dictionary = tasks.list[i]
		out.append({id = t.id, label = t.get("label", ""), text = t.text, state = Writing.progress(t), done = t.done, skipped = t.id in tasks.skipped, now = i == tasks.at})
	return out


func extra_list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for t in tasks.extras:
		out.append({id = t.id, label = t.label, text = t.text, state = Writing.progress(t), done = t.done})
	return out


## The second task, the one nobody writes down, and the hours that are left: {eaten, needed, hours}.
func supper() -> Dictionary:
	return {eaten = _led.get("eaten_kcal", 0.0), needed = Nights.needed_kcal(night(), campaign.seed), hours = maxf(Nights.DAWN - _clock, 0.0)}


func stash() -> Dictionary:
	return campaign.stash


func tally() -> Dictionary:
	var t: Dictionary = campaign.totals.duplicate()
	t.night = campaign.night
	if Game.playing():
		t.kcal += _led.eaten_kcal
		t.hunters += _led.hunters
		t.drones += _led.drones
		t.metres += _led.distance
	return t


func journal() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(campaign.journal)
	return out


## What he has learned about the machines: [{machine, text}], in the order of the notebook.
func knowledge() -> Array[Dictionary]:
	return Writing.knowledge(campaign.known)


# ================================================================== contract: the place

func inside(pos: Vector3) -> bool:
	return dugout.contains(pos)


func sealed() -> float:
	return dugout.sealed()


func hatch_node() -> Node3D:
	return dugout.lid


func slit_node() -> Node3D:
	return dugout.shutter


## Pays from the stash and installs. False when he cannot, or when it is there already.
func buy(id: StringName) -> bool:
	for u: Dictionary in Game.ask(Game.arms, &"upgrades", [], []):
		if u.id != id:
			continue
		if u.get("installed", false) or not can_pay(u.cost):
			return false
		var needs: StringName = StringName(u.get("needs", &""))
		if needs != &"" and not Game.ask(Game.arms, &"has_upgrade", [needs], false):
			return false
		if not Game.ask(Game.arms, &"install", [id], false):
			return false
		_pay(u.cost)
		dugout.has_warmer = _has_warmer()
		dugout.warmer.enabled = dugout.has_warmer
		sync_dugout()
		Events.upgrade_installed.emit(id)
		say(&"installed")
		return true
	return false


func sync_dugout() -> void:
	if dugout:
		dugout.sync_visuals(campaign.stash, campaign.flags)


func _pay(cost: Dictionary) -> void:
	for kind: StringName in cost:
		campaign.stash[kind] -= int(cost[kind])


## The first thing at the bench he can pay for and has not got, or "".
func affordable() -> String:
	for u: Dictionary in Game.ask(Game.arms, &"upgrades", [], []):
		var needs: StringName = StringName(u.get("needs", &""))
		if not u.get("installed", false) and can_pay(u.cost) and (needs == &"" or Game.ask(Game.arms, &"has_upgrade", [needs], false)):
			return str(u.name).to_lower()
	return ""


func craft_bolts(head: StringName) -> bool:
	var recipe: Dictionary = Game.ask(Game.arms, &"craft_bolts", [head], {})
	if not recipe.get("known", false) or not can_pay(recipe.cost):
		return false
	if int(Game.ask(Game.arms, &"add_bolts", [head, recipe.n], 0)) <= 0:
		return false
	_pay(recipe.cost)
	sync_dugout()
	Game.ask(Game.audio, &"play", [&"camp/install", bench.work.global_position if bench and bench.work else dugout.global_position])
	return true


func repair() -> bool:
	var cost: Dictionary = Game.ask(Game.arms, &"repair_cost", [], {})
	if cost.is_empty() or not can_pay(cost) or not Game.ask(Game.arms, &"repair", [], false):
		return false
	_pay(cost)
	sync_dugout()
	Game.ask(Game.audio, &"play", [&"camp/install", bench.work.global_position if bench and bench.work else dugout.global_position])
	return true


func can_pay(cost: Dictionary) -> bool:
	for k: Variant in cost:
		if int(campaign.stash.get(StringName(k), 0)) < int(cost[k]):
			return false
	return true


func bank(kind: StringName, n := 1) -> void:
	campaign.stash[kind] = int(campaign.stash.get(kind, 0)) + n
	_led.salvage[kind] = int(_led.salvage.get(kind, 0)) + n
	tasks.add(&"bring", float(n), {kind = kind})
	sync_dugout()


## Everything carried that belongs on the shelf goes there.
func unload(include_food := true) -> int:
	var n := 0
	for item: Variant in Game.ask(Game.player, &"carried", [], []):
		if not is_instance_valid(item) or (not include_food and Defs.item(item.kind).get("use") == "food"):
			continue
		if store(item):
			n += 1
	return n


## One item to the shelf. False if it stays with him.
func store(item: Node3D) -> bool:
	var kind: StringName = item.get("kind")
	if Defs.item(kind).get("use", "") not in ["salvage", "food"] and kind != &"wool":
		return false
	var held: int = item.get("hand")
	if Game.player and Game.player.has_method(&"detach"):
		Game.player.detach(item)
	elif held >= 0:
		Game.ask(Game.player, &"drop", [held])
	if kind == &"wool":
		campaign.flags[&"wool"] = true
	bank(kind)
	Game.ask(Game.arms, &"remove_item", [item])
	return true


# ================================================================== the running night

func _process(delta: float) -> void:
	if not Game.playing():
		return
	if _hold > 0.0:
		_hold -= delta
		if dugout.hatch_open > 0.0 or not _is_in():
			_hold = 0.0
	else:
		_clock += delta * 10.0 / (_night_minutes * 60.0)
	director.tick(delta, _clock)
	_slow += delta
	if _slow >= 0.1:
		_tenth(_slow)
		_slow = 0.0


func _tenth(delta: float) -> void:
	Game.ask(Game.atmosphere, &"set_hour", [_clock])
	if int(_clock) > _hour:
		_hour = int(_clock)
		Events.clock_struck.emit(_hour % 24)
	var turns: Array = _night.get("turns", [])
	if _turn < turns.size() and _clock >= turns[_turn].at:
		Game.ask(Game.atmosphere, &"set_weather", [turns[_turn].weather, float(turns[_turn].seconds)])
		_turn += 1

	var p := player_pos()
	if _pos_last != Vector3.INF:
		var d := Vector2(p.x - _pos_last.x, p.z - _pos_last.z).length()
		if d < 3.0:
			_led.distance += d
	_pos_last = p
	var body: Variant = Game.player.get("body") if Game.player else null
	if body and body.get("core") != null:
		_led.lowest_core = minf(_led.lowest_core, float(body.get("core")))
	_set_in(inside(Game.ask(Game.player, &"chest_position", [], p)))
	_home_facts(delta)
	_notice(delta, p)
	guide.tick(delta)

	var t := tasks.current()
	match t.get("type", &""):
		&"reach":
			var far := _flat(p, _site(t.site).origin)
			if far < float(t.radius):
				tasks.finish(t.id)
		&"survive":
			if _clock >= float(t.until):
				tasks.finish(t.id)
	if _clock >= Nights.DAWN:
		var hidden := _is_in() and sealed() > 0.6
		end_night({survived = hidden, reason = &"slept" if hidden else &"dawn"})
	elif not _is_in():
		for at: float in [28.0, 29.0, 29.6]:                 # four, five, half past five
			var id := StringName("dawn_%d" % int(at * 10.0))
			if _clock >= at and _clock < at + 0.4 and not _prompted.has(id):
				_prompted[id] = true
				if _prompts > 0:
					guide.say(&"dawn", {where = guide._home_way()}, false)
				else:
					say(&"dawn")


## A place he comes to for the first time this winter is worth a remark, and a line in the notebook.
func _notice(delta: float, p: Vector3) -> void:
	_place_t += delta
	if _place_t < 1.0:
		return
	_place_t = 0.0
	if _is_in() or director.act not in [Director.Act.NONE, Director.Act.HARVEST]:
		return
	for id: StringName in Writing.SITES:
		var key := StringName("been_" + str(id))
		if campaign.flags.has(key) or _flat(p, _site(id).origin) > (30.0 if id in [&"lake", &"uplink"] else 14.0):
			continue
		campaign.flags[key] = true
		_led.places.append(id)
		remark(id, 6.0)
		return


func _home_facts(delta: float) -> void:
	if not _is_in():
		_inside_for = 0.0
		return
	_inside_for += delta
	# What is in his coat goes to the shelf however he came in, not only in the moment of entering.
	for item: Variant in Game.ask(Game.player, &"carried", [], []):
		if is_instance_valid(item) and item.get("stowed") and Defs.item(item.kind).get("use", "") == "salvage" and store(item):
			hint(&"shelf")
	if sealed() > 0.9:
		if tasks.current().get("type", &"") == &"home":
			_led.home_at = _clock
			tasks.finish(tasks.current().id)
	# Four walls, half a metre of snow, one man: a little above freezing after an hour. The battery does more.
	_warm += delta
	if _warm >= 1.0:
		var watts := 35.0 * sealed() + (90.0 if dugout.warmer_on else 0.0)
		if watts > 0.0:
			Game.ask(Game.player, &"warm", [watts, _warm])
		_warm = 0.0


func _is_in() -> bool:
	return Game.player != null and Game.player.get("in_dugout") == true


func _set_in(on: bool) -> void:
	if Game.player == null:
		return
	var was: Variant = Game.player.get("in_dugout")
	if was == null or was == on:
		return
	Game.player.set("in_dugout", on)
	if Game.playing():
		if on:
			Events.entered_dugout.emit()
			_led.home_at = _clock
			if unload(false) > 0:
				hint(&"shelf")
		else:
			Events.left_dugout.emit()


func carried_salvage() -> int:
	var n := 0
	for item: Variant in Game.ask(Game.player, &"carried", [], []):
		if is_instance_valid(item) and Defs.item(item.get("kind")).get("use", "") == "salvage":
			n += 1
	return n


func _on_ate(kind: StringName, kcal: float) -> void:
	if not Game.playing():
		return
	_led.eaten_kcal += kcal
	_led.ate[kind] = float(_led.ate.get(kind, 0.0)) + kcal
	tasks.add(&"eat", kcal)


func _on_destroyed(m: Node3D) -> void:
	if not Game.playing():
		return
	var kind: StringName = m.get("kind")
	if kind == &"drone":
		_led.drones += 1
		learn(&"dead_drone")
	else:
		_led.hunters += 1
		learn(&"dead_hunter")


func _on_player_down(reason: StringName) -> void:
	end_night({survived = false, reason = reason})


func _met(m: Node3D) -> void:
	if not Game.playing() or m == null:
		return
	var id := StringName("seen_" + str(m.get("kind")))
	if not campaign.known.has(id) and m.global_position.distance_to(player_pos()) < 60.0:
		learn(id)


func learn(id: StringName, at_least := 0) -> void:
	if not Game.playing():
		return
	campaign.known[id] = maxi(int(campaign.known.get(id, 0)) + 1, at_least)


func _count(what: StringName) -> void:
	if Game.playing():
		_led[what] += 1


func _task_changed() -> void:
	if Game.playing():
		Events.objective_changed.emit(objective())


func _task_finished(t: Dictionary) -> void:
	var o := t.duplicate()
	o.night = night()
	Events.objective_changed.emit(o)


func _extra_finished(t: Dictionary) -> void:
	var o := t.duplicate()
	o.night = night()
	o.extra = true
	Events.objective_changed.emit(o)


# ------------------------------------------------------------------ the bunk

func _on_bunk(_hand: int) -> void:
	if not Game.playing() or _ending or not _is_in():
		return
	if dugout.hatch_open > 0.02:
		say(&"not_shut")
		return
	if director.besieged():
		say(&"not_now")
		return
	unload()
	var now := Time.get_ticks_msec() * 0.001
	if now > _ask_until and not tasks.complete():
		_ask_until = now + 8.0
		say(&"early" if tasks.current().type == &"survive" else &"undone", 7.0, {what = str(tasks.current().get("label", "")).to_lower()})
		return
	dugout.set_shutter(false)
	end_night({survived = true, reason = &"slept"})


func _on_warmer(_hand: int) -> void:
	if dugout.has_warmer:
		dugout.warmer_on = not dugout.warmer_on
		sync_dugout()
		Game.ask(Game.audio, &"play", [&"handle/metal", dugout.warmer.global_position if dugout.warmer else dugout.global_position, -8.0, 1.0])
		say(&"warmer_on" if dugout.warmer_on else &"warmer_off")


func _on_tin(hand: int) -> void:
	if not Game.playing() or _ending or not _is_in():
		return
	var pick: StringName = &""
	for kind: StringName in TIN_FOOD:
		if int(campaign.stash.get(kind, 0)) > 0:
			pick = kind
			break
	if pick == &"":
		Game.ask(Game.audio, &"play", [&"handle/metal", dugout.tin.global_position if dugout.tin else dugout.global_position, -10.0, 1.25])
		if hand >= 0:
			Game.ask(Game.player, &"haptic", [hand, 0.15, 0.04])
		Events.prompt.emit("The tin is empty.", 3.0)
		return
	campaign.stash[pick] = int(campaign.stash[pick]) - 1
	sync_dugout()
	var bench_xf := dugout.global_transform * Transform3D(Basis.IDENTITY, Vector3(Plan.BENCH.get_center().x, Plan.BENCH.end.y + 0.06, Plan.BENCH.get_center().z))
	var spawn_xf := dugout.tin.global_transform if dugout.tin else bench_xf
	var item: Variant = Game.ask(Game.arms, &"spawn_item", [pick, spawn_xf])
	if item is Node3D:
		var given := false
		if hand >= 0:
			given = bool(Game.ask(Game.player, &"give", [item, hand], false))
		if not given:
			var other := 1 - hand if hand >= 0 else 1
			given = bool(Game.ask(Game.player, &"give", [item, other], false))
		if not given and hand < 0:
			given = bool(Game.ask(Game.player, &"give", [item, 0], false))
		if not given:
			item.global_transform = bench_xf


func _has_warmer() -> bool:
	for id: StringName in [&"warmer", &"bed_warmer", &"bedwarmer"]:
		if Game.ask(Game.arms, &"has_upgrade", [id], false):
			return true
	return false


# ================================================================== ledger and settling up

func _reset_ledger() -> void:
	_led = {
		eaten_kcal = 0.0, ate = {}, digs = 0, shots = 0, distance = 0.0, hunters = 0, drones = 0, captures = 0, tracked = 0,
		seen = 0.0, frost = [], places = [], salvage = {}, lowest_core = 37.0, alert0 = campaign.alert,
	}
	_prompted.clear()
	_pos_last = Vector3.INF
	_slow = 0.0
	_inside_for = 0.0
	_ask_until = 0.0


func _result(given: Dictionary) -> Dictionary:
	var r := _led.duplicate(true)
	r.merge({survived = false, reason = &"", roof_kill = director.roof_kill, roof_stood = director.roof_stood, led = director.led})
	r.merge(given, true)
	r.night = night()
	r.name = _night.name
	r.gloss = _night.gloss
	r.clock = _clock
	r.machines = r.hunters + r.drones
	r.task_done = tasks.achieved()
	r.tasks = task_list()
	r.extras = extra_list()
	r.needed_kcal = Nights.needed_kcal(night(), campaign.seed)
	return r


## Sleep: eat from the tin what the day will take, write, count, and set the dusk of the next night.
func _settle(r: Dictionary) -> void:
	unload()
	r.salvage = _led.salvage.duplicate()
	if tasks.complete():
		r.task_done = tasks.achieved()
	r.tasks = task_list()
	r.extras = extra_list()
	r.affordable = affordable()
	campaign.player = Game.ask(Game.player, &"save_state", [], {})
	var hours := maxf(Nights.DAWN - _clock, 0.0)         # what is left of the night is slept, and costs too
	var day := settle_food(campaign, hours)
	r.merge(day, true)
	(campaign.player.body if campaign.player.get("body") is Dictionary else campaign.player).energy = day.energy
	campaign.arms = Game.ask(Game.arms, &"save_state", [], {})

	var entry := Writing.entry(r, _night)
	r.text = entry
	campaign.journal.append({night = r.night, text = entry, name = _night.name, clock = _clock})
	var t: Dictionary = campaign.totals
	t.nights += 1
	t.kcal += r.eaten_kcal
	t.hunters += r.hunters
	t.drones += r.drones
	t.metres += r.distance
	t.digs += r.digs
	t.captures += r.captures
	# A quiet night lets the sector forget. What was stirred up tonight is mostly remembered tomorrow.
	campaign.alert = maxf(0.0, float(campaign.alert) - (1.0 if r.machines > 0 else 1.6))
	if r.task_done:
		for d: Dictionary in _night.get("things", []):
			campaign.flags[StringName("did_" + str(d.what))] = true
	if _night.get("repeat", false) and not r.task_done:
		campaign.days_extra += 1
	else:
		campaign.night = r.night + 1
	r.next = night_info(campaign.night)
	Save.write(campaign)


## The day's food. Returns {energy, from_tin: {kind: n}, day_kcal}; takes what is eaten out of the stash. Static in all
## but name: the economy test calls it.
static func settle_food(c: Dictionary, hours_slept: float) -> Dictionary:
	var hunger: float = Defs.difficulty().hunger
	var body: Dictionary = c.player.get("body", c.player)
	var energy := float(body.get("energy", 1800.0))
	var cost := (DAY_KCAL + hours_slept * 45.0) * hunger
	energy -= cost
	var eaten := {}
	for kind: StringName in [&"sammal", &"puolukka", &"mushroom", &"ration"]:
		var kcal: float = Defs.item(kind).kcal
		while int(c.stash.get(kind, 0)) > 0 and energy < FULL - kcal * 0.5:
			c.stash[kind] -= 1
			eaten[kind] = int(eaten.get(kind, 0)) + 1
			energy += kcal
	# Nobody wakes dead: below this he has burned himself, and the next night begins weak.
	return {energy = clampf(energy, 350.0, FULL), from_tin = eaten, day_kcal = cost}


func _fresh() -> Dictionary:
	return {
		night = 1, days_extra = 0, seed = randi() & 0x7fffffff, stash = START_STASH.duplicate(), alert = 0.0, player = {body = START_BODY.duplicate(true)}, arms = {},
		journal = [], known = {}, flags = {}, taught = {},
		totals = {nights = 0, lost = 0, kcal = 0.0, hunters = 0, drones = 0, metres = 0.0, digs = 0, captures = 0, lives = 0},
	}


## An older or partial save, completed.
func _whole(d: Dictionary) -> Dictionary:
	var c := _fresh()
	for k: String in c:
		if d.has(k) and typeof(d[k]) == typeof(c[k]):
			if c[k] is Dictionary:
				c[k].merge(d[k], true)
			else:
				c[k] = d[k]
	if d.has("stash"):
		c.stash = d.stash
	return c


func _dusk() -> Dictionary:
	return campaign.duplicate(true)


## Someone starts in the middle: give him what an average man would have by then.
func _pretend(n: int) -> void:
	var c := _fresh()
	c.night = n
	c.seed = 1
	var k := mini(n - 1, 8)
	c.stash = {&"wire": 2 * k, &"battery": k, &"carbon": k, &"hydraulic": k / 2, &"optic": k / 2, &"antenna": k / 3, &"wood": 2 + k, &"shard": 3 + k / 2, &"puolukka": k}
	campaign = c


# ================================================================== small things

func place_site() -> void:
	dugout.global_transform = _site(&"dugout")
	dugout.snow_material()


func _site(id: StringName) -> Transform3D:
	var fallback := Transform3D(Basis.IDENTITY, {&"start": Vector3(-24, 0, 25), &"ridge": Vector3(20, 0, 60), &"lake": Vector3(-90, 0, -60), &"mast": Vector3(120, 0, 10)}.get(id, Vector3.ZERO))
	return Game.ask(Game.world, &"site", [id], fallback)


func wake_place() -> Transform3D:
	var s := _site(&"dugout")
	return Transform3D(s.basis * Basis(Vector3.UP, -0.6), s * Vector3(-0.35, Plan.FLOOR, 0.55))


## The skillet on the belt and the bow on the back, if Arms has them.
func _equip() -> void:
	for f: StringName in [&"crossbow", &"skillet"]:
		var item: Variant = Game.ask(Game.arms, f, [], null)
		if item is Node3D and Game.player and Game.player.has_method(&"stow"):
			if item not in Game.ask(Game.player, &"carried", [], []):
				Game.player.stow(item)
	for kind: StringName in [&"twig", &"lighter"]:
		if not Game.ask(Game.player, &"carried", [], []).any(func(i: Node) -> bool: return i.get("kind") == kind):
			var small: Variant = Game.ask(Game.arms, &"spawn_item", [kind, Transform3D(Basis.IDENTITY, player_pos())])
			if small is Node3D:
				Game.ask(Game.player, &"stow", [small])


## Night one: face down, snow over the back, the twig between the teeth.
func _first_drift() -> void:
	Game.ask(Game.player, &"set_buried", [1.0])
	Game.ask(Game.player, &"set_twig", [true])


func player_pos() -> Vector3:
	return Game.ask(Game.player, &"feet_position", [], Game.player.global_position if Game.player is Node3D else Vector3.ZERO)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A written prompt, once per night. seconds 0: as long as it takes to read. What must not be missed is worked out by guide.gd
## instead; this is for things that happen once.
func hint(id: StringName, seconds := 0.0, vars := {}, again := false) -> void:
	if _prompts == 0 or (_prompted.has(id) and not again) or not guide.is_new(id):
		return
	if seconds > 0.0:
		_prompted[id] = true
		Events.prompt.emit(Writing.prompt(id, guide.words(vars)), seconds)
	else:
		guide.say(id, vars)


## One of Pekka's thoughts. The ones that answer something he just did are always shown.
func say(id: StringName, seconds := 4.5, vars := {}) -> void:
	if _prompts == 0 and id not in [&"not_shut", &"not_now", &"undone", &"early", &"cannot_pay", &"no_wood"]:
		return
	Events.caption.emit(Writing.line(id, vars), &"pekka", seconds)


## A thought about where he is, not about what he did.
func remark(id: StringName, seconds := 5.0) -> void:
	if _prompts > 0 and not _prompted.has(StringName("r_" + str(id))):
		_prompted[StringName("r_" + str(id))] = true
		Events.caption.emit(Writing.SITES[id][0] if Writing.SITES.has(id) else Writing.line(id), &"pekka", seconds)


## For tests and screenshots: "food", "ridge", "roof", "shot", "wreck", "bunk" on night one.
func skip_to(what: String) -> void:
	director.skip_to(StringName(what))
