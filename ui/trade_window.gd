extends Control
## Handelsfenster: links alles, was zu haben ist, rechts die eigenen Kühe. Darunter je eine Fußzeile für die gewählte Kuh.
## Wählen: auf die Zeile gehen. Mehrere: Kästchen davor ankreuzen. K oder X am Controller kauft sofort.

const Page := preload("res://ui/page.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")
const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")
const Trade := preload("res://core/trade.gd")
const CowsPage := preload("res://ui/pages/cows.gd")

const BUY: int = 0
const OWN: int = 1
## Spalten je Seite: [Kennung, Breite]; Breite 0 nimmt den Rest.
const COLUMNS: Array = [
	[["name", 112], ["age", 74], ["milk", 84], ["health", 84], ["seller", 0], ["price", 108]],
	[["name", 88], ["age", 50], ["milk", 50], ["health", 62], ["state", 0], ["price", 108]]]
const WIDTHS: Array[float] = [716.0, 540.0]
const STRIP: float = 120.0
const PICTURE: String = "bild_handel"
const BIG_STEP: int = 120

var game: Control
## Je Seite: Liste oder Formular, Fußzeile, Spaltenköpfe, gewählte Kuh, Angekreuzte, Sortierung [Spalte, aufsteigend].
var lists: Array[Page] = []
var feet: Array[Page] = []
var heads: Array[HBoxContainer] = []
var current: Array[int] = [-1, -1]
var ticked: Array = [[], []]
var order: Array = [["price", true], ["price", false]]
var form: String = ""
var _view: Dictionary = {}
var _rows: Array = [[], []]
var _want: String = ""
var _title: Label
var _news: Label
var _reason: Label
var _hint: Label


func _init(owner_game: Control) -> void:
	game = owner_game
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func _ready() -> void:
	var ground := ColorRect.new()
	ground.color = Look.WOOD
	ground.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(ground)
	add_child(_strip())
	var frame := MarginContainer.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_top = STRIP
	for side: String in ["left", "right", "top", "bottom"]:
		frame.add_theme_constant_override("margin_" + side, 6)
	add_child(frame)
	var box := VBoxContainer.new()
	frame.add_child(box)
	var halves := HBoxContainer.new()
	halves.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(halves)
	for side: int in [BUY, OWN]:
		halves.add_child(_half(side))
	var foot := PanelContainer.new()
	foot.add_theme_stylebox_override("panel", Look.box(Look.PAPER, Look.WOOD_LIGHT, 2, 5))
	foot.custom_minimum_size.y = 50
	box.add_child(foot)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	foot.add_child(words)
	_reason = Look.label("", Look.SMALL, Look.RED, "bold")
	_hint = Look.label("", Look.SMALL, Look.SOFT)
	words.add_child(_reason)
	words.add_child(_hint)


## Streifen mit stehendem Bild, falls die Zuordnungsdatei eines nennt. Davor Titel und letzte Meldung.
func _strip() -> Control:
	var strip := Control.new()
	strip.clip_contents = true
	strip.set_anchors_preset(Control.PRESET_TOP_WIDE)
	strip.offset_bottom = STRIP
	if Art.table().has(PICTURE):
		var e: Dictionary = Art.entry(PICTURE)
		var picture: TextureRect = Look.picture(Art.frame(PICTURE), e["scale"])
		picture.position = -Art.vec(e["anchor"]) * int(e["scale"])
		picture.size = picture.custom_minimum_size
		strip.add_child(picture)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8
	row.offset_right = -8
	strip.add_child(row)
	_title = Look.label("", Look.HEAD, Look.INK, "title")
	_news = Look.label("", Look.SMALL)
	for pair: Array in [[_title, 330.0], [null, 0.0], [_news, 420.0]]:
		if pair[0] == null:
			var gap := Control.new()
			gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(gap)
			continue
		var plate := PanelContainer.new()
		plate.add_theme_stylebox_override("panel", Look.box(Color(Look.PAPER_LIGHT, 0.95), Look.WOOD, 2, 7))
		plate.custom_minimum_size.x = pair[1]
		plate.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		plate.add_child(pair[0])
		row.add_child(plate)
	return strip


func _half(side: int) -> Control:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", Look.box(Look.PAPER, Look.WOOD_LIGHT, 2, 6))
	panel.custom_minimum_size.x = WIDTHS[side]
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_stretch_ratio = WIDTHS[side]
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 3)
	box.add_child(head)
	heads.append(head)
	for list: Array[Page] in [lists, feet]:
		var page := Page.new(game.refresh)
		page.hinted.connect(show_hint)
		box.add_child(page)
		list.append(page)
	feet[side].size_flags_vertical = Control.SIZE_FILL
	feet[side].custom_minimum_size.y = 152
	return panel


# --- Ablauf -----------------------------------------------------------------------------------------

func open(side: int = BUY, cow: int = -1) -> void:
	form = ""
	ticked = [[], []]
	if cow >= 0:
		current[side] = cow
	_want = "" if cow < 0 else _row_id(side, cow)


func page() -> Page:
	return lists[OWN if form == "list" else BUY]


func every_button() -> Array[Button]:
	var out: Array[Button] = []
	for side: int in [BUY, OWN]:
		out.append_array(lists[side].buttons)
		out.append_array(feet[side].buttons)
	return out


func find(id: String) -> Button:
	for b: Button in every_button():
		if b.get_meta("id") == id:
			return b
	return null


func show_view(v: Dictionary, keep_focus: bool) -> void:
	_view = v
	var held: String = ""
	for b: Button in every_button():
		if b.has_focus():
			held = b.get_meta("id")
	_title.text = Texts.say("UI_TRADE_HEAD", {"percent": int(v["market"]["cattle"]["level"]) / 100})
	_news.text = game.last_lines(2) if not (game.play.feed[game.viewer] as Array).is_empty() else Texts.say("UI_TRADE_HELLO")
	for side: int in [BUY, OWN]:
		_fill(side)
	if not keep_focus:
		return
	for id: String in [_want, held, "bid_go", "list_go", _row_id(BUY, current[BUY]), "trade_close"]:
		var b: Button = find(id)
		if b != null:
			b.grab_focus()
			break
	_want = ""


func _row_id(side: int, cow: int) -> String:
	return ("cow:%d" if side == BUY else "own:%d") % cow


func _cows(side: int) -> Array:
	return _view["offers"] if side == BUY else _view["me"]["cows"]


func _cow(side: int, id: int) -> Dictionary:
	for cow: Dictionary in _cows(side):
		if int(cow["id"]) == id:
			return cow
	return {}


## Kühe, für die die Knöpfe gelten: die angekreuzten, sonst die gewählte.
func _targets(side: int) -> Array:
	return ticked[side] if not (ticked[side] as Array).is_empty() else [current[side]] if current[side] >= 0 else []


func _fill(side: int) -> void:
	var list: Page = lists[side]
	var place: int = _rows[side].find(current[side])
	_rows[side] = _sorted(side)
	ticked[side] = ticked[side].filter(func(id: int) -> bool: return _rows[side].has(id))
	if not _rows[side].has(current[side]):
		current[side] = -1 if _rows[side].is_empty() else _rows[side][clampi(place, 0, _rows[side].size() - 1)]
		if form == ("bid" if side == BUY else "list"):
			form = ""
	list.clear()
	for c: Node in heads[side].get_children():
		heads[side].remove_child(c)
		c.queue_free()
	if side == BUY and form == "bid":
		_fill_bid(list)
	elif side == OWN and form == "list":
		_fill_list(list)
	else:
		_fill_heads(side)
		if _rows[side].is_empty():
			list.text(Texts.say("UI_TRADE_NO_OFFER" if side == BUY else "UI_TRADE_NO_COW"))
		for id: int in _rows[side]:
			_add_row(side, _cow(side, id))
	_fill_foot(side)


# --- Listen -----------------------------------------------------------------------------------------

func _middle(cow: Dictionary, aspect: String) -> int:
	if cow.has(aspect):
		return int(cow[aspect]) * 2
	var span: Dictionary = (cow["spans"] if cow.has("spans") else cow["info"]["spans"])[aspect]
	return int(span["from"]) + int(span["to"])


func _sort_value(side: int, cow: Dictionary, column: String) -> Variant:
	match column:
		"age", "milk", "health":
			return _middle(cow, column)
		"price":
			return int(cow["ask"]) if side == BUY else int(cow.get("day_price", 0))
	return _cell(side, cow, column).to_lower()


func _sorted(side: int) -> Array:
	var column: String = order[side][0]
	var cows: Array = _cows(side).duplicate()
	cows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var x: Variant = _sort_value(side, a, column)
		var y: Variant = _sort_value(side, b, column)
		if x == y:
			return int(a["id"]) < int(b["id"])
		return x < y if order[side][1] else x > y)
	return cows.map(func(c: Dictionary) -> int: return c["id"])


func _cell(side: int, cow: Dictionary, column: String) -> String:
	match column:
		"name":
			return cow["name"]
		"age", "milk", "health":
			if cow.has(column):
				return Words.years(cow[column]) if column == "age" else str(cow[column])
			return Words.span(column, (cow["spans"] if side == BUY else cow["info"]["spans"])[column])
		"seller":
			return Words.seller(_view, cow)
		"state":
			return Texts.say("UI_STATE_NEW" if not cow["revealed"] else "UI_STATE_LISTED" if not (cow["sale"] as Dictionary).is_empty() else "UI_STATE_CALF" if not cow["adult"] else "UI_STATE_HOME")
	if side == BUY:
		return Texts.say("UI_STATE_GONE") if cow["blocked"] else Texts.money(cow["ask"], "SHORT")
	return Texts.money(cow["day_price"], "SHORT") if cow.has("day_price") else "?"


func _fill_heads(side: int) -> void:
	var gap := Control.new()
	gap.custom_minimum_size.x = 76
	heads[side].add_child(gap)
	for c: Array in COLUMNS[side]:
		var on: bool = order[side][0] == c[0]
		var b: Button = lists[side].button(heads[side], "sort%d:%s" % [side, c[0]], Texts.say("UI_COLUMN_" + str(c[0]).to_upper()) + ((" ▲" if order[side][1] else " ▼") if on else ""),
			Texts.say("UI_SORT_HINT"), "", _sort_by.bind(side, c[0]), "Chosen" if on else "Button")
		b.add_theme_font_size_override("font_size", 12)
		b.clip_text = true
		b.custom_minimum_size.x = c[1]
		if int(c[1]) == 0:
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var bar := Control.new()
	bar.custom_minimum_size.x = 14
	heads[side].add_child(bar)


func _sort_by(side: int, column: String) -> void:
	order[side] = [column, not order[side][1] if order[side][0] == column else not column in ["milk", "health"]]
	game.refresh()


func _add_row(side: int, cow: Dictionary) -> void:
	var id: int = cow["id"]
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 3)
	lists[side]._list.add_child(line)
	var on: bool = ticked[side].has(id)
	lists[side].button(line, "tick%d:%d" % [side, id], "☑" if on else "☐", Texts.say("UI_TICK_HINT"), "", _tick.bind(side, id), "Chosen" if on else "Button").custom_minimum_size.x = 28
	var b: Button = lists[side].button(line, _row_id(side, id), "", Texts.say("UI_ROW_HINT" if side == BUY else "UI_ROW_OWN_HINT"), "", _press_row.bind(side, id), _row_look(side, id))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 34
	b.focus_entered.connect(_choose.bind(side, id))
	var cells := HBoxContainer.new()
	cells.set_anchors_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = 5
	cells.offset_right = -5
	cells.add_theme_constant_override("separation", 3)
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(cells)
	var picture: TextureRect = Look.picture(CowsPage.picture(cow))
	picture.custom_minimum_size = Vector2(36, 26)
	picture.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cells.add_child(picture)
	for c: Array in COLUMNS[side]:
		var l: Label = Look.label(_cell(side, cow, c[0]), Look.SMALL, _cell_color(side, cow, c[0]), "bold" if c[0] in ["name", "price"] else "text")
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.custom_minimum_size.x = c[1]
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if int(c[1]) == 0 else Control.SIZE_FILL
		cells.add_child(l)


func _row_look(side: int, id: int) -> String:
	return "Chosen" if current[side] == id else "Button"


## Rot = nur behauptet, grün = selbst gesehen.
func _cell_color(side: int, cow: Dictionary, column: String) -> Color:
	if side == BUY and column in ["age", "milk", "health"]:
		return Look.RED if cow["spans"][column]["said"] else Look.GREEN if cow["looked"] else Look.INK
	return Look.INK


func _choose(side: int, id: int) -> void:
	if current[side] == id:
		return
	var old: Button = find(_row_id(side, current[side]))
	current[side] = id
	if old != null:
		old.theme_type_variation = "Button"
	find(_row_id(side, id)).theme_type_variation = "Chosen"
	_fill_foot(side)


## Zeile gedrückt: gleich zum wichtigsten Knopf darunter.
func _press_row(side: int, id: int) -> void:
	_choose(side, id)
	find("buy" if side == BUY else "to_market").grab_focus()


func _tick(side: int, id: int) -> void:
	if ticked[side].has(id):
		ticked[side].erase(id)
	else:
		ticked[side].append(id)
	game.refresh()


# --- Fußzeilen --------------------------------------------------------------------------------------

func _fill_foot(side: int) -> void:
	var foot: Page = feet[side]
	foot.clear()
	var cow: Dictionary = _cow(side, current[side])
	if side == BUY:
		_foot_buy(foot, cow)
	else:
		_foot_own(foot, cow)


func _foot_buy(foot: Page, cow: Dictionary) -> void:
	if form != "bid":
		var f: Container = foot.flow()
		var ids: Array = _targets(BUY)
		var sum: int = ids.reduce(func(s: int, id: int) -> int: return s + int(_cow(BUY, id)["ask"]), 0)
		var none: String = Texts.say("UI_TRADE_PICK") if ids.is_empty() else ""
		_action(f, "buy", Texts.say("UI_TRADE_BUY" if ids.size() < 2 else "UI_TRADE_BUY_MANY", {"n": ids.size(), "money": sum}), Texts.say("UI_TRADE_BUY_HINT"), {"type": "buy_cows", "cows": ids.duplicate()}, none, "Main")
		if cow.is_empty():
			foot.button(f, "bid", Texts.say("UI_TRADE_BID"), "", none, func() -> void: pass)
		else:
			foot.button(f, "bid", Texts.say("UI_TRADE_BID"), Texts.say("UI_TRADE_BID_HINT", {"cow": cow["name"]}), game.reason_for({"type": "bid_cow", "cow": cow["id"], "amount": 1}), _open_form.bind("bid"))
		_action(f, "look", Texts.say("UI_TRADE_LOOK"), Texts.say("UI_TRADE_LOOK_HINT", {"days": game.data["rules"]["work"]["look"]}), {"type": "look", "cow": current[BUY]}, none)
		foot.button(f, "trade_close", Texts.say("UI_TRADE_CLOSE"), Texts.say("UI_BACK_HINT"), "", game.back)
	if cow.is_empty():
		return
	foot.text(Words.cow_title(cow) + ". " + Texts.say("UI_WEIGHT", {"n": cow["weight"]}) + ". " + Texts.say("UI_OFFER_FROM", {"seller": Words.seller(_view, cow), "money": cow["ask"]}), Look.INK)
	var said: Array = ["age", "milk", "health"].filter(func(a: String) -> bool: return cow["spans"][a]["said"])
	if not said.is_empty():
		foot.text(Texts.say("UI_SAID", {"list": ", ".join(said.map(func(a: String) -> String: return Texts.say("UI_COLUMN_" + a.to_upper())))}), Look.RED)
	var told: String = Texts.say("UI_ADMITS", {"list": Words.quirks(cow["told"])}) if not (cow["told"] as Array).is_empty() else Texts.say("UI_ADMITS_NONE")
	var found: Array = cow["found"].filter(func(id: String) -> bool: return not cow["told"].has(id))
	if not found.is_empty():
		told += " " + Texts.say("UI_FOUND", {"list": Words.quirks(found)})
	if cow["spans"].has("temper"):
		told += " " + Texts.say("UI_TEMPER", {"span": Words.span("temper", cow["spans"]["temper"])})
	foot.text(told + " " + Texts.say("UI_GUESS", {"money": Words.guess(game.data, _view, cow)}))


func _foot_own(foot: Page, cow: Dictionary) -> void:
	if form != "list":
		var f: Container = foot.flow()
		var ids: Array = _targets(OWN)
		var none: String = Texts.say("UI_TRADE_PICK") if ids.is_empty() else ""
		var known: Array = ids.map(func(id: int) -> Dictionary: return _cow(OWN, id)).filter(func(c: Dictionary) -> bool: return c["revealed"])
		var sum: int = Trade.day_prices(game.data, _view, known).reduce(func(s: int, p: int) -> int: return s + p, 0)
		_action(f, "to_market", Texts.say("UI_TRADE_SELL" if ids.size() < 2 else "UI_TRADE_SELL_MANY", {"n": ids.size(), "money": sum}), Texts.say("UI_TRADE_SELL_HINT"), {"type": "sell_cows", "cows": ids.duplicate()}, none, "Main")
		var listed: bool = not cow.is_empty() and not (cow.get("sale", {}) as Dictionary).is_empty()
		if listed:
			_action(f, "unlist", Texts.say("UI_TRADE_UNLIST"), Texts.say("UI_TRADE_UNLIST_HINT"), {"type": "unlist_cow", "cow": cow["id"]}, "")
		foot.button(f, "list", Texts.say("UI_TRADE_RELIST" if listed else "UI_TRADE_LIST"), Texts.say("UI_TRADE_LIST_HINT"), none if cow.is_empty() else "" if cow["revealed"] else Texts.reason("cow_too_new"), _open_form.bind("list"))
	if cow.is_empty():
		return
	foot.text(Words.cow_title(cow), Look.INK)
	for line: Variant in CowsPage.lines(cow):
		foot.text(line[0] if typeof(line) == TYPE_ARRAY else line, line[1] if typeof(line) == TYPE_ARRAY else Look.SOFT)


func _action(into: Container, id: String, label: String, hint: String, move: Dictionary, reason: String, kind: String = "Button") -> void:
	var page_of: Page = feet[OWN if id in ["to_market", "unlist"] else BUY]
	page_of.button(into, id, label, hint, reason if reason != "" else game.reason_for(move), _do.bind(move), kind)


func _do(move: Dictionary) -> void:
	var side: int = OWN if move["type"] in ["sell_cows", "list_cow", "unlist_cow"] else BUY
	form = ""
	if move["type"] in ["buy_cows", "sell_cows"]:
		ticked[side] = []
	elif move["type"] == "bid_cow":
		_want = "buy"
	game.act(move)
	if move["type"] in ["buy_cows", "sell_cows"] or (move["type"] == "bid_cow" and not game.play.view(game.viewer)["offers"].any(func(o: Dictionary) -> bool: return o["id"] == move["cow"])):
		# Zurück in die Liste, sonst kauft ein zweiter Druck gleich die nächste Kuh.
		var place: int = _rows[side].find(current[side])
		var left: Array = _rows[side].filter(func(id: int) -> bool: return id != int(move.get("cow", -1)) and not (move.get("cows", []) as Array).has(id))
		current[side] = -1 if left.is_empty() else left[clampi(place, 0, left.size() - 1)]
		_want = _row_id(side, current[side])


# --- Formulare --------------------------------------------------------------------------------------

func _open_form(kind: String) -> void:
	form = kind
	page().amounts.clear()
	_want = "bid_go" if kind == "bid" else "list_go"
	game.refresh()


func _close_form() -> void:
	_want = "bid" if form == "bid" else "list"
	form = ""
	game.refresh()


func _fill_bid(list: Page) -> void:
	var cow: Dictionary = _cow(BUY, current[BUY])
	var most: int = mini(int(cow["ask"]) - 1, _view["me"]["money"])
	list.head(Texts.say("UI_BID_HEAD", {"cow": cow["name"], "seller": Words.seller(_view, cow)}))
	list.text(Texts.say("UI_BID_TEXT", {"money": cow["ask"]}))
	var amount: int = list.stepper("bid", 1, most, int(cow["ask"]) * 88 / 100)
	var f: Container = list.flow()
	list.button(f, "bid_go", Texts.say("UI_BID_GO", {"money": amount}), Texts.say("UI_BID_GO_HINT"), game.reason_for({"type": "bid_cow", "cow": cow["id"], "amount": amount}), _do.bind({"type": "bid_cow", "cow": cow["id"], "amount": amount}), "Main")
	list.button(f, "form_close", Texts.say("UI_BACK"), Texts.say("UI_BACK_HINT"), "", _close_form)


func _fill_list(list: Page) -> void:
	var cow: Dictionary = _cow(OWN, current[OWN])
	var sale: Dictionary = cow["sale"]
	list.head(Texts.say("UI_LIST_HEAD", {"cow": cow["name"]}))
	list.text(Texts.say("UI_LIST_PRICE"))
	var price: int = list.stepper("price", 1, game.data["rules"]["cow_trade"]["price_max"], sale.get("price", int(cow["value"]) * 11 / 10))
	list.text(Texts.say("UI_LIST_FLOOR"))
	var least: int = list.stepper("floor", 1, price, sale.get("floor", int(cow["value"]) * 9 / 10))
	var told: Array = []
	if not (cow["quirks"] as Array).is_empty():
		list.text(Texts.say("UI_TELL_TEXT"))
		var tells: Container = list.flow()
		for q: String in cow["quirks"]:
			var hidden: bool = list.amounts.get("hide:" + q, 1 if not sale.is_empty() and not sale["told"].has(q) else 0) == 1
			if not hidden:
				told.append(q)
			list.button(tells, "tell:" + q, Texts.say("UI_TELL_NO" if hidden else "UI_TELL_YES", {"quirk": "QUIRK_" + q.to_upper()}), Texts.say("UI_TELL_HINT"), "", list.set_amount.bind("hide:" + q, 0 if hidden else 1), "Button" if hidden else "Chosen")
	var f: Container = list.flow()
	var move: Dictionary = {"type": "list_cow", "cow": cow["id"], "price": price, "floor": least, "told": told}
	list.button(f, "list_go", Texts.say("UI_LIST_GO", {"money": price}), Texts.say("UI_LIST_GO_HINT"), game.reason_for(move), _do.bind(move), "Main")
	list.button(f, "form_close", Texts.say("UI_BACK"), Texts.say("UI_BACK_HINT"), "", _close_form)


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
	var key: String = page().focused_id().get_slice(":", 0)
	page().shift(key if page().limits.has(key) else "bid" if form == "bid" else "price", BIG_STEP if up else -BIG_STEP)


func quick_buy() -> void:
	var b: Button = find("buy")
	if b != null:
		b.pressed.emit()


func show_hint(b: Button) -> void:
	_reason.text = b.get_meta("reason", "")
	_reason.visible = _reason.text != ""
	_hint.text = b.get_meta("hint", "")
