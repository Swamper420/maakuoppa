extends "res://ui/page.gd"

var _reader: ScrollContainer
var _back: Control


func build() -> void:
	var s := sheet(SHEET, 60)
	heading(s, "Credits")
	s.add_child(Look.gap(20))
	_reader = Reader.new()
	s.add_child(_reader)
	var v := Look.vbox(0)
	Look.fill(v)
	_reader.add_child(v)
	v.add_child(Look.label("Maakuoppa %s" % ProjectSettings.get_setting("application/config/version", ""), "Sub"))
	v.add_child(Look.label("After a story about Pekka of Kainuu, his Mättääjä-3000 and a cast-iron skillet.", "", true))
	v.add_child(Look.label("Made with Godot Engine %s, godotengine.org, MIT licence. Physics: Jolt. VR: OpenXR." % Engine.get_version_info().string.get_slice("-", 0), "", true))
	for m: String in ["ui", "world", "atmosphere", "player", "arms", "machines", "camp", "audio"]:
		var t := FileAccess.get_file_as_string("res://%s/CREDITS.md" % m) if FileAccess.file_exists("res://%s/CREDITS.md" % m) else ""
		if t != "":
			_markdown(v, t, m)
	s.add_child(Look.gap(14))
	_back = item("Back", func() -> void: menu.back(), {framed = true, min_w = 160.0})
	_back.size_flags_horizontal = SIZE_SHRINK_BEGIN
	s.add_child(_back)


## Strip markdown links, emphasis and inline formatting for plain display.
static func clean_line(s: String) -> String:
	var re_link := RegEx.create_from_string("\\[([^\\]]*)\\]\\(([^)]*)\\)")
	var re_ital := RegEx.create_from_string("\\*([^*\\s](?:[^*]*[^*\\s])?)\\*")
	var out := re_link.sub(s.trim_prefix("- ").trim_prefix("* "), "$1, $2", true)
	out = out.replace("**", "").replace("`", "").replace("<", "").replace(">", "")
	return re_ital.sub(out, "$1", true)


## The modules keep their credits as short markdown lists and tables; print them as plain text.
func _markdown(v: VBoxContainer, t: String, m: String) -> void:
	v.add_child(Look.gap(20))
	v.add_child(Look.label({"ui": "Print", "world": "Land and forest", "atmosphere": "Sky and snow", "player": "Pekka", "arms": "Arms and tools", "machines": "Machines", "camp": "The dugout", "audio": "Sound"}[m], "Group"))
	v.add_child(Look.gap(2))
	var para := ""
	for raw in (t + "\n\n").split("\n"):
		var s := raw.strip_edges()
		var table := s.begins_with("|")
		var fresh := table or s.begins_with("- ") or s.begins_with("* ")
		if (s == "" or fresh or s.begins_with("#")) and para != "":
			v.add_child(Look.label(para, "", true))
			para = ""
		if s == "" or s.begins_with("#") or s.lstrip("|-: ") == "":
			continue
		if table:
			s = "  ".join(Array(s.split("|", false)).map(func(c: String) -> String: return c.strip_edges()).filter(func(c: String) -> bool: return c != ""))
		s = clean_line(s)
		para += ("" if para == "" else " ") + s


func first_focus() -> Control:
	return _back


func hints() -> Array:
	return [["scroll", "Scroll"], ["back", "Back"]]
