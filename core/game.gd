extends Node
## Autoload "Game": module registry and top-level state. Modules are deliberately untyped (duck typed) so that
## one module failing to parse never breaks another.

enum State { BOOT, MENU, LOADING, PLAYING, DEAD, NIGHT_END }

signal state_changed(state: int, previous: int)
signal paused_changed(paused: bool)

var state: int = State.BOOT
var paused := false:          # the pause menu; stops the simulation through SceneTree.paused
	set(v):
		if paused != v:
			paused = v
			get_tree().paused = v
			paused_changed.emit(v)

var main: Node3D
var world: Node       # land, forest, places, forage, navigation, cover
var atmosphere: Node  # sky, light, snow surface and tracks, snowfall, wind, render settings
var player: Node      # Pekka: rig, hands, body, digging, eating
var arms: Node        # crossbow, bolts, skillet, loose items
var machines: Node    # drones, Hunter-Killers, sensing
var camp: Node        # dugout, stash, workbench, campaign, save
var ui: Node          # menus, settings, notebook, captions
var audio: Node

var xr_active := false
var args := {}        # parsed "--key=value" user args (after --)


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--"):
			var kv := a.substr(2).split("=", true, 1)
			args[kv[0]] = kv[1] if kv.size() > 1 else "1"


func set_state(s: int) -> void:
	if s == state:
		return
	var prev := state
	state = s
	state_changed.emit(s, prev)


func playing() -> bool:
	return state == State.PLAYING


func has_arg(k: String) -> bool:
	return args.has(k)


func arg(k: String, default: String = "") -> String:
	return args.get(k, default)


## Call a method on a module only if it is there. Lets modules be developed and tested alone.
func ask(module: Node, method: StringName, params: Array = [], fallback: Variant = null) -> Variant:
	if module and module.has_method(method):
		return module.callv(method, params)
	return fallback
