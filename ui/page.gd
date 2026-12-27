extends Control
## One page of the menu. Built fresh each time it is shown; whatever must survive goes in args.

const Look := preload("res://ui/look.gd")
const Item := preload("res://ui/widgets/item.gd")
const Reader := preload("res://ui/widgets/reader.gd")
const SHEET := Rect2(74, 50, 1452, 760)

var menu: Control
var page_name := ""
var args := {}
var board_rect := Rect2(50, 26, 1500, 848)     # empty: straight over the game


func build() -> void: pass
func leave() -> void: pass
func tick() -> void: pass                       # twice a second while shown
func first_focus() -> Control: return find_next_valid_focus()
func on_back() -> bool: return false            # true: handled here
func handle(_e: InputEvent) -> bool: return false
func hints() -> Array: return [["choose", "Choose"], ["accept", "Confirm"], ["back", "Back"]]


## A sheet of paper on the board. Returns the control the content goes in.
func sheet(r: Rect2, margin := 40.0, pitch := Look.GRID) -> VBoxContainer:
	var p := Look.sheet(pitch)
	p.position = r.position
	p.size = r.size
	add_child(p)
	var m := Look.pad(Look.vbox(), margin, margin, margin, margin)
	m.position = r.position
	m.size = r.size
	m.custom_minimum_size = r.size
	add_child(m)
	return m.get_child(0)


## Heading over a double rule, as printed forms have it.
func heading(into: Container, title: String, right := "") -> void:
	var h := Look.hbox(20)
	h.add_child(Look.fill(Look.label(title, "Head")))
	if right != "":
		var l := Look.label(right, "Small")
		l.size_flags_vertical = Control.SIZE_SHRINK_END
		h.add_child(l)
	into.add_child(h)
	into.add_child(Look.gap(8))
	into.add_child(Look.line(Look.INK, 3))
	into.add_child(Look.gap(3))
	into.add_child(Look.line(Look.INK, 1))


func item(t: String, cb: Callable, opts := {}) -> Control:
	return Item.make(t, cb, opts)
