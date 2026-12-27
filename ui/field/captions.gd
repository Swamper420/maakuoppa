extends Node
## Captions and prompts. On the screen low in the middle; in VR a card 1.6 m away that stays where it is until the head has
## turned well away, then drifts after it. Never rolls, never sticks to the face.

const Look := preload("res://ui/look.gd")
const Slip := preload("res://ui/field/slip.gd")
const Card := preload("res://ui/field/card.gd")
const Vr := preload("res://ui/vr/vr.gd")
const DIST := 1.6
const UNIT_M := 1.16 / 1600.0 * DIST     # one design unit covers the same angle as on the menu panel
const DROP := -0.33                       # radians below the horizon of the gaze

var slip: Control
var card: Card
var layer: CanvasLayer
var _speech: Array = []          # [{text, who, left}]
var _sound := {}
var _prompt := {}
var _dirty := false
var _yaw := 0.0
var _pitch := DROP
var _drifting := false
var _alpha := 0.0
var _said := {}                   # sound caption -> time it was last written
var _rotor_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	slip = Slip.new()
	if Game.xr_active:
		card = Card.new()
		add_child(card)
		card.setup(slip)
	else:
		layer = CanvasLayer.new()
		layer.layer = 55
		layer.visible = false
		layer.add_child(slip)
		add_child(layer)
		get_tree().root.size_changed.connect(func() -> void: _dirty = true)
	Events.caption.connect(_on_caption)
	Events.prompt.connect(_on_prompt)
	Settings.watch("access/text_scale", self, func(_v: Variant) -> void: _dirty = true)
	Settings.watch("access/captions", self, func(on: bool) -> void:
		if not on: _speech = _speech.filter(func(s: Dictionary) -> bool: return s.who != &"directorate"); _dirty = true)
	Settings.watch("access/sound_captions", self, func(on: bool) -> void:
		if not on: _sound = {}; _dirty = true)
	Game.state_changed.connect(func(s: int, _p: int) -> void:
		if s in [Game.State.MENU, Game.State.LOADING]:
			_speech.clear(); _sound = {}; _prompt = {}; _dirty = true)
	_listen()


func _on_caption(text: String, who: StringName, seconds: float) -> void:
	if who == &"sound":
		say_sound(text, seconds)
		return
	var written: bool = Settings.value("access/captions") or (who != &"directorate" and int(Settings.value("aid/prompts")) > 0)
	if text == "" or not written:
		return
	_speech = _speech.filter(func(s: Dictionary) -> bool: return s.who != who)
	_speech.append({text = text, who = who, left = maxf(seconds, 1.2) + 0.4})
	if _speech.size() > 2:
		_speech.pop_front()
	_dirty = true


func _on_prompt(text: String, seconds: float) -> void:
	if text != "" and int(Settings.value("aid/prompts")) == 0:
		return
	_prompt = {} if text == "" else {text = text, left = seconds if seconds > 0.0 else 8.0}
	_dirty = true


func _process(delta: float) -> void:
	if Settings.value("access/sound_captions") and Game.playing() and not Game.paused:
		_rotors(delta)
	if _speech.is_empty() and _sound.is_empty() and _prompt.is_empty():
		if _dirty:
			_dirty = false
			_set_visible(false)
		return
	if not Game.paused:
		var n := _speech.size()
		for s in _speech: s.left -= delta
		_speech = _speech.filter(func(s: Dictionary) -> bool: return s.left > 0.0)
		_dirty = _dirty or n != _speech.size()
		for d: Dictionary in [_sound, _prompt]:
			if d.size():
				d.left -= delta
				if d.left <= 0.0:
					d.clear()
					_dirty = true
	if _dirty:
		_dirty = false
		_compose()
	_set_visible(slip.lines.size() > 0 and not Game.ui.is_open())
	if card and card.visible:
		_follow(delta)


func _set_visible(on: bool) -> void:
	if card:
		if on and not card.visible:
			_alpha = 0.0
			_place_now()
		card.visible = on
	elif layer.visible != on:
		layer.visible = on


func _compose() -> void:
	var l := []
	if _prompt.size():
		l.append({text = _prompt.text, style = "text", color = Look.CHALK, px = 23.0})
	for s in _speech:
		match s.who:
			&"directorate": l.append({text = String(s.text).to_upper(), style = "machine", color = Look.CHALK, px = 22.0})
			&"pekka": l.append({text = s.text, style = "italic", color = Look.CHALK, px = 24.0})
			_: l.append({text = s.text, style = "text", color = Look.CHALK, px = 23.0})
	if _sound.size():
		l.append({text = _sound.text, style = "text", color = Look.CHALK_DIM, px = 20.0})
	slip.lines = l
	if l.is_empty():
		return
	if card:
		slip.max_width = 900.0
		card.refresh(UNIT_M)
	else:
		var w := Vector2(get_tree().root.size)
		slip.unit = maxf(0.4, minf(w.x / 1600.0, w.y / 900.0))
		slip.max_width = minf(1000.0, w.x / slip.unit - 60.0)
		slip.layout()
		slip.position = Vector2((w.x - slip.size.x) * 0.5, w.y * 0.90 - slip.size.y).round()


# ---------------------------------------------------------------- in the world

func _gaze() -> Array:            # [eye, yaw, pitch]
	var cam := Vr.camera(self)
	if cam == null:
		return []
	var f := -cam.global_basis.z
	return [cam.global_position, atan2(-f.x, -f.z), asin(clampf(f.y, -1.0, 1.0))]


func _place_now() -> void:
	var g := _gaze()
	if g.size():
		_yaw = g[1]
		_pitch = clampf(g[2] + DROP, -0.9, 0.6)
		_drifting = false


func _follow(delta: float) -> void:
	_alpha = move_toward(_alpha, 1.0, delta * 5.0)
	card.set_fade(_alpha)
	var g := _gaze()
	if g.is_empty():
		return
	var dy := wrapf(g[1] - _yaw, -PI, PI)
	var goal_p := clampf(g[2] + DROP, -0.9, 0.6)
	var dp := goal_p - _pitch
	if absf(dy) > 0.38 or absf(dp) > 0.24:
		_drifting = true
	if _drifting:
		var k := 1.0 - exp(-3.2 * delta)
		_yaw += dy * k
		_pitch += dp * k
		if absf(dy) < 0.03 and absf(dp) < 0.03:
			_drifting = false
	var dir := Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	card.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), g[0] + dir * DIST)


# ---------------------------------------------------------------- sound captions

func say_sound(text: String, seconds := 2.4, pos := Vector3.INF, again := 5.0) -> void:
	if not Settings.value("access/sound_captions") or not Game.playing():
		return
	var now := Time.get_ticks_msec() * 0.001
	if now - float(_said.get(text, -99.0)) < again:
		return
	_said[text] = now
	_sound = {text = text + where(pos), left = seconds}
	_dirty = true


func _ear() -> Transform3D:
	var c := Vr.camera(self)
	return c.global_transform if c else Transform3D()


## ", behind you to the left, near"
func where(pos: Vector3) -> String:
	if pos == Vector3.INF:
		return ""
	var e := _ear()
	var d := pos - e.origin
	var flat := Vector2(d.x, d.z)
	if flat.length() < 1.2:
		return ", above you" if d.y > 1.0 else ""
	var f := Vector2(-e.basis.z.x, -e.basis.z.z)
	var a := rad_to_deg(f.angle_to(flat))
	var side: String = ["ahead", "ahead, right", "right", "behind, right", "behind", "behind, left", "left", "ahead, left"][posmod(roundi(a / 45.0), 8)]
	return ": " + side + (", near" if d.length() < 12.0 else ", far" if d.length() > 45.0 else "")


func _on_roof(pos: Vector3) -> bool:
	var e := _ear().origin
	return Game.ask(Game.camp, &"inside", [e], false) and Vector2(pos.x - e.x, pos.z - e.z).length() < 4.0 and pos.y > e.y


func _listen() -> void:
	Events.machine_step.connect(func(_m: Node3D, pos: Vector3, _w: float) -> void:
		if _on_roof(pos): say_sound("Steps on the roof. The logs creak", 2.4, Vector3.INF, 3.0)
		elif pos.distance_to(_ear().origin) < 60.0: say_sound("Heavy steps", 2.2, pos, 4.0))
	Events.machine_down.connect(func(m: Node3D, _s: float) -> void: say_sound("A machine falls", 2.6, m.global_position, 1.0))
	Events.machine_rebooted.connect(func(m: Node3D) -> void: say_sound("Servos start again", 2.6, m.global_position, 1.0))
	Events.lidar_sweep.connect(func(m: Node3D, on: bool) -> void:
		if on and m and m.global_position.distance_to(_ear().origin) < 40.0: say_sound("Lidar ticking", 2.0, m.global_position, 8.0))
	Events.bow_strain.connect(func(a: float, _p: Vector3) -> void:
		if a > 1.0: say_sound("The ski cracks", 1.6, Vector3.INF, 1.5)
		elif a > 0.85: say_sound("The ski creaks", 1.6, Vector3.INF, 4.0))
	Events.bow_latched.connect(func(_p: Vector3) -> void: say_sound("The latch takes the string", 1.6, Vector3.INF, 1.0))
	Events.bow_snapped.connect(func(_p: Vector3) -> void: say_sound("The ski splits", 2.4, Vector3.INF, 1.0))
	Events.hatch.connect(func(open: bool, p: Vector3) -> void: say_sound("Hatch opens" if open else "Hatch shuts", 1.6, p, 0.5))
	Events.noise.connect(func(pos: Vector3, _r: float, source: StringName) -> void:
		if source == &"branch": say_sound("A branch breaks", 2.0, pos, 2.0)
		elif source == &"teeth": say_sound("Your teeth chatter", 1.8, Vector3.INF, 8.0))


## Rotors have no event of their own: listen twice a second for the nearest drone and say when it comes, turns or goes.
var _rotor_said := ""
func _rotors(delta: float) -> void:
	_rotor_t -= delta
	if _rotor_t > 0.0:
		return
	_rotor_t = 0.5
	var e := _ear().origin
	var best: Node3D = null
	for m: Node3D in Game.ask(Game.machines, &"all", [], []):
		if is_instance_valid(m) and m.get("kind") == &"drone" and m.get("alive") != false and m.global_position.distance_to(e) < 110.0:
			if best == null or m.global_position.distance_to(e) < best.global_position.distance_to(e):
				best = m
	var s := where(best.global_position) if best else ""
	if best and s == "": s = ", above you"
	if s != _rotor_said:
		_rotor_said = s
		say_sound("Rotors" + s if best else "The rotors are gone", 2.4, Vector3.INF, 1.5)


func demo() -> void:
	Settings.put("access/sound_captions", true)
	Events.prompt.emit("Hold F to dig. Snow lies thinner under the spruces.", 600.0)
	Events.caption.emit("Surrender your biological matter for optimization.", &"directorate", 600.0)
	Events.caption.emit("It does not know that I am here.", &"pekka", 600.0)
	_sound = {text = "Heavy steps" + where(_ear().origin + _ear().basis * Vector3(-8, 0, 8)), left = 600.0}
