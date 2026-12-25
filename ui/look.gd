extends RefCounted
## Farben, Rahmen und Schriftgrößen an einer Stelle. Gedacht für 1280 × 720, größere Fenster vergrößern alles.

const Art := preload("res://ui/art.gd")

const INK := Color("#2b1c30")
const SOFT := Color("#5a3a34")
const PAPER := Color("#f3dcae")
const PAPER_LIGHT := Color("#fff7de")
const PAPER_DARK := Color("#e3be8a")
const WOOD := Color("#4c2f38")
const WOOD_LIGHT := Color("#79493a")
const RED := Color("#8f1f30")
const GREEN := Color("#1f5646")
const FOCUS := Color("#df5840")

const TEXT: int = 16
const SMALL: int = 14
const HEAD: int = 20
const TITLE: int = 40


static func box(fill: Color, edge: Color, width: int = 2, pad: int = 8) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = edge
	b.set_border_width_all(width)
	b.set_corner_radius_all(3)
	b.set_content_margin_all(pad)
	b.anti_aliasing = false
	return b


static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = Art.font("text")
	t.default_font_size = TEXT
	t.set_color("font_color", "Label", INK)
	t.set_stylebox("panel", "PanelContainer", box(PAPER, WOOD, 3, 10))
	t.set_font("font", "Button", Art.font("bold"))
	t.set_font_size("font_size", "Button", SMALL)
	_button(t, "Button", PAPER_DARK, INK)
	t.set_stylebox("normal", "LineEdit", box(PAPER_LIGHT, WOOD, 2, 6))
	t.set_stylebox("focus", "LineEdit", focus_box())
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(SOFT, 0.7))
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("selection_color", "LineEdit", Color("#d29f5e"))
	t.set_stylebox("scroll", "VScrollBar", box(PAPER_DARK, SOFT, 1, 5))
	for part: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(part, "VScrollBar", box(WOOD_LIGHT, WOOD, 1, 5))
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 6)
	t.set_constant("h_separation", "HFlowContainer", 6)
	t.set_constant("v_separation", "HFlowContainer", 6)
	# Abarten: gesperrt (bleibt anwählbar, sonst erführe man nie, warum), Hauptsache, gewählter Reiter
	for kind: Array in [["Locked", Color("#dccfb4"), Color("#7d6a62")], ["Main", Color("#eac25a"), INK], ["Chosen", PAPER_LIGHT, INK]]:
		t.set_type_variation(kind[0], "Button")
		_button(t, kind[0], kind[1], kind[2])
	return t


static func _button(t: Theme, type: String, fill: Color, ink: Color) -> void:
	t.set_stylebox("normal", type, box(fill, WOOD, 2, 6))
	t.set_stylebox("hover", type, box(fill.lightened(0.35), WOOD, 2, 6))
	t.set_stylebox("pressed", type, box(fill.darkened(0.12), WOOD, 2, 6))
	t.set_stylebox("focus", type, focus_box())
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, type, ink)


static func focus_box() -> StyleBoxFlat:
	var b: StyleBoxFlat = box(Color.TRANSPARENT, FOCUS, 4, 5)
	b.draw_center = false
	b.set_expand_margin_all(2)
	return b


static func label(text: String, size: int = TEXT, color: Color = INK, font: String = "text") -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", Art.font(font))
	return l


static func picture(texture: Texture2D, factor: int = 1) -> TextureRect:
	var p := TextureRect.new()
	p.texture = texture
	p.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	p.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	p.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	p.custom_minimum_size = texture.get_size() * factor
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p
