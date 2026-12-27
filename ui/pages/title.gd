extends "res://ui/page.gd"
## The name of the game over the lake.

const Row := preload("res://ui/widgets/row.gd")
const Facts := preload("res://ui/facts.gd")

var _first: Control


func _init() -> void:
	board_rect = Rect2()


func hints() -> Array:
	return [["choose", "Choose"], ["accept", "Confirm"]]


func build() -> void:
	# Soft dark backing behind upper-center title so chalk reads crisply against snow and treeline.
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.48, 1.0])
	grad.colors = PackedColorArray([Color(Look.BOARD, 0.74), Color(Look.BOARD, 0.48), Color(Look.BOARD, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 128
	tex.height = 64
	var shade := TextureRect.new()
	shade.texture = tex
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.position = Vector2(340, 32)
	shade.size = Vector2(920, 224)
	shade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(shade)

	var title_fs := mini(80, Look.fs(66))
	var t := Look.label("MAAKUOPPA", "ChalkTitle")
	t.add_theme_font_size_override("font_size", title_fs)
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	t.add_theme_constant_override("shadow_offset_y", 2)
	t.add_theme_constant_override("shadow_outline_size", 6)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.position = Vector2(300, 74)
	t.size = Vector2(1000, title_fs * 1.25)
	add_child(t)

	var sub := Look.label("Kainuu, the first winter", "Chalk")
	sub.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	sub.add_theme_constant_override("shadow_offset_y", 2)
	sub.add_theme_constant_override("shadow_outline_size", 5)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.position = Vector2(300, 84 + title_fs * 1.18)
	sub.size = Vector2(1000, Look.fs(22) * 1.5)
	add_child(sub)

	var list := Look.vbox(2)
	var add := func(text: String, cb: Callable, note := "") -> Control:
		var i := item(text, cb, {on_board = true, note = note, px = minf(30.0, 42.0 / Look.text_scale)})
		i.name = text.replace(" ", "")
		list.add_child(i)
		if _first == null: _first = i
		return i
	var saved := Facts.has_save()
	if saved:
		var n := Facts.night()
		add.call("Continue", func() -> void: Game.ask(Facts.camp(), &"continue_campaign"), Facts.night_line(n))
	add.call("New winter", _new_winter)
	add.call("VR setup", func() -> void: menu.go("settings", {section = "VR"}), "Enter your height here" if Row.unentered("vr/player_height") and not saved else "")
	add.call("Settings", func() -> void: menu.go("settings"))
	add.call("Field manual", func() -> void: menu.go("manual"))
	add.call("Credits", func() -> void: menu.go("credits"))
	add.call("Quit", func() -> void:
		menu.ask("Quit", "Leave Maakuoppa.", [["Quit", func() -> void:
			Settings.save()
			get_tree().quit(), true], ["Stay", Callable()]]))
	add_child(list)
	var list_w := 640.0
	list.custom_minimum_size.x = list_w
	list.reset_size()
	var h := list.get_combined_minimum_size().y
	var top := clampf(310.0, 268.0, 810.0 - h)
	list.position = Vector2((1600.0 - list_w) * 0.5, top)
	# A plain dark board centred ahead of the VR gaze so the laser naturally meets the menu.
	var board := ColorRect.new()
	board.color = Color(Look.BOARD, 0.90)
	board.position = Vector2(list.position.x - 18.0, top - 16.0)
	board.size = Vector2(list_w + 36.0, h + 32.0)
	board.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(board)
	move_child(board, 1)

	var ver_str := str(ProjectSettings.get_setting("application/config/version", ""))
	if ver_str != "":
		var ver := Look.label("v" + ver_str, "ChalkSmall")
		ver.name = "Version"
		ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ver.add_theme_color_override("font_color", Color(Look.CHALK_DIM, 0.72))
		ver.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
		ver.add_theme_constant_override("shadow_offset_y", 1)
		ver.add_theme_constant_override("shadow_outline_size", 3)
		var vh := Look.fs(18) * 1.5
		ver.position = Vector2(1320.0, 882.0 - vh)
		ver.size = Vector2(250.0, vh)
		add_child(ver)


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
