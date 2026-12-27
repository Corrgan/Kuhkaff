extends Node2D
## Bühne für kleine Filme: ein stehendes Hintergrundbild, darüber die Bewegung aus einem Bilderbogen.
## Position und Maße in Bildpixeln der Szene; vergrößert wird nur über scale, ganzzahlig.

const Art := preload("res://ui/art.gd")
const Pen := preload("res://ui/pen.gd")
const Pixel := preload("res://ui/pixel.gd")
const Sheet := preload("res://ui/sheet.gd")
const Texts := preload("res://io/texts.gd")

signal finished

var clip: String = ""
var _start: int = 0
var _loop: bool = false
var _shown: int = -1
var _says: Dictionary = {}
var _labels: Array[Label] = []


func _init(background: String, plaid: String) -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	scale = Vector2.ONE * int(Art.entry(background)["scale"])
	var back := Sprite2D.new()
	back.texture = Art.frame(background)
	back.centered = false
	back.show_behind_parent = true
	add_child(back)
	material = Art.plaid(plaid)


## says: Texte für die Platzhalter {name} in den Sprechstellen des Bilderbogens.
func play(name: String, loop: bool = false, says: Dictionary = {}) -> void:
	clip = name
	_loop = loop
	_says = says
	_start = Time.get_ticks_msec()
	_show(0)


func skip() -> void:
	_show(int(Art.entry(clip)["count"]) - 1)
	_start = 0
	_loop = false


## Nummer des Bilds, das gerade zu sehen ist.
func shown() -> int:
	return _shown


func _process(_delta: float) -> void:
	if clip == "" or _start == 0:
		return
	var e: Dictionary = Art.entry(clip)
	var n: int = (Time.get_ticks_msec() - _start) * int(e["fps"]) / 1000
	if not _loop and n >= int(e["count"]):
		skip()
		finished.emit()
	else:
		_show(n % int(e["count"]))


func _show(n: int) -> void:
	_shown = n
	queue_redraw()
	for l: Label in _labels:
		l.queue_free()
	_labels.clear()
	for s: Dictionary in Art.entry(clip).get("says", []):
		if n >= int(s["from"]) and n <= int(s["to"]):
			_say(s)


## at ist die Mitte der untersten Zeile, width der Platz für den Umbruch.
func _say(s: Dictionary) -> void:
	var l: Label = Pixel.label(_says.get(s["text"], Texts.say(s["text"])), Pen.WHITE, true)
	# Die Schrift aus Punkten hat keinen Rand, dafür einen Schatten.
	l.add_theme_color_override("font_shadow_color", Pen.INK)
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	l.add_theme_constant_override("line_spacing", -2)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	# Ein Schriftpunkt misst so viele Bildschirmpixel wie auf den Blättern.
	var point: float = Sheet.zoom_for(get_window().size)
	l.scale = Vector2.ONE * (point / get_window().content_scale_factor) / scale
	l.size = Vector2(int(s["width"]), 40) / l.scale
	l.position = Art.vec(s["at"]) - Vector2(int(s["width"]) / 2, 40)
	l.use_parent_material = false
	add_child(l)
	_labels.append(l)


func _draw() -> void:
	if clip == "":
		return
	var e: Dictionary = Art.entry(clip)
	var part: Vector2 = Art.vec(e["size"])
	var cell := Vector2(_shown % int(e["columns"]), _shown / int(e["columns"]))
	draw_texture_rect_region(Art.frame(clip), Rect2(Art.vec(e["at"]), part), Rect2(cell * part, part))
