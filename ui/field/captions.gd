extends Node
## Captions and prompts. A card 1.6 m away that stays where it is until the head has
## turned well away, then drifts after it. Never rolls, never sticks to the face.

const Look := preload("res://ui/look.gd")
const Slip := preload("res://ui/field/slip.gd")
const Card := preload("res://ui/field/card.gd")
const Vr := preload("res://ui/vr/vr.gd")
const DIST := 1.6
const UNIT_M := 1.16 / 1600.0 * DIST     # one design unit covers the same angle as on the menu panel
const DROP := -0.33                       # radians below the horizon of the gaze
const LIFT := 0.30                        # above it while the wrist is being read: the watch, its card and the hand fill the lower half

var slip: Control
var card: Card
var _speech: Array = []          # [{text, who, left}]
var _sound := {}
var _prompt := {}
var _under := {}                 # a longer prompt that a short remark has covered; it comes back
var _task := {}                  # {done, head, where, left}: what was finished, what is next
var _task_id := ""
var _dirty := false
var _held := false
var _drop := DROP
var _yaw := 0.0
var _pitch := DROP
var _drifting := false
var _alpha := 0.0
var _said := {}                   # sound caption -> time it was last written
var _rotor_t := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	slip = Slip.new()
	card = Card.new()
	add_child(card)
	card.setup(slip, 95, 0.001)  # captions must remain readable underground
	Events.caption.connect(_on_caption)
	Events.prompt.connect(_on_prompt)
	Events.objective_changed.connect(_on_objective)
	Events.wrist_read.connect(func() -> void: _task = {}; _dirty = true)   # the wrist said the same
	Events.night_started.connect(func(_n: int) -> void: _task = {}; _task_id = "")
	Settings.watch("access/text_scale", self, func(_v: Variant) -> void: _dirty = true)
	Settings.watch("access/captions", self, func(on: bool) -> void:
		if not on: _speech = _speech.filter(func(s: Dictionary) -> bool: return s.who != &"directorate"); _dirty = true)
	Settings.watch("access/sound_captions", self, func(on: bool) -> void:
		if not on: _sound = {}; _dirty = true)
	Game.state_changed.connect(func(s: int, _p: int) -> void:
		if s in [Game.State.MENU, Game.State.LOADING, Game.State.NIGHT_END, Game.State.DEAD]:
			# The unit finishes its sentence over him, so its words stay as long as its voice.
			_speech = _speech.filter(func(l: Dictionary) -> bool: return s == Game.State.DEAD and l.who == &"directorate")
			_sound = {}; _prompt = {}; _under = {}; _task = {}; _dirty = true)
	_listen()


func _on_caption(text: String, who: StringName, seconds: float) -> void:
	if who == &"sound":
		say_sound(text, seconds)
		return
	var written: bool = Settings.value("access/captions") or (who != &"directorate" and int(Settings.value("aid/prompts")) > 0)
	if text == "":                    # cut off: a unit destroyed in the middle of a word
		_speech = _speech.filter(func(s: Dictionary) -> bool: return s.who != who)
		_dirty = true
		return
	if not written:
		return
	_speech = _speech.filter(func(s: Dictionary) -> bool: return s.who != who)
	_speech.append({text = text, who = who, left = maxf(seconds, 1.2) + 0.4})
	if _speech.size() > 2:
		_speech.pop_front()
	_dirty = true


func _on_prompt(text: String, seconds: float) -> void:
	if text != "" and int(Settings.value("aid/prompts")) == 0:
		return
	if text == "":
		_prompt = {}
		_under = {}
	else:
		# "Mittens off." must not cost him the instruction he was reading.
		if seconds < 4.0 and _prompt.size() and _prompt.left > 1.5 and _prompt.left > seconds:
			_under = _prompt
		elif seconds >= 4.0:
			_under = {}
		_prompt = {text = text, left = seconds if seconds > 0.0 else 8.0}
	_dirty = true


## A task begun, moved on or finished. One card: what is done, small, over what comes next.
func _on_objective(o: Dictionary) -> void:
	if int(Settings.value("aid/prompts")) == 0 or not Game.playing():
		return
	var label := str(o.get("label", ""))
	if o.get("done", false):
		_task = {done = "Done: " + label, head = "", where = "", left = 5.0}
		if not o.get("extra", false):
			_task_id = ""
	elif str(o.get("id", "")) != _task_id:
		_task_id = str(o.get("id", ""))
		var text := str(o.get("text", ""))
		var where_ := str(o.get("where", ""))
		_task = {done = _task.get("done", ""), head = text, where = where_, left = clampf(4.0 + (text.length() + where_.length()) / 11.0, 6.0, 14.0)}
	elif str(o.get("state", "")) != "":
		_task = {done = "", head = "%s: %s" % [label, o.state], where = "", left = 4.0}
	else:
		return
	Look.sound(&"write")
	_dirty = true


## The night's own card is up, or he is reading the wrist: the task and the how-to wait, and lose no time by it.
func _waits() -> bool:
	return Game.ask(Game.ui, &"card_up", [], false) or _wrist_up()


func _wrist_up() -> bool:
	var w: Node = Game.ui.get("wrist") if Game.ui else null
	return w != null and w.is_open()


func _process(delta: float) -> void:
	var drop := LIFT if _wrist_up() else DROP
	if drop != _drop:
		_drop = drop
		_alpha = 0.0
		_place_now()
	if Settings.value("access/sound_captions") and Game.playing() and not Game.paused:
		_rotors(delta)
	if _speech.is_empty() and _sound.is_empty() and _prompt.is_empty() and _task.is_empty():
		if _dirty:
			_dirty = false
			_set_visible(false)
		return
	if not Game.paused:
		var n := _speech.size()
		for s in _speech: s.left -= delta
		_speech = _speech.filter(func(s: Dictionary) -> bool: return s.left > 0.0)
		_dirty = _dirty or n != _speech.size()
		var held := _waits()
		if held != _held:
			_held = held
			_dirty = true
		for d: Dictionary in [_sound, _prompt, _task]:
			if d.size() and (d == _sound or not held):
				d.left -= delta
				if d.left <= 0.0:
					d.clear()
					_dirty = true
		if _prompt.is_empty() and _under.size():
			_prompt = _under
			_under = {}
			_dirty = true
	if _dirty:
		_dirty = false
		_compose()
	_set_visible(slip.lines.size() > 0 and not Game.ui.is_open() and Game.state not in [Game.State.LOADING, Game.State.NIGHT_END] and (Game.state != Game.State.DEAD or _speech.size() > 0))
	if card and card.visible:
		_follow(delta)


func _set_visible(on: bool) -> void:
	if on and not card.visible:
		_alpha = 0.0
		_place_now()
	card.visible = on


func _compose() -> void:
	var l := []
	if _task.size() and not _waits():
		if _task.done != "":
			l.append({text = _task.done, style = "text", color = Look.CHALK_DIM, px = 25.0})
		if _task.head != "":
			l.append({text = _task.head, style = "strong", color = Look.CHALK, px = 33.0})
		if _task.where != "":
			l.append({text = _task.where, style = "text", color = Look.CHALK_DIM, px = 27.0})
	if _prompt.size() and not _waits():
		var words := str(_prompt.text)
		if _task.size() and _task.where != "":
			words = words.trim_prefix(_task.where + ". ")     # said just above
		l.append({text = words, style = "text", color = Look.CHALK, px = 31.0, gap = 9.0})
	for s in _speech:
		match s.who:
			&"directorate": l.append({text = String(s.text).to_upper(), style = "machine", color = Look.CHALK, px = 28.0, gap = 9.0})
			&"pekka": l.append({text = s.text, style = "italic", color = Look.CHALK, px = 30.0, gap = 9.0})
			_: l.append({text = s.text, style = "text", color = Look.CHALK, px = 31.0})
	if _sound.size():
		l.append({text = _sound.text, style = "text", color = Look.CHALK_DIM, px = 27.0})
	slip.lines = l
	if l.is_empty():
		return
	slip.max_width = 900.0
	card.refresh(UNIT_M)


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
		_pitch = clampf(g[2] + _drop, -0.9, 0.6)
		_drifting = false


func _follow(delta: float) -> void:
	_alpha = move_toward(_alpha, 1.0, delta * 5.0)
	card.set_fade(_alpha)
	var g := _gaze()
	if g.is_empty():
		return
	var dy := wrapf(g[1] - _yaw, -PI, PI)
	var goal_p := clampf(g[2] + _drop, -0.9, 0.6)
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
	Events.prompt.emit("Hold the trigger to dig. Snow lies thinner under the spruces.", 600.0)
	Events.caption.emit("Surrender your biological matter for optimization.", &"directorate", 600.0)
	Events.caption.emit("It does not know that I am here.", &"pekka", 600.0)
	_sound = {text = "Heavy steps" + where(_ear().origin + _ear().basis * Vector3(-8, 0, 8)), left = 600.0}
