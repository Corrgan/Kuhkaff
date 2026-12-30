extends Control
## Wurzel der Bedienung: Startbild, Spiel und die Blätter darüber (Menü, Hilfe, Abschluss, Endstand, Gerät weitergeben).

const Sound := preload("res://ui/sound.gd")
const Loader := preload("res://io/data_loader.gd")
const Saves := preload("res://io/saves.gd")
const Texts := preload("res://io/texts.gd")
const Core := preload("res://core/game.gd")
const Family := preload("res://core/family.gd")
const Looks := preload("res://core/looks.gd")
const Talents := preload("res://core/talents.gd")
const Session := preload("res://control/session.gd")
const Match := preload("res://ui/match.gd")
const FieldsPage := preload("res://ui/pages/fields.gd")
const Play := preload("res://ui/game.gd")
const Map := preload("res://ui/map.gd")
const Sheet := preload("res://ui/sheet.gd")
const Look := preload("res://ui/look.gd")
const Pixel := preload("res://ui/pixel.gd")
const Pen := preload("res://ui/pen.gd")
const Pointer := preload("res://ui/pointer.gd")
const Art := preload("res://ui/art.gd")
const Words := preload("res://ui/words.gd")
const Journal := preload("res://io/journal.gd")
const Privacy := preload("res://io/privacy.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Rumble := preload("res://ui/rumble.gd")
const HelpPad := preload("res://ui/help_pad.gd")
const DebugOverlay := preload("res://ui/debug_overlay.gd")

const EPOCH: String = "res://data/lehnszeit"
const NAME_MAX: int = 22
const SEED_MAX: int = 999999
## Wettlauf: voreingestellter Betrag in Pfennig wie in tools/batch.gd und tools/play.gd, und das Höchste, was man einstellen kann.
const TARGET_START: int = 6000
const TARGET_MAX: int = 1200000
const TERMS: Array[String] = ["START", "KEYS", "TURN", "DAYS", "SEASONS", "TITHE", "CORVEE", "RENT", "BAILIFF", "FAVOR", "LAND", "REPUTATION", "SCHEFFEL", "FUDER", "KANNE", "MONEY", "PRICES", "SOIL", "MANURE", "HAY", "FODDER",
	"LABOR", "MARKET", "LOOK", "BID", "SELL", "QUIRK", "LIE", "SETTLE", "SHIRT", "NATURE", "BUST", "SCORE"]
## Welche Hilfe an welchem Platz aufgeht. Alle anderen Plätze sind Nachbarhöfe.
const PLACE_TERM: Dictionary = {"fields": "SOIL", "meadows": "HAY", "manure": "MANURE", "cows": "HAY", "hay": "FODDER", "goods": "PRICES", "people": "CORVEE", "market": "MARKET", "bailiff": "BAILIFF"}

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
## Zuletzt benutztes Eingabegerät samt Taste, für Bericht und Einblendung.
var device: String = "–"
## Menü, solange man nach dem Untergang nur zuschaut.
var _watch_menu: Button
var overlay: DebugOverlay
var _bug: Dictionary = {}
var _bug_note: String = ""
var _bug_path: String = ""
var _bug_from: String = ""


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = Look.theme()
	_add_pad_buttons()
	get_window().min_size = Vector2i(1024, 576)
	get_window().size_changed.connect(_fit)
	_fit()
	if not get_tree().node_added.is_connected(Pointer.mark):
		get_tree().node_added.connect(Pointer.mark)
	var loaded: Dictionary = Loader.load_epoch(EPOCH)
	Texts.setup(loaded["texts"])
	Settings.read()
	Journal.detailed = Settings.debug
	Journal.start("Kuhkaff %s, %s" % [Report.version(), OS.get_name()])
	if Settings.trouble != "":
		Journal.line(Settings.trouble)
	Rumble.enabled = Settings.vibration
	Sound.setup(self)
	Sound.enabled = Settings.sound
	Sound.volume = Settings.volume
	if not loaded["ok"]:
		for e: Dictionary in loaded["errors"]:
			add_child(Look.label(Texts.say(e["key"], e["args"]), Look.HEAD, Color.WHITE))
		return
	data = loaded["data"]
	_new_setup()
	_watch_menu = Button.new()
	_watch_menu.name = "WatchMenu"
	_watch_menu.theme = Pixel.theme()
	_watch_menu.text = Texts.say("UI_MENU")
	_watch_menu.focus_mode = Control.FOCUS_NONE
	_watch_menu.visible = false
	_watch_menu.pressed.connect(show_menu)
	add_child(_watch_menu)
	overlay = DebugOverlay.new(self)
	add_child(overlay)
	show_start()
	if Journal.crashed != "":
		_open("crash", Texts.say("UI_CRASH_HEAD"), Vector2(300, 130))


func _exit_tree() -> void:
	Sound.stop()
	Rumble.stop()
	Journal.stop()


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST]:
		Rumble.stop()
		if game != null:
			game.yard.pause()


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
	Pointer.fit(window.size)


## Spielen nur noch die Nachbarn, hört der Hof auf nichts mehr. Dann steht oben rechts ein Menüknopf.
func _show_watch_menu() -> void:
	_watch_menu.visible = sheet == null and game != null and game.visible and game.play.watching()
	if not _watch_menu.visible:
		return
	var window: Window = get_window()
	var unit: float = Sheet.zoom_for(window.size) / window.content_scale_factor
	_watch_menu.scale = Vector2(unit, unit)
	_watch_menu.position = Vector2(size.x - (_watch_menu.size.x + 4) * unit, 30 * unit)
	_watch_menu.move_to_front()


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
		game.refresh()


func _lock(on: bool) -> void:
	if game != null:
		if on:
			game.yard.pause()
		game.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if on else Control.FOCUS_BEHAVIOR_INHERITED
		game.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if on else Control.MOUSE_BEHAVIOR_INHERITED


func _process(_delta: float) -> void:
	Rumble.tick()
	_show_watch_menu()
	Sound.ambient(game.background() if game != null and game.visible else "")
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
		"person":
			_fill_person()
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
		"heir":
			_fill_heir()
		"handover":
			_fill_handover()
		"settings":
			_fill_settings()
		"news":
			_fill_news()
		"short":
			_fill_short()
		"crash":
			_fill_crash()
		"bug":
			_fill_bug()
		"bug_done":
			_fill_bug_done()


func _button(id: String, label: String, action: Callable, hint: String = "", reason: String = "", kind: String = "Button", into: Container = null) -> Button:
	return sheet.page.button(into if into != null else sheet.page.flow(), id, label, hint, reason, action, kind)


func _on_cancel() -> void:
	match sheet_name:
		"menu", "short":
			close()
		"help", "save", "load", "settings", "news":
			_step_back()
		"person":
			show_start()
		"bug", "bug_done":
			_bug_close()
		"crash":
			show_start()
		"report":
			_report_read()
		"heir":
			if _heir != 0:
				_drop_heir()
			else:
				show_menu()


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
		"heir":
			_heir = 0
			_open_heir()
		"news":
			_from = ""
			_open("news", Texts.say("UI_NEWS"), Vector2(360, 230))
		"short":
			_open("short", Texts.say("UI_SHORT_HEAD" if Words.short(data, game.play.view(game.viewer)) > 0 else "UI_LOST_HEAD"), Vector2(320, 240))
		"handover":
			_open("handover", Texts.say("UI_HANDOVER_HEAD"), Vector2(300, 110), false, 1.0)


func _input(event: InputEvent) -> void:
	var key: bool = event is InputEventKey and event.pressed and not event.echo
	_note_device(event)
	Rumble.note(event)
	# Kurz nach dem Vogt: Ein doppelter Druck soll weder die Warnung wegklicken noch den Abschluss.
	if game != null and Time.get_ticks_msec() < game.quiet_until and event.is_pressed() and (event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton):
		get_viewport().set_input_as_handled()
		return
	# Blätter, Vogt und Handel. Der Hof sagt selbst, was er tut.
	if sheet != null or (game != null and game.visible and game.away()):
		for pair: Array in [["ui_up", "menue_waehlen"], ["ui_down", "menue_waehlen"], ["ui_left", "menue_waehlen"], ["ui_right", "menue_waehlen"], ["ui_accept", "menue_bestaetigen"], ["ui_cancel", "menue_zurueck"]]:
			if event.is_action_pressed(pair[0], true):
				Sound.menu(pair[1])
	if sheet == null and game != null and game.visible and game.play.watching() and (key and event.keycode == KEY_ESCAPE or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START):
		get_viewport().set_input_as_handled()
		show_menu()
		return
	if key and event.keycode == KEY_F9:
		get_viewport().set_input_as_handled()
		report_bug()
		return
	if key and event.keycode == KEY_F3 and Settings.debug:
		overlay.visible = not overlay.visible
		return
	if key and event.keycode == KEY_F11:
		var w: Window = get_window()
		w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	elif (key and event.keycode == KEY_F1) or (sheet_name != "" and event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_Y):
		if sheet_name in ["", "start", "menu"]:
			get_viewport().set_input_as_handled()
			show_help(sheet_name)
	elif event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START and sheet_name == "" and game != null and game.away():
		# Auf dem Hof entscheidet erst das Loslassen: kurz ist das Menü, halten ist Feierabend.
		get_viewport().set_input_as_handled()
		show_menu()


# --- Das Geld reicht nicht --------------------------------------------------------------------------

func _fill_short() -> void:
	var v: Dictionary = game.play.view(game.viewer)
	var lost: Array = game.lost_work()
	var sow: Dictionary = Words.sowing(data, v)
	var seed: bool = lost.any(func(w: Dictionary) -> bool: return w["id"] == "seed")
	var buy: bool = seed and game.can_buy_seed()
	# Reicht das Geld nicht, führt das Blatt denselben Weg wie der Acker. {} = keiner.
	var way: Dictionary = FieldsPage.seed_way(game, v, sow) if seed and not buy else {}
	if way.get("reason", "") != "":
		way = {}
	# Reicht das Geld beim Abschluss nicht für das Essen, steht an seiner Zeile, was dann passiert. Im Winter kann es im Futter
	# stecken. Fehlt auch für Fälliges, sagt es der Block darunter schon.
	var meal: Dictionary = Words.meal(data, v, false)
	var starving: Array = []
	if not meal.is_empty() and Words.short(data, v) == 0 and int(v["me"]["money"]) < Words.due_sum(data, v) + int(meal["money"]):
		for id: String in ["food", "hay", "fodder"]:
			starving += lost.filter(func(w: Dictionary) -> bool: return w["id"] == id)
	for w: Dictionary in lost:
		if w["id"] == "sow":
			sheet.page.text(Texts.say("UI_LOST_SOW", {"n": sow["fits"]}))
		elif w["id"] == "seed":
			sheet.page.text(Texts.say("UI_LOST_SEED" if buy else "UI_LOST_SEED_NOTHING" if way.is_empty() else "UI_LOST_SEED_BROKE", {"n": sow["lack"], "good": "GOOD_" + str(sow["good"]).to_upper()}))
		else:
			var broke: String = " " + Texts.say("UI_LOST_NOTHING" if game.grain_way(w).is_empty() else "UI_LOST_BROKE") if game.grain_broke(w) else ""
			var then: String = " " + Texts.say("UI_SHORT_THEN") if not starving.is_empty() and w == starving[0] else ""
			sheet.page.text(w["text"] + "." + broke + then if w["id"] in ["food", "hay", "fodder"] else Texts.say("UI_LOST_" + str(w["id"]).to_upper()))
	# Knappe Tage lassen sich noch holen, solange ein Tagelöhner zu haben ist: derselbe Satz wie in „Das steht an“.
	if game.days_short() > 0:
		sheet.page.text(Texts.say("UI_OPEN_DAYS", {"n": game.days_short()}) + ".")
	if Words.short(data, v) > 0:
		var parts: Array = Words.due(data, v).map(func(p: Array) -> String: return Texts.say(p[0], {"money_text": Texts.money(p[1], "SHORT")}))
		sheet.page.text(Texts.say("UI_SHORT_DUE", {"money_text": Texts.money(Words.due_sum(data, v), "SHORT")}) + " (" + ", ".join(parts) + ")")
		sheet.page.text(Texts.say("UI_SHORT_HAVE", {"have": Texts.money(v["me"]["money"], "SHORT"), "money_text": Texts.money(Words.short(data, v), "SHORT")}))
		sheet.page.text(Texts.say("UI_SHORT_THEN"))
	# Nebeneinander, sonst rutscht der letzte Knopf aus dem Blatt.
	var row: Container = sheet.page.flow()
	if Words.short(data, v) > 0:
		_button("sell_more", Texts.say("UI_SHORT_SELL"), _sell_more, "", "", "Main", row)
	if buy:
		_button("buy_seed", Texts.say("UI_BUY_SEED", {"good": Words.good(sow["good"])}), func() -> void:
			close()
			game.buy_seed(), "", "", "Main", row)
	# Fehlt auch Geld für Fälliges, führt „Noch was verkaufen“ schon zum Speicher.
	if not way.is_empty() and not (way["id"] != "seed_cow" and Words.short(data, v) > 0):
		_button("seed_way", way["label"], func() -> void:
			close()
			game.yard.use("fields", way["id"]), "", "", "Main", row)
	# Die Saat hat oben ihren eigenen Knopf oder gar keinen Weg. Daneben nur, wenn noch anderes liegt und der Platz reicht.
	# Fürs Korn zu verkaufen steht dann auch schon da, und ohne etwas zu verkaufen gibt es fürs Essen keinen Weg.
	var selling: bool = not way.is_empty() or Words.short(data, v) > 0
	var rest: Array = lost.filter(func(w: Dictionary) -> bool: return w["id"] != "seed" and not (game.grain_broke(w) and (selling or w["id"] == "food" and game.grain_way(w).is_empty())))
	if not rest.is_empty() and not ((buy or not way.is_empty()) and Words.short(data, v) > 0):
		var first: Dictionary = {"id": "days", "place": "people"} if game.days_short() > 0 else rest[0]
		_button("go_work", Texts.say("UI_LOST_GO"), func() -> void:
			close()
			game.go_to_work(first), "", "", "Main", row)
	_button("end_anyway", Texts.say("UI_SHORT_END"), func() -> void:
		close()
		game.act({"type": "end_turn"}), "", "", "Button", row)


## Zum Speicher, gleich ins Verkaufen.
func _sell_more() -> void:
	close()
	game.go_sell()


# --- Startbild --------------------------------------------------------------------------------------

## Startwert und Ähnliches steht erst unter „Mehr“.
var _more: bool = false
## Welches Kind gerade gefragt ist, 0 = noch keines.
var _heir: int = 0
var _report_more: bool = false

## So viele Meldungen stehen auf der ersten Seite des Abschlusses.
const MARK := Vector2i(16, 16)
const REPORT_LINES: int = 6
const GOOD_ICONS: Dictionary = {"rye": "ui_roggen", "oats": "ui_hafer", "hay": "ui_heu", "milk": "ui_milch"}
const CHANGE_ICONS: Dictionary = {"cows": "ui_stall", "plots": "ui_acker", "manure": "ui_mist", "reputation": "ui_ansehen", "favor": "ui_gunst"}


func _new_setup() -> void:
	setup = {"count": 4, "seed": randi_range(1, SEED_MAX), "goal": "estate", "target": TARGET_START, "seats": []}
	var names: Array = data["names"]["farms"]
	var characters: Array = data["character_list"]
	for i: int in int(data["rules"]["game"]["farms_max"]):
		var figure: int = Family.figure_for(i)
		# ready: Dieser Mensch hat sich seine Figur schon ausgesucht.
		setup["seats"].append({"name": names[i % names.size()], "who": "human" if i == 0 else characters[(i - 1) % characters.size()],
			"figure": figure, "look": Looks.USUAL[figure], "shirt": i, "person": _any_name(figure), "nature": "", "ready": false})


## queue_free wirkt erst am Ende des Bildes, bis dahin darf sich die alte Partie nicht mehr melden.
func _drop_game() -> void:
	if game == null:
		return
	game.wants.disconnect(_on_wants)
	game.process_mode = Node.PROCESS_MODE_DISABLED
	game.queue_free()
	game = null


func show_start() -> void:
	_drop_game()
	if _backdrop == null:
		_backdrop = Map.new()
		_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_backdrop)
		move_child(_backdrop, 0)
	_from = ""
	_open("start", Texts.say("GAME_NAME"), Vector2(440, 230), false, 0.25)


func _fill_start() -> void:
	var page: Sheet.Page = sheet.page
	page.text(Texts.say("UI_TEST_BUILD"), Pen.STRAW)
	var top: Container = page.flow()
	_icon("go", "ui_glocke", Texts.say("UI_START_GO"), _next_person, Texts.say("UI_START_GO_HINT"), _setup_reason(), "Main", top)
	_button("load", Texts.say("UI_LOAD"), show_slots.bind(false, "start"), "", "", "Button", top)
	_button("help", Texts.say("UI_HELP"), show_help.bind("start"), "", "", "Button", top)
	_button("settings", Texts.say("UI_SETTINGS"), show_settings.bind("start"), "", "", "Button", top)
	_button("quit", Texts.say("UI_QUIT"), get_tree().quit, "", "", "Button", top)
	_button("mudder", Texts.say("UI_MUDDER_SHOW" if Settings.mudder else "UI_MUDDER_SKIP"), func() -> void:
		Settings.mudder = not Settings.mudder
		Settings.write()
		_dirty = true, Texts.say("UI_MUDDER_HINT"), "", "Button", top)
	if _message != "":
		page.text(_message, Look.RED)
	var limits: Dictionary = data["rules"]["game"]
	var f: Container = page.flow()
	f.add_child(Pixel.picture("ui_nachbarn"))
	for n: int in range(int(limits["farms_min"]), int(limits["farms_max"]) + 1):
		_button("count:%d" % n, str(n), _set_setup.bind("count", n), Texts.say("UI_START_COUNT_HINT"), "", "Chosen" if n == int(setup["count"]) else "Button", f)
	_button("more", Texts.say("UI_LESS" if _more else "UI_MORE"), func() -> void:
		_more = not _more
		_dirty = true, Texts.say("UI_MORE_HINT"), "", "Button", f)
	if _more:
		f = page.flow()
		f.add_child(Pixel.label(Texts.say("UI_START_SEED", {"n": setup["seed"]})))
		f.get_child(0).autowrap_mode = TextServer.AUTOWRAP_OFF
		f.get_child(0).size_flags_horizontal = Control.SIZE_FILL
		_button("seed:new", Texts.say("UI_START_ROLL"), func() -> void: _set_setup("seed", randi_range(1, SEED_MAX)), Texts.say("UI_START_SEED_HINT"), "", "Button", f)
		for by: int in [-1000, -100, -10, -1, 1, 10, 100, 1000]:
			_button("seed:%+d" % by, "%+d" % by, func() -> void: _set_setup("seed", clampi(int(setup["seed"]) + by, 1, SEED_MAX)), Texts.say("UI_START_SEED_HINT"), "", "Button", f)
	_fill_goal(page)
	var grid := GridContainer.new()
	grid.columns = 2
	page.add(grid)
	for i: int in int(setup["count"]):
		var seat: Dictionary = setup["seats"][i]
		var frame := PanelContainer.new()
		frame.theme_type_variation = "Card"
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(frame)
		f = HBoxContainer.new()
		frame.add_child(f)
		if seat["who"] == "human":
			var face: Button = _button("face:%d" % i, "", _open_person.bind(i), Texts.say("UI_START_FACE_HINT"), "", "Button", f)
			face.icon = Art.frame(Art.face(seat["figure"], seat["shirt"], 4, seat["look"]))
			# Schmaler Rand: Mit acht Menschen ist die Zeile bis zum Fensterrand voll.
			for state: String in ["normal", "hover", "pressed"]:
				face.add_theme_stylebox_override(state, Pixel.patch("ui_knopf", 2, 1))
		else:
			var cloth := TextureRect.new()
			cloth.texture = Art.swatch(seat["shirt"], 4, 14)
			cloth.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			f.add_child(cloth)
		var edit := LineEdit.new()
		edit.text = seat["name"]
		edit.max_length = NAME_MAX
		edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		edit.custom_minimum_size.x = 86
		edit.set_meta("id", "edit:%d" % i)
		edit.text_changed.connect(func(text: String) -> void: seat["name"] = text)
		f.add_child(edit)
		_button("name:%d" % i, Texts.say("UI_START_NAME"), _next_name.bind(i), Texts.say("UI_START_NAME_HINT"), "", "Button", f)
		var who: Button = _button("who:%d" % i, Texts.say("UI_START_HUMAN") if seat["who"] == "human" else Texts.say("CHARACTER_" + str(seat["who"]).to_upper()), _next_who.bind(i),
			Texts.say("UI_START_WHO_HINT") + "\n" + Texts.say("UI_WHO_" + str(seat["who"]).to_upper()), "", "Main" if seat["who"] == "human" else "Button", f)
		who.custom_minimum_size.x = 62
		who.clip_text = true


## Siegziel: ein Knopf je Ziel, darunter, was man dafür tun muss. Beim Wettlauf dazu der Betrag.
func _fill_goal(page: Sheet.Page) -> void:
	var f: Container = page.flow()
	f.add_child(Pixel.picture("ui_ansehen"))
	var cows: Dictionary = {"n": data["rules"]["score"]["breeder_cows"]}
	for type: String in Core.GOALS:
		var about: String = Texts.say("UI_GOAL_" + type.to_upper(), cows)
		_button("goal:" + type, Texts.say("GOAL_" + type.to_upper()), _set_setup.bind("goal", type), about, "", "Chosen" if type == setup["goal"] else "Button", f)
	if setup["goal"] != "race":
		page.text(Texts.say("UI_GOAL_" + str(setup["goal"]).to_upper(), cows))
		return
	# Der Betrag steht im Satz und die Schritte dahinter, sonst rutschen die Höfe aus dem Blatt.
	f = page.flow()
	f.add_child(Pixel.label(Texts.say("UI_GOAL_RACE_AT", {"money": setup["target"]})))
	f.get_child(0).autowrap_mode = TextServer.AUTOWRAP_OFF
	f.get_child(0).size_flags_horizontal = Control.SIZE_FILL
	for by: int in [-100, -10, 10, 100]:
		_button("target:%+d" % (by * 12), Texts.say("UI_STEP_GROSCHEN", {"n": "%+d" % by}), func() -> void: _set_setup("target", clampi(int(setup["target"]) + by * 12, 12, TARGET_MAX)),
			Texts.say("UI_GOAL_RACE"), "", "Button", f)


## Knopf mit Symbol davor.
func _icon(id: String, icon: String, label: String, action: Callable, hint: String = "", reason: String = "", kind: String = "Button", into: Container = null) -> Button:
	var out: Button = _button(id, label, action, hint, reason, kind, into)
	out.icon = Art.frame(icon)
	return out


## Zeichen auf gleich breitem Grund, ohne Zeichen bleibt der Platz leer: So stehen alle Wörter untereinander.
func _mark(icon: String) -> Texture2D:
	var out: Image = Image.create_empty(MARK.x, MARK.y, false, Image.FORMAT_RGBA8)
	if icon != "":
		var img: Image = Art.frame(icon).get_image()
		img.convert(Image.FORMAT_RGBA8)
		out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), (MARK - img.get_size()) / 2)
	return ImageTexture.create_from_image(out)


func _set_setup(key: String, value: Variant) -> void:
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


func _farm_name(i: int) -> String:
	var name: String = str(setup["seats"][i]["name"]).strip_edges().left(NAME_MAX)
	return name if name != "" else Texts.say("UI_START_SEAT", {"n": i + 1})


func config() -> Dictionary:
	var farms: Array = []
	for i: int in int(setup["count"]):
		var seat: Dictionary = setup["seats"][i]
		var human: bool = seat["who"] == "human"
		farms.append({"name": _farm_name(i), "control": "human" if human else "rule", "character": "" if human else seat["who"],
			"shirt": seat["shirt"], "figure": seat["figure"], "look": seat["look"], "person": seat["person"] if human else "", "nature": seat["nature"] if human else ""})
	var goal: Dictionary = {"type": setup["goal"], "target": setup["target"] if setup["goal"] == "race" else 0}
	return {"seed": setup["seed"], "farms": farms, "goal": goal, "debug": Settings.debug}


func start_new() -> void:
	# Eine neue Partie, und Mudder fängt vorn an.
	Settings.mudder_done = []
	Settings.write()
	var made: Dictionary = Session.start(data, config())
	if not made["ok"]:
		_message = Texts.reason(made["reason"])
		show_start()
		return
	_begin(Match.start(data, made["session"]))


# --- Wer spielt -------------------------------------------------------------------------------------

## Für welchen Platz das Blatt gerade offen ist.
var _person: int = 0

## Platz für die größte Gestalt mit Hut (27 x 34), vierfach.
const FIGURE_ROOM := Vector2(108, 136)
const FIGURE_ZOOM: int = 4
## Je zwei nebeneinander, sonst müsste man rollen. Der Bart steht hinten: Bei den Frauen fehlt er, und nichts daneben verrutscht.
const LOOK_ROWS: Array[Array] = [["hat", "beard"], ["hair", "hair_color"]]
## So breit steht dazwischen, was gewählt ist.
const LOOK_WIDE: int = 62


## Erst sucht sich jeder Mensch seine Figur aus, dann geht die Partie los.
func _next_person() -> void:
	var next: int = _waiting_human()
	if next < 0:
		start_new()
	else:
		_open_person(next)


## Der nächste Mensch, der noch nicht dran war. -1 = alle fertig.
func _waiting_human(but: int = -1) -> int:
	for i: int in int(setup["count"]):
		if i != but and setup["seats"][i]["who"] == "human" and not setup["seats"][i]["ready"]:
			return i
	return -1


func _open_person(i: int) -> void:
	_person = i
	_open("person", _farm_name(i), Vector2(440, 230), false, 0.25)
	# Wer nichts ändern will, drückt nur einmal.
	sheet.page.find("person_go").grab_focus()


func _fill_person() -> void:
	var seat: Dictionary = setup["seats"][_person]
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	sheet.page.add(columns)
	var room := CenterContainer.new()
	room.custom_minimum_size = FIGURE_ROOM
	columns.add_child(room)
	var look := TextureRect.new()
	look.texture = Art.frame(Art.farmer(seat["figure"], seat["shirt"], 4, seat["look"]))
	look.custom_minimum_size = look.texture.get_size() * FIGURE_ZOOM
	look.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	room.add_child(look)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 3)
	columns.add_child(right)
	var grid := GridContainer.new()
	grid.columns = 2
	right.add_child(grid)
	var row: Container = _person_row(grid, "UI_PERSON_NAME")
	_person_value(row, seat["person"], 96)
	_button("person_name", Texts.say("UI_START_NAME"), _next_first_name, Texts.say("UI_PERSON_NAME_HINT"), "", "Button", row)
	row = _person_row(grid, "UI_PERSON_FIGURE")
	_person_turn(row, "figure", Texts.say("UI_PERSON_FIGURE_AT", {"n": int(seat["figure"]) + 1, "all": Family.FIGURE_IS_FEMALE.size()}), _turn_figure)
	row = _person_row(grid, "UI_PERSON_SHIRT")
	for shirt: int in Art.SHIRTS:
		var wearer: int = _wearer(shirt)
		_button("shirt:%d" % shirt, "", _wear.bind(shirt), Texts.say("UI_PERSON_SWAP", {"farm": _farm_name(wearer)}) if wearer != _person and wearer < int(setup["count"]) else Texts.say("UI_PERSON_SHIRT_HINT"),
			"", "Chosen" if wearer == _person else "Button", row).icon = Art.swatch(shirt, 4, 14)
	for pair: Array in LOOK_ROWS:
		row = _person_row(grid, "UI_PERSON_" + str(pair[0]).to_upper())
		for part: String in pair:
			if Looks.choices(seat["figure"], part).size() < 2:
				continue
			if part != pair[0]:
				var head: Label = _person_head(row, "UI_PERSON_" + part.to_upper())
				head.custom_minimum_size.x = 50
				head.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			var now: String = seat["look"][part]
			_person_turn(row, part, Texts.say("UI_LOOK_" + (now if now != "" else "no_" + part).to_upper()), _turn_look.bind(part))
	var nature: Dictionary = Talents.nature_view(data, seat["nature"])
	row = _person_row(grid, "UI_PERSON_NATURE")
	_person_turn(row, "nature", Texts.say("TRAIT_" + str(nature["id"]).to_upper() if not nature.is_empty() else "UI_PERSON_NO_NATURE"), _turn_nature)
	# Die zwei Zeilen stehen auch leer da, damit beim Blättern nichts springt.
	var sides := VBoxContainer.new()
	sides.add_theme_constant_override("separation", 0)
	row.add_child(sides)
	var lines: Array = Words.nature(nature) if not nature.is_empty() else ["", ""]
	for i: int in 2:
		_person_line(sides, lines[i], [Pen.GOOD, Pen.WARN][i])
	_person_line(right, Texts.say("TRAIT_%s_TEXT" % str(nature["id"]).to_upper() if not nature.is_empty() else "UI_PERSON_NO_NATURE_TEXT"), Pen.LINEN)
	var low: Container = sheet.page.flow()
	_button("person_roll", Texts.say("UI_START_ROLL"), _roll_person, Texts.say("UI_PERSON_ROLL_HINT"), "", "Button", low)
	_button("person_back", Texts.say("UI_BACK"), show_start, "", "", "Button", low)
	_button("person_go", Texts.say("UI_PERSON_GO" if _waiting_human(_person) < 0 else "UI_NEXT"), func() -> void:
		seat["ready"] = true
		_next_person(), "", "", "Main", low)


## Zum Blättern: Knopf zurück, was gerade gewählt ist, Knopf vor. turn bekommt -1 oder 1 zuerst.
func _person_turn(row: Container, id: String, text: String, turn: Callable) -> void:
	var hint: String = Texts.say("UI_PERSON_%s_HINT" % id.to_upper())
	_button(id + ":-1", "", func() -> void: turn.call(-1), hint, "", "Button", row).icon = _arrow(true)
	_person_value(row, text, LOOK_WIDE)
	_button(id + ":+1", "", func() -> void: turn.call(1), hint, "", "Button", row).icon = _arrow(false)


func _person_head(into: Container, head: String) -> Label:
	return _person_line(into, Texts.say(head), Pen.SAND)


## Eine Zeile, die nie umbricht.
func _person_line(into: Container, text: String, color: Color) -> Label:
	var l: Label = Pixel.label(text, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.size_flags_horizontal = Control.SIZE_FILL
	into.add_child(l)
	return l


func _person_row(grid: Container, head: String) -> Container:
	_person_head(grid, head)
	var row := HBoxContainer.new()
	grid.add_child(row)
	return row


## Feste Breite, damit die Knöpfe daneben beim Blättern stehen bleiben.
func _person_value(row: Container, text: String, wide: int) -> void:
	var l: Label = Pixel.label(text)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.size_flags_horizontal = Control.SIZE_FILL
	l.custom_minimum_size.x = wide
	row.add_child(l)


func _arrow(back: bool) -> Texture2D:
	var img: Image = Art.frame("ui_pfeil").get_image().duplicate()
	if back:
		img.flip_x()
	return ImageTexture.create_from_image(img)


## Bewusst nicht der Zufall des Kerns: Der gehört zum Startwert.
func _any_name(figure: int) -> String:
	return Family.names_for(data, Family.FIGURE_IS_FEMALE[figure]).pick_random()


func _next_first_name() -> void:
	var seat: Dictionary = setup["seats"][_person]
	var names: Array = Family.names_for(data, Family.FIGURE_IS_FEMALE[seat["figure"]])
	seat["person"] = names[(names.find(seat["person"]) + 1) % names.size()]
	_dirty = true


func _turn_figure(by: int) -> void:
	_set_figure(posmod(int(setup["seats"][_person]["figure"]) + by, Family.FIGURE_IS_FEMALE.size()))
	_dirty = true


func _turn_look(by: int, part: String) -> void:
	var seat: Dictionary = setup["seats"][_person]
	var all: Array = Looks.choices(seat["figure"], part)
	seat["look"] = seat["look"].merged({part: all[posmod(all.find(seat["look"][part]) + by, all.size())]}, true)
	_dirty = true


## Vor der ersten und hinter der letzten steht „ohne“.
func _turn_nature(by: int) -> void:
	var seat: Dictionary = setup["seats"][_person]
	var all: Array = [""] + Talents.natures(data)
	seat["nature"] = all[posmod(all.find(seat["nature"]) + by, all.size())]
	_dirty = true


## Name und Aussehen bleiben, solange sie zur Gestalt passen.
func _set_figure(figure: int) -> void:
	var seat: Dictionary = setup["seats"][_person]
	seat["look"] = Looks.moved(seat["figure"], figure, seat["look"])
	seat["figure"] = figure
	if not Family.names_for(data, Family.FIGURE_IS_FEMALE[figure]).has(seat["person"]):
		seat["person"] = _any_name(figure)


## Wer dieses Hemd gerade trägt. An der Farbe erkennt man die Höfe, deshalb gibt es jede genau einmal.
func _wearer(shirt: int) -> int:
	return (setup["seats"] as Array).find_custom(func(s: Dictionary) -> bool: return int(s["shirt"]) == shirt)


func _wear(shirt: int) -> void:
	var seat: Dictionary = setup["seats"][_person]
	setup["seats"][_wearer(shirt)]["shirt"] = seat["shirt"]
	seat["shirt"] = shirt
	_dirty = true


## Das Hemd eines Mitspielers nimmt der Würfel keinem weg. Das geht nur mit Absicht. Die Eigenart lässt er stehen, sie ändert das Spiel.
func _roll_person() -> void:
	var seat: Dictionary = setup["seats"][_person]
	_set_figure(randi_range(0, Family.FIGURE_IS_FEMALE.size() - 1))
	seat["person"] = _any_name(seat["figure"])
	seat["look"] = {}
	for part: String in Looks.PARTS:
		seat["look"][part] = Looks.choices(seat["figure"], part).pick_random()
	_wear(range(Art.SHIRTS).filter(func(shirt: int) -> bool:
		var wearer: int = _wearer(shirt)
		return wearer == _person or wearer >= int(setup["count"]) or setup["seats"][wearer]["who"] != "human").pick_random())


func _begin(play: Match) -> void:
	_drop_sheet()
	_message = ""
	_drop_game()
	if _backdrop != null:
		_backdrop.queue_free()
		_backdrop = null
	play.journal_start()
	game = Play.new(play)
	game.wants.connect(_on_wants)
	add_child(game)
	overlay.move_to_front()
	move_child(game, 0)


# --- Menü und Spielstände ---------------------------------------------------------------------------

func show_menu() -> void:
	Rumble.stop()
	_from = ""
	_open("menu", Texts.say("UI_MENU"), Vector2(240, 226))


func _fill_menu() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	sheet.page.add(grid)
	for row: Array in [["continue", "ui_haken", "UI_CONTINUE", close, "", "Main"], ["news", "ui_glocke", "UI_NEWS", _show_news, "", "Button"], ["save", "", "UI_SAVE", show_slots.bind(true, "menu"), "", "Button"],
			["load", "", "UI_LOAD", show_slots.bind(false, "menu"), "", "Button"], ["help", "", "UI_HELP", show_help.bind("menu"), "", "Button"],
			["vibration", "", "UI_VIBRATION_ON" if Settings.vibration else "UI_VIBRATION_OFF", _switch_vibration, "UI_VIBRATION_HINT", "Button"], ["settings", "", "UI_SETTINGS", show_settings.bind("menu"), "", "Button"],
			["bug", "ui_warnung", "UI_BUG", report_bug, "UI_BUG_HINT", "Button"], ["to_start", "ui_hof", "UI_TO_START", show_start, "UI_TO_START_HINT", "Button"], ["quit", "", "UI_QUIT", get_tree().quit, "UI_TO_START_HINT", "Button"]]:
		var b: Button = _button(row[0], Texts.say(row[2]), row[3], Texts.say(row[4]) if row[4] != "" else "", "", row[5], grid)
		b.icon = _mark(row[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size.y = 20


func _show_news() -> void:
	_from = "menu"
	_open("news", Texts.say("UI_NEWS"), Vector2(360, 230))


func _fill_news() -> void:
	_button("back", Texts.say("UI_BACK"), _step_back, "", "", "Main")
	for line: String in game.news():
		sheet.page.text(line)


func _switch_vibration() -> void:
	Settings.vibration = not Settings.vibration
	Settings.write()
	Rumble.stop()
	Rumble.enabled = Settings.vibration
	Rumble.play("try")
	_dirty = true


func show_slots(saving: bool, from: String) -> void:
	_from = from
	_message = ""
	_open("save" if saving else "load", Texts.say("UI_SAVE" if saving else "UI_LOAD"), Vector2(320, 230))


func _fill_slots(saving: bool) -> void:
	_button("back", Texts.say("UI_BACK"), _step_back)
	if _message != "":
		sheet.page.text(_message, Look.GREEN if _message == Texts.say("UI_SAVED") else Look.RED, Look.TEXT)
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
	_term = "START" if game == null else PLACE_TERM.get(game.where(), "SHIRT")
	_open("help", Texts.say("UI_HELP"), Vector2(450, 262), true)
	sheet.page.find("term:" + _term).grab_focus()


func _fill_help() -> void:
	_button("back", Texts.say("UI_BACK"), _step_back, "", "", "Main")
	_button("mudder_again", Texts.say("UI_MUDDER_AGAIN"), func() -> void:
		Settings.mudder = true
		Settings.mudder_done = []
		Settings.write()
		_step_back(), Texts.say("UI_MUDDER_HINT"), "" if game != null and game.round_now() < 4 else Texts.say("UI_MUDDER_LATE"), "Button")
	for term: String in TERMS:
		var b: Button = _button("term:" + term, Texts.say("HELP_%s_HEAD" % term), _show_term.bind(term), "", "", "Button")
		b.focus_entered.connect(_show_term.bind(term))
		b.mouse_entered.connect(_show_term.bind(term))
	_show_term(_term)


func _show_term(term: String) -> void:
	_term = term
	sheet.side.clear()
	sheet.side.head(Texts.say("HELP_%s_HEAD" % term))
	if term == "KEYS":
		sheet.side.add(HelpPad.new())
	sheet.side.text(Texts.say("HELP_%s_TEXT" % term), Look.INK, Look.TEXT)


# --- Abschluss und Ende -----------------------------------------------------------------------------

func show_report() -> void:
	_report_more = false
	var report: Dictionary = game.play.reports[game.viewer]
	if report.is_empty():
		_after_report()
		return
	_open("report", Texts.say("UI_REPORT_HEAD", {"season": "SEASON_%d" % (int(report["round"]) % 4), "year": int(report["round"]) / 4 + 1}), Vector2(400, 250))


func _fill_report() -> void:
	var report: Dictionary = game.play.reports[game.viewer]
	var page: Sheet.Page = sheet.page
	var top: Container = page.flow()
	_button("next", Texts.say("UI_NEXT"), _report_read, "", "", "Main", top)
	var lines: Array = []
	var news: Array = []
	for e: Dictionary in _weighty_first(report["lines"], game.play.view(game.viewer)["me"]["name"]):
		if str(e["key"]).begins_with("NEWS_") and not (WEIGHTY.has(e["key"]) and e["args"].get("farm", "") == game.play.view(game.viewer)["me"]["name"]):
			news.append(Words.event(e))
			continue
		lines.append(Words.event(e))
	var v: Dictionary = game.play.view(game.viewer)
	if v["phase"] == "play":
		lines.append_array(news)
		lines.append(Texts.say("WEATHER_" + str(v["weather"]).to_upper()))
		if not (v["rumour"] as Dictionary).is_empty():
			lines.append(Words.rumour(v["rumour"]))
	if lines.size() > REPORT_LINES:
		_button("more", Texts.say("UI_REPORT_BACK" if _report_more else "UI_REPORT_MORE"), func() -> void:
			_report_more = not _report_more
			_dirty = true, "", "", "Button", top)
	_changes(page, report["before"], report["after"])
	_bill(page, report, v["me"]["name"])
	for line: String in lines.slice(REPORT_LINES) if _report_more else lines.slice(0, REPORT_LINES):
		page.text(line)


## Was am eigenen Hof schwer wiegt, in dieser Reihenfolge ganz nach vorn: Es darf nicht auf Seite 2 verschwinden.
const WEIGHTY: Array[String] = ["HEAD_DIED", "HEAD_DUE_COW", "HEIR_CHOSEN", "NEWS_HEIR", "NEWS_NEPHEW", "NEWS_NIECE", "CLOSE_FARM_LOST", "CLOSE_SEIZED",
	"CLOSE_FORCED_SALE", "CLOSE_LAND_FORCED", "CLOSE_EMERGENCY_SALE", "CLOSE_LAND_SOLD", "CLOSE_HUNGRY", "CLOSE_DEAD", "HEAD_BED", "HEAD_COUGH", "CLOSE_CALF", "CLOSE_BULL_CALF", "NEWS_CHILD", "CHILD_GROWN", "CHILD_LEARNED", "GAME_OVER_HORSE"]


## Liefert die Meldungen mit den gewichtigen vorn, den Rest wie gehabt. Nachrichten über andere Höfe bleiben hinten.
func _weighty_first(entries: Array, farm: String) -> Array:
	var front: Array = []
	var rest: Array = entries.duplicate()
	for key: String in WEIGHTY:
		for e: Dictionary in entries:
			if e["key"] == key and (e["args"] as Dictionary).get("farm", farm) == farm:
				front.append(e)
				rest.erase(e)
	return front + rest


## Wie aus dem Geld von vorher das von nachher wurde. Das Geld steht nie im Minus, und hier sieht man, warum.
func _bill(page: Sheet.Page, report: Dictionary, farm: String) -> void:
	var rows: Array = Words.money_bill(report, farm)
	if rows.is_empty():
		return
	var box := GridContainer.new()
	box.columns = 2
	page.add(box)
	for row: Array in rows:
		for part: int in 2:
			var l: Label = Pixel.label(Texts.say(row[0]) if part == 0 else (Texts.money(row[1], "SHORT") if row[2] else Words.signed_money(row[1])), Pen.LINEN)
			l.autowrap_mode = TextServer.AUTOWRAP_OFF
			if part == 1:
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			box.add_child(l)


## Was sich geändert hat, als Reihe aus Symbol und Zahl.
func _changes(page: Sheet.Page, before: Dictionary, after: Dictionary) -> void:
	var row := HFlowContainer.new()
	page.add(row)
	var chips: Array = [["ui_k_muenze", before["money"], after["money"], true]]
	for good: String in data["goods_list"]:
		if (before["stock"] as Dictionary).has(good):
			chips.append([GOOD_ICONS[good], before["stock"][good], after["stock"][good], false])
	for key: String in CHANGE_ICONS:
		chips.append([CHANGE_ICONS[key], before[key], after[key], false])
	for chip: Array in chips:
		var by: int = int(chip[2]) - int(chip[1])
		if by == 0:
			continue
		var frame := PanelContainer.new()
		frame.theme_type_variation = "Card"
		row.add_child(frame)
		var box := HBoxContainer.new()
		frame.add_child(box)
		box.add_child(Pixel.picture(chip[0]))
		var delta: Label = Pixel.label(Words.signed_money(by) if chip[3] else "%+d" % by, Color("#1f5646") if by > 0 else Pen.DEEP_RED)
		delta.autowrap_mode = TextServer.AUTOWRAP_OFF
		box.add_child(delta)


func _report_read() -> void:
	game.keep_coins(game.play.reports[game.viewer]["lines"])
	game.play.reports[game.viewer] = {}
	_after_report()


func _after_report() -> void:
	# Muss noch ein Gefallener ans Gerät, macht das Spiel selbst weiter.
	if game.play.is_over() and game.play.fallen() < 0:
		_open("over", Texts.say("UI_OVER_HEAD"), Vector2(380, 262))
		return
	close()
	if game.play.is_over():
		return
	var round_: int = game.play.view(game.viewer)["round"]
	if round_ != _shown_round:
		_shown_round = round_
		save_to("auto", false)


func _fill_over() -> void:
	_button("again", Texts.say("UI_TO_START"), show_start, "", "", "Main")
	var v: Dictionary = game.play.view(game.viewer)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 1)
	sheet.page.add(list)
	var place: int = 0
	for entry: Array in v["ranking"]:
		place += 1
		var farm: Dictionary = v["farms"][entry[1]]
		var frame := PanelContainer.new()
		# Flache Karten, damit acht Höfe ohne Rollen aufs Blatt passen.
		frame.add_theme_stylebox_override("panel", Pixel.patch("ui_leinen", 5, 1))
		list.add_child(frame)
		var row := HBoxContainer.new()
		frame.add_child(row)
		var rank: Label = Pixel.label("%d." % place, Pen.INK, true)
		rank.size_flags_horizontal = Control.SIZE_FILL
		rank.autowrap_mode = TextServer.AUTOWRAP_OFF
		rank.custom_minimum_size.x = 16
		row.add_child(rank)
		var cloth := TextureRect.new()
		cloth.texture = Art.swatch(farm["shirt"], farm["shirt_check"], 14)
		cloth.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		row.add_child(cloth)
		var name: Label = Pixel.label(farm["name"], Pen.INK)
		row.add_child(name)
		if farm["alive"]:
			for stat: Array in [["ui_acker", int(farm["fields"]) + int(farm["meadows"])], ["ui_stall", farm["cows"]], ["ui_ansehen", farm["reputation"]]]:
				row.add_child(Pixel.picture(stat[0]))
				var n: Label = Pixel.label(str(stat[1]), Pen.BROWN)
				n.autowrap_mode = TextServer.AUTOWRAP_OFF
				n.size_flags_horizontal = Control.SIZE_FILL
				n.custom_minimum_size.x = 14
				row.add_child(n)
		else:
			var gone: Label = Pixel.label(Texts.say("UI_OVER_GONE"), Pen.DEEP_RED)
			gone.autowrap_mode = TextServer.AUTOWRAP_OFF
			gone.size_flags_horizontal = Control.SIZE_FILL
			row.add_child(gone)
		var score: Label = Pixel.label(str(entry[0]), Pen.INK, true)
		score.autowrap_mode = TextServer.AUTOWRAP_OFF
		score.size_flags_horizontal = Control.SIZE_FILL
		score.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		score.custom_minimum_size.x = 44
		row.add_child(score)
	var goal: String = v["goal"]["type"]
	sheet.page.text(Texts.say("UI_OVER_TEXT" if goal == "estate" else "UI_OVER_TEXT_" + goal.to_upper(), {"n": data["rules"]["score"]["breeder_cows"]}))


## Wer führt den Hof weiter? Je Kind eine Karte mit Bild, Lehre und dem, was es mitbringt.
func _fill_heir() -> void:
	var family: Dictionary = game.play.view(game.viewer)["me"]["family"]
	var rules: Dictionary = data["rules"]["family"]
	sheet.page._list.add_theme_constant_override("separation", 3)
	var chosen: Array = family["children"].filter(func(k: Dictionary) -> bool: return int(k["id"]) == _heir)
	if not chosen.is_empty():
		_ask_heir(chosen[0])
		return
	var room: TextureRect = Pixel.picture("ui_titel_stube")
	sheet.page.add(room)
	var ask: Label = Pixel.label(Texts.say("UI_HEIR_ASK"), Pen.SAND)
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.page.add(ask)
	var hof: Dictionary = game.play.view(game.viewer)["me"].get("hof", {})
	if not hof.is_empty():
		var kept: int = int(hof["points"]) + (hof["talents"] as Array).reduce(func(sum: int, t: Dictionary) -> int: return sum + int(t["level"]), 0)
		var rest: Label = Pixel.label(Texts.say("UI_HEIR_HOF_ONE" if kept == 1 else "UI_HEIR_HOF", {"name": family["head"]["name"], "n": kept}), Pen.LINEN)
		rest.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sheet.page.add(rest)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	sheet.page.add(row)
	var kids: Array = _heirs(family["children"])
	for kid: Dictionary in kids:
		# Wer noch in der Lehre steckt, hat nichts gelernt. Wer keine hatte, kennt den Hof.
		var lead: String = "none" if kid["trade"] != "" else "home" if kid["learned"] == "" else kid["learned"]
		var id: int = kid["id"]
		var b: Button = sheet.page.button(row, "heir:%d" % id, "", Texts.say("UI_HEIR_HINT", {"name": kid["name"]}), "", func() -> void:
			_heir = id
			_open_heir())
		b.custom_minimum_size = Vector2(95 if kids.size() < 4 else 82, 130)
		_card(b)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 1)
		box.set_anchors_preset(Control.PRESET_FULL_RECT)
		box.offset_left = 4
		box.offset_right = -4
		box.offset_top = 4
		box.offset_bottom = -4
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(box)
		box.add_child(Pixel.picture(_face(kid)))
		var perk: Dictionary = {"percent": rules["lead_sell" if lead == "office" else "lead_discount"], "n": rules["lead_days"]}
		_card_line(box, kid["name"], Pen.INK, true)
		_card_line(box, Texts.say("UI_HEIR_FROM_" + lead.to_upper()) if kid["adult"] else Texts.say("UI_HEIR_BABY"), Pen.BROWN)
		var rule := ColorRect.new()
		rule.color = Pen.BROWN
		rule.custom_minimum_size.y = 1
		rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(rule)
		var sign: String = "ui_hof" if lead == "home" else "" if lead == "none" else "ui_stelle_" + lead
		if sign != "":
			var mark: TextureRect = Pixel.picture(sign)
			mark.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			box.add_child(mark)
		_card_line(box, Texts.say("UI_HEIR_PERK_" + lead.to_upper(), perk), Pen.INK)
	_button("heir_menu", Texts.say("UI_MENU"), show_menu, "", "", "Button")


## Eine Karte zum Wählen: matt, und hell, solange sie gewählt ist.
func _card(b: Button) -> void:
	var dull: StyleBox = Pixel.patch("ui_leinen_matt", 5, 3)
	var bright: StyleBox = Pixel.patch("ui_leinen", 5, 3)
	for state: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, dull)
	var light := func(on: bool) -> void:
		for state: String in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, bright if on else dull)
	b.focus_entered.connect(light.bind(true))
	b.focus_exited.connect(light.bind(false))


func _card_line(into: Container, text: String, color: Color, large: bool = false) -> void:
	var l: Label = Pixel.label(text, color, large)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	into.add_child(l)


## Erst die Erwachsenen mit Lehre, dann die ohne, dann die Kinder, jeweils die Älteren zuerst.
func _heirs(children: Array) -> Array:
	var out: Array = children.duplicate()
	var rank := func(k: Dictionary) -> int: return 2 if not k["adult"] else 0 if k["learned"] != "" else 1
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if rank.call(a) != rank.call(b):
			return rank.call(a) < rank.call(b)
		return int(a["rounds"]) > int(b["rounds"]) if int(a["rounds"]) != int(b["rounds"]) else int(a["id"]) < int(b["id"]))
	return out


static func _face(kid: Dictionary) -> String:
	if kid["adult"]:
		return "ui_kopf_tochter" if kid["female"] else "ui_kopf_sohn"
	return "ui_kopf_maedchen" if kid["female"] else "ui_kopf_junge"


## Die Wahl ist ein großes Blatt, die Rückfrage dazu ein kleines.
func _open_heir() -> void:
	_open("heir", Texts.say("UI_HEIR_HEAD"), Vector2(360, 276) if _heir == 0 else Vector2(200, 150))


## Die Übergabe lässt sich nicht zurücknehmen, deshalb erst die Rückfrage. Vorgewählt ist der Rückweg.
func _ask_heir(kid: Dictionary) -> void:
	sheet.page.add(Pixel.picture(_face(kid)))
	var ask: Label = Pixel.label(Texts.say("UI_HEIR_SURE", {"name": kid["name"]}), Pen.LINEN)
	ask.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sheet.page.add(ask)
	var row: Container = sheet.page.flow()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	_button("heir_no", Texts.say("UI_BACK"), _drop_heir, "", "", "Main", row)
	_button("heir_yes", Texts.say("UI_HEIR_GIVE"), func() -> void:
		var id: int = _heir
		_heir = 0
		close()
		game.act({"type": "choose_heir", "child": id}), "", "", "Button", row)


func _drop_heir() -> void:
	_heir = 0
	_open_heir()


func _fill_handover() -> void:
	var who: int = game.next_seat()
	var name: String = game.play.view(who)["me"]["name"]
	sheet.page.text(Texts.say("UI_HANDOVER_TEXT", {"farm": name}), Look.INK, Look.HEAD)
	_button("seat", Texts.say("UI_HANDOVER_GO", {"farm": name}), func() -> void:
		game.take_seat(who)
		close(), "", "", "Main")


# --- Einstellungen und Fehlerbericht ----------------------------------------------------------------

func show_settings(from: String) -> void:
	_from = from
	_open("settings", Texts.say("UI_SETTINGS"), Vector2(320, 180))


func _fill_settings() -> void:
	_button("back", Texts.say("UI_BACK"), _step_back, "", "", "Main")
	var f: Container = sheet.page.card(null, Texts.say("UI_DEBUG_ON" if Settings.debug else "UI_DEBUG_OFF"), [Texts.say("UI_DEBUG_TEXT")])
	_button("debug", Texts.say("UI_DEBUG_TURN_OFF" if Settings.debug else "UI_DEBUG_TURN_ON"), _switch_debug, "", "", "Button", f)
	var s: Container = sheet.page.card(null, Texts.say("UI_SOUND_ON", {"n": Settings.volume}) if Settings.sound else Texts.say("UI_SOUND_OFF"), [Texts.say("UI_SOUND_TEXT")])
	_button("sound", Texts.say("UI_SOUND_TURN_OFF" if Settings.sound else "UI_SOUND_TURN_ON"), _set_sound.bind(not Settings.sound, Settings.volume), "", "", "Button", s)
	if Settings.sound:
		_button("quieter", Texts.say("UI_SOUND_QUIETER"), _set_sound.bind(true, maxi(1, Settings.volume - 1)), "", "", "Button", s)
		_button("louder", Texts.say("UI_SOUND_LOUDER"), _set_sound.bind(true, mini(Sound.FULL, Settings.volume + 1)), "", "", "Button", s)
	var l: Container = sheet.page.card(null, Texts.say("UI_LIST_ON" if Settings.list_auto else "UI_LIST_OFF"), [Texts.say("UI_LIST_TEXT")])
	_button("list_auto", Texts.say("UI_LIST_TURN_OFF" if Settings.list_auto else "UI_LIST_TURN_ON"), func() -> void:
		Settings.list_auto = not Settings.list_auto
		Settings.write()
		_dirty = true, "", "", "Button", l)


func _set_sound(on: bool, volume: int) -> void:
	Settings.sound = on
	Settings.volume = volume
	Settings.write()
	Sound.enabled = on
	Sound.volume = volume
	if on:
		Sound.apply()
		Sound.play("menue_bestaetigen")
	else:
		Sound.stop()
	_dirty = true


func _switch_debug() -> void:
	Settings.debug = not Settings.debug
	Settings.write()
	Journal.detailed = Settings.debug
	Journal.line("Debug-Modus %s" % ("an" if Settings.debug else "aus"))
	overlay.visible = overlay.visible and Settings.debug
	_dirty = true


func _note_device(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		# Was in Textfeldern getippt wird, geht niemanden etwas an.
		device = "Tastatur" if get_viewport().gui_get_focus_owner() is LineEdit else "Tastatur, " + OS.get_keycode_string(event.keycode)
	elif event is InputEventMouseButton and event.pressed:
		device = "Maus, Taste %d" % event.button_index
	elif event is InputEventJoypadButton and event.pressed:
		device = "Controller, Knopf %d" % event.button_index
	else:
		return
	if game != null or sheet_name != "start":
		Journal.detail("Eingabe: %s bei %s" % [device, sheet_name if sheet_name != "" else game.where() if game != null else ""])


## Alles Nötige wird festgehalten, bevor sich ein Fenster öffnet.
func report_bug() -> void:
	if sheet_name in ["bug", "bug_done"] or not _bug.is_empty():
		return
	_bug = {"journal": Journal.session}
	_bug_from = sheet_name
	if game != null:
		_bug["record"] = Report.record_of(data, game.play.session) if not game.play.session.origin.is_empty() else {}
		_bug["save"] = Report.save_of(game.play.to_data())
	Journal.line("Fehlerbericht angefordert")
	_bug["picture"] = await _photo()
	_open_bug()


## Bericht über die vorige, abgerissene Sitzung.
func _report_crash() -> void:
	_bug = {"journal": Journal.crashed, "record": Journal.record_of(Journal.crashed), "picture": null}
	_bug_from = "start"
	_open_bug()


func _open_bug() -> void:
	_bug_note = ""
	_message = ""
	_open("bug", Texts.say("UI_BUG"), Vector2(400, 250))


## Bildschirmfoto ohne Spielernamen: Für ein Bild stehen überall die Ersatznamen.
func _photo() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	var changed: Array = []
	for node: Node in find_children("*", "Control", true, false):
		if (node is Label or node is Button or node is LineEdit) and node.is_visible_in_tree() and node.text != "":
			var plain: String = Privacy.clean(node.text)
			if plain != node.text:
				changed.append([node, node.text])
				node.text = plain
	if game != null:
		game.yard.plain = true
		game.yard.touch()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var picture: Image = get_viewport().get_texture().get_image()
	for pair: Array in changed:
		if is_instance_valid(pair[0]):
			pair[0].text = pair[1]
	if game != null:
		game.yard.plain = false
		game.yard.touch()
	return picture


func _fill_bug() -> void:
	var page: Sheet.Page = sheet.page
	page.text(Texts.say("UI_BUG_TEXT"), Look.INK, Look.TEXT)
	if _message != "":
		page.text(_message, Look.RED, Look.TEXT)
	var edit := LineEdit.new()
	edit.text = _bug_note
	edit.placeholder_text = Texts.say("UI_BUG_WHAT")
	edit.max_length = 500
	edit.set_meta("id", "bug_note")
	edit.text_changed.connect(func(text: String) -> void: _bug_note = text)
	page.add(edit)
	var f: Container = page.flow()
	_button("bug_go", Texts.say("UI_BUG_GO"), _write_bug, "", "", "Main", f)
	if _bug["picture"] != null:
		_button("bug_picture", Texts.say("UI_BUG_WITHOUT_PICTURE"), func() -> void:
			_bug["picture"] = null
			_dirty = true, Texts.say("UI_BUG_PICTURE_HINT"), "", "Button", f)
	_button("bug_cancel", Texts.say("UI_BUG_CANCEL"), _bug_close, "", "", "Button", f)
	# Sonst springt der Fokus zur Seite ins breite Textfeld darüber.
	var row: Array[Node] = f.get_children()
	for i: int in row.size():
		row[i].focus_neighbor_right = row[i].get_path_to(row[(i + 1) % row.size()])
		row[i].focus_neighbor_left = row[i].get_path_to(row[i - 1])
	edit.text_submitted.connect(func(_text: String) -> void: row[0].grab_focus())
	if _bug["picture"] != null:
		var small: Image = _bug["picture"].duplicate()
		small.resize(200, 200 * small.get_height() / small.get_width(), Image.INTERPOLATE_BILINEAR)
		page.flow().add_child(Look.picture(ImageTexture.create_from_image(small)))


func _write_bug() -> void:
	var about: Array = [["Was ist passiert", _bug_note.strip_edges() if _bug_note.strip_edges() != "" else "(nichts angegeben)"]] + Report.info(get_window(), device, Settings.debug)
	var files: Dictionary = {
		"info.txt": Privacy.clean("\n".join(about.map(func(p: Array) -> String: return "%s: %s" % p))).to_utf8_buffer(),
		"protokoll.txt": Journal.text_of(_bug["journal"]).to_utf8_buffer(),
	}
	if not (_bug.get("record", {}) as Dictionary).is_empty():
		files["zuege.json"] = Report.Canon.to_text(_bug["record"]).to_utf8_buffer()
	if not (_bug.get("save", {}) as Dictionary).is_empty():
		files["spielstand.json"] = Report.Canon.to_text(_bug["save"]).to_utf8_buffer()
	if _bug["picture"] != null:
		files["bild.png"] = _bug["picture"].save_png_to_buffer()
	var made: Dictionary = Report.write(files)
	if not made["ok"]:
		_message = Texts.say("REASON_" + str(made["reason"]).to_upper(), {"path": ProjectSettings.globalize_path(Report.folder)})
		_dirty = true
		return
	Journal.line("Fehlerbericht geschrieben")
	_bug_path = made["path"]
	_open("bug_done", Texts.say("UI_BUG_DONE"), Vector2(340, 150))


func _fill_bug_done() -> void:
	var where: String = ProjectSettings.globalize_path(_bug_path)
	sheet.page.text(Texts.say("UI_BUG_DONE_TEXT"), Look.INK, Look.TEXT)
	sheet.page.text(where.get_file(), Look.INK, Look.TEXT)
	sheet.page.text(where.get_base_dir())
	var f: Container = sheet.page.flow()
	_button("bug_folder", Texts.say("UI_BUG_FOLDER"), OS.shell_open.bind(where.get_base_dir()), "", "", "Main", f)
	_button("bug_close", Texts.say("UI_NEXT"), _bug_close, "", "", "Button", f)


## Zurück dorthin, wo der Bericht dazwischenkam.
func _bug_close() -> void:
	_bug = {}
	_message = ""
	match _bug_from:
		"start", "crash":
			show_start()
		"person":
			_open_person(_person)
		"report":
			show_report()
		"handover":
			_on_wants("handover")
		"over":
			_after_report()
		"menu", "save", "load", "help", "settings", "news":
			if game != null:
				show_menu()
			else:
				show_start()
		_:
			close()


func _fill_crash() -> void:
	sheet.page.text(Texts.say("UI_CRASH_TEXT"), Look.INK, Look.TEXT)
	var f: Container = sheet.page.flow()
	_button("crash_report", Texts.say("UI_CRASH_YES"), _report_crash, "", "", "Main", f)
	_button("crash_no", Texts.say("UI_CRASH_NO"), show_start, "", "", "Button", f)


## Alle Knöpfe, die gerade erreichbar sind. Für Tests und Bildschirmfotos.
func every_button() -> Array[Button]:
	if sheet != null:
		return sheet.page.buttons
	return game.every_button() if game != null else ([] as Array[Button])
