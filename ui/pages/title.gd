extends "res://ui/page.gd"
## The name of the game over the lake, and six lines.

const Facts := preload("res://ui/facts.gd")

var _first: Control
var _where: String


func _init() -> void:
	board_rect = Rect2()


func hints() -> Array:
	return [["choose", "Choose"], ["accept", "Confirm"]]


func build() -> void:
	var t := Look.label("MAAKUOPPA", "ChalkTitle")
	t.position = Vector2(100, 96)
	add_child(t)
	var sub := Look.label("Kainuu, the first winter", "Chalk")
	sub.position = Vector2(104, 108 + Look.fs(72) * 1.12)
	add_child(sub)
	var list := Look.vbox(2)
	var add := func(text: String, cb: Callable, note := "") -> Control:
		var i := item(text, cb, {on_board = true, note = note, px = 27.0})
		i.name = text.replace(" ", "")
		list.add_child(i)
		if _first == null: _first = i
		return i
	var saved := Facts.has_save()
	if saved:
		var n := Facts.night()
		add.call("Continue", func() -> void: Game.ask(Facts.camp(), &"continue_campaign"), Facts.night_line(n))
	add.call("New winter", _new_winter)
	add.call("Settings", func() -> void: menu.go("settings"))
	add.call("Field manual", func() -> void: menu.go("manual"))
	add.call("Credits", func() -> void: menu.go("credits"))
	add.call("Quit", func() -> void: get_tree().quit())
	add_child(list)
	list.custom_minimum_size.x = 560
	list.reset_size()
	var h := list.get_combined_minimum_size().y
	list.position = Vector2(86, 822 - h)
	# a plain board under the lines: they read the same whatever the snow behind them does
	var board := ColorRect.new()
	board.color = Color(Look.BOARD, 0.9)
	board.position = Vector2(74, 822 - h - 16)
	board.size = Vector2(584, h + 74)
	board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(board)
	move_child(board, 0)


func first_focus() -> Control:
	return _first


func _new_winter() -> void:
	var start := func() -> void:
		if Facts.camp() and Facts.camp().has_method("new_campaign"):
			Facts.camp().new_campaign()
		else:
			menu.ask("Not available", "The campaign module is missing from this build.", [["Close", Callable()]])
	if Facts.has_save():
		menu.ask("Begin a new winter", "There is a saved winter: %s. It will be written over and cannot be brought back." % Facts.night_line(Facts.night()).replace("   ", ", "),
			[["Begin", start, true], ["Keep the old one", Callable()]])
	else:
		start.call()
