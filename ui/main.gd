extends Control
## Wurzel der Bedienung: Startbild, Spiel und die Blätter darüber (Menü, Hilfe, Abschluss, Endstand, Gerät weitergeben).

const Loader := preload("res://io/data_loader.gd")
const Saves := preload("res://io/saves.gd")
const Texts := preload("res://io/texts.gd")
const Core := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const Match := preload("res://ui/match.gd")
const Play := preload("res://ui/game.gd")
const Map := preload("res://ui/map.gd")
const Sheet := preload("res://ui/sheet.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")
const Words := preload("res://ui/words.gd")

const EPOCH: String = "res://data/lehnszeit"
const NAME_MAX: int = 22
const SEED_MAX: int = 999999
const TERMS: Array[String] = ["START", "KEYS", "TURN", "DAYS", "SEASONS", "TITHE", "CORVEE", "RENT", "FAVOR", "REPUTATION", "SCHEFFEL", "FUDER", "KANNE", "MONEY", "PRICES", "SOIL", "MANURE", "HAY",
	"LABOR", "MARKET", "LOOK", "HAGGLE", "QUICK", "QUIRK", "LIE", "NEAR", "SETTLE", "SHIRT", "BUST", "SCORE"]
const HAGGLE_TERMS: Array[String] = ["HAGGLE", "LIE", "NEAR"]
const TAB_TERM: Dictionary = {"fields": "SOIL", "cows": "HAY", "goods": "PRICES", "people": "CORVEE", "market": "MARKET", "near": "SHIRT"}

var data: Dictionary
var game: Play
var sheet: Sheet
var sheet_name: String = ""
var setup: Dictionary = {}
var _backdrop: Map
var _term: String = "START"
var _message: String = ""
var _shown_round: int = -1
var _dirty: bool = false
var _from: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Look.theme()
	_add_pad_buttons()
	get_window().min_size = Vector2i(1024, 576)
	get_window().size_changed.connect(_fit)
	_fit()
	var loaded: Dictionary = Loader.load_epoch(EPOCH)
	Texts.setup(loaded["texts"])
	if not loaded["ok"]:
		for e: Dictionary in loaded["errors"]:
			add_child(Look.label(Texts.say(e["key"], e["args"]), Look.HEAD, Color.WHITE))
		return
	data = loaded["data"]
	_new_setup()
	show_start()


## Ohne diese beiden kennt Godot am Controller nur die Richtungen.
static func _add_pad_buttons() -> void:
	for pair: Array in [["ui_accept", JOY_BUTTON_A], ["ui_cancel", JOY_BUTTON_B]]:
		var e := InputEventJoypadButton.new()
		e.button_index = pair[1]
		if not InputMap.action_has_event(pair[0], e):
			InputMap.action_add_event(pair[0], e)


## Die Bedienung ist für 1280 × 720 gezeichnet und wächst in Viertelschritten mit dem Fenster.
func _fit() -> void:
	var window: Window = get_window()
	var room: float = minf(window.size.x / 1280.0, window.size.y / 720.0)
	window.content_scale_factor = maxf(floorf(room * 4.0) / 4.0, 0.75)


# --- Blätter ----------------------------------------------------------------------------------------

func _open(name: String, title: String, wide: Vector2, two_columns: bool = false, dim: float = 0.45) -> void:
	_drop_sheet()
	sheet_name = name
	sheet = Sheet.new(title, wide, two_columns, func() -> void: _dirty = true, dim)
	sheet.cancelled.connect(_on_cancel)
	add_child(sheet)
	_lock(true)
	_fill()
	sheet.page.restore("", 0)


func _drop_sheet() -> void:
	if sheet != null:
		remove_child(sheet)
		sheet.queue_free()
	sheet = null
	sheet_name = ""


func close() -> void:
	_drop_sheet()
	_message = ""
	_lock(false)
	if game != null:
		game._want_focus = true
		game.refresh()


func _lock(on: bool) -> void:
	if game != null:
		game.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if on else Control.FOCUS_BEHAVIOR_INHERITED
		game.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if on else Control.MOUSE_BEHAVIOR_INHERITED


func _process(_delta: float) -> void:
	if _dirty and sheet != null:
		_dirty = false
		var id: String = sheet.page.focused_id()
		var index: int = sheet.page.focused_index()
		_fill()
		if index >= 0:
			sheet.page.restore(id, index)


func _fill() -> void:
	sheet.page.clear()
	if sheet.side != null:
		sheet.side.clear()
	match sheet_name:
		"start":
			_fill_start()
		"menu":
			_fill_menu()
		"save", "load":
			_fill_slots(sheet_name == "save")
		"help":
			_fill_help()
		"report":
			_fill_report()
		"over":
			_fill_over()
		"handover":
			_fill_handover()


func _button(id: String, label: String, action: Callable, hint: String = "", reason: String = "", kind: String = "Button", into: Container = null) -> Button:
	return sheet.page.button(into if into != null else sheet.page.flow(), id, label, hint, reason, action, kind)


func _on_cancel() -> void:
	match sheet_name:
		"menu":
			close()
		"help", "save", "load":
			_step_back()
		"report":
			_report_read()


func _step_back() -> void:
	match _from:
		"start":
			show_start()
		"menu":
			show_menu()
		_:
			close()


func _on_wants(what: String) -> void:
	match what:
		"menu":
			show_menu()
		"help":
			show_help("")
		"report":
			show_report()
		"handover":
			_open("handover", Texts.say("UI_HANDOVER_HEAD"), Vector2(560, 260), false, 1.0)


func _input(event: InputEvent) -> void:
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	if key and event.keycode == KEY_F11:
		var w: Window = get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	elif (key and event.keycode == KEY_F1) or (event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y):
		if sheet_name in ["", "start", "menu"]:
			get_viewport().set_input_as_handled()
			show_help(sheet_name)
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START and sheet_name == "" and game != null:
		get_viewport().set_input_as_handled()
		show_menu()


# --- Startbild --------------------------------------------------------------------------------------

func _new_setup() -> void:
	setup = {"count": 4, "seed": randi_range(1, SEED_MAX), "seats": []}
	var names: Array = data["names"]["farms"]
	var characters: Array = data["character_list"]
	for i: int in int(data["rules"]["game"]["farms_max"]):
		setup["seats"].append({"name": names[i % names.size()], "who": "human" if i == 0 else characters[(i - 1) % characters.size()]})


func show_start() -> void:
	if game != null:
		game.queue_free()
		game = null
	if _backdrop == null:
		_backdrop = Map.new()
		_backdrop.covered = Vector4(0, 0, 0, 0)
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_backdrop)
		move_child(_backdrop, 0)
	_from = ""
	_open("start", Texts.say("GAME_NAME"), Vector2(860, 660), false, 0.25)


func _fill_start() -> void:
	var page: Sheet.Page = sheet.page
	page.text(Texts.say("UI_START_TEXT"))
	var top: Container = page.flow()
	_button("go", Texts.say("UI_START_GO"), start_new, Texts.say("UI_START_GO_HINT"), _setup_reason(), "Main", top)
	_button("load", Texts.say("UI_LOAD"), show_slots.bind(false, "start"), "", "", "Button", top)
	_button("help", Texts.say("UI_HELP"), show_help.bind("start"), "", "", "Button", top)
	_button("quit", Texts.say("UI_QUIT"), get_tree().quit, "", "", "Button", top)
	if _message != "":
		page.text(_message, Look.RED, Look.TEXT)
	var limits: Dictionary = data["rules"]["game"]
	var f: Container = page.card(null, Texts.say("UI_START_COUNT", {"n": setup["count"]}))
	for n: int in range(int(limits["farms_min"]), int(limits["farms_max"]) + 1):
		_button("count:%d" % n, str(n), _set_setup.bind("count", n), Texts.say("UI_START_COUNT_HINT"), "", "Chosen" if n == int(setup["count"]) else "Button", f)
	f = page.card(null, Texts.say("UI_START_SEED", {"n": setup["seed"]}))
	_button("seed:new", Texts.say("UI_START_ROLL"), func() -> void: _set_setup("seed", randi_range(1, SEED_MAX)), Texts.say("UI_START_SEED_HINT"), "", "Button", f)
	for by: int in [-1000, -100, -10, -1, 1, 10, 100, 1000]:
		_button("seed:%+d" % by, "%+d" % by, func() -> void: _set_setup("seed", clampi(int(setup["seed"]) + by, 1, SEED_MAX)), Texts.say("UI_START_SEED_HINT"), "", "Button", f)
	for i: int in int(setup["count"]):
		var seat: Dictionary = setup["seats"][i]
		f = page.card(Art.swatch(i, 4), Texts.say("UI_START_SEAT", {"n": i + 1}))
		var edit := LineEdit.new()
		edit.text = seat["name"]
		edit.max_length = NAME_MAX
		edit.custom_minimum_size.x = 230
		edit.set_meta("id", "edit:%d" % i)
		edit.text_changed.connect(func(text: String) -> void: seat["name"] = text)
		f.add_child(edit)
		_button("name:%d" % i, Texts.say("UI_START_NAME"), _next_name.bind(i), Texts.say("UI_START_NAME_HINT"), "", "Button", f)
		_button("who:%d" % i, Texts.say("UI_START_HUMAN") if seat["who"] == "human" else Texts.say("CHARACTER_" + str(seat["who"]).to_upper()), _next_who.bind(i),
			Texts.say("UI_START_WHO_HINT") + "\n" + Texts.say("UI_WHO_" + str(seat["who"]).to_upper()), "", "Main" if seat["who"] == "human" else "Button", f)


func _set_setup(key: String, value: int) -> void:
	setup[key] = value
	_dirty = true


func _next_name(i: int) -> void:
	var names: Array = data["names"]["farms"]
	var seats: Array = setup["seats"].slice(0, setup["count"])
	var taken: Array = seats.map(func(s: Dictionary) -> String: return s["name"])
	var at: int = names.find(setup["seats"][i]["name"])
	for k: int in names.size():
		var name: String = names[(at + 1 + k) % names.size()]
		if not taken.has(name):
			setup["seats"][i]["name"] = name
			break
	_dirty = true


func _next_who(i: int) -> void:
	var kinds: Array = ["human"] + data["character_list"]
	setup["seats"][i]["who"] = kinds[(kinds.find(setup["seats"][i]["who"]) + 1) % kinds.size()]
	_dirty = true


func _setup_reason() -> String:
	var seats: Array = setup["seats"].slice(0, setup["count"])
	return "" if seats.any(func(s: Dictionary) -> bool: return s["who"] == "human") else Texts.say("UI_START_NOBODY")


func config() -> Dictionary:
	var farms: Array = []
	for i: int in int(setup["count"]):
		var seat: Dictionary = setup["seats"][i]
		var name: String = str(seat["name"]).strip_edges().left(NAME_MAX)
		var human: bool = seat["who"] == "human"
		farms.append({"name": name if name != "" else Texts.say("UI_START_SEAT", {"n": i + 1}), "control": "human" if human else "rule", "character": "" if human else seat["who"], "shirt": i})
	return {"seed": setup["seed"], "farms": farms}


func start_new() -> void:
	var made: Dictionary = Core.create(data, config())
	if not made["ok"]:
		_message = Texts.reason(made["reason"])
		_dirty = true
		return
	_begin(Match.start(data, Session.for_game(made["game"])))


func _begin(play: Match) -> void:
	_drop_sheet()
	_message = ""
	if game != null:
		game.queue_free()
	if _backdrop != null:
		_backdrop.queue_free()
		_backdrop = null
	game = Play.new(play)
	game.wants.connect(_on_wants)
	add_child(game)
	move_child(game, 0)


# --- Menü und Spielstände ---------------------------------------------------------------------------

func show_menu() -> void:
	_from = ""
	_open("menu", Texts.say("UI_MENU"), Vector2(420, 330))


func _fill_menu() -> void:
	_button("continue", Texts.say("UI_CONTINUE"), close, "", "", "Main")
	_button("save", Texts.say("UI_SAVE"), show_slots.bind(true, "menu"))
	_button("load", Texts.say("UI_LOAD"), show_slots.bind(false, "menu"))
	_button("help", Texts.say("UI_HELP"), show_help.bind("menu"))
	_button("to_start", Texts.say("UI_TO_START"), show_start, Texts.say("UI_TO_START_HINT"))
	_button("quit", Texts.say("UI_QUIT"), get_tree().quit, Texts.say("UI_TO_START_HINT"))


func show_slots(saving: bool, from: String) -> void:
	_from = from
	_message = ""
	_open("save" if saving else "load", Texts.say("UI_SAVE" if saving else "UI_LOAD"), Vector2(660, 520))


func _fill_slots(saving: bool) -> void:
	_button("back", Texts.say("UI_BACK"), _step_back)
	if _message != "":
		sheet.page.text(_message, Look.RED, Look.TEXT)
	for slot: String in Saves.SLOTS:
		if saving and slot == "auto":
			continue
		var got: Dictionary = Saves.read(slot)
		var label: String = Texts.say("UI_SLOT_AUTO") if slot == "auto" else Texts.say("UI_SLOT", {"n": slot})
		var line: String = Texts.say("UI_SLOT_EMPTY") if got["reason"] == "save_missing" else Texts.reason(got["reason"])
		if got["ok"]:
			line = Texts.say("UI_SLOT_LINE", {"farm": got["title"]["farm"], "round": int(got["title"]["round"]) + 1, "rounds": got["title"]["rounds"], "date": got["date"]})
		var f: Container = sheet.page.card(null, label, [line])
		if saving:
			_button("slot:" + slot, Texts.say("UI_SAVE_HERE" if not got["ok"] else "UI_SAVE_OVER"), save_to.bind(slot, true), "", "", "Button", f)
		else:
			_button("slot:" + slot, Texts.say("UI_LOAD_THIS"), load_from.bind(slot), "", "" if got["ok"] else line, "Button", f)


func save_to(slot: String, report: bool) -> void:
	var v: Dictionary = game.play.view(maxi(game.viewer, 0))
	var reason: String = Saves.write(slot, {"farm": v["me"]["name"], "round": v["round"], "rounds": v["rounds"]}, game.play.to_data())
	if report:
		_message = Texts.say("UI_SAVED") if reason == "" else Texts.reason(reason)
		_dirty = true


func load_from(slot: String) -> void:
	var got: Dictionary = Saves.read(slot)
	var made: Dictionary = Match.from_data(data, got["match"]) if got["ok"] else got
	if not made["ok"]:
		_message = Texts.reason(made["reason"])
		_dirty = true
		return
	_begin(made["match"])


# --- Hilfe ------------------------------------------------------------------------------------------

func show_help(from: String) -> void:
	_from = from
	_term = "START" if game == null else TAB_TERM[game.tab]
	_open("help", Texts.say("UI_HELP"), Vector2(940, 600), true)
	sheet.page.find("term:" + _term).grab_focus()


func _fill_help() -> void:
	_button("back", Texts.say("UI_BACK"), _step_back, "", "", "Main")
	for term: String in TERMS:
		if term in HAGGLE_TERMS and not Play.HAGGLING:
			continue
		var b: Button = _button("term:" + term, Texts.say("HELP_%s_HEAD" % term), _show_term.bind(term), "", "", "Button")
		b.focus_entered.connect(_show_term.bind(term))
		b.mouse_entered.connect(_show_term.bind(term))
	_show_term(_term)


func _show_term(term: String) -> void:
	_term = term
	sheet.side.clear()
	sheet.side.head(Texts.say("HELP_%s_HEAD" % term))
	sheet.side.text(Texts.say("HELP_%s_TEXT" % term), Look.INK, Look.TEXT)


# --- Abschluss und Ende -----------------------------------------------------------------------------

func show_report() -> void:
	var report: Dictionary = game.play.reports[game.viewer]
	if report.is_empty():
		_after_report()
		return
	_open("report", Texts.say("UI_REPORT_HEAD", {"season": "SEASON_%d" % (int(report["round"]) % 4), "year": int(report["round"]) / 4 + 1}), Vector2(1160, 620), true)


func _fill_report() -> void:
	var report: Dictionary = game.play.reports[game.viewer]
	var page: Sheet.Page = sheet.page
	_button("next", Texts.say("UI_NEXT"), _report_read, "", "", "Main")
	page.head(Texts.say("UI_REPORT_WHAT"))
	var before: Dictionary = report["before"]
	var after: Dictionary = report["after"]
	_change(Texts.say("UI_MONEY"), before["money"], after["money"], true)
	for good: String in data["goods_list"]:
		if (before["stock"] as Dictionary).has(good):
			_change(Words.good(good), before["stock"][good], after["stock"][good])
	for key: String in ["cows", "plots", "manure", "reputation", "favor"]:
		_change(Texts.say("UI_CHANGE_" + key.to_upper()), before[key], after[key])
	sheet.side.head(Texts.say("UI_REPORT_WHY"))
	var news: Array = []
	for e: Dictionary in report["lines"]:
		if str(e["key"]).begins_with("NEWS_"):
			news.append(e)
			continue
		sheet.side.text("· " + Words.event(e), Look.INK)
	var v: Dictionary = game.play.view(game.viewer)
	if v["phase"] == "play":
		sheet.side.head(Texts.say("UI_REPORT_NEWS"))
		for e: Dictionary in news:
			sheet.side.text("· " + Words.event(e), Look.INK)
		sheet.side.text("· " + Texts.say("WEATHER_" + str(v["weather"]).to_upper()), Look.INK)
		if not (v["rumour"] as Dictionary).is_empty():
			sheet.side.text("· " + Words.rumour(v["rumour"]), Look.INK)


func _change(name: String, before: int, after: int, money: bool = false) -> void:
	var line := HBoxContainer.new()
	var by: int = after - before
	line.add_child(Look.label(name, Look.SMALL, Look.INK, "bold"))
	var values: Label = Look.label("%s → %s" % [Texts.money(before) if money else str(before), Texts.money(after) if money else str(after)] if by != 0 else (Texts.money(after) if money else str(after)), Look.SMALL)
	values.size_flags_stretch_ratio = 3.2
	line.add_child(values)
	var delta: Label = Look.label("" if by == 0 else Words.signed_money(by) if money else "%+d" % by, Look.SMALL, Look.GREEN if by > 0 else Look.RED, "bold")
	delta.size_flags_stretch_ratio = 1.8
	line.add_child(delta)
	sheet.page._list.add_child(line)


func _report_read() -> void:
	game.play.reports[game.viewer] = {}
	_after_report()


func _after_report() -> void:
	if game.play.is_over():
		_open("over", Texts.say("UI_OVER_HEAD"), Vector2(980, 620))
		return
	close()
	var round_: int = game.play.view(game.viewer)["round"]
	if round_ != _shown_round:
		_shown_round = round_
		save_to("auto", false)


func _fill_over() -> void:
	_button("again", Texts.say("UI_TO_START"), show_start, "", "", "Main")
	var v: Dictionary = game.play.view(game.viewer)
	var place: int = 0
	for entry: Array in v["ranking"]:
		place += 1
		var farm: Dictionary = v["farms"][entry[1]]
		sheet.page.card(Art.swatch(farm["shirt"], farm["shirt_check"]), Texts.say("UI_OVER_LINE", {"rank": place, "farm": farm["name"], "score": entry[0]}), [
			Texts.say("UI_NEAR_LINE", {"plots": int(farm["fields"]) + int(farm["meadows"]), "cows": farm["cows"], "hands": farm["hands"], "reputation": farm["reputation"]}) if farm["alive"] else Texts.say("UI_NEAR_GONE")])
	sheet.page.text(Texts.say("UI_OVER_TEXT"))


func _fill_handover() -> void:
	var who: int = game.play.actor()
	var name: String = game.play.view(who)["me"]["name"]
	sheet.page.text(Texts.say("UI_HANDOVER_TEXT", {"farm": name}), Look.INK, Look.HEAD)
	_button("seat", Texts.say("UI_HANDOVER_GO", {"farm": name}), func() -> void:
		game.take_seat(who)
		close(), "", "", "Main")


## Alle Knöpfe, die gerade erreichbar sind. Für Tests und Bildschirmfotos.
func every_button() -> Array[Button]:
	if sheet != null:
		return sheet.page.buttons
	return game.every_button() if game != null else ([] as Array[Button])
