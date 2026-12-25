extends Control
## Blatt über dem Spiel: Titel, links Knöpfe, rechts wahlweise Text. Darunter ist alles gesperrt, solange es offen ist.

const Page := preload("res://ui/page.gd")
const Look := preload("res://ui/look.gd")

signal cancelled

var page: Page
var side: Page
var _hint: Label


func _init(title: String, wide: Vector2, two_columns: bool, refresh: Callable, dim: float = 0.45) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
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
	var head: Label = Look.label(title, 28, Look.INK, "title")
	box.add_child(head)
	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 14)
	box.add_child(columns)
	page = Page.new(refresh)
	page.hinted.connect(_show_hint)
	columns.add_child(page)
	if two_columns:
		side = Page.new(refresh)
		side.focus_mode = Control.FOCUS_NONE
		side.size_flags_stretch_ratio = 1.4
		columns.add_child(side)
	_hint = Look.label("", Look.SMALL, Look.SOFT)
	_hint.custom_minimum_size.y = 40
	box.add_child(_hint)


func _show_hint(b: Button) -> void:
	_hint.text = "\n".join([b.get_meta("reason", ""), b.get_meta("hint", "")].filter(func(s: String) -> bool: return s != ""))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		cancelled.emit()
	elif event is InputEventJoypadMotion and event.axis == JOY_AXIS_RIGHT_Y and side != null and absf(event.axis_value) > 0.4:
		side.scroll_vertical += int(event.axis_value * 40)
