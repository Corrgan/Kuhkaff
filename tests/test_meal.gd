extends "res://tests/case.gd"
## Was den Leuten zum Essen fehlt: Die Anzeige vor dem Feierabend sagt dasselbe wie danach der Abschluss.

const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")
const Pen := preload("res://ui/pen.gd")
const RuleAi := preload("res://control/rule_ai.gd")


## Der Abschluss dieses Hofs, als käme er zuerst dran: [zugekaufte Scheffel, Preis].
func _bought(game: Game, who: int) -> Array:
	var copy: Game = copy_of(game)
	copy.state["order"].erase(who)
	copy.state["order"].push_front(who)
	Closing.close_round(copy.data, copy.state)
	for e: Dictionary in copy.state["report"]:
		if int(e["to"]) == who and e["key"] == "CLOSE_FOOD_BOUGHT":
			return [int(e["args"]["n"]), int(e["args"]["money"])]
	return [0, 0]


func test_says_what_the_closing_buys() -> void:
	var seen: Dictionary = {}
	for start: int in [2, 11, 88]:
		var session: Session = Session.for_game(new_game(start, 4))
		var game: Game = session.game
		for i: int in 4:
			session.controllers[i] = RuleAi.new(game.data, game.data["characters"]["geizhals"])
		for round_: int in 14:
			while int(game.state["round"]) < round_:
				session.step()
			for i: int in 3:
				session.step()
			var who: int = game.current_farm()
			for stock: Array in [[], [0, 0], [3, 0], [0, 4], [2, 2], [25, 0]]:
				var copy: Game = copy_of(game)
				var farm: Dictionary = copy.state["farms"][who]
				if not stock.is_empty():
					farm["stock"].merge({"rye": stock[0], "oats": stock[1]}, true)
				# Auch ein großer Haushalt mit schlechtem Speicher, wo der Schwund mitzählt.
				if stock == [25, 0]:
					farm["people"] = 9
					farm["buildings"]["granary"]["condition"] = 3
				var what: String = "Startwert %d, Runde %d, Lager %s" % [start, round_, stock]
				var said: Dictionary = Words.meal(copy.data, copy.view(who), false)
				var real: Array = _bought(copy, who)
				same(int(said.get("money", 0)), real[1], what + ": Preis")
				if said.is_empty():
					continue
				seen[round_ % 4] = true
				seen["mehr"] = seen.get("mehr", false) or int(said["n"]) > int(real[0])
				ok(int(said["n"]) >= int(real[0]), what + ": mindestens, was fehlt")
				farm["stock"][said["good"]] += int(said["n"]) - 1
				ok(_bought(copy, who)[0] > 0, what + ": einer weniger reicht nicht")
				farm["stock"][said["good"]] += 1
				same(_bought(copy, who), [0, 0], what + ": mit dem Kauf reicht es")
	same([seen.has(0), seen.has(1), seen.has(2), seen.has(3), seen["mehr"]], [true, true, true, true, true], "jede Jahreszeit, und der Schwund zählt mit")


## Was heute noch gesät und geerntet wird, zählt in der Liste schon mit, in der Warnung nicht.
func test_list_thinks_ahead() -> void:
	var game: Game = new_game(7, 4)
	var who: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][who]
	var v: Dictionary = game.view(who)
	var seed_: int = (v["me"]["sow_now"] as Array).size() * int(v["me"]["seed"]["oats"])
	ok(seed_ > 0, "im Frühling ist Hafer dran")
	farm["stock"].merge({"rye": 0, "oats": seed_}, true)
	v = game.view(who)
	same([Words.meal(game.data, v, true).get("good", ""), Words.meal(game.data, v, true).get("n", 0), Words.meal(game.data, v, false)], ["rye", v["me"]["food_need"], {}], "die Saat ist kein Essen, gekauft wird die andere Sorte")
	farm["days"] = 0
	same(Words.meal(game.data, game.view(who), true), {}, "ohne Arbeitstage bleibt die Saat liegen")
	# Ein Saatrest unter einem Feld: Mit dem Saatkauf wird er Saat, ohne Geld dafür wird er gegessen.
	farm["days"] = 20
	farm["stock"].merge({"rye": 0, "oats": int(v["me"]["seed"]["oats"]) - 1}, true)
	farm["money"] = 2000
	same(Words.meal(game.data, game.view(who), true).get("n", 0), v["me"]["food_need"], "der Rest ist Saat, sobald er sich ergänzen lässt")
	same(Words.meal(game.data, game.view(who), false), {}, "wer nicht sät, isst ihn")
	farm["money"] = 0
	same(Words.meal(game.data, game.view(who), true), {}, "ohne Geld für die Saat auch")
	to_season(game, Closing.SUMMER)
	who = game.current_farm()
	farm = game.state["farms"][who]
	farm["stock"].merge({"rye": 0, "oats": 0}, true)
	farm["days"] = 20
	for f: Dictionary in farm["fields"]:
		f.merge({"crop": "oats", "harvested": false}, true)
	same(Words.meal(game.data, game.view(who), true), {}, "die Ernte steht als eigener Punkt da")
	ok(not Words.meal(game.data, game.view(who), false).is_empty(), "bleibt sie stehen, fehlt das Essen")
	farm["days"] = 0
	ok(not Words.meal(game.data, game.view(who), true).is_empty(), "ohne Arbeitstage auch")
	farm["fields"][0]["harvested"] = true
	same(Words.meal(game.data, game.view(who), false), {}, "ein geerntetes Feld macht satt")


## Die längsten Zeilen in „Das steht an“ passen ins schmalste Bild (640 breit), der Satz in der Mengenwahl in zwei Zeilen.
func test_longest_texts_fit() -> void:
	for line: String in [Texts.say("UI_OPEN_FOOD", {"n": 999, "money_text": Texts.money(99999, "SHORT")}), Texts.say("UI_WORK_MORE", {"n": 99}),
			Texts.say("UI_OPEN_FEED", {"what": Words.amounts([["hay", 1500], ["oats", 500], ["rye", 500]])}), Texts.say("UI_OPEN_FODDER", {"what": Words.amounts([["oats", 500], ["rye", 500]])})]:
		ok(Pen.width(line) + 24 <= 640 - 4, "„%s“ ist %d breit" % [line, Pen.width(line)])
	ok(Pen.wrap(Texts.say("UI_GRAIN_SHORT", {"n": 999, "lack": 999}), 180).size() <= 2, "Mengenwahl")
