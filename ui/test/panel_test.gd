extends SceneTree
## Drive the real curved menu through controller poses, including while the tree is paused.

var vr: Node
var ui: Node
var game: Node
var errors := 0


class Stock extends Node:
	var installed := {&"sling": false, &"heavy_string": false}
	var broken := true
	var count := 0

	func needs_repair() -> bool: return broken
	func repair_cost() -> Dictionary: return {&"wire": 1}
	func bolts() -> Dictionary: return {&"mug": count}
	func quiver_size() -> int: return 3
	func craft_bolts(head: StringName) -> Dictionary:
		return {known = head == &"mug", cost = {&"wood": 1, &"shard": 1}, n = 3}
	func has_upgrade(id: StringName) -> bool:
		return bool(installed.get(id, false))
	func upgrades() -> Array:
		return [
			{id = &"sling", name = "Sling", text = "Draw faster.", needs = &"", installed = installed[&"sling"], cost = {&"wire": 2}},
			{id = &"heavy_string", name = "Heavy string", text = "Faster bolt.", needs = &"sling", installed = installed[&"heavy_string"], cost = {&"wire": 4}},
		]


class Tall extends Node:
	var answer := true
	var asked := 0
	func calibrate_height() -> bool:
		asked += 1
		return answer


class Shop extends Node:
	var stock: Stock
	var store := {&"wire": 3, &"wood": 1, &"shard": 1}
	var entries: Array = []

	func stash() -> Dictionary: return store
	func journal() -> Array: return entries
	func can_pay(cost: Dictionary) -> bool:
		for k in cost:
			if int(store.get(k, 0)) < int(cost[k]):
				return false
		return true
	func _pay(cost: Dictionary) -> void:
		for k in cost:
			store[k] = int(store.get(k, 0)) - int(cost[k])
	func repair() -> bool:
		if not stock.broken or not can_pay(stock.repair_cost()): return false
		_pay(stock.repair_cost())
		stock.broken = false
		return true
	func craft_bolts(head: StringName) -> bool:
		var r := stock.craft_bolts(head)
		if not r.known or not can_pay(r.cost): return false
		_pay(r.cost)
		stock.count += int(r.n)
		return true
	func buy(id: StringName) -> bool:
		for u: Dictionary in stock.upgrades():
			if u.id == id and not u.installed and can_pay(u.cost):
				_pay(u.cost)
				stock.installed[id] = true
				return true
		return false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		print("FAIL ", label)
		errors += 1


func _run() -> void:
	game = root.get_node("Game")
	var settings_node := root.get_node("Settings")
	var eye := Camera3D.new()
	root.add_child(eye)
	eye.position.y = 1.65
	ui = load("res://ui/ui.gd").new()
	game.ui = ui
	root.add_child(ui)
	vr = ui.vr
	game.set_state(game.State.MENU)
	await process_frame
	await process_frame
	var settings_btn := ui.menu.page.find_child("Settings", true, false) as Control
	_check(settings_btn != null, "title settings")
	var ver_lbl := ui.menu.page.find_child("Version", true, false) as Label
	var expected_ver := "v" + str(ProjectSettings.get_setting("application/config/version", ""))
	_check(ver_lbl != null and ver_lbl.text == expected_ver, "title shows version label")
	# Release-to-click: trigger press must NOT open Settings until trigger release.
	await _aim_at(settings_btn, 0, 0.0)
	vr.simulated[0].trigger = 1.0
	await process_frame
	await process_frame
	_check(ui.menu.current() == "main", "button does not fire on trigger press")
	vr.simulated[0].trigger = 0.0
	await process_frame
	await process_frame
	_check(ui.menu.current() == "settings", "left-hand settings activates on trigger release")

	# Drag-off cancel: pressing Section_VR then moving far off before release must not switch section.
	var sec_vr := ui.menu.page.find_child("Section_VR", true, false) as Control
	var sec_before: String = ui.menu.page.section
	await _aim_at(sec_vr, 0, 0.0)
	vr.simulated[0].trigger = 1.0
	await process_frame
	await process_frame
	await _aim_px(Vector2(1400, 100), 0, 1.0)
	vr.simulated[0].trigger = 0.0
	await process_frame
	await process_frame
	_check(ui.menu.page.section == sec_before, "drag off button cancels click")

	# Row hover highlight: aiming at a settings Row lights up _lit; moving off clears it.
	var status_row: Control = ui.menu.page.rows.get("aid/status")
	_check(status_row != null, "aid/status row exists")
	await _aim_at(status_row.widget, 0, 0.0)
	_check(status_row._lit, "row lights up on VR hover")
	await _aim_px(Vector2(10, 10), 0, 0.0)
	_check(not status_row._lit, "row clears highlight when pointer leaves")

	# Choice hover highlight: sliding VR laser across left/center/right wedges calls menu.touch() even after sleep.
	var diff_row: Control = ui.menu.page.rows.get("game/difficulty")
	_check(diff_row != null, "game/difficulty choice row exists")
	var diff_w := diff_row.widget as Control
	var drect: Rect2 = diff_w.get_global_rect()
	await _aim_px(Vector2(drect.position.x + drect.size.x * 0.15, drect.get_center().y), 0, 0.0)
	_check(diff_w._zone(diff_w._hover_x) == -1, "choice left wedge active")
	ui._awake = 0.0
	await _aim_px(Vector2(drect.position.x + drect.size.x * 0.50, drect.get_center().y), 0, 0.0)
	_check(ui._awake > 0.0 and diff_w._zone(diff_w._hover_x) == 0, "choice hover touches viewport moving to center")
	ui._awake = 0.0
	await _aim_px(Vector2(drect.position.x + drect.size.x * 0.85, drect.get_center().y), 0, 0.0)
	_check(ui._awake > 0.0 and diff_w._zone(diff_w._hover_x) == 1, "choice hover touches viewport moving to right wedge")

	# Scale slider drag: dragging game/night_length updates smoothly while held.
	var nl_row: Control = ui.menu.page.rows.get("game/night_length")
	_check(nl_row != null, "night_length row exists")
	var nl_before: float = float(settings_node.value("game/night_length"))
	var nl_widget := nl_row.widget as Control
	var rect: Rect2 = nl_widget.get_global_rect()
	var left_px := Vector2(rect.position.x + 20.0, rect.get_center().y)
	var right_px := Vector2(rect.position.x + rect.size.x * 0.65, rect.get_center().y)
	await _aim_px(left_px, 1, 0.0)
	vr.simulated[1].trigger = 1.0
	await process_frame
	await process_frame
	var mid_val: float = float(nl_row.widget.value)
	await _aim_px(right_px, 1, 1.0)
	var drag_val: float = float(nl_row.widget.value)
	_check(drag_val > mid_val, "scale slider drags smoothly while held")
	vr.simulated[1].trigger = 0.0
	await process_frame
	await process_frame
	_check(is_equal_approx(float(settings_node.value("game/night_length")), drag_val), "scale slider commits dragged value")
	settings_node.put("game/night_length", nl_before)

	# Loading screen hides VR lasers and dots.
	game.set_state(game.State.LOADING)
	await process_frame
	await process_frame
	await _aim_px(Vector2(800, 450), 1, 0.0)
	_check(not vr.hands[0].laser.visible and not vr.hands[1].laser.visible, "lasers hidden on LOADING")
	_check(not vr.hands[0].dot.visible and not vr.hands[1].dot.visible, "dots hidden on LOADING")

	# Pause & resume while paused.
	game.set_state(game.State.PLAYING)
	ui.open_menu("pause")
	_check(paused, "pause")
	await process_frame
	await process_frame
	await _press(ui.menu.page.find_child("Fieldmanual", true, false), 1)
	_check(ui.menu.current() == "manual", "right-hand manual while paused")
	_check(ui.menu.page._at == 0 and ui.menu.page._number.text == "1 / 8" and ui.menu.page._title.text == "Controls", "manual opens on Controls at 1 / 8")
	ui.menu.back()
	await process_frame
	await process_frame
	await _press(ui.menu.page.find_child("Continue", true, false), 0)
	await process_frame
	_check(not paused and not ui.is_open(), "resume after trigger release")

	# Workbench: notes, human prerequisite/part names, and clean Finished status.
	var stock := Stock.new()
	var shop := Shop.new()
	shop.stock = stock
	root.add_child(stock)
	root.add_child(shop)
	game.camp = shop
	game.arms = stock
	ui.open_menu("bench")
	await process_frame
	await process_frame
	_check(ui.menu.current() == "bench", "bench open")
	var bench: Node = ui.menu.page
	_check(bench._list.get_child(0).note == "Ready", "bench repair note Ready")
	_check(bench._list.get_child(1).text == "Mug shard bolts" and bench._list.get_child(1).note == "Ready", "bench mug shard bolts label and note")
	_check("Mug shard" in bench._quiver.text and "Carbon" in bench._quiver.text and "Cell" in bench._quiver.text, "bench quiver uses Defs.HEADS labels")
	_check(bench._store.text.begins_with("Store:") and "Spool of copper wire 3" in bench._store.text and "Seasoned pine stake 1" in bench._store.text and "Coffee-mug shards 1" in bench._store.text, "bench store summary lists human salvage counts")
	_check(bench._list.get_child(2).note == "Locked", "bench carbon bolts note Locked")
	_check(bench._list.get_child(4).note == "Ready", "bench sling note Ready")
	_check(bench._list.get_child(5).note == "Locked", "bench heavy string note Locked")
	await _press(bench._list.get_child(1), 0)
	var details_text := _collect_labels(bench._details)
	_check("Coffee-mug shards" in details_text and "Seasoned pine stake" in details_text, "bench displays human salvage names")
	await _press(bench._list.get_child(5), 0)
	details_text = _collect_labels(bench._details)
	_check("Fit Sling first." in details_text, "bench maps prerequisite to human name")
	await _press(bench._list.get_child(0), 0)
	await _press(bench._action, 0)
	_check(not stock.broken and bench._action.disabled, "repair")
	details_text = _collect_labels(bench._details)
	_check("Finished." in details_text and not ("needs no repair" in details_text), "bench Finished does not stack under red reason")
	await _press(bench._list.get_child(1), 0)
	await _press(bench._action, 1)
	_check(stock.count == 3 and bench._action.disabled and bench._list.get_child(1).note == "Full", "fill quiver")
	await _press(bench._list.get_child(4), 1)
	await _press(bench._action, 0)
	_check(stock.installed[&"sling"] and bench._action.disabled and bench._list.get_child(4).note == "Fitted", "install sling updates note to Fitted")
	_check(bench._list.get_child(5).note == "Need parts", "dependent upgrade unlocks from Locked to Need parts")
	ui.menu.back()
	await process_frame
	await process_frame
	_check(not paused and not ui.is_open(), "leave bench")

	# Notebook journal spread: empty journal and single-page journal leave right sheet blank.
	shop.entries = []
	ui.open_notebook("journal")
	await process_frame
	await process_frame
	var nb: Node = ui.menu.page
	_check(nb._shown.size() == 2 and not nb._shown[0].blank and nb._shown[1].blank, "empty journal draws left only and leaves right blank")
	_check(nb._earlier.disabled and nb._later.disabled, "empty journal disables earlier and later")
	shop.entries = [{night = 1, name = "Puolukka", text = "Cold and still. Came back before dawn."}]
	nb.show_page("journal")
	await process_frame
	await process_frame
	_check(not nb._shown[0].blank and nb._shown[0].drawn_entries == 1 and nb._shown[1].blank and nb._shown[1].drawn_entries == 0, "single-page journal draws on left sheet and leaves right blank")
	_check(nb._earlier.disabled and nb._later.disabled, "single-page journal disables earlier and later")
	ui.menu.back()
	await process_frame
	await process_frame
	# Emitting night_over after NotebookPage is freed must not fail.
	root.get_node("Events").night_over.emit(1, {})
	await process_frame

	await _height(settings_node)

	# Credits italic stripping and clean public credits.
	var credits_script: GDScript = load("res://ui/pages/credits.gd")
	_check(credits_script.clean_line("Baked from Poly Haven *fir_tree_01* (twigs, bark)") == "Baked from Poly Haven fir_tree_01 (twigs, bark)", "credits strips single-asterisk italics")
	ui.open_menu("credits")
	await process_frame
	await process_frame
	var credits_text := _collect_labels(ui.menu.page)
	_check("Poly Haven" in credits_text and "ambientCG" in credits_text and "Godot XR Tools" in credits_text and "BigSoundBank" in credits_text and "eSpeak NG" in credits_text and "fir_tree_01" in credits_text, "credits keeps external attributions")
	_check(not ("tools/" in credits_text) and not ("gen/*.res" in credits_text) and not ("biathlon-vr" in credits_text) and not ("*fir_tree_01*" in credits_text), "credits omits internal dev-script references and raw italics")
	ui.close()
	await process_frame
	await process_frame

	# Captions clear on NIGHT_END and DEAD.
	var events := root.get_node("Events")
	events.prompt.emit("Test prompt", 10.0)
	await process_frame
	_check(ui.captions.card.visible, "caption visible while playing")
	game.set_state(game.State.NIGHT_END)
	await process_frame
	_check(not ui.captions.card.visible, "caption hidden on NIGHT_END")
	game.set_state(game.State.PLAYING)
	events.prompt.emit("Test prompt 2", 10.0)
	await process_frame
	game.set_state(game.State.DEAD)
	await process_frame
	_check(not ui.captions.card.visible, "caption hidden on DEAD")

	# The task card, what a short remark does to a longer prompt, and the wrist.
	game.set_state(game.State.PLAYING)
	await process_frame
	var cap: Node = ui.captions
	var said := func() -> String: return "\n".join(cap.slip.lines.map(func(l: Dictionary) -> String: return str(l.text)))
	events.objective_changed.emit({id = &"eat", label = "Eat", text = "Dig berries. Eat two handfuls.", where = "Berries, 3 steps ahead", state = "0 of 110 kcal", done = false})
	await process_frame
	_check("Dig berries" in said.call() and "3 steps ahead" in said.call(), "a new task writes what and where")
	events.objective_changed.emit({id = &"eat", label = "Eat", text = "Dig berries. Eat two handfuls.", state = "55 of 110 kcal", done = false})
	await process_frame
	_check("Eat: 55 of 110 kcal" in said.call(), "progress is written")
	events.objective_changed.emit({id = &"eat", label = "Eat", done = true})
	events.objective_changed.emit({id = &"home", label = "Get home", text = "Walk home.", where = "The dugout, 34 m south-east", state = "", done = false})
	await process_frame
	_check("Done: Eat" in said.call() and "Walk home." in said.call(), "what is done stands over what is next")
	events.prompt.emit("Point an empty hand at the snow and hold the trigger.", 12.0)
	events.prompt.emit("Mittens off.", 0.2)
	await process_frame
	_check("Mittens off." in said.call(), "a short remark is shown")
	await create_timer(0.5).timeout
	_check("hold the trigger" in said.call(), "the longer prompt comes back after it")
	ui.wrist._open = true
	ui.wrist.set_process(false)
	await process_frame
	await process_frame
	_check(cap.slip.lines.is_empty() and not cap.card.visible, "task and prompt wait while the wrist is read")
	ui.wrist._open = false
	ui.wrist.set_process(true)
	await process_frame
	await process_frame
	_check("hold the trigger" in said.call(), "and come back after")
	var wrist_text := "\n".join(ui.wrist.rows({label = "Get home", state = "1 of 2", where = "The dugout, 34 m east", how = "The dugout, 34 m east. Point at the hatch."}).map(func(l: Dictionary) -> String: return str(l.text)))
	_check("Get home: 1 of 2" in wrist_text and wrist_text.count("34 m east") == 1 and "Point at the hatch." in wrist_text, "the wrist says task, progress, place once, and how")
	settings_node.put("aid/prompts", 0)
	events.prompt.emit("", 0.0)
	cap._task = {}
	events.objective_changed.emit({id = &"x", label = "X", text = "Not wanted.", done = false})
	await process_frame
	_check(not "Not wanted." in said.call(), "prompts off: no task card")
	settings_node.put("aid/prompts", 1)

	# access/text_scale = 1.6 resizes menus and wrist status cleanly.
	game.set_state(game.State.PLAYING)
	settings_node.put("aid/status", true)
	await process_frame
	await process_frame
	var w_small: float = (ui.status.card.quad.mesh as QuadMesh).size.x
	settings_node.put("access/text_scale", 1.6)
	await process_frame
	await process_frame
	var w_big: float = (ui.status.card.quad.mesh as QuadMesh).size.x
	_check(w_small > 0.0 and w_big > w_small * 1.3, "wrist status resizes live with text_scale 1.6")
	game.set_state(game.State.MENU)
	await process_frame
	await process_frame
	var quit_btn := ui.menu.page.find_child("Quit", true, false) as Control
	_check(quit_btn != null and Rect2(0, 0, 1600, 900).encloses(quit_btn.get_global_rect()), "title fits canvas at text_scale 1.6")

	# Field manual & pause scaling at 0.8 and 1.6.
	var sheet_rect := Rect2(74, 50, 1452, 760)
	settings_node.put("access/text_scale", 0.8)
	ui.open_menu("manual")
	await process_frame
	await process_frame
	for fig_idx in [1, 3, 5]: # Cold, Hiding, Hunter-Killer
		ui.menu.page._open(fig_idx)
		await process_frame
		await process_frame
		var body_box: Control = ui.menu.page._body
		var fig_ctrl: Control = body_box.get_child(body_box.get_child_count() - 1)
		_check(sheet_rect.encloses(fig_ctrl.get_global_rect()), "manual figure %d fits sheet at text_scale 0.8" % fig_idx)
	settings_node.put("access/text_scale", 1.6)
	await process_frame
	await process_frame
	for idx_btn in ui.menu.page._index:
		_check(sheet_rect.encloses((idx_btn as Control).get_global_rect()), "manual index fits sheet at text_scale 1.6")
	game.set_state(game.State.PLAYING)
	ui.open_menu("pause")
	await process_frame
	await process_frame
	var pause_main := ui.menu.page.find_child("Mainmenu", true, false) as Control
	_check(pause_main != null and Rect2(254, 144, 460, 572).encloses(pause_main.get_global_rect()), "pause column fits sheet at text_scale 1.6")
	settings_node.put("access/text_scale", 1.0)
	settings_node.put("aid/status", false)

	vr.simulated.clear()
	# Static caches clear cleanly on UI exit.
	var look_script: GDScript = load("res://ui/look.gd")
	var plate_script: GDScript = load("res://ui/manual/plate.gd")
	var nb_script: GDScript = load("res://ui/notebook/notebook_page.gd")
	_check(look_script._fonts.size() > 0, "look font cache populated before exit")
	root.remove_child(ui)
	ui.free()
	_check(look_script._fonts.is_empty() and look_script._theme == null and plate_script._plates.is_empty() and nb_script._map_tex == null, "UI static caches cleared on exit")
	quit(1 if errors else 0)


func _collect_labels(n: Node) -> String:
	var out := ""
	for c in n.find_children("*", "Label", true, false):
		out += (c as Label).text + "\n"
	return out


func _aim_px(px: Vector2, hand: int, trig: float) -> void:
	var uv := px / Vector2(vr.PX)
	var a: float = (uv.x - 0.5) * vr.width / vr.radius
	var point: Vector3 = vr.panel.global_transform * Vector3(sin(a) * vr.radius, (0.5 - uv.y) * vr.height, vr.radius * (1.0 - cos(a)))
	var origin := Vector3(-0.2 if hand == 0 else 0.2, 1.3, -0.3)
	var pose := Transform3D(Basis.looking_at(point - origin), origin)
	vr.simulated[hand] = {pose = pose, trigger = trig}
	var hit: Dictionary = vr.ray_uv(pose)
	_check(hit.size() > 0 and hit.uv.distance_to(uv) < 0.002, "ray hits panel")
	await process_frame
	await process_frame


func _aim_at(c: Control, hand: int, trig: float) -> void:
	if not c:
		_check(false, "control missing")
		return
	await _aim_px(c.get_global_rect().get_center(), hand, trig)


func _press(c: Control, hand: int) -> void:
	if not c:
		_check(false, "button missing")
		return
	await _aim_at(c, hand, 0.0)
	vr.simulated[hand].trigger = 1.0
	await process_frame
	await process_frame
	vr.simulated[hand].trigger = 0.0
	await process_frame
	await process_frame


## His real height: shown, stepped, dragged, confirmed; and the key it replaced.
func _height(st: Node) -> void:
	const KEY := "vr/player_height"
	st.reset("vr/")
	var before: Variant = game.player
	var tall := Tall.new()
	game.player = tall
	ui.open_menu("settings", {section = "VR"})
	await process_frame
	await process_frame
	var page: Control = ui.menu.page
	var row: Control = page.rows[KEY]
	page._reader.ensure_control_visible(page.stand)
	await process_frame
	await process_frame
	var text := func() -> String: return row.text_of(row.entry, st.value(KEY))
	_check(text.call() == "From headset", "no height reads From headset")
	_check(page.stand.disabled, "standing button waits for a height")
	var r: Rect2 = row.widget.get_global_rect()
	var span: Vector2 = row.widget._span()
	var minus := r.position + Vector2(20, r.size.y * 0.5)
	var plus := r.position + Vector2(span.y + 36, r.size.y * 0.5)
	_check(row.widget._side(20.0) == -1 and row.widget._side(span.y + 36.0) == 1, "step buttons at the ends of the scale")
	await _click_px(plus)
	_check(st.value(KEY) == 175.0 and text.call() == "175 cm", "the first step starts at 175 cm")
	await _click_px(plus)
	_check(st.value(KEY) == 176.0, "one press, one centimetre")
	await _click_px(minus)
	await _click_px(minus)
	_check(st.value(KEY) == 174.0, "and down")
	# Held, it goes on.
	await _aim_px(plus, 1, 1.0)
	await create_timer(0.9).timeout
	await _aim_px(plus, 1, 0.0)
	var held: float = st.value(KEY)
	_check(held > 176.0 and held < 186.0, "a held button repeats")
	await create_timer(0.3).timeout
	_check(st.value(KEY) == held, "and stops when let go")
	# From nothing, a press on the scale does not jump to where the ray fell.
	st.put(KEY, 139.0)
	await _click_px(r.position + Vector2(span.x + 30, r.size.y * 0.5))
	_check(st.value(KEY) == 175.0, "a press on an empty scale starts at 175 cm")
	_check(not page.stand.disabled, "standing button wakes")
	await _press(page.stand, 1)
	_check(tall.asked == 1 and "Height set" in page.stand_said.text, "standing: height set")
	tall.answer = false
	await _press(page.stand, 1)
	_check(tall.asked == 2 and "Stand straight and press again" in page.stand_said.text, "not standing: says so")
	st.put("vr/posture", 1)
	_check(page.stand.disabled, "seated: no standing button")
	st.put("vr/posture", 0)
	# When the view goes up with the setting, the panel goes with it.
	var y: float = vr.panel.global_position.y
	var was := XRServer.world_origin
	XRServer.world_origin = was.translated(Vector3.UP * 0.05)
	await process_frame
	await process_frame
	_check(absf(vr.panel.global_position.y - y - 0.05) < 0.001, "the panel rises with the view")
	XRServer.world_origin = was
	await process_frame
	await process_frame
	# A file from before: the old key is passed over, the rest is read.
	_check(not st.by_key.has("vr/height_offset"), "the old height key is gone")
	var home := OS.get_environment("XDG_DATA_HOME")
	var real := OS.get_user_data_dir()
	OS.set_environment("XDG_DATA_HOME", OS.get_cache_dir().path_join("maakuoppa-test"))
	var dir := OS.get_user_data_dir()
	if dir != real:                    # never the player's own file
		DirAccess.make_dir_recursive_absolute(dir)
		var cf := ConfigFile.new()
		cf.set_value("vr", "height_offset", 0.3)
		cf.set_value("vr", "player_height", 181.0)
		cf.save("user://settings.cfg")
		var old: Node = (st.get_script() as GDScript).new()
		old.schema = st.schema
		old.by_key = st.by_key
		old._load()
		_check(old._values.get("vr/player_height") == 181.0 and not old._values.has("vr/height_offset"), "an old settings file loads without the old key")
		old.free()
		DirAccess.remove_absolute(dir.path_join("settings.cfg"))
	else:
		_check(false, "test could not move the user folder")
	if home != "": OS.set_environment("XDG_DATA_HOME", home)
	else: OS.unset_environment("XDG_DATA_HOME")
	st.reset("vr/")
	game.player = before
	tall.free()
	ui.close()
	await process_frame
	await process_frame


func _click_px(px: Vector2) -> void:
	await _aim_px(px, 1, 0.0)
	await _aim_px(px, 1, 1.0)
	await _aim_px(px, 1, 0.0)
