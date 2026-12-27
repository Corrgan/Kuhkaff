extends SceneTree
## Spielt auf dem Hof alles, was es dort gibt, nur mit einem Gerät: versorgen, verkaufen mit Rückfrage und Abbruch, Handel, Vogt, Feierabend.
## Dazu: Jedes Gebäude ist erreichbar, die Auswahl geht nie verloren, Trigger flattern nicht, Vibration kommt nur, wo sie hingehört.
## Aufruf: godot --headless --path . --script res://tests/ui_round.gd -- --device pad

const Session := preload("res://control/session.gd")
const Match := preload("res://ui/match.gd")
const Replay := preload("res://control/replay.gd")
const Canon := preload("res://core/canon.gd")
const TalentRules := preload("res://core/talents.gd")
const Pen := preload("res://ui/pen.gd")
const Words := preload("res://ui/words.gd")
const Sound := preload("res://ui/sound.gd")
const Pixel := preload("res://ui/pixel.gd")
const Args := preload("res://tools/args.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Motor := preload("res://tests/test_input.gd").Motor
const Rumble := preload("res://ui/rumble.gd")
const Hands := preload("res://ui/hands.gd")
const Texts := preload("res://io/texts.gd")
const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Main := preload("res://ui/main.tscn")
const Amount := preload("res://ui/amount.gd")
const Mudder := preload("res://ui/mudder.gd")
const Places := preload("res://ui/places.gd")
const FieldsPage := preload("res://ui/pages/fields.gd")
const Run := preload("res://tests/run.gd")

const RANDOM_COMMANDS: int = 600

var main: Control
var hand: Driver
var motor := Motor.new()
var checks: int = 0
var problems: Array = []
var counts: Array = []
## Ab hier ist der Zug vom Test, davor hat die Regel-KI gespielt.
var _from: int = 0


func _initialize() -> void:
	_go()


func ok(good: bool, what: String) -> void:
	checks += 1
	if not good:
		problems.append(what)


func same(got: Variant, want: Variant, what: String) -> void:
	ok(got == want, "%s: erwartet %s, bekommen %s" % [what, want, got])


func _go() -> void:
	var args: Dictionary = Args.parse({"device": "pad", "only": "", "saves": "user://test_%d" % OS.get_process_id()})
	if args.is_empty():
		quit(2)
		return
	var watch := Run.ErrorWatch.new()
	OS.add_logger(watch)
	Saves.folder = args["saves"]
	Journal.folder = Saves.folder.path_join("protokolle")
	Report.folder = Saves.folder.path_join("berichte")
	Settings.path = Saves.folder.path_join("einstellungen.json")
	Rumble.motor = motor
	main = Main.instantiate()
	root.add_child(main)
	hand = Driver.new(self, main, args["device"])
	await hand.arrive()
	for part: Callable in [_reach, _one_sign, _zoom, _herd, _goods, _market, _manor, _people, _talents, _family, _sidelines, _free_plots, _side_coins, _carpenter, _workshops, _office, _own_notice, _own_served, _sounds, _heir, _report_order, _sell_list, _list_form, _fallen, _fallen_watching, _fallen_two, _late_signal, _arrows, _triggers, _all_open, _lost, _evening, _bailiff, _vibration, _pointer, _seed, _board, _every_button, _mudder_leads, _mudder_after_load, _mudder]:
		if str(args["only"]) != "" and part.get_method() != args["only"]:
			continue
		motor.hits.clear()
		var before: int = checks
		await part.call()
		print("%-12s %4d Prüfungen, %d Stöße %s" % [part.get_method(), checks - before, motor.hits.size(), hand.trouble])
		if hand.trouble != "":
			problems.append("%s: %s" % [part.get_method(), hand.trouble])
			break
	for line: String in counts:
		print("Tasten: ", line)
	problems.append_array(watch.errors.slice(0, 5))
	print("BESTANDEN, %d Prüfungen" % checks if problems.is_empty() else "FEHLGESCHLAGEN\n    " + "\n    ".join(problems.slice(0, 20)))
	OS.remove_logger(watch)
	Rumble.motor = Input
	quit(0 if problems.is_empty() else 1)


func _start(start: int, round_: int, count_: int) -> void:
	await hand.begin(start, round_, count_)
	_from = main.game.play.session.log.size()


func yard() -> Control:
	return main.game.yard


func moves() -> Array:
	return main.game.play.session.log.slice(_from).filter(func(m: Dictionary) -> bool: return int(m["farm"]) == 0)


func me() -> Dictionary:
	return main.game.play.view(0)["me"]


## Auf dem Controller spürt man es, mit der Tastatur nie.
func felt(want: int, what: String) -> void:
	same(motor.hits.size(), want if hand.device == "pad" else 0, "Stöße: " + what)
	Rumble.stop()
	motor.hits.clear()


func count(what: String, from: int) -> void:
	counts.append("%2d  %s" % [hand.presses - from, what])


## Zu jedem Gebäude führt ein Weg, von jedem aus, bei jeder Zahl von Höfen.
func _reach() -> void:
	for farms: int in range(4, 9):
		await _start(7, 1, farms)
		var ids: Array = yard().places.map(func(p: Dictionary) -> String: return p["id"])
		# Sechs Gebäude, die Höfe und der freie Platz für Nebenbei.
		same(ids.size(), 7 + farms, "Plätze bei %d Höfen" % farms)
		for from: String in ids:
			var seen: Array = [from]
			for at: String in seen:
				for way: String in Hands.WAYS:
					var next: String = yard().neighbor(at, way)
					if next != "" and not seen.has(next):
						seen.append(next)
			same(seen.size(), ids.size(), "%d Höfe, von %s aus erreichbar" % [farms, from])
	# Und wirklich einmal rundherum, bei acht Höfen.
	for id: String in yard().places.map(func(p: Dictionary) -> String: return p["id"]):
		await hand.go_to(id)
		same(yard().at, id, "angekommen")
		same(main.game.map._marked, id, "umrandet")
		await hand.settle()
		var stop: Vector2 = main.game.map.center
		main.game.map.jump(yard()._aim())
		# Ein Klick mit der Maus verschiebt die Karte nicht.
		if hand.device != "mouse":
			same(stop, main.game.map.center, "Kartenfahrt endet genau am Ziel")
	felt(0, "bloßes Auswählen")


## Die Karte steht ohne Zutun weiter weg als die Bedienung, aber immer ganzzahlig. Jede Stufe ist zu erreichen, an den Enden ist Schluss.
func _zoom() -> void:
	await _start(7, 1, 8)
	var map: Control = main.game.map
	var was: Vector2i = root.size
	for want: Array in [[Vector2i(1280, 720), 2, 2], [Vector2i(1920, 1080), 4, 3], [Vector2i(2560, 1440), 4, 4], [Vector2i(3840, 2160), 8, 6]]:
		root.size = want[0]
		await hand.frames(3)
		same([yard().scale_now(), map.zoom], [want[1], want[2]], "Bedienung und Karte bei %s" % want[0])
		await hand.option("cows", "look")
		ok(not yard()._tiles.right_side(), "Stallfenster mit %d Kühen steht links bei %s" % [me()["cows"].size(), want[0]])
		await hand.leave()
	root.size = was
	await hand.frames(3)
	var levels: Array = map.plan["zoom"].map(func(z: float) -> int: return int(z))
	var seen: Array = []
	if hand.device == "pad":
		for i: int in levels.size():
			await hand.command("zoom")
			seen.append(map.zoom)
		same(map.zoom, yard().map_scale(), "einmal durch alle Stufen und wieder am Anfang")
		seen.sort()
		same(seen, levels, "Stufen mit dem rechten Stick")
	for step: Array in [[KEY_PLUS, levels[-1]], [KEY_MINUS, levels[0]]]:
		for i: int in levels.size() + 1:
			for down: bool in [true, false]:
				hand.key(step[0], down)
			await hand.frames()
		same(map.zoom, step[1], "Plus und Minus bis zum Anschlag")


func _herd() -> void:
	await _start(7, 1, 8)
	same(yard().at, "cows", "Der Stall ist vorgewählt")
	var from: int = hand.presses
	# Die Maus hat am Gebäude keinen eigenen Knopf für X, „alle versorgen“ ist der erste Punkt der Auswahl.
	if hand.device == "mouse":
		await hand.option("cows", "care_all")
	else:
		await hand.command("x")
	same(moves().map(func(m: Dictionary) -> String: return m["type"]), ["care", "care", "care"], "X versorgt alle")
	count("alle versorgen, vom Start der Runde aus: X", from)

	await _start(7, 1, 8)
	from = hand.presses
	await hand.option("cows", "care_all")
	same(moves().size(), 3, "erster Punkt der Auswahl versorgt alle")
	count("alle versorgen über die Auswahl: A A", from)

	await _start(7, 1, 8)
	await hand.option("cows", "look")
	same(yard().window["tiles"].size(), me()["cows"].size(), "eine Kachel je Kuh")
	await hand.to_tile(str(me()["cows"][1]["id"]))
	await hand.command("a")
	await hand.settle()
	same(moves().map(func(m: Dictionary) -> int: return m.get("cow", -1)), [me()["cows"][1]["id"]], "genau diese Kuh versorgt")
	same(yard().mode, "tiles", "das Fenster bleibt offen")
	await hand.command("b")
	same(yard().mode, "menu", "B geht einen Schritt zurück in die Auswahl")
	await hand.command("b")
	same(yard().mode, "yard", "und noch einen auf den Hof")
	felt(0, "Blättern und Versorgen")

	# Verkaufen: vorgewählt ist die mit der schlechtesten Gesundheit, erst Abbruch, dann Ja.
	from = hand.presses
	await hand.option("cows", "sell")
	var worst: int = me()["cows"].map(func(c: Dictionary) -> int: return c["health"]).min()
	var chosen: Dictionary = me()["cows"].filter(func(c: Dictionary) -> bool: return str(c["id"]) == yard().tile_id())[0]
	same(chosen["health"], worst, "schlechteste Gesundheit vorgewählt")
	var herd: int = me()["cows"].size()
	await hand.command("a")
	same(yard().mode, "ask", "Rückfrage")
	same(moves().size(), 1, "noch nicht verkauft")
	var asked: int = hand.presses
	await hand.command("b")
	same([yard().mode, moves().size(), me()["cows"].size()], ["tiles", 1, herd], "Abbruch verkauft nichts")
	felt(0, "Rückfrage und Abbruch")
	from += hand.presses - asked + 1
	await hand.command("a")
	await hand.command("a")
	await hand.settle()
	same(moves()[-1]["type"], "sell_cows", "verkauft")
	ok(not me()["cows"].any(func(c: Dictionary) -> bool: return c["id"] == chosen["id"]), "die Kuh ist weg")
	felt(1, "Handschlag")
	count("schwächste Kuh verkaufen, vom Stall aus, mit Rückfrage", from)
	await hand.leave()


## Mengen laufen nie über eine Grenze, auch nicht, wenn der Trigger gehalten wird.
func _goods() -> void:
	await _start(7, 1, 8)
	await hand.option("goods", "buy")
	await hand.to_tile("rye")
	await hand.command("a")
	var c: Dictionary = yard().tile_now()["act"]["count"]
	same([yard().mode, yard().amount], ["count", c["start"]], "Menge offen")
	await hand.command("next")
	same(yard().amount, mini(int(c["start"]) + 10, c["most"]), "RT zählt zehn")
	await hand.command("left")
	same(yard().amount, mini(int(c["start"]) + 10, c["most"]) - 1, "links zählt eins")
	for i: int in int(c["most"]) / 10 + 3:
		await hand.command("next")
		ok(yard().amount <= int(c["most"]), "über der Obergrenze: %d" % yard().amount)
	same(yard().amount, c["most"], "genau auf der Obergrenze")
	await hand.command("right")
	same(yard().amount, c["most"], "bleibt an der Obergrenze")
	for i: int in int(c["most"]) / 10 + 3:
		await hand.command("prev")
		ok(yard().amount >= int(c["least"]), "unter der Untergrenze: %d" % yard().amount)
	same(yard().amount, c["least"], "genau auf der Untergrenze")
	_trigger(true)
	await create_timer(0.9).timeout
	_trigger(false)
	await hand.frames(2)
	ok(yard().amount > int(c["least"]) + 10 or yard().amount == int(c["most"]), "Halten zählt weiter: %d" % yard().amount)
	ok(yard().amount <= int(c["most"]), "Halten bleibt in den Grenzen")
	var last: int = yard().amount
	await create_timer(0.5).timeout
	same(yard().amount, last, "nach dem Loslassen steht die Zahl")
	await hand.command("b")
	same([yard().mode, moves().size()], ["tiles", 0], "Abbruch kauft nichts")
	await hand.command("a")
	await hand.set_amount(3)
	await hand.command("a")
	await hand.settle()
	same(moves(), [{"farm": 0, "type": "buy_good", "good": "rye", "qty": 3}], "drei Scheffel gekauft")
	await hand.leave()


func _trigger(down: bool) -> void:
	if hand.device == "pad":
		hand.axis(JOY_AXIS_TRIGGER_RIGHT, 1.0 if down else 0.0)
	else:
		hand.key(KEY_TAB, down)


func _market() -> void:
	await _start(17, 2, 8)
	var offers: Array = main.game.play.view(0)["offers"].filter(func(o: Dictionary) -> bool: return main.game.key_for({"type": "buy_cows", "cows": [o["id"]]}) == "")
	ok(not offers.is_empty(), "eine Kuh ist bezahlbar")
	var cow: int = offers[0]["id"]
	var from: int = hand.presses
	await hand.option("market", "buy")
	same([yard().location, yard().mode], ["city", "tiles"], "Angebote auf dem Viehmarkt")
	count("zum Markt, vom Hof aus", from)
	felt(0, "Weg zum Markt")
	await hand.tile(str(cow))
	same(yard().mode, "pick", "Auswahl neben der Kachel")
	await hand.command("b")
	same([yard().mode, moves()], ["tiles", []], "B schließt nur die Auswahl")
	await hand.tile(str(cow))
	await hand.pick_option("buy")
	await hand.settle()
	same(moves()[-1].get("cows", []), [cow], "Kuh gekauft")
	ok(yard()._answer != "", "Antwort auf den Kauf steht im Fenster")
	count("zum Markt und eine Kuh kaufen, vom Hof aus", from)
	felt(1, "Handschlag beim Kauf")
	await hand.leave()

	# Mehr bieten mit den Triggern, aber nie mehr als erlaubt; ein Spottgebot wird abgelehnt.
	await _start(17, 2, 8)
	await hand.offer(cow, "bid")
	same([yard().mode, yard().bidding], ["count", true], "Gebot wird in der Kachel eingestellt")
	var limits: Array = [yard().count_now()["least"], yard().count_now()["most"]]
	for way: String in ["next", "prev"]:
		for i: int in 12:
			await _shift(way)
			ok(yard().amount >= int(limits[0]) and yard().amount <= int(limits[1]), "Gebot außerhalb: %d" % yard().amount)
		same(yard().amount, limits[1 if way == "next" else 0], "Gebot landet auf der Grenze")
	await hand.command("right")
	same(yard().amount, int(limits[0]) + 12, "rechts zählt einen Groschen")
	if hand.device != "mouse":
		await hand.command("up")
		same(yard().amount, int(limits[0]) + 12, "hoch zählt nichts")
	await hand.command("left")
	ok(int(limits[0]) % 12 == 0 and int(limits[1]) % 12 == 0, "Grenzen in ganzen Groschen: %s" % [limits])
	felt(0, "Gebot einstellen")
	await hand.command("a")
	await hand.settle()
	same([moves()[-1]["type"], moves()[-1]["amount"]], ["bid_cow", int(limits[0])], "geboten")
	ok(yard()._answer != "", "Antwort auf das Gebot steht im Fenster")
	felt(1, "Gebot abgelehnt")
	await hand.leave()


## Gutshof: Fron freikaufen mit X, Land gibt es erst im Winter, B führt überall hinaus.
func _manor() -> void:
	await _start(7, 2, 4)
	await hand.option("lord", "lord")
	same([yard().location, yard().window["tiles"].size()], ["manor", 4], "Zins, Fron, Land, Gunst")
	await hand.to_tile("land")
	await hand.command("a")
	same(moves().size(), 0, "um Land bittet man nicht im Sommer")
	ok(yard().tile_now()["reason"] != "", "und das steht da")
	await hand.to_tile("corvee")
	if me()["corvee"] == "open":
		await hand.command("x")
		await hand.settle()
		same(moves()[-1], {"farm": 0, "type": "corvee", "mode": "pay"}, "freigekauft")
	await hand.leave()


## Haupthaus: ein Knecht und ein Tagelöhner.
func _people() -> void:
	# Ein Knecht wird nur im Herbst gedungen.
	await _start(7, 2, 4)
	await hand.option("people", "hire")
	for type: String in ["hire_hand", "hire_laborer"]:
		await hand.to_tile(type)
		if yard().tile_now()["reason"] == "":
			await hand.command("a")
			await hand.settle()
			same(moves()[-1]["type"], type, "angeheuert: " + type)
	ok(moves().any(func(m: Dictionary) -> bool: return m["type"] == "hire_hand"), "ein Knecht ist dabei")
	await hand.leave()


## Zimmerei: beide Seiten mit LB und RB, ein Ausbau.
func _carpenter() -> void:
	await _start(7, 1, 4)
	await hand.option("workshop", "build")
	same(yard().location, "carpenter", "am Zimmerplatz")
	await hand.command("page_next")
	await hand.settle()
	same(yard().list, "repair", "RB blättert zum Flicken")
	await hand.command("page_prev")
	await hand.settle()
	same(yard().list, "build", "LB zurück zum Bauen")
	var ready: Array = yard().window["tiles"].filter(func(t: Dictionary) -> bool: return t["reason"] == "" and not t["act"].is_empty())
	ok(not ready.is_empty(), "ein Ausbau ist bezahlbar")
	if not ready.is_empty():
		await hand.tile(ready[0]["id"])
		same(moves()[-1], {"farm": 0, "type": "build", "building": ready[0]["id"]}, "in Auftrag gegeben")
	await hand.leave()


## Schmied und Kontor: ein Werkzeug kaufen, einen Auftrag annehmen.
func _workshops() -> void:
	await _start(7, 1, 4)
	await hand.option("smith", "tools")
	var ready: Array = yard().window["tiles"].filter(func(t: Dictionary) -> bool: return t["reason"] == "" and not t["act"].is_empty())
	ok(not ready.is_empty(), "ein Werkzeug ist bezahlbar")
	if not ready.is_empty():
		await hand.tile(ready[0]["id"])
		same(moves()[-1], {"farm": 0, "type": "buy_tool", "tool": ready[0]["id"]}, "gekauft")
	await hand.leave()
	await hand.option("office", "board")
	ready = yard().window["tiles"].filter(func(t: Dictionary) -> bool: return t["reason"] == "" and t["act"].get("label", "") == Texts.say("UI_TAKE"))
	if not ready.is_empty():
		await hand.tile(ready[0]["id"])
		same(moves()[-1]["type"], "take_contract", "angenommen")
		# Mit der Maus klickt man die Zeile direkt an, hoch und runter gibt es nur auf Tasten.
		if hand.device != "mouse":
			await hand.command("down")
			ok(yard().tile >= int(yard().window["slots"]), "runter geht zu den angenommenen")
			await hand.command("up")
			ok(yard().tile < maxi(1, int(yard().window["slots"])), "und wieder hoch")
	await hand.leave()


## Ein angenommener Auftrag, wie ihn der Kern führt.
func _contract(good: String, qty: int, color: String = "") -> Dictionary:
	var state: Dictionary = main.game.play.session.game.state
	var c: Dictionary = {"id": state["next_id"], "owner": -1, "taker": 0, "good": good, "qty": qty, "delivered": 0, "price": 240, "due": int(state["round"]) + 1,
		"color": color, "max_years": 30 if good == "cattle" else 0, "counts": true}
	state["next_id"] += 1
	state["contracts"].append(c)
	return c


## Kontor mit festem Stand: Teillieferung, Sammellieferung über zwei Aufträge derselben Ware, Kuh mit Auswahl.
func _office() -> void:
	await _start(7, 1, 4)
	var state: Dictionary = main.game.play.session.game.state
	var farm: Dictionary = state["farms"][0]
	state["contracts"] = []
	var first: Dictionary = _contract("rye", 10)
	var second: Dictionary = _contract("rye", 10)
	farm["stock"]["rye"] = 19
	main.game.refresh()
	await hand.frames(3)
	await hand.option("office", "board")
	await hand.tile("c%d" % first["id"])
	await hand.set_amount(4)
	await hand.command("a")
	await hand.settle()
	same([moves()[-1]["type"], moves()[-1]["qty"], farm["stock"]["rye"]], ["deliver", 4, 15], "Teillieferung")
	await hand.command("x")
	await hand.settle()
	same(farm["stock"]["rye"], 0, "alles liefern leert den Vorrat")
	var rest: Array = state["contracts"].filter(func(c: Dictionary) -> bool: return int(c["id"]) == int(second["id"]))
	same([state["contracts"].size(), int(rest[0]["delivered"]) if not rest.is_empty() else -1], [1, 9], "der zweite Auftrag bekommt den Rest")
	await hand.leave()

	# Zwei passende Kühe: X gibt keine weg, die Kachel fragt, welche.
	var cows: Array = farm["cows"]
	for key: String in ["breed", "color"]:
		cows[1][key] = cows[0][key]
	var wanted: Dictionary = _contract("cattle", 1, cows[0]["color"])
	var keep: int = cows[0]["id"]
	var give: int = cows[1]["id"]
	main.game.refresh()
	await hand.frames(3)
	var before: int = moves().size()
	await hand.option("office", "board")
	ok(yard().window["all"].is_empty(), "keine Sammellieferung für Kühe")
	await hand.tile("c%d" % wanted["id"])
	same([yard().mode, yard().options().size(), moves().size()], ["pick", 2, before], "Auswahl der Kuh")
	await hand.pick_option("cow%d" % give)
	await hand.settle()
	same([moves()[-1]["type"], moves()[-1]["cow"], (farm["cows"] as Array).any(func(c: Dictionary) -> bool: return int(c["id"]) == give)], ["deliver", give, false], "die gewählte Kuh ging")
	ok((farm["cows"] as Array).any(func(c: Dictionary) -> bool: return int(c["id"]) == keep), "die andere ist noch da")
	await hand.leave()


func farm_kids() -> Array:
	return (main.game.play.session.game.state["farms"][0]["kids"] as Array).map(func(k: Dictionary) -> int: return int(k["id"]))


## Der Kopf ist gestorben: Ohne Wahl geht nichts, das Menü bleibt erreichbar, auch nach Speichern und Laden.
func _heir() -> void:
	await _start(7, 1, 4)
	var state: Dictionary = main.game.play.session.game.state
	var farm: Dictionary = state["farms"][0]
	for kid: Array in [["Fiete", false, "", 4], ["Wiebke", true, "smith", 30], ["Hinnerk", false, "carpenter", 28]]:
		farm["kids"].append({"id": state["next_id"], "name": kid[0], "female": kid[1], "born": int(state["round"]) - int(kid[3]), "gift": "smith", "learned": kid[2], "trade": "", "until": 0, "asked": -1})
		state["next_id"] += 1
	farm["heir_due"] = true
	var chosen: int = farm["kids"][2]["id"]
	main.game.refresh()
	await hand.frames(3)
	same(main.sheet_name, "heir", "die Wahl kommt von selbst")
	await hand.press("heir_menu")
	same(main.sheet_name, "menu", "das Menü geht trotzdem")
	await hand.press("save")
	await hand.press("slot:1")
	await hand.press("back")
	await hand.press("load")
	await hand.press("slot:1")
	await hand.frames(5)
	same(main.sheet_name, "heir", "nach dem Laden steht die Wahl wieder da")
	# Vorn steht die gelernte Erwachsene, dann der gelernte Erwachsene, das kleine Kind zuletzt.
	var cards: Array = main.sheet.page.buttons.map(func(b: Button) -> String: return b.get_meta("id"))
	var kids: Array = farm_kids()
	same(cards.slice(0, 3), ["heir:%d" % kids[1], "heir:%d" % kids[2], "heir:%d" % kids[0]], "Reihenfolge der Karten")
	await hand.press("heir:%d" % chosen)
	await hand.frames(3)
	if hand.device != "mouse":
		ok(main.sheet.page.buttons.any(func(b: Button) -> bool: return b.has_focus() and b.get_meta("id") == "heir_no"), "vorgewählt ist der Rückweg")
	await hand.press("heir_no")
	same([main.sheet_name, main.game.play.session.game.state["farms"][0]["heir_due"]], ["heir", true], "noch nichts übergeben")
	await hand.press("heir:%d" % chosen)
	await hand.press("heir_yes")
	await hand.frames(5)
	var after: Dictionary = main.game.play.session.game.state["farms"][0]
	same([main.sheet_name, after["heir_due"], after["head"]["name"], after["lead"]], ["", false, "Hinnerk", "carpenter"], "der Hof ist übergeben")
	await hand.option("cows", "look")
	same(yard().mode, "tiles", "danach geht es weiter")
	await hand.leave()


## Abschluss mit acht Meldungen: Ein Todesfall am eigenen Hof steht auf Seite 1, auch wenn der Kern ihn zuletzt nennt.
func _report_order() -> void:
	await _start(7, 1, 4)
	await hand.hold_end()
	for i: int in 600:
		if main.sheet_name == "report":
			break
		await hand.frames()
	var lines: Array = []
	for n: int in 7:
		lines.append({"key": "CLOSE_MILK", "args": {"n": n + 1}})
	var died: Dictionary = {"name": "Harm", "farm": me()["name"]}
	lines.append({"key": "HEAD_DIED", "args": died})
	main.game.play.reports[0]["lines"] = lines
	main._dirty = true
	await hand.frames(3)
	var shown: Array = main.sheet.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok(shown.has(Texts.say("HEAD_DIED", died)), "der Todesfall steht auf Seite 1")
	await hand.press("next")


## Viele Kühe im Verkaufsfenster: Die Liste nimmt den freien Platz und zeigt nur ganze Zeilen, die Köpfe stehen über den Spalten.
## Stufe und Talentbäume: öffnen, lernen, blättern, Truhe, Meisterstück, benutzen. Immer mit Weg zurück.
func _talents() -> void:
	await _start(7, 1, 4)
	var state: Dictionary = main.game.play.session.game.state
	var farm: Dictionary = state["farms"][0]
	farm["xp"] = 100000
	farm["traits"] = []
	main.game.refresh()
	await hand.frames(3)
	await hand.learn("cow_eye")
	same([yard().mode, _level("cow_eye")], ["talents", 1], "einmal gelernt, das Fenster bleibt offen")
	await hand.learn("full_pails")
	same(_level("full_pails"), 0, "Reihe 2 ist mit einem Punkt noch zu")
	for id: String in ["cow_eye", "calm_hand", "calm_hand", "full_pails", "full_pails", "quirk_nose", "quirk_nose", "calf_luck", "calf_luck", "hay_saver", "hay_saver", "cow_whisperer"]:
		await hand.learn(id)
	same([_level("hay_saver"), _level("cow_whisperer")], [2, 1], "Baum voll, Meisterstück genommen")
	await hand.learn("breeding_bull")
	same(_level("breeding_bull"), 0, "nur eins von beiden")
	await hand.leave()
	await _talent_layout()
	same(yard().mode, "yard", "zurück auf den Hof")
	for id: String in ["crop_rotation", "crop_rotation", "sparing_hand", "sparing_hand", "full_sheaves", "full_sheaves", "dung_expert", "dung_expert", "deep_furrows", "deep_furrows", "early_riser", "early_riser", "all_hands"]:
		await hand.learn(id)
	for id: String in ["haggling", "haggling", "good_name", "good_name", "stone_face", "stone_face", "charmer", "charmer", "farmer_cunning", "farmer_cunning", "good_nursery", "good_nursery", "handshake"]:
		await hand.learn(id)
	same([_level("all_hands"), _level("handshake")], [1, 1], "Meisterstücke in Feld und Schnack")
	await hand.leave()
	await hand.use_master("handshake", 0)
	same(farm["armed"], true, "Handschlag liegt bereit")
	var offer: int = int(main.game._view["offers"][0]["id"])
	await hand.leave()
	await hand.use_master("cow_whisperer", offer)
	same((farm["used"] as Array).has("cow_whisperer"), true, "Kuhflüsterer benutzt")
	await hand.leave()
	same(main.game.play.session.game.state["farms"][0]["used"].has("all_hands"), false, "im Frühling keine Ernte zu verschenken")


func _sidelines() -> void:
	await _start(7, 1, 4)
	var state: Dictionary = main.game.play.session.game.state
	var farm: Dictionary = state["farms"][0]
	farm["money"] = 3000
	farm["retired"] = false
	main.game.refresh()
	await hand.frames(3)
	var money: int = farm["money"]
	await hand.perform({"type": "buy_sideline", "farm": 0, "sideline": "henhouse"})
	same([farm["sidelines"].has("henhouse"), money - int(farm["money"])], [true, 96], "Der Hühnerstall kostet 8 Groschen")
	# Was schon dasteht oder noch nicht geht, nennt den Grund und hat keinen Knopf.
	var reasons: Dictionary = {}
	for t: Dictionary in main.game.yard.window["tiles"]:
		reasons[t["id"]] = t["reason"]
	same([reasons["henhouse"], reasons["spinning"]], [Texts.reason("already_owned"), Texts.reason("mudder_busy")], "Gekauft bleibt gekauft, das Spinnrad wartet")
	await hand.perform({"type": "buy_sideline", "farm": 0, "sideline": "garden"})
	await hand.leave()
	await hand.go_to("side0")
	same(main.game.yard.place()["name"], Texts.say("SIDELINE_HENHOUSE"), "Der Stall ist auf dem Hof anwählbar")
	money = farm["money"]
	await hand.perform({"type": "clear_sideline", "farm": 0, "sideline": "henhouse"})
	same([farm["sidelines"].keys(), farm["money"]], [["garden"], money], "Räumen gibt kein Geld zurück")
	same(main.game.yard.mode, "yard", "Danach steht man wieder auf dem Hof")
	ok(main.game.yard.place("side0")["name"] == Texts.say("UI_SIDE_FREE"), "Der Platz ist wieder frei")


## Krug und Familie: Antrag mit Zutaten, Lehre mit Umschlag, Umlernen, was die gelernten Kinder tun sollen.
func _family() -> void:
	await _start(7, 1, 4)
	var state: Dictionary = main.game.play.session.game.state
	var farm: Dictionary = state["farms"][0]
	farm["partner"] = {}
	farm["kids"] = []
	farm["proposed"] = false
	farm["suitors"] = [{"id": 8001, "name": "Elske", "female": true, "kind": "diligent", "look": 0}]
	farm["money"] = 3000
	farm["xp"] = TalentRules.xp_for(main.data, 5)
	farm["traits"] = [{"id": "cow_eye", "level": 1}]
	farm["relearned"] = 0
	main.game.refresh()
	await hand.frames(3)
	var money: int = farm["money"]
	await hand.perform({"type": "relearn", "farm": 0})
	same([farm["traits"], money - int(farm["money"])], [[], 120], "Umlernen kostet 10 Groschen")
	farm["traits"] = [{"id": "cow_eye", "level": 1}]
	main.game.refresh()
	await hand.frames(3)
	await hand.leave()
	money = farm["money"]
	await hand.perform({"type": "relearn", "farm": 0})
	same(money - int(farm["money"]), 240, "beim zweiten Mal 10 Groschen mehr")
	await hand.leave()
	money = farm["money"]
	var days: int = farm["days"]
	await hand.propose({"type": "propose", "farm": 0, "suitor": 8001, "present": true, "dance": true, "brag": false})
	same([farm["proposed"], money - int(farm["money"]) >= 48 - 200, days - int(farm["days"]) >= 0], [true, true, true], "gefragt, mit Geschenk und Tanz")
	var sent: Dictionary = main.game.play.session.log.back()
	same([sent["type"], sent["present"], sent["dance"], sent["brag"]], ["propose", true, true, false], "genau der gewählte Antrag")
	await hand.leave()
	var born: int = int(state["round"]) - 12
	var kid: Dictionary = {"id": 9001, "name": "Gesche", "female": true, "born": born, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1}
	farm["kids"] = [kid, kid.merged({"id": 9002, "name": "Wiebke", "learned": "smith"}, true), kid.merged({"id": 9003, "name": "Jan", "female": false, "learned": "office"}, true)]
	farm["money"] = 3000
	main.game.refresh()
	await hand.frames(3)
	await hand.apprentice({"type": "apprentice", "farm": 0, "child": 9001, "trade": "carpenter", "bribe": true})
	sent = main.game.play.session.log.back()
	same([sent["type"], sent["child"], sent["trade"], sent["bribe"]], ["apprentice", 9001, "carpenter", true], "Lehre mit Umschlag")
	await hand.leave()
	await hand.perform({"type": "plan_field", "farm": 0, "field": 1, "crop": "rest"})
	same(farm["fields"][1]["plan"], "rest", "Feld 2 soll brach liegen")
	await hand.leave()
	var good: String = main.game._view["me"]["wish"].keys()[0]
	var price: int = (int(main.game._view["market"][good]["price"]) * 120 + 99) / 100
	await hand.perform({"type": "set_wish", "farm": 0, "good": good, "price": price})
	same(farm["wish"][good], price, "Verkaufsplan gesetzt")
	await hand.leave()
	same(yard().mode, "yard", "zurück auf den Hof")


## Freie Punkte liegen neben allen Feldern, und die beiden Spalten stehen spiegelgleich zur Truhe.
func _talent_layout() -> void:
	# Mit so vielen Punkten, wie im Spiel vorkommen: Stufe 16, nach dem vollen Baum ein paar frei.
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	var before: int = farm["xp"]
	farm["xp"] = TalentRules.xp_for(main.data, 16)
	main.game.refresh()
	await hand.frames(3)
	await hand.option("people", "talents")
	await hand.frames(4)
	Pen.seen = []
	Pen.watch = true
	yard().touch()
	await hand.frames(3)
	Pen.watch = false
	var fields: Array = Pen.seen.filter(func(s: Array) -> bool: return str(s[1]).begins_with("ui_talentfeld_"))
	var free: Array = Pen.seen.filter(func(s: Array) -> bool: return str(s[1]) == "ui_freipunkt" or str(s[1]) == Texts.say("UI_FREE_POINTS") or str(s[1]) == str(yard()._view["me"]["talents"]["points"]))
	var chest: Array = Pen.seen.filter(func(s: Array) -> bool: return str(s[1]).begins_with("ui_meistertruhe_"))
	ok(fields.size() >= 6 and free.size() >= 3 and not chest.is_empty(), "gemessen: %d Felder, %d Teile der Punktanzeige, %d Truhe" % [fields.size(), free.size(), chest.size()])
	for f: Array in fields:
		for p: Array in free:
			ok(not (f[2] as Rect2).intersects(p[2]), "Punktanzeige %s liegt auf dem Feld %s" % [p[2], f[2]])
	var middles: Array = fields.map(func(f: Array) -> float: return (f[2] as Rect2).get_center().x)
	if not chest.is_empty() and not middles.is_empty():
		var mirrored: float = (float(middles.min()) + float(middles.max())) / 2.0
		ok(absf(mirrored - (chest[0][2] as Rect2).get_center().x) <= 1.0, "Spalten um %s, Truhe um %s" % [mirrored, (chest[0][2] as Rect2).get_center().x])
	await hand.leave()
	farm["xp"] = before
	main.game.refresh()
	await hand.frames(3)


func _level(id: String) -> int:
	for t: Dictionary in main.game.play.session.game.state["farms"][0]["traits"]:
		if t["id"] == id:
			return int(t["level"])
	return 0


func _sell_list() -> void:
	await _start(7, 1, 4)
	_more_cows(9)
	main.game.refresh()
	await hand.frames(3)
	main.game.open_trade()
	await hand.frames(6)
	var trade: Control = main.game.trade
	var high: float = trade.list.size.y
	var row: int = trade.ROW_HIGH + trade.ROW_GAP
	ok(high >= 3 * row and is_zero_approx(fmod(high + trade.ROW_GAP, row)), "nur ganze Zeilen, Höhe %s" % high)
	var heads: Array = trade._heads.get_children().slice(1)
	var line: Button = trade.find("own:%d" % trade.current)
	var cells: Array = line.get_child(0).get_children()
	for i: int in cells.size():
		var off: float = (heads[i].global_position.x - cells[i].global_position.x) / heads[i].get_global_transform().get_scale().x
		ok(absf(off + 5.0) < 1.5, "Kopf über der Spalte %d, Abstand %s" % [i, off])
	# Die gewählte Zeile liegt immer ganz im sichtbaren Teil: beim Öffnen mit einer Kuh weit unten, beim Weitergehen,
	# nach dem Umsortieren, nach der Rückkehr aus dem Preisblatt und nach dem Verkaufen.
	await hand.press("trade_close")
	await hand.frames(3)
	main.game.open_trade(int(trade._rows[-1]))
	await hand.frames(8)
	_row_seen("Öffnen mit der untersten Kuh")
	await hand.press("own:%d" % trade._rows[-1])
	await hand.press("sort1:name")
	await hand.frames(6)
	_row_seen("Sortieren")
	await hand.press("sort1:name")
	await hand.frames(6)
	_row_seen("Sortieren andersherum")
	if hand.device != "mouse":
		await hand.press("own:%d" % trade._rows[0])
		await hand.press("own:%d" % trade._rows[0])
		for way: String in ["down", "up"]:
			await hand.press("trade_close")
			await hand.frames(3)
			main.game.open_trade(int(trade._rows[0 if way == "down" else -1]))
			await hand.frames(8)
			for i: int in 8:
				await hand.command(way)
				await hand.frames(3)
				_row_seen("weiter nach %s, Schritt %d" % [way, i])
	await hand.press("own:%d" % trade._rows[-1])
	await hand.press("list")
	await hand.press("form_close")
	await hand.frames(6)
	_row_seen("Rückkehr aus dem Preisblatt")
	await hand.press("own:%d" % trade._rows[-1])
	await hand.press("to_market")
	await hand.frames(8)
	_row_seen("Verkaufen")
	await hand.press("trade_close")


## Nach dem Ändern des Preises muss man wieder auf „Anbieten“ kommen, auch mit einer Macke darüber.
func _list_form() -> void:
	await _start(7, 1, 4)
	var cow: Dictionary = main.game.play.session.game.state["farms"][0]["cows"][0]
	cow["quirks"] = ["glutton"]
	cow["revealed"] = true
	cow["sale"] = {}
	main.game.refresh()
	# Nur bei dieser Größe führte kein Weg zurück.
	var was: Vector2i = root.size
	root.size = Vector2i(3840, 2118)
	main.game.open_trade(int(cow["id"]))
	await hand.frames(6)
	await hand.press("own:%d" % cow["id"])
	await hand.press("list")
	await hand.press("price:+12")
	await hand.press("floor:-12")
	await hand.press("tell:glutton")
	await hand.press("list_go")
	ok(hand.trouble == "", "Anbieten ist nach dem Preis erreichbar: " + hand.trouble)
	same(moves().map(func(m: Dictionary) -> String: return m["type"]), ["list_cow"], "die Kuh steht am Markt")
	await hand.press("trade_close")
	root.size = was


## Fällt der eigene Hof, sieht man das sofort und nicht erst nach der letzten Runde. Danach geht es bis zum Endstand.
func _fallen() -> void:
	await _start(7, 1, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["money"] = -1000000
	farm["bust"] = 2
	var round_: int = main.game.play.session.game.state["round"]
	await hand.hold_end()
	for i: int in 900:
		if main.sheet_name != "":
			break
		await process_frame
	same([main.sheet_name, farm["alive"]], ["report", false], "das Abschlussblatt zum Untergang")
	var report: Dictionary = main.game.play.reports[0]
	same(int(report.get("round", -1)), round_, "von der Runde, in der er fiel")
	ok((report.get("lines", []) as Array).any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_FARM_LOST"), "mit der Zeile, dass der Hof weg ist")
	var rows: Array = Words.money_bill(report, farm["name"]).map(func(r: Array) -> String: return r[0])
	ok(rows.has("UI_BILL_WRITTEN_OFF") and not rows.has("UI_BILL_REST"), "die gestrichene Schuld heißt auch so: %s" % [rows])
	await hand.press("next")
	for i: int in 3000:
		if main.sheet_name == "over":
			break
		await process_frame
	same(main.sheet_name, "over", "die Nachbarn spielen zu Ende")
	await hand.press("again")
	same(main.sheet_name, "start", "und zurück zum Startbild")


## Spielen nach dem Untergang aller Menschen (einer oder zwei) nur noch die Nachbarn, kommt man ins Menü: speichern, zum Startbild, laden.
func _fallen_watching() -> void:
	for humans: int in [1, 2]:
		if humans == 1:
			await _start(7, 1, 4)
		else:
			await hand.begin(7, 1, 4, humans)
		var state: Dictionary = main.game.play.session.game.state
		for h: int in humans:
			state["farms"][h]["money"] = -1000000
			state["farms"][h]["bust"] = 2
		var slot: String = "slot:%d" % humans
		var read: int = 0
		for i: int in 9000:
			await process_frame
			if hand.trouble != "" or main.sheet_name == "" and main.game.play.watching():
				break
			if main.sheet_name == "handover":
				await hand.press("seat")
			elif main.sheet_name == "report":
				read += 1
				await hand.press("next")
			elif main.sheet_name == "" and main.game.awake and not main.game._dirty and main.game.play.actor() == main.game.viewer and main.game.viewer >= 0 and main.game.play.reports[main.game.viewer].is_empty():
				await hand.hold_end()
		ok(read >= humans, "jeder hat sein Blatt gelesen: %d von %d" % [read, humans])
		await hand.frames(3)
		await _watch_menu()
		same(main.sheet_name, "menu", "das Menü geht auf, während die Nachbarn spielen")
		if main.sheet_name != "menu":
			return
		var round_: int = main.game.play.session.game.state["round"]
		await hand.frames(30)
		same(int(main.game.play.session.game.state["round"]), round_, "solange das Menü offen ist, ruht die Partie")
		await hand.press("save")
		await hand.press(slot)
		await hand.press("back")
		await hand.press("continue")
		for i: int in 900:
			if int(main.game.play.session.game.state["round"]) > round_:
				break
			await process_frame
		ok(int(main.game.play.session.game.state["round"]) > round_, "danach spielen die Nachbarn weiter")
		await _watch_menu()
		await hand.press("to_start")
		same(main.sheet_name, "start", "zum Startbild")
		await hand.press("load")
		await hand.press(slot)
		await hand.frames(3)
		same([main.sheet_name, main.game.play.session.game.state["farms"][0]["alive"]], ["", false], "der Stand nach dem Untergang lädt")
		await _watch_menu()
		await hand.press("news")
		await hand.press("back")
		await hand.press("continue")
		for i: int in 6000:
			if main.sheet_name != "":
				break
			await process_frame
		same(main.sheet_name, "over", "und läuft bis zum Endstand")
		await hand.press("again")


## Menü, während man nur zuschaut: Menütaste, Esc oder der Knopf.
func _watch_menu() -> void:
	match hand.device:
		"pad":
			for down: bool in [true, false]:
				hand.pad(JOY_BUTTON_START, down)
				await hand.frames()
		"keys":
			for down: bool in [true, false]:
				hand.key(KEY_ESCAPE, down)
				await hand.frames()
		"mouse":
			var found: Array = main.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.name == "WatchMenu" and b.is_visible_in_tree())
			if not found.is_empty():
				await hand._click_at((found[0] as Button).get_global_rect().get_center())
	await hand.frames(3)


## Zwei Menschen an einem Gerät: Jeder, dessen Hof fällt, bekommt genau einmal das Gerät und sein Blatt.
## Fall: [wer fällt, in der letzten Runde, erwartet ab dem Ende des zweiten Zugs]
func _fallen_two() -> void:
	# In der ersten Runde ist Hof 1 vor Hof 0 dran: Beim Abschluss liegt das Gerät also bei Hof 0.
	for case: Array in [
			[[0], false, ["Platz 0", "Blatt 0 weg", "Platz 1", "Blatt 1", "Zug 1"]],
			[[1], false, ["Platz 1", "Blatt 1 weg", "Platz 0", "Blatt 0", "Zug 0"]],
			[[0, 1], false, ["Platz 0", "Blatt 0 weg", "Platz 1", "Blatt 1 weg", "Ende"]],
			[[0], true, ["Platz 0", "Blatt 0 weg", "Ende"]],
			[[1], true, ["Blatt 0", "Platz 1", "Blatt 1 weg", "Ende"]]]:
		await hand.begin(7, 1, 4, 2)
		var state: Dictionary = main.game.play.session.game.state
		for h: int in case[0]:
			state["farms"][h]["money"] = -1000000
			state["farms"][h]["bust"] = 2
		if case[1]:
			state["rounds"] = int(state["round"]) + 1
		var seen: Array = []
		var turns: int = 0
		for i: int in 9000:
			await process_frame
			if hand.trouble != "":
				break
			if main.sheet_name == "handover":
				await hand.press("seat")
				seen.append("Platz %d" % main.game.viewer)
			elif main.sheet_name == "report":
				var who: int = main.game.viewer
				var lost: bool = (main.game.play.reports[who]["lines"] as Array).any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_FARM_LOST" and e["args"]["farm"] == state["farms"][who]["name"])
				seen.append("Blatt %d%s" % [who, " weg" if lost else ""])
				await hand.press("next")
			elif main.sheet_name == "over":
				seen.append("Ende")
				break
			elif main.sheet_name == "" and main.game.awake and not main.game._dirty and main.game.play.actor() == main.game.viewer and main.game.viewer >= 0 and main.game.play.reports[main.game.viewer].is_empty():
				seen.append("Zug %d" % main.game.viewer)
				if turns == 2:
					break
				turns += 1
				await hand.hold_end()
		# Ab dem, was nach dem zweiten Zug kommt.
		var from: int = 0
		var done: int = 0
		while done < 2 and from < seen.size():
			done += 1 if str(seen[from]).begins_with("Zug") else 0
			from += 1
		same(seen.slice(from), case[2], "es fällt %s%s: %s" % [case[0], ", letzte Runde" if case[1] else "", seen])


## Eine aufgegebene Partie meldet sich im selben Bild nicht mehr, auch wenn sie noch ein Blatt offen hätte.
func _late_signal() -> void:
	for to_start: bool in [true, false]:
		await _start(7, 1, 4)
		var old: Control = main.game
		old.play.reports[old.viewer] = {"round": 1}
		main.close()
		if to_start:
			main.show_start()
		else:
			main.start_new()
		await hand.frames(3)
		same(main.sheet_name, "start" if to_start else "", "nach %s bleibt es dabei" % ("„Zum Startbild“" if to_start else "„Neue Partie“"))
		if main.sheet_name not in ["start", ""]:
			return


## In jedem Blatt und im Handelsfenster führt von jedem Knopf ein Weg mit den Pfeilen zu jedem anderen, so wie Godot
## die Nachbarn oben, unten, links und rechts wählt. „jeder Knopf“ klickt nur mit der Maus und nur auf dem Hof.
func _arrows() -> void:
	if hand.device != "pad":
		return
	var was: Vector2i = root.size
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3840, 2118)]:
		root.size = size
		await hand.frames(4)
		var at: String = "%dx%d " % [size.x, size.y]
		main.show_start()
		await _all_reach(at + "Startbild")
		await hand.press("count:8")
		await hand.press("more")
		await _all_reach(at + "Startbild mit acht Höfen und mehr")
		main.show_help("start")
		await _all_reach(at + "Hilfe")
		main.show_settings("start")
		await _all_reach(at + "Einstellungen")
		main._open("crash", "", Vector2(300, 130))
		await _all_reach(at + "Absturzfrage")
		await _start(17, 2, 8)
		main.show_menu()
		await _all_reach(at + "Menü")
		main.save_to("1", true)
		main.save_to("2", true)
		for saving: bool in [true, false]:
			main.show_slots(saving, "menu")
			await _all_reach(at + ("Speichern" if saving else "Laden"))
		main._on_wants("news")
		await _all_reach(at + "Meldungen")
		main._on_wants("short")
		await _all_reach(at + "Warnung")
		main._on_wants("handover")
		await _all_reach(at + "Weitergeben")
		main.close()
		var f9 := InputEventKey.new()
		f9.keycode = KEY_F9
		f9.pressed = true
		main._input(f9)
		await _all_reach(at + "Fehlerbericht")
		await hand.press("bug_cancel")
		await _start(7, 1, 4)
		var state: Dictionary = main.game.play.session.game.state
		var farm: Dictionary = state["farms"][0]
		for kid: Array in [["Fiete", 4], ["Wiebke", 30], ["Hinnerk", 28], ["Antje", 26]]:
			farm["kids"].append({"id": state["next_id"], "name": kid[0], "female": false, "born": -int(kid[1]), "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1})
			state["next_id"] += 1
		farm["heir_due"] = true
		main.game.refresh()
		await hand.frames(6)
		await _all_reach(at + "Erbenwahl")
		await hand.press("heir:%d" % farm["kids"][0]["id"])
		await _all_reach(at + "Erbenwahl, Rückfrage")
		await _start(7, 1, 4)
		await hand.hold_end()
		for i: int in 600:
			if main.sheet_name == "report":
				break
			await process_frame
		await _all_reach(at + "Abschluss")
		await hand.press("next")
		# Die letzte Runde: Feierabend, Abschlussblatt, weiter, Endstand.
		await _start(7, 1, 8)
		main.game.play.session.game.state["rounds"] = int(main.game.play.session.game.state["round"]) + 1
		await hand.hold_end()
		for i: int in 900:
			if main.sheet_name == "report":
				await hand.press("next")
			if main.sheet_name == "over":
				break
			await process_frame
		same(main.sheet_name, "over", at + "der Endstand ist da")
		await _all_reach(at + "Endstand")
		await _start(7, 1, 4)
		_more_cows(9)
		var cows: Array = main.game.play.session.game.state["farms"][0]["cows"]
		for i: int in 4:
			cows[i]["quirks"] = main.data["quirks"].keys().slice(0, i)
			cows[i]["revealed"] = true
			cows[i]["sale"] = {}
		main.game.refresh()
		main.game.open_trade(int(cows[0]["id"]))
		await _all_reach(at + "Stall verkaufen")
		for i: int in 4:
			await hand.press("own:%d" % cows[i]["id"])
			await hand.press("list")
			await _all_reach(at + "Anbieten mit %d Macken" % i)
			if i == 3:
				await hand.press("price:+120")
				await _all_reach(at + "Anbieten, Preis geändert")
				await hand.press("list_go")
				await _all_reach(at + "nach dem Anbieten")
			else:
				await hand.press("form_close")
		await hand.press("trade_close")
		await _start(21, 2, 4)
		await hand.hold_end()
		await hand.skip_film()
		await _all_reach(at + "Vogt")
		# Sein Klopfen kommt nach und nach, es soll nicht im nächsten Lauf gezählt werden.
		await create_timer(0.9).timeout
	root.size = was
	await hand.frames(4)


func _all_reach(where: String) -> void:
	await hand.frames(8)
	var buttons: Array = main.every_button().filter(func(b: Button) -> bool: return b.is_visible_in_tree())
	var lost: Array = []
	for from: Button in buttons:
		var seen: Dictionary = {from: true}
		var queue: Array = [from]
		while not queue.is_empty():
			var at: Control = queue.pop_front()
			for side: int in Driver.SIDES:
				var next: Control = at.find_valid_focus_neighbor(side)
				if next != null and not seen.has(next):
					seen[next] = true
					queue.append(next)
		var missing: Array = buttons.filter(func(b: Button) -> bool: return not seen.has(b))
		if not missing.is_empty():
			lost.append("%s → %s" % [from.get_meta("id"), missing.map(func(b: Button) -> String: return b.get_meta("id"))])
	print("Pfeile %s: %d Knöpfe, %d mit Lücke" % [where, buttons.size(), lost.size()])
	ok(not buttons.is_empty() and lost.is_empty(), "%s: jeder Knopf von jedem aus erreichbar, %d Knöpfe, fehlt %s %s" % [where, buttons.size(), lost.slice(0, 3), hand.trouble])


func _row_seen(when: String) -> void:
	var trade: Control = main.game.trade
	var line: Button = trade.find("own:%d" % trade.current)
	var inside: bool = line != null and trade.list.get_global_rect().grow(1).encloses(line.get_global_rect())
	ok(inside, "%s: gewählte Zeile im sichtbaren Teil, %s in %s" % [when, line.get_global_rect() if line != null else "keine", trade.list.get_global_rect()])


func _more_cows(count_: int) -> void:
	var state: Dictionary = main.game.play.session.game.state
	var cows: Array = state["farms"][0]["cows"]
	while cows.size() < count_:
		var cow: Dictionary = cows[0].duplicate(true)
		cow["id"] = state["next_id"]
		state["next_id"] += 1
		cows.append(cow)


func _shift(way: String) -> void:
	if hand.device == "pad":
		for value: float in [1.0, 0.0]:
			hand.axis(Driver.TRIGGER_AXES[way], value)
	else:
		for down: bool in [true, false]:
			hand.key(KEY_TAB, down, way == "prev")
	await hand.frames()


## Halb gedrückt und zitternd: genau ein Sprung. Und einmal reihum durch alles, was offen ist.
func _triggers() -> void:
	await _start(7, 1, 8)
	var open: Array[String] = yard().open_places()
	ok(open.size() >= 3, "genug offen: %s" % [open])
	await hand.go_to("market")
	if hand.device == "pad":
		for value: float in [0.2, 0.5, 0.59, 0.4]:
			hand.axis(JOY_AXIS_TRIGGER_RIGHT, value)
		same(yard().at, "market", "halb gedrückt tut nichts")
		for value: float in [0.61, 0.5, 0.65, 0.35, 0.9, 0.55, 1.0]:
			hand.axis(JOY_AXIS_TRIGGER_RIGHT, value)
		same(yard().at, open[0], "zittert: genau ein Sprung")
		hand.axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	else:
		await hand.command("next")
	var seen: Array[String] = [yard().at]
	for i: int in open.size() - 1:
		await hand.command("next")
		seen.append(yard().at)
		ok(yard()._flash[0] == yard().place()["pennants"].keys(), "der Wimpel leuchtet auf")
	same(seen, open, "RT besucht alles genau einmal, in der Reihenfolge der Wimpel")
	await hand.command("next")
	same(yard().at, open[0], "und kommt zum ersten zurück")
	await hand.command("prev")
	same(yard().at, open[-1], "LT geht rückwärts")
	# Draußen wechseln LB und RB den Ort, einmal reihum und wieder nach Hause.
	var here: String = yard().location
	var rounds: Array[String] = []
	for i: int in 5:
		await hand.command("page_next")
		await hand.settle()
		rounds.append(yard().location)
		same(yard().mode, "yard", "Ortswechsel öffnet nichts")
	same([rounds.size(), rounds[-1]], [5, here], "RB kommt nach fünf Orten zurück")
	await hand.command("page_prev")
	await hand.command("page_next")
	same(yard().location, here, "LB ist der Rückweg")
	# Von Fenster zu Fenster, ohne es zu schließen.
	await hand.option("cows", "look")
	var pages: Array = yard().places.filter(func(p: Dictionary) -> bool: return p["look"] != "").map(func(p: Dictionary) -> String: return p["id"])
	seen = [yard().at]
	for i: int in pages.size() - 1:
		await hand.command("page_next")
		same(yard().mode, "tiles", "Fenster bleibt offen")
		seen.append(yard().at)
	seen.sort()
	pages.sort()
	same(Array(seen), pages, "RB geht durch alle Fenster")
	await hand.command("page_next")
	await hand.command("page_prev")
	await hand.leave()
	felt(0, "Trigger und Schultertasten")
	# Tastenzählung mit RT, vom ungünstigsten Platz aus.
	var most: int = 0
	for id: String in yard().places.map(func(p: Dictionary) -> String: return p["id"]):
		yard().choose(id)
		var steps: int = 0
		while yard().at != "cows":
			await hand.command("next")
			steps += 1
		most = maxi(most, steps)
	counts.append("%2d  alle versorgen, vom ungünstigsten Platz aus mit RT, dann X" % (most + 1))


## Nur mit RT und X alles erledigen. Danach gibt es nichts mehr anzuspringen.
func _all_open() -> void:
	await _start(7, 3, 4)
	var from: int = hand.presses
	for i: int in 40:
		if yard().open_places().is_empty() or hand.trouble != "":
			break
		if not yard().open_places().has(yard().at):
			await hand.command("next")
		var before: int = moves().size()
		await hand.command("x")
		await hand.settle()
		if yard().mode == "count":
			await hand.command("a")
			await hand.settle()
			await hand.leave()
		if moves().size() == before:
			ok(false, "X tut nichts bei %s: %s" % [yard().at, yard()._note[0]])
			break
	same(yard().open_places(), [] as Array[String], "alles erledigt")
	count("alles Offene einer Runde erledigen, nur RT, X und A: %s" % [moves().map(func(m: Dictionary) -> String: return m["type"])], from)
	var at: String = yard().at
	await hand.command("next")
	same([yard().at, yard()._note[0]], [at, Texts.say("UI_ALL_DONE")], "Hinweis, und die Auswahl bleibt")
	Rumble.stop()
	motor.hits.clear()


## Wildes Drücken: Es ist immer etwas gewählt, und nichts zeigt ins Leere.
func _lost() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	await _start(9, 2, 6)
	var all: Array[String] = ["left", "right", "up", "down", "left", "right", "up", "down", "a", "a", "b", "x", "next", "prev", "page_next", "page_prev"]
	var modes: Dictionary = {}
	for i: int in RANDOM_COMMANDS:
		if main.game.trade.visible:
			await hand.press("trade_close")
		var c: String = all[dice.randi() % all.size()]
		await hand.command(c)
		if main.game._dirty:
			await hand.settle()
		var y: Control = yard()
		modes[y.mode] = int(modes.get(y.mode, 0)) + 1
		var good: bool = not y.place().is_empty() and main.game.map._marked == y.at
		match y.mode:
			"menu", "pick":
				good = good and y.choice in range(y.options().size())
			"tiles", "ask", "count":
				good = good and y.tile in range(y.window["tiles"].size())
		if y.mode == "count":
			var n: Dictionary = y.count_now()
			good = good and y.amount >= int(n["least"]) and y.amount <= int(n["most"])
		if y.mode == "ask":
			good = good and y.tile_now()["act"].has("ask")
		ok(good, "Auswahl verloren nach %s: %s %s %d %d" % [c, y.at, y.mode, y.choice, y.tile])
		if hand.trouble != "":
			return
	ok(modes.size() >= 5, "alle Zustände kamen vor: %s" % [modes])
	if main.game.trade.visible:
		await hand.press("trade_close")
	await hand.leave()
	Rumble.stop()
	motor.hits.clear()


## Feierabend: loslassen bricht ab, durchhalten beendet die Runde.
func _evening() -> void:
	await _start(7, 1, 4)
	var stops: int = motor.stops
	await hand.hold_end(0.6)
	same(moves().size(), 0, "losgelassen: kein Feierabend")
	same(yard().held_since, -1, "Balken weg")
	if hand.device == "pad":
		ok(motor.hits.size() >= 2 and motor.hits[0][1] < motor.hits[-1][1], "steigt an: %s" % [motor.hits])
		ok(motor.stops > stops, "Abbruch hält die Vibration an")
	motor.hits.clear()
	await create_timer(0.4).timeout
	same(motor.hits.size(), 0, "nach dem Abbruch ist Ruhe")
	var from: int = hand.presses
	await hand.hold_end()
	same(moves()[-1]["type"], "end_turn", "Feierabend")
	count("Feierabend (halten)", from)
	if hand.device == "pad":
		var jolt: Array = Rumble.PATTERNS["done"][0]
		ok(motor.hits.any(func(h: Array) -> bool: return h.slice(1) == jolt.slice(0, 3)), "endet mit einem Ruck")
		ok(motor.hits.size() <= Rumble.HOLD_STEPS + 1, "keine Stöße in den Zügen der anderen: %d" % motor.hits.size())
	else:
		same(motor.hits.size(), 0, "Tastatur vibriert nicht")
	await hand.until_free()
	Rumble.stop()
	motor.hits.clear()


func _bailiff() -> void:
	await _start(21, 2, 4)
	ok(main.game.bailiff_waits(), "der Vogt wartet")
	await hand.hold_end()
	ok(main.game.bailiff.visible, "der Vogt kommt zum Feierabend")
	await create_timer(0.9).timeout
	if hand.device == "pad":
		same(motor.hits.filter(func(h: Array) -> bool: return is_equal_approx(h[1], 0.1)).size(), 3, "klopft dreimal")
	else:
		same(motor.hits.size(), 0, "ohne Controller kein Klopfen")
	motor.hits.clear()
	await hand.skip_film()
	same(main.game.bailiff.buttons[0].get_theme_font("font"), Pixel.font(Pen.SMALL), "der Vogt spricht in der Schrift aus Punkten")
	var strip: FontFile = Pixel.font(Pen.LARGE)
	var minus: Rect2 = strip.get_glyph_uv_rect(0, Vector2i(strip.fixed_size, 0), "-".unicode_at(0))
	var clear: Array = [minus.position.x - 1, minus.end.x].map(func(x: float) -> float:
		return range(int(minus.size.y)).map(func(y: int) -> float: return strip.get_texture_image(0, Vector2i(strip.fixed_size, 0), 0).get_pixel(int(x), int(minus.position.y) + y).a).max())
	same(clear, [0.0, 0.0], "neben jedem Zeichen ist Luft, sonst zieht es Striche vom Nachbarn mit")
	# Sprechzeile und Leiste wachsen gleich, auch wo nur die Höhe oder nur die Breite für mehr reicht.
	var was: Vector2i = root.size
	for size: Vector2i in [Vector2i(3840, 2160), Vector2i(3840, 2118), Vector2i(1600, 1200)]:
		root.size = size
		await hand.frames(20)
		var said: Array = main.game.bailiff._scene.get_children().filter(func(n: Node) -> bool: return n is Label and not n.is_queued_for_deletion())
		same([root.size, said.is_empty()], [size, false], "der Vogt sagt etwas")
		if not said.is_empty():
			same(said[0].get_global_transform().get_scale().x, main.game.bailiff._holder.get_global_transform().get_scale().x, "Sprechzeile so groß wie die Leiste bei %s" % size)
	root.size = was
	await hand.frames(5)
	await hand.press("answer:honest")
	await hand.skip_film()
	await hand.press("bailiff_close")
	same(moves()[-1]["type"], "bailiff", "geantwortet")
	await hand.settle()
	await hand.hold_end()
	same(moves()[-1]["type"], "end_turn", "danach ist Feierabend")
	await hand.until_free()
	Rumble.stop()
	motor.hits.clear()


## Die Töne: zu jedem Anlass der richtige, Menüs hörbar, der Schalter wirkt und gilt nach dem Neustart.
func _sounds() -> void:
	await _start(7, 1, 4)
	same([Settings.sound, Settings.volume, Sound.looping()], [true, 8, "schleife_hof_sommer"], "ab Werk an, im Sommer läuft der Hof")
	Sound.heard.clear()
	if hand.device != "mouse":
		await hand.command("right")
		await hand.frames(2)
		same(Sound.heard, ["menue_waehlen"] as Array[String], "Auswahl wandert")
	Sound.heard.clear()
	await hand.perform({"type": "sell_good", "farm": 0, "good": "milk", "qty": 1})
	await hand.settle()
	ok(Sound.heard.has("muenze_auf"), "Verkaufen klimpert: " + str(Sound.heard))
	await hand.leave()
	Sound.heard.clear()
	main.game.act({"type": "sell_good", "farm": 0, "good": "milk", "qty": 100000})
	await hand.frames(2)
	same(Sound.heard, ["menue_geht_nicht"] as Array[String], "Absage")
	await hand.frames(20)
	Sound.heard.clear()
	await hand.hold_end()
	await hand.until_free()
	await create_timer(2.0).timeout
	ok(Sound.heard.has("feierabendglocke") and Sound.heard.has("hahn_1"), "Glocke, dann der Hahn: " + str(Sound.heard))
	await hand.menu()
	await hand.press("settings")
	await hand.press("quieter")
	same([Settings.volume, Sound.volume], [7, 7], "leiser")
	await hand.press("sound")
	Sound.heard.clear()
	await hand.press("back")
	await hand.press("continue")
	if hand.device != "mouse":
		await hand.command("right")
	await hand.frames(3)
	same([Settings.sound, Sound.looping(), Sound.heard.size()], [false, "", 0], "aus heißt aus")
	Settings.read()
	same([Settings.sound, Settings.volume], [false, 7], "gilt auch nach dem Neustart")
	Settings.sound = true
	Settings.volume = 8
	Settings.write()
	Sound.enabled = true
	Sound.volume = 8


## Der Schalter im Menü: Probe beim Einschalten, bei „aus“ kein einziger Aufruf, gilt auch nach dem Neustart.
func _vibration() -> void:
	await _start(7, 1, 4)
	await hand.menu()
	await hand.press("vibration")
	ok(not Settings.vibration and not Rumble.enabled, "ausgeschaltet")
	felt(0, "beim Ausschalten")
	await hand.press("continue")
	await hand.command("x")
	await hand.option("cows", "sell")
	await hand.command("a")
	await hand.command("a")
	await hand.settle()
	await hand.leave()
	await hand.hold_end(0.6)
	await hand.hold_end()
	await hand.until_free()
	same(motor.hits.size(), 0, "aus heißt aus")
	main.queue_free()
	await hand.frames(3)
	Settings.vibration = true
	main = Main.instantiate()
	root.add_child(main)
	hand.main = main
	await hand.arrive()
	ok(not Settings.vibration and not Rumble.enabled, "nach dem Neustart noch aus")
	await _start(7, 1, 4)
	await hand.menu()
	await hand.press("vibration")
	ok(Settings.vibration and Rumble.enabled, "wieder an")
	felt(1, "Probe beim Einschalten")
	await hand.press("continue")
	# Fensterwechsel mitten im Halten: Vibration aus, nichts gilt mehr als gedrückt.
	await hand.settle()
	hand._hold(true)
	await create_timer(0.6).timeout
	var stops: int = motor.stops
	main.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	if hand.device == "pad":
		ok(motor.stops > stops, "Fokusverlust hält an")
	same(yard().held_since, -1, "und bricht den Feierabend ab")
	hand._hold(false)
	motor.hits.clear()


# --- Nur mit der Maus -------------------------------------------------------------------------------

## Was mit der Maus gehen muss: Karte füllt jedes Fenster, jedes Zeichen erklärt sich, Wimpel führen hin, Menge, offene
## Arbeit und die Warnung vor dem Feierabend haben Knöpfe.
func _pointer() -> void:
	if hand.device != "mouse":
		return
	await _start(7, 1, 4)
	var was: Vector2i = root.size
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(3840, 2118), Vector2i(3840, 2160)]:
		root.size = window
		await hand.frames(3)
		for place: String in ["cows", "market", "lord", "workshop", "smith"]:
			await hand.leave()
			await hand.travel(place)
			await hand.settle()
			var map: Control = main.game.map
			for level: int in map.levels_now():
				map.set_zoom(level)
				await hand.frames(2)
				var from: Vector2 = map.to_screen(Vector2.ZERO)
				var to: Vector2 = map.to_screen(Vector2(map.plan["size"][0], map.plan["size"][1]))
				ok(from.x <= 0.5 and from.y <= 0.5 and to.x >= main.size.x - 0.5 and to.y >= main.size.y - 0.5, "%s bei %s, Zoom %d: die Karte füllt das Fenster (%s bis %s, %s)" % [place, window, level, from, to, main.size])
	root.size = was
	await hand.frames(3)
	await hand.leave()
	await hand.travel("cows")
	await hand.settle()

	# Jedes Zeichen der Leiste erklärt sich.
	for i: int in 8:
		ok(yard().tip_at(Vector2(106 + 38 * i + 8, 9)) != "", "Zeichen %d der Leiste hat einen Hinweis" % i)
	for at: Vector2 in [Vector2(46, 9), Vector2(yard().room().x - 60, 9), Vector2(18, 20), yard().zones["end"].get_center()]:
		ok(yard().tip_at(at) != "", "Hinweis bei %s" % at)
	await hand._click_at(yard().zones["btn:talents"].get_center() * yard().unit())
	await hand.settle()
	same(yard().mode, "talents", "Klick aufs Porträt öffnet die Talente")
	await hand.leave()

	# Jeder Wimpel führt hin.
	var flags: Array = yard().zones.keys().filter(func(id: String) -> bool: return id.begins_with("pennant:"))
	ok(not flags.is_empty(), "es hängt ein Wimpel")
	for id: String in flags:
		await hand.leave()
		await hand.settle()
		var at: Vector2 = yard().zones[id].get_center()
		await hand._click_at(at * yard().unit())
		await hand.settle()
		same(yard().tip_after_click(at.round()), "", "%s: nach dem Klick verdeckt kein Schild das Fenster" % id)
		ok(yard().mode != "yard" and yard().place()["pennants"].has(id.get_slice(":", 1)), "%s führt hin (%s, %s)" % [id, yard().at, yard().mode])

	# Heu kaufen: zählen mit Knöpfen, gedrückt halten, bestätigen.
	await hand.leave()
	await hand.option("hay", "hay_buy")
	same(yard().mode, "count", "Mengenwahl offen")
	for id: String in ["btn:left", "btn:right", "btn:prev", "btn:next", "btn:x", "btn:a", "btn:b"]:
		ok(yard().zones.has(id), "Knopf %s" % id)
	var plus: Vector2 = yard().zones["btn:right"].get_center() * yard().unit()
	hand._mouse(plus)
	hand._mouse(plus, MOUSE_BUTTON_LEFT, true)
	await create_timer(0.8).timeout
	hand._mouse(plus, MOUSE_BUTTON_LEFT, false)
	await hand.frames(2)
	ok(yard().amount > 3, "gedrückt halten zählt weiter: %d" % yard().amount)
	var amount: int = yard().amount
	await hand.command("a")
	same(moves()[-1], {"farm": 0, "type": "buy_good", "good": "hay", "qty": amount}, "gekauft")
	await hand.leave()

	# Milch steht immer da, ohne Milch gesperrt mit Grund.
	await hand.go_to("cows")
	var milk: Array = yard().options().filter(func(o: Dictionary) -> bool: return o["id"] == "milk")
	ok(milk.size() == 1 and (milk[0]["reason"] != "") == (int(me()["stock"]["milk"]) == 0), "Milch verkaufen steht im Stall")
	await hand.leave()

	# Kurz auf Feierabend: was offen ist, jede Zeile führt hin.
	await hand.settle()
	await hand._click_at(yard().zones["end"].get_center() * yard().unit())
	await hand.settle()
	same(yard().mode, "work", "kurz getippt zeigt die offene Arbeit")
	if yard().mode == "work":
		var end: Vector2 = yard().zones["end"].get_center()
		same(yard().tip_at(end), "", "kein Schild über der offenen Arbeit")
		same(yard().tip_after_click(end), "", "gleich nach dem Klick hängt nichts")
		var first: String = main.game.open_work()[0]["place"]
		await hand._click_at(yard().zones["work:0"].get_center() * yard().unit())
		await hand.settle()
		same(yard().at, first, "die Zeile führt hin")
	await hand.leave()

	# Zu wenig Geld: erst die Warnung, dann geht es trotzdem.
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["bailiff"] = "honest"
	farm["money"] = 12
	main.game.refresh()
	await hand.frames(3)
	var round_: int = main.game.play.view(0)["round"]
	await hand.settle()
	hand._hold(true)
	for i: int in 100:
		if main.sheet_name == "short":
			break
		await create_timer(0.05).timeout
	hand._hold(false)
	await hand.frames(3)
	same(main.sheet_name, "short", "die Warnung kommt")
	ok(hand.find("sell_more") != null and hand.find("end_anyway") != null, "beide Knöpfe")
	if main.sheet_name == "short":
		for id: String in ["sell_more", "go_work", "end_anyway"]:
			var b: Button = hand.find(id)
			ok(b == null or main.sheet.get_global_rect().encloses(b.get_global_rect()), "Knopf ganz im Blatt: " + id)
	if main.sheet_name == "short":
		await hand.press("sell_more")
		same([yard().at, yard().mode], ["goods", "tiles"], "zum Verkaufen")
	same(main.game.play.view(0)["round"], round_, "die Runde läuft noch")


## Acker ohne Saat: „Hafer kaufen“, kaufen, säen, nur mit der Maus. Und die Reserve beim Verkaufen.
func _seed() -> void:
	if hand.device != "mouse":
		return
	await _start(7, 0, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["stock"]["oats"] = 0
	farm["money"] = 2000
	main.game.refresh()
	var empty: int = me()["sow_now"].size()
	var fallow: int = me()["fields"].filter(func(f: Dictionary) -> bool: return f["crop"] == "").size() - empty
	var need: int = empty * int(me()["seed"]["oats"])
	await hand.option("fields", "seed_buy")
	same([yard().mode, yard().amount], ["count", need], "Mengenwahl mit der fehlenden Menge")
	await hand.command("a")
	await hand.settle()
	same(me()["stock"]["oats"], need, "gekauft")
	await hand.leave()
	await hand.option("fields", "work_all")
	await hand.settle()
	same(me()["fields"].filter(func(f: Dictionary) -> bool: return f["crop"] == "").size(), fallow, "der Hafer ist gesät, die Brache ruht")
	await hand.leave()

	# Der Stand aus dem Bericht: kein Geld für die Saat, der Acker sagt, was hilft. Im Herbst fehlt das Winterheu.
	var told: Dictionary = Canon.parse(FileAccess.get_file_as_string("res://tests/faelle/fruehling_ohne_saat.json"))["value"]
	main._begin(Match.start(main.data, Session.for_game(Replay.run(main.data, told)["game"])))
	await hand.until_free()
	var ids: Array = yard().place("fields")["options"].map(func(o: Dictionary) -> String: return o["id"])
	ok(ids.has("seed_cow") or ids.has("milk"), "der Acker zeigt den Weg zum Geld: %s" % [ids])
	main.game.play.session.game.state["round"] += 2
	main.game.refresh()
	await hand.frames(5)
	ok(main.game.open_work().any(func(w: Dictionary) -> bool: return w["id"] == "hay"), "Winterheu fehlt, und es steht da")

	# Gesperrt ist, was zum Essen und zur Saat gebraucht wird; der eigene Knopf gibt es für diesen Verkauf frei.
	await _start(7, 0, 4)
	farm = main.game.play.session.game.state["farms"][0]
	farm["stock"]["oats"] = need + 7
	main.game.refresh()
	await hand.option("goods", "sell")
	await hand.to_tile("oats")
	await hand.command("a")
	var free: int = need + 7 - int(me()["reserve"]["oats"]["seed"]) - int(me()["reserve"]["oats"]["food"])
	same([yard().mode, yard().count_now()["most"]], ["count", maxi(0, free)], "die Mengenwahl endet bei dem, was übrig ist")
	await hand.command("x")
	same(yard().amount, maxi(0, free), "„Alles“ auch")
	await hand.command("page_next")
	same(yard().count_now()["most"], need + 7, "freigegeben geht alles")
	await hand.command("b")
	await hand.command("a")
	same(yard().count_now()["most"], maxi(0, free), "beim nächsten Verkauf wieder gesperrt")
	await hand.leave()


## „Das steht an“: geht je Jahreszeit einmal von selbst auf, führt hin, hakt ab und lässt sich wieder aufrufen.
func _board() -> void:
	await _start(7, 0, 4)
	Settings.list_auto = true
	await hand.frames(5)
	same([yard().mode, yard().opened_itself], ["work", true], "das Blatt liegt da")
	var rows: Array = yard().list_rows()
	ok(not rows.is_empty() and rows.size() <= 5, "höchstens fünf Punkte: %d" % rows.size())
	ok(not main.game.ahead().is_empty(), "der Blick voraus sagt etwas")
	var first: Dictionary = rows[0]
	await hand.command("a")
	await hand.settle()
	same(yard().at, first["place"], "die Zeile führt hin")
	await hand.leave()
	await hand.frames(5)
	same(yard().mode, "yard", "von selbst kommt es in dieser Jahreszeit nicht wieder")
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
	main.game.refresh()
	await hand.frames(5)
	yard()._show_work()
	yard().touch()
	await hand.frames(3)
	if rows.any(func(w: Dictionary) -> bool: return w["id"] == "care"):
		ok(yard().list_rows().any(func(w: Dictionary) -> bool: return w["id"] == "care" and w.get("done", false)), "Versorgtes ist abgehakt")
	await hand.command("b")
	same(yard().mode, "yard", "zurück")
	Settings.list_auto = false

	# Ernte steht reif, die Arbeitstage sind aufgebraucht: das Blatt nennt den Tagelöhner und führt ins Haupthaus.
	for field: Dictionary in farm["fields"]:
		field["crop"] = "oats"
		field["harvested"] = false
	farm["days"] = 0
	farm["money"] = 2000
	main.game.play.session.game.state["round"] = 1
	main.game.refresh()
	await hand.frames(5)
	var lack: Array = main.game.open_work().filter(func(w: Dictionary) -> bool: return w["id"] == "days")
	same([main.game.days_short() > 0, lack.map(func(w: Dictionary) -> String: return w["place"])], [true, ["people"]], "Arbeitstage fehlen: der Weg führt ins Haupthaus")

	# Herbst, der Acker leer: Roggen jetzt, Hafer im Frühling und nur der Rest ist Brache.
	main.game.play.session.game.state["round"] = 2
	farm["days"] = 20
	var kinds: Callable = func() -> Array:
		for field: Dictionary in farm["fields"]:
			field["crop"] = ""
			field["harvested"] = false
		main.game.refresh()
		await hand.frames(3)
		var tiles: Array = FieldsPage.tiles(main.game, yard()._view, "fields")["tiles"]
		var out: Array = [0, 0, 0]
		for i: int in tiles.size():
			var text: String = tiles[i]["details"][1]
			out[1 if text == Texts.say("UI_LATER_HINT") else (2 if text == Texts.say("UI_FALLOW_HINT") else 0)] += 1
		return out
	for field: Dictionary in farm["fields"]:
		field["plan"] = ""
	same(await kinds.call(), [2, 2, 2], "Herbst: zwei Roggen, zwei Hafer im Frühling, zwei Brache")
	var labels: Callable = func() -> Array:
		return FieldsPage.tiles(main.game, yard()._view, "fields")["tiles"].map(func(t: Dictionary) -> String: return t["rows"][0][1])
	var rye: String = Texts.say("UI_FIELD_FOR", {"crop": "CROP_RYE"})
	var oats: String = Texts.say("UI_FIELD_FOR", {"crop": "CROP_OATS"})
	var rest: String = Texts.say("UI_FIELD_REST")
	var autumn: Array = labels.call()
	same([autumn.count(rye), autumn.count(oats), autumn.count(rest)], [2, 2, 2], "Herbst: die Kacheln sagen, was dorthin gehört")
	ok([rye, oats, rest].all(func(t: String) -> bool: return Pen.width(t) <= 56.0), "passt auf die Kachel")
	main.game.play.session.game.state["round"] = 4
	await kinds.call()
	var spring: Array = labels.call()
	same([spring.count(rye), spring.count(oats), spring.count(rest)], [0, 2, 4], "Frühling: Hafer jetzt, der Rest ruht")
	main.game.play.session.game.state["round"] = 2
	farm["fields"][4]["plan"] = "oats"
	farm["fields"][0]["plan"] = "rest"
	same(await kinds.call(), [1, 2, 3], "der eigene Plan zählt: Hafer wartet, Brache ruht")
	for i: int in [5]:
		farm["fields"][i]["crop"] = "rye"
		farm["fields"][i]["harvested"] = false
	main.game.refresh()
	await hand.frames(3)
	var acker: Dictionary = FieldsPage.places(main.game, yard()._view).filter(func(p: Dictionary) -> bool: return p["id"] == "fields")[0]
	same(acker["line"], Texts.say("UI_LINE_LATER", {"n": 2}) + ", " + Texts.say("UI_LINE_RESTS", {"n": 3}), "die Zeile zum Acker trennt beides")


## Jedes Fenster: jeden gezeichneten Knopf an seiner Mitte mit der Maus treffen. Er muss dort obenauf liegen und etwas
## bewirken, und keine Kennung darf zweimal vergeben sein. Die Leisten oben und der Feierabend werden anderswo geprüft.
func _every_button() -> void:
	if hand.device != "mouse":
		return
	await _start(7, 1, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["money"] = 5000
	for good: String in farm["stock"]:
		farm["stock"][good] = 60
	await _restore(main.game.play.session.game.state.duplicate(true))
	var saved: Dictionary = main.game.play.session.game.state.duplicate(true)
	var queue: Array = []
	for p: Dictionary in yard().places:
		if (p["options"] as Array).is_empty():
			continue
		queue.append({"name": "%s Auswahl" % p["id"], "place": p["id"], "option": "", "steps": []})
		for o: Dictionary in p["options"]:
			if o["reason"] == "" and not o["action"].has("moves"):
				queue.append({"name": "%s/%s" % [p["id"], o["id"]], "place": p["id"], "option": o["id"], "steps": []})
	var seen: Dictionary = {}
	var clicks: int = 0
	while not queue.is_empty() and hand.trouble == "":
		var state: Dictionary = queue.pop_front()
		await _enter(state, saved)
		var mode: String = yard().mode
		# „Info“ gehalten darf in keinem Fenster stolpern. Ein Fehler steht im Protokoll, check.sh sieht ihn.
		yard().info = true
		yard().touch()
		await hand.frames(3)
		yard().info = false
		# Neu zeichnen, sonst fehlen unten die Tasten, die während „Info“ weg waren.
		yard().touch()
		await hand.frames(3)
		if mode in ["yard", "work"] or main.sheet_name != "":
			continue
		if mode in ["tiles", "count"]:
			# Von hier aus weiter in Menge, Rückfrage, Liste und Handel, je Art einmal.
			for i: int in (yard().window["tiles"] as Array).size():
				var t: Dictionary = yard().window["tiles"][i]
				for kind: String in ["count", "ask", "pick", "deal"]:
					var key: String = "%s:%s:%s" % [yard().list, kind, t["id"] if kind == "count" else ""]
					if mode == "tiles" and t["reason"] == "" and t["act"].has(kind) and not seen.has(key):
						seen[key] = true
						queue.append({"name": "%s %s %s" % [state["name"], t["id"], kind], "place": state["place"], "option": state["option"], "steps": [i]})
		# Beim Zählen sind die Nachbarkacheln zu klicken.
		if mode == "count" and not yard().window.has("slots") and (yard().window["tiles"] as Array).size() > 1:
			ok(yard().zones.keys().any(func(id: String) -> bool: return id.begins_with("tile:") and id != "tile:%d" % yard().tile), "%s: eine andere Kachel ist zu klicken" % state["name"])
		var wanted: Array = yard().zones.keys().filter(func(id: String) -> bool: return not (id in ["end", "btn:news", "btn:talents"] or id.begins_with("pennant:")))
		for id: String in wanted:
			await _enter(state, saved)
			if not yard().zones.has(id) or yard().off_zones.has(id):
				continue
			var i: int = int(id.get_slice(":", 1))
			if id.begins_with("tile:") and i == yard().tile and (yard().mode == "count" or yard().tile_now()["act"].is_empty() and yard().tile_now()["reason"] == ""):
				continue
			# In der Hinweiszeile tut am Anschlag nichts, was nicht weiter kann.
			if yard().mode == "count" and (id == "do:prev" and yard().amount == yard().count_now()["least"] or id in ["do:next", "do:x"] and yard().amount == yard().count_now()["most"]):
				continue
			var middle: Vector2 = yard().zones[id].get_center()
			# Ein nur angeschnittener Streifen liegt unter dem Pfeil, der tut dasselbe: die Kachel hereinrollen.
			if id.begins_with("tile:") and yard()._zone(middle).begins_with("edge:") and not yard()._tiles.whole(i):
				continue
			if id == "do:info":
				await _held_info(state["name"], middle)
				clicks += 1
				continue
			same(yard()._zone(middle), id, "%s: %s liegt in seiner Mitte obenauf" % [state["name"], id])
			var before: String = _look_now()
			var counting: bool = yard().mode == "count"
			await hand._click_at(middle * yard().unit())
			await hand.settle()
			clicks += 1
			ok(_look_now() != before, "%s: %s bewirkt etwas" % [state["name"], id])
			# In der Menge wechselt ein Klick auf Kachel oder Pfeil die Ware.
			if counting and (id.begins_with("tile:") or id.begins_with("edge:")):
				ok(yard().mode in ["count", "tiles"], "%s: %s bleibt im Fenster" % [state["name"], id])
				if yard().mode == "count":
					same([yard().amount, yard().released], [yard().count_now()["start"], false], "%s: %s fängt neu an" % [state["name"], id])
					if id.begins_with("tile:"):
						same(yard().tile, i, "%s: %s gewählt" % [state["name"], id])
	ok(clicks > 100, "genug Knöpfe getroffen: %d" % clicks)
	same(yard().clashes.keys(), [], "keine Kennung doppelt vergeben")
	await _restore(saved)
	await hand.leave()


## „Info“ wirkt, solange die Maustaste unten ist, und hängt danach nicht fest.
func _held_info(where: String, middle: Vector2) -> void:
	var at: Vector2 = middle * yard().unit()
	hand._mouse(at)
	hand._mouse(at, MOUSE_BUTTON_LEFT, true)
	await hand.frames(2)
	ok(yard().info, "%s: Info geht auf" % where)
	hand._mouse(at, MOUSE_BUTTON_LEFT, false)
	await hand.frames(2)
	ok(not yard().info, "%s: Loslassen schließt Info" % where)


func _restore(state: Dictionary) -> void:
	main.game.play.session.game.state = state.duplicate(true)
	main.game._dirty = true
	await hand.settle()


func _enter(state: Dictionary, saved: Dictionary) -> void:
	if main.sheet_name != "":
		main.close()
	await hand.leave()
	await _restore(saved)
	# Hin wie über Mudders Kasten; geprüft werden die Knöpfe, nicht der Weg.
	yard()._go_to(state["place"])
	await hand.settle()
	if state["option"] != "":
		await hand.pick_option(state["option"])
	await hand.settle()
	for i: int in state["steps"]:
		yard().tile = i
		yard().touch()
		await hand.settle()
		await hand.command("a")
		await hand.settle()


func _look_now() -> String:
	var y: Control = yard()
	return str([y.mode, y.tile, y.choice, y.amount, y.released, y.list, y.at, y.info, y._note, y._answer, y._roll, y.deal.pick, y.deal.on, y.talents.pick, y.talents.master, y.talents.tree,
			main.sheet_name, main.game.trade.visible, main.game.map.zoom, main.game.play.session.log.size(), hash(main.game.play.session.game.state)])


## Jeder Schritt mit einem Ort: Ein Klick auf Mudders Kasten führt hin, auch auf eine andere Karte, und auf jeder Karte
## ist die Stelle oder der Kartenwechsler umrahmt.
func _mudder_leads() -> void:
	if hand.device != "mouse":
		return
	var reached: int = 0
	var crossed: Array = []
	for season: int in 4:
		for step: Array in Mudder.STEPS:
			if int(step[1]) != season or step[2] in ["end", "talents"]:
				continue
			if main.game != null:
				await hand.leave()
			await _start(7, season, 4)
			var farm: Dictionary = main.game.play.session.game.state["farms"][0]
			farm["money"] = 5000
			farm["stock"]["milk"] = 20
			farm["stock"]["rye"] = 60
			farm["stock"]["oats"] = 60
			Settings.mudder = true
			Settings.mudder_done = Mudder.STEPS.map(func(s: Array) -> String: return s[0]).filter(func(id: String) -> bool: return id != step[0])
			main.game._dirty = true
			# Nebenbei zeigt auf den ersten freien Platz.
			var goal: String = "side0" if step[2] == "side" else step[2]
			var where: String = ""
			for p: Dictionary in yard().everywhere:
				if p["id"] == goal:
					where = p["location"]
			for location: String in Places.ORDER:
				yard().visit(location)
				await hand.settle()
				same(yard()._mudder.now.get("id", ""), step[0], "%s ist dran" % step[0])
				var frame: Rect2 = yard()._mudder.marked
				ok(frame.has_area(), "%s: auf %s ist etwas umrahmt" % [step[0], location])
				if location != where:
					ok(frame.has_point(yard().zones["btn:page_prev"].get_center()) and frame.has_point(yard().zones["btn:page_next"].get_center()), "%s: auf %s der Kartenwechsler" % [step[0], location])
					ok(yard().drawn.find("mark") > yard().drawn.find("bars"), "%s: der Rahmen am Wechsler liegt über den Leisten" % step[0])
					continue
				# Das Gebäude selbst gewählt: wo Rahmen und Schild sich kreuzen, liegt das Schild oben.
				yard().at = goal
				yard().queue_redraw()
				await hand.settle()
				if yard()._mudder.marked.grow(3).intersects(yard().sign_at):
					crossed.append(step[0])
					var order: Array = yard().drawn
					ok(order.find("sign") >= 0 and order.find("mark") >= 0 and order.rfind("mark") < order.find("sign"), "%s: das Schild liegt über Mudders Rahmen (%s)" % [step[0], order])
			yard().visit("yard")
			await hand.settle()
			if step[2] == "side":
				goal = str(yard()._mudder.now.get("place", ""))
			if not yard().zones.has("mudder"):
				ok(false, "%s: kein Kasten" % step[0])
				continue
			var middle: Vector2 = yard().zones["mudder"].get_center()
			same(yard()._zone(middle), "mudder", "%s: der Kasten liegt obenauf" % step[0])
			await hand._click_at(middle * yard().unit())
			await hand.settle()
			same([yard().location, yard().at, yard().mode], [where, goal, "menu"], "%s: der Klick führt hin" % step[0])
			reached += 1
	Settings.mudder = false
	ok(reached >= 12, "alle Schritte mit Ort geprüft: %d" % reached)
	ok(crossed.has("house") and crossed.size() >= 6, "Rahmen und Schild kreuzen sich: %s" % [crossed])
	await hand.leave()


## Am gewählten Gebäude hängt das Schild: darüber kein zweites beim Überfahren, bei allen anderen schon.
func _one_sign() -> void:
	if hand.device != "mouse":
		return
	await _start(7, 1, 4)
	var told: int = 0
	for chosen: Dictionary in yard().places:
		yard().choose(chosen["id"], false)
		await hand.settle()
		for other: Dictionary in yard().places:
			var area: Rect2 = yard()._on_screen(main.game.map.place_of(other["id"])).intersection(Rect2(4, 50, yard().room().x - 8, yard().room().y - 80))
			# Ein Punkt, an dem die Karte dieses Gebäude meint und nichts anderes darüber liegt.
			var spot := Vector2.INF
			for x: int in range(2, int(area.size.x), 4):
				for y: int in range(2, int(area.size.y), 4):
					var p: Vector2 = area.position + Vector2(x, y)
					if spot == Vector2.INF and main.game.map.role_at(p * yard().unit()) == other["id"] and not yard()._has_point(p * yard().unit()) \
							and not yard().tips.any(func(t: Array) -> bool: return (t[0] as Rect2).has_point(p)):
						spot = p
			if spot == Vector2.INF:
				continue
			told += 1
			if other["id"] == chosen["id"]:
				same(yard().tip_at(spot), "", "%s ist gewählt: kein zweites Schild" % chosen["id"])
			else:
				ok(yard().tip_at(spot) != "", "%s gewählt: %s erklärt sich beim Überfahren" % [chosen["id"], other["id"]])
	ok(told >= yard().places.size() * 3, "genug Stellen geprüft: %d" % told)
	await hand.leave()


## Nach dem Laden fängt Mudder nicht wieder vorn an, auch wenn die Einstellungen nichts mehr davon wissen: Wer schon
## Züge gemacht hat, hat ein Haus gefunden, und was in dieser Jahreszeit getan ist, steht im Spielstand.
func _mudder_after_load() -> void:
	await _start(7, 0, 4)
	ok(await hand.perform({"type": "care", "farm": 0, "cow": me()["cows"][0]["id"]}), "Kuh versorgt: %s" % hand.trouble)
	main.save_to("1", false)
	Settings.mudder = true
	Settings.mudder_done = []
	await hand.leave()
	await _start(7, 0, 4)
	Settings.mudder = true
	Settings.mudder_done = []
	yard()._mudder.look()
	same(yard()._mudder.now.get("id", ""), "house", "in der neuen Partie ohne Zug fängt sie vorn an")
	Settings.mudder_done = []
	main.load_from("1")
	await hand.settle()
	await hand.frames(5)
	yard()._mudder.look()
	ok(not yard()._mudder.now.get("id", "") in ["house", ""], "nach dem Laden nicht wieder vorn: %s" % [yard()._mudder.now])
	Settings.mudder = false
	await hand.leave()


## Alle drei abgesteckten Plätze reagieren auf die Maus, und alle führen auf den ersten freien.
func _free_plots() -> void:
	if hand.device != "mouse":
		return
	await _start(7, 1, 4)
	for i: int in 3:
		var area: Rect2 = yard()._on_screen(main.game.map.place_of("side%d" % i)).intersection(Rect2(4, 50, yard().room().x - 8, yard().room().y - 80))
		var spot := Vector2.INF
		var raw: Array = main.game.map._spots.filter(func(s: Dictionary) -> bool: return s["role"] == "side%d" % i)
		for x: int in range(1, int(area.size.x), 2):
			for y: int in range(1, int(area.size.y), 2):
				var p: Vector2 = area.position + Vector2(x, y)
				var node: Sprite2D = raw[0]["node"]
				if spot == Vector2.INF and not yard()._has_point(p * yard().unit()) and node.is_pixel_opaque(node.to_local(main.game.map.get_global_transform() * (p * yard().unit()))):
					spot = p
		ok(spot != Vector2.INF, "Platz %d ist zu sehen" % (i + 1))
		if spot == Vector2.INF:
			continue
		same(main.game.map.role_at(spot * yard().unit()), "side0", "Platz %d führt auf den ersten freien" % (i + 1))
		await hand._click_at(spot * yard().unit())
		await hand.settle()
		same([yard().at, yard().mode], ["side0", "menu"], "Klick auf Platz %d öffnet die Auswahl" % (i + 1))
		await hand.leave()


## Nach dem Abschluss steigt am Gebäude eine Münze auf, je Sache eine. Nach dem Laden nicht noch einmal.
func _side_coins() -> void:
	# Im Herbst bringen Hühner und Gänse beide Geld.
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["money"] = 3000
	main.game.refresh()
	await hand.frames(3)
	for id: String in ["henhouse", "geese"]:
		await hand.perform({"type": "buy_sideline", "farm": 0, "sideline": id})
	await hand.leave()
	var before: int = _coins_up().size()
	await _day_over()
	await hand.leave()
	var risen: Array = _coins_up()
	same([before, risen.size()], [0, 2], "je Sache eine Münze steigt auf")
	main.save_to("1", false)
	main.load_from("1")
	await hand.settle()
	await hand.frames(5)
	same(_coins_up().size(), 0, "nach dem Laden nicht noch einmal")
	await hand.leave()


func _coins_up() -> Array:
	return main.game.map._world.get_children().filter(func(n: Node) -> bool: return n is Amount)


## Eigener Zettel: nur mit zwei Menschen am Gerät. Ware, Menge, Preis, aushängen und wieder abnehmen.
func _own_notice() -> void:
	await _start(7, 1, 4)
	await hand.go_to("office")
	same(yard().place("office")["options"].map(func(o: Dictionary) -> String: return o["id"]), ["board"], "allein gibt es keinen eigenen Zettel")
	await hand.leave()
	var state: Dictionary = main.game.play.session.game.state
	state["farms"][1]["control"] = "human"
	state["farms"][0]["money"] = 2000
	main.game.refresh()
	await hand.frames(3)
	await hand.option("office", "own")
	same([yard().mode, yard().list], ["tiles", "own"], "das Fenster mit den Waren")
	await hand.to_tile("rye")
	await hand.command("a")
	same(yard().mode, "count", "erst die Menge")
	var qty: int = yard().amount
	await hand.command("a")
	same([yard().mode, yard().count_now().get("money", false)], ["count", true], "dann der Preis")
	Pen.seen = []
	Pen.watch = true
	yard().touch()
	await hand.frames(3)
	Pen.watch = false
	ok(Pen.seen.any(func(s: Array) -> bool: return s[0] == "text" and str(s[1]).begins_with("%d Scheffel Roggen" % qty)), "beim Preis steht im Fenster, wofür er gilt")
	var offered: int = yard().amount
	same(yard().zones.has("btn:x"), false, "im Preisschritt gibt es kein „Alles“")
	if hand.device != "mouse":
		await hand.command("x")
	same(yard().amount, offered, "und X setzt nicht das ganze Geld")
	await hand.command("b")
	same([yard().mode, yard().amount, yard().count_now().has("next")], ["count", qty, true], "zurück zur Menge")
	await hand.command("a")
	var price: int = yard().amount
	await hand.command("a")
	await hand.settle()
	var mine: Array = state["contracts"].filter(func(c: Dictionary) -> bool: return int(c["owner"]) == 0)
	same([mine.size(), 2000 - int(state["farms"][0]["money"])], [1, price], "der Zettel hängt, das Geld liegt im Kontor")
	if mine.size() == 1:
		same([mine[0]["good"], int(mine[0]["qty"])], ["rye", qty], "mit Ware und Menge")
	await hand.leave()
	await hand.option("office", "withdraw")
	await hand.settle()
	same([state["contracts"].filter(func(c: Dictionary) -> bool: return int(c["owner"]) == 0).size(), int(state["farms"][0]["money"])], [0, 2000], "abgenommen, Geld zurück")
	await hand.leave()


## Wozu der eigene Zettel da ist: Ein Mensch hängt aus, der nächste am selben Gerät nimmt an und liefert.
func _own_served() -> void:
	# Vier Menschen: Kein Computerhof greift dazwischen zu. Wer in dieser Jahreszeit anfängt, hängt aus.
	await hand.begin(7, 1, 4, 4)
	var first: int = await _seated(-1)
	var state: Dictionary = main.game.play.session.game.state
	var buyer: Dictionary = state["farms"][first]
	buyer["money"] = 2000
	buyer["stock"]["rye"] = 0
	main.game.refresh()
	await hand.frames(3)
	await hand.option("office", "own")
	await hand.to_tile("rye")
	await hand.command("a")
	await hand.command("a")
	await hand.command("a")
	await hand.settle()
	var mine: Array = state["contracts"].filter(func(c: Dictionary) -> bool: return int(c["owner"]) == first)
	same(mine.size(), 1, "der erste Hof hat ausgehängt")
	if mine.is_empty():
		return
	var id: int = mine[0]["id"]
	var qty: int = mine[0]["qty"]
	var price: int = mine[0]["price"]
	await hand.leave()
	await hand.hold_end()
	var next: int = await _seated(first)
	var seller: Dictionary = state["farms"][next]
	seller["stock"]["rye"] = 40
	main.game.refresh()
	await hand.frames(3)
	var money: int = seller["money"]
	var rye: int = seller["stock"]["rye"]
	var had: int = buyer["stock"]["rye"]
	await hand.perform({"type": "take_contract", "farm": next, "contract": id})
	await hand.perform({"type": "deliver", "farm": next, "contract": id, "qty": qty, "cow": 0})
	await hand.settle()
	same([rye - int(seller["stock"]["rye"]), int(seller["money"]) - money], [qty, price], "der zweite gibt den Roggen her und bekommt das Geld")
	same([int(buyer["stock"]["rye"]) - had, state["contracts"].any(func(c: Dictionary) -> bool: return int(c["id"]) == id)], [qty, false], "der erste hat den Roggen, der Zettel ist weg")
	await hand.leave()


## Bis ein Mensch davorsitzt: Abschlussblätter wegdrücken, bei der Übergabe Platz nehmen. Nicht wieder der Hof before.
func _seated(before: int) -> int:
	for i: int in 3000:
		if hand.trouble != "":
			break
		if main.sheet_name == "report":
			await hand.press("next")
		elif main.sheet_name == "handover":
			await hand.press("seat")
		elif main.sheet_name == "" and main.game.awake and not main.game._dirty and main.game.play.actor() == main.game.viewer and main.game.viewer != before:
			break
		await process_frame
	await hand.settle()
	ok(main.game.viewer >= 0 and main.game.viewer != before, "ein Hof sitzt davor")
	return main.game.viewer


## Mudder: ein Jahr genau nach ihren Sätzen, mit dem Gerät dieses Laufs. Und eines, in dem keiner auf sie hört.
func _mudder() -> void:
	await _start(7, 0, 4)
	Settings.mudder = true
	Settings.mudder_done = []
	var told: Array = []
	var before: String = Canon.hash_of(main.game.play.session.game.state)
	yard()._mudder.look()
	same(Canon.hash_of(main.game.play.session.game.state), before, "Mudder rührt den Stand nicht an")
	for step: int in 60:
		await hand.frames(5)
		var now: Dictionary = yard()._mudder.now
		if main.game.round_now() >= 4 or now.is_empty():
			break
		var id: String = now["id"]
		told.append(id)
		if now["place"] == "end":
			await _day_over()
		elif now["place"] == "talents":
			yard().talents.open()
			await hand.frames(3)
		elif id in ["care", "sow", "sow2", "milk", "mow", "harvest", "corvee"]:
			var want: String = "sell_good" if id == "milk" else id.trim_suffix("2")
			var legal: Array = main.game.play.session.game.legal_moves(0).filter(func(m: Dictionary) -> bool: return m["type"] == want and (want != "sell_good" or m["good"] == "milk") and (want != "corvee" or m["mode"] == "work") and (want != "sow" or me()["sow_now"].has(m["field"])))
			ok(not legal.is_empty(), "es gibt etwas zu tun: " + id)
			if legal.is_empty():
				break
			var move: Dictionary = legal[0].duplicate()
			if want == "sell_good":
				move["qty"] = int(me()["stock"]["milk"])
			ok(await hand.perform(move), "%s: %s" % [id, hand.trouble])
		else:
			await hand.go_to(now["place"])
			if yard().mode == "yard":
				await hand.command("a")
			if id == "side" and yard().list != "sidelines":
				await hand.pick_option("sidelines")
		await hand.settle()
		ok(Settings.mudder_done.has(id) or now["place"] == "end" or yard()._mudder.now.get("id", "") != id, "erledigt durchs Tun: " + id)
		await hand.leave()
	ok(main.game.round_now() >= 4, "das Jahr ist durch: Runde %d, %s" % [main.game.round_now(), told])
	ok(told.size() >= 12, "und sie hatte was zu sagen: %s" % [told])

	await _start(7, 0, 4)
	Settings.mudder = true
	Settings.mudder_done = []
	for r: int in 4:
		await hand.frames(5)
		ok(yard()._mudder.now.is_empty() or int(main.game.view_now()["round"]) == r, "Runde %d" % r)
		await _day_over()
	await hand.frames(5)
	same([main.game.round_now(), yard()._mudder.now], [4, {}], "wer nicht hört, bleibt nirgends hängen, und nach dem Jahr ist Ruhe")
	Settings.mudder = false


## Feierabend; zu Martini will erst der Vogt eine Antwort.
func _day_over() -> void:
	await hand.hold_end()
	if main.game.bailiff.visible:
		await hand.skip_film()
		await hand.press("answer:honest")
		await hand.skip_film()
		await hand.press("bailiff_close")
		await hand.hold_end()
	await hand.until_free()
