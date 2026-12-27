extends "res://ui/page.gd"
func build() -> void:
	var s := sheet(SHEET)
	heading(s, "Field manual")
	s.add_child(item("Back", func() -> void: menu.back()))
