extends "res://ui/page.gd"
## After a night. He lived: the ledger and the entry. He was taken: the Directorate's receipt. He froze: a date.

const Facts := preload("res://ui/facts.gd")

const HAUL := {&"wire": "wire", &"battery": "cells", &"carbon": "plate", &"hydraulic": "hydraulics", &"optic": "optics", &"antenna": "antenna", &"wood": "wood",
	&"shard": "shards", &"wool": "mittens", &"puolukka": "berries", &"sammal": "moss", &"mushroom": "mushrooms", &"ration": "ration"}

var r := {}
var _first: Control


func hints() -> Array:
	return [["choose", "Choose"], ["accept", "Confirm"], ["scroll", "Scroll"]]


func on_back() -> bool:
	return true                   # the report has to be answered


func first_focus() -> Control:
	return _first


func build() -> void:
	r = args.get("result", {})
	if r.get("survived", false): _lived()
	elif StringName(str(r.get("reason", ""))) in [&"captured", &"blow", &"dawn"]: _receipt()
	else: _frozen()


func _n() -> int: return int(r.get("night", Facts.night()))
func _hour() -> float: return float(r.get("clock", Facts.clock()))
func _name() -> String: return str(r.get("name", Facts.info(_n()).name))


func _answers(into: Control, first: Array, at: Rect2) -> void:
	var row := Look.hbox(20)
	var a := item(first[0], func() -> void: _do(first[1]), {framed = true, min_w = 190.0})
	a.name = "Answer"
	_first = a
	row.add_child(a)
	var m := item("Main menu", func() -> void: _do(&"quit_to_menu"), {framed = true, min_w = 190.0})
	row.add_child(m)
	into.add_child(row)
	if at.has_area():
		row.position = at.position
		row.size = at.size


func _do(what: StringName) -> void:
	if Facts.camp() and Facts.camp().has_method(what):
		Facts.camp().call(what)
	else:
		Game.set_state(Game.State.MENU)


## Two columns: what, how much; the third is a remark in grey or red.
func _line(v: VBoxContainer, what: String, value: String, remark := "", bad := false) -> void:
	var h := Look.hbox(12)
	var l := Look.label(what, "Small")
	l.custom_minimum_size.x = 190 * lerpf(1.0, Look.text_scale, 0.9)
	l.size_flags_vertical = SIZE_SHRINK_CENTER
	h.add_child(l)
	var b := Look.vbox(0)
	Look.fill(b)
	b.add_child(Look.label(value, "", true))
	if remark != "":
		var g := Look.label(remark, "Small", true)
		if bad: g.add_theme_color_override("font_color", Look.RED)
		b.add_child(g)
	h.add_child(b)
	v.add_child(h)
	v.add_child(Look.gap(4))
	v.add_child(Look.line(Color(Look.INK, 0.22), 1))
	v.add_child(Look.gap(4))


func _frost_text() -> String:
	var out := []
	for f: Variant in r.get("frost", []):
		if f is Dictionary:
			out.append("%s, %s" % [Facts.PARTS.get(StringName(str(f.get("part", ""))), "skin"), Facts.STAGES[clampi(int(f.get("stage", 1)), 1, 3)]])
	return "; ".join(out)


## What was to be done, and what was.
func _tasks(v: VBoxContainer) -> void:
	var all: Variant = r.get("tasks", [])
	if not all is Array or all.is_empty():
		_line(v, "Task", "Done" if r.get("task_done", false) else "Not done")
		return
	var done := []
	var left := []
	for t: Dictionary in all:
		(done if t.done and not t.get("skipped", false) else left).append(str(t.label))
	if left.is_empty():
		_line(v, "Work", "All done", ", ".join(done) + ".")
	else:
		_line(v, "Work", "%d of %d done" % [done.size(), all.size()], "Not done: %s." % ", ".join(left), true)
	var more: Variant = r.get("extras", [])
	for t: Dictionary in more if more is Array else []:
		_line(v, "On the way", str(t.label), "Done." if t.done else "Left where it was.")


## On a lost night: how far he had come, and what to do differently, in his own hand.
func _lesson(s: Container, style: String) -> void:
	var left := []
	var all: Variant = r.get("tasks", [])
	for t: Dictionary in all if all is Array else []:
		if not t.done:
			left.append(str(t.label).to_lower())
	var text := str(r.get("lesson", ""))
	if left.size():
		text += ("\n" if text != "" else "") + "Still to do that night: %s." % ", ".join(left)
	if text != "":
		s.add_child(Look.label(text, style, true))


func _lived() -> void:
	var s := sheet(SHEET, 60)
	heading(s, "Night %d. %s" % [_n(), _name()], Facts.date(_n()))
	s.add_child(Look.gap(22))
	var cols := Look.hbox(60)
	Look.fill(cols, true, true)
	s.add_child(cols)
	var rd: ScrollContainer = Reader.new()
	rd.size_flags_stretch_ratio = 1.0
	var v := Look.vbox(0)
	Look.fill(v)
	rd.add_child(v)
	cols.add_child(rd)
	var out := maxf(_hour() - 20.0, 0.0)
	_tasks(v)
	_line(v, "Hours", Look.duration(out), "20:00 to %s" % Look.hour(_hour()))
	var ate := roundi(float(r.get("eaten_kcal", 0.0)))
	var need := roundi(float(r.get("needed_kcal", 900.0)))
	_line(v, "Food", "%d kcal of %d" % [ate, need], "Enough." if ate >= need else "%d kcal short. The body gives the rest." % (need - ate), ate < need)
	var low := float(r.get("lowest_core", 37.0))
	_line(v, "Core, lowest", Look.temp(low, 1), "" if low >= 35.5 else "Hands trembled." if low >= 34.0 else "Sight narrowed." if low >= 32.0 else "Close to sleep.", low < 34.0)
	var fr := _frost_text()
	_line(v, "Frost", fr.capitalize().left(1) + fr.substr(1) if fr != "" else "None", "Permanent." if fr != "" else "", true)
	var h := int(r.get("hunters", 0))
	var d := int(r.get("drones", 0))
	var units := []
	if h: units.append("%d Hunter-Killer%s" % [h, "" if h == 1 else "s"])
	if d: units.append("%d drone%s" % [d, "" if d == 1 else "s"])
	if units.is_empty() and int(r.get("machines", 0)) > 0: units.append(str(int(r.machines)))
	_line(v, "Units stopped", ", ".join(units) if units.size() else "None", "" if units.is_empty() else "They will be missed.")
	_line(v, "Bolts loosed", str(int(r.get("shots", 0))))
	var got := []
	for k: Variant in r.get("salvage", {}):
		if int(r.salvage[k]) > 0:
			got.append("%s %d" % [HAUL.get(StringName(str(k)), str(k)), int(r.salvage[k])])
	if got.size(): _line(v, "Brought home", ", ".join(got).left(1).to_upper() + ", ".join(got).substr(1))

	var right := Look.vbox(0)
	Look.fill(right, true, true)
	right.size_flags_stretch_ratio = 1.15
	cols.add_child(right)
	right.add_child(Look.label("Written before sleep", "Group"))
	right.add_child(Look.gap(8))
	var jr: ScrollContainer = Reader.new()
	right.add_child(jr)
	var text := str(r.get("text", ""))
	if text == "":
		var j := Facts.journal()
		text = str(j[-1].get("text", "")) if j.size() else ""
	var e := Look.label(text, "Hand", true)
	e.add_theme_constant_override("line_spacing", roundi(-4 * Look.text_scale))
	jr.add_child(e)
	var next: Variant = r.get("next", {})
	if next is Dictionary and next.has("name"):
		right.add_child(Look.gap(12))
		right.add_child(Look.line(Color(Look.INK, 0.22), 1))
		right.add_child(Look.gap(10))
		right.add_child(Look.label("Tomorrow: %s, %s" % [next.name, next.get("gloss", "")], "Sub", true))
		right.add_child(Look.label(str(next.get("brief", "")), "Small", true))
		if str(r.get("affordable", "")) != "":
			right.add_child(Look.gap(6))
			right.add_child(Look.label("The shelf holds enough for a new part: %s. Fit it at the bench before you go." % r.affordable, "Small", true))
	right.add_child(Look.gap(16))
	_answers(right, ["Sleep", &"next_night"], Rect2())


func _frozen() -> void:
	# A page with nothing on it but where and when.
	var s := sheet(Rect2(400, 90, 800, 680), 90)
	s.add_child(Look.gap(60))
	s.add_child(Look.label("%s. %s." % [Facts.date(_n()), Look.hour(_hour())], "Head", true))
	s.add_child(Look.gap(6))
	s.add_child(Look.label("Night %d, %s. %s." % [_n(), _name(), Look.temp(Facts.temperature(_n()))], "", true))
	s.add_child(Look.gap(40))
	var t := str(r.get("text", ""))
	s.add_child(Look.label(t if t != "" else "He sat down in the snow for a moment.", "Italic", true))
	s.add_child(Look.gap(24))
	_lesson(s, "")
	s.add_child(Look.fill(Look.gap(10), false, true))
	_answers(s, ["Dusk again", &"retry_night"], Rect2())


## The Directorate keeps records.
func _receipt() -> void:
	var s := sheet(Rect2(300, 50, 1000, 760), 56, 0.0)
	var head := Look.hbox(20)
	head.add_child(Look.fill(Look.label("ALGORITHMIC DIRECTORATE", "MachineHead")))
	var no := Look.label("FORM 7-B", "Machine")
	no.size_flags_vertical = SIZE_SHRINK_END
	head.add_child(no)
	s.add_child(head)
	s.add_child(Look.label("NORTHERN SECTOR, KAINUU", "Machine", true))
	s.add_child(Look.gap(10))
	s.add_child(Look.line(Look.INK, 2))
	s.add_child(Look.gap(16))
	s.add_child(Look.label("RECEIPT FOR ONE (1) BIOLOGICAL UNIT", "Machine", true))
	s.add_child(Look.gap(16))
	var rd: ScrollContainer = Reader.new()
	var v := Look.vbox(0)
	Look.fill(v)
	rd.add_child(v)
	s.add_child(rd)
	var core := float(r.get("core", r.get("lowest_core", 36.0)))
	var reason := StringName(str(r.get("reason", "")))
	var rows := [["RECEIVED", "%s, %s" % [Facts.date(_n()).to_upper(), Look.hour(_hour())]], ["DESCRIPTION", "MALE, ADULT, UNREGISTERED"], ["REGISTRATION", "KA-%05d" % (40000 + (hash(_n() * 7919 + int(_hour() * 60.0)) % 9999 + 9999) % 9999)],
		["CORE TEMPERATURE", Look.temp(core, 1)], ["CONDITION", {&"captured": "SERVICEABLE", &"blow": "DAMAGED IN TRANSIT", &"dawn": "SERVICEABLE. LOCATED BY SATELLITE."}.get(reason, "SERVICEABLE")],
		["PROPERTY WITHHELD", "1 LAUNCHER, IMPROVISED. 1 PAN, IRON."]]
	var broken := int(r.get("machines", 0))
	if broken > 0:
		rows.append(["OUTSTANDING", "%d UNIT%s OF THE DIRECTORATE, NOT RETURNED" % [broken, "" if broken == 1 else "S"]])
	rows.append(["DESTINATION", "OULU, INTAKE 4"])
	for row: Array in rows:
		var h := Look.hbox(16)
		var l := Look.label(row[0], "Machine")
		l.custom_minimum_size.x = 270 * Look.text_scale
		l.add_theme_color_override("font_color", Look.GREY)
		h.add_child(l)
		h.add_child(Look.label(row[1], "Machine", true))
		v.add_child(h)
		v.add_child(Look.gap(7))
	s.add_child(Look.gap(12))
	s.add_child(Look.label("THE DIRECTORATE THANKS THE UNIT FOR ITS COOPERATION. NO SIGNATURE IS REQUIRED.", "Machine", true))
	s.add_child(Look.gap(12))
	s.add_child(Look.line(Look.INK, 2))
	s.add_child(Look.gap(10))
	_lesson(s, "Hand")
	s.add_child(Look.gap(12))
	_answers(s, ["Dusk again", &"retry_night"], Rect2())
