extends "res://tests/case.gd"
## Helfer am Zugende, Winterfutter und Laden: Fälle aus der Fehlersuche vom 29.12.2026.

const Family := preload("res://core/family.gd")
const Bailiff := preload("res://core/bailiff.gd")
const Fodder := preload("res://core/fodder.gd")
const Replay := preload("res://control/replay.gd")
const Report := preload("res://io/report.gd")


## Ein erwachsenes Kind zu Hause, das diese Lehre hinter sich hat.
func _grown(game: Game, farm: Dictionary, learned: String) -> void:
	farm["kids"].append({"id": game.state["next_id"], "name": "Kind", "female": false, "born": int(game.state["round"]) - 20,
		"gift": "smith", "learned": learned, "trade": "", "until": 0, "asked": -1})
	game.state["next_id"] += 1


## Verkauft der Kontorist zwei Waren auf einmal, stehen die Meldungen nach dem Laden in anderer Reihenfolge da.
func test_clerk_reports_the_same_after_loading() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	_grown(game, farm, "office")
	farm["stock"].merge({"rye": 400, "oats": 400, "hay": 0, "milk": 10}, true)
	for good: String in ["milk", "oats", "rye"]:
		farm["wish"][good] = 1
	var twin: Game = Game.from_json(game.data, game.to_json())["game"]
	same(twin.state_hash(), game.state_hash(), "gleich vor dem Zug")
	end_turns(game, 1)
	end_turns(twin, 1)
	same(twin.state["sales"].map(func(e: Dictionary) -> String: return e["args"]["good"]), game.state["sales"].map(func(e: Dictionary) -> String: return e["args"]["good"]), "Reihenfolge der Meldungen")
	same(Replay.hash_without_names(twin.state), Replay.hash_without_names(game.state), "Prüfwert nach dem Laden")


## Eine Partie nur aus Zügen: heiraten, ein Kind zum Kontoristen machen und ihn Roggen und Hafer verkaufen lassen. Die Regeln
## sind dafür verkürzt. Mit load wird vor diesem Zug gespeichert und geladen. Liefert den Mitschnitt, {} = kein Kontorist.
func _clerk_record(data: Dictionary, start: int, load: bool) -> Dictionary:
	var farms: Array = range(4).map(func(i: int) -> Dictionary: return {"name": "Hof %d" % i, "control": "human"})
	var session: Session = Session.start(data, {"seed": start, "farms": farms, "rounds": 12})["session"]
	while int(session.game.state["round"]) < 9:
		var game: Game = session.game
		var id: int = game.current_farm()
		var moves: Array = []
		if id == 0:
			var kids: Array = game.state["farms"][0]["kids"]
			if kids.any(func(k: Dictionary) -> bool: return k["learned"] == "office") and int(game.state["round"]) == 8:
				moves = [{"type": "buy_good", "good": "rye", "qty": 200}, {"type": "buy_good", "good": "oats", "qty": 200}, {"type": "set_wish", "good": "rye", "price": 1}, {"type": "set_wish", "good": "oats", "price": 1}]
				if load:
					for m: Dictionary in moves:
						session.controllers[0].submit(m.merged({"farm": 0}))
					session.step()
					moves = []
					session = Session.from_data(data, Canon.parse(JSON.stringify(session.to_data()))["value"])["session"]
			elif not kids.is_empty():
				moves = [{"type": "apprentice", "child": kids[0]["id"], "trade": "office", "bribe": false}]
			else:
				moves = game.state["farms"][0]["suitors"].slice(0, 1).map(func(s: Dictionary) -> Dictionary: return {"type": "propose", "suitor": s["id"], "present": false, "dance": false, "brag": false})
		for m: Dictionary in moves.map(func(x: Dictionary) -> Dictionary: return x.merged({"farm": 0})):
			if session.game.check(m) == "":
				session.controllers[id].submit(m)
		session.controllers[id].submit({"farm": id, "type": "end_turn"})
		session.step()
	var sold: Array = session.game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CHORE_SOLD")
	return Report.record_of(data, session) if sold.size() == 2 else {}


## Der Mitschnitt einer zwischendurch geladenen Partie lässt sich von Anfang an nachspielen.
func test_loaded_game_with_a_clerk_replays() -> void:
	var data: Dictionary = epoch()
	data["rules"]["family"].merge({"birth_percent": 100, "adult_rounds": 2, "apprentice_from": 1, "apprentice_rounds": 1, "apprentice_base": 95}, true)
	data["rules"]["start"]["money"] = 20000
	var found: int = 0
	for start: int in range(1, 40):
		var plain: Dictionary = _clerk_record(data, start, false)
		if plain.is_empty():
			continue
		found += 1
		same(Replay.run(data, plain)["reason"], "", "Start %d, ohne Laden" % start)
		var loaded: Dictionary = _clerk_record(data, start, true)
		same(loaded["moves"], plain["moves"], "dieselben Züge")
		same(Replay.run(data, loaded)["reason"], "", "Start %d, zwischendurch geladen" % start)
		if found == 3:
			break
	ok(found == 3, "drei Partien, in denen der Kontorist zwei Waren verkauft")


## Ein Hof (sonst im Herbst) mit Zimmerlehrling zu Hause und einer Scheune in diesem Zustand (1 abgenutzt, 2 beschädigt).
func _carpenter(game: Game, condition: int, season: int = Closing.AUTUMN) -> Dictionary:
	to_season(game, season)
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	_grown(game, farm, "carpenter")
	farm["days"] = 40
	farm["corvee"] = "pay"
	farm["buildings"]["barn"]["condition"] = condition
	return farm


## Erwischt und noch nicht alles bezahlt: Die Zimmerlehre darf das Geld für den Vogt nicht verbauen.
func test_carpenter_leaves_the_open_bill() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _carpenter(game, 2)
	var rent: int = Bailiff.rent(game.data, farm)
	# Gezahlt ist genau der Grundzins, die Strafe steht noch offen.
	farm.merge({"bailiff": "bad_year", "caught": true, "bill_rent": rent, "bill_paid": rent}, true)
	var open: int = int(Bailiff.bill(game.data, farm, "bad_year", true)["total"]) - rent
	ok(open > 0, "Strafe offen")
	farm["money"] = open
	end_turns(game, 1)
	ok(int(farm["money"]) >= open, "für den Vogt lagen %d Pf bereit, nach dem Flicken noch %d" % [open, farm["money"]])


## Hat der Vogt noch keine Antwort oder ist gar nicht Herbst, bleibt genau der Grundzins liegen.
func test_carpenter_leaves_exactly_the_rent() -> void:
	var price: int = epoch()["condition_list"][2]["price"]
	for season: int in 4:
		for spare: int in [price - 1, price]:
			var game: Game = new_game()
			var farm: Dictionary = _carpenter(game, 2, season)
			var rent: int = Bailiff.rent(game.data, farm)
			same(farm["bailiff"], "", "noch keine Antwort")
			farm["money"] = rent + spare
			end_turns(game, 1)
			var mended: bool = spare == price
			same([farm["buildings"]["barn"]["condition"], farm["money"]], [0 if mended else 2, rent if mended else rent + spare], "Jahreszeit %d, %d Pf über dem Grundzins" % [season, spare])


## Der Vogt hat alles, was er bekommt: Dann darf geflickt werden.
func test_carpenter_works_when_the_bill_is_paid() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _carpenter(game, 2)
	farm.merge({"bailiff": "hide_cow", "caught": false, "bill_rent": Bailiff.rent(game.data, farm)}, true)
	farm["bill_paid"] = Bailiff.bill(game.data, farm, "hide_cow", false)["total"]
	farm["money"] = 200
	end_turns(game, 1)
	same(farm["buildings"]["barn"]["condition"], 0, "nichts mehr offen, 200 Pf da, geflickt")


## Abgenutzt flicken kostet nur einen Tag und kein Geld. Das geht auch, wenn der Grundzins noch nicht beisammen ist.
func test_carpenter_does_what_costs_nothing() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _carpenter(game, 1)
	same(game.data["condition_list"][1]["price"], 0, "Flicken ist umsonst")
	farm["money"] = 200
	end_turns(game, 1)
	same(farm["buildings"]["barn"]["condition"], 0, "umsonst geflickt")


## Reicht der Roggen nicht, essen die Leute Hafer. Den darf der Kontorist nicht verkaufen.
func test_clerk_keeps_oats_for_the_kitchen() -> void:
	var game: Game = new_game()
	to_season(game, Closing.WINTER)
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	var me: int = game.current_farm()
	_grown(game, farm, "office")
	farm["stock"].merge({"rye": 0, "oats": 200}, true)
	farm["money"] = 1000
	farm["wish"]["oats"] = 1
	var keep: Dictionary = game.view(me)["me"]["reserve"]["oats"]
	ok(int(keep["food"]) > 0, "die Sicht hält Hafer fürs Essen zurück")
	end_turns(game, 1)
	ok(int(farm["stock"]["oats"]) >= int(keep["food"]) + int(keep["seed"]), "Hafer übrig %d, gebraucht werden %s" % [farm["stock"]["oats"], keep])


## Ohne ein einziges Tier im Stall kann kein Futter gefehlt haben.
func test_no_short_feed_without_cows() -> void:
	var game: Game = new_game()
	to_season(game, Closing.WINTER)
	var me: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][me]
	farm["cows"] = []
	farm["stock"].merge({"rye": 200, "oats": 200, "hay": 200}, true)
	accept(game, {"farm": me, "type": "feed", "rye": 0, "oats": 50})
	end_turns(game, 4)
	ok(not game.state["report"].any(func(e: Dictionary) -> bool: return e["to"] == me and e["key"] == "CLOSE_FED_SHORT"), "Meldung „Das Futter hat nicht gereicht“ ohne Vieh")


## Der Heusparer spart am Futter, er macht keins: Aus leerem Lager wird keine Kuh satt.
func test_hay_saver_feeds_nobody_from_nothing() -> void:
	var game: Game = new_game()
	to_season(game, Closing.WINTER)
	var me: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][me]
	farm["traits"] = [{"id": "hay_saver", "level": 2}]
	var first: Dictionary = farm["cows"][0].merged({"age": 20, "health": 90, "quirks": []}, true)
	farm["cows"] = []
	for i: int in 6:
		farm["cows"].append(first.duplicate(true).merged({"id": int(game.state["next_id"]) + i}, true))
	game.state["next_id"] += 6
	farm["stock"].merge({"rye": 200, "oats": 0, "hay": 0}, true)
	end_turns(game, 4)
	same(game.state["report"].filter(func(e: Dictionary) -> bool: return e["to"] == me and e["key"] == "CLOSE_HUNGRY").size(), 6, "hungrige Kühe bei null Bund Heu")


## Kaputte Stände, die beim Laden durchgehen und danach in Sicht oder Abschluss einen Skriptfehler auslösen.
func test_more_broken_states_are_refused() -> void:
	var game: Game = new_game()
	for row: Array in [["Antwort beim Vogt, die es nicht gibt", func(s: Dictionary) -> void: s["farms"][0]["bailiff"] = "gibtsnicht"],
			["Text im Gedächtnis eines Hofs", func(s: Dictionary) -> void: s["farms"][0]["memory"][1] = "x"],
			["Text im Gedächtnis eines Händlers", func(s: Dictionary) -> void: s["traders"][0]["memory"][1] = "x"],
			["unbekannte Kuh ohne Angaben vom Kauf", func(s: Dictionary) -> void: s["farms"][0]["cows"][0]["revealed"] = false],
			["Angebot ohne Liste der Macken", func(s: Dictionary) -> void: s["offers"][0]["told"] = "x"],
			["Angebot ohne Spannen", func(s: Dictionary) -> void: s["offers"][0]["spans"] = "x"],
			["Angebot mit falschem Kenntnisstand", func(s: Dictionary) -> void: s["offers"][0]["seen"][0] = "x"]]:
		var state: Dictionary = game.state.duplicate(true)
		row[1].call(state)
		same(Game.from_json(game.data, Canon.to_text(state))["reason"], "save_broken", row[0])


## Echte alte Stände kommen durch dieselbe Prüfung und lassen sich zu Ende spielen.
func test_old_saves_still_load() -> void:
	for name: String in ["nr4_herbst", "nr4_winter", "nr5_fruehling", "fruehling_ohne_saat"]:
		var saved: Dictionary = Canon.parse(FileAccess.get_file_as_string("res://tests/faelle/%s.json" % name))["value"]
		for key: String in ["match", "session", "state"]:
			saved = saved.get(key, saved)
		var got: Dictionary = Game.from_json(epoch(), Canon.to_text(saved))
		same(got["reason"], "", name)
		if not got["ok"]:
			continue
		var game: Game = got["game"]
		for farm: Dictionary in game.state["farms"]:
			farm["control"] = "rule"
		var session: Session = Session.for_game(game)
		while session.step():
			pass
		ok(game.is_over() and session.rejections.is_empty(), "%s: zu Ende gespielt, abgelehnt %s" % [name, session.rejections])
		same(Game.from_json(epoch(), game.to_json())["reason"], "", name + " am Ende")
