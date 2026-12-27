extends Node
## Autoload "Settings". All options are declared in settings_schema.gd; the settings page is
## generated from it. Read with value(), react with watch(). Never hard-code a tunable that
## has a key.

signal changed(key: String, value: Variant)

const Schema := preload("res://core/settings_schema.gd")
const PATH := "user://settings.cfg"

var schema: Array = []         # ordered entries
var by_key := {}               # key -> entry
var _values := {}
var _save_queued := false


func _enter_tree() -> void:
	schema = Schema.build()
	for e in schema:
		by_key[e.key] = e
		_values[e.key] = e.default
	if not Game.has_arg("fresh-settings"):
		_load()
	# command line override: --set=gfx/msaa:2;audio/master:0
	for pair in Game.arg("set").split(";", false):
		var kv := pair.split(":", true, 1)
		if by_key.has(kv[0]):
			_values[kv[0]] = _coerce(by_key[kv[0]], str_to_var(kv[1]))


func value(key: String) -> Variant:
	assert(_values.has(key), "unknown setting " + key)
	return _values.get(key)


func put(key: String, v: Variant, from_preset := false) -> void:
	if not by_key.has(key):
		push_error("unknown setting " + key)
		return
	v = _coerce(by_key[key], v)
	if _values[key] == v:
		return
	_values[key] = v
	changed.emit(key, v)
	if key == "gfx/preset":
		_apply_preset(int(v))
	elif not from_preset and Schema.PRESET_KEYS.has(key):
		_values["gfx/preset"] = Schema.CUSTOM_PRESET
		changed.emit("gfx/preset", Schema.CUSTOM_PRESET)
	_queue_save()


## Calls cb(value) now and whenever the key changes. Auto-disconnects when owner node is freed.
func watch(key: String, owner_node: Node, cb: Callable) -> void:
	cb.call(value(key))
	var f := func(k: String, v: Variant) -> void:
		if k == key:
			cb.call(v)
	changed.connect(f)
	owner_node.tree_exiting.connect(func() -> void:
		if changed.is_connected(f):
			changed.disconnect(f), CONNECT_ONE_SHOT)


func reset(prefix := "") -> void:
	for e in schema:
		if prefix == "" or e.key.begins_with(prefix) or e.section == prefix:
			put(e.key, e.default, true)


func is_default(key: String) -> bool:
	return _values[key] == by_key[key].default


func _apply_preset(p: int) -> void:
	if p < 0 or p >= Schema.CUSTOM_PRESET:
		return
	for key in Schema.PRESET_KEYS:
		put(key, Schema.PRESET_KEYS[key][p], true)


func _coerce(e: Dictionary, v: Variant) -> Variant:
	match e.type:
		"bool": return bool(v)
		"enum": return clampi(int(v), 0, e.options.size() - 1)
		"int": return clampi(int(v), int(e.min), int(e.max))
		"range": return clampf(float(v), e.min, e.max)
		"color": return v if v is Color else Color(str(v))
		_: return v


func _queue_save() -> void:
	if _save_queued or not is_inside_tree():
		return
	_save_queued = true
	await get_tree().create_timer(0.5).timeout
	if not _save_queued:
		return
	_save_queued = false
	save()


func save() -> void:
	if Game.has_arg("fresh-settings"):
		return
	var cf := ConfigFile.new()
	for k in _values:
		if _values[k] != by_key[k].default:
			var parts: PackedStringArray = k.split("/")
			cf.set_value(parts[0], parts[1], _values[k])
	cf.save(PATH)


func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(PATH) != OK:
		return
	for s in cf.get_sections():
		for k in cf.get_section_keys(s):
			var key := s + "/" + k
			if by_key.has(key):
				_values[key] = _coerce(by_key[key], cf.get_value(s, k))


func _exit_tree() -> void:
	if _save_queued:
		_save_queued = false
		save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _save_queued:
		_save_queued = false
		save()
