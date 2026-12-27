extends "res://ui/page.gd"
## Every option, generated from core/settings_schema.gd.

const Row := preload("res://ui/widgets/row.gd")
const NOTES := {"VR": "Point at a setting to see how it works. Scroll with either stick."}

var section := ""
var sections: Array[String] = []
var rows := {}                    # key -> Row, of the section shown
var _index := {}
var _reader: ScrollContainer
var _list: VBoxContainer
var _title: Label
var _tip: Label
var _current: Control
var _restore: Control
var stand: Control                # "I am standing straight", under the height
var stand_said: Label


func hints() -> Array:
	return [["choose", "Choose"], ["step", "Change"], ["scroll", "Scroll"], ["back", "Back"]]


func build() -> void:
	var s := sheet(SHEET, 40)
	var cols := Look.hbox(44)
	Look.fill(cols, true, true)
	s.add_child(cols)
	var left := Look.vbox(0)
	left.custom_minimum_size.x = 240 * lerpf(1.0, Look.text_scale, 0.7)
	cols.add_child(left)
	left.add_child(Look.label("Settings", "Head"))
	left.add_child(Look.gap(14))
	for e in Settings.schema:
		if not e.section in sections:
			sections.append(e.section)
	for n in sections:
		var i := item(n, show_section.bind(n))
		i.name = "Section_" + n
		_index[n] = i
		left.add_child(i)
	left.add_child(Look.fill(Look.gap(10), false, true))
	_restore = item("Restore section", _ask_restore, {px = 20.0})
	left.add_child(_restore)
	left.add_child(item("Restore everything", _ask_restore_all, {px = 20.0}))
	left.add_child(item("Back", func() -> void: menu.back(), {px = 20.0}))
	var right := Look.vbox(0)
	Look.fill(right, true, true)
	cols.add_child(right)
	_title = Look.label("", "Head")
	right.add_child(_title)
	right.add_child(Look.gap(8))
	right.add_child(Look.line(Look.INK, 3))
	right.add_child(Look.gap(8))
	_reader = Reader.new()
	right.add_child(_reader)
	right.add_child(Look.gap(8))
	right.add_child(Look.line(Look.INK, 1))
	right.add_child(Look.gap(8))
	_tip = Look.label("", "Small", true)
	_tip.custom_minimum_size.y = Look.fs(18) * 2.7
	right.add_child(_tip)
	Settings.changed.connect(_on_changed)
	var first: String = args.get("section", sections[0])
	show_section(first if first in sections else sections[0])


func leave() -> void:
	if Settings.changed.is_connected(_on_changed):
		Settings.changed.disconnect(_on_changed)


func show_section(n: String) -> void:
	section = n
	args.section = n
	for k in _index:
		_index[k].current = k == n
	_title.text = n
	_tip.text = NOTES.get(n, "")
	_current = null
	rows.clear()
	stand = null
	stand_said = null
	if _list:
		_reader.remove_child(_list)
		_list.queue_free()
	_list = Look.vbox(0)
	Look.fill(_list)
	_reader.add_child(_list)
	_reader.scroll_vertical = 0
	var grp := ""
	var w := 400.0 * lerpf(1.0, Look.text_scale, 0.45)
	for e in Settings.schema:
		if e.section != n:
			continue
		if e.group != grp:
			_list.add_child(Look.gap(4 if grp == "" else 18))
			grp = e.group
			var g := Look.pad(Look.label(grp, "Group"), 16, 0, 0, 2)
			_list.add_child(g)
			_list.add_child(Look.line(Color(Look.INK, 0.35), 1))
		var r: Control = Row.new().setup(e, menu, w)
		r.attended.connect(_attend)
		_list.add_child(r)
		rows[e.key] = r
		if e.key == "vr/player_height":
			_add_stand()
	menu.touch()


## The height says how tall he is; this says that he is standing so now.
func _add_stand() -> void:
	stand_said = Look.label("", "Small", true)
	stand_said.size_flags_vertical = SIZE_SHRINK_CENTER
	stand = item("I am standing straight", _standing, {framed = true, px = 20.0})
	stand.name = "StandingStraight"
	stand.size_flags_vertical = SIZE_SHRINK_CENTER
	_list.add_child(Look.pad(Look.hbox(16, [Look.fill(stand_said), stand]), 16, 2, 6, 6))
	_restand()


func _restand() -> void:
	if stand == null:
		return
	var why := ""
	if Row.unentered("vr/player_height"):
		why = "Enter your height first, then stand straight and press."
	elif int(Settings.value("vr/posture")) == 1:
		why = "Not needed when seated."
	stand.disabled = why != ""
	stand_said.text = why if why != "" else "Stand straight, look ahead and press."


func _standing() -> void:
	stand_said.text = "Height set." if Game.ask(Game.player, &"calibrate_height", [], false) else "The headset does not look to be at standing height. Stand straight and press again."
	menu.touch()


func _attend(r: Control) -> void:
	_current = r
	_retip()
	menu.touch()


func _retip() -> void:
	if _current == null or not is_instance_valid(_current):
		return
	var e: Dictionary = _current.entry
	var t: String = e.tip
	if e.type == "binding" and t == "":
		t = "Choose it, then press the new button."
	if not Settings.is_default(e.key):
		t += "  Default: %s." % Row.text_of(e, e.default)
	if e.has("needs") and not Row.needs_met(e):
		t += "  Has no effect while “%s” is off." % Settings.by_key[String(e.needs).trim_prefix("!")].label
	_tip.text = t


func _on_changed(key: String, _v: Variant) -> void:
	if key in ["vr/player_height", "vr/posture"]:
		_restand()
	for k in rows:
		rows[k].refresh()
	_retip()
	menu.touch()


func _ask_restore() -> void:
	menu.ask("Restore section", "Every option under %s goes back to its default." % section,
		[["Restore", func() -> void: _reset_all(section), true], ["Cancel", Callable()]])


func _ask_restore_all() -> void:
	menu.ask("Restore everything", "Every option in every section goes back to its default, including controller bindings.",
		[["Restore", func() -> void: _reset_all(""), true], ["Cancel", Callable()]])


func _reset_all(s: String) -> void:
	for e in Settings.schema.duplicate():
		if s == "" or e.section == s:
			Settings.put(e.key, e.default, true)


func first_focus() -> Control:
	return _index[section]
