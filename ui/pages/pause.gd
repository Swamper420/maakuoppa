extends "res://ui/page.gd"
## Halted. A plain board: what can be done on the left, how the night stands on the right.

const Facts := preload("res://ui/facts.gd")

var _first: Control


func _init() -> void:
	board_rect = Rect2(230, 120, 1140, 660)


func hints() -> Array:
	return [["choose", "Choose"], ["accept", "Confirm"], ["scroll", "Scroll"], ["back", "Continue"]]


func build() -> void:
	var left := sheet(Rect2(254, 144, 460, 572), 30)
	left.add_child(Look.label("Halted", "Head"))
	left.add_child(Look.gap(16))
	var item_px := minf(24.0, 34.0 / Look.text_scale)
	var add := func(t: String, cb: Callable) -> Control:
		var i := item(t, cb, {px = item_px})
		i.name = t.replace(" ", "")
		left.add_child(i)
		return i
	_first = add.call("Continue", func() -> void: menu.closed.emit())
	add.call("Notebook and map", func() -> void: menu.go("notebook"))
	add.call("Settings", func() -> void: menu.go("settings"))
	add.call("Field manual", func() -> void: menu.go("manual"))
	left.add_child(Look.gap(20))
	add.call("Begin the night again", func() -> void:
		menu.ask("Begin the night again", "You wake at dusk with what you had then. Frostbite taken since is not counted.",
			[["Begin again", func() -> void: _leave(&"retry_night"), true], ["Go on", Callable()]]))
	add.call("Main menu", func() -> void:
		menu.ask("Main menu", "The night is lost from dusk on. What was saved before it is kept.",
			[["Leave", func() -> void: _leave(&"quit_to_menu"), true], ["Go on", Callable()]]))

	var r := sheet(Rect2(738, 144, 608, 572), 40)
	var n := Facts.night()
	var i := Facts.info(n)
	var rd: ScrollContainer = Reader.new()
	var v := Look.vbox(0)
	Look.fill(v)
	rd.add_child(v)
	heading(r, str(i.name), "Night %d" % n)
	r.add_child(Look.gap(14))
	r.add_child(rd)
	for row: Array in [["Meaning", str(i.get("gloss", ""))], ["Time", Look.hour(Facts.clock())], ["Air", Look.temp(Game.ask(Game.atmosphere, &"temperature", [], Facts.temperature(n)))]]:
		if row[1] == "":
			continue
		var h := Look.hbox(0)
		var l := Look.label(row[0], "Small")
		l.custom_minimum_size.x = 120 * lerpf(1.0, Look.text_scale, 0.8)
		l.size_flags_vertical = SIZE_SHRINK_CENTER
		h.add_child(l)
		h.add_child(Look.fill(Look.label(row[1])))
		v.add_child(h)
	var o := Facts.objective()
	v.add_child(Look.gap(22))
	v.add_child(Look.label("Tonight", "Group"))
	v.add_child(Look.gap(4))
	v.add_child(Look.label(str(o.get("text", i.get("brief", "Eat. Stay alive. Be under the ground by six."))), "", true))
	if str(o.get("state", "")) != "":
		v.add_child(Look.gap(4))
		v.add_child(Look.label(str(o.state).left(1).to_upper() + str(o.state).substr(1), "Sub"))
	if str(o.get("where", "")) != "":
		v.add_child(Look.gap(4))
		v.add_child(Look.label(str(o.where), "Small", true))
	if str(o.get("how", "")) != "":
		v.add_child(Look.gap(12))
		v.add_child(Look.label("How", "Group"))
		v.add_child(Look.gap(4))
		v.add_child(Look.label(str(o.how), "", true))
	v.add_child(Look.gap(16))
	var s := Facts.supper()
	v.add_child(Look.label("Food tonight: %d of %d kcal." % [roundi(s.eaten), roundi(s.needed)] if s.size() else "And enough food to be alive tomorrow.", "Small", true))
	v.add_child(Look.gap(8))
	v.add_child(Look.label("In the field, look at the watch on your %s wrist: it shows the task, the way and the distance." % ["left", "right"][1 - int(Settings.value("vr/dominant_hand"))], "Small", true))


func _leave(what: StringName) -> void:
	if Facts.camp() and Facts.camp().has_method(what):
		menu.closed.emit()
		Facts.camp().call(what)
	else:
		menu.closed.emit()
		Game.paused = false
		if what == &"quit_to_menu":
			Game.set_state(Game.State.MENU)


func first_focus() -> Control:
	return _first
