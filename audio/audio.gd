extends Node3D
## Game.audio: every sound and voice. Listens to Events and Game.state; other modules may call play(), play_ui(),
## speak(), speaking() and line_text().
##
## Buses:  World (reverb, muffle) > SFX   Near (room, dullness) > SFX   Body > Voice   Speech (muffle) > Voice
##         Wind (muffle) > Ambience       Music > UI                    all > Master (limiter)

const Bank := preload("res://audio/bank.gd")
const Voices := preload("res://audio/voices.gd")
const Forest := preload("res://audio/forest.gd")
const Body := preload("res://audio/body.gd")
const Bow := preload("res://audio/bow.gd")
const Units := preload("res://audio/units.gd")
const Speech := preload("res://audio/speech.gd")

const VOLUME := {"audio/master": &"Master", "audio/sfx": &"SFX", "audio/ambience": &"Ambience", "audio/voice": &"Voice", "audio/ui": &"UI"}
const OPEN := 20500.0

var voices: Node3D
var forest: Node3D
var body: Node3D
var bow: Node3D
var units: Node3D
var speech: Node3D

var inside := false            # the listener is in the dugout
var sealed := 0.0
var buried := 0.0
var cold := 0.0                # 0 clear .. 1 hearing going, core below 34
var on_lake := false
var canopy := 0.4
var look := Vector3.FORWARD

var _bus := {}
var _added_buses: Array[StringName] = []
var _reverb: AudioEffectReverb
var _room: AudioEffectReverb
var _mufflers := {}            # bus -> AudioEffectLowPassFilter
var _cut := {}                 # bus -> octaves below open, eased
var _gain := {}
var _slow := 0.0
var _captions := false
var _caption_last := {}
var _space := -1.0
var _title: AudioStreamPlayer
var _title_want := -80.0
var _hit_at := -10.0           # when something last struck something
var _warned := {}


func _ready() -> void:
	_build_buses()
	voices = _part("Voices", Voices)
	voices.owner_audio = self
	voices.setup()
	forest = _part("Forest", Forest)
	body = _part("Body", Body)
	bow = _part("Bow", Bow)
	units = _part("Units", Units)
	speech = _part("Speech", Speech)
	for p: Node in [forest, body, bow, units, speech]:
		p.a = self
		p.v = voices
		p.setup()
	_title = AudioStreamPlayer.new()
	_title.process_mode = Node.PROCESS_MODE_ALWAYS
	_title.bus = &"Music"
	add_child(_title)
	for key: String in VOLUME:
		Settings.watch(key, self, func(v: float) -> void: _set_volume(VOLUME[key], v))
	Settings.watch("access/sound_captions", self, func(v: bool) -> void: _captions = v)
	Settings.watch("audio/directorate", self, func(v: int) -> void: speech.set_language(v))
	_connect_events()
	Game.state_changed.connect(_on_state)


func _exit_tree() -> void:
	for p in find_children("*", "", true, false):
		if p is AudioStreamPlayer or p is AudioStreamPlayer3D:
			p.stop()
	for bus_name: StringName in _bus:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx >= 0:
			while AudioServer.get_bus_effect_count(idx) > 0:
				AudioServer.remove_bus_effect(idx, 0)
	for i in range(_added_buses.size() - 1, -1, -1):
		var idx := AudioServer.get_bus_index(_added_buses[i])
		if idx > 0:
			AudioServer.remove_bus(idx)
	_added_buses.clear()
	_reverb = null
	_room = null
	_mufflers.clear()
	_bus.clear()


func _part(n: String, script: GDScript) -> Node3D:
	var p: Node3D = script.new()
	p.name = n
	add_child(p)
	return p


# ---------------------------------------------------------------- buses

func _build_buses() -> void:
	_bus[&"Master"] = 0
	for b: Array in [[&"SFX", &"Master"], [&"Voice", &"Master"], [&"Ambience", &"Master"], [&"UI", &"Master"], [&"World", &"SFX"], [&"Near", &"SFX"],
			[&"Through", &"SFX"], [&"Body", &"Voice"], [&"Speech", &"Voice"], [&"Wind", &"Ambience"], [&"Music", &"UI"]]:
		var i := AudioServer.get_bus_index(b[0])
		if i < 0:
			AudioServer.add_bus()
			i = AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, b[0])
			_added_buses.append(b[0])
		AudioServer.set_bus_send(i, b[1])
		_bus[b[0]] = i
		while AudioServer.get_bus_effect_count(i) > 0:
			AudioServer.remove_bus_effect(i, 0)
	while AudioServer.get_bus_effect_count(0) > 0:
		AudioServer.remove_bus_effect(0, 0)
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.8
	lim.release = 0.15
	AudioServer.add_bus_effect(0, lim)
	_reverb = AudioEffectReverb.new()
	_reverb.dry = 1.0
	_reverb.hipass = 0.1
	_reverb.spread = 1.0
	_reverb.predelay_feedback = 0.0
	AudioServer.add_bus_effect(_bus[&"World"], _reverb)
	AudioServer.add_bus_effect(_bus[&"Speech"], _reverb)
	_room = AudioEffectReverb.new()
	_room.dry = 1.0
	_room.hipass = 0.1
	_room.room_size = 0.12
	_room.damping = 0.95
	_room.wet = 0.10
	_room.predelay_msec = 20.0
	_room.predelay_feedback = 0.0
	AudioServer.add_bus_effect(_bus[&"Near"], _room)
	AudioServer.set_bus_effect_enabled(_bus[&"Near"], 0, false)
	for b: StringName in [&"World", &"Speech", &"Wind", &"Near", &"Body"]:
		var f := AudioEffectLowPassFilter.new()
		f.cutoff_hz = OPEN
		f.resonance = 0.35
		f.db = AudioEffectFilter.FILTER_12DB
		AudioServer.add_bus_effect(_bus[b], f)
		AudioServer.set_bus_effect_enabled(_bus[b], AudioServer.get_bus_effect_count(_bus[b]) - 1, false)
		_mufflers[b] = f
		_cut[b] = 0.0
		_gain[b] = 0.0


func _set_volume(bus: StringName, v: float) -> void:
	var i: int = _bus[bus]
	AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v * v, 0.00001)))      # squared: even steps to the ear
	AudioServer.set_bus_mute(i, v <= 0.0)


## Which bus a sound at pos belongs to now. place is a Bank enum.
func bus_for(place: int, pos: Vector3, dist: float) -> StringName:
	match place:
		Bank.W:
			if dist < 1.3 or inside and bool(Game.ask(Game.camp, &"inside", [pos], false)):
				return &"Near"
			return &"World"
		Bank.N: return &"Near" if dist < 6.0 else &"World"
		Bank.B: return &"Body"
		Bank.U: return &"UI"
	return &"Through"


# ---------------------------------------------------------------- public API

func play(sound: StringName, pos: Vector3, volume_db := 0.0, pitch := 1.0) -> void:
	var id := _resolve(sound)
	if id == &"machine/probe" and Game.ask(Game.camp, &"inside", [pos - Vector3(0, 1.1, 0)], false):
		id = &"machine/probe_hollow"
	if id != &"":
		voices.play(id, pos, volume_db, pitch)


func play_ui(sound: StringName) -> void:
	var id := _resolve(Bank.UI.get(sound, sound))
	if id != &"":
		voices.play_flat(id)


func play_chew(kind: StringName, pos := Vector3.INF) -> void:
	if body:
		body.chew(kind, pos)


## Directorate line from a machine (or any Node3D). Emits Events.caption when it begins. Returns the seconds until it is over;
## it may have to wait for another line first, and 0 means it will not be said because too much else is being said. See speech.gd.
func speak(line: StringName, source: Node3D) -> float:
	return speech.speak(line, source)


## Seconds left of what this machine (or without one, any machine) is saying.
func speaking(source: Node3D = null) -> float:
	return speech.speaking(source)


## What the line says, in the language of the interface.
func line_text(line: StringName) -> String:
	return speech.text(line)


func stats() -> Dictionary:
	var d: Dictionary = voices.stats.duplicate()
	d.active = voices.active()
	d.loops = forest.running() + units.running() + bow.running() + body.running()
	d.speech = speech.running()
	d.total = d.active + d.loops + d.speech + int(_title.playing)
	return d


func _resolve(sound: StringName) -> StringName:
	var id: StringName = Bank.ALIAS.get(sound, sound)
	if voices.has(id):
		return id
	if not _warned.has(sound):
		_warned[sound] = true
		push_warning("audio: no sound called '%s'" % sound)
	return &""


# ---------------------------------------------------------------- frame

func _process(delta: float) -> void:
	delta = minf(delta, 0.25)
	var cam := get_viewport().get_camera_3d()
	voices.has_ear = cam != null
	if cam:
		voices.ear = cam.global_position
		look = -cam.global_basis.z
	voices.tick(delta)
	_slow -= delta
	if _slow <= 0.0:
		_slow = 0.1
		_listen()
		body.slow(0.1)
		forest.slow(0.1)
		units.slow(0.1)
	_ease(delta)
	forest.tick(delta)
	body.tick(delta)
	bow.tick(delta)
	units.tick(delta)
	speech.tick(delta)
	if _title.playing:
		_title.volume_db = move_toward(_title.volume_db, _title_want, delta * 12.0)
		if _title.volume_db <= -60.0:
			_title.stop()


## Where the ears are and what is over them.
func _listen() -> void:
	var p := Game.player
	buried = clampf(float(Game.ask(p, &"buried", [], 0.0)), 0.0, 1.0)
	inside = bool(p.get("in_dugout")) if p and p.get("in_dugout") != null else false
	if not inside and Game.camp:
		inside = bool(Game.ask(Game.camp, &"inside", [voices.ear], false))
	sealed = clampf(float(Game.ask(Game.camp, &"sealed", [], 1.0)), 0.0, 1.0) if inside else 0.0
	var b: Variant = p.get("body") if p else null
	var core := 37.0
	if b is Object and b.get("core") != null:
		core = float(b.core)
	cold = clampf((34.0 - core) / 2.5, 0.0, 1.0) if Game.playing() else 0.0
	if Game.world:
		canopy = float(Game.ask(Game.world, &"canopy", [voices.ear], 0.4))
		on_lake = StringName(Game.ask(Game.world, &"surface_at", [voices.ear], &"snow")) == &"ice" or bool(Game.ask(Game.world, &"on_lake", [voices.ear], false))
	var dens := 0.0 if on_lake else 0.55 + 0.45 * canopy
	if absf(dens - _space) > 0.03:
		# trunks scatter, snow drinks: a forest answers at once and briefly, a lake late and from far away
		_space = dens if _space < 0.0 else lerpf(_space, dens, 0.4)
		_reverb.room_size = lerpf(0.80, 0.42, _space)
		_reverb.damping = lerpf(0.72, 0.88, _space)
		_reverb.wet = lerpf(0.10, 0.15, _space)
		_reverb.predelay_msec = lerpf(260.0, 38.0, _space)
	AudioServer.set_bus_effect_enabled(_bus[&"Near"], 0, inside)


## Octaves of treble and decibels taken by snow over the head, by logs and earth, and by a freezing brain.
func _ease(delta: float) -> void:
	var under := buried * buried * (3.0 - 2.0 * buried)
	var shut := sealed if inside else 0.0
	var k := 1.0 - exp(-delta * 6.0)
	for b: StringName in _mufflers:
		var oct := 0.0
		var db := 0.0
		match b:
			&"World":
				oct = 4.4 * under + (1.0 + 4.4 * shut if inside else 0.0)
				db = -4.0 * under - 9.0 * shut
			&"Speech":
				oct = 3.4 * under + (0.6 + 3.2 * shut if inside else 0.0)
				db = -2.0 * under - 4.0 * shut
			&"Wind":
				oct = 4.6 * under + (1.5 + 4.0 * shut if inside else 0.0)
				db = -9.0 * under - 14.0 * shut
			&"Near":
				oct = 1.0 * under
		oct += (3.2 if b != &"Body" else 1.2) * cold
		db -= (5.0 if b != &"Body" else 0.0) * cold
		_cut[b] = lerpf(_cut[b], oct, k)
		_gain[b] = lerpf(_gain[b], db, k)
		var i: int = _bus[b]
		var slot := AudioServer.get_bus_effect_count(i) - 1
		var on: bool = _cut[b] > 0.08
		if on:
			(_mufflers[b] as AudioEffectLowPassFilter).cutoff_hz = maxf(OPEN * pow(2.0, -_cut[b]), 320.0)
		if AudioServer.is_bus_effect_enabled(i, slot) != on:
			AudioServer.set_bus_effect_enabled(i, slot, on)
		AudioServer.set_bus_volume_db(i, _gain[b])


## Called by voices.gd for every positional sound that starts.
func sounded(_id: StringName, def: Array, pos: Vector3, dist: float) -> void:
	if _captions and def[7] != "" and dist > 1.5:
		name_sound(def[7], pos)


## Sound captions (access/sound_captions): what, which way, how far. Said again only after a while.
func name_sound(what: String, pos: Vector3, again := 7.0) -> void:
	if not _captions or voices.clock - float(_caption_last.get(what, -100.0)) < again:
		return
	_caption_last[what] = voices.clock
	var d: Vector3 = pos - voices.ear
	var flat := Vector2(d.x, d.z)
	var where := "above"
	if d.y <= 1.2 * flat.length():
		var turn := wrapf(Vector2(look.x, look.z).angle_to(flat), -PI, PI)      # + is to the right
		where = "ahead" if absf(turn) < 0.45 else ("behind" if absf(turn) > 2.6 else ("right" if turn > 0.0 else "left"))
		if absf(turn) > 1.9 and absf(turn) <= 2.6:
			where = "behind, " + where
	var far := ", close" if d.length() < 12.0 else ("" if d.length() < 60.0 else ", far off")
	Events.caption.emit(what + ", " + where + far, &"sound", 2.6)


# ---------------------------------------------------------------- state and music

func _on_state(s: int, _prev: int) -> void:
	if s == Game.State.LOADING or s == Game.State.MENU:
		voices.stop_all()
		units.clear()
		speech.stop()
		bow.stop()
	match s:
		Game.State.MENU: _music("title", -4.0)
		Game.State.BOOT, Game.State.LOADING, Game.State.PLAYING: _title_want = -80.0


func _music(piece: String, db: float) -> void:
	_title_want = db
	var path := "res://audio/music/%s.ogg" % piece
	if not ResourceLoader.exists(path):
		return
	var s: AudioStream = load(path)
	if _title.playing and _title.stream == s:
		return
	s.loop = piece == "title"
	_title.stream = s
	_title.volume_db = -30.0 if piece == "title" else db
	_title.play()


# ---------------------------------------------------------------- events

func _connect_events() -> void:
	var e := Events
	e.footstep.connect(_on_step)
	e.crawled.connect(func(pos: Vector3, _dir: Vector3) -> void: voices.play(&"snow/crawl", pos, -3.0, _frost(0.94, 1.08)))
	e.snow_dug.connect(_on_dug)
	e.forage_found.connect(func(_kind: StringName, pos: Vector3) -> void: voices.play(&"handle/small", pos, -2.0))
	e.stance_changed.connect(func(_s: int) -> void: voices.play(&"handle/cloth" if inside else &"snow/settle", _feet()))
	e.hand_contact.connect(_on_hand)
	e.item_grabbed.connect(func(it: Node3D, _h: int) -> void: _handle(it, 0.0))
	e.item_dropped.connect(func(it: Node3D, _h: int) -> void: _handle(it, -5.0))
	e.item_stowed.connect(_on_stowed)
	e.bolt_fired.connect(_on_fired)
	e.bolt_impact.connect(_on_impact)
	e.skillet_hit.connect(_on_skillet)
	e.noise.connect(_on_noise)
	e.hatch.connect(func(open: bool, pos: Vector3) -> void: voices.play(&"camp/hatch_open" if open else &"camp/hatch_close", pos))
	e.shutter.connect(func(open: bool, pos: Vector3) -> void: voices.play(&"camp/shutter_open" if open else &"camp/shutter_close", pos))
	e.entered_dugout.connect(func() -> void: voices.play(&"handle/cloth", _feet()))
	e.left_dugout.connect(func() -> void: voices.play(&"snow/settle", _feet()))
	e.upgrade_installed.connect(func(_id: StringName) -> void: voices.play(&"camp/install", voices.ear + look * 0.7 - Vector3(0, 0.4, 0)))
	e.objective_changed.connect(func(o: Dictionary) -> void:
		if o.get("done", false) and Game.playing():
			voices.play_flat(&"ui/write", -4.0))
	e.night_over.connect(func(_n: int, r: Dictionary) -> void: _music("dawn" if r.get("survived", false) else "lost", 0.0))
	e.ui_sound.connect(play_ui)
	body.connect_events()
	bow.connect_events()
	units.connect_events()


func temperature() -> float:
	return float(Game.ask(Game.atmosphere, &"temperature", [], -14.0))


## Colder snow is harder: everything it does sits higher. -8 gives lo, -34 gives hi.
func _frost(lo: float, hi: float) -> float:
	return lerpf(lo, hi, clampf((-8.0 - temperature()) / 26.0, 0.0, 1.0))


func _feet() -> Vector3:
	return Game.ask(Game.player, &"feet_position", [], voices.ear - Vector3(0, 1.6, 0))


func _on_step(pos: Vector3, surface: StringName, strength: float, stance: int, foot: int) -> void:
	var t := temperature()
	var id: StringName = Bank.STEP.get(surface, &"step/snow")
	var db := lerpf(-11.0, 0.5, clampf(strength, 0.0, 1.0))
	if stance != Defs.Stance.STAND:
		db -= 2.0
	var pitch := (0.98 if foot == 0 else 1.02) * lerpf(1.05, 0.97, clampf(strength, 0.0, 1.0))
	if id == &"step/snow":
		pitch *= _frost(0.93, 1.10)
		if randf() < clampf((-15.0 - t) / 9.0, 0.0, 1.0):
			id = &"step/cold"
	voices.play(id, pos, db, pitch)
	# the squeak begins near -10 and climbs as the bonds between grains get stiffer
	var dry := clampf((-9.0 - t) / 20.0, 0.0, 1.0)
	if surface in [&"snow", &"crust"] and dry > 0.0 and randf() < 0.25 + 0.75 * dry:
		voices.play(&"snow/squeak", pos, db + lerpf(-13.0, -2.0, dry), lerpf(0.72, 1.22, dry) * randf_range(0.94, 1.06))


func _on_dug(pos: Vector3, _hand: int, depth: float, amount: float) -> void:
	# amount is metres of snow taken by one stroke, about 0.02 .. 0.12
	var k := clampf(amount / 0.10, 0.15, 1.0)
	var deep := clampf(depth, 0.0, 1.0)
	voices.play(&"snow/dig", pos, lerpf(-9.0, 1.0, k), _frost(0.95, 1.1) * lerpf(1.08, 0.94, deep))
	if randf() < 0.35 + 0.6 * deep:
		voices.later(randf_range(0.18, 0.4), &"snow/crumble", pos, lerpf(-8.0, 0.0, deep))


func _on_hand(_hand: int, surface: StringName, speed: float, pos: Vector3) -> void:
	voices.play(Bank.HAND.get(surface, &"handle/cloth"), pos, clampf(linear_to_db(clampf(speed, 0.05, 3.0) / 1.5), -16.0, 2.0), 1.25 if surface in [&"rock", &"ice"] else 1.0)


func _handle(it: Node3D, db: float) -> void:
	if it == null or not is_instance_valid(it) or not it.is_inside_tree():
		return
	var kind: StringName = it.get("kind") if it.get("kind") != null else &""
	voices.play(Bank.ITEM.get(kind, &"handle/small"), it.global_position, db)


func _on_stowed(it: Node3D, slot: StringName) -> void:
	if it == null or not is_instance_valid(it) or not it.is_inside_tree():
		return
	voices.play(&"handle/cloth", it.global_position)
	if slot == &"quiver" or slot == &"back":
		_handle(it, -4.0)


func _on_fired(b: Dictionary) -> void:
	var pos: Vector3 = b.pos
	var vel: Vector3 = b.vel
	var quiet := bool(Game.ask(Game.arms, &"has_upgrade", [&"damping"], false))
	voices.play(&"bow/shot", pos, -7.0 if quiet else 0.0, (0.93 if quiet else 1.0) * clampf(0.75 + vel.length() / 184.0, 0.85, 1.15))
	voices.play(&"bolt/fly", pos + vel * 0.02, 0.0, clampf(vel.length() / 46.0, 0.7, 1.35), vel, 0.0)
	bow.stop()


func _on_impact(i: Dictionary) -> void:
	_hit_at = voices.clock
	var speed: float = (i.get("vel", Vector3(0, 0, -40)) as Vector3).length()
	var surface: StringName = i.get("surface", &"wood")
	var db := clampf(20.0 * log(maxf(speed, 2.0) / 42.0) / log(10.0), -14.0, 2.0)
	if surface in [&"armor", &"metal", &"iron", &"rock", &"ice"] and not i.get("stuck", false) and not i.get("broke", false):
		voices.play(&"bolt/glance", i.pos, db)
		if surface in [&"rock", &"ice"]:
			voices.play(Bank.BOLT[surface], i.pos, db - 5.0)
	else:
		voices.play(Bank.BOLT.get(surface, &"bolt/wood"), i.pos, db)
	if i.get("broke", false):
		voices.play(&"bolt/break", i.pos, db - 2.0)


func _on_skillet(i: Dictionary) -> void:
	_hit_at = voices.clock
	var speed := float(i.get("speed", 5.0))
	# energy goes with the square of the speed, loudness a little less; 9 m/s is a full blow
	var db := clampf(26.0 * log(maxf(speed, 0.4) / 9.0) / log(10.0), -26.0, 2.0)
	voices.play(Bank.SKILLET.get(i.get("surface", &"metal"), &"skillet/metal"), i.pos, db)


## Only what nobody reports otherwise.
func _on_noise(pos: Vector3, radius: float, source: StringName) -> void:
	if source == &"teeth":
		body.teeth(clampf(radius / 5.0, 0.1, 1.0))
	elif source == &"clang" and voices.clock - _hit_at > 0.12:
		if radius >= 38.0:
			units.site_broke(pos)
		elif radius <= 12.0:
			voices.play(&"handle/metal", pos, 2.0, randf_range(0.85, 1.1))      # working at a bolt, cabinet or cable
