extends SceneTree
## Bildschirmfotos aller Bereiche. Braucht ein Bild, also echten Bildschirm oder Xvfb.
## Aufruf: godot --path . --resolution 1280x720 --script res://tools/shots.gd -- --out out/bilder/1280 --only sheets,yard,trade,bailiff,report,area

const Args := preload("res://tools/args.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const TalentRules := preload("res://core/talents.gd")
const Settings := preload("res://io/settings.gd")
const Main := preload("res://ui/main.tscn")

var main: Control
var hand: Driver
var folder: String
var taken: int = 0


func _initialize() -> void:
	_go()


func _go() -> void:
	var args: Dictionary = Args.parse({"out": "out/bilder", "only": "sheets,yard,trade,bailiff,report,area"})
	if args.is_empty():
		quit(2)
		return
	folder = args["out"]
	DirAccess.make_dir_recursive_absolute(folder)
	Saves.folder = folder.path_join("spielstaende")
	Journal.folder = Saves.folder.path_join("protokolle")
	Report.folder = Saves.folder.path_join("berichte")
	Settings.path = Saves.folder.path_join("einstellungen.json")
	seed(3)
	main = Main.instantiate()
	root.add_child(main)
	hand = Driver.new(self, main, "pad")
	await hand.arrive()
	for part: String in str(args["only"]).split(","):
		match part:
			"sheets":
				await _sheets()
			"yard":
				await _yard()
			"trade":
				await _trade()
			"bailiff":
				await _bailiff()
			"report":
				await _reports()
			"area":
				await _area()
			"talents":
				await _talents()
			"family":
				await _family()
			"side":
				await _side()
			"fodder":
				await _fodder()
	print("%d Bilder in %s %s" % [taken, folder, hand.trouble])
	quit(0 if hand.trouble == "" else 1)


## Startbild, Hilfe, Menü, Abschluss, Endstand und Gerät weitergeben.
func _sheets() -> void:
	await shot("start")
	await hand.press("count:8")
	await shot("start-acht-hoefe")
	main._open_person(0)
	await shot("figur")
	await hand.press("person_back")
	await hand.press("help")
	await hand.press("term:KEYS")
	await shot("hilfe-steuerung")
	await hand.press("back")
	await hand.begin(17, 1, 8)
	await hand.menu()
	await shot("menue")
	await hand.press("news")
	await shot("meldungen")
	await hand.press("back")
	await hand.press("save")
	await hand.press("slot:1")
	await shot("speichern")
	await hand.press("back")
	await hand.press("continue")
	await hand.hold_end()
	await _until("report")
	await shot("abschluss-sommer")
	await hand.begin(18, 2, 4, 2)
	await _until("handover")
	await shot("geraet-weitergeben")
	await hand.begin(7, 9, 4)
	var state: Dictionary = main.game.play.session.game.state
	for kid: Array in [["Wiebke", true, "smith"], ["Hinnerk", false, "carpenter"]]:
		state["farms"][0]["kids"].append({"id": state["next_id"], "name": kid[0], "female": kid[1], "born": int(state["round"]) - 30, "gift": "smith", "learned": kid[2], "trade": "", "until": 0, "asked": -1})
		state["next_id"] += 1
	state["farms"][0]["heir_due"] = true
	main.game.refresh()
	await hand.frames(4)
	await shot("erbe")
	await hand.press("heir:%d" % state["farms"][0]["kids"][0]["id"])
	await hand.frames(3)
	await shot("erbe-rueckfrage")
	await hand.press("heir_no")
	await hand.begin(19, 39, 8)
	await shot("winter-letzte-runde")
	await hand.hold_end()
	await _until("report")
	await shot("abschluss-ende")
	await hand.press("next")
	await shot("endstand")


## Das Talentfenster wie in den Vorlagen 8: angefangener Baum, die anderen beiden, voller Baum und Meisterstücke.
func _talents() -> void:
	await hand.begin(7, 1, 8)
	for down: bool in [true, false]:
		hand.pad(JOY_BUTTON_LEFT_STICK, down)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	# Stufe 5, ein Punkt frei, wie in der Vorlage: Lernen geht.
	farm["xp"] = TalentRules.xp_for(main.data, 5)
	farm["traits"] = [{"id": "cow_eye", "level": 2}, {"id": "calm_hand", "level": 1}, {"id": "full_pails", "level": 1}]
	main.game.refresh()
	await hand.frames(4)
	await shot("talente-hof")
	await hand.option("people", "talents")
	await hand.command("right")
	await hand.command("down")
	await shot("talente-kuh-lernen")
	await hand.command("page_next")
	await shot("talente-schnack")
	await hand.command("page_next")
	await shot("talente-feld")
	await hand.command("page_next")
	# Ein Baum voll, Stufe 15, drei Punkte frei.
	farm["xp"] = TalentRules.xp_for(main.data, 15)
	_full_tree(farm, "cow")
	main.game.refresh()
	await hand.frames(4)
	for i: int in 3:
		await hand.command("down")
	await shot("talente-kuh-voll")
	await hand.command("a")
	await shot("talente-meister-kuh")
	await hand.command("b")
	_full_tree(farm, "talk")
	await hand.command("page_next")
	await hand.command("a")
	await shot("talente-meister-schnack")
	await hand.command("b")
	_full_tree(farm, "field")
	await hand.command("page_next")
	await hand.command("a")
	await hand.command("right")
	await shot("talente-meister-feld")
	await hand.leave()
	# Die aktiven Meisterstücke am passenden Ort.
	for id: String in ["all_hands", "handshake", "cow_whisperer"]:
		farm["traits"].append({"id": id, "level": 1})
	main.game.refresh()
	await hand.frames(4)
	for place: String in ["fields", "market", "people"]:
		await hand.go_to(place)
		await hand.command("a")
		await hand.settle()
		await shot("meister-ort-" + place)
		await hand.leave()
	await hand.option("market", "buy")
	await hand.command("a")
	await hand.settle()
	await shot("meister-ort-angebot")
	await hand.leave()


## Nebenbei wie in den Vorlagen 12.
func _side() -> void:
	await hand.begin(7, 1, 4)
	var state: Dictionary = main.game.play.session.game.state
	state["farms"][0]["money"] = 3000
	state["farms"][0]["retired"] = false
	main.game.refresh()
	await hand.frames(3)
	await hand.option("people", "sidelines")
	await shot("nebenbei-fenster")
	await hand.to_tile("spinning")
	await shot("nebenbei-spinnrad")
	for id: String in ["henhouse", "garden", "geese"]:
		await hand.perform({"type": "buy_sideline", "farm": 0, "sideline": id})
	await shot("nebenbei-belegt")
	await hand.leave()
	await hand.go_to("side0")
	await shot("nebenbei-hof")
	await hand.command("a")
	await shot("nebenbei-raeumen-punkt")
	await hand.pick_option("clear")
	await shot("nebenbei-raeumen")
	await hand.leave()


## Winterfutter, aus wirklich gespielten Partien: gesperrt im Sommer, Vorschau, Warnung, Mangel, Abschluss, Kuh danach.
func _fodder() -> void:
	await hand.begin(7, 1, 4)
	await hand.option("hay", "fodder")
	await shot("futter-sommer-gesperrt")
	await hand.leave()
	# Herbst: Es ist alles da, aber die Saat reicht danach nicht.
	await hand.begin(17, 2, 4)
	await hand.go_to("hay")
	await hand.command("a")
	await shot("heuschober-auswahl")
	await hand.option("hay", "fodder")
	await hand.spread("oats", 50)
	await shot("futter-saat-in-gefahr")
	await hand.command("a")
	await shot("futter-warnung-saat")
	await hand.command("b")
	await hand.leave()
	# Winter mit zu wenig Korn.
	await hand.begin(5, 3, 4)
	await hand.option("hay", "fodder")
	await hand.spread("hay", 40)
	await hand.spread("oats", 40)
	await hand.spread("rye", 20)
	await shot("futter-40-40-20-mangel")
	await hand.command("a")
	if main.game.yard.trough.asking:
		await hand.command("a")
	await hand.settle()
	await hand.leave()
	main.game.yard._show_work()
	main.game.yard.touch()
	await shot("das-steht-an")
	await hand.leave()
	main.game.end_day()
	await shot("feierabend-warnung")
	await hand.press("go_work")
	await hand.leave()
	# Zweiter Winter, alles aus dem eigenen Lager.
	await hand.begin(1, 7, 4)
	await hand.option("hay", "fodder")
	await hand.spread("hay", 100)
	await shot("futter-100-heu")
	await hand.command("a")
	await hand.settle()
	await hand.spread("hay", 70)
	await shot("futter-70-30")
	await hand.spread("hay", 50)
	await shot("futter-50-50")
	await hand.command("a")
	await hand.settle()
	await shot("futter-gewaehlt")
	await hand.leave()
	# Den Abschluss zu zeichnen dauert ohne Grafikkarte Minuten.
	RenderingServer.render_loop_enabled = false
	await hand.hold_end()
	await _until("report")
	RenderingServer.render_loop_enabled = true
	await shot("abschluss-mit-bonus")
	RenderingServer.render_loop_enabled = false
	await hand.press("more")
	RenderingServer.render_loop_enabled = true
	await shot("abschluss-seite-zwei")
	RenderingServer.render_loop_enabled = false
	await hand.press("next")
	await hand.until_free()
	RenderingServer.render_loop_enabled = true
	await hand.option("cows", "look")
	await _info("kuh-mit-bonus")
	await hand.leave()
	# Kurz oder lang gedrückt entscheidet die Uhr, und langsam gezeichnet wäre jeder Druck lang.
	RenderingServer.render_loop_enabled = false
	await hand.menu()
	RenderingServer.render_loop_enabled = true
	await hand.press("help")
	await hand.press("term:FODDER")
	await shot("hilfe-winterfutter")
	await hand.press("back")


## Krug, Familie und Lehre wie in den Vorlagen 10 und 11.
func _family() -> void:
	await hand.begin(7, 1, 8)
	for down: bool in [true, false]:
		hand.pad(JOY_BUTTON_LEFT_STICK, down)
	var state: Dictionary = main.game.play.session.game.state
	var farm: Dictionary = state["farms"][0]
	farm["money"] = 2000
	# Ledig, ohne Kinder, mit drei Anzeigen am Brett.
	farm["partner"] = {}
	farm["retired"] = false
	farm["kids"] = []
	farm["proposed"] = false
	farm["suitors"] = [{"id": 8001, "name": "Elske", "female": true, "kind": "diligent", "look": 0},
		{"id": 8002, "name": "Onno", "female": false, "kind": "cow", "look": 1}, {"id": 8003, "name": "Wobke", "female": true, "kind": "acre", "look": 2}]
	main.game.refresh()
	await hand.frames(4)
	await hand.go_to("tavern")
	await shot("krug-stadt")
	await hand.command("a")
	await hand.settle()
	await shot("krug-auswahl")
	await hand.pick_option("suitors")
	await shot("krug-anzeigen")
	await hand.command("a")
	await shot("krug-antrag")
	await hand.row("present")
	await hand.row("brag")
	await shot("krug-antrag-mit")
	await hand.leave()
	await hand.option("people", "family")
	await shot("familie-ohne-kinder")
	await hand.leave()
	farm["partner"] = {"name": "Levke", "female": true, "kind": "cow", "look": 1}
	farm["retired"] = true
	var round_: int = state["round"]
	var kid := {"id": 9001, "name": "Gesche", "female": true, "born": round_ - 12, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1}
	farm["kids"] = [kid, kid.merged({"id": 9002, "name": "Hinnerk", "female": false, "born": round_ - 40, "gift": "carpenter"}, true),
		kid.merged({"id": 9003, "name": "Wiebke", "born": round_ - 70, "learned": "smith"}, true), kid.merged({"id": 9004, "name": "Jan", "female": false, "born": round_ - 70, "learned": "office"}, true)]
	main.game.refresh()
	await hand.frames(4)
	await hand.option("people", "family")
	await shot("familie")
	await hand.to_tile("9002")
	await hand.command("a")
	await shot("familie-lehre")
	await hand.command("x")
	await shot("familie-lehre-zugesteckt")
	await hand.command("b")
	await hand.tile("9003")
	await shot("familie-feldplan")
	await hand.command("a")
	await shot("familie-feldplan-wahl")
	await hand.leave()
	await hand.option("people", "family")
	await hand.tile("9004")
	await shot("familie-verkaufsplan")
	await hand.command("a")
	await shot("familie-verkaufsplan-wahl")
	await hand.leave()
	await hand.go_to("tavern")
	await hand.command("a")
	await hand.settle()
	await shot("krug-verheiratet")
	await hand.leave()


func _full_tree(farm: Dictionary, tree: String) -> void:
	farm["traits"] = []
	for id: String in main.data["talents"]:
		if main.data["talents"][id]["tree"] == tree and int(main.data["talents"][id]["row"]) < 4:
			farm["traits"].append({"id": id, "level": 2})
	main.game.refresh()


## Alle Zustände der Hofansicht.
func _yard() -> void:
	await hand.begin(7, 1, 8)
	# Damit gleich das erste Bild die Tasten des Controllers zeigt.
	for down: bool in [true, false]:
		hand.pad(JOY_BUTTON_LEFT_STICK, down)
	await shot("hof-sommer")
	await _info("hof-sommer-info")
	hand._hold(true)
	# Kurz genug, dass der Tag auch auf einem langsamen Rechner nicht wirklich endet.
	await create_timer(0.4).timeout
	await shot("feierabend-halten", 1)
	if main.game.yard.held_since < 0:
		hand.fail("Zu langsam: Der Tag ist beim Fotografieren zu Ende gegangen")
	hand._hold(false)
	await hand.frames(3)
	for id: String in main.game.yard.places.map(func(p: Dictionary) -> String: return p["id"]):
		await hand.go_to(id)
		await hand.settle()
		await shot("platz-" + id.replace(":", "-"))
		if not main.game.yard.place()["options"].is_empty():
			await hand.command("a")
			await hand.settle()
			await shot("auswahl-" + id.replace(":", "-"))
	await hand.option("cows", "look")
	await shot("stall-einzeln")
	await _info("stall-einzeln-info")
	for i: int in 9:
		await hand.command("page_next")
		await hand.settle()
		await shot("fenster-" + main.game.yard.at.replace(":", "-"))
	await hand.leave()
	await hand.option("cows", "sell")
	await shot("stall-verkaufen")
	await hand.command("a")
	await shot("stall-verkaufen-frage")
	await hand.leave()
	for pair: Array in [["cows", "milk"], ["hay", "hay_buy"], ["goods", "sell"], ["goods", "buy"], ["manure", "each"], ["people", "hire"]]:
		await hand.option(pair[0], pair[1])
		await shot("fenster-%s-%s" % pair)
		if main.game.yard.mode == "tiles":
			await hand.command("right")
			await hand.command("right")
			await _info("fenster-%s-%s-info" % pair)
		await hand.leave()
	await hand.option("goods", "buy")
	await hand.command("a")
	await hand.command("next")
	await shot("menge")
	await hand.leave()
	await hand.command("next")
	await shot("trigger-sprung")
	main.game.chatter()
	await shot("sprechblase")
	hand.device = "keys"
	await hand.go_to("goods")
	await hand.go_to("cows")
	await hand.settle()
	await shot("hof-tastatur")
	await hand.option("cows", "look")
	await shot("stall-tastatur")
	hand.device = "pad"
	await hand.leave()
	for z: int in [2, 3, 4, 6, 8]:
		main.game.map.set_zoom(z)
		await shot("zoom-%d" % z)
	main.game.map.set_zoom(main.game.yard.map_scale())


func _info(name: String) -> void:
	hand.pad(JOY_BUTTON_Y, true)
	await hand.frames(3)
	await shot(name)
	hand.pad(JOY_BUTTON_Y, false)
	await hand.frames(3)


## Die Orte außer dem Hof: Ansicht, Auswahl und jedes Fenster.
func _trade() -> void:
	await hand.begin(17, 2, 8)
	for pair: Array in [["market", "buy"], ["office", "board"], ["lord", "lord"], ["workshop", "build"], ["workshop", "repair"], ["smith", "tools"]]:
		await hand.go_to(pair[0])
		await hand.settle()
		await shot("ort-%s" % main.game.yard.location)
		await hand.command("a")
		await hand.settle()
		await shot("ort-%s-auswahl" % pair[0])
		await hand.pick_option(pair[1])
		await shot("ort-%s-%s" % pair)
		await _info("ort-%s-%s-info" % pair)
		await hand.command("right")
		await hand.settle()
		await shot("ort-%s-%s-zweite" % pair)
		await hand.leave()
	# Kontor mit zwei angenommenen Aufträgen.
	var state: Dictionary = main.game.play.session.game.state
	state["contracts"] = []
	for c: Array in [["rye", 12, 8, ""], ["cattle", 1, 0, "COLOR_BLACK_PIED"]]:
		state["contracts"].append({"id": state["next_id"], "owner": -1, "taker": 0, "good": c[0], "qty": c[1], "delivered": c[2], "price": 540, "due": int(state["round"]) + 2,
			"color": c[3], "max_years": 5, "counts": true})
		state["next_id"] += 1
	for c: Array in [["milk", 22, ""], ["cattle", 1, "COLOR_RED_PIED"], ["oats", 12, ""]]:
		state["contracts"].append({"id": state["next_id"], "owner": -1, "taker": -1, "good": c[0], "qty": c[1], "delivered": 0, "price": 540, "due": int(state["round"]) + 2,
			"color": c[2], "max_years": 5, "counts": true})
		state["next_id"] += 1
	main.game.refresh()
	await hand.frames(3)
	await hand.option("office", "board")
	await shot("kontor-voll")
	await hand.leave()
	var offers: Array = _view()["offers"]
	await hand.option("market", "buy")
	await hand.tile(str(offers[0]["id"]))
	await shot("markt-auswahl")
	await hand.pick_option("bid")
	await shot("markt-gebot")
	await hand.command("a")
	await hand.settle()
	await shot("markt-antwort")
	await hand.leave()
	# Verkaufen und anbieten: das Fenster für mehrere Kühe.
	var herd: Array = main.game.play.session.game.state["farms"][0]["cows"]
	while herd.size() < 9:
		var more: Dictionary = herd[0].duplicate(true)
		more["id"] = main.game.play.session.game.state["next_id"]
		main.game.play.session.game.state["next_id"] += 1
		herd.append(more)
	main.game.refresh()
	await hand.frames(3)
	await hand.option("cows", "sell")
	await hand.command("x")
	await hand.frames(3)
	await shot("verkaufen-liste")
	await hand.leave()
	await hand.go_to("cows")
	main.game.open_trade(int(herd[-1]["id"]))
	await hand.frames(8)
	await shot("verkaufen-liste-unten")
	await hand.leave()
	await hand.option("cows", "sell")
	await hand.command("x")
	await hand.frames(3)
	var known: Array = _view()["me"]["cows"].filter(func(c: Dictionary) -> bool: return c["revealed"])
	await hand.press("own:%d" % int(known[0]["id"]))
	await hand.press("list")
	await hand.frames(3)
	await shot("verkaufen-anbieten")
	await hand.press("form_close")
	await hand.press("trade_close")


## Einstellungen, Debug-Einblendung und Fehlerbericht.
func _reports() -> void:
	main.show_start()
	await hand.frames(5)
	await hand.press("settings")
	await hand.press("debug")
	await shot("einstellungen")
	await hand.press("back")
	await hand.start()
	await hand.until_free()
	main.overlay.visible = true
	await create_timer(0.5).timeout
	await shot("debug-einblendung")
	main.report_bug()
	await _until("bug")
	await shot("fehlerbericht")
	await hand.press("bug_go")
	await shot("fehlerbericht-fertig")
	await hand.press("bug_close")
	main.overlay.visible = false
	main._open("crash", preload("res://io/texts.gd").say("UI_CRASH_HEAD"), Vector2(300, 130))
	await shot("nach-absturz")
	await hand.press("crash_no")


## Der Vogt: Auftritt, Auswahl mit Aufschlüsselung und alle drei Ausgänge, jeweils wenn der Betrag aufsteigt.
func _bailiff() -> void:
	for want: String in ["ehrlich", "geschafft", "erwischt"]:
		await hand.begin(21, 2, 4)
		var rules: Dictionary = main.data["rules"]["bailiff"]
		var kept: Array = [rules["min"], rules["max"]]
		if want == "ehrlich":
			await shot("vogt-wartet")
		main.game.visit_bailiff()
		if want == "ehrlich":
			await hand.frames(40)
			await shot("vogt-auftritt")
		await hand.skip_film()
		if want == "ehrlich":
			main.game.bailiff.buttons[1].grab_focus()
			await shot("vogt-auswahl")
			main.game.bailiff.toggle_why()
			await shot("vogt-aufschluesselung")
		else:
			# Nur fürs Bild: Der Ausgang steht fest.
			rules["min"] = 100 if want == "geschafft" else 0
			rules["max"] = rules["min"]
		await hand.press("answer:honest" if want == "ehrlich" else "answer:ham")
		var due: int = main.game.bailiff._due.size()
		while main.game.bailiff.phase == "outcome":
			if main.game.bailiff._due.size() < due:
				due = main.game.bailiff._due.size()
				await create_timer(0.55).timeout
				await shot("vogt-%s-betrag" % want)
			await process_frame
		await shot("vogt-%s-ende" % want)
		await hand.press("bailiff_close")
		rules["min"] = kept[0]
		rules["max"] = kept[1]


## Wie viel vom Bild die Bedienung verdeckt: dieselbe Ansicht vor zwei Farben, gezählt wird, was sich nicht ändert.
func _area() -> void:
	await hand.begin(7, 1, 8)
	var yard: Control = main.game.yard
	for state: String in ["Hof", "Hof mit Info", "Auswahl am Gebäude", "Stallfenster"]:
		match state:
			"Hof mit Info":
				hand.pad(JOY_BUTTON_Y, true)
			"Auswahl am Gebäude":
				hand.pad(JOY_BUTTON_Y, false)
				await hand.command("a")
			"Stallfenster":
				await hand.command("down")
				await hand.command("a")
		await hand.settle()
		var both: Array[Image] = []
		for color: Color in [Color.MAGENTA, Color.GREEN]:
			var sheet := ColorRect.new()
			sheet.color = color
			sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
			sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
			main.game.add_child(sheet)
			main.game.move_child(sheet, yard.get_index())
			await hand.frames(3)
			await RenderingServer.frame_post_draw
			both.append(root.get_texture().get_image())
			sheet.queue_free()
			await hand.frames(2)
		var hidden: int = 0
		var step: int = yard.scale_now() / 2
		for y: int in range(0, both[0].get_height(), step):
			for x: int in range(0, both[0].get_width(), step):
				hidden += int(both[0].get_pixel(x, y).is_equal_approx(both[1].get_pixel(x, y)))
		print("Verdeckt, %s: %.1f %%" % [state, 100.0 * hidden * step * step / (both[0].get_width() * both[0].get_height())])
	await hand.leave()


func _view() -> Dictionary:
	return main.game.play.view(0)


func _until(sheet: String) -> void:
	for i: int in 2000:
		if main.sheet_name == sheet or hand.trouble != "":
			break
		await process_frame
	await hand.frames(3)


func shot(name: String, pause: int = 4) -> void:
	await hand.frames(pause)
	await RenderingServer.frame_post_draw
	taken += 1
	root.get_texture().get_image().save_png("%s/%02d-%s.png" % [folder, taken, name])
	_check(name)


## Meldet abgeschnittene Texte und Knöpfe, die über ihren Rahmen ragen.
func _check(name: String) -> void:
	var screen := Rect2(Vector2.ZERO, main.size)
	for node: Node in main.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or not (c is Label or c is Button or c is PanelContainer):
			continue
		var r: Rect2 = c.get_global_rect()
		var box: Node = c.get_parent()
		while box != null and not box is ScrollContainer:
			box = box.get_parent()
		var frame: Rect2 = box.get_global_rect() if box != null else screen
		if r.position.x < frame.position.x - 1 or r.end.x > frame.end.x + 1 or (box == null and (r.position.y < -1 or r.end.y > frame.end.y + 1)):
			print("RAGT RAUS  ", name, ": ", c.get("text") if not c is PanelContainer else c.name, " ", r, " in ", frame)
