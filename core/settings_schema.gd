extends RefCounted
## Every user-facing option. Owned by core. The settings pages are generated from this table and
## tests/check_settings.sh checks that every key is consumed by a module, so no option may be a dud.
## entry: {key, section, group, label, type, default, tip, [min,max,step,unit,pct], [options], [needs]}

const CUSTOM_PRESET := 4
const PRESET_NAMES := ["Steam Frame", "Low", "Medium", "High", "Custom"]

## key -> value for [Steam Frame, Low, Medium, High]
const PRESET_KEYS := {
	"gfx/render_scale": [0.85, 0.85, 1.0, 1.0],
	"gfx/msaa": [1, 1, 1, 2],
	"gfx/shadows": [1, 1, 2, 3],
	"gfx/forest": [0, 1, 2, 3],
	"gfx/view_distance": [160.0, 180.0, 260.0, 400.0],
	"gfx/snow_deform": [1, 1, 2, 3],
	"gfx/snowfall_density": [0.5, 0.5, 0.8, 1.0],
	"gfx/particles": [0.5, 0.5, 0.8, 1.0],
	"gfx/beams": [true, true, true, true],
	"gfx/glow": [false, false, true, true],
	"gfx/anisotropy": [1, 1, 2, 3],
}

static var _out: Array
static var _sec: String
static var _grp: String


static func _e(key: String, label: String, type: String, def: Variant, tip: String, extra := {}) -> void:
	var d := {key = key, section = _sec, group = _grp, label = label, type = type, default = def, tip = tip}
	d.merge(extra)
	_out.append(d)


static func _b(key: String, label: String, def: bool, tip: String, extra := {}) -> void:
	_e(key, label, "bool", def, tip, extra)


static func _o(key: String, label: String, def: int, options: Array, tip: String, extra := {}) -> void:
	extra = extra.duplicate(); extra.options = options
	_e(key, label, "enum", def, tip, extra)


## r = [min, max, step]
static func _r(key: String, label: String, def: float, r: Array, unit: String, tip: String, extra := {}) -> void:
	extra = extra.duplicate(); extra.merge({min = r[0], max = r[1], step = r[2], unit = unit})
	_e(key, label, "range", def, tip, extra)


static func _i(key: String, label: String, def: int, r: Array, unit: String, tip: String, extra := {}) -> void:
	extra = extra.duplicate(); extra.merge({min = r[0], max = r[1], step = r[2], unit = unit})
	_e(key, label, "int", def, tip, extra)


static func _bind(key: String, label: String, def: String, tip := "") -> void:
	_e(key, label, "binding", def, tip)


static func build() -> Array:
	_out = []
	_sec = "Game"
	_grp = "Survival"
	_o("game/difficulty", "Winter", 1, ["Mild", "Normal", "Severe", "Fimbul"], "How fast you freeze and starve, and how sharp the machines are.")
	_r("game/night_length", "Night length", 14.0, [8.0, 30.0, 1.0], "min", "Real minutes from dusk to dawn.")
	_b("game/tracks", "Machines follow tracks", true, "Hunter-Killers read your footprints. Snowfall fills them in.")
	_b("game/overdraw", "The bow can break", true, "Holding the Mättääjä past full draw may snap the ski.")
	_grp = "Field notes"
	_o("aid/prompts", "Written prompts", 1, ["Off", "First nights", "Always"], "Short instructions in the field. The body, the snow and the sky tell you the rest.")
	_b("aid/status", "Status readout", false, "Shows core temperature, energy and exposure as figures while playing.")
	_b("aid/outline", "Mark forage and salvage", false, "Faint highlight on things within reach.")
	_b("aid/aim", "Bolt path", false, "Draws where a bolt will fly.")
	_sec = "Graphics"
	_grp = "Quality"
	_o("gfx/preset", "Quality preset", 2, PRESET_NAMES, "Sets the options below at once. Changing one afterwards switches to Custom.")
	_r("gfx/render_scale", "Render scale", 1.0, [0.5, 2.0, 0.05], "x", "Resolution of the 3D image. The biggest performance lever.")
	_o("gfx/msaa", "Anti-aliasing", 1, ["Off", "MSAA 2x", "MSAA 4x", "MSAA 8x"], "Smooths edges. 4x looks best in a headset.")
	_o("gfx/anisotropy", "Anisotropic filtering", 2, ["Off", "2x", "4x", "8x", "16x"], "Keeps snow sharp at grazing angles.")
	_o("gfx/shadows", "Shadows", 2, ["Off", "Low", "Medium", "High"], "Moon and searchlight shadows.")
	_grp = "Forest"
	_o("gfx/forest", "Tree detail", 2, ["Lowest", "Low", "Medium", "High"], "How many trees near you are full models.")
	_r("gfx/view_distance", "View distance", 260.0, [120.0, 500.0, 20.0], "m", "How far the forest is drawn.")
	_grp = "Snow and light"
	_o("gfx/snow_deform", "Snow tracks", 2, ["Off", "Low", "Medium", "High"], "Detail of footprints and dug holes. Machines see tracks either way.")
	_r("gfx/snowfall_density", "Snowfall density", 0.8, [0.0, 2.0, 0.1], "x", "Number of falling flakes.")
	_r("gfx/particles", "Particles", 0.8, [0.1, 2.0, 0.1], "x", "Breath, powder, steam and smoke.")
	_b("gfx/beams", "Visible beams", true, "Searchlight and lidar beams in the air.")
	_b("gfx/glow", "Glow", true, "Bloom around lamps and optics.")
	_grp = "Image"
	_r("gfx/brightness", "Night brightness", 1.0, [0.6, 2.0, 0.05], "x", "Raise it if you cannot make out the trunks around you.")
	_grp = "Frame rate"
	_o("perf/refresh_rate", "Headset refresh rate", 0, ["Headset default", "72 Hz", "80 Hz", "90 Hz", "120 Hz", "144 Hz"], "Used if your headset supports it.")
	_b("perf/dynamic_res", "Dynamic resolution", true, "Lowers resolution for a moment instead of dropping frames.")
	_o("perf/foveation", "Foveated rendering", 0, ["Off", "Low", "Medium", "High"], "Less detail at the edge of view. Leave Off if your headset flickers.")
	_b("perf/vsync", "Vertical sync", true, "Desktop play only.")
	_o("perf/window_mode", "Window mode", 0, ["Windowed", "Borderless full screen", "Exclusive full screen"], "How the desktop window is shown.")
	_o("perf/overlay", "Performance overlay", 0, ["Off", "FPS", "Detailed"], "Frame rate, frame times and draw calls.")
	_sec = "VR"
	_grp = "Movement"
	_o("vr/turn_mode", "Turning", 0, ["Snap", "Smooth", "Off"], "Snap turning is gentler on most stomachs.")
	_o("vr/snap_angle", "Snap angle", 1, ["22.5°", "30°", "45°", "60°", "90°"], "How far each snap turns you.")
	_r("vr/smooth_turn_speed", "Smooth turn speed", 120.0, [30.0, 360.0, 10.0], "°/s", "Speed when Turning is set to Smooth.")
	_o("vr/move_direction", "Move relative to", 0, ["Head", "Movement hand"], "Which way is forward on the stick.")
	_o("vr/vignette", "Movement vignette", 1, ["Off", "Light", "Medium", "Strong"], "Narrows your view while you move.")
	_grp = "Body"
	_o("vr/posture", "Play posture", 0, ["Standing", "Seated"], "Seated raises you to standing height and puts crouching and lying down on a button.")
	_o("vr/dominant_hand", "Trigger hand", 1, ["Left", "Right"], "Holds the Mättääjä and the skillet.")
	_r("vr/height_offset", "Height adjustment", 0.0, [-0.5, 0.8, 0.01], "m", "Raises or lowers your view.")
	_b("vr/stance_button", "Stance button", true, "Go down to a crouch and to your belly with a button as well as with your body.")
	_b("vr/boundary_fade", "Fade in walls", true, "Darkens the view if your head goes inside something solid.")
	_sec = "Controls"
	_grp = "VR controllers"
	_o("ctl/move_hand", "Movement stick", 0, ["Left", "Right"], "The other stick turns.")
	_r("ctl/deadzone", "Stick dead zone", 0.18, [0.05, 0.5, 0.01], "", "Ignores small stick drift.", {pct = true})
	_o("ctl/grab_mode", "Holding things", 0, ["Hold grip", "Toggle grip"], "Toggle is easier on tired hands.")
	_bind("ctl/vr_stance", "Lower / raise stance", "by_button:turn")
	_bind("ctl/vr_run", "Run", "primary_click:move")
	_bind("ctl/vr_menu", "Menu", "menu_button:any")
	_b("ctl/haptics", "Vibration", true, "Feel the string, the snow and footsteps overhead.")
	_r("ctl/haptics_strength", "Vibration strength", 0.8, [0.0, 1.0, 0.05], "", "Overall intensity.", {pct = true, needs = "ctl/haptics"})
	_grp = "Mouse and keyboard"
	_r("ctl/mouse_sens", "Mouse sensitivity", 1.0, [0.1, 4.0, 0.05], "x", "Look speed.")
	_b("ctl/mouse_invert", "Invert mouse Y", false, "Moving the mouse up looks down.")
	_r("ctl/fov", "Field of view", 75.0, [60.0, 100.0, 1.0], "°", "Desktop only.")
	_bind("ctl/key_forward", "Move forward", "key:W")
	_bind("ctl/key_back", "Move back", "key:S")
	_bind("ctl/key_left", "Move left", "key:A")
	_bind("ctl/key_right", "Move right", "key:D")
	_bind("ctl/key_run", "Run", "key:Shift")
	_bind("ctl/key_crouch", "Crouch", "key:C")
	_bind("ctl/key_prone", "Lie down", "key:Z")
	_bind("ctl/key_fire", "Shoot / strike", "mouse:1")
	_bind("ctl/key_aim", "Aim", "mouse:2")
	_bind("ctl/key_work", "Span and load (hold)", "key:R")
	_bind("ctl/key_use", "Take / use", "key:E")
	_bind("ctl/key_dig", "Dig (hold)", "key:F")
	_bind("ctl/key_bury", "Cover yourself with snow (hold)", "key:X")
	_bind("ctl/key_eat", "Eat", "key:Q")
	_bind("ctl/key_twig", "Breathe through the twig", "key:V")
	_bind("ctl/key_warm", "Shiver to keep warm (hold)", "key:G")
	_bind("ctl/key_bow", "Mättääjä", "key:1")
	_bind("ctl/key_skillet", "Skillet", "key:2")
	_bind("ctl/key_hands", "Empty hands", "key:3")
	_bind("ctl/key_head", "Change bolt head", "key:T")
	_sec = "Sound"
	_grp = "Volume"
	_r("audio/master", "Master", 0.9, [0.0, 1.0, 0.05], "", "Everything.", {pct = true})
	_r("audio/sfx", "Effects", 1.0, [0.0, 1.0, 0.05], "", "Snow, bow, machines.", {pct = true})
	_r("audio/ambience", "Forest", 0.8, [0.0, 1.0, 0.05], "", "Wind, creaking trunks, ice.", {pct = true})
	_r("audio/voice", "Voices", 1.0, [0.0, 1.0, 0.05], "", "The Directorate, and your own breath.", {pct = true})
	_r("audio/ui", "Menus", 0.6, [0.0, 1.0, 0.05], "", "Paper and pencil.", {pct = true})
	_grp = "Sound"
	_o("audio/directorate", "Directorate speaks", 0, ["English", "Finnish"], "Language of the machines.")
	_b("audio/mute_unfocused", "Mute in background", true, "Silent when the window is not focused, unless you are in VR.")
	_sec = "Accessibility"
	_grp = "Sight and sound"
	_b("access/captions", "Captions", true, "Writes out speech.")
	_b("access/sound_captions", "Sound captions", false, "Also names important sounds and where they came from.")
	_r("access/text_scale", "Text size", 1.0, [0.8, 1.6, 0.05], "x", "Menus, notebook and captions.")
	_b("access/reduce_flashes", "Reduce flashes", false, "Softens lidar, sparks and searchlight sweeps.")
	_b("access/reduce_motion", "Reduce camera motion", false, "No head bob, trembling or shake.")
	_grp = "Play"
	_b("access/easy_span", "Light bowstring", false, "The bow spans with half the pull, and with one hand on the string.")
	_b("access/no_shake", "Warm up without shaking", false, "Shivering works by holding both grips still, instead of shaking your arms.")
	_r("ui/menu_distance", "VR menu distance", 1.6, [0.8, 4.0, 0.1], "m", "How far away the menu is.")
	return _out


static func _color(key: String, label: String, def: Color, tip: String, extra := {}) -> void:
	_e(key, label, "color", def, tip, extra)
