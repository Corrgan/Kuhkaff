extends Control
## Vieh verkaufen und den Nachbarn anbieten, auch mehrere auf einmal: die eigenen Kühe als Liste, darunter die Knöpfe.
## Gekauft und geboten wird auf dem Viehmarkt in den Kacheln.
## Wählen: auf die Zeile gehen. Mehrere: das Kästchen davor ankreuzen.

const Page := preload("res://ui/page.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")
const Pen := preload("res://ui/pen.gd")
const Pixel := preload("res://ui/pixel.gd")
const Sheet := preload("res://ui/sheet.gd")
const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")
const Trade := preload("res://core/trade.gd")
const CowsPage := preload("res://ui/pages/cows.gd")

## Spalten: [Kennung, Breite in Punkten]; Breite 0 nimmt den Rest.
const COLUMNS: Array = [["name", 70], ["age", 36], ["milk", 36], ["health", 44], ["state", 0], ["price", 56]]
const TICK: int = 18
const ROW_HIGH: int = 16
const ROW_GAP: int = 2
const BIG_STEP: int = 120

var game: Control
var list: Page
var foot: Page
var current: int = -1
var ticked: Array = []
var order: Array = ["price", false]
var form: String = ""
var _view: Dictionary = {}
var _rows: Array = []
var _want: String = ""
var _holder := Control.new()
var _heads: HBoxContainer
var _head_box: MarginContainer
var _gap: Control
var _title: Label
var _news: Label
var _reason: Label
var _hint: Label


func _init(owner_game: Control) -> void:
	game = owner_game
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	_holder.theme = Pixel.theme()
	_holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_holder)
	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	_holder.add_child(frame)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	frame.add_child(box)
	var plank := PanelContainer.new()
	plank.theme_type_variation = "Head"
	plank.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_title = Pixel.label("", Pen.LINEN, true)
	_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	plank.add_child(_title)
	box.add_child(plank)
	_news = Pixel.label("", Pen.SAND)
	_news.max_lines_visible = 2
	box.add_child(_news)
	# Der Kopf ist so weit eingerückt wie die Zeilen darunter, samt Platz für den Rollbalken.
	_head_box = MarginContainer.new()
	_head_box.add_theme_constant_override("margin_left", 4)
	_head_box.add_theme_constant_override("margin_right", 24)
	box.add_child(_head_box)
	_heads = HBoxContainer.new()
	_head_box.add_child(_heads)
	list = Page.new(game.refresh, true)
	list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	for side: String in ["margin_top", "margin_bottom"]:
		list.get_child(0).add_theme_constant_override(side, 0)
	foot = Page.new(game.refresh, true)
	_gap = Control.new()
	for part: Control in [list, _gap, foot]:
		box.add_child(part)
	for page_: Page in [list, foot]:
		page_.hinted.connect(show_hint)
	list._list.add_theme_constant_override("separation", 2)
	foot._list.add_theme_constant_override("separation", 2)
	foot.size_flags_vertical = Control.SIZE_FILL
	foot.custom_minimum_size.y = 76
	_gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_reason = Pixel.label("", Pen.WARN)
	_hint = Pixel.label("", Pen.SAND)
	_hint.custom_minimum_size.y = 8
	box.add_child(_reason)
	box.add_child(_hint)
	resized.connect(_fit)
	_fit()


## Wie die Blätter: als Ganzes so vergrößert wie der Hof.
func _fit() -> void:
	var window: Window = get_window()
	var zoom: int = Sheet.zoom_for(window.size)
	var unit: float = zoom / window.content_scale_factor
	_holder.scale = Vector2(unit, unit)
	_holder.size = size / unit


# --- Ablauf -----------------------------------------------------------------------------------------

func open(cow: int = -1) -> void:
	form = ""
	ticked = []
	if cow >= 0:
		current = cow
	_want = "" if cow < 0 else _row_id(cow)


func page() -> Page:
	return list


func every_button() -> Array[Button]:
	var out: Array[Button] = []
	out.append_array(list.buttons)
	out.append_array(foot.buttons)
	return out


func find(id: String) -> Button:
	for b: Button in every_button():
		if b.get_meta("id") == id:
			return b
	return null


func show_view(v: Dictionary, keep_focus: bool) -> void:
	_view = v
	_fit()
	var held: String = ""
	for b: Button in every_button():
		if b.has_focus():
			held = b.get_meta("id")
	_title.text = Texts.say("UI_TRADE_SELL_HEAD")
	_news.text = game.last_lines(1) if not (game.play.feed[game.viewer] as Array).is_empty() else Texts.say("UI_TRADE_HEAD", {"percent": int(v["market"]["cattle"]["level"]) / 100})
	_fill()
	if not keep_focus:
		return
	for id: String in [_want, held, "list_go", _row_id(current), "trade_close"]:
		var b: Button = find(id)
		if b != null:
			b.grab_focus()
			break
	_want = ""


func _row_id(cow: int) -> String:
	return "own:%d" % cow


func _cows() -> Array:
	return _view["me"]["cows"]


func _cow(id: int) -> Dictionary:
	for cow: Dictionary in _cows():
		if int(cow["id"]) == id:
			return cow
	return {}


## Kühe, für die die Knöpfe gelten: die angekreuzten, sonst die gewählte.
func _targets() -> Array:
	return ticked if not ticked.is_empty() else [current] if current >= 0 else []


func _fill() -> void:
	var place: int = _rows.find(current)
	_rows = _sorted()
	ticked = ticked.filter(func(id: int) -> bool: return _rows.has(id))
	if not _rows.has(current):
		current = -1 if _rows.is_empty() else _rows[clampi(place, 0, _rows.size() - 1)]
		form = ""
	list.clear()
	for c: Node in _heads.get_children():
		_heads.remove_child(c)
		c.queue_free()
	_head_box.visible = form == ""
	# Beim Anbieten braucht das Formular die ganze Höhe.
	foot.visible = form == ""
	if form == "list":
		_fill_list(list)
	else:
		_fill_heads()
		if _rows.is_empty():
			list.text(Texts.say("UI_TRADE_NO_COW"))
		for id: int in _rows:
			_add_row(_cow(id))
	_fill_foot()
	_whole_rows.call_deferred()


## Die Liste ist immer eine ganze Zahl von Zeilen hoch. Beim Anbieten nimmt das Formular den ganzen Platz.
func _whole_rows() -> void:
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.custom_minimum_size.y = 0
	_gap.visible = false
	if form != "":
		return
	await get_tree().process_frame
	var rows: int = maxi(1, int((list.size.y + ROW_GAP) / (ROW_HIGH + ROW_GAP)))
	list.size_flags_vertical = Control.SIZE_FILL
	list.custom_minimum_size.y = rows * (ROW_HIGH + ROW_GAP) - ROW_GAP
	_gap.visible = true
	# Die Liste ist jetzt niedriger als beim Rollen zur Auswahl: noch einmal dorthin.
	await get_tree().process_frame
	_show_current()


## Rollt so weit, dass die gewählte Zeile ganz zu sehen ist, und immer um ganze Zeilen. Selbst gerechnet: Godots
## ensure_control_visible rechnet im vergrößerten Fenster mit Bildschirm- statt Blattpunkten und rollt zu weit.
## follow_focus bleibt trotzdem an, sonst überspringt die Pfeilsteuerung die weggerollten Zeilen.
func _show_current() -> void:
	var line: Button = find(_row_id(current))
	if line == null or form != "":
		return
	var top: int = int((line.get_parent() as Control).position.y)
	var step: int = ROW_HIGH + ROW_GAP
	list.scroll_vertical = clampi(roundi(float(list.scroll_vertical) / step) * step, top + ROW_HIGH - int(list.size.y), top)


func _focus_row(id: int) -> void:
	_choose(id)
	# Erst nach Godots eigenem Rollen.
	_show_current.call_deferred()


# --- Liste ------------------------------------------------------------------------------------------

func _middle(cow: Dictionary, aspect: String) -> int:
	if cow.has(aspect):
		return int(cow[aspect]) * 2
	var span: Dictionary = cow["info"]["spans"][aspect]
	return int(span["from"]) + int(span["to"])


func _sort_value(cow: Dictionary, column: String) -> Variant:
	match column:
		"age", "milk", "health":
			return _middle(cow, column)
		"price":
			return int(cow.get("day_price", 0))
	return _cell(cow, column).to_lower()


func _sorted() -> Array:
	var column: String = order[0]
	var cows: Array = _cows().duplicate()
	cows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x: Variant = _sort_value(a, column)
		var y: Variant = _sort_value(b, column)
		if x == y:
			return int(a["id"]) < int(b["id"])
		return x < y if order[1] else x > y)
	return cows.map(func(c: Dictionary) -> int: return c["id"])


func _cell(cow: Dictionary, column: String) -> String:
	match column:
		"name":
			return cow["name"]
		"age", "milk", "health":
			if cow.has(column):
				return Words.years(cow[column]) if column == "age" else str(cow[column])
			return Words.span(column, cow["info"]["spans"][column])
		"state":
			return Texts.say("UI_STATE_NEW" if not cow["revealed"] else "UI_STATE_LISTED" if not (cow["sale"] as Dictionary).is_empty() else "UI_STATE_CALF" if not cow["adult"] else "UI_STATE_HOME")
	return Texts.money(cow["day_price"], "SHORT") if cow.has("day_price") else "?"


func _fill_heads() -> void:
	var gap := Control.new()
	gap.custom_minimum_size.x = TICK
	_heads.add_child(gap)
	for c: Array in COLUMNS:
		var b: Button = list.button(_heads, "sort1:%s" % c[0], Texts.say("UI_COLUMN_" + str(c[0]).to_upper()), Texts.say("UI_SORT_HINT"), "", _sort_by.bind(c[0]), "Chosen" if order[0] == c[0] else "Button")
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.x = c[1]
		if int(c[1]) == 0:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# Seitwärts zur Nachbarspalte. Von selbst nimmt Godot oft die breite Zeile darunter, dann fehlen Spalten.
	var heads: Array[Node] = _heads.get_children().slice(1)
	for i: int in heads.size() - 1:
		heads[i].focus_neighbor_right = heads[i].get_path_to(heads[i + 1])
		heads[i + 1].focus_neighbor_left = heads[i + 1].get_path_to(heads[i])


func _sort_by(column: String) -> void:
	order = [column, not order[1] if order[0] == column else not column in ["milk", "health"]]
	game.refresh()


func _add_row(cow: Dictionary) -> void:
	var id: int = cow["id"]
	var line := HBoxContainer.new()
	list.add(line)
	var on: bool = ticked.has(id)
	var tick: Button = list.button(line, "tick1:%d" % id, "", Texts.say("UI_TICK_HINT"), "", _tick.bind(id), "Chosen" if on else "Button")
	tick.custom_minimum_size = Vector2(TICK, 16)
	if on:
		tick.icon = Art.frame("ui_haken")
	var b: Button = list.button(line, _row_id(id), "", Texts.say("UI_ROW_OWN_HINT"), "", _press_row.bind(id), "Chosen" if current == id else "Button")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 16
	b.focus_entered.connect(_focus_row.bind(id))
	var cells := HBoxContainer.new()
	cells.set_anchors_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = 5
	cells.offset_right = -5
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cells)
	for c: Array in COLUMNS:
		var l: Label = Pixel.label(_cell(cow, c[0]), Pen.INK if current == id else Pen.WHITE)
		l.set_meta("cell", true)
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = c[1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if int(c[1]) == 0 else Control.SIZE_FILL
		cells.add_child(l)


func _paint(id: int, color: Color) -> void:
	var b: Button = find(_row_id(id))
	if b == null:
		return
	b.theme_type_variation = "Chosen" if color == Pen.INK else "Button"
	for l: Label in b.get_child(0).get_children():
		l.add_theme_color_override("font_color", color)


func _choose(id: int) -> void:
	if current == id:
		return
	_paint(current, Pen.WHITE)
	current = id
	_paint(id, Pen.INK)
	_fill_foot()


## Zeile gedrückt: gleich zum wichtigsten Knopf darunter.
func _press_row(id: int) -> void:
	_choose(id)
	find("to_market").grab_focus()


func _tick(id: int) -> void:
	if ticked.has(id):
		ticked.erase(id)
	else:
		ticked.append(id)
	game.refresh()


# --- Fußzeile ---------------------------------------------------------------------------------------

func _fill_foot() -> void:
	foot.clear()
	var cow: Dictionary = _cow(current)
	if form != "list":
		var f: Container = foot.flow()
		var ids: Array = _targets()
		var none: String = Texts.say("UI_TRADE_PICK") if ids.is_empty() else ""
		var known: Array = ids.map(func(id: int) -> Dictionary: return _cow(id)).filter(func(c: Dictionary) -> bool: return c["revealed"])
		var sum: int = Trade.day_prices(game.data, _view, known).reduce(func(s: int, p: int) -> int: return s + p, 0)
		_action(f, "to_market", Texts.say("UI_TRADE_SELL" if ids.size() < 2 else "UI_TRADE_SELL_MANY", {"n": ids.size(), "money": sum}), Texts.say("UI_TRADE_SELL_HINT"), {"type": "sell_cows", "cows": ids.duplicate()}, none, "Main")
		var listed: bool = not cow.is_empty() and not (cow.get("sale", {}) as Dictionary).is_empty()
		if listed:
			_action(f, "unlist", Texts.say("UI_TRADE_UNLIST"), Texts.say("UI_TRADE_UNLIST_HINT"), {"type": "unlist_cow", "cow": cow["id"]}, "")
		foot.button(f, "list", Texts.say("UI_TRADE_RELIST" if listed else "UI_TRADE_LIST"), Texts.say("UI_TRADE_LIST_HINT"), none if cow.is_empty() else "" if cow["revealed"] else Texts.reason("cow_too_new"), _open_form)
		foot.button(f, "trade_close", Texts.say("UI_TRADE_CLOSE"), Texts.say("UI_BACK_HINT"), "", game.back)
	if cow.is_empty():
		return
	foot.text(Words.cow_title(cow))
	for line: Variant in CowsPage.lines(cow):
		foot.text(line[0] if typeof(line) == TYPE_ARRAY else line, line[1] if typeof(line) == TYPE_ARRAY else Look.SOFT)


func _action(into: Container, id: String, label: String, hint: String, move: Dictionary, reason: String, kind: String = "Button") -> void:
	foot.button(into, id, label, hint, reason if reason != "" else game.reason_for(move), _do.bind(move), kind)


func _do(move: Dictionary) -> void:
	form = ""
	if move["type"] == "sell_cows":
		ticked = []
	game.act(move)
	if move["type"] == "sell_cows":
		# Zurück in die Liste, sonst verkauft ein zweiter Druck gleich die nächste Kuh.
		var place: int = _rows.find(current)
		var left: Array = _rows.filter(func(id: int) -> bool: return not (move["cows"] as Array).has(id))
		current = -1 if left.is_empty() else left[clampi(place, 0, left.size() - 1)]
		_want = _row_id(current)


# --- Anbieten ---------------------------------------------------------------------------------------

func _open_form() -> void:
	form = "list"
	list.amounts.clear()
	_want = "list_go"
	game.refresh()


func _close_form() -> void:
	_want = "list"
	form = ""
	game.refresh()


func _fill_list(_into: Page) -> void:
	var cow: Dictionary = _cow(current)
	var sale: Dictionary = cow["sale"]
	list.head(Texts.say("UI_LIST_HEAD", {"cow": cow["name"]}))
	list.text(Texts.say("UI_LIST_PRICE"))
	var price: int = list.stepper("price", 1, game.data["rules"]["cow_trade"]["price_max"], sale.get("price", int(cow["value"]) * 11 / 10))
	list.text(Texts.say("UI_LIST_FLOOR"))
	var least: int = list.stepper("floor", 1, price, sale.get("floor", int(cow["value"]) * 9 / 10))
	var told: Array = []
	var switches: Array[Button] = []
	if not (cow["quirks"] as Array).is_empty():
		list.text(Texts.say("UI_TELL_TEXT"))
		var tells: Container = list.flow()
		for q: String in cow["quirks"]:
			var hidden: bool = list.amounts.get("hide:" + q, 1 if not sale.is_empty() and not sale["told"].has(q) else 0) == 1
			if not hidden:
				told.append(q)
			switches.append(list.button(tells, "tell:" + q, Texts.say("UI_TELL_NO" if hidden else "UI_TELL_YES", {"quirk": "QUIRK_" + q.to_upper()}), Texts.say("UI_TELL_HINT"), "", list.set_amount.bind("hide:" + q, 0 if hidden else 1), "Button" if hidden else "Chosen"))
	var f: Container = list.flow()
	var move: Dictionary = {"type": "list_cow", "cow": cow["id"], "price": price, "floor": least, "told": told}
	var go: Button = list.button(f, "list_go", Texts.say("UI_LIST_GO", {"money": price}), Texts.say("UI_LIST_GO_HINT"), game.reason_for(move), _do.bind(move), "Main")
	var back: Button = list.button(f, "form_close", Texts.say("UI_BACK"), Texts.say("UI_BACK_HINT"), "", _close_form)
	# Sonst führt kein Pfeil zurück auf „Anbieten“: Die Macken darüber sind breiter als beide Knöpfe.
	go.focus_neighbor_right = go.get_path_to(back)
	back.focus_neighbor_left = back.get_path_to(go)
	for s: Button in switches:
		s.focus_neighbor_bottom = s.get_path_to(go)


# --- Eingaben ---------------------------------------------------------------------------------------

## Liefert true, wenn das Fenster den Rückschritt selbst verbraucht hat.
func step_back() -> bool:
	if form == "":
		return false
	_close_form()
	return true


## Trigger oder Tab: zehn Groschen mehr oder weniger, bei dem Betrag, an dem man gerade ist.
func shift(up: bool) -> void:
	if form == "":
		return
	var key: String = list.focused_id().get_slice(":", 0)
	list.shift(key if list.limits.has(key) else "price", BIG_STEP if up else -BIG_STEP)


func show_hint(b: Button) -> void:
	_reason.text = b.get_meta("reason", "")
	_reason.visible = _reason.text != ""
	_hint.text = b.get_meta("hint", "")
