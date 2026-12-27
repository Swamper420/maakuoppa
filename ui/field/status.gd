extends Node
## aid/status: four figures. In the corner of the screen, or on the back of the free wrist in VR. Twice a second.

const Slip := preload("res://ui/field/slip.gd")
const Card := preload("res://ui/field/card.gd")
const Look := preload("res://ui/look.gd")

var slip: Control
var card: Card
var layer: CanvasLayer
var _t := 0.0
var _last := []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	slip = Slip.new()
	if Game.xr_active:
		card = Card.new()
		add_child(card)
		card.setup(slip, 60)
	else:
		layer = CanvasLayer.new()
		layer.layer = 40
		layer.visible = false
		layer.add_child(slip)
		add_child(layer)
	Settings.watch("aid/status", self, func(on: bool) -> void:
		set_process(on)
		_last = []
		_t = 0.0
		if not on: _set_visible(false))


func _set_visible(on: bool) -> void:
	if card: card.visible = on
	else: layer.visible = on


static func figures() -> Array:
	var p := Game.player
	var body: Variant = p.get("body") if p else null
	var core := float(body.get("core")) if body and body.get("core") != null else 37.0
	var kcal := float(body.get("energy")) if body and body.get("energy") != null else 0.0
	var pos: Vector3 = Game.ask(p, &"chest_position", [], Vector3.ZERO)
	var heat: float = float(Game.ask(p, &"heat_signature", [], 0.0)) * (1.0 - 0.75 * float(Game.ask(Game.world, &"canopy", [pos], 0.0)))
	return [["Core", Look.temp(core, 1), "37.0 °C"], ["Energy", "%d kcal" % roundi(kcal), "0000 kcal"],
		["Heat seen from above", "%d %%" % roundi(clampf(heat, 0.0, 1.0) * 100.0), "100 %"], ["Under snow", "%d %%" % roundi(clampf(float(Game.ask(p, &"buried", [], 0.0)), 0.0, 1.0) * 100.0), "100 %"]]


func _process(delta: float) -> void:
	var on: bool = Game.playing() and not Game.ui.is_open()
	_set_visible(on)
	if not on:
		return
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		var f := figures()
		if f != _last:
			_last = f
			slip.columns = f
			if card:
				card.refresh(0.00042)
			else:
				var w := Vector2(get_tree().root.size)
				slip.unit = maxf(0.4, minf(w.x / 1600.0, w.y / 900.0))
				slip.layout()
				slip.position = Vector2(28.0 * slip.unit, w.y - slip.size.y - 28.0 * slip.unit).round()
	if card and Game.player and Game.player.has_method("hand_transform"):
		var i := 1 - int(Settings.value("vr/dominant_hand"))
		var h: Transform3D = Game.player.hand_transform(i)
		# lies on the back of the hand and the wrist, to be read like a watch: up is towards the thumb
		var thumb := 1.0 if i == 0 else -1.0
		var b := Basis(h.basis.z * thumb, h.basis.x * thumb, h.basis.y)
		card.global_transform = Transform3D(b.orthonormalized(), h * Vector3(0, 0.045, 0.09))
