extends ScrollContainer
## Scrollbare Seite aus Überschriften, Karten und Knöpfen. Wird nach jedem Zug neu aufgebaut.
## Jeder Knopf trägt eine Kennung (id). Nach dem Neuaufbau bleibt die Auswahl beim Knopf mit derselben Kennung.

const Sound := preload("res://ui/sound.gd")
const Look := preload("res://ui/look.gd")
const Pixel := preload("res://ui/pixel.gd")
const Pen := preload("res://ui/pen.gd")
const Texts := preload("res://io/texts.gd")

const MONEY_STEPS: Array[int] = [-1200, -120, -12, -1, 1, 12, 120, 1200]

signal hinted(button: Button)

var buttons: Array[Button] = []
var amounts: Dictionary = {}
## Grenzen der Zahlen mit Schrittknöpfen: {Kennung: [von, bis]}
var limits: Dictionary = {}
var _list: VBoxContainer
var _refresh: Callable
## Im Pixelstil der Blätter. Das Handelsfenster und der Vogt haben noch die alte Schrift.
var pixel: bool = false


func _init(refresh: Callable = Callable(), pixel_style: bool = false) -> void:
	_refresh = refresh
	pixel = pixel_style
	horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	follow_focus = true
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["left", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 4)
	margin.add_theme_constant_override("margin_right", 10)
	add_child(margin)
	_list = VBoxContainer.new()
	margin.add_child(_list)


func clear() -> void:
	buttons.clear()
	for child: Node in _list.get_children():
		_list.remove_child(child)
		child.queue_free()


func head(text: String) -> void:
	_list.add_child(Pixel.label(text, Pen.STRAW) if pixel else Look.label(text, Look.HEAD, Look.INK, "title"))


func text(line: String, color: Color = Look.SOFT, size: int = Look.SMALL) -> void:
	if not pixel:
		_list.add_child(Look.label(line, size, color))
		return
	# Die Blätter liegen auf dunklem Holz: die dunklen Töne der alten Seiten werden hell.
	_list.add_child(Pixel.label(line, Pen.WARN if color == Look.RED else Pen.GOOD if color == Look.GREEN else Pen.LINEN))


func add(part: Control) -> void:
	_list.add_child(part)


## Knöpfe ohne Karte drumherum.
func flow() -> HFlowContainer:
	var f := HFlowContainer.new()
	_list.add_child(f)
	return f


## Karte mit Bild, Titel und Zeilen. Zeilen mit Farbe als [Text, Farbe]. Liefert den Platz für die Knöpfe.
func card(icon: Texture2D, title: String, lines: Array = []) -> HFlowContainer:
	var frame := PanelContainer.new()
	if pixel:
		frame.theme_type_variation = "Card"
	else:
		frame.add_theme_stylebox_override("panel", Look.box(Color("#eccf9b"), Look.SOFT, 1, 7))
	_list.add_child(frame)
	var row := HBoxContainer.new()
	frame.add_child(row)
	if icon != null:
		row.add_child(Look.picture(icon))
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 1 if pixel else 3)
	row.add_child(box)
	box.add_child(Pixel.label(title, Pen.INK) if pixel else Look.label(title, Look.TEXT, Look.INK, "bold"))
	for line: Variant in lines:
		if typeof(line) == TYPE_ARRAY:
			box.add_child(Pixel.label(line[0], line[1]) if pixel else Look.label(line[0], Look.SMALL, line[1]))
		elif line != "":
			box.add_child(Pixel.label(line, Pen.BROWN) if pixel else Look.label(line, Look.SMALL, Look.SOFT))
	var f := HFlowContainer.new()
	box.add_child(f)
	return f


## reason gesetzt = gesperrt: Der Knopf bleibt anwählbar und sagt, warum es nicht geht.
func button(into: Container, id: String, label: String, hint: String, reason: String, action: Callable, kind: String = "Button") -> Button:
	var b := Button.new()
	b.text = label
	b.theme_type_variation = "Locked" if reason != "" else kind
	b.set_meta("id", id)
	b.set_meta("hint", hint)
	b.set_meta("reason", reason)
	b.focus_entered.connect(hinted.emit.bind(b))
	b.mouse_entered.connect(hinted.emit.bind(b))
	b.pressed.connect(func() -> void:
		Sound.menu("menue_bestaetigen" if str(b.get_meta("reason", "")) == "" else "menue_geht_nicht")
		hinted.emit(b)
		if reason == "":
			action.call())
	into.add_child(b)
	buttons.append(b)
	return b


## Geldbetrag mit Schrittknöpfen. Bedienbar mit jedem Eingabegerät, ohne Tippen.
func stepper(key: String, lo: int, hi: int, start: int) -> int:
	# Gehandelt wird in ganzen Groschen.
	lo = maxi(12, (lo + 11) / 12 * 12)
	hi = maxi(lo, hi / 12 * 12)
	var value: int = clampi(int(amounts.get(key, start)) / 12 * 12, lo, hi)
	amounts[key] = value
	limits[key] = [lo, maxi(lo, hi)]
	var number: Label = Pixel.label(Texts.money(value), Pen.LINEN, true) if pixel else Look.label(Texts.money(value), Look.HEAD, Look.INK, "bold")
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_list.add_child(number)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	_list.add_child(row)
	for by: int in MONEY_STEPS:
		if absi(by) < 12 or (hi - lo) < absi(by) and absi(by) > 12:
			continue
		var next: int = clampi(value + by, lo, hi)
		button(row, "%s:%+d" % [key, by], Texts.say("UI_STEP_GROSCHEN" if absi(by) >= 12 else "UI_STEP_PFENNIG", {"n": "%+d" % (by / 12 if absi(by) >= 12 else by)}),
			Texts.say("UI_STEP_HINT", {"min": Texts.money(lo), "max": Texts.money(hi)}), "" if next != value else Texts.say("UI_STEP_END"), set_amount.bind(key, next))
	return value


## Großer Schritt über die Trigger. Endet genau an der Grenze.
func shift(key: String, by: int) -> void:
	if limits.has(key):
		set_amount(key, clampi(int(amounts[key]) + by, limits[key][0], limits[key][1]))


func set_amount(key: String, value: int) -> void:
	amounts[key] = value
	_refresh.call()


func find(id: String) -> Button:
	for b: Button in buttons:
		if b.get_meta("id") == id:
			return b
	return null


func focused_id() -> String:
	for b: Button in buttons:
		if b.has_focus():
			return b.get_meta("id")
	return ""


func focused_index() -> int:
	for i: int in buttons.size():
		if buttons[i].has_focus():
			return i
	return -1


## Wählt den ersten Knopf, der etwas tut. skip = der erste ist „Zurück“ und zählt nur, wenn es sonst nichts gibt.
func first(skip: bool) -> void:
	for b: Button in buttons.slice(1 if skip else 0):
		if b.get_meta("reason") == "":
			b.grab_focus()
			return
	restore("", 0)


## Setzt die Auswahl wieder dorthin, wo sie vor dem Neuaufbau war, sonst so nah wie möglich.
func restore(id: String, index: int) -> void:
	if buttons.is_empty():
		return
	var b: Button = find(id)
	if b == null:
		b = buttons[clampi(index, 0, buttons.size() - 1)]
	b.grab_focus()
