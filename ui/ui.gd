extends Node3D
## UI module (Game.ui): menus on the screen and on a VR panel, the notebook, the night report, captions, fades. See docs/ARCHITECTURE.md.
##
## Extra to the contract: fade_level().
## Dev args: --ui=<page>  --ui-args=<json>  --ui-fake (made-up campaign data)  --ui-caption (captions of every kind)
## With --cam and no --ui the title menu stays away, so that other modules can take pictures.

const Look := preload("res://ui/look.gd")
const Menu := preload("res://ui/menu.gd")
const Vr := preload("res://ui/vr/vr.gd")
const Bindings := preload("res://ui/bindings.gd")
const NotebookPage := preload("res://ui/notebook/notebook_page.gd")
const DESIGN := Vector2(1600, 900)

var menu: Menu
var vp: SubViewport
var vr: Vr
var layer: CanvasLayer
var screen: TextureRect
var fader: Node
var captions: Node
var status: Node
var pointer: Node
var _open := false
var _closing := -1.0             # seconds waited for the button that closed the menu to be let go
var _awake := 0.0
var _faded_since_loading := false
var _menu_was := true
var _alt_was := true
var _linger := -1.0             # seconds since the night began, while its card still fades out
const CARD_STAYS := 1.6
const CARD_FADES := 1.2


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
	menu.vr = Game.xr_active
	menu.device = "vr" if Game.xr_active else "keys"
	menu.dirtied.connect(func() -> void: _awake = maxf(_awake, 0.25))
	menu.closed.connect(close)
	vp.add_child(menu)
	layer = CanvasLayer.new()
	layer.layer = 60
	layer.visible = false
	add_child(layer)
	screen = TextureRect.new()
	screen.texture = vp.get_texture()
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.stretch_mode = TextureRect.STRETCH_SCALE
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pm := CanvasItemMaterial.new()
	pm.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	screen.material = pm
	layer.add_child(screen)
	if Game.xr_active:
		vr = Vr.new()
		vr.name = "VrMenu"
		add_child(vr)
		vr.setup(menu, vp)
	for n: Array in [["fader", "fade"], ["captions", "captions"], ["status", "status"], ["pointer", "pointer"]]:
		var node: Node = (load("res://ui/field/%s.gd" % n[1]) as GDScript).new()
		node.name = String(n[1]).capitalize()
		set(n[0], node)
		add_child(node)
	get_tree().root.size_changed.connect(_fit)
	_fit()
	Settings.watch("access/text_scale", self, func(v: float) -> void:
		if not is_equal_approx(Look.text_scale, v):
			Look.text_scale = v
			menu.restyle())
	Settings.changed.connect(func(_k: String, _v: Variant) -> void: _awake = maxf(_awake, 0.25))
	Game.state_changed.connect(_on_state)
	Events.fade.connect(func(_b: float, _s: float) -> void: _faded_since_loading = true)
	if Game.has_arg("ui-fake"):
		add_child.call_deferred((load("res://ui/test/fake_camp.gd") as GDScript).new())
	if Game.state == Game.State.BOOT and not Game.has_arg("cam"):
		fader.set_level(1.0)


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


func fade_level() -> float:
	return fader.level


# ---------------------------------------------------------------- surfaces

func _fit() -> void:
	if Game.xr_active:
		vp.size = Vector2i(Vector2(Vr.PX) * Vr.DENSITY)
		vp.size_2d_override = Vr.PX
	else:
		var w := Vector2(get_tree().root.size).max(Vector2(64, 64))
		var s := maxf(0.2, minf(w.x / DESIGN.x, w.y / DESIGN.y))
		vp.size = Vector2i(w)
		vp.size_2d_override = Vector2i((w / s).round())
	menu.size = Vector2(vp.size_2d_override)
	menu.refit()
	_awake = 0.5


func _show(on: bool) -> void:
	_open = on
	_closing = -1.0
	if on:
		_linger = -1.0
		screen.modulate = Color.WHITE
		layer.visible = not Game.xr_active
		if vr: vr.show_panel()
		_awake = 0.5
		if Game.state == Game.State.PLAYING:
			Game.paused = true
	else:
		_hide()
		Game.paused = false
	_update_mouse()


func _hide() -> void:
	layer.visible = false
	if vr: vr.hide_panel()
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Player has a captured mouse only while playing with nothing open.
func _update_mouse() -> void:
	if Game.xr_active:
		return
	var want := Input.MOUSE_MODE_CAPTURED if Game.playing() and not _open else Input.MOUSE_MODE_VISIBLE
	if Input.mouse_mode != want:
		Input.mouse_mode = want


func _held() -> bool:
	for b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if Input.is_mouse_button_pressed(b): return true
	if vr:
		for h in vr.hands:
			if h.valid and h.value > 0.35: return true
	return Input.is_joy_button_pressed(0, JOY_BUTTON_A) or Input.is_joy_button_pressed(0, JOY_BUTTON_B)


func _process(delta: float) -> void:
	if Game.xr_active:
		_poll_menu_button()
	if _linger >= 0.0 and not _open:
		_linger += delta
		var a := 1.0 - clampf((_linger - CARD_STAYS) / CARD_FADES, 0.0, 1.0)
		screen.modulate = Color(a, a, a, a)          # premultiplied
		if vr: vr.fade_card(a)
		if a <= 0.0:
			_linger = -1.0
			_hide()
	if not _open:
		return
	if _closing >= 0.0:
		_closing += delta
		if vr:
			for i in 2: vr._read(i, vr.hands[i], delta)
		if _closing > 0.8 or not _held():
			_show(false)
		return
	_awake -= delta
	if _awake > 0.0:
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func _to_menu(e: InputEvent) -> InputEvent:
	if not e is InputEventMouse:
		return e
	var s := Vector2(vp.size_2d_override) / Vector2(get_tree().root.size)
	var c: InputEventMouse = e.duplicate()
	c.position = e.position * s
	c.global_position = c.position
	if c is InputEventMouseMotion:
		c.relative = e.relative * s
	return c


func _input(e: InputEvent) -> void:
	if _open:
		if _closing < 0.0 and not (e is InputEventMouse and Game.xr_active):
			var had := vp.gui_get_hovered_control()
			var m := _to_menu(e)
			if not menu.intercept(m):
				vp.push_input(m, true)
			if not e is InputEventMouseMotion or e.button_mask or vp.gui_get_hovered_control() != had:
				_awake = maxf(_awake, 0.25)
		get_viewport().set_input_as_handled()
	elif Game.playing():
		if (e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE) or (e is InputEventJoypadButton and e.pressed and e.button_index == JOY_BUTTON_START):
			menu.set_device("pad" if e is InputEventJoypadButton else "keys")
			open_menu("pause")
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and Game.args.is_empty() and not Game.xr_active and Game.playing() and not _open:
		open_menu("pause")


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
			if _open and Game.playing(): close()
			elif _open: vr.recenter(false)
			elif Game.playing(): _open_from_vr()
		elif alt and not _alt_was and not _open and Game.playing():
			_open_from_vr()
	_menu_was = on
	_alt_was = alt


func _open_from_vr() -> void:
	menu.set_device("vr")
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
				layer.visible = not Game.xr_active
				if vr: vr.linger()
			if not _faded_since_loading or fader.goal > 0.5:   # nobody else lifted the dark
				await get_tree().create_timer(0.35).timeout
				if fader.goal > 0.5 and Game.playing():
					fader.to(0.0, 1.2)
			_dev_args()
	_update_mouse()


var _dev_done := false
func _dev_args() -> void:
	if _dev_done or (Game.has_arg("night") and not Game.playing()):
		return
	_dev_done = true
	if Game.has_arg("ui-caption"):
		captions.demo()
	if Game.has_arg("ui"):
		await get_tree().process_frame
		var a: Variant = JSON.parse_string(Game.arg("ui-args", "{}"))
		var p := Game.arg("ui")
		if p == "report":
			night_report(a if a is Dictionary and not a.is_empty() else (load("res://ui/test/fake_camp.gd") as GDScript).result())
		elif p == "notebook":
			open_notebook((a as Dictionary).get("page", ""))
		elif p != "main":
			menu.go(p, a if a is Dictionary else {})
			_show(true)
		if Game.has_arg("ui-press"):         # names of ui_* actions, comma separated
			for act in Game.arg("ui-press").split(","):
				await get_tree().process_frame
				if act == "back": menu.back()
				else: menu.send_action("ui_" + act)
