extends "res://ui/page.gd"
## Between two nights: number, name, what the name means, the air. On black, nothing moves.

const Facts := preload("res://ui/facts.gd")


func _init() -> void:
	board_rect = Rect2()


func hints() -> Array: return []
func first_focus() -> Control: return null


func build() -> void:
	var n := int(args.get("night", Facts.night()))
	var i := Facts.info(n)
	var v := Look.vbox(0)
	v.position = Vector2(500, 300)
	v.custom_minimum_size.x = 640
	v.add_child(Look.label("Night %d" % n, "ChalkSmall"))
	v.add_child(Look.gap(6))
	var name_ := Look.label(str(i.name), "ChalkTitle", true)
	name_.add_theme_font_size_override("font_size", Look.fs(64))
	v.add_child(name_)
	v.add_child(Look.label(str(i.get("gloss", "")), "Chalk", true))
	v.add_child(Look.gap(26))
	v.add_child(Look.line(Look.CHALK_DIM, 1))
	v.add_child(Look.gap(18))
	v.add_child(Look.label("%s, %s" % [Look.temp(Facts.temperature(n)), Facts.sky(n)], "Chalk", true))
	if str(i.get("brief", "")) != "":
		v.add_child(Look.gap(14))
		var b := Look.label(str(i.brief), "Italic", true)
		b.add_theme_color_override("font_color", Look.CHALK_DIM)
		v.add_child(b)
	add_child(v)
