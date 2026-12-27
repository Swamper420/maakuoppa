extends Node3D
## UI module (Game.ui): menus on a VR panel, the notebook, the night report, captions, fades. See docs/ARCHITECTURE.md.
##
## Extra to the contract: fade_level().
## Dev args: --ui=<page>  --ui-args=<json>  --ui-fake (made-up campaign data)  --ui-caption (captions of every kind)
## With --cam and no --ui the title menu stays away, so that other modules can take pictures.

const Look := preload("res://ui/look.gd")
const Menu := preload("res://ui/menu.gd")
const Vr := preload("res://ui/vr/vr.gd")
const Bindings := preload("res://ui/bindings.gd")
const NotebookPage := preload("res://ui/notebook/notebook_page.gd")
const Plate := preload("res://ui/manual/plate.gd")

var menu: Menu
var vp: SubViewport
var vr: Vr
var fader: Node
var captions: Node
var status: Node
var wrist: Node
var _open := false
var _closing := -1.0             # seconds waited for the button that closed the menu to be let go
var _awake := 0.0
var _faded_since_loading := false
var _menu_was := true
var _alt_was := true
var _linger_from := Vector3.ZERO
var _linger := -1.0             # seconds since the night began, while its card still fades out
const CARD_STAYS := 7.0          # long enough to read; walking off or squeezing a trigger puts it away
const CARD_FADES := 0.8


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 50
	Look.text_scale = float(Settings.value("access/text_scale"))
	vp = SubViewport.new()
	vp.name = "MenuViewport"
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.handle_input_locally = false
	vp.gui_embed_subwindows = true
	vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(vp)
	menu = Menu.new()
	menu.dirtied.connect(func() -> void: _awake = maxf(_awake, 0.25))
	menu.closed.connect(close)
	vp.add_child(menu)
	vr = Vr.new()
	vr.name = "VrMenu"
	add_child(vr)
	vr.setup(menu, vp)
	for n: Array in [["fader", "fade"], ["captions", "captions"], ["status", "status"], ["wrist", "wrist"]]:
		var node: Node = (load("res://ui/field/%s.gd" % n[1]) as GDScript).new()
		node.name = String(n[1]).capitalize()
		set(n[0], node)
		add_child(node)
	_fit()
	Settings.watch("access/text_scale", self, func(v: float) -> void:
		if not is_equal_approx(Look.text_scale, v):
			Look.text_scale = v
			menu.restyle())
	Settings.changed.connect(func(_k: String, _v: Variant) -> void: _awake = maxf(_awake, 0.25))
	Game.state_changed.connect(_on_state)
	Events.fade.connect(func(_b: float, _s: float) -> void: _faded_since_loading = true)
	if OS.is_debug_build() and Game.has_arg("ui-fake") and ResourceLoader.exists("res://ui/test/fake_camp.gd"):
		add_child.call_deferred((load("res://ui/test/fake_camp.gd") as GDScript).new())
	if Game.state == Game.State.BOOT and not Game.has_arg("cam"):
		fader.set_level(1.0)


func _exit_tree() -> void:
	Look.clear_cache()
	Plate.clear_cache()
	NotebookPage.clear_cache()


# ---------------------------------------------------------------- contract

func open_menu(page := "main", args := {}) -> void:
	if page == "main" and Game.state == Game.State.PLAYING:
		page = "pause"
	menu.open(page, args, not _open)
	_show(true)


func close() -> void:
	if not _open or _closing >= 0.0 or Game.state == Game.State.LOADING:   # the card stays until the night has begun
		return
	menu.close_overlays()
	if Game.paused:                  # the trigger that chose "Continue" must not also loose a bolt
		_closing = 0.0
		_hide()
	else:
		_show(false)


func is_open() -> bool:
	return _open


func open_notebook(page := "") -> void:
	menu.open("notebook", {page = page if page != "" else "task"}, not _open)
	Look.sound(&"page")
	_show(true)


func notebook_page(page: Variant, size: Vector2i) -> Control:
	return NotebookPage.make(str(page), size)


func night_report(result: Dictionary) -> void:
	menu.open("report", {result = result}, true)
	_show(true)


## The name of the control for "weapon", "food" or "stance", for whoever writes instructions.
func control(role: StringName) -> String:
	return Bindings.control(role)


## The card of the night is still being read: nothing else writes in the field.
func card_up() -> bool:
	return _linger >= 0.0


func fade_level() -> float:
	return fader.level


# ---------------------------------------------------------------- surfaces

func _fit() -> void:
	vp.size = Vector2i(Vector2(Vr.PX) * Vr.DENSITY)
	vp.size_2d_override = Vr.PX
	menu.size = Vector2(vp.size_2d_override)
	menu.refit()
	_awake = 0.5


func _show(on: bool) -> void:
	_open = on
	_closing = -1.0
	if on:
		_linger = -1.0
		vr.show_panel()
		_awake = 0.5
		if Game.state == Game.State.PLAYING:
			Game.paused = true
	else:
		_hide()
		Game.paused = false


func _hide() -> void:
	vr.hide_panel()
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _held() -> bool:
	for h in vr.hands:
		if h.valid and h.value > 0.35: return true
	return false


func _process(delta: float) -> void:
	if Game.xr_active:
		_poll_menu_button()
	if _linger >= 0.0 and not _open:
		_linger += delta
		if _linger > 1.2 and _linger < CARD_STAYS and _done_reading():
			_linger = CARD_STAYS
		var a := 1.0 - clampf((_linger - CARD_STAYS) / CARD_FADES, 0.0, 1.0)
		vr.fade_card(a)
		if a <= 0.0:
			_linger = -1.0
			_hide()
	if not _open:
		return
	if _closing >= 0.0:
		_closing += delta
		for i in 2: vr._read(i, vr.hands[i], delta)
		if _closing > 0.8 or not _held():
			_show(false)
		return
	_awake -= delta
	if _awake > 0.0:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _done_reading() -> bool:
	var cam := Vr.camera(self)
	if cam and cam.global_position.distance_to(_linger_from) > 0.6:
		return true
	for i in 2:
		vr._read(i, vr.hands[i], 0.0)
	return _held()


func _poll_menu_button() -> void:
	var bind := str(Settings.value("ctl/vr_menu"))
	var action := bind.get_slice(":", 0)
	var hand := Bindings.hand_of(bind.get_slice(":", 1)) if bind.contains(":") else -1
	var on := false
	var alt := false
	for i in 2:
		if hand < 0 or hand == i:
			on = on or Vr.button(i, action)
	# Where the runtime keeps the menu button for itself (PSVR2 Sense, Index) the select button, or the free upper button of the
	# movement hand, opens the menu too.
	if bind == "menu_button:any":
		on = on or Vr.button(0, "select_button") or Vr.button(1, "select_button")
		var move := int(Settings.value("ctl/move_hand"))
		var taken := false
		for k in ["ctl/vr_stance", "ctl/vr_run"]:
			var b := str(Settings.value(k))
			var h := Bindings.hand_of(b.get_slice(":", 1))
			taken = taken or (b.begins_with("by_button") and (h < 0 or h == move))
		alt = not taken and Vr.button(move, "by_button")
	if not menu.capture.is_valid() and _closing < 0.0:
		if on and not _menu_was:
			if _open and action == "by_button":
				pass  # the panel already uses B / Y for Back
			elif _open and Game.playing(): menu.back()
			elif _open: vr.recenter(false)
			elif Game.playing(): _open_from_vr()
		elif alt and not _alt_was and not _open and Game.playing():
			_open_from_vr()
	_menu_was = on
	_alt_was = alt


func _open_from_vr() -> void:
	open_menu("pause")


# ---------------------------------------------------------------- flow

func _on_state(s: int, _prev: int) -> void:
	match s:
		Game.State.MENU:
			Game.paused = false
			if Game.has_arg("cam") and not Game.has_arg("ui"):
				fader.set_level(0.0)
				return
			menu.open("main", {}, true)
			_show(true)
			Events.fade.emit(0.0, 1.5)
			_dev_args()
		Game.State.LOADING:
			Game.paused = false
			_faded_since_loading = false
			fader.to(1.0, 0.3)
			menu.open("loading", {}, true)
			_show(true)
		Game.State.PLAYING:
			menu.close_overlays()
			var card: bool = _prev == Game.State.LOADING and _open
			_show(false)
			if card:                     # control is back; the card stays long enough to be read
				_linger = 0.0
				var cam := Vr.camera(self)
				_linger_from = cam.global_position if cam else Vector3.ZERO
				vr.linger()
			if not _faded_since_loading or fader.goal > 0.5:   # nobody else lifted the dark
				await get_tree().create_timer(0.35).timeout
				if fader.goal > 0.5 and Game.playing():
					fader.to(0.0, 1.2)
			_dev_args()


var _dev_done := false
func _dev_args() -> void:
	if not OS.is_debug_build() or _dev_done or (Game.has_arg("night") and not Game.playing()):
		return
	_dev_done = true
	if Game.has_arg("ui-caption"):
		captions.demo()
	if Game.has_arg("ui"):
		await get_tree().process_frame
		var a: Variant = JSON.parse_string(Game.arg("ui-args", "{}"))
		var p := Game.arg("ui")
		if p == "report":
			var res: Dictionary = a if a is Dictionary and not a.is_empty() else (
				(load("res://ui/test/fake_camp.gd") as GDScript).result() if ResourceLoader.exists("res://ui/test/fake_camp.gd") else {}
			)
			night_report(res)
		elif p == "notebook":
			open_notebook((a as Dictionary).get("page", "") if a is Dictionary else "")
		elif p != "main":
			menu.go(p, a if a is Dictionary else {})
			_show(true)
		if Game.has_arg("ui-press"):         # names of ui_* actions, comma separated
			for act in Game.arg("ui-press").split(","):
				await get_tree().process_frame
				if act == "back": menu.back()
				else: menu.send_action("ui_" + act)
