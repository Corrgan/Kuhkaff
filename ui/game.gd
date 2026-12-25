extends Control
## Spielbildschirm: Leiste oben, Karte, Seiten rechts, Meldungen unten links. Schickt nur Züge und zeigt nur die Sicht des eigenen Hofs.

const Match := preload("res://ui/match.gd")
const Map := preload("res://ui/map.gd")
const Page := preload("res://ui/page.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")
const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")
const FieldsPage := preload("res://ui/pages/fields.gd")
const CowsPage := preload("res://ui/pages/cows.gd")
const GoodsPage := preload("res://ui/pages/goods.gd")
const PeoplePage := preload("res://ui/pages/people.gd")
const NearPage := preload("res://ui/pages/near.gd")
const TradeWindow := preload("res://ui/trade_window.gd")
const BailiffWindow := preload("res://ui/bailiff_window.gd")

const TABS: Array[String] = ["fields", "cows", "goods", "people", "market", "near"]
const PANEL: float = 500.0
const TOP: float = 46.0
const FEED_LINES: int = 5
const IDLE_MSEC: int = 45000

signal wants(what: String)

var play: Match
var data: Dictionary
var viewer: int = -1
var tab: String = "fields"
var sub: Array = []
var _before_market: String = "fields"
var page: Page
var map: Map
var trade: TradeWindow
var bailiff: BailiffWindow
## Der eigene Zug läuft, Seiten und Knöpfe sind da.
var awake: bool = false
var idle_msec: int = IDLE_MSEC
var _view: Dictionary = {}
var _bar: HBoxContainer
var _tabs: HBoxContainer
var _tab_buttons: Array[Button] = []
var _side: PanelContainer
var _hint: Label
var _reason: Label
var _end: Button
var _feed_box: PanelContainer
var _feed: Label
var _busy: PanelContainer
var _sure: bool = false
var _last_input: int = 0
var _sayings: Array = []
var _dirty: bool = false
var _want_focus: bool = true


func _init(new_match: Match) -> void:
	play = new_match
	data = play.data
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	map = Map.new()
	add_child(map)
	map.picked.connect(_on_map)
	_build_top()
	_build_side()
	_build_feed()
	trade = TradeWindow.new(self)
	add_child(trade)
	bailiff = BailiffWindow.new(self)
	add_child(bailiff)
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/sprueche.json")):
		if (s["epoche"] as Array).has("alle") or (s["epoche"] as Array).has(data["rules"]["id"]):
			_sayings.append(s["text"])
	_sayings.shuffle()
	_show_side(false)


func _build_top() -> void:
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", Look.box(Look.PAPER, Look.WOOD, 2, 5))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.custom_minimum_size.y = TOP
	add_child(top)
	_bar = HBoxContainer.new()
	_bar.add_theme_constant_override("separation", 16)
	top.add_child(_bar)


func _build_side() -> void:
	_side = PanelContainer.new()
	_side.add_theme_stylebox_override("panel", Look.box(Look.PAPER, Look.WOOD, 3, 7))
	_side.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	_side.offset_left = -PANEL
	_side.offset_top = TOP
	add_child(_side)
	var box := VBoxContainer.new()
	_side.add_child(box)
	_tabs = HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 3)
	box.add_child(_tabs)
	for name: String in TABS:
		var b := Button.new()
		b.text = Texts.say("UI_TAB_" + name.to_upper())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("id", "tab:" + name)
		b.set_meta("hint", Texts.say("UI_TAB_HINT"))
		b.set_meta("reason", "")
		b.pressed.connect(show_tab.bind(name))
		b.focus_entered.connect(_show_hint.bind(b))
		_tabs.add_child(b)
		_tab_buttons.append(b)
	page = Page.new(refresh)
	page.hinted.connect(_show_hint)
	box.add_child(page)
	var line := ColorRect.new()
	line.color = Look.WOOD
	line.custom_minimum_size.y = 2
	box.add_child(line)
	var foot := HBoxContainer.new()
	foot.custom_minimum_size.y = 84
	box.add_child(foot)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 1)
	foot.add_child(words)
	_reason = Look.label("", Look.SMALL, Look.RED, "bold")
	_hint = Look.label("", Look.SMALL, Look.SOFT)
	words.add_child(_reason)
	words.add_child(_hint)
	_end = Button.new()
	_end.theme_type_variation = "Main"
	_end.custom_minimum_size = Vector2(130, 0)
	_end.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_end.set_meta("id", "end_turn")
	_end.pressed.connect(_on_end)
	_end.focus_entered.connect(_show_hint.bind(_end))
	_end.mouse_entered.connect(_show_hint.bind(_end))
	foot.add_child(_end)


func _build_feed() -> void:
	_feed_box = PanelContainer.new()
	_feed_box.add_theme_stylebox_override("panel", Look.box(Color(Look.PAPER_LIGHT, 0.93), Look.WOOD, 2, 8))
	_feed_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_feed_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_feed_box.offset_left = 10
	_feed_box.offset_bottom = -10
	_feed_box.custom_minimum_size.x = 440
	_feed_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_feed_box)
	_feed = Look.label("", Look.SMALL)
	_feed_box.add_child(_feed)
	_busy = PanelContainer.new()
	_busy.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_busy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l: Label = Look.label(Texts.say("UI_BUSY"), Look.HEAD, Look.INK, "bold")
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	_busy.add_child(l)
	add_child(_busy)


# --- Ablauf -----------------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED:
		return
	if play.is_over():
		if _view.is_empty() or _view["phase"] != "over":
			viewer = play.humans[0] if viewer < 0 else viewer
			refresh_now()
			_show_side(false)
			wants.emit("report")
		return
	var who: int = play.actor()
	if who < 0:
		_show_side(false)
		play.advance()
		return
	if who != viewer:
		_show_side(false)
		if play.humans.size() > 1:
			wants.emit("handover")
			return
		take_seat(who)
	elif not awake:
		_show_side(true)
	if not (play.reports[viewer] as Dictionary).is_empty():
		wants.emit("report")
		return
	if _dirty:
		refresh_now()
	if not trade.visible and not bailiff.visible and not _sayings.is_empty() and Time.get_ticks_msec() - _last_input > idle_msec:
		_last_input = Time.get_ticks_msec()
		chatter()


## Ein Mensch setzt sich ans Gerät. Erst ab jetzt darf seine Sicht aufs Bild.
func take_seat(who: int) -> void:
	viewer = who
	bailiff.close()
	sub = []
	page.amounts.clear()
	_want_focus = true
	_last_input = Time.get_ticks_msec()
	_show_side(true)


func _show_side(on: bool) -> void:
	if on and not awake:
		_dirty = true
		_want_focus = true
	awake = on
	_arrange()
	_busy.visible = not on and not play.is_over()


## Der Viehmarkt ist ein eigenes Fenster über der ganzen Karte, alles andere steht rechts am Rand.
func _arrange() -> void:
	trade.visible = awake and tab == "market"
	_side.visible = awake and tab != "market"
	_feed_box.visible = _side.visible


## Einer der Nachbarn wird ungeduldig.
func chatter() -> void:
	var slots: Array = []
	var slot: int = 0
	for i: int in (_view["farms"] as Array).size():
		if i == viewer:
			continue
		if _view["farms"][i]["alive"]:
			slots.append("farm:%d" % slot)
		slot += 1
	if slots.is_empty():
		return
	map.say(slots[randi() % slots.size()], _sayings[0])
	_sayings.push_back(_sayings.pop_front())


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
		_last_input = Time.get_ticks_msec()


func _unhandled_input(event: InputEvent) -> void:
	if focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED or not awake:
		return
	if bailiff.visible:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			bailiff.step_back()
		elif (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_I) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X):
			bailiff.toggle_why()
		return
	var number: int = -1
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_K and trade.visible:
			trade.quick_buy()
		number = event.keycode - KEY_1 if event.keycode >= KEY_1 and event.keycode <= KEY_6 else -1
		if event.keycode == KEY_Q or event.keycode == KEY_E:
			number = posmod(TABS.find(tab) + (1 if event.keycode == KEY_E else -1), TABS.size())
	elif event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
		number = posmod(TABS.find(tab) + (1 if event.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1), TABS.size())
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_X and trade.visible:
		trade.quick_buy()
	if number >= 0:
		show_tab(TABS[number])
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if trade.visible:
			if not trade.step_back():
				back()
		elif sub.is_empty():
			wants.emit("menu")
		else:
			back()


func _on_map(role: String) -> void:
	if viewer < 0 or not _side.visible:
		return
	if TABS.has(role):
		show_tab(role)
	elif role.begins_with("farm:"):
		var others: Array = range(_view["farms"].size()).filter(func(i: int) -> bool: return i != viewer)
		tab = "near"
		open(["herd", others[int(role.get_slice(":", 1))]])


func show_tab(name: String) -> void:
	if name == "market":
		_before_market = tab if tab != "market" else _before_market
		trade.open()
	tab = name
	sub = []
	page.amounts.clear()
	page.scroll_vertical = 0
	map.look_at(name)
	_arrange()
	_want_focus = true
	refresh()


func open(where: Array) -> void:
	sub = where
	page.amounts.clear()
	page.scroll_vertical = 0
	_want_focus = true
	refresh()


func back() -> void:
	if trade.visible:
		show_tab(_before_market)
	else:
		open([])


## Öffnet das Handelsfenster gleich bei einer eigenen Kuh.
func sell_cow(id: int) -> void:
	show_tab("market")
	trade.open(TradeWindow.OWN, id)


# --- Züge -------------------------------------------------------------------------------------------

func _full(move: Dictionary) -> Dictionary:
	return move.merged({"farm": viewer}, true)


func reason_for(move: Dictionary) -> String:
	var key: String = play.check(_full(move))
	return "" if key == "" else Texts.reason(key)


func move_button(into: Container, id: String, label: String, hint: String, move: Dictionary, kind: String = "Button") -> Button:
	var b: Button = page.button(into, id, label, hint, reason_for(move), act.bind(move), kind)
	b.set_meta("move", _full(move))
	return b


## Ein Knopf für viele gleiche Handgriffe. Macht so viele, wie gehen.
func bulk_button(into: Container, id: String, label: String, moves: Array) -> void:
	var able: Array = moves.filter(func(m: Dictionary) -> bool: return play.check(_full(m)) == "")
	var reason: String = ""
	if able.is_empty():
		reason = Texts.reason("already_done") if moves.is_empty() else reason_for(moves[-1])
		for m: Dictionary in moves:
			if play.check(_full(m)) in ["no_days", "no_seed"]:
				reason = reason_for(m)
	page.button(into, id, label, Texts.say("UI_BULK_HINT"), reason, func() -> void:
		for m: Dictionary in able:
			if play.check(_full(m)) == "":
				act(m))


func act(move: Dictionary) -> bool:
	var got: Dictionary = play.submit(_full(move))
	if not got["ok"]:
		_reason.text = Texts.reason(got["reason"])
		return false
	_sure = false
	map.hush()
	if move["type"] in ["buy_good", "sell_good"]:
		sub = []
		page.amounts.clear()
		page.scroll_vertical = 0
		_want_focus = true
	refresh()
	return true


## Beim ersten Druck wird gewarnt, wenn noch etwas offen ist, das Geld oder Vieh kostet.
func _on_end() -> void:
	if reason_for({"type": "end_turn"}) != "":
		_show_hint(_end)
		return
	if not _sure and not _open_work().is_empty():
		_sure = true
		_refresh_end()
		_show_hint(_end)
		return
	if bailiff_waits():
		visit_bailiff()
		return
	act({"type": "end_turn"})


## Zu Martini lässt der Vogt keinen gehen, ohne dass er ihm geantwortet hat.
func bailiff_waits() -> bool:
	var b: Dictionary = _view["bailiff"]
	return not b.is_empty() and b["answer"] == ""


func visit_bailiff() -> void:
	bailiff.open(_view)


## Zurück auf den Hof. Gewarnt wurde schon, der nächste Druck auf „Runde beenden“ gilt.
func leave_bailiff() -> void:
	bailiff.close()
	_sure = true
	_want_focus = true
	refresh()


func _open_work() -> Array:
	var me: Dictionary = _view["me"]
	var out: Array = []
	if me["corvee"] == "open":
		out.append(Texts.say("UI_OPEN_CORVEE"))
	var hungry: int = (me["cows"] as Array).filter(func(c: Dictionary) -> bool: return c["adult"] and not c["cared"]).size()
	if hungry > 0:
		out.append(Texts.say("UI_OPEN_COWS", {"n": hungry}))
	if int(_view["season"]) == 1:
		var ripe: int = (me["fields"] as Array).filter(func(f: Dictionary) -> bool: return f["crop"] != "" and not f["harvested"]).size()
		if ripe > 0:
			out.append(Texts.say("UI_OPEN_FIELDS", {"n": ripe}))
	if int(me["stock"]["milk"]) > 0:
		out.append(Texts.say("UI_OPEN_MILK", {"n": me["stock"]["milk"]}))
	return out


# --- Anzeige ----------------------------------------------------------------------------------------

## Baut im nächsten Bild neu auf. Sofort ginge nicht: Der gedrückte Knopf steckt noch in seinem eigenen Signal.
func refresh() -> void:
	_dirty = true


func refresh_now() -> void:
	_dirty = false
	_view = play.view(viewer)
	if bailiff.visible:
		return
	if trade.visible:
		_refresh_top()
		trade.show_view(_view, focus_behavior_recursive != Control.FOCUS_BEHAVIOR_DISABLED)
		return
	var id: String = page.focused_id()
	var index: int = page.focused_index()
	var focus: Control = get_viewport().gui_get_focus_owner()
	var on_page: bool = id != "" or focus == null or _want_focus
	page.clear()
	_fill_page()
	_refresh_tabs()
	_refresh_top()
	_refresh_end()
	_refresh_feed()
	map.show_view(_view)
	if on_page and focus_behavior_recursive != Control.FOCUS_BEHAVIOR_DISABLED:
		if _want_focus:
			page.first(not sub.is_empty())
		else:
			page.restore(id, index)
	_want_focus = false


func _fill_page() -> void:
	if not sub.is_empty():
		page.button(page.flow(), "back", Texts.say("UI_BACK"), Texts.say("UI_BACK_HINT"), "", back)
		match sub[0]:
			"trade":
				GoodsPage.trade(self, page, _view, sub[1], sub[2])
			"herd":
				NearPage.herd(self, page, _view, sub[1])
		return
	match tab:
		"fields":
			FieldsPage.build(self, page, _view)
		"cows":
			CowsPage.build(self, page, _view)
		"goods":
			GoodsPage.build(self, page, _view)
		"people":
			PeoplePage.build(self, page, _view)
		"near":
			NearPage.build(self, page, _view)


func _refresh_tabs() -> void:
	for i: int in TABS.size():
		_tab_buttons[i].theme_type_variation = "Chosen" if TABS[i] == tab else "Button"


func _refresh_top() -> void:
	for c: Node in _bar.get_children():
		_bar.remove_child(c)
		c.queue_free()
	var me: Dictionary = _view["me"]
	var own: Dictionary = _view["farms"][viewer]
	_bar.add_child(Look.picture(Art.swatch(own["shirt"], own["shirt_check"])))
	_fact(me["name"], "bold", Look.HEAD, true)
	_fact(Texts.say("UI_TOP_TIME", {"season": "SEASON_%d" % int(_view["season"]), "year": int(_view["year"]) + 1, "round": int(_view["round"]) + 1, "rounds": _view["rounds"]}))
	_fact(Texts.money(me["money"]), "bold", Look.HEAD)
	_fact(Texts.say("UI_TOP_DAYS", {"n": me["days"]}), "bold", Look.HEAD)
	_fact(Texts.say("UI_TOP_REPUTATION", {"n": me["reputation"]}))
	_fact(Texts.say("UI_TOP_FAVOR", {"n": me["favor"]}))
	for pair: Array in [["help", "UI_HELP"], ["menu", "UI_MENU"]]:
		var b := Button.new()
		b.text = Texts.say(pair[1])
		b.set_meta("id", pair[0])
		b.pressed.connect(wants.emit.bind(pair[0]))
		_bar.add_child(b)


func _fact(text: String, font: String = "text", font_size: int = Look.TEXT, wide: bool = false) -> void:
	var l: Label = Look.label(text, font_size, Look.INK, font)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL if wide else Control.SIZE_SHRINK_BEGIN
	if wide:
		l.clip_text = true
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar.add_child(l)


func _refresh_end() -> void:
	_end.text = Texts.say("UI_END_SURE" if _sure else "UI_END")
	var work: Array = _open_work()
	_end.set_meta("reason", reason_for({"type": "end_turn"}))
	_end.set_meta("hint", Texts.say("UI_END_OPEN", {"list": ", ".join(work)}) if not work.is_empty() else Texts.say("UI_END_HINT"))


func _refresh_feed() -> void:
	var lines: Array = [Texts.say("WEATHER_" + str(_view["weather"]).to_upper())]
	for e: Dictionary in (play.feed[viewer] as Array).slice(-FEED_LINES):
		lines.append(Words.event(e))
	_feed.text = "\n".join(lines)
	_feed_box.reset_size.call_deferred()


func last_lines(n: int) -> String:
	return "\n".join((play.feed[viewer] as Array).slice(-n).map(Words.event))


func _show_hint(b: Button) -> void:
	_reason.text = b.get_meta("reason", "")
	_reason.visible = _reason.text != ""
	_hint.text = b.get_meta("hint", "")


## Stand einer Zahl mit Schrittknöpfen. Für Tests.
func number(key: String) -> int:
	return (trade.page() if trade.visible else page).amounts.get(key, 0)


func every_button() -> Array[Button]:
	if bailiff.visible:
		return bailiff.buttons.duplicate()
	var out: Array[Button] = trade.every_button() if trade.visible else _tab_buttons + page.buttons + ([_end] as Array[Button])
	for c: Node in _bar.get_children():
		if c is Button:
			out.append(c)
	return out
