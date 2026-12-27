extends Node
## Desktop only. A two-pixel dot with a name and a key, and only while something can be taken or used.

const Look := preload("res://ui/look.gd")
const Slip := preload("res://ui/field/slip.gd")
const Bindings := preload("res://ui/bindings.gd")
const REACH := 1.9

var layer: CanvasLayer
var _mark: Control
var _text := ""
var _t := 0.0


func _ready() -> void:
	if Game.xr_active:
		set_process(false)
		return
	layer = CanvasLayer.new()
	layer.layer = 41
	layer.visible = false
	_mark = Control.new()
	_mark.set_anchors_preset(Control.PRESET_FULL_RECT)
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.draw.connect(_draw_mark)
	layer.add_child(_mark)
	add_child(layer)


func _draw_mark() -> void:
	var u := maxf(0.4, minf(_mark.size.x / 1600.0, _mark.size.y / 900.0))
	var c := (_mark.size * 0.5).floor()
	_mark.draw_rect(Rect2(c - Vector2.ONE * ceilf(2.0 * u), Vector2.ONE * ceilf(4.0 * u)), Color(Look.CHALK, 0.8))
	var f := Look.font("text")
	var fs_ := maxi(8, roundi(18.0 * u * Look.text_scale))
	var p := (c + Vector2(16.0 * u, fs_ * 0.36)).round()
	_mark.draw_string_outline(f, p, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, maxi(2, roundi(3.0 * u)), Color(Look.BOARD, 0.8))
	_mark.draw_string(f, p, _text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK)


## What the use key would act on. Player may answer itself; otherwise the nearest thing along the middle of the view.
func _target() -> Node3D:
	if Game.player and Game.player.has_method("use_target"):
		return Game.player.use_target()
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return null
	var o := cam.global_position
	var d := -cam.global_basis.z
	var best: Node3D = null
	var best_a := 0.16
	for n in Grab.all:
		if not is_instance_valid(n) or not n.is_visible_in_tree():
			continue
		var to: Vector3 = (n.grab_point() if n.has_method("grab_point") else n.global_position) - o
		var l := to.length()
		if l > REACH or l < 0.05 or not is_finite(n.grab_distance(o + to, 1)):
			continue
		var a := d.angle_to(to) * clampf(l, 0.5, 1.9)
		if a < best_a:
			best_a = a
			best = n
	return best


static func name_for(n: Node3D) -> String:
	var l: Variant = n.get("label")
	if l is String and l != "":
		return l
	var k: Variant = n.get("kind")
	if k is StringName and k != &"":
		var i := Defs.item(k)
		return "Take %s" % i.gloss if i.has("gloss") else "Take"
	return "Take hold"


func _process(delta: float) -> void:
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.1
	var n: Node3D = _target() if Game.playing() and not Game.paused else null
	var s := "" if n == null else "%s  %s" % [Bindings.setting("ctl/key_use"), name_for(n)]
	if s != _text:
		_text = s
		_mark.queue_redraw()
	if layer.visible != (s != ""):
		layer.visible = s != ""
