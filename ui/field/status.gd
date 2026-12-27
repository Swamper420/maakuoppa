extends Node
## aid/status: four figures. On the back of the free wrist in VR. Twice a second.

const Slip := preload("res://ui/field/slip.gd")
const Card := preload("res://ui/field/card.gd")
const Look := preload("res://ui/look.gd")

var slip: Control
var card: Card
var _t := 0.0
var _last := []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	slip = Slip.new()
	card = Card.new()
	add_child(card)
	card.setup(slip, 60)
	Settings.watch("aid/status", self, func(on: bool) -> void:
		set_process(on)
		_last = []
		_t = 0.0
		if not on: _set_visible(false))
	Settings.watch("access/text_scale", self, func(_v: Variant) -> void:
		_last = []
		_t = 0.0)


func _set_visible(on: bool) -> void:
	card.visible = on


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
			card.refresh(0.00042)
	if card and Game.player and Game.player.has_method("hand_transform"):
		var i := 1 - int(Settings.value("vr/dominant_hand"))
		var h: Transform3D = Game.player.hand_transform(i)
		# lies on the back of the forearm above the watch: matches player/watch.gd (-X up/12, -Z hand/3 on left)
		var thumb := -1.0 if i == 0 else 1.0
		var b := Basis(h.basis.z * thumb, h.basis.x * thumb, h.basis.y)
		var half_w := (card.quad.mesh as QuadMesh).size.x * 0.5
		card.global_transform = Transform3D(b.orthonormalized(), h * Vector3(0.012 * thumb, 0.064, 0.155 + half_w))
