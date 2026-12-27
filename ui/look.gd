extends RefCounted
## The one place for type, colour and measure. Design units: 1600 x 900 for menus.
## Three hands write in this game and each has its own letter: print (menus and manual), pencil (Pekka), machine (the Directorate).

const BOARD := Color("191a19")          # the plain dark board everything lies on
const PAPER := Color("d8d3c4")
const PAPER_DARK := Color("c6c0ae")     # hovered line on paper
const RULE := Color("a5b0b1")
const INK := Color("23231f")
const GREY := Color("56534a")
const FAINT := Color("8c887b")
const RED := Color("8c281f")
const CHALK := Color("f3f0e5")          # text straight on the board or over the lake
const CHALK_DIM := Color("c4c0b3")
const RED_ON_DARK := Color("e58467")
const PENCIL := Color("3c3c3d")
const GRID := 20.0

const F_PRINT := preload("res://ui/fonts/Archivo.ttf")
const F_ITALIC := preload("res://ui/fonts/Archivo-Italic.ttf")
const F_MACHINE := preload("res://ui/fonts/IBMPlexMono-Medium.ttf")
const F_HAND := preload("res://ui/fonts/LaBelleAurore.ttf")
const GRAIN := preload("res://ui/paper/grain.png")
const PAPER_SHADER := preload("res://ui/paper/paper.gdshader")

static var text_scale := 1.0
static var _fonts := {}
static var _theme: Theme
static var _theme_scale := 0.0


static func clear_cache() -> void:
	_fonts.clear()
	_theme = null
	_theme_scale = 0.0


## style: "text|strong|head|title|italic|machine|hand"
static func font(style := "text") -> Font:
	if _fonts.has(style):
		return _fonts[style]
	var f: Font
	match style:
		"machine": f = F_MACHINE
		"hand":
			var v := FontVariation.new()
			v.base_font = F_HAND
			v.variation_embolden = 0.35
			f = v
		_:
			var v := FontVariation.new()
			v.base_font = F_ITALIC if style == "italic" else F_PRINT
			var w: int = {text = 430, strong = 620, head = 640, title = 520, italic = 430}.get(style, 430)
			v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): w, TextServerManager.get_primary_interface().name_to_tag("wdth"): 100}
			if style == "title":
				v.spacing_glyph = 9
			f = v
	_fonts[style] = f
	return f


## Font size for a design size at the current text size setting.
static func fs(px: float) -> int:
	return maxi(8, roundi(px * text_scale))


static func width(s: String, style: String, px: int) -> float:
	return font(style).get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func box(col: Color, border := Color.TRANSPARENT, w := 0, margins := Vector4.ZERO) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = col
	b.draw_center = col.a > 0.0
	b.border_color = border
	b.set_border_width_all(w)
	b.content_margin_left = margins.x
	b.content_margin_top = margins.y
	b.content_margin_right = margins.z
	b.content_margin_bottom = margins.w
	b.anti_aliasing = false
	return b


static func theme() -> Theme:
	if _theme and _theme_scale == text_scale:
		return _theme
	_theme_scale = text_scale
	var t := Theme.new()
	t.default_font = font("text")
	t.default_font_size = fs(22)
	t.set_color("font_color", "Label", INK)
	t.set_constant("line_spacing", "Label", roundi(5 * text_scale))
	for v: Array in [["Title", "title", 64, INK], ["Head", "head", 32, INK], ["Sub", "strong", 22, INK], ["Group", "strong", 18, GREY], ["Small", "text", 18, GREY],
			["Read", "text", 22, INK], ["ReadStrong", "strong", 22, INK], ["Red", "strong", 19, RED], ["Italic", "italic", 22, INK], ["Machine", "machine", 21, INK], ["MachineHead", "machine", 28, INK], ["Hand", "hand", 30, PENCIL],
			["Chalk", "text", 22, CHALK], ["ChalkSmall", "text", 18, CHALK_DIM], ["ChalkHead", "head", 32, CHALK], ["ChalkTitle", "title", 66, CHALK]]:
		t.set_type_variation(v[0], "Label")
		t.set_font("font", v[0], font(v[1]))
		t.set_font_size("font_size", v[0], fs(v[2]))
		t.set_color("font_color", v[0], v[3])
	var bar := box(Color(INK, 0.55))
	bar.content_margin_left = 3; bar.content_margin_right = 3
	var rail := box(Color(INK, 0.10))
	rail.content_margin_left = 3; rail.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", rail)
	t.set_stylebox("scroll_focus", "VScrollBar", rail)
	for s in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(s, "VScrollBar", bar)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	t.set_stylebox("focus", "ScrollContainer", StyleBoxEmpty.new())
	_theme = t
	return t


static func paper_material(size: Vector2, pitch := GRID, origin := Vector2.ZERO) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAPER_SHADER
	m.set_shader_parameter("grain", GRAIN)
	m.set_shader_parameter("paper", PAPER)
	m.set_shader_parameter("rule", RULE)
	m.set_shader_parameter("size", size)
	m.set_shader_parameter("pitch", pitch)
	m.set_shader_parameter("origin", origin)
	return m


## A sheet of paper that keeps its squares in register with its own corner.
static func sheet(pitch := GRID) -> ColorRect:
	var r := ColorRect.new()
	r.color = PAPER
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = paper_material(Vector2(100, 100), pitch)
	r.draw.connect(func() -> void: (r.material as ShaderMaterial).set_shader_parameter("size", r.size))
	return r


# ---------------------------------------------------------------- small builders

static func label(s: String, kind := "", wrap := false) -> Label:
	var l := Label.new()
	l.text = s
	if kind != "":
		l.theme_type_variation = kind
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func vbox(sep := 0, kids: Array = []) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: Control in kids:
		b.add_child(k)
	return b


static func hbox(sep := 0, kids: Array = []) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", sep)
	b.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: Control in kids:
		b.add_child(k)
	return b


static func gap(h: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func line(col := Color(INK, 0.7), w := 1.5) -> ColorRect:
	var c := ColorRect.new()
	c.color = col
	c.custom_minimum_size.y = w
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


static func fill(c: Control, h := true, v := false) -> Control:
	if h: c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if v: c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func pad(c: Control, l: float, t: float, r: float, b: float) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", int(l))
	m.add_theme_constant_override("margin_top", int(t))
	m.add_theme_constant_override("margin_right", int(r))
	m.add_theme_constant_override("margin_bottom", int(b))
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(c)
	return m


static func sound(kind: StringName) -> void:
	Events.ui_sound.emit(kind)


# ---------------------------------------------------------------- figures

## One decimal, true minus sign: −14.0
static func num(v: float, decimals := 1) -> String:
	return String.num(v, decimals).pad_decimals(decimals).replace("-", "−")


static func temp(v: float, decimals := 0) -> String:
	return num(v, decimals) + " °C"


## 20.5 -> "20:30", hours run on past midnight
static func hour(h: float) -> String:
	var m := roundi(fposmod(h, 24.0) * 60.0) % 1440
	return "%02d:%02d" % [floori(m / 60.0), m % 60]


static func duration(h: float) -> String:
	var m := roundi(h * 60.0)
	return "%d h %02d min" % [floori(m / 60.0), m % 60]
