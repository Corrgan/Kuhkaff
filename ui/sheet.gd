extends Control
## Blatt über dem Spiel: Titel, links Knöpfe, rechts wahlweise Text. Darunter ist alles gesperrt, solange es offen ist.

const Page := preload("res://ui/page.gd")
const Look := preload("res://ui/look.gd")
const Pixel := preload("res://ui/pixel.gd")
const Pen := preload("res://ui/pen.gd")

signal cancelled

var page: Page
var side: Page
var _hint: Label


## Bildpunkte je Punkt: wie auf dem Hof die größte Vergrößerung, bei der 480 x 270 Punkte ins Fenster passen.
const SCALES: Array[int] = [8, 4, 2]
const NATIVE := Vector2i(480, 270)


## Bildschirmpixel je Punkt in einem Fenster dieser Größe.
static func zoom_for(window: Vector2i) -> int:
	for s: int in SCALES:
		if NATIVE.x * s <= window.x and NATIVE.y * s <= window.y:
			return s
	return SCALES[-1]


## wide ist die Größe in Punkten.
func _init(title: String, wide: Vector2, two_columns: bool, refresh: Callable, dim: float = 0.45) -> void:
	theme = Pixel.theme()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var shade := ColorRect.new()
	shade.color = Color(Look.INK, dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = wide
	center.add_child(frame)
	var box := VBoxContainer.new()
	frame.add_child(box)
	var plank := PanelContainer.new()
	plank.theme_type_variation = "Head"
	plank.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var head: Label = Pixel.label(title, Pen.LINEN, true)
	head.autowrap_mode = TextServer.AUTOWRAP_OFF
	plank.add_child(head)
	box.add_child(plank)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 6)
	box.add_child(columns)
	page = Page.new(refresh, true)
	page.hinted.connect(_show_hint)
	columns.add_child(page)
	if two_columns:
		side = Page.new(refresh, true)
		side.focus_mode = Control.FOCUS_NONE
		side.size_flags_stretch_ratio = 1.4
		columns.add_child(side)
	_hint = Pixel.label("", Pen.SAND)
	_hint.custom_minimum_size.y = 18
	box.add_child(_hint)


func _ready() -> void:
	get_window().size_changed.connect(_fit)
	_fit()


func _exit_tree() -> void:
	get_window().size_changed.disconnect(_fit)


func _fit() -> void:
	var window: Window = get_window()
	var zoom: int = zoom_for(window.size)
	var unit: float = zoom / window.content_scale_factor
	scale = Vector2(unit, unit)
	position = Vector2.ZERO
	size = Vector2(window.size) / zoom


func _show_hint(b: Button) -> void:
	_hint.text = "\n".join([b.get_meta("reason", ""), b.get_meta("hint", "")].filter(func(s: String) -> bool: return s != ""))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_RIGHT_Y and side != null and absf(event.axis_value) > 0.4:
		side.scroll_vertical += int(event.axis_value * 40)
