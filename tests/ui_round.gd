extends SceneTree
## Spielt auf dem Hof alles, was es dort gibt, nur mit einem Gerät: versorgen, verkaufen mit Rückfrage und Abbruch, Handel, Vogt, Feierabend.
## Dazu: Jedes Gebäude ist erreichbar, die Auswahl geht nie verloren, Trigger flattern nicht, Vibration kommt nur, wo sie hingehört.
## Aufruf: godot --headless --path . --script res://tests/ui_round.gd -- --device pad

const Session := preload("res://control/session.gd")
const Match := preload("res://ui/match.gd")
const Game := preload("res://core/game.gd")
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
const RuleAi := preload("res://control/rule_ai.gd")
const Amount := preload("res://ui/amount.gd")
const Mudder := preload("res://ui/mudder.gd")
const Places := preload("res://ui/places.gd")
const Family := preload("res://core/family.gd")
const Looks := preload("res://core/looks.gd")
const Art := preload("res://ui/art.gd")
const Pointer := preload("res://ui/pointer.gd")
const Sheet := preload("res://ui/sheet.gd")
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
	for part: Callable in [_reach, _one_sign, _zoom, _herd, _goods, _fodder, _hay_counts, _market, _manor, _land_offer, _land_near, _land_two, _info_names, _people, _talents, _family, _sidelines, _free_plots, _side_coins, _carpenter, _workshops, _office, _own_notice, _own_served, _sounds, _variety, _sheep, _sheep_two, _sheep_sign, _heir, _report_order, _sell_list, _list_form, _fallen, _fallen_watching, _fallen_two, _late_signal, _arrows, _triggers, _all_open, _lost, _evening, _bailiff, _bailiff_on, _rent_rest, _vibration, _pointer, _seed, _seed_hint, _seed_broke, _seed_short, _seed_unsown, _seed_some, _autumn_sow, _empty_kitchen, _kitchen_fodder, _grain_way, _food_not_done, _sow_not_done, _short_then, _days_hint, _seed_row_broke, _cows_forgotten, _list_full, _board, _every_button, _mudder_leads, _mudder_after_load, _mudder, _bubble_elsewhere, _tags, _tag_news, _goal, _person]:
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
	await hand.settle()
	for key: String in ["prev", "left", "right", "next", "x"]:
		ok(yard().zones.has("btn:" + key) and yard().zones["btn:" + key].position.y >= yard()._tiles.row().end.y, "Knopf %s liegt unter den Kacheln: %s, Kacheln bis %s" % [key, yard().zones.get("btn:" + key), yard()._tiles.row().end.y])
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


## Gutshof: Land kaufen mit Rückfrage und Abbruch, aber nur im Winter, Fron freikaufen mit X, B führt überall hinaus.
func _manor() -> void:
	await _start(7, 2, 4)
	await hand.option("lord", "lord")
	same([yard().location, yard().window["tiles"].size()], ["manor", 6], "Zins, Fron, Acker, Wiese, Nachbarn, Gunst")
	same(yard().window["tiles"].map(func(t: Dictionary) -> String: return t["id"]).slice(2), ["field", "meadow", "near", "favor"], "Nachbarn stehen vor der Gunst")
	await hand.to_tile("field")
	await hand.command("a")
	same([moves().size(), yard().mode], [0, "tiles"], "vor dem Winter verkauft der Lehnsherr nichts")
	ok(yard().tile_now()["reason"] != "", "und das steht da")
	await hand.leave()
	await _start(7, 3, 4)
	main.game.play.session.game.state["farms"][0]["money"] = 2000
	main.game.refresh()
	await hand.option("lord", "lord")
	await hand.to_tile("meadow")
	var price: int = main.game.play.session.game.view(0)["land"]["meadow"]["price"]
	var had: int = me()["meadows"].size()
	await hand.command("a")
	same(yard().mode, "ask", "erst die Rückfrage")
	await hand.command("b")
	same([moves().size(), yard().mode], [0, "tiles"], "B kauft nichts")
	await hand.command("a")
	await hand.command("a")
	await hand.settle()
	same(moves()[-1], {"farm": 0, "type": "buy_land", "kind": "meadow"}, "gekauft")
	same([me()["money"], me()["meadows"].size()], [2000 - price, had + 1], "bezahlt und da")
	await hand.to_tile("field")
	ok(yard().tile_now()["reason"] != "", "ein Stück je Winter")
	await hand.to_tile("corvee")
	if me()["corvee"] == "open":
		await hand.command("x")
		await hand.settle()
		same(moves()[-1], {"farm": 0, "type": "corvee", "mode": "pay"}, "freigekauft")
	await hand.leave()


## Eigenes Land anbieten, erst Preis, dann Untergrenze, an der Kachel sehen und zurückziehen.
func _land_offer() -> void:
	for kind: String in ["field", "meadow"]:
		await _start(7, 1, 4)
		await hand.option(kind + "s", "sale")
		same([yard().mode, yard().list], ["tiles", kind + "_sale"], "eigene Stücke")
		same(yard().window["note"], Texts.say("UI_LAND_WINTER"), "gekauft wird erst im Winter, steht dabei")
		var plot: int = me()[kind + "s"][0]["id"]
		await hand.tile(str(plot))
		var lord: String = Texts.say("UI_LAND_LORD", {"money_text": Texts.money(main.game.play.view(0)["land"][kind]["full_price"], "SHORT")})
		ok((yard().count_now()["preview"].call(yard().amount) as Array).has(lord), "der Preis des Lehnsherrn steht daneben")
		same(yard().amount, main.game.play.view(0)["land"][kind]["full_price"], "und ist vorgeschlagen")
		await hand.command("b")
		same([moves(), yard().mode], [[], "tiles"], "B bietet nichts an")
		await hand.perform({"type": "list_land", "plot": plot, "price": 420, "floor": 336})
		same(moves(), [{"farm": 0, "type": "list_land", "plot": plot, "price": 420, "floor": 336}], "angeboten: " + kind)
		same(me()[kind + "s"][0]["sale"], {"price": 420, "floor": 336}, "steht zum Verkauf")
		ok(yard().tile_now()["rows"].any(func(r: Array) -> bool: return r[1] == Texts.say("UI_LAND_LISTED")), "Schild an der Kachel beim Anbieten")
		await hand.perform({"type": "list_land", "plot": plot, "price": 480, "floor": 360})
		same([moves().size(), me()[kind + "s"][0]["sale"]], [2, {"price": 480, "floor": 360}], "neuer Preis, ohne es erst zurückzuziehen")
		await hand.leave()
		await hand.option(kind + "s", "look")
		var shown: Array = yard().window["tiles"].map(func(t: Dictionary) -> bool: return t["rows"].any(func(r: Array) -> bool: return r[1] == Texts.say("UI_LAND_LISTED")))
		same([shown[0], shown.count(true)], [true, 1], "und nur an der eigenen Kachel dieses Stücks")
		await hand.leave()
		await hand.perform({"type": "unlist_land", "plot": plot})
		same([moves()[-1], me()[kind + "s"][0]["sale"]], [{"farm": 0, "type": "unlist_land", "plot": plot}, {}], "zurückgezogen")
		await hand.leave()
	# Ohne ein Korn Saat steht oben der Kauf, anbieten geht trotzdem.
	await _start(7, 2, 4)
	var poor: Dictionary = main.game.play.session.game.state["farms"][0]
	poor["stock"]["rye"] = 0
	for field: Dictionary in poor["fields"]:
		field.merge({"crop": "", "harvested": false}, true)
	main.game.refresh()
	await hand.settle()
	var ids: Array = yard().place("fields")["options"].map(func(o: Dictionary) -> String: return o["id"])
	same(ids.slice(0, 1) + ids.slice(-1), ["seed_buy", "sale"], "Saat kaufen zuerst, Land anbieten bleibt: %s" % [ids])
	# Der letzte Acker bleibt.
	await _start(7, 1, 4)
	main.game.play.session.game.state["farms"][0]["fields"].resize(1)
	main.game.refresh()
	await hand.option("fields", "sale")
	same(yard().tile_now()["reason"], Texts.reason("last_field"), "der letzte Acker ist gesperrt und sagt warum")
	await hand.command("a")
	same([moves(), yard().mode], [[], "tiles"], "und geht nicht weg")
	await hand.leave()


## Beim Lehnsherrn: Angebote der Nachbarn, außerhalb des Winters nur zu sehen, im Winter ein Gebot und dann der Kauf.
func _land_near() -> void:
	await _start(7, 1, 4)
	await hand.option("lord", "lord")
	await hand.tile("near")
	same([yard().list, moves()], ["lord", []], "ohne Angebot geht nichts auf")
	ok(yard().tile_now()["reason"] != "", "und das steht da")
	await hand.leave()
	for round_: int in [1, 3]:
		await _start(7, round_, 4)
		var state: Dictionary = main.game.play.session.game.state
		var plot: Dictionary = state["farms"][1]["fields"][0]
		plot.merge({"sale": {"price": 420, "floor": 397}, "crop": "rye"}, true)
		state["farms"][0]["money"] = 2000
		main.game.refresh()
		await hand.settle()
		var signs: Array = yard().everywhere.filter(func(p: Dictionary) -> bool: return str(p["id"]).begins_with("farm:") and p["line"] == Texts.say("UI_NEAR_SELLS"))
		same(signs.map(func(p: Dictionary) -> String: return p["name"]), [state["farms"][1]["name"]], "am Hof des Nachbarn steht es auch")
		await hand.option("lord", "lord")
		await hand.tile("near")
		same([yard().list, yard().window["tiles"].size()], ["land_offers", 1], "ein Angebot")
		ok(not str(yard().window).contains("397"), "die Untergrenze steht nirgends")
		var rows: Array = yard().tile_now()["rows"].map(func(r: Array) -> String: return r[1])
		ok(rows.has(Texts.say("UI_FIELD_CROP", {"crop": "CROP_RYE"})), "der Käufer sieht die Saat: %s" % [rows])
		if round_ == 1:
			same([yard().tile_now()["note"], yard().tile_now()["reason"]], [Texts.say("UI_LAND_WINTER"), Texts.reason("land_closed")], "vor dem Winter gesperrt")
			await hand.command("a")
			same([moves(), yard().mode], [[], "tiles"], "und es wird nichts gekauft")
			await hand.leave()
			continue
		await hand.command("b")
		same([yard().mode, yard().list, yard().tile_id()], ["tiles", "lord", "near"], "B führt zum Lehnsherrn zurück")
		await hand.tile("near")
		same(yard().tile_now()["note"], Texts.say("UI_LAND_LORD", {"money_text": Texts.money(main.game.play.view(0)["land"]["field"]["price"], "SHORT")}), "der Preis des Lehnsherrn steht daneben")
		await hand.perform({"type": "bid_land", "plot": plot["id"], "amount": 372})
		same(moves()[-1], {"farm": 0, "type": "bid_land", "plot": plot["id"], "amount": 372}, "geboten")
		same([me()["money"], me()["fields"].size()], [2000, 6], "zu wenig, kein Geld weg")
		ok(yard()._answer.contains(Texts.money(420)), "die Absage nennt den Preis: " + yard()._answer)
		same(yard().tile_now()["second"]["reason"], Texts.reason("already_bid"), "kein zweites Gebot")
		await hand.perform({"type": "take_land", "plot": plot["id"]})
		same(moves()[-1], {"farm": 0, "type": "take_land", "plot": plot["id"]}, "gekauft")
		same([me()["money"], me()["fields"].size(), me()["fields"][-1]["crop"]], [1580, 7, "rye"], "bezahlt, da, mit Saat")
		await hand.leave()


## Zwei Menschen an einem Gerät: Der Verkäufer liest gleich, wer gekauft hat und für wie viel, nicht erst im Abschluss.
func _land_two() -> void:
	await hand.begin(7, 3, 4, 2)
	await hand.press("seat")
	await hand.until_free()
	var buyer: int = main.game.viewer
	var seller: int = 1 - buyer
	var state: Dictionary = main.game.play.session.game.state
	state["farms"][seller]["fields"][0]["sale"] = {"price": 420, "floor": 336}
	state["farms"][buyer]["money"] = 2000
	main.game.refresh()
	var plot: int = state["farms"][seller]["fields"][0]["id"]
	await hand.perform({"type": "bid_land", "plot": plot, "amount": 372})
	await hand.leave()
	main.game.act({"type": "end_turn"})
	await hand.frames(5)
	await hand.press("seat")
	await hand.until_free()
	same(main.game.viewer, seller, "jetzt ist der Verkäufer dran")
	var told: String = Texts.say("CLOSE_LAND_SOLD", {"kind": "LAND_FIELD", "other": state["farms"][buyer]["name"], "money": 372})
	same(main.game.news()[0], told, "und liest es zuerst")


## Bei Info steht unter jedem Vorrat sein Name. Namensschild, Wimpel und Feierabend rücken so weit nach unten, dass sie keinen
## verdecken, auch wenn alle Wimpel hängen, und keinen Platz im Fenster darunter brauchen.
func _info_names() -> void:
	await _start(7, 1, 4)
	var flags: Dictionary = {}
	for kind: String in Places.PENNANTS:
		flags[kind] = 1
	for window: String in ["", "cows", "hay"]:
		if window != "":
			await hand.option(window, "look" if window == "cows" else "fodder")
		for p: Dictionary in yard().everywhere:
			if p["id"] == "cows":
				p["pennants"] = flags
		yard().command("info")
		Pen.seen = []
		Pen.watch = true
		await hand.frames(3)
		Pen.watch = false
		var over: Array = yard().zones.keys().filter(func(id: String) -> bool: return id == "end" or id.begins_with("pennant:")).map(func(id: String) -> Rect2: return yard().zones[id])
		same(over.size(), flags.size() + 1, "alle Wimpel und Feierabend sind da")
		var head: Rect2 = yard()._solid.filter(func(r: Rect2) -> bool: return r.position.x == 33 and r.size.x == 108)[0]
		over.append(head)
		for what: String in ["MONEY", "DAYS", "RYE", "OATS", "HAY", "MILK", "MANURE", "REPUTATION", "FAVOR"]:
			var name: String = Texts.say("UI_BAR_" + what)
			var at: Array = Pen.seen.filter(func(s: Array) -> bool: return s[1] == name and s[2].position.y < 40).map(func(s: Array) -> Rect2: return s[2])
			ok(not at.is_empty(), "„%s“ steht in der Leiste" % name)
			for r: Rect2 in at.slice(0, 1):
				ok(not over.any(func(o: Rect2) -> bool: return o.intersects(r)), "„%s“ ist frei: %s, darüber %s" % [name, r, over])
		if window != "":
			var frame: Rect2 = yard()._tiles.frame() if window == "cows" else yard().trough.frame()
			ok(yard()._solid.has(frame) and over.all(func(o: Rect2) -> bool: return not o.intersects(frame)), "nichts davon ragt ins Fenster: %s" % [over])
		Pen.seen = []
		yard().command("info_off")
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
	var sale: Dictionary = {"kind": "LAND_FIELD", "other": "Hof Moorkamp", "money": 372}
	lines.append({"key": "CLOSE_LAND_SOLD", "args": sale})
	main.game.play.reports[0]["lines"] = lines
	main._dirty = true
	await hand.frames(3)
	var shown: Array = main.sheet.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	ok(shown.has(Texts.say("HEAD_DIED", died)), "der Todesfall steht auf Seite 1")
	ok(shown.has(Texts.say("CLOSE_LAND_SOLD", sale)), "verkauftes Land auch")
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
	# „Zurück“ liegt neben dem Meisterstück unter den Karten, auch im kleinsten Fenster noch im Bild.
	var was: Vector2i = root.size
	for size: Vector2i in [was, Vector2i(1024, 576)]:
		root.size = size
		yard().touch()
		await hand.frames(20)
		var back: Rect2 = yard().zones["btn:b"]
		same([yard().mode, Rect2(Vector2.ZERO, yard().room()).encloses(back)], ["master", true], "Zurück bleibt im Fenster bei %s" % size)
		for i: int in 2:
			ok(not back.intersects(yard().zones["master:%d" % i]), "Zurück %s liegt auf Karte %d bei %s" % [back, i, size])
	root.size = was
	await hand.frames(5)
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
	# Das Pferd: Kosten am Schild, je Partner und Kind zu Hause ein Herz.
	farm["partner"] = {"name": "Levke", "female": true, "kind": "cow", "look": 1}
	farm["kids"] = [{"id": 9001, "name": "Gesche", "female": true, "born": 0, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1},
		{"id": 9002, "name": "Hinnerk", "female": false, "born": -20, "gift": "smith", "learned": "", "trade": "smith", "until": 30, "asked": -1}]
	same(main.game.map._hearts.size(), 0, "Ohne Pferd keine Herzen")
	await hand.perform({"type": "buy_sideline", "farm": 0, "sideline": "horse"})
	same([farm["sidelines"].has("horse"), money - int(farm["money"])], [true, 240], "Das Pferd kostet 20 Groschen")
	same(main.game.map._hearts.size(), 2, "Partner und Kind freuen sich, wer in der Lehre ist, nicht")
	await hand.leave()
	await hand.go_to("side0")
	same([main.game.yard.place()["name"], main.game.yard.place()["line"]], [Texts.say("SIDELINE_HORSE"), "Frisst 6 ₲ und 2 Tage je Runde"], "Schild am Pferd")
	await hand.perform({"type": "clear_sideline", "farm": 0, "sideline": "horse"})
	same([farm["sidelines"].keys(), main.game.map._hearts.size()], [["garden"], 0], "Pferd weg, Herzen weg")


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
	ok(not main.game.yard._rim.busy(), "am Spielende sind keine Nachbarn mehr dran")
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


## Zielwahl auf dem Startbild: Jedes Ziel kommt in der Partie, im Spielstand und im Endstand an.
func _goal() -> void:
	main.show_start()
	await hand.frames(3)
	main.setup["count"] = 4
	main._dirty = true
	same(main.config()["goal"], {"type": "estate", "target": 0}, "ohne Wahl die Hofwertung")
	var plain: Dictionary = main.config()
	plain.erase("goal")
	same(Game.create(main.data, main.config())["game"].state_hash(), Game.create(main.data, plain)["game"].state_hash(), "ohne Wahl derselbe Start wie bisher")
	for type: String in Game.GOALS:
		main.show_start()
		await hand.frames(3)
		await hand.press("goal:" + type)
		var target: int = 0
		if type == "race":
			await hand.press("target:+1200")
			target = main.TARGET_START + 1200
		if hand.trouble != "":
			return
		same(main.config()["goal"], {"type": type, "target": target}, "Wahl " + type)
		await hand.start()
		var want: Dictionary = {"type": type, "target": target}
		same(main.game.play.session.game.state["goal"], want, "Partie " + type)
		var slot: String = "1"
		main.save_to(slot, false)
		main.show_start()
		main.load_from(slot)
		await hand.frames(3)
		same(main.game.play.session.game.state["goal"], want, "Spielstand " + type)
		var session: Session = main.game.play.session
		session.controllers[0] = RuleAi.new(main.data, main.data["characters"]["kuhnaerrin"])
		session.run_to_end()
		ok(session.game.is_over(), "zu Ende: " + type)
		main._open("over", "", Vector2(380, 262))
		await hand.frames(3)
		var shown: Array = main.sheet.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		var key: String = "UI_OVER_TEXT" if type == "estate" else "UI_OVER_TEXT_" + type.to_upper()
		ok(shown.has(Texts.say(key, {"n": main.data["rules"]["score"]["breeder_cows"]})), "Endstand erklärt die Punkte: " + type)
		ok(shown.has(str(session.game.state["ranking"][0][0])), "Endstand zeigt die Punkte des Siegers: " + type)
		if OS.get_environment("GOAL_SHOTS") != "":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/ziel-ende-%s.png" % [OS.get_environment("GOAL_SHOTS"), type])
		main.close()
	main.setup["goal"] = "estate"


func _seat(i: int) -> Dictionary:
	return main.setup["seats"][i]


func _fits_figure(i: int) -> bool:
	return Family.names_for(main.data, Family.FIGURE_IS_FEMALE[_seat(i)["figure"]]).has(_seat(i)["person"])


func _shirts() -> Array:
	return main.setup["seats"].map(func(s: Dictionary) -> int: return s["shirt"])


## Esc oder B, mit der Maus der Knopf.
func _back_out() -> void:
	match hand.device:
		"mouse":
			await hand.press("person_back")
		"keys":
			for down: bool in [true, false]:
				hand.key(KEY_ESCAPE, down)
				await hand.frames(2)
		"pad":
			for down: bool in [true, false]:
				hand.pad(JOY_BUTTON_B, down)
				await hand.frames(2)


## Karte, Porträt und Familienfenster zeigen dieselbe ausgesuchte Figur.
func _looks_the_same_everywhere() -> void:
	# Zwei Menschen am Gerät: erst sagen, wer jetzt dran ist.
	for i: int in 3000:
		if main.sheet_name == "handover" or hand.trouble != "":
			break
		await process_frame
	await hand.press("seat")
	await hand.until_free()
	var view: Dictionary = main.game._view
	var own: Dictionary = view["farms"][view["farm"]]
	var on_map: Array = main.game.map._things.get_children().map(func(n: Node) -> String: return str(n.get_meta("art", "")) if not n.is_queued_for_deletion() else "")
	for farm: Dictionary in view["farms"]:
		var who: String = Art.farmer(farm["figure"], farm["shirt"], farm["shirt_check"], farm["look"])
		ok(on_map.has(who), "auf der Karte steht %s" % who)
	Pen.seen = []
	Pen.watch = true
	yard().touch()
	await hand.frames(3)
	# Am Porträt steht, was für einer man ist, mit Vor- und Nachteil.
	var tip: String = yard().tip_at(Vector2(18, 20))
	for line: String in ["Eigenart: " + Texts.say("TRAIT_" + str(_seat(view["farm"])["nature"]).to_upper())] + Words.nature(view["me"]["nature"]):
		ok(tip.contains(line), "am Porträt steht „%s“: %s" % [line, tip])
	await hand.option("people", "family")
	await hand.frames(3)
	Pen.watch = false
	var drawn: Array = Pen.seen.map(func(s: Array) -> String: return s[1])
	ok(drawn.has(Art.portrait(own["figure"], own["shirt"], own["look"])), "im Porträt oben links")
	ok(drawn.has(Art.wall(own["figure"], own["shirt"], own["shirt_check"], own["look"])), "und im Familienfenster")
	await hand.leave()


## Hut, Haare, Haarfarbe und Bart: jede Auswahl einmal rundherum, vor und zurück. Den Bart gibt es nur bei Männern.
func _dress_up() -> void:
	for figure: int in [7, 0, 3]:
		main._set_figure(figure)
		main._dirty = true
		await hand.frames(2)
		for part: String in Looks.PARTS:
			var all: Array = Looks.choices(figure, part)
			same(hand.find(part + ":+1") != null and hand.find(part + ":-1") != null, all.size() > 1, "Gestalt %d: Zeile %s" % [figure, part])
			if all.size() < 2:
				continue
			var start: String = _seat(0)["look"][part]
			var rest: Dictionary = _seat(0)["look"].duplicate()
			var seen: Array = [start]
			for i: int in all.size() - 1:
				await hand.press(part + ":+1")
				seen.append(_seat(0)["look"][part])
			for id: String in all:
				ok(seen.has(id), "Gestalt %d: %s „%s“ kommt dran" % [figure, part, id])
			await hand.press(part + ":+1")
			same(_seat(0)["look"], rest, "einmal herum, und sonst ändert sich nichts")
			await hand.press(part + ":-1")
			same(_seat(0)["look"][part], seen[-1], "und zurück")
	# Was bei der neuen Gestalt nicht geht, wird ersetzt, der Rest bleibt.
	var color: String = _seat(0)["look"]["hair_color"]
	main._set_figure(0)
	ok(Looks.fits(0, _seat(0)["look"]), "aus Oma wird ein ganzer Bauer: %s" % [_seat(0)["look"]])
	same(_seat(0)["look"]["hair_color"], color, "die Haarfarbe bleibt")
	main._set_figure(7)


## Die Eigenart: einmal rundherum, vor und zurück. Name, Spruch, Vor- und Nachteil stehen im Blatt. Sonst ändert sich nichts.
func _choose_nature() -> void:
	var all: Array = [""] + TalentRules.natures(main.data)
	same([all.size(), _seat(0)["nature"]], [7, ""], "sechs und „ohne“, das ist die Vorgabe")
	var before: Dictionary = _seat(0).duplicate(true)
	for i: int in all.size():
		same(_seat(0)["nature"], all[i], "Eigenart %d ist dran" % i)
		var texts: Array = main.sheet.page.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
		var id: String = str(all[i]).to_upper()
		var want: Array = [Texts.say("UI_PERSON_NO_NATURE"), Texts.say("UI_PERSON_NO_NATURE_TEXT")]
		if id != "":
			want = [Texts.say("TRAIT_" + id), Texts.say("TRAIT_%s_TEXT" % id)] + Words.nature(TalentRules.nature_view(main.data, all[i]))
		for line: String in want:
			ok(texts.has(line), "im Blatt steht „%s“" % line)
		await hand.press("nature:+1")
	same(_seat(0), before, "einmal herum, und sonst ändert sich nichts")
	await hand.press("nature:-1")
	same(_seat(0)["nature"], all[-1], "zurück über den Anfang")
	await hand.press("nature:-1")
	same(_seat(0)["nature"], all[-2], "und noch eine")


## Vor der Partie sucht sich jeder Mensch seine Figur aus: Gestalt, Hemd, Vorname, Aussehen und Eigenart, einer nach dem anderen.
func _person() -> void:
	main._new_setup()
	main.show_start()
	await hand.frames(3)
	for i: int in 8:
		if _seat(1)["who"] == "human":
			break
		await hand.press("who:1")
	ok(hand.find("face:0") != null and hand.find("face:1") != null and hand.find("face:2") == null, "nur Menschen haben den Knopf mit dem Gesicht")
	await hand.press("go")
	same([main.sheet_name, main._person, main.game], ["person", 0, null], "erst die Figur des ersten Menschen")
	ok(root.gui_get_focus_owner() == hand.find("person_go"), "wer nichts ändern will, drückt nur einmal")
	# Gestalt: vor, zurück und über die Enden hinweg. Der Name passt immer.
	var first: String = _seat(0)["person"]
	await hand.press("figure:+1")
	same(_seat(0)["figure"], 1, "die nächste Gestalt")
	ok(_fits_figure(0) and _seat(0)["person"] != first, "aus %s wird %s" % [first, _seat(0)["person"]])
	await hand.press("figure:-1")
	await hand.press("figure:-1")
	same([_seat(0)["figure"], _seat(0)["look"]], [Looks.USUAL.size() - 1, Looks.USUAL[-1]], "hinter der ersten kommt die letzte")
	await _dress_up()
	await _choose_nature()
	var nature: String = _seat(0)["nature"]
	main._set_figure(5)
	main._dirty = true
	await hand.frames(2)
	var kept: String = _seat(0)["person"]
	await hand.press("figure:-1")
	same([_seat(0)["figure"], _seat(0)["person"]], [4, kept], "von Frau zu Frau bleibt der Name")
	await hand.press("person_name")
	ok(_fits_figure(0) and _seat(0)["person"] != kept, "der nächste Name")
	# Jedes Hemd gibt es einmal. Wer eins nimmt, das schon einer trägt, tauscht.
	for shirt: int in Art.SHIRTS:
		var mine: int = _seat(0)["shirt"]
		var other: int = _shirts().find(shirt)
		await hand.press("shirt:%d" % shirt)
		same([_seat(0)["shirt"], _seat(other)["shirt"]], [shirt, mine if other != 0 else shirt], "Hemd %d getauscht" % shirt)
		var sorted: Array = _shirts()
		sorted.sort()
		same(sorted, range(8), "jede Farbe genau einmal")
		same(hand.find("shirt:%d" % shirt).theme_type_variation, &"Chosen", "das gewählte Hemd ist hell")
	await hand.press("shirt:%d" % _seat(1)["shirt"])
	var rolled: Dictionary = {}
	for i: int in 12:
		var others: Dictionary = _seat(1).duplicate()
		await hand.press("person_roll")
		same([_fits_figure(0), _seat(1)], [true, others], "der Würfel lässt den zweiten Menschen in Ruhe")
		ok(Looks.fits(_seat(0)["figure"], _seat(0)["look"]), "gewürfelt passt zusammen: %s" % [_seat(0)])
		rolled[_seat(0)["look"]["hat"] + _seat(0)["look"]["hair"] + _seat(0)["look"]["hair_color"]] = true
	same([nature != "", _seat(0)["nature"]], [true, nature], "die Eigenart lässt der Würfel stehen")
	ok(rolled.size() > 4, "der Würfel ändert auch das Aussehen: %d von 12" % rolled.size())
	await hand.press("shirt:6")
	var chosen: Dictionary = _seat(0).duplicate()
	await hand.press("person_go")
	same([main.sheet_name, main._person], ["person", 1], "dann der zweite")
	# Zurück und wieder vor: Alles bleibt, und nur wer noch nicht dran war, wird gefragt.
	await hand.press("figure:+1")
	await hand.press("hat:+1")
	await hand.press("hair:-1")
	await hand.press("hair_color:-1")
	same(_seat(1)["nature"], "", "der zweite fängt ohne Eigenart an")
	await hand.press("nature:+1")
	var second: Dictionary = _seat(1).duplicate()
	await _back_out()
	same(main.sheet_name, "start", "zurück zum Startbild")
	await hand.press("go")
	same([main.sheet_name, main._person, _seat(1)], ["person", 1, second], "wieder vor, zum zweiten")
	same(_seat(0), chosen.merged({"ready": true}, true), "der erste ist fertig und unverändert")
	await _back_out()
	await hand.press("face:0")
	same([main.sheet_name, main._person], ["person", 0], "über das Gesicht kommt man wieder hin")
	await _back_out()
	await hand.press("go")
	await hand.press("shirt:6")
	same([_seat(1)["shirt"], _seat(0)["shirt"]], [6, second["shirt"]], "auch der zweite kann tauschen")
	# Ein Fehlerbericht zwischendurch führt hierher zurück.
	main.report_bug()
	for i: int in 60:
		if main.sheet_name == "bug":
			break
		await process_frame
	await hand.press("bug_cancel")
	same([main.sheet_name, main._person], ["person", 1], "nach dem Fehlerbericht")
	# Wer vorher ein Mensch war, kann noch eine haben. Der Computer bekommt sie nicht.
	_seat(2)["nature"] = "mule"
	await hand.press("person_go")
	await hand.frames(4)
	if hand.trouble != "" or main.game == null:
		ok(false, "die Partie hat begonnen")
		return
	var farms: Array = main.game.play.session.game.state["farms"]
	for i: int in 2:
		var s: Dictionary = _seat(i)
		same([farms[i]["figure"], farms[i]["shirt"], farms[i]["head"]["name"], farms[i]["head"]["female"]], [s["figure"], s["shirt"], s["person"], Family.FIGURE_IS_FEMALE[s["figure"]]], "Hof %d ist, wer er sein soll" % i)
		same([farms[i]["look"], farms[i]["head"]["chosen"]], [s["look"], true], "und sieht so aus")
	same(farms.map(func(f: Dictionary) -> String: return f["nature"]), [nature, _seat(1)["nature"], "", ""], "Eigenarten nur für Menschen")
	ok(_seat(1)["nature"] not in ["", nature], "und jeder hat seine eigene")
	for i: int in range(2, 4):
		same([farms[i]["figure"], farms[i]["shirt"]], [_seat(i)["figure"], _seat(i)["shirt"]], "Nachbar %d" % i)
	await _looks_the_same_everywhere()
	# Einmal ausgesucht reicht für den ganzen Abend.
	main.show_start()
	await hand.frames(3)
	await hand.press("go")
	ok(main.game != null and main.sheet_name != "person", "die zweite Partie fragt nicht noch einmal")
	# Nichts ragt hinaus, nichts muss gerollt werden, auch nicht mit dem längsten Hofnamen.
	var was: Vector2i = root.size
	_seat(0)["name"] = "W".repeat(main.NAME_MAX)
	for size: Vector2i in [Vector2i(1024, 576), Vector2i(1920, 1080), Vector2i(3840, 2160)]:
		root.size = size
		var sheets: Array = range(Family.FIGURE_IS_FEMALE.size()).map(func(f: int) -> Array: return [f, "mule"])
		for sort: Array in sheets + ([""] + TalentRules.natures(main.data)).map(func(id: String) -> Array: return [7, id]):
			var figure: int = sort[0]
			main._set_figure(figure)
			_seat(0)["nature"] = sort[1]
			main._open_person(0)
			await hand.frames(4)
			var page: Control = main.sheet.page
			var frame: Rect2 = page.get_parent().get_parent().get_parent().get_global_rect()
			ok(page._list.get_combined_minimum_size().y + 8 <= page.size.y, "%s: Gestalt %d passt ohne Rollen" % [size, figure])
			for l: Label in page.find_children("*", "Label", true, false):
				ok(page.get_global_rect().encloses(l.get_global_rect()), "%s: „%s“ (%s) steht im Blatt" % [size, l.text, sort])
			ok(Rect2(Vector2.ZERO, main.size).grow(0.5).encloses(frame), "%s: das Blatt passt ins Fenster" % size)
			for b: Button in page.buttons:
				ok(page.get_global_rect().encloses(b.get_global_rect()), "%s: %s liegt im Blatt" % [size, b.get_meta("id")])
				for c: Button in page.buttons:
					ok(b == c or not b.get_global_rect().intersects(c.get_global_rect()), "%s: %s und %s liegen übereinander" % [size, b.get_meta("id"), c.get_meta("id")])
	root.size = was
	await hand.frames(4)
	main._new_setup()
	main.show_start()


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
		main._open_person(0)
		await _all_reach(at + "Figur")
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


## Wildes Klicken: irgendein Knopf, der gerade da ist, das Rad, rechts oder neben die Bedienteile auf die Karte. Steuerkreuz und
## Trigger hat die Maus nicht. Menü und Neuigkeiten legen ein Blatt darüber und bleiben aus.
func _click_wildly(dice: RandomNumberGenerator) -> String:
	if main.game.bailiff.visible:
		# Der Vogt deckt den Hof zu, und die Maus kommt nur mit einer Antwort wieder heraus.
		await hand.skip_film()
		await hand.press("answer:honest")
		await hand.skip_film()
		await hand.press("bailiff_close")
	await hand.settle()
	var there: Array = yard().zones.keys().filter(func(id: String) -> bool: return not id in ["btn:news", "btn:esc", "do:esc"])
	var what: String = there[dice.randi() % there.size()]
	var at: Vector2 = hand._spot(yard().zones[what])
	match dice.randi() % 10:
		0, 1:
			what = "wheel"
			await hand._click_at(at, MOUSE_BUTTON_WHEEL_DOWN if dice.randi() % 2 == 0 else MOUSE_BUTTON_WHEEL_UP)
		2:
			what = "right"
			await hand._click_at(at, MOUSE_BUTTON_RIGHT)
		3, 4:
			what = "map"
			for i: int in 50:
				at = Vector2(dice.randf(), dice.randf()) * main.size
				if not yard()._has_point(at):
					await hand._click_at(at)
					break
		_:
			await hand._click_at(at)
	await hand.frames(2)
	return what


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
		if hand.device == "mouse":
			c = await _click_wildly(dice)
		else:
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
	# „Warum so viel Prozent?“ geht auf X und auf Y, der Taste, die sonst überall mehr zeigt.
	main.game.bailiff.buttons[1].grab_focus()
	for button: JoyButton in [JOY_BUTTON_X, JOY_BUTTON_Y]:
		for open_: bool in [true, false]:
			for down: bool in [true, false]:
				hand.pad(button, down)
				await hand.frames(2)
			same(main.game.bailiff._why.visible, open_, "Knopf %d, Aufschlüsselung" % button)
	main.game.bailiff.buttons[0].grab_focus()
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
	await hand.frames(5)
	if main.sheet_name == "short":
		await create_timer(0.7).timeout
		await hand.press("end_anyway")
	same(moves().slice(-2).map(func(m: Dictionary) -> String: return m["type"]), ["bailiff", "end_turn"], "geantwortet, und ohne zweiten Druck ist Feierabend")
	await hand.until_free()
	Rumble.stop()
	motor.hits.clear()


## Kam der Vogt zum Feierabend, geht es nach der Antwort ohne zweiten Druck weiter; sonst nicht.
func _bailiff_on() -> void:
	# Selbst besucht: zurück auf den Hof, die Runde läuft weiter.
	await _start(21, 2, 4)
	var round_: int = main.game.round_now()
	await hand.option("lord", "bailiff")
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	same(hand.find("bailiff_close").text, Texts.say("UI_NEXT"), "selbst besucht heißt der Knopf wie immer")
	await hand.press("bailiff_close")
	await hand.frames(5)
	same([main.sheet_name, main.game.round_now(), moves()[-1]["type"]], ["", round_, "bailiff"], "die Runde läuft weiter")

	# Abgebrochen vor der Antwort: Der Wunsch ist verfallen, auch beim nächsten eigenen Besuch.
	await _start(21, 2, 4)
	await hand.hold_end()
	await hand.skip_film()
	await _escape()
	await hand.frames(5)
	same([main.game.bailiff.visible, main.game.end_after_bailiff, moves()], [false, false, []], "abgebrochen")
	await hand.option("lord", "bailiff")
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	await hand.press("bailiff_close")
	await hand.frames(5)
	same(moves().map(func(m: Dictionary) -> String: return m["type"]), ["bailiff"], "kein Feierabend nach dem Abbruch")

	# Über Feierabend, es liegt noch Arbeit: erst die Warnung, ein doppelter Druck tut ihr nichts.
	await _start(21, 2, 4)
	_stock("rye", 0, 2000)
	await hand.settle()
	round_ = main.game.round_now()
	await hand.hold_end()
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	same(hand.find("bailiff_close").text, Texts.say("UI_END"), "der letzte Knopf sagt Feierabend")
	await create_timer(0.3).timeout
	same(main.game.bailiff.visible, true, "das Ergebnis bleibt stehen")
	await hand.press("bailiff_close")
	await _double()
	same([main.sheet_name, main.game.round_now(), moves()[-1]["type"]], ["short", round_, "bailiff"], "die Warnung steht noch")
	await create_timer(0.7).timeout
	await hand.press("end_anyway")
	same(moves()[-1]["type"], "end_turn", "danach wie gewohnt")
	await hand.until_free()

	# Über Feierabend ohne offene Arbeit: die Runde endet, der Abschluss bleibt zum Lesen.
	await _start(21, 2, 4)
	_stock("rye", 500, 2000)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["corvee"] = "done"
	_cared()
	for i: int in me()["sow_now"]:
		farm["fields"][i]["plan"] = "rest"
	main.game.refresh()
	await hand.settle()
	same(main.game.lost_work(), [], "nichts liegt mehr")
	await hand.hold_end()
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	await hand.press("bailiff_close")
	await _double()
	same(moves().map(func(m: Dictionary) -> String: return m["type"]), ["bailiff", "end_turn"], "genau ein Feierabend")
	for i: int in 300:
		if main.sheet_name == "report":
			break
		await hand.frames()
	same(main.sheet_name, "report", "der Abschluss liegt da")
	await create_timer(0.7).timeout
	await hand.until_free()
	Rumble.stop()
	motor.hits.clear()


## Gleich noch einmal drücken, mit dem Gerät.
func _double() -> void:
	if hand.device == "mouse":
		await hand._click_at(Vector2(root.size) / root.content_scale_factor / 2)
	else:
		await hand._tap(KEY_ENTER, JOY_BUTTON_A)
	await hand.frames(5)


func _escape() -> void:
	# Beim Vogt gibt es für die Maus kein Zurück, nur Esc.
	if hand.device == "pad":
		await hand._tap(KEY_ESCAPE, JOY_BUTTON_B)
	else:
		for down: bool in [true, false]:
			hand.key(KEY_ESCAPE, down)
			await hand.frames()


## Zins gleich beim Vogt und Feierabend danach: Gewarnt wird nur vor dem offenen Rest, gekauft wird nur vom übrigen Geld.
func _rent_rest() -> void:
	# Das Geld reicht nicht ganz für den Zins: Er nimmt alles, gefragt wird nur nach dem Rest, zu kaufen ist nichts.
	await _start(21, 2, 4)
	var rent: int = me()["rent"]
	_stock("rye", 0, rent - 100)
	main.game.play.session.game.state["farms"][0]["corvee"] = "done"
	main.game.refresh()
	await hand.settle()
	await _martini()
	same([main.sheet_name, int(me()["money"]), Words.short(main.data, main.game.view_now())], ["short", 0, 100], "nur der Rest fehlt")
	var said: String = _sheet_text(main.sheet)
	ok(said.contains(Texts.say("UI_DUE_RENT_REST", {"money_text": Texts.money(100, "SHORT")})), "die Warnung nennt den Rest: " + said)
	ok(not main.game.can_buy_seed() and hand.find("buy_seed") == null, "ohne Geld kein Kaufknopf")

	# Nach dem Zins bleibt Geld: Der Kauf geht mit dem, was übrig ist.
	await _start(21, 2, 4)
	_stock("rye", 0, rent + 2000)
	await hand.settle()
	var need: int = me()["sow_now"].size() * int(me()["seed"]["rye"])
	await _martini()
	same([main.sheet_name, int(me()["money"]), Words.short(main.data, main.game.view_now()), Words.rent_ahead(main.game.view_now())], ["short", 2000, 0, 0], "der Zins ist bezahlt")
	await hand.press("buy_seed")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", need], "Kauf mit der fehlenden Menge")
	same(yard().warning(2000), "", "vor keinem Zins wird mehr gewarnt")
	await hand.command("a")
	await hand.settle()
	same(me()["stock"]["rye"], need, "gekauft")
	await hand.leave()
	Rumble.stop()
	motor.hits.clear()


## Feierabend zu Martini, ehrlich geantwortet, bis zur Warnung.
func _martini() -> void:
	await hand.hold_end()
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	await hand.press("bailiff_close")
	await create_timer(0.7).timeout


func _sheet_text(node: Node) -> String:
	var out: String = node.text + "\n" if node is Label else ""
	for c: Node in node.get_children():
		out += _sheet_text(c)
	return out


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


## Die Datei, die zuletzt auf einen Spieler gelegt wurde.
func _file() -> String:
	var last: AudioStreamPlayer = Sound._players[-1]
	return "" if last.stream == null else last.stream.resource_path.get_file().get_basename()


## Was öfter klingt, klingt nie zweimal hintereinander gleich, vor allem der Klick auf ein Gebäude.
func _variety() -> void:
	await _start(7, 1, 4)
	for at: String in ["fields", "hay", "goods", "cows"]:
		await hand.go_to(at)
		# Mit der Maus geht mit dem Klick aufs Gebäude gleich die Auswahl auf, ein zweiter Klick nähme schon einen Punkt daraus.
		await hand.leave()
		var got: Array = []
		for i: int in 8:
			Sound._last.clear()
			if hand.device == "mouse":
				await hand.go_to(at)
			else:
				await hand.command("a")
			await hand.frames(2)
			got.append(_file())
			await hand.command("b")
		_differ(got, 4 if at == "fields" else 2, "Klick auf " + at)
	for name: String in ["menue_waehlen", "menue_bestaetigen", "muenze_auf", "mist_forke", "sense", "korb"]:
		var got: Array = []
		for i: int in 6:
			Sound._last.clear()
			if name.begins_with("menue"):
				Sound.menu(name)
			else:
				Sound.play(name)
			await hand.frames(2)
			got.append(_file())
		_differ(got, 2 if name == "korb" else 3, name)


func _differ(got: Array, kinds: int, what: String) -> void:
	for i: int in range(1, got.size()):
		ok(got[i] != got[i - 1], "%s: zweimal hintereinander %s in %s" % [what, got[i], got])
	var seen: Dictionary = {}
	for file: String in got:
		seen[file] = true
	ok(seen.size() >= kinds, "%s: nur %d Fassungen %s" % [what, seen.size(), seen.keys()])


func _flock() -> Array:
	var out: Array = main.game.map._things.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion() and str(n.get_meta("art", "")).begins_with("schaf-"))
	out.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool: return a.position.y < b.position.y)
	return out


func _craters() -> int:
	return main.game.map._fields.get_children().filter(func(n: Node) -> bool: return not n.is_queued_for_deletion() and n.get_meta("art", "") == "schaf_krater").size()


## Ein echter Mausklick auf diesen Punkt der Karte, egal mit welchem Gerät der Lauf sonst spielt.
func _click_map(point: Vector2) -> void:
	var map: Control = main.game.map
	map.jump(point)
	await hand.frames(2)
	var at: Vector2 = map.get_global_transform() * map.to_screen(point)
	ok(not yard()._has_point(at), "Bedienung liegt über %s" % point)
	await hand._click_at(at)


## Mitten auf den Leib.
func _body(sheep: Sprite2D) -> Vector2:
	return sheep.position + sheep.offset + sheep.texture.get_size() / 2


## So oft klicken. Jeder Klick muss ankommen, also auch jedes Mal mähen.
func _poke(point: Vector2, times: int) -> void:
	Sound.heard.clear()
	for i: int in times:
		Sound._last.clear()
		await _click_map(point)
		await hand.frames(2)
	var bleats: int = Sound.heard.filter(func(n: String) -> bool: return n.begins_with("maeh")).size()
	same(bleats, mini(times, 14), "jeder Klick mäht")


func _gone(sheep: Sprite2D) -> bool:
	for i: int in 240:
		if not sheep.visible:
			return true
		await hand.frames()
	return false


## 15 Klicks auf dasselbe Schaf: Es geht in die Luft, bis zur nächsten Runde. Die Partie merkt davon nichts.
func _sheep() -> void:
	await _start(7, 1, 4)
	var flock: Array = _flock()
	same(flock.size(), 3, "drei Schafe")
	var first: Sprite2D = flock[0]
	var other: Sprite2D = flock[1]
	var spot: Vector2 = _body(first)
	var beside: Vector2 = _body(other)
	var session: Object = main.game.play.session
	var before: Array = [session.game.state_hash(), JSON.stringify(main.game.play.to_data())]
	await _poke(beside, 13)
	await _poke(spot, 14)
	await create_timer(0.5).timeout
	same([first.visible, other.visible, _craters()], [true, true, 0], "14 Klicks lösen nichts aus, zwei Schafe zählen getrennt")
	ok(not Sound.heard.has("knall"), "kein Knall vor dem 15. Klick")
	Sound.heard.clear()
	await _click_map(spot)
	ok(await _gone(first), "der 15. Klick sprengt das Schaf")
	same([other.visible, flock[2].visible, _craters()], [true, true, 1], "nur dieses, und dort liegt ein Krater")
	ok(Sound.heard.has("knall"), "mit Knall")
	same([session.game.state_hash(), JSON.stringify(main.game.play.to_data())], before, "Zustand und Spielstand unberührt")

	# Gebäude daneben, davor und dahinter bleiben klickbar. Dazu stellt sich das dritte Schaf mitten darauf.
	var third: Sprite2D = flock[2]
	var house: Vector2 = main.game.map.place_of("goods").get_center()
	await _click_map(house)
	same([yard().at, yard().mode], ["goods", "menu"], "der Speicher lässt sich anklicken")
	await hand.leave()
	var home: Vector2 = third.position
	for shift: float in [1.0, -1.0]:
		third.position = house + Vector2(0, third.texture.get_height() / 2.0 + shift)
		Sound.heard.clear()
		await _click_map(house)
		same([yard().at, yard().mode], ["goods", "menu"], "auch mit Schaf darauf (%s)" % shift)
		ok(not Sound.heard.any(func(n: String) -> bool: return n.begins_with("maeh")), "das Schaf schweigt, wo ein Haus ist")
		await hand.leave()
	third.position = home

	# Speichern und Laden: Das Schaf ist einfach da.
	main.save_to("1", false)
	main.load_from("1")
	await hand.until_free()
	same([_flock().filter(func(s: Sprite2D) -> bool: return s.visible).size(), _craters()], [3, 0], "nach dem Laden sind alle da")

	# Noch einmal, dann die nächste Runde.
	spot = _body(_flock()[0])
	for i: int in 15:
		await _click_map(spot)
	ok(await _gone(_flock()[0]), "nach dem Laden geht es wieder")
	var round_: int = main.game.round_now()
	main.game.act({"type": "end_turn"})
	await hand.until_free()
	ok(main.game.round_now() > round_, "eine Runde weiter")
	same([_flock().filter(func(s: Sprite2D) -> bool: return s.visible).size(), _craters()], [3, 0], "Schaf wieder da, Krater weg")


## Ein Klick auf ein Namensschild gilt dem Gebäude, auch wenn ein Schaf darunter steht. Daneben mäht es wie immer.
func _sheep_sign() -> void:
	await _start(7, 1, 4)
	var sheep: Sprite2D = _flock()[2]
	var map: Control = main.game.map
	var signs: Dictionary = yard().tags.at.duplicate()
	signs[yard().at] = yard().sign_at
	var tried: int = 0
	for id: String in signs:
		await hand.leave()
		yard().visit("yard")
		await hand.settle()
		if not yard().tags.at.has(id) and id != yard().at:
			continue
		var rect: Rect2 = yard().sign_at if id == yard().at else yard().tags.at[id]
		var on: Vector2 = rect.get_center() * yard().unit()
		# Nur wo unter dem Schild freies Feld ist, käme überhaupt ein Schaf in Frage.
		if yard()._has_point(on) or map.role_at(on) != "":
			continue
		tried += 1
		sheep.position = map.to_map(on) - sheep.offset - sheep.texture.get_size() / 2
		ok(map.sheep_at(on) != "", "ein Schaf steht unter dem Schild von " + id)
		Sound.heard.clear()
		Sound._last.clear()
		await hand._click_at(on)
		await hand.settle()
		same(yard().at, id, "Klick aufs Schild von " + id)
		ok(not Sound.heard.any(func(n: String) -> bool: return n.begins_with("maeh")), "das Schaf unter dem Schild von %s schweigt" % id)
	ok(tried > 0, "mindestens ein Schild über freiem Feld")

	# Neben dem Schild ist das Schaf wieder gemeint.
	await hand.leave()
	yard().visit("yard")
	await hand.settle()
	var beside := Vector2.ZERO
	for id: String in yard().tags.at:
		var rect: Rect2 = yard().tags.at[id]
		for spot: Vector2 in [Vector2(rect.end.x + 6, rect.get_center().y), Vector2(rect.position.x - 6, rect.get_center().y), Vector2(rect.get_center().x, rect.end.y + 6), Vector2(rect.get_center().x, rect.position.y - 6)]:
			var at: Vector2 = spot * yard().unit()
			if beside == Vector2.ZERO and Rect2(Vector2.ZERO, yard().room()).has_point(spot) and yard().signed(spot) == "" and not yard()._has_point(at) and map.role_at(at) == "":
				beside = at
	ok(beside != Vector2.ZERO, "freier Fleck neben einem Schild")
	sheep.position = map.to_map(beside) - sheep.offset - sheep.texture.get_size() / 2
	Sound.heard.clear()
	Sound._last.clear()
	await hand._click_at(beside)
	await hand.settle()
	ok(Sound.heard.any(func(n: String) -> bool: return n.begins_with("maeh")), "neben dem Schild mäht es")


## Zwei Menschen an einem Gerät: Der Krater gehört zum Hof, der geklickt hat.
func _sheep_two() -> void:
	await hand.begin(7, 1, 4, 2)
	await hand.press("seat")
	await hand.until_free()
	var spot: Vector2 = _body(_flock()[0])
	for i: int in 15:
		await _click_map(spot)
	ok(await _gone(_flock()[0]), "erster Hof sprengt")
	same(_craters(), 1, "Krater beim ersten")
	var first: int = main.game.viewer
	var round_: int = main.game.round_now()
	main.game.act({"type": "end_turn"})
	await hand.frames(5)
	await hand.press("seat")
	await hand.until_free()
	same([main.game.viewer != first, main.game.round_now(), _flock().filter(func(s: Sprite2D) -> bool: return s.visible).size(), _craters()], [true, round_, 3, 0], "beim anderen Hof stehen in derselben Runde alle")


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

## Form des Zeigers an dieser Stelle, so wie Godot sie sucht: beim obersten Bedienteil unter der Maus.
func _shape_at(at: Vector2) -> int:
	hand._mouse(at)
	await hand.frames(3)
	var over: Control = root.gui_get_hovered_control()
	return over.get_cursor_shape() if over != null else -1


func _shapes_of_buttons(where: String) -> void:
	await hand.frames(3)
	var seen: Array = root.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree())
	ok(not seen.is_empty(), where + ": Knöpfe da")
	print("Zeiger %s: %d Knöpfe, %d gesperrt" % [where, seen.size(), seen.filter(func(b: Button) -> bool: return b.get_meta("reason", "") != "").size()])
	for b: Button in seen:
		same(b.mouse_default_cursor_shape, Control.CURSOR_POINTING_HAND if b.get_meta("reason", "") == "" else Control.CURSOR_ARROW, "%s: Zeiger über %s" % [where, b.get_meta("id", b.name)])


## Über allem Anklickbaren die Gabel mit Heu, sonst die leere: Startbild, Hof, Karte, Blätter, Handel, Vogt.
func _cursor() -> void:
	main.show_start()
	await _shapes_of_buttons("Startbild")
	same(await _shape_at(hand.find("go").get_global_rect().get_center()), Control.CURSOR_POINTING_HAND, "Startbild, Knopf unter der Maus")
	var edit: LineEdit = root.find_children("*", "LineEdit", true, false)[0]
	same(await _shape_at(edit.get_global_rect().get_center()), Control.CURSOR_IBEAM, "Textstrich im Eingabefeld")

	await _start(7, 1, 4)
	await hand.settle()
	var u: float = yard().unit()
	same(await _shape_at(yard().zones["end"].get_center() * u), Control.CURSOR_POINTING_HAND, "Feierabend")
	same(await _shape_at(Vector2(yard().room().x / 2, 9) * u), Control.CURSOR_ARROW, "leere Stelle der Leiste")
	# Zuerst das Schild: Die Maus über einem Haus wählt es aus, danach hängen die Schilder anders.
	same(await _shape_at((yard().tags.at["hay"] as Rect2).get_center() * u), Control.CURSOR_POINTING_HAND, "Namensschild")
	var found: Dictionary = {}
	for y: int in range(50, int(yard().room().y) - 30, 6):
		for x: int in range(10, int(yard().room().x) - 10, 6):
			var p: Vector2 = Vector2(x, y) * u
			if not yard()._has_point(p) and yard().signed(Vector2(x, y)) == "":
				found[main.game.map.role_at(p) != ""] = p
	same(found.size(), 2, "Haus und freie Wiese im Bild")
	for house: bool in found:
		same(await _shape_at(found[house]), Control.CURSOR_POINTING_HAND if house else Control.CURSOR_ARROW, "Karte bei %s" % found[house])

	main.show_menu()
	await _shapes_of_buttons("Menü")
	main.close()
	main.game.open_trade()
	await _shapes_of_buttons("Handel")
	main.game.back()
	await _start(21, 2, 4)
	main.game.visit_bailiff()
	await hand.skip_film()
	await _shapes_of_buttons("Vogt")


## Was mit der Maus gehen muss: Karte füllt jedes Fenster, jedes Zeichen erklärt sich, Wimpel führen hin, Menge, offene
## Arbeit und die Warnung vor dem Feierabend haben Knöpfe.
func _pointer() -> void:
	if hand.device != "mouse":
		return
	await _cursor()
	await _start(7, 1, 4)
	var was: Vector2i = root.size
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440), Vector2i(3840, 2118), Vector2i(3840, 2160)]:
		root.size = window
		await hand.frames(3)
		same(Pointer.zoom, Sheet.zoom_for(window), "Zeiger so grob wie die Bilder bei %s" % window)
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
	var before: int = yard().amount
	var plus: Vector2 = yard().zones["btn:right"].get_center() * yard().unit()
	hand._mouse(plus)
	hand._mouse(plus, MOUSE_BUTTON_LEFT, true)
	await create_timer(0.8).timeout
	hand._mouse(plus, MOUSE_BUTTON_LEFT, false)
	await hand.frames(2)
	ok(yard().amount > before + 12, "gedrückt halten zählt weiter: %d" % yard().amount)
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
	main._begin(Match.start(main.data, Session.for_game(Game.from_json(main.data, FileAccess.get_file_as_string("res://tests/faelle/fruehling_ohne_saat.json"))["game"])))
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


## Ohne Korn zum Säen: Man liest, dass man kaufen muss, und ein Schritt führt mit der fehlenden Menge in den Kauf.
func _seed_hint() -> void:
	await _start(7, 2, 4)
	_stock("rye", 0, 2000)
	await hand.settle()
	var need: int = me()["sow_now"].size() * int(me()["seed"]["rye"])
	ok(need > 0, "im Herbst sind Felder für Roggen dran")
	var bought: String = Texts.say("UI_LINE_SEED_NONE", {"good": "GOOD_RYE"})
	same(yard().place("fields")["line"], bought, "das Schild sagt: kaufen")
	var row: Array = main.game.open_work().filter(func(w: Dictionary) -> bool: return w["id"] == "seed")
	same(row.map(func(w: Dictionary) -> Array: return [w["text"], w["lost"]]), [[Texts.say("UI_OPEN_SEED_BUY", {"good": "GOOD_RYE", "n": need}), true]], "Offenes sagt: kaufen")

	# Am Acker ein Druck.
	await hand.go_to("fields")
	if hand.device == "mouse":
		# Mit der Maus: die Hinweiszeile unten, dort steht, was X tut.
		await hand.command("b")
		await hand._click_at(hand._spot(yard().zones["do:x"]))
	else:
		await hand.command("x")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", need], "Acker, ein Druck: Mengenwahl mit der fehlenden Menge")
	await hand.leave()

	# Im Feldfenster steht der Kauf unter den Kacheln.
	await hand.option("fields", "look")
	await hand.settle()
	same([yard().window.get("note", ""), yard().window["all"].get("id", "")], [bought, "seed_buy"], "Feldfenster: Satz und Knopf")
	ok(Pen.width(bought) <= 196, "der Satz passt ins Fenster: %d" % Pen.width(bought))
	await hand.command("x")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", need], "Feldfenster, ein Druck")
	await hand.leave()

	# Aus „Das steht an“ direkt in den Kauf.
	Settings.list_auto = true
	yard().listed = -1
	main.game.refresh()
	await hand.frames(5)
	Settings.list_auto = false
	same(yard().mode, "work", "die Liste geht auf")
	var at: int = yard().list_rows().map(func(w: Dictionary) -> String: return w["id"]).find("seed")
	ok(at >= 0, "die Saat steht in der Liste")
	await hand.settle()
	if hand.device == "mouse":
		await hand._click_at(hand._spot(yard().zones["work:%d" % at]))
	else:
		for i: int in at:
			await hand.command("down")
		await hand.command("a")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", need], "Liste, ein Schritt")
	await hand.leave()

	# Feierabend: erst der Vogt, dann die Warnung mit dem Kauf. Gesperrt wird nichts.
	await hand.hold_end()
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	await hand.press("bailiff_close")
	await create_timer(0.7).timeout
	same(main.sheet_name, "short", "der Feierabend warnt auch im Herbst")
	ok(hand.find("buy_seed") != null and hand.find("end_anyway") != null, "Kaufen und trotzdem Feierabend")
	await hand.press("buy_seed")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", need], "Warnung, ein Druck")
	await hand.command("a")
	await hand.settle()
	same(me()["stock"]["rye"], need, "gekauft")
	await hand.leave()
	same(main.game.open_work().filter(func(w: Dictionary) -> bool: return w["id"] == "seed"), [], "nach dem Kauf nichts mehr in der Liste")
	_no_seed_hint("nach dem Kauf")

	# Genug Korn von Anfang an: kein Wort davon.
	await _start(7, 2, 4)
	_stock("rye", 500, 2000)
	await hand.settle()
	_no_seed_hint("genug Roggen")

	# Hafer im Frühling, nur ein Teil reicht: Säen bleibt oben, der Kauf steht dabei, die Warnung nennt den Rest.
	await _start(7, 4, 4)
	var each: int = me()["seed"]["oats"]
	var fields: int = me()["sow_now"].size()
	_stock("oats", each * fields - 3, 2000)
	await hand.settle()
	same(yard().place("fields")["line"], Texts.say("UI_LINE_SEED", {"good": "GOOD_OATS", "fits": fields - 1, "n": fields}), "Teilmenge am Schild")
	same(yard().place("fields")["options"].map(func(o: Dictionary) -> String: return o["id"]).slice(0, 3), ["work_all", "look", "seed_buy"], "säen geht noch")
	await _ring()
	same(main.sheet_name, "short", "Warnung bei Teilmenge")
	await hand.press("buy_seed")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", 3], "nur der Rest")
	await hand.leave()

	# Ohne Geld bleibt der alte Weg, kein Kaufknopf.
	_stock("oats", 0, 0)
	await hand.settle()
	same(yard().place("fields")["line"], Texts.say("UI_SEED_BROKE"), "ohne Geld erst verkaufen")
	ok(not main.game.can_buy_seed() and yard().place("fields")["options"][0]["id"] == "work_all", "kein Kauf angeboten")

	# Mudder schickt im ersten Herbst zum Kaufen, statt „gibt es nicht“ zu sagen.
	await _start(7, 2, 4)
	_stock("rye", 0, 2000)
	Settings.mudder_done = ["market"]
	Settings.mudder = true
	main.game.refresh()
	await hand.frames(5)
	var told: Dictionary = yard()._mudder.now
	same([told.get("id", ""), told.get("place", ""), told.get("text", "")], ["sow2", "fields", "MUDDER_SEED_RYE"], "Mudder")
	Settings.mudder = false
	Settings.mudder_done = []
	Rumble.stop()
	motor.hits.clear()


## Kein Geld für die Saat: Das Blatt sagt es und führt zu dem, was sich verkaufen lässt. Gibt es nichts, sagt es das.
func _seed_broke() -> void:
	await _start(7, 4, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	_bare(0, 0)
	_cared()
	await hand.settle()
	var lack: int = me()["sow_now"].size() * int(me()["seed"]["oats"])
	await _ring()
	var said: String = _sheet_text(main.sheet)
	ok(said.contains("und dafür reicht das Geld nicht. Erst was verkaufen."), "das Blatt sagt, dass Geld fehlt: " + said)
	ok(hand.find("buy_seed") == null and hand.find("go_work") == null, "kein Kauf, kein Umweg")
	same(hand.find("seed_way").text if hand.find("seed_way") != null else "", Texts.say("UI_SELL_COW"), "der Knopf zur Kuh")
	if hand.find("seed_way") == null:
		return
	var cows: int = me()["cows"].size()
	await hand.press("seed_way")
	await hand.settle()
	same([yard().at, yard().mode, yard().list], ["fields", "tiles", "sell"], "ein Druck: Kühe verkaufen")
	await hand.command("a")
	await hand.command("a")
	await hand.settle()
	same(me()["cows"].size(), cows - 1, "verkauft")
	ok(int(me()["money"]) > 0 and main.game.can_buy_seed(), "danach lässt sich Saat kaufen")
	same(yard().place("fields")["options"].map(func(o: Dictionary) -> String: return o["id"]).has("seed_buy"), true, "der Acker bietet den Kauf")
	await hand.leave()

	# Überschuss geht vor der Kuh.
	_bare(0, 0)
	farm["stock"]["rye"] = 300
	main.game.refresh()
	await hand.settle()
	await _ring()
	await hand.press("seed_way")
	await hand.settle()
	same([yard().mode, yard().list, yard().tile_id()], ["tiles", "goods_sell", "rye"], "Überschuss: zum Speicher")
	await hand.leave()

	# Nichts zu verkaufen.
	_bare(0, 0)
	farm["cows"] = []
	main.game.refresh()
	await hand.settle()
	same(yard().place("fields")["line"], Texts.say("UI_SEED_NOTHING"), "Schild")
	ok(Pen.width(Texts.say("UI_SEED_NOTHING")) <= 196, "der Satz passt ins Fenster: %d" % Pen.width(Texts.say("UI_SEED_NOTHING")))
	await _ring()
	said = _sheet_text(main.sheet)
	ok(said.contains("Zum Säen fehlen %d Scheffel" % lack) and said.contains("nichts zu verkaufen: Dafür bleibt der Acker leer."), "das Blatt ist ehrlich: " + said)
	ok(hand.find("seed_way") == null and hand.find("go_work") == null and hand.find("end_anyway") != null, "nur Feierabend")
	await hand.press("end_anyway")
	await hand.until_free()

	# Ein Feld geht, fürs zweite fehlt Geld: kein Kauf, der nicht geht.
	await _start(7, 4, 4)
	_bare(int(me()["seed"]["oats"]), 0)
	await hand.settle()
	ok(me()["sow_now"].size() > 1 and not main.game.can_buy_seed(), "ohne Geld auch bei einer Teilmenge kein Kauf")


## Alle Kühe versorgt, für Teile, die etwas anderes prüfen: Vor unversorgten warnt der Feierabend immer.
func _cared() -> void:
	for cow: Dictionary in main.game.play.session.game.state["farms"][0]["cows"]:
		cow["cared"] = true


## Hof ohne alles außer so viel Hafer und Geld.
func _bare(oats: int, money: int) -> void:
	var stock: Dictionary = main.game.play.session.game.state["farms"][0]["stock"]
	for good: String in stock:
		stock[good] = 0
	_stock("oats", oats, money)


## Das Geld reicht nur für einen Teil der fehlenden Saat: Die Mengenwahl sagt es.
func _seed_short() -> void:
	await _start(7, 4, 4)
	_bare(0, 190)
	await hand.settle()
	var lack: int = me()["sow_now"].size() * int(me()["seed"]["oats"])
	var most: int = Words.affordable(main.data, main.game.view_now(), "oats")
	ok(most >= int(me()["seed"]["oats"]) and most < lack, "das Geld reicht für einen Teil: %d von %d" % [most, lack])
	await hand.option("fields", "seed_buy")
	await hand.settle()
	same([yard().mode, yard().amount], ["count", most], "die Mengenwahl steht beim Höchsten")
	same(yard().count_now().get("short", ""), "Dein Geld reicht nur für %d. Zum Säen fehlen %d." % [most, lack], "und sagt, warum")
	await hand.leave()
	_bare(0, 5000)
	await hand.settle()
	await hand.option("fields", "seed_buy")
	await hand.settle()
	ok(not yard().count_now().has("short"), "genug Geld: kein Wort")
	await hand.leave()


## Die Saat liegt bereit, gesät ist noch nicht: Das Blatt sagt nicht, der Boden ruhe sich aus.
func _seed_unsown() -> void:
	await _start(7, 4, 4)
	_bare(500, 2000)
	await hand.settle()
	await _ring()
	var said: String = _sheet_text(main.sheet)
	ok(said.contains("noch gesät werden müssen: %d. Die Saat liegt im Speicher." % me()["sow_now"].size()), "noch zu säen: " + said)
	ok(not said.contains("ruht sich aus"), "keine Brache: " + said)


## Das Korn reicht nur für einen Teil: Der Knopf sagt, wie viele Felder gehen.
func _seed_some() -> void:
	await _start(7, 4, 4)
	var due: int = me()["sow_now"].size()
	ok(due > 1, "mehrere Felder sind dran")
	_bare(int(me()["seed"]["oats"]), 2000)
	await hand.settle()
	var want: String = "1 von %d säen" % due
	same(yard().place("fields")["options"][0]["label"], want, "im Menü")
	await hand.option("fields", "look")
	await hand.settle()
	same([yard().window["all"]["label"], yard().window["all"]["days"]], [want, me()["work"]["sow"]["next"]], "im Feldfenster, mit den Tagen dafür")
	await hand.command("x")
	await hand.settle()
	same(me()["sow_now"].size(), due - 1, "ein Feld ist gesät")
	await hand.leave()
	_bare(500, 2000)
	await hand.settle()
	await hand.option("fields", "look")
	await hand.settle()
	same(yard().window["all"]["label"], Texts.say("UI_ALL"), "genug Korn: „Alle“")
	await hand.leave()
	# Drei Felder, Korn für zwei, Tage für eins: Es zählt, was wirklich geht.
	await _start(7, 4, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	var extra: int = range(farm["fields"].size()).filter(func(i: int) -> bool: return farm["fields"][i]["crop"] == "" and not me()["sow_now"].has(i))[0]
	farm["fields"][extra]["plan"] = "oats"
	farm["days"] = int(me()["work"]["sow"]["next"])
	_bare(2 * int(me()["seed"]["oats"]), 2000)
	await hand.settle()
	same(yard().place("fields")["options"][0]["label"], "1 von %d säen" % (due + 1), "Korn für zwei, Tage für eins")
	Rumble.stop()
	motor.hits.clear()


## Auch im Herbst ist ein geplantes, nicht gesätes Feld verloren: Der Feierabend fragt nach. Brache fragt niemand.
func _autumn_sow() -> void:
	await _start(7, 2, 4)
	_stock("rye", 500, 2000)
	await hand.settle()
	await hand.option("lord", "bailiff")
	await hand.skip_film()
	await hand.press("answer:honest")
	await hand.skip_film()
	await hand.press("bailiff_close")
	await hand.settle()
	await hand.leave()
	var due: Array = me()["sow_now"].duplicate()
	ok(not due.is_empty(), "Felder für Roggen sind dran")
	same(main.game.lost_work().filter(func(w: Dictionary) -> bool: return w["id"] in ["sow", "seed"]).map(func(w: Dictionary) -> String: return w["id"]), ["sow"], "Saat ist da, gesät ist nicht")
	await _ring()
	same(main.sheet_name, "short", "die Rückfrage kommt")
	ok(hand.find("buy_seed") == null, "nichts zu kaufen")
	await hand.press("go_work")
	await hand.settle()
	same([yard().at, yard().mode, yard().option().get("id", "")], ["fields", "menu", "work_all"], "direkt zum Säen")
	await hand.command("a")
	await hand.settle()
	same(due.filter(func(i: int) -> bool: return me()["fields"][i]["crop"] != "rye"), [], "gesät")
	same(main.game.lost_work().filter(func(w: Dictionary) -> bool: return w["id"] in ["sow", "seed"]), [], "danach fragt niemand mehr")

	# Dieselben Felder auf eigenen Wunsch in der Brache, auch ohne Korn: kein Wort, keine Rückfrage.
	await _start(7, 2, 4)
	_stock("rye", 0, 2000)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	for i: int in due:
		farm["fields"][i]["plan"] = "rest"
	farm["corvee"] = "done"
	main.game.refresh()
	await hand.settle()
	same(me()["sow_now"], [], "Brache")
	same(main.game.open_work().filter(func(w: Dictionary) -> bool: return w["id"] in ["sow", "seed"]), [], "nichts in der Liste")
	_no_seed_hint("Brache")
	Rumble.stop()
	motor.hits.clear()


## Winterfutter: im Sommer gesperrt, im Herbst wählen mit Rückfrage, dann führt „Das steht an“ zu dem, was fehlt.
func _fodder() -> void:
	await _start(7, 1, 4)
	await hand.option("hay", "fodder")
	await hand.frames(3)
	same([yard().mode, yard().trough.offer()["share"]], ["feed", {"rye": 0, "oats": 0, "hay": 100}], "drei Regler, alles Heu")
	ok(range(3).all(func(i: int) -> bool: return yard().off_zones.has("btn:less:%d" % i) and yard().off_zones.has("btn:more:%d" % i)) and yard().off_zones.has("btn:a"), "im Sommer ist alles gesperrt")
	same(yard().trough.reason(), Texts.reason("wrong_season"), "mit Grund")
	if hand.device != "mouse":
		await hand.command("left")
		await hand.command("a")
	same([moves(), yard().mode, yard().trough.offer()["share"]["hay"]], [[], "feed", 100], "im Sommer lässt sich nichts verteilen")
	await hand.leave()

	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["stock"].merge({"hay": 5, "oats": 6, "rye": 500}, true)
	farm["money"] = 5000
	main.game.refresh()
	await hand.option("hay", "fodder")
	await hand.frames(3)
	same([yard().off_zones.has("btn:less:0"), yard().off_zones.has("btn:more:0"), yard().off_zones.has("btn:less:1"), yard().off_zones.has("btn:more:1"), yard().off_zones.has("btn:a")], [false, true, true, false, true], "bei hundert Prozent Heu geht nur weniger Heu oder mehr Getreide, und das gilt schon")
	for step: Array in [["hay", 70, 30, 0], ["rye", 20, 30, 20], ["oats", 40, 40, 20], ["hay", 50, 40, 10]]:
		await hand.spread(step[0], step[1])
		var share: Dictionary = yard().trough.offer()["share"]
		same([share["oats"], share["rye"]], step.slice(2), "%s auf %d %%" % step.slice(0, 2))
	same(yard().trough.offer()["share"], {"rye": 10, "oats": 40, "hay": 50}, "Vorschau")
	same(moves(), [], "noch ist nichts gewählt")
	await hand.leave()
	await hand.option("hay", "fodder")
	same([moves(), yard().trough.offer()["share"]["hay"]], [[], 100], "Zurück verwirft")
	await hand.spread("oats", 50)
	await hand.command("a")
	same([yard().mode, yard().trough.asking, moves()], ["feed", true, []], "erst die Rückfrage: Die Saat reicht nicht")
	await hand.frames(3)
	ok(not yard().zones.keys().any(func(id: String) -> bool: return id.begins_with("btn:less") or id.begins_with("btn:more") or id.begins_with("row:")), "solange steht der Rest still")
	await hand.command("b")
	same([moves(), yard().mode, yard().trough.asking, yard().trough.offer()["share"]["oats"]], [[], "feed", false, 50], "Nein ändert nichts, die Vorschau bleibt")
	await hand.command("a")
	await hand.command("a")
	await hand.settle()
	same(moves(), [{"farm": 0, "type": "feed", "oats": 50, "rye": 0}], "gewählt")
	same([yard().mode, yard().trough.reason()], ["feed", Texts.say("UI_FODDER_SET")], "das Fenster bleibt offen, und es gilt")
	var now: Dictionary = Words.fodder_now(main.game.view_now())
	same([now["share"]["oats"], now["milk"], now["milk_now"]], [50, 10, 0], "voll gäbe es zehn Prozent, mit dem Vorrat nichts")
	ok(int(now["lack"]["hay"]) > 0 and int(now["lack"]["oats"]) > 0, "von beidem fehlt etwas")
	var row: Array = main.game.open_work().filter(func(w: Dictionary) -> bool: return w["id"] == "hay")
	ok(row.size() == 1 and str(row[0]["text"]).contains(Words.amounts(Words.fodder_missing(main.game.view_now(), now))), "„Das steht an“ nennt beides: %s" % [row])
	same(main.game.lost_work().filter(func(w: Dictionary) -> bool: return w["id"] in ["hay", "fodder"]), [], "im Herbst warnt der Feierabend noch nicht")
	# Der Speicher hält zurück, was ins Vieh soll.
	ok(Words.kept_said(main.data, main.game.view_now(), "oats").contains(Texts.say("UI_KEEP_FODDER", {"n": main.game.view_now()["me"]["reserve"]["oats"]["fodder"]})), "die Reserve nennt das Vieh")

	# Im Winter frisst es dann wirklich Saat weg: Der Feierabend warnt. Mit genug von allem nicht mehr.
	main.game.play.session.game.state["round"] += 1
	farm["stock"].merge({"hay": 500, "oats": int(now["need"]["oats"])}, true)
	main.game.refresh()
	await hand.frames(5)
	same(main.game.lost_work().map(func(w: Dictionary) -> String: return w["id"]).has("fodder"), true, "Saat in Gefahr")
	farm["stock"]["oats"] = 500
	main.game.refresh()
	await hand.frames(5)
	same(main.game.lost_work().filter(func(w: Dictionary) -> bool: return w["id"] in ["hay", "fodder"]), [], "genug da")
	await hand.leave()


## „Das steht an“ aufmachen und diese Zeile nehmen, mit dem Gerät, das gerade geprüft wird.
func _take_row(id: String) -> void:
	await hand.settle()
	yard()._show_work()
	yard().touch()
	await hand.frames(3)
	var at: int = yard().list_rows().map(func(w: Dictionary) -> String: return w["id"]).find(id)
	ok(yard().mode == "work" and at >= 0, "%s steht in der Liste: %s" % [id, yard().list_rows()])
	if at < 0:
		return
	if hand.device == "mouse":
		await hand._click_at(hand._spot(yard().zones["work:%d" % at]))
	else:
		for i: int in at:
			await hand.command("down")
		await hand.command("a")
	await hand.settle()


func _open_ids() -> Array:
	return main.game.open_work().map(func(w: Dictionary) -> String: return w["id"])


## Leere Küche: Liste und Feierabend sagen, was das Essen beim Abschluss kostet, und führen in den Kauf.
func _empty_kitchen() -> void:
	await _start(7, 4, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	for f: Dictionary in farm["fields"]:
		f["plan"] = "rest"
	farm["corvee"] = "done"
	_cared()
	_bare(0, 5000)
	await hand.settle()
	var food: Dictionary = Words.meal(main.data, main.game.view_now(), false)
	same(food.get("n", 0), me()["food_need"], "gar kein Korn: Es fehlt das ganze Essen")
	var said: String = "Zum Essen fehlt Korn: %d Scheffel, beim Abschluss für %s" % [food["n"], Texts.money(food["money"], "SHORT")]
	same(main.game.open_work().filter(func(w: Dictionary) -> bool: return w["id"] == "food").map(func(w: Dictionary) -> Array: return [w["text"], w["lost"]]), [[said, true]], "Offenes sagt, was fehlt und was es kostet")
	var want: Array = ["goods", "count", "goods_buy", food["good"], food["n"]]
	await _take_row("food")
	same([yard().at, yard().mode, yard().list, yard().tile_id(), yard().amount], want, "Liste, ein Schritt")
	await hand.leave()
	await _ring()
	same(main.sheet_name, "short", "der Feierabend warnt")
	ok(_sheet_text(main.sheet).contains(said + "."), "mit demselben Satz: " + _sheet_text(main.sheet))
	await hand.press("go_work")
	await hand.settle()
	same([yard().at, yard().mode, yard().list, yard().tile_id(), yard().amount], want, "Warnung, ein Druck")
	await hand.command("a")
	await hand.settle()
	same([me()["stock"][food["good"]], _open_ids().has("food"), main.game.lost_work()], [food["n"], false, []], "gekauft, und niemand fragt mehr")
	await hand.leave()

	# Das Geld reicht nur für einen Teil, und dann für gar nichts: wie bei der Saat.
	_bare(0, 50)
	await hand.settle()
	await _take_row("food")
	var most: int = Words.affordable(main.data, main.game.view_now(), yard().tile_id())
	ok(most > 0 and most < int(food["n"]), "das Geld reicht für einen Teil: %d" % most)
	same([yard().amount, yard().count_now().get("short", "")], [most, "Dein Geld reicht nur für %d. Es fehlen %d." % [most, food["n"]]], "die Mengenwahl sagt es")
	await hand.leave()
	_bare(0, 0)
	await hand.settle()
	await _take_row("food")
	same([yard().at, yard().mode, yard().list], ["cows", "tiles", "sell"], "ohne Geld: Kuh verkaufen")
	await hand.leave()
	await _ring()
	ok(_sheet_text(main.sheet).contains(". Dafür reicht das Geld nicht. Erst was verkaufen."), "das Blatt sagt, dass Geld fehlt: " + _sheet_text(main.sheet))
	await hand.press("go_work")
	await hand.settle()
	same([yard().at, yard().mode, yard().list], ["cows", "tiles", "sell"], "auch aus der Warnung")
	await hand.leave()
	farm["cows"] = []
	_bare(0, 0)
	await hand.settle()
	await _ring()
	ok(_sheet_text(main.sheet).contains(". Kein Geld, und zu verkaufen gibt es auch nichts."), "das Blatt ist ehrlich: " + _sheet_text(main.sheet))
	ok(hand.find("go_work") == null and hand.find("end_anyway") != null, "nur Feierabend")
	await hand.press("end_anyway")
	await hand.until_free()


## Das Essen fällt nur weg, wenn der Futterpunkt wirklich dasteht und Korn nennt. Liegt im Herbst gerade die Saat im Speicher,
## fehlt dem Vieh nichts, den Leuten nach dem Säen aber schon.
func _kitchen_fodder() -> void:
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["fodder"] = {"oats": 10, "rye": 0}
	farm["cows"] = farm["cows"].slice(0, 1)
	_bare(0, 9000)
	farm["stock"].merge({"hay": 900, "rye": (me()["sow_now"] as Array).size() * int(me()["seed"]["rye"])}, true)
	main.game.refresh()
	farm["stock"]["oats"] = Words.fodder_now(main.game.play.view(0))["need"]["oats"]
	main.game.refresh()
	await hand.settle()
	var fed: Dictionary = Words.fodder_now(main.game.view_now())
	ok(fed["lack"].values().max() == 0 and not Words.fodder_missing(main.game.view_now(), fed).is_empty(), "dem Vieh fehlt nichts, dem Rest schon: %s" % [fed])
	same([_open_ids().has("hay"), _open_ids().has("food")], [false, true], "das Essen steht in der Liste")
	farm["stock"].merge({"rye": 0, "oats": 0}, true)
	main.game.refresh()
	await hand.settle()
	same([_open_ids().has("hay"), _open_ids().has("food")], [true, false], "nennt das Futter das Korn, steht es nur dort")


## Fehlt fürs Winterfutter nur Korn, geht es in den Kauf dieser Sorte. Fehlt Heu, zum Heuschober.
func _grain_way() -> void:
	await _start(7, 3, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["fodder"] = {"oats": 30, "rye": 20}
	farm["corvee"] = "done"
	_cared()
	_bare(0, 9000)
	farm["stock"]["hay"] = 900
	main.game.refresh()
	await hand.settle()
	var missing: Array = Words.fodder_missing(main.game.view_now(), Words.fodder_now(main.game.view_now()))
	same(missing.map(func(p: Array) -> String: return p[0]), ["oats", "rye"], "es fehlt nur Korn")
	ok(not _open_ids().has("food"), "das Essen steckt in dieser Zahl, keine zweite daneben: %s" % [_open_ids()])
	await _take_row("hay")
	same([yard().at, yard().mode, yard().list, yard().tile_id(), yard().amount], ["goods", "count", "goods_buy", "oats", missing[0][1]], "Liste: die erste Sorte")
	await hand.leave()
	await _ring()
	await hand.press("go_work")
	await hand.settle()
	same([yard().at, yard().mode, yard().list, yard().tile_id(), yard().amount], ["goods", "count", "goods_buy", "oats", missing[0][1]], "Warnung: genauso")
	await hand.command("a")
	await hand.settle()
	await hand.leave()
	await _take_row("hay" if _open_ids().has("hay") else "fodder")
	var rest: Array = Words.fodder_missing(main.game.view_now(), Words.fodder_now(main.game.view_now()))
	same([rest.size(), yard().mode, yard().tile_id(), yard().amount], [1, "count", "rye", rest[0][1]], "danach die zweite")
	await hand.command("a")
	await hand.settle()
	same(main.game.lost_work(), [], "zwei Käufe, und alles ist da")
	await hand.leave()

	# Nur Saat und Essen in Gefahr, dem Vieh fehlt nichts.
	farm["fodder"] = {"oats": 50, "rye": 0}
	_bare(0, 9000)
	farm["stock"].merge({"hay": 900, "rye": int(me()["food_need"]) + 1, "oats": int(Words.fodder_now(main.game.play.view(0))["need"]["oats"])}, true)
	main.game.refresh()
	await hand.settle()
	await _take_row("fodder")
	same([yard().mode, yard().tile_id(), yard().amount], ["count", "oats", Words.fodder_missing(main.game.view_now(), Words.fodder_now(main.game.view_now()))[0][1]], "Saat in Gefahr: auch in den Kauf")
	await hand.leave()
	farm["money"] = 0
	main.game.refresh()
	await _take_row("fodder")
	same([yard().mode, yard().list, yard().tile_id()], ["tiles", "goods_sell", "hay"], "ohne Geld: Überschuss verkaufen")
	await hand.leave()

	# „Nein“ in der Rückfrage, dann nachkaufen: Die Regler stehen noch so.
	_bare(0, 9000)
	farm["stock"]["hay"] = 900
	main.game.refresh()
	await hand.option("hay", "fodder")
	await hand.spread("oats", 30)
	await hand.command("a")
	ok(yard().trough.asking, "ohne Korn wird gefragt")
	await hand.command("b")
	await hand.leave()
	farm["stock"].merge({"oats": 500, "rye": 500}, true)
	main.game.refresh()
	await hand.option("hay", "fodder")
	same(yard().trough.shares, {"oats": 30, "rye": 0}, "die Wahl steht noch")
	await hand.leave()

	# Fehlt auch Heu, bleibt es beim Heuschober, und der schlägt die fehlende Menge vor.
	_bare(0, 9000)
	await hand.settle()
	await _take_row("hay")
	same([yard().at, yard().mode], ["hay", "menu"], "Heu fehlt: Heuschober")
	await hand.leave()
	await _ring()
	await hand.press("go_work")
	await hand.settle()
	same([yard().at, yard().mode], ["hay", "menu"], "auch aus der Warnung")
	await hand.leave()
	await hand.option("hay", "hay_buy")
	same(yard().amount, Words.fodder_now(main.game.view_now())["lack"]["hay"], "sein Vorschlag stimmt")
	await hand.leave()


## „Erledigt“ beim Essen nur, wenn es wirklich reicht: nicht, wenn bloß das Winterfutter das Korn mit nennt, und nicht,
## wenn ein Saatrest es deckt, der mit dem Saatkauf wieder Saat wird.
func _food_not_done() -> void:
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["fodder"] = {"oats": 50, "rye": 0}
	_bare(0, 9000)
	farm["stock"]["hay"] = 900
	main.game.refresh()
	await hand.settle()
	yard()._note_season()
	yard()._season = [{"id": "food", "text": "Essen", "place": "goods"}]
	var done: Callable = func() -> bool: return yard().list_rows().any(func(w: Dictionary) -> bool: return w["id"] == "food" and w.get("done", false))
	same([_open_ids().has("food"), _open_ids().has("hay"), done.call()], [false, true, false], "das Futter nennt das Korn: nicht erledigt")

	farm["fodder"] = {"oats": 0, "rye": 0}
	var rest: int = int(me()["seed"]["rye"]) - 1
	farm["stock"].merge({"rye": rest, "oats": int(me()["food_need"]) - 1}, true)
	main.game.refresh()
	await hand.settle()
	var v: Dictionary = main.game.view_now()
	# Lässt sich die Saat nachkaufen, wird der Rest gesät, und das Essen steht an. Die Warnung zählt ihn weiter mit.
	ok(Words.sowing(main.data, v)["fits"] == 0 and not Words.meal(main.data, v, true).is_empty(), "mit dem Saatkauf fehlt das Essen")
	same(Words.meal(main.data, v, false), {}, "wer nicht sät, isst den Rest")
	same([_open_ids().has("food"), done.call(), main.game.lost_work().any(func(w: Dictionary) -> bool: return w["id"] == "food")], [true, false, false], "Saatrest: steht an, die Warnung schweigt")
	farm["money"] = 0
	main.game.refresh()
	await hand.settle()
	same([_open_ids().has("food"), done.call()], [false, false], "ohne Geld für die Saat bleibt der Rest Essen, erledigt ist nichts")

	farm["stock"]["oats"] = 900
	main.game.refresh()
	await hand.settle()
	ok(done.call(), "reicht es auch ohne den Rest, ist es erledigt")


## „Säen“ ist nicht erledigt, bloß weil das Korn weg ist, sondern erst, wenn kein Feld mehr auf Saat wartet.
func _sow_not_done() -> void:
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	_bare(0, 9000)
	farm["stock"]["rye"] = 900
	main.game.refresh()
	await hand.settle()
	yard()._note_season()
	ok((yard()._season as Array).any(func(w: Dictionary) -> bool: return w["id"] == "sow"), "Säen stand an")
	yard()._season = [{"id": "sow", "text": "Säen", "place": "fields"}]
	var done: Callable = func() -> bool: return yard().list_rows().any(func(w: Dictionary) -> bool: return w["id"] == "sow" and w.get("done", false))
	farm["stock"]["rye"] = int(me()["seed"]["rye"]) - 1
	main.game.refresh()
	await hand.settle()
	ok(not (me()["sow_now"] as Array).is_empty(), "Felder sind noch leer")
	same([_open_ids().has("sow"), done.call()], [false, false], "Saatkorn weg: nicht erledigt")
	for f: Dictionary in farm["fields"]:
		if f["crop"] == "":
			f["crop"] = "rye"
	main.game.refresh()
	await hand.settle()
	same([(me()["sow_now"] as Array).size(), done.call()], [0, true], "alles gesät: erledigt")


## Reicht das Geld beim Abschluss nicht fürs Essen, sagt das Blatt, was dann verkauft wird.
func _short_then() -> void:
	var then: String = Texts.say("UI_SHORT_THEN")
	ok(then.ends_with("dann Land."), "die Reihenfolge aus dem Abschluss: " + then)
	await _start(7, 4, 4)
	_bare(0, 0)
	var price: int = Words.meal(main.data, main.game.play.view(0), false)["money"]
	for case: Array in [[0, 1, "ohne Geld"], [price - 1, 1, "ein Pfennig zu wenig"], [price, 0, "es reicht"]]:
		_bare(0, case[0])
		main.game.refresh()
		await hand.settle()
		await _ring()
		same(_sheet_text(main.sheet).count(then), case[1], "%s: %s" % [case[2], _sheet_text(main.sheet)])
		main.close()
		await hand.settle()


## Sind die Tage knapp und ein Tagelöhner zu haben, nennt ihn das Blatt vor dem Feierabend. Sonst nicht.
func _days_hint() -> void:
	await _start(7, 1, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["days"] = 0
	for case: Array in [[2000, true], [0, false]]:
		farm["money"] = case[0]
		main.game.refresh()
		await hand.settle()
		await _ring()
		var said: String = Texts.say("UI_OPEN_DAYS", {"n": main.game.days_short()})
		same([main.sheet_name, main.game.days_short() > 0, _sheet_text(main.sheet).contains(said)], ["short", case[1], case[1]], "%d Pf: %s" % [case[0], _sheet_text(main.sheet)])
		main.close()
		await hand.settle()


## „Saat fehlt“ ohne Geld: Die Zeile führt wie der Knopf am Acker zum Verkaufen, nicht in eine Auswahl ohne Kauf.
func _seed_row_broke() -> void:
	await _start(7, 4, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	for case: Array in [["milk", ["goods", "count", "goods_sell", "milk"]], ["rye", ["goods", "tiles", "goods_sell", "rye"]]]:
		_bare(0, 0)
		farm["stock"][case[0]] = 300
		main.game.refresh()
		await hand.settle()
		yard()._note_season()
		await _take_row("seed")
		same([yard().at, yard().mode, yard().list, yard().tile_id()], case[1], "Saat fehlt, %s im Speicher" % case[0])
		await hand.leave()


## Vergessene Kühe bei reichlich Tagen: Der Feierabend fragt nach und führt zu ihnen. Versorgt geht er gleich.
func _cows_forgotten() -> void:
	await _start(7, 4, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	_bare(0, 9000)
	farm["stock"].merge({"oats": 500, "rye": 500}, true)
	for i: int in me()["sow_now"]:
		farm["fields"][i]["plan"] = "rest"
	main.game.refresh()
	await hand.settle()
	same([main.game.days_short(), main.game.lost_work().map(func(w: Dictionary) -> String: return w["id"])], [0, ["care"]], "Tage genug, nur die Kühe liegen")
	await _ring()
	same([main.sheet_name, _sheet_text(main.sheet).contains(Texts.say("UI_LOST_CARE")), hand.find("end_anyway") != null], ["short", true, true], _sheet_text(main.sheet))
	await hand.press("go_work")
	await hand.settle()
	same(yard().at, "cows", "der Knopf führt zu den Kühen")
	await hand.leave()
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
	main.game.refresh()
	await hand.settle()
	await _ring()
	same([main.sheet_name, main.game.lost_work()], ["", []], "alle versorgt: kein Blatt")
	await hand.until_free()

	# Das längste Blatt (Sommer, alles liegt, Lohn fällig, Tagelöhner zu bezahlen) passt, ohne zu rollen.
	farm["days"] = 0
	farm["hands"] = 3
	_bare(0, int(main.game.play.view(0)["day_price"]))
	main.game.refresh()
	await hand.settle()
	await _ring()
	await hand.frames(5)
	var page: ScrollContainer = main.sheet.page
	ok(main.game.days_short() > 0 and page.get_child(0).size.y <= page.size.y, "längstes Blatt: %d von %d" % [page.get_child(0).size.y, page.size.y])
	main.close()


## Offenes geht vor Erledigtem. Passt nicht alles aufs Blatt, steht darunter, wie viel noch kommt.
func _list_full() -> void:
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	_bare(0, 9000)
	farm["stock"]["milk"] = 5
	main.game.refresh()
	await hand.settle()
	yard()._note_season()
	yard()._season = [{"id": "sow", "text": "Säen", "place": "fields"}, {"id": "money", "text": "Zins", "place": "goods"}]
	var open: Array = _open_ids()
	ok(open.size() > 5 and open.has("hay"), "mehr als fünf offen: %s" % [open])
	yard()._show_work()
	yard().touch()
	await hand.frames(3)
	same(yard().list_rows().map(func(w: Dictionary) -> String: return w["id"]), open.slice(0, 5), "fünf offene, nichts Erledigtes dazwischen")
	same(yard().list_more(), open.size() - 5, "der Rest wird gezählt")
	ok(yard()._rim.work_notes()[0] == "Noch mehr offen: %d" % (open.size() - 5), "und steht darunter: %s" % [yard()._rim.work_notes()])
	await hand.command("b")
	# Weniger offen: Erledigtes füllt die freien Zeilen, und der Satz ist weg.
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
	farm["corvee"] = "done"
	farm["stock"].merge({"hay": 900, "rye": 900}, true)
	main.game.refresh()
	await hand.settle()
	open = _open_ids()
	ok(open.size() < 5, "jetzt passt es: %s" % [open])
	same(yard().list_rows().filter(func(w: Dictionary) -> bool: return not w.get("done", false)).map(func(w: Dictionary) -> String: return w["id"]), open, "alles Offene ist da")
	ok(yard().list_rows().any(func(w: Dictionary) -> bool: return w.get("done", false)), "Erledigtes auch")
	ok(yard().list_more() == 0 and not yard()._rim.work_notes().any(func(s: String) -> bool: return s.begins_with("Noch mehr")), "kein Satz darunter")
	await hand.leave()


## Heu zählt in Fudern zu zwölf Bund. Den krummen Rest nimmt „Alles“.
func _hay_counts() -> void:
	await _start(7, 2, 4)
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["stock"]["hay"] = 5
	farm["money"] = 5000
	main.game.refresh()
	var lack: int = Words.fodder_now(main.game.play.view(0))["lack"]["hay"]
	await hand.option("hay", "hay_buy")
	same([yard().mode, yard().amount], ["count", lack], "vorgeschlagen ist, was fehlt")
	await hand.command("right")
	same(yard().amount, lack + 12, "ein Fuder mehr")
	await hand.command("left")
	await hand.command("a")
	await hand.settle()
	same([moves()[-1]["qty"], me()["stock"]["hay"]], [lack, lack + 5], "gekauft")
	await hand.leave()
	farm["stock"]["hay"] = lack + 40
	main.game.refresh()
	await hand.option("hay", "hay_sell")
	same([yard().amount, yard().count_now()["most"]], [12, lack + 40 - int(me()["fodder"]["need"]["hay"])], "verkaufen: ein Fuder, höchstens der Überschuss")
	await hand.command("x")
	same(yard().amount, yard().count_now()["most"], "„Alles“ nimmt den krummen Rest")
	await hand.command("left")
	await hand.command("left")
	await hand.command("left")
	same(yard().amount, 12, "unter ein Fuder geht es nicht")
	await hand.leave()


func _stock(good: String, have: int, money: int) -> void:
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	farm["stock"][good] = have
	farm["money"] = money
	main.game.refresh()


## Feierabend halten, ohne die Warnung gleich wegzudrücken.
func _ring() -> void:
	await hand.settle()
	hand._hold(true)
	var until: int = Time.get_ticks_msec() + int(yard().HOLD_MSEC * 1.2)
	while Time.get_ticks_msec() < until and yard().held_since >= 0:
		await hand.frames()
	hand._hold(false)
	await hand.frames(5)


func _no_seed_hint(what: String) -> void:
	var line: String = yard().place("fields")["line"]
	var ids: Array = yard().place("fields")["options"].map(func(o: Dictionary) -> String: return o["id"])
	ok(not main.game.can_buy_seed() and not ids.has("seed_buy") and not line.contains(Texts.say("GOOD_RYE")), "kein Saathinweis %s: %s %s" % [what, line, ids])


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
	return str([y.mode, y.tile, y.choice, y.amount, y.released, y.list, y.at, y.info, y._note, y._answer, y._roll, y.deal.pick, y.deal.on, y.trough.pick, y.trough.shares, y.trough.asking, y.talents.pick, y.talents.master, y.talents.tree,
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
							and yard().signed(p) in ["", other["id"]] and not yard().tips.any(func(t: Array) -> bool: return (t[0] as Rect2).has_point(p)):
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
		# Die Runde geht von selbst weiter. Liegt noch Arbeit, kommt erst die Warnung.
		await create_timer(main.game.QUIET_MSEC / 1000.0 + 0.1).timeout
		if main.sheet_name == "short":
			await hand.press("end_anyway")
	await hand.until_free()


## Ein Nachbar redet, während man woanders steht: Dort gibt es keine Leute vom Hof, also auch keine Blase.
func _bubble_elsewhere() -> void:
	await _start(7, 1, 4)
	for location: String in Places.ORDER:
		yard().visit(location)
		yard().chat("farm:0", "Moin.")
		await hand.settle()
		await hand.frames(3)
		ok(yard().location == location, "Blase in %s" % location)
	yard().hush()
	yard().visit("yard")
	await hand.settle()


## Jedes anklickbare Gebäude jedes Orts trägt ein Schild an seinem eigenen Bild: Keines deckt ein anderes Schild,
## Gebäude, jemanden oder die Leisten, ein Klick darauf öffnet das Gebäude, und beim Ziehen bleibt es auf seiner Seite.
func _tags() -> void:
	var was: Vector2i = root.size
	await _start(7, 1, 6)
	for window: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3840, 2118)]:
		root.size = window
		await hand.frames(3)
		for location: String in Places.ORDER:
			await hand.leave()
			yard().visit(location)
			await hand.settle()
			var where: String = "%s bei %s" % [location, window]
			_tags_sound(where)
			if location == "city":
				for id: String in ["office", "tavern"]:
					_clear_of_scenery(id, where)
			var ids: Array = yard().places.map(func(p: Dictionary) -> String: return p["id"])
			for id: String in ids:
				# Am Rand darf eins fehlen, wenn dort Knöpfe liegen: Lieber keins als eins am falschen Ding.
				var whole: bool = Rect2(Vector2.ZERO, yard().room()).grow(-70).encloses(yard().tags._house(id))
				ok(id == yard().at or not whole or yard().tags.at.has(id), "%s: %s ist ganz zu sehen und hat ein Schild" % [where, id])
			if location == "city":
				ok(yard().at == "office" or yard().tags.at.has("office"), where + ": das Kontor hat immer eins")
			# Was nicht im Bild ist, hat sein Schild, sobald man hinsieht.
			for id: String in ids.filter(func(i: String) -> bool: return i != yard().at and not yard().tags.at.has(i)):
				main.game.map.jump(main.game.map.body_of(id).get_center())
				await hand.frames(3)
				ok(yard().tags.at.has(id), "%s: nach dem Hinsehen hat %s ein Schild" % [where, id])
				_tags_sound(where + ", bei " + id)
			if hand.device == "mouse":
				for id: String in ids:
					await hand.leave()
					yard().visit(location)
					if id == yard().at:
						continue
					main.game.map.jump(main.game.map.body_of(id).get_center())
					await hand.settle()
					await hand.frames(3)
					if not yard().tags.at.has(id):
						ok(false, "%s: %s zum Klicken ohne Schild" % [where, id])
						continue
					var middle: Vector2 = yard().tags.at[id].get_center()
					await hand._click_at(middle * yard().unit())
					await hand.settle()
					same(yard().at, id, "%s: Klick aufs Schild" % where)
					if not yard().places.filter(func(p: Dictionary) -> bool: return p["id"] == id)[0]["options"].is_empty():
						same(yard().mode, "menu", "%s: Klick aufs Schild von %s öffnet" % [where, id])
				# Das große Schild zählt wie sein Gebäude.
				await hand.leave()
				yard().visit(location)
				await hand.settle()
				var chosen: String = yard().at
				await hand._click_at(yard().sign_at.get_center() * yard().unit())
				await hand.settle()
				same([yard().at, yard().mode], [chosen, "menu"], where + ": Klick aufs große Schild")
		# Vorräte gehen vor.
		await hand.leave()
		yard().visit("yard")
		await hand.settle()
		yard().command("info")
		await hand.settle()
		await hand.frames(3)
		ok(not yard()._house.wares.is_empty(), "%s: Vorräte stehen da" % window)
		_tags_sound("Info bei %s" % window)
		for id: String in yard().tags.at:
			ok(not yard()._house.wares.any(func(r: Rect2) -> bool: return r.intersects(yard().tags.at[id])), "%s: Schild %s deckt keinen Vorrat" % [window, id])
		yard().command("info_off")
		# Beim Ziehen bleibt jedes auf seiner Seite.
		await hand.settle()
		var held: Dictionary = _sides()
		var moved: Array = []
		for step: int in 12:
			main.game.map.pan(Vector2(5, 3) if step < 6 else Vector2(-5, -3))
			await hand.frames(2)
			var now: Dictionary = _sides()
			for id: String in now:
				var inner: Rect2 = Rect2(Vector2.ZERO, yard().room()).grow(-70)
				if held.has(id) and inner.encloses(yard().tags.at[id]) and now[id].distance_to(held[id]) > 3 and not moved.has(id):
					moved.append(id)
			held = now
		same(moved, [], "%s: beim Ziehen springt kein Schild" % window)
	root.size = was
	await hand.frames(3)
	await hand.leave()


## Krug und Kontor stehen neben Marktständen: Ihr Schild liegt auf keiner Kulisse, solange daneben Platz ist.
func _clear_of_scenery(id: String, where: String) -> void:
	var tags: RefCounted = yard().tags
	ok(tags.at.has(id), "%s: %s hat ein Schild" % [where, id])
	if not tags.at.has(id):
		return
	var scenery: Array = tags._screen(main.game.map.scenery())
	if not scenery.any(func(b: Rect2) -> bool: return b.intersects(tags.at[id])):
		ok(true, "")
		return
	var origin: Vector2 = yard()._on_screen(Rect2()).position
	var others: Array = yard()._solid + yard().zones.values() + [yard().sign_at.grow_side(SIDE_TOP, 5)]
	for other: String in tags.at:
		if other != id:
			others.append(tags.at[other])
	var free: Array = tags._places(id).filter(func(r: Rect2) -> bool:
		var there := Rect2(r.position + origin, r.size)
		return tags._judge(id, r, tags.HOLD) == tags.FREE and tags._area().encloses(there) and not others.any(func(b: Rect2) -> bool: return b.intersects(there.grow(0.5))))
	ok(free.is_empty(), "%s: Schild %s liegt auf einer Kulisse, obwohl %d Stellen frei sind" % [where, id, free.size()])


## Wo jedes Schild gegenüber seinem Gebäude hängt.
func _sides() -> Dictionary:
	var out: Dictionary = {}
	for id: String in yard().tags.at:
		out[id] = yard().tags.at[id].position - yard().tags._house(id).position
	return out


## Was für alles Gezeichnete gilt.
func _tags_sound(where: String) -> void:
	var tags: Dictionary = yard().tags.at
	var people: Array = yard().tags._screen(main.game.map.people())
	var roles: Array = main.game.map.roles + main.game.map.alias.keys()
	ok(not tags.has(yard().at), where + ": kein kleines neben dem großen")
	same(yard().sign_at.has_area(), yard().tags.shown(yard().at), where + ": das große hängt genau dann, wenn sein Gebäude zu sehen ist")
	if yard().tags.shown(yard().at):
		ok(yard().tags._screen(main.game.map.shape_of(yard().at)).any(func(b: Rect2) -> bool: return b.intersects(yard().sign_at.grow(3))), where + ": das große sitzt an seinem Gebäude")
	for role: String in roles:
		var shape: Array = yard().tags._screen(main.game.map.shape_of(role))
		# Bei gehaltenem Info stehen die Vorräte im Weg, dann findet das große nicht immer eine ganz freie Stelle.
		if role != yard().at and not yard().info:
			ok(not shape.any(func(r: Rect2) -> bool: return r.intersects(yard().sign_at)), "%s: das große Schild lässt %s frei" % [where, role])
		for id: String in tags:
			if id != role:
				ok(not shape.any(func(r: Rect2) -> bool: return r.intersects(tags[id])), "%s: Schild %s lässt %s frei" % [where, id, role])
	for id: String in tags:
		var r: Rect2 = tags[id]
		var held: float = 0.0
		for b: Rect2 in yard().tags._screen(main.game.map.shape_of(id)):
			held += b.intersection(r).get_area()
		ok(held >= 90.0, "%s: Schild %s sitzt an seinem Gebäude (%d)" % [where, id, held])
		ok(not r.intersects(yard().sign_at), "%s: Schild %s liegt nicht unter dem großen" % [where, id])
		ok(not (yard()._solid + yard().zones.values()).any(func(b: Rect2) -> bool: return b.intersects(r)), "%s: Schild %s frei von Leisten und Knöpfen" % [where, id])
		ok(not people.any(func(b: Rect2) -> bool: return b.intersects(r)), "%s: Schild %s steht niemandem im Gesicht" % [where, id])
		for other: String in tags:
			ok(other == id or not r.intersects(tags[other]), "%s: Schilder %s und %s" % [where, id, other])


## Die Zahl am Kontor und der eine Hinweis darauf.
func _tag_news() -> void:
	# In der ersten Runde: Danach hätte die Regel-KI auf diesem Hof schon Aufträge angenommen.
	await _start(7, 0, 4)
	Settings.office_known = []
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	for good: String in farm["stock"]:
		farm["stock"][good] = 0
	main.game.refresh()
	await hand.leave()
	await hand.frames(3)
	# Ein Aushang für Roggen, wie das Kontor ihn selbst hängt. Noch hat niemand die Ware.
	var state: Dictionary = main.game.play.session.game.state
	(state["contracts"] as Array).append({"id": state["next_id"], "owner": -1, "taker": -1, "good": "rye", "qty": 5, "delivered": 0, "price": 120,
		"due": int(state["round"]) + 1, "color": "", "max_years": 0, "counts": true})
	state["next_id"] += 1
	for good: String in farm["stock"]:
		farm["stock"][good] = 500
	yard()._note = ["", 0]
	main.game.refresh()
	await hand.frames(5)
	var view: Dictionary = main.game.play.view(0)
	var ready: int = (view["office"]["notices"] as Array).filter(func(c: Dictionary) -> bool: return c["reason"] == "" and (not (c["cows"] as Array).is_empty() if c["good"] == "cattle" else int(view["me"]["stock"][c["good"]]) >= int(c["qty"]))).size()
	ok(ready > 0, "jetzt ist ein Aushang sofort bedienbar")
	same(yard().tags.count("office"), ready, "die Zahl am Kontor")
	same(yard()._note[0], Texts.say("UI_HINT_OFFICE"), "der Hinweis aufs Kontor")
	yard()._note = ["", 0]
	await hand.frames(5)
	same(yard()._note[0], "", "nur einmal")
	# Wer zuschaut, sieht keine Zahl.
	yard()._view = yard()._view.duplicate(true)
	yard()._view["farms"][0]["alive"] = false
	same(yard().tags.count("office"), 0, "gefallen: keine Zahl")
	# Wer schon dort war, bekommt keinen Hinweis.
	await _start(7, 0, 4)
	Settings.office_known = []
	await hand.go_to("office")
	await hand.frames(3)
	await hand.leave()
	farm = main.game.play.session.game.state["farms"][0]
	for good: String in farm["stock"]:
		farm["stock"][good] = 500
	yard()._note = ["", 0]
	main.game.refresh()
	await hand.frames(5)
	ok(yard()._note[0] != Texts.say("UI_HINT_OFFICE"), "schon dort gewesen: kein Hinweis")
	Settings.office_known = []
	await hand.leave()
