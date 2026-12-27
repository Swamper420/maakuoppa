extends Node
## Look at the watch and the task is written beside it: what, how far along, which way, how far, and the next thing the hand has
## to do. Nothing to press. It stands over the wrist, faces the eyes and never rolls; look away and it is gone.

const Slip := preload("res://ui/field/slip.gd")
const Card := preload("res://ui/field/card.gd")
const Look := preload("res://ui/look.gd")
const Facts := preload("res://ui/facts.gd")
const Vr := preload("res://ui/vr/vr.gd")
const WIDTH := 560.0             # design units
const UNIT_RAD := 0.00100        # what one of them covers, in radians: 26 units of type are about one and a half degrees
const LOOKS := 0.86              # cosine of the angle between the gaze and the wrist to begin, 31 degrees
const LEAVES := 0.77             # and to end, 40 degrees
const READ := 1.2                # seconds that count as having read it

var slip: Control
var card: Card
var _held := 0.0
var _gone := 0.0
var _open := false
var _alpha := 0.0
var _t := 0.0
var _last := []
var _read := 0.0
var _at := Vector3.INF
var _size := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	slip = Slip.new()
	slip.align = HORIZONTAL_ALIGNMENT_LEFT
	slip.max_width = WIDTH
	card = Card.new()
	add_child(card)
	card.setup(slip, 94, 0.4)
	Settings.watch("access/text_scale", self, func(_v: Variant) -> void: _last = [])


func is_open() -> bool:
	return _open


## [wrist, away from its back], or [] when it cannot be seen or is busy.
func _wrist() -> Array:
	var p := Game.player
	if p == null or not p.has_method("hand_transform"):
		return []
	var i := 1 - int(Settings.value("vr/dominant_hand"))
	if Game.ask(p, &"held", [i], null) != null:
		return []
	var view: Variant = p.get("view")
	var watch: Variant = view.get("watch") if view else null
	if watch is Node3D and (watch as Node3D).is_visible_in_tree():
		return [watch.global_position, watch.global_basis.y.normalized()]
	var h: Transform3D = p.hand_transform(i)
	return [h * Vector3(0, 0.017, 0.09), h.basis.y.normalized()]


func _process(delta: float) -> void:
	var cam := Vr.camera(self)
	var on: bool = Game.playing() and not Game.paused and not Game.ui.is_open() and not Game.ask(Game.ui, &"card_up", [], false) and cam != null
	var w := _wrist() if on else []
	var looking := false
	if w.size():
		var to: Vector3 = w[0] - cam.global_position
		var d := to.length()
		var facing: float = -(w[1] as Vector3).dot(to / maxf(d, 0.01))
		looking = d > 0.12 and d < 0.75 and (-cam.global_basis.z).dot(to / maxf(d, 0.01)) > (LEAVES if _open else LOOKS) and facing > (0.15 if _open else 0.40)
	_held = _held + delta if looking else 0.0
	_gone = 0.0 if looking else _gone + delta
	if not _open and _held > 0.18:
		_open = true
		_read = 0.0
		_last = []
		_t = 0.0
		_at = Vector3.INF
		Vr.pulse(1 - int(Settings.value("vr/dominant_hand")), 0.12, 0.03)
	elif _open and (_gone > 0.35 or not on):
		_open = false
	_alpha = move_toward(_alpha, 1.0 if _open else 0.0, delta * 7.0)
	card.visible = _alpha > 0.0 and on
	if not card.visible:
		return
	card.set_fade(_alpha)
	if _open:
		_read += delta
		if _read >= READ and _read - delta < READ:
			Events.wrist_read.emit()
	_t -= delta
	if _t <= 0.0:
		_t = 0.12
		_compose(cam)
	if w.size():
		_place(cam, w[0], delta)


func _place(cam: Camera3D, wrist: Vector3, delta: float) -> void:
	var eye := cam.global_position
	var d := clampf(eye.distance_to(wrist), 0.22, 0.6)
	if _size == 0.0 or _at == Vector3.INF:
		_size = d
	var tall := (card.quad.mesh as QuadMesh).size.y * _size / 0.4
	var goal := wrist + Vector3.UP * (tall * 0.5 + 0.045) + (eye - wrist).normalized() * 0.03
	# Steadied: a hand is never still.
	_at = goal if _at == Vector3.INF or _at.distance_to(goal) > 0.3 else _at.lerp(goal, 1.0 - exp(-14.0 * delta))
	var dir := (_at - eye).normalized()
	card.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.98 else cam.global_basis.y).scaled(Vector3.ONE * _size / 0.4), _at)


func _compose(cam: Camera3D) -> void:
	var o := Facts.objective()
	var f := -cam.global_basis.z
	if Vector2(f.x, f.z).length() < 0.25:
		f = cam.global_basis.y
	var facing := atan2(f.x, -f.z)
	var step := deg_to_rad(3.0)
	var north := snappedf(wrapf(-facing, -PI, PI), step)
	var target := NAN
	var pos: Vector3 = o.get("pos", Vector3.INF)
	if pos != Vector3.INF:
		var to := pos - Vector3(Game.ask(Game.player, &"feet_position", [], cam.global_position))
		if Vector2(to.x, to.z).length() > 0.7:
			target = snappedf(wrapf(atan2(to.x, -to.z) - facing, -PI, PI), step)
	var lines := rows(o)
	var now := [lines, north, -99.0 if is_nan(target) else target]
	if now == _last:
		return
	_last = now
	slip.max_width = WIDTH * lerpf(1.0, maxf(1.0, Look.text_scale), 0.6)     # large type gets a wider card, not only a taller one
	slip.lines = lines
	slip.dial = {north = north, target = target}
	card.refresh(UNIT_RAD * 0.4)


## What the card says, top to bottom.
static func rows(o: Dictionary) -> Array:
	var l := []
	var head := str(o.get("label", ""))
	if head == "":
		head = str(o.get("text", ""))
	if str(o.get("state", "")) != "":
		head += ": " + str(o.state)
	l.append({text = head, style = "strong", color = Look.CHALK, px = 30.0})
	if str(o.get("where", "")) != "":
		l.append({text = str(o.where), style = "text", color = Look.CHALK, px = 25.0})
	var how := str(o.get("how", ""))
	if how == "" and int(Settings.value("aid/prompts")) > 0:
		how = str(o.get("text", ""))
	if str(o.get("where", "")) != "":
		how = how.trim_prefix(str(o.where) + ". ")      # the line above has said it
	if how != "":
		l.append({text = how, style = "text", color = Look.CHALK_DIM, px = 22.0})
	var s := Facts.supper()
	if s.size():
		l.append({text = "Eaten %d of %d kcal. Light in %d h %02d min." % [roundi(s.eaten), roundi(s.needed), int(s.hours), int(fmod(s.hours, 1.0) * 60.0)], style = "text", color = Look.CHALK_DIM, px = 20.0})
	return l
