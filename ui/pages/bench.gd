extends "res://ui/page.gd"
## A parts list on the left, the selected job and its bill of materials on the right.
## Camp rechecks the bill and pays for the job only when the player confirms.

const Facts := preload("res://ui/facts.gd")
const HEADS := {&"mug": "Mug shard", &"carbon": "Carbon", &"shock": "Cell"}

var _list: VBoxContainer
var _details: VBoxContainer
var _action: Control
var _jobs: Array[Dictionary] = []
var _selected := 0
var _quiver: Label
var _store: Label


func hints() -> Array:
	return [["accept", "Choose"], ["scroll", "Scroll"], ["back", "Leave"]]


func build() -> void:
	var s := sheet(SHEET, 42)
	heading(s, "Workbench")
	s.add_child(Look.gap(16))
	var cols := Look.hbox(50)
	s.add_child(Look.fill(cols, true, true))
	var rd := Reader.new()
	rd.size_flags_stretch_ratio = 0.85
	cols.add_child(rd)
	_list = Look.vbox(2)
	rd.add_child(Look.fill(_list))
	var right := Look.vbox(14)
	cols.add_child(Look.fill(right, true, true))
	_quiver = Look.label("", "Group", true)
	right.add_child(_quiver)
	_store = Look.label("", "Small", true)
	right.add_child(_store)
	var detail_reader := Reader.new()
	right.add_child(detail_reader)
	_details = Look.vbox(12)
	detail_reader.add_child(Look.fill(_details))
	var buttons := Look.hbox(18)
	right.add_child(buttons)
	_action = item("", _confirm, {framed = true, min_w = 196})
	buttons.add_child(_action)
	buttons.add_child(item("Leave", func() -> void: menu.back(), {framed = true, min_w = 150}))
	_refresh()


static func part_name(kind: Variant) -> String:
	var k := StringName(str(kind))
	var d := Defs.item(k)
	var s := str(d.get("gloss", ""))
	if s == "":
		s = String(k).replace("_", " ")
	return s.left(1).to_upper() + s.substr(1)


func _can_pay(cost: Dictionary) -> bool:
	return bool(Game.ask(Facts.camp(), &"can_pay", [cost], false))


func _refresh(status := "") -> void:
	var bolts: Dictionary = Game.ask(Game.arms, &"bolts", [], {})
	var count := 0
	var stock := []
	for head in HEADS:
		var n := int(bolts.get(head, 0))
		count += n
		stock.append("%s %d" % [HEADS[head], n])
	var limit := int(Game.ask(Game.arms, &"quiver_size", [], 0))
	_quiver.text = "Quiver %d / %d     %s" % [count, limit, "    ".join(stock)]
	var stash := Facts.stash()
	var parts := []
	for k: StringName in Defs.ITEMS:
		if Defs.ITEMS[k].get("use") != "salvage":
			continue
		var n := int(stash.get(k, 0))
		if n > 0:
			parts.append("%s %d" % [part_name(k), n])
	_store.text = "Store: " + (", ".join(parts) if parts.size() else "nothing")
	var upgrades: Array = Game.ask(Game.arms, &"upgrades", [], [])
	var upgrade_names := {}
	for u: Dictionary in upgrades:
		upgrade_names[u.id] = u.name
	_jobs.clear()
	var repair_cost: Dictionary = Game.ask(Game.arms, &"repair_cost", [], {})
	var needs_repair: bool = Game.ask(Game.arms, &"needs_repair", [], false)
	var repair_note := ("Ready" if _can_pay(repair_cost) else "Need parts") if needs_repair else ""
	_jobs.append({name = "Mend the bow", text = "Replace the damaged string or ski.", method = &"repair", params = [],
		cost = repair_cost, action = "Repair", note = repair_note,
		reason = "" if needs_repair else "The bow needs no repair."})
	for head in HEADS:
		var recipe: Dictionary = Game.ask(Game.arms, &"craft_bolts", [head], {})
		if recipe.is_empty(): continue
		var reason := ""
		var note := ""
		if not recipe.known:
			var req: String = str(upgrade_names.get(&"carbon_heads" if head == &"carbon" else &"cell_heads", "Carbon heads" if head == &"carbon" else "Cell heads"))
			reason = "Fit %s first." % req
			note = "Locked"
		elif count >= limit:
			reason = "The quiver is full."
			note = "Full"
		else:
			note = "Ready" if _can_pay(recipe.cost) else "Need parts"
		_jobs.append({name = HEADS[head] + " bolts", method = &"craft_bolts", params = [head], action = "Make",
			text = "One bundle holds %d bolts. You can carry %d more." % [recipe.n, maxi(0, limit - count)], cost = recipe.cost, reason = reason, note = note})
	for u: Dictionary in upgrades:
		var reason := ""
		var note := ""
		if u.installed:
			reason = "Already fitted."
			note = "Fitted"
		elif u.needs != &"" and not Game.ask(Game.arms, &"has_upgrade", [u.needs], false):
			var req: String = str(upgrade_names.get(u.needs, String(u.needs).replace("_", " ")))
			reason = "Fit %s first." % req
			note = "Locked"
		else:
			note = "Ready" if _can_pay(u.cost) else "Need parts"
		_jobs.append({name = u.name, text = u.text, method = &"buy", params = [u.id], action = "Install",
			cost = u.cost, reason = reason, note = note})
	if _list.get_child_count() == 0:
		for i in _jobs.size():
			_list.add_child(item(_jobs[i].name, _select.bind(i), {px = 22.0, note = _jobs[i].note}))
	else:
		for i in mini(_list.get_child_count(), _jobs.size()):
			_list.get_child(i).note = _jobs[i].note
	_select(_selected, status)


func _select(i: int, status := "") -> void:
	_selected = i
	for k in _jobs.size():
		_list.get_child(k).current = k == i
	for c in _details.get_children():
		_details.remove_child(c)
		c.queue_free()
	_details.get_parent().scroll_vertical = 0
	var job := _jobs[i]
	_details.add_child(Look.label(job.name, "Head", true))
	_details.add_child(Look.label(job.text, "", true))
	_details.add_child(Look.line())
	var stash := Facts.stash()
	for k in job.cost:
		var n := int(stash.get(k, 0))
		var amount := int(job.cost[k])
		var line := Look.label("%s    %d needed    /    %d in store" % [part_name(k), amount, n], "ReadStrong", true)
		if n < amount: line.add_theme_color_override("font_color", Look.RED)
		_details.add_child(line)
	var reason: String = job.reason
	if reason == "" and not _can_pay(job.cost):
		reason = "More parts needed."
	_action.text = job.action
	_action.disabled = reason != ""
	if status != "":
		_details.add_child(Look.label(status, "ReadStrong", true))
	elif reason != "":
		_details.add_child(Look.label(reason, "Red", true))
	menu.touch()


func _confirm() -> void:
	var job := _jobs[_selected]
	var ok: bool = Game.ask(Facts.camp(), job.method, job.params, false)
	if not ok:
		_refresh()
		menu.ask(job.name, "Not enough parts, or no room in the quiver.", [["Back", Callable()]])
	else:
		Look.sound(&"write")
		_refresh("Finished.")
