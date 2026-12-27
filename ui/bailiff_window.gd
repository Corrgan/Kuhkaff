extends Control
## Der Vogt kommt (Regel 8): hereinkommen, Hand aufhalten, Antwort wählen, Ausgang. Jeder Film lässt sich überspringen.
## Welche Antworten es gibt, was sie bringen und mit welcher Chance, steht alles in der Sicht.

const Sound := preload("res://ui/sound.gd")
const Scene := preload("res://ui/scene.gd")
const Amount := preload("res://ui/amount.gd")
const Art := preload("res://ui/art.gd")
const Page := preload("res://ui/page.gd")
const Look := preload("res://ui/look.gd")
const Pixel := preload("res://ui/pixel.gd")
const Pen := preload("res://ui/pen.gd")
const Sheet := preload("res://ui/sheet.gd")
const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")

const WIDE := Vector2(1280, 720)
## Mindestabstand zwischen zwei aufsteigenden Beträgen.
const GAP_MSEC: int = 700

var phase: String = ""
var buttons: Array[Button] = []
var _game: Control
var _view: Dictionary = {}
var _stage: Control
## Die Bedienung in Bildpunkten, ganzzahlig vergrößert wie die Blätter.
var _holder := Control.new()
var _scene: Scene
var _bar: PanelContainer
var _rows: VBoxContainer
var _head: PanelContainer
var _head_text: Label
var _why: PanelContainer
var _why_text: Label
var _why_open: bool = false
## Beträge, die noch aufsteigen müssen: {what, money}.
var _due: Array = []
var _last_amount: int = 0


func _init(game: Control) -> void:
	_game = game
	visible = false
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var dark := ColorRect.new()
	dark.color = Look.INK
	dark.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dark)
	_stage = Control.new()
	_stage.custom_minimum_size = WIDE
	_stage.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	add_child(_stage)
	_scene = Scene.new("vogt_buehne", "vogt_warten")
	_scene.finished.connect(_next)
	_stage.add_child(_scene)
	_holder.theme = Pixel.theme()
	_holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	_head = _panel("Card", Control.PRESET_TOP_LEFT)
	_head_text = _line(_head, 215)
	_why = _panel("Card", Control.PRESET_TOP_RIGHT)
	_why_text = _line(_why, 160)
	_bar = _panel("", Control.PRESET_BOTTOM_WIDE)
	_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 2)
	_bar.add_child(_rows)


func _panel(kind: String, corner: Control.LayoutPreset) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = kind
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_and_offsets_preset(corner, Control.PRESET_MODE_MINSIZE, 0 if corner == Control.PRESET_BOTTOM_WIDE else 3)
	if corner == Control.PRESET_TOP_RIGHT:
		p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	elif corner == Control.PRESET_BOTTOM_WIDE:
		p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_holder.add_child(p)
	return p


func _line(into: PanelContainer, wide: float) -> Label:
	var l: Label = Pixel.label("", Pen.INK)
	l.custom_minimum_size.x = wide
	into.add_child(l)
	return l


func _ready() -> void:
	get_window().size_changed.connect(_fit)
	_fit()


func _exit_tree() -> void:
	get_window().size_changed.disconnect(_fit)


func _fit() -> void:
	var window: Window = get_window()
	var zoom: int = Sheet.zoom_for(window.size)
	_holder.scale = Vector2.ONE * (zoom / window.content_scale_factor)
	_holder.size = Vector2(window.size) / zoom


# --- Ablauf -----------------------------------------------------------------------------------------

func open(view: Dictionary) -> void:
	_view = view
	_why_open = false
	visible = true
	_to("enter")
	_scene.play("vogt_auftritt")


func close() -> void:
	visible = false
	_due = []
	phase = ""


## Ein Film ist zu Ende oder wurde übersprungen.
func _next() -> void:
	if phase == "enter":
		_scene.play("vogt_warten", true)
		_to("choose")
	elif phase == "outcome":
		_to("done")


func skip() -> void:
	_scene.skip()
	_next()


func _to(new_phase: String) -> void:
	phase = new_phase
	rebuild()


func answer(id: String) -> void:
	var said: String = Texts.say("ANSWER_" + id.to_upper())
	if not _game.act({"type": "bailiff", "answer": id}):
		return
	_view = _game.play.view(_game.viewer)
	var mine: Dictionary = _view["bailiff"]
	_scene.play("vogt_erwischt" if mine["caught"] else "vogt_geschafft" if int(mine["bill"]["cut"]) > 0 else "vogt_ehrlich", false, {"ANSWER": said})
	_due = payments(mine["bill"])
	_to("outcome")


## Was beim Feierabend noch abgeht, und wenn das Geld nicht reicht, wie viel fehlt. "" = nichts mehr.
func due_line(v: Dictionary) -> String:
	if Words.due_sum(_game.data, v) == 0:
		return ""
	var short: int = Words.short(_game.data, v)
	var line: String = Texts.say("UI_DUE_AT_END", {"money_text": Texts.money(Words.due_sum(_game.data, v)), "have": Texts.money(v["me"]["money"])})
	return line if short == 0 else line + " " + Texts.say("UI_DUE_MISSING", {"money_text": Texts.money(short)})


## Was in die Hand des Vogts wandert, Posten für Posten und genau nach der Rechnung des Kerns: nur, was gleich gezahlt
## ist. In Pfennig, negativ.
static func payments(bill: Dictionary) -> Array:
	var out: Array = []
	var left: int = bill["paid"]
	for what: String in ["cost", "rent", "fine"]:
		var now: int = mini(int(bill[what]), left)
		if now != 0:
			out.append({"what": what, "money": -now})
			left -= now
	return out if not out.is_empty() else [{"what": "rent", "money": 0}]


## Jeder Betrag steigt auf, wenn im Film das Geld den Besitzer wechselt. Wer überspringt, sieht den Rest nacheinander.
func _process(_delta: float) -> void:
	if _due.is_empty() or Time.get_ticks_msec() - _last_amount < GAP_MSEC:
		return
	var film: Dictionary = Art.entry(_scene.clip)
	if phase != "done" and _scene.shown() < int(film["pays"].get(_due[0]["what"], 0)):
		return
	var pay: Dictionary = _due.pop_front()
	_last_amount = Time.get_ticks_msec()
	_scene.add_child(Amount.new(pay["money"], Look.FOCUS if pay["what"] == "fine" else Look.PAPER_LIGHT, Art.vec(film["pays_at"]), int(_scene.scale.x), Art.vec(film["pays_between"])))
	_head.visible = true
	var bill: Dictionary = _view["bailiff"]["bill"]
	_head_text.text = Texts.say("UI_DUE_NOTE") if int(bill["open"]) == 0 else Texts.say("UI_DUE_NOTE_PART", {"paid": bill["paid"], "open": bill["open"]})


# --- Anzeige ----------------------------------------------------------------------------------------

func rebuild() -> void:
	buttons.clear()
	for c: Node in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_why.visible = false
	_head.visible = phase in ["choose", "done"]
	# Die Leiste schrumpft wieder, wenn weniger Zeilen dastehen.
	_bar.offset_top = 0
	match phase:
		"choose":
			_head_text.text = Texts.say("UI_BAILIFF_ASKS", {"rent": Texts.money(_view["me"]["rent"]), "money": _view["me"]["money"]})
			for c: Dictionary in _view["bailiff"]["choices"]:
				_choice(c)
		"done":
			_head_text.text = (_game.last_lines(1) + "\n" + due_line(_view)).strip_edges()
			_button("bailiff_close", Texts.say("UI_END" if _game.end_after_bailiff else "UI_NEXT"), "", _game.leave_bailiff).theme_type_variation = "Main"
		_:
			_button("bailiff_skip", Texts.say("UI_BAILIFF_SKIP"), "", skip)
	# Feste Nachbarn: Die Pfeiltasten gehen sofort und laufen von der letzten Zeile zur ersten.
	for i: int in buttons.size():
		buttons[i].focus_neighbor_bottom = buttons[i].get_path_to(buttons[(i + 1) % buttons.size()])
		buttons[i].focus_neighbor_top = buttons[i].get_path_to(buttons[i - 1])
	_focus_first.call_deferred()


func _focus_first() -> void:
	if visible and not buttons.is_empty() and _game.focus_behavior_recursive != Control.FOCUS_BEHAVIOR_DISABLED:
		buttons[0].grab_focus()


func _button(id: String, text: String, reason: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 15
	b.set_meta("id", id)
	b.set_meta("reason", reason)
	b.pressed.connect(func() -> void:
		Sound.menu("menue_bestaetigen" if reason == "" else "menue_geht_nicht")
		if reason == "":
			action.call())
	_rows.add_child(b)
	buttons.append(b)
	return b


func _choice(c: Dictionary) -> void:
	var reason: String = _game.reason_for({"type": "bailiff", "answer": c["id"]})
	var b: Button = _button("answer:" + c["id"], Texts.say("ANSWER_" + str(c["id"]).to_upper()), reason, answer.bind(c["id"]))
	b.theme_type_variation = "Locked" if reason != "" else "Button"
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var ink: Color = Pen.SAND if reason != "" else Pen.WHITE
	var money: String = reason if reason != "" else Texts.say("UI_BAILIFF_PAYS", {"money": c["good"]}) if c["safe"] else Texts.say("UI_BAILIFF_ODDS", {"good": Texts.money(c["good"]), "bad": Texts.money(c["bad"])})
	_right(b, money, ink, 40)
	_right(b, Texts.say("UI_BAILIFF_SAFE") if c["safe"] else "%d %%" % int(c["percent"]), ink, 5)
	b.mouse_entered.connect(_explain.bind(c, true))
	b.mouse_exited.connect(_explain.bind(c, false))
	b.focus_entered.connect(func() -> void: _explain(c, _why_open))


func _right(b: Button, text: String, ink: Color, gap: float) -> void:
	var l: Label = Pixel.label(text, ink)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.offset_right = -gap
	b.add_child(l)


## Woraus sich die Chance zusammensetzt, Posten für Posten.
func _explain(c: Dictionary, on: bool) -> void:
	_why.visible = on and phase == "choose"
	if not _why.visible:
		return
	var lines: Array = [Texts.say("UI_BAILIFF_WHY_SAFE")] if c["safe"] else [Texts.say("UI_BAILIFF_WHY", {"answer": "ANSWER_" + str(c["id"]).to_upper()})]
	for p: Dictionary in c["parts"]:
		lines.append("%s %s" % [Words.influence(p), str(p["value"]) if p["source"] == "base" else "%+d" % int(p["value"])])
	if not c["safe"]:
		lines.append(Texts.say("UI_BAILIFF_SUM", {"n": c["percent"]}))
	_why_text.text = "\n".join(lines)
	_why.reset_size.call_deferred()


func toggle_why() -> void:
	if phase != "choose":
		return
	_why_open = not _why_open
	for i: int in buttons.size():
		if buttons[i].has_focus():
			_explain(_view["bailiff"]["choices"][i], _why_open)


## Escape oder B: Film überspringen oder den Vogt noch warten lassen.
func step_back() -> void:
	match phase:
		"enter", "outcome":
			skip()
		"choose", "done":
			_game.leave_bailiff()
