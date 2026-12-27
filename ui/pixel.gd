extends RefCounted
## Der Pixelstil für die Blätter: dieselben Rahmen und dieselbe Schrift wie auf dem Hof.
## Alle Maße sind Punkte im Raster der Bilder. Das Blatt wird als Ganzes vergrößert.

const Art := preload("res://ui/art.gd")
const Pen := preload("res://ui/pen.gd")

## Größe, in der die Schriften gesetzt werden: die kleine hat halbe Punkte.
const SMALL: int = 8
const TITLE: int = 13

static var _fonts: Dictionary = {}
static var _theme: Theme


## Macht aus dem Schriftbild eine Schriftart, die Godot setzen und umbrechen kann.
static func font(name: String) -> FontFile:
	if _fonts.has(name):
		return _fonts[name]
	var e: Dictionary = Art.entry(name)
	var high: int = e["size"][1]
	var ascent: int = 10 if name == Pen.LARGE else 13
	var out := FontFile.new()
	out.antialiasing = TextServer.FONT_ANTIALIASING_NONE
	out.hinting = TextServer.HINTING_NONE
	out.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
	out.fixed_size = high
	out.fixed_size_scale_mode = TextServer.FIXED_SIZE_SCALE_ENABLED
	var size := Vector2i(high, 0)
	out.set_cache_ascent(0, high, ascent)
	out.set_cache_descent(0, high, high - ascent)
	# Im Schriftbild stehen die Zeichen ohne Luft. Beim Vergrößern griffe die Grafikkarte am Rand ins Nachbarzeichen
	# und zöge dünne Striche, deshalb bekommt jedes rundum einen leeren Punkt.
	var strip: Image = Art.frame(name).get_image()
	var apart := Image.create_empty(strip.get_width() + 2 * (e["widths"] as Array).size(), high + 2, false, strip.get_format())
	var from: int = 0
	var x: int = 1
	for i: int in (e["widths"] as Array).size():
		var wide: int = e["widths"][i]
		var code: int = String(e["glyphs"])[i].unicode_at(0)
		out.set_glyph_advance(0, high, code, Vector2(wide + int(e["gap"]), 0))
		out.set_glyph_offset(0, size, code, Vector2(0, -ascent))
		out.set_glyph_size(0, size, code, Vector2(wide, high))
		apart.blit_rect(strip, Rect2i(from, 0, wide, high), Vector2i(x, 1))
		out.set_glyph_uv_rect(0, size, code, Rect2(x, 1, wide, high))
		out.set_glyph_texture_idx(0, size, code, 0)
		from += wide
		x += wide + 2
	out.set_texture_image(0, size, 0, apart)
	_fonts[name] = out
	return out


static func patch(name: String, pad_x: float, pad_y: float) -> StyleBoxTexture:
	var e: Dictionary = Art.entry(name)
	var box := StyleBoxTexture.new()
	box.texture = Art.frame(name)
	box.set_texture_margin_all(e["border"])
	box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	box.content_margin_left = pad_x
	box.content_margin_right = pad_x
	box.content_margin_top = pad_y
	box.content_margin_bottom = pad_y
	return box


static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font = font(Pen.SMALL)
	t.default_font_size = SMALL
	t.set_color("font_color", "Label", Pen.LINEN)
	t.set_constant("line_spacing", "Label", 0)
	t.set_stylebox("panel", "PanelContainer", patch("ui_brett_ruhig", 6, 5))
	t.set_stylebox("panel", "Card", patch("ui_leinen", 5, 3))
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Head", patch("ui_brett", 8, 2))
	t.set_type_variation("Head", "PanelContainer")
	t.set_font("font", "Button", font(Pen.SMALL))
	t.set_font_size("font_size", "Button", SMALL)
	t.set_constant("h_separation", "Button", 3)
	_button(t, "Button", "ui_knopf", Pen.WHITE, Pen.INK)
	for kind: Array in [["Locked", "ui_knopf_aus", Pen.SAND, Pen.INK], ["Main", "ui_knopf_messing", Pen.INK, Color.TRANSPARENT], ["Chosen", "ui_knopf_an", Pen.INK, Color.TRANSPARENT]]:
		t.set_type_variation(kind[0], "Button")
		_button(t, kind[0], kind[1], kind[2], kind[3])
	t.set_stylebox("normal", "LineEdit", patch("ui_leinen", 4, 2))
	var focus: StyleBoxTexture = _focus()
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_font("font", "LineEdit", font(Pen.SMALL))
	t.set_font_size("font_size", "LineEdit", SMALL)
	t.set_color("font_color", "LineEdit", Pen.INK)
	t.set_color("caret_color", "LineEdit", Pen.INK)
	t.set_color("selection_color", "LineEdit", Pen.SAND)
	var rail := StyleBoxFlat.new()
	rail.bg_color = Pen.DARK
	rail.content_margin_left = 2
	rail.content_margin_right = 2
	t.set_stylebox("scroll", "VScrollBar", rail)
	var grip := StyleBoxFlat.new()
	grip.bg_color = Pen.SAND
	for part: String in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(part, "VScrollBar", grip)
	for kind: String in ["VBoxContainer", "HBoxContainer"]:
		t.set_constant("separation", kind, 3 if kind == "HBoxContainer" else 7)
	t.set_constant("h_separation", "HFlowContainer", 3)
	t.set_constant("v_separation", "HFlowContainer", 7)
	t.set_constant("h_separation", "GridContainer", 4)
	t.set_constant("v_separation", "GridContainer", 7)
	_theme = t
	return t


static func _focus() -> StyleBoxTexture:
	var box: StyleBoxTexture = patch("ui_wahl", 4, 2)
	box.draw_center = false
	box.set_expand_margin_all(2)
	return box


static func _button(t: Theme, type: String, frame: String, ink: Color, shadow: Color) -> void:
	for state: String in ["normal", "hover", "pressed"]:
		t.set_stylebox(state, type, patch(frame, 5, 3))
	t.set_stylebox("focus", type, _focus())
	for c: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, type, ink)
	t.set_color("font_outline_color", type, shadow)


static func label(text: String, color: Color = Pen.LINEN, big: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_color_override("font_color", color)
	if big:
		l.add_theme_font_override("font", font(Pen.LARGE))
		l.add_theme_font_size_override("font_size", TITLE)
	return l


static func picture(name: String, tint: Color = Color.WHITE) -> TextureRect:
	var p := TextureRect.new()
	p.texture = Art.frame(name)
	p.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	p.modulate = tint
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p
