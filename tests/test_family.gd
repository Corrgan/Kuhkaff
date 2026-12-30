extends "res://tests/case.gd"
## Familie (Regel 15), Satz für Satz.

const Reserve := preload("res://core/reserve.gd")
const Fodder := preload("res://core/fodder.gd")
const Family := preload("res://core/family.gd")


func _game(start: int = 1, data: Dictionary = epoch()) -> Game:
	var game: Game = new_game(start, 4, "human", data)
	_fill(game)
	return game


func _fill(game: Game) -> void:
	for farm: Dictionary in game.state["farms"]:
		if farm["alive"]:
			farm["money"] = 100000
			farm["stock"]["rye"] = 500


func _me(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _move(game: Game, type: String, args: Dictionary = {}) -> Dictionary:
	var move: Dictionary = {"farm": game.current_farm(), "type": type}
	move.merge(args)
	return move


func _ask(game: Game, suitor: Dictionary, present: bool = false, dance: bool = false, brag: bool = false) -> Dictionary:
	return _move(game, "propose", {"suitor": suitor["id"], "present": present, "dance": dance, "brag": brag})


func _marry(farm: Dictionary, kind: String = "diligent") -> void:
	farm["partner"] = {"name": "Talke", "female": true, "kind": kind, "look": 0}
	farm["retired"] = true
	farm["suitors"] = []


func _child(game: Game, farm: Dictionary, age_rounds: int, extra: Dictionary = {}) -> Dictionary:
	var kid: Dictionary = {"id": game.state["next_id"], "name": "Kind %d" % game.state["next_id"], "female": false, "born": int(game.state["round"]) - age_rounds,
		"gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1}
	game.state["next_id"] += 1
	kid.merge(extra, true)
	farm["kids"].append(kid)
	return kid


func test_start_is_single_with_mudder() -> void:
	var game: Game = _game()
	for farm: Dictionary in game.state["farms"]:
		same(farm["partner"], {}, "ledig")
		same(farm["kids"], [], "kinderlos")
		same([farm["people"], farm["retired"]], [2, false], "du und Mudder")
		same(farm["days"], 20, "Arbeitstage wie bisher")


func test_three_suitors_mixed_and_new_each_season() -> void:
	var game: Game = _game()
	var sorted: int = 0
	var seen: int = 0
	var last: Array = []
	for i: int in 24:
		var farm: Dictionary = game.state["farms"][0]
		same(farm["suitors"].size(), 3, "drei Anzeigen")
		var tiers: Array = farm["suitors"].map(func(s: Dictionary) -> int: return int(game.data["suitors"][s["kind"]]["tier"]))
		var order: Array = tiers.duplicate()
		order.sort()
		sorted += 1 if tiers == order else 0
		var names: Array = farm["suitors"].map(func(s: Dictionary) -> String: return s["name"])
		same(farm["suitors"].map(func(s: Dictionary) -> bool: return (game.data["names"]["cows"] as Array).has(s["name"])), [false, false, false], "Menschennamen sind keine Kuhnamen")
		ok(farm["suitors"].map(func(s: Dictionary) -> int: return s["id"]) != last, "neue Anzeigen je Jahreszeit")
		last = farm["suitors"].map(func(s: Dictionary) -> int: return s["id"])
		seen += names.size()
		end_turns(game, 4)
		_fill(game)
	ok(sorted < 16 and seen == 72, "nicht nach Mitgift sortiert: %d von 24 aufsteigend" % sorted)


func test_chances() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	var want: Dictionary = {"diligent": 65, "money": 45, "calf": 45, "cow": 30, "acre": 15}
	for kind: String in want:
		var s: Dictionary = {"kind": kind}
		farm["reputation"] = 50
		same(Family.courting_chance(game.data, farm, s, false, false, false)["percent"], want[kind], "Grundchance " + kind)
	var s: Dictionary = {"kind": "money"}
	for pair: Array in [[59, 45], [60, 48], [75, 51], [41, 45], [40, 42], [21, 39]]:
		farm["reputation"] = pair[0]
		same(Family.courting_chance(game.data, farm, s, false, false, false)["percent"], pair[1], "Ansehen %d" % pair[0])
	farm["reputation"] = 50
	farm["buildings"]["house"]["level"] = 3
	same(Family.courting_chance(game.data, farm, s, false, false, false)["percent"], 55, "Haupthaus +5 je Stufe")
	farm["buildings"]["house"]["level"] = 1
	same(Family.courting_chance(game.data, farm, s, true, false, false)["percent"], 55, "Geschenk +10")
	same(Family.courting_chance(game.data, farm, s, false, true, false)["percent"], 55, "Tanzen +10")
	same(Family.courting_chance(game.data, farm, s, false, false, true)["percent"], 65, "Schönreden +20")
	farm["traits"] = [{"id": "charmer", "level": 2}]
	same(Family.courting_chance(game.data, farm, s, false, false, false)["percent"], 55, "Charmeur +5 je Punkt")
	farm["traits"] = []
	farm["reputation"] = 100
	same(Family.courting_chance(game.data, farm, {"kind": "diligent"}, true, true, true)["percent"], 95, "höchstens 95")
	farm["reputation"] = 0
	same(Family.courting_chance(game.data, farm, {"kind": "acre"}, false, false, false)["percent"], 5, "mindestens 5")
	var view: Dictionary = game.view(game.current_farm())["me"]["family"]
	same(view["suitors"][0]["choices"].size(), 8, "jede Zusammenstellung mit ihrer Chance")
	ok(view["suitors"][0]["choices"].all(func(c: Dictionary) -> bool: return not c["parts"].is_empty()), "aufgeschlüsselt")


func test_present_dance_and_one_try() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	game.data["rules"]["family"]["chance_min"] = 0
	game.data["rules"]["family"]["chance_max"] = 0
	var before: int = farm["money"]
	var rep: int = farm["reputation"]
	var s: Dictionary = farm["suitors"][0]
	refuse(game, _move(game, "propose", {"suitor": -5, "present": false, "dance": false, "brag": false}), "no_such_suitor")
	accept(game, _ask(game, s, true, true))
	same([before - int(farm["money"]), farm["days"], rep - int(farm["reputation"])], [48, 18, 1], "Geschenk 4 Gr, Tanzen 2 Tage, Korb 1 Ansehen")
	same(farm["partner"], {}, "Korb")
	refuse(game, _ask(game, s), "already_asked")
	end_turns(game, 1)
	_me(game)["money"] = 10
	_me(game)["days"] = 1
	refuse(game, _ask(game, _me(game)["suitors"][0], true), "no_money")
	refuse(game, _ask(game, _me(game)["suitors"][0], false, true), "no_days")


func test_bragging_is_found_in_three_of_ten() -> void:
	var found: int = 0
	for start: int in 100:
		var game: Game = _game(start + 1)
		var farm: Dictionary = _me(game)
		var events: Array = accept(game, _ask(game, farm["suitors"][0], false, false, true))
		if events.any(func(e: Dictionary) -> bool: return e["key"] == "BRAG_FOUND"):
			found += 1
			ok(int(farm["reputation"]) <= 44, "Ansehen -6")
	ok(found > 18 and found < 44, "3 von 10: %d von 100" % found)


func test_wedding_brings_the_dowry() -> void:
	for kind: String in ["diligent", "money", "calf", "cow", "acre"]:
		var data: Dictionary = epoch()
		data["rules"]["family"]["chance_min"] = 100
		data["rules"]["family"]["chance_max"] = 100
		var game: Game = _game(2, data)
		var farm: Dictionary = _me(game)
		farm["suitors"][0]["kind"] = kind
		var before: Array = [int(farm["money"]), farm["cows"].size(), farm["fields"].size()]
		var days: int = farm["days"]
		accept(game, _ask(game, farm["suitors"][0]))
		var d: Dictionary = data["suitors"][kind]
		same([int(farm["money"]) - before[0], farm["cows"].size() - before[1], farm["fields"].size() - before[2]], [d["money"], int(d["cows"]) + int(d["calves"]), d["fields"]], "Mitgift " + kind)
		same(int(farm["days"]) - days, d["days"], "Fleißige bringen 2 Tage " + kind)
		same([farm["people"], farm["retired"]], [2, true], "Partner übernimmt Mudders Arbeit")
		refuse(game, _move(game, "propose", {"suitor": 1, "present": false, "dance": false, "brag": false}), "already_married")
		if kind == "calf":
			ok(not Cows.is_adult(data, farm["cows"][-1]), "ein Kalb")
		end_turns(game, 4)
		same(game.state["farms"][0]["days"], 20 + int(d["days"]), "Tage in der nächsten Runde")


func test_children_in_spring_up_to_four() -> void:
	var data: Dictionary = epoch()
	data["rules"]["family"]["birth_percent"] = 100
	data["rules"]["family"]["cough_percent"] = 0
	data["rules"]["family"]["cough_old_percent"] = 0
	var game: Game = _game(3, data)
	_marry(game.state["farms"][0])
	for i: int in 28:
		_fill(game)
		var before: int = game.state["farms"][0]["kids"].size()
		end_turns(game, 4)
		var born: int = game.state["farms"][0]["kids"].size() - before
		same(born, 1 if Closing.season(game.state) == Closing.SPRING and before < 4 else 0, "Kind nur im Frühling, Runde %d" % int(game.state["round"]))
	same(game.state["farms"][0]["kids"].size(), 4, "höchstens vier")
	same(game.state["farms"][1]["kids"].size(), 0, "ledig bleibt kinderlos")


func test_children_eat_half_and_grown_ones_help() -> void:
	var game: Game = _game()
	var farm: Dictionary = game.state["farms"][0]
	same(Family.food_need(game.data, game.state, farm), 6, "zwei Erwachsene")
	var kid: Dictionary = _child(game, farm, 3)
	_child(game, farm, 3)
	same(Family.food_need(game.data, game.state, farm), 9, "Kinder essen halb so viel")
	same(Closing.days_of(game.data, game.state, farm), 20, "kleine Kinder arbeiten nicht")
	kid["born"] = int(game.state["round"]) - 16
	same(Closing.days_of(game.data, game.state, farm), 30, "nach 16 Runden eigene Tage")
	same(Family.food_need(game.data, game.state, farm), 10, "Erwachsene volle Portion (9 + 1,5 abgerundet)")
	same(Family.helpers(game.data, game.state, farm), ["home"], "zu Hause gelernt")


func test_apprenticeship() -> void:
	var data: Dictionary = epoch()
	var game: Game = _game(4, data)
	var farm: Dictionary = _me(game)
	var small: Dictionary = _child(game, farm, 7)
	var kid: Dictionary = _child(game, farm, 8)
	var other: Dictionary = _child(game, farm, 20)
	var args: Callable = func(k: Dictionary, trade: String, bribe: bool) -> Dictionary: return _move(game, "apprentice", {"child": k["id"], "trade": trade, "bribe": bribe})
	refuse(game, args.call(small, "smith", false), "too_young")
	refuse(game, args.call({"id": 999999}, "smith", false), "no_such_child")
	refuse(game, args.call(kid, "baker", false), "no_such_trade")
	same(Family.apprentice_chance(data, farm, kid, "office", false)["percent"], 50, "Grundchance")
	same(Family.apprentice_chance(data, farm, kid, "smith", false)["percent"], 65, "Begabung +15")
	same(Family.apprentice_chance(data, farm, kid, "smith", true)["percent"], 90, "Bestechung +25")
	farm["reputation"] = 30
	same(Family.apprentice_chance(data, farm, kid, "office", false)["percent"], 44, "Ansehen wie im Krug")
	farm["money"] = 71
	refuse(game, args.call(kid, "smith", false), "no_money")
	farm["money"] = 167
	refuse(game, args.call(kid, "smith", true), "no_money")
	farm["money"] = 1000
	data["rules"]["family"]["chance_min"] = 100
	data["rules"]["family"]["chance_max"] = 100
	accept(game, args.call(kid, "smith", false))
	same([farm["money"], kid["trade"]], [928, "smith"], "6 Groschen Lehrgeld")
	refuse(game, args.call(other, "smith", false), "master_busy")
	refuse(game, args.call(kid, "office", false), "is_apprentice")
	var days: int = farm["days"]
	accept(game, args.call(other, "office", false))
	same(days - int(farm["days"]), 10, "Erwachsene fehlen in der Lehre sofort")
	for i: int in 8:
		_fill(game)
		same(game.state["farms"][0]["kids"][1]["learned"], "", "acht Runden, Runde %d" % i)
		end_turns(game, 4)
	same([game.state["farms"][0]["kids"][1]["learned"], game.state["farms"][0]["kids"][1]["trade"]], ["smith", ""], "ausgelernt")
	refuse(game, args.call(game.state["farms"][0]["kids"][1], "office", false), "already_learned") if game.current_farm() == 0 else ok(true, "")


func test_refusal_and_bribery() -> void:
	var found: int = 0
	for start: int in 100:
		var game: Game = _game(start + 1)
		var farm: Dictionary = _me(game)
		var kid: Dictionary = _child(game, farm, 10)
		var before: int = farm["money"]
		var events: Array = accept(game, _move(game, "apprentice", {"child": kid["id"], "trade": "smith", "bribe": true}))
		match events[0]["key"]:
			"BRIBE_FOUND":
				found += 1
				same([before - int(farm["money"]), farm["reputation"], kid["trade"]], [96, 42, ""], "Geld weg, Ansehen -8")
				kid["asked"] = -1
				refuse(game, _move(game, "apprentice", {"child": kid["id"], "trade": "smith", "bribe": false}), "master_closed")
				same(farm["closed"]["smith"], int(game.state["round"]) + 4, "ein Jahr zu")
			"APPRENTICE_YES":
				same(before - int(farm["money"]), 168, "Umschlag und Lehrgeld")
			_:
				same(before - int(farm["money"]), 96, "nur der Umschlag")
				refuse(game, _move(game, "apprentice", {"child": kid["id"], "trade": "office", "bribe": false}), "already_asked")
	ok(found > 18 and found < 44, "3 von 10: %d von 100" % found)


func test_helpers_do_their_work() -> void:
	var game: Game = _game()
	to_season(game, Closing.SUMMER)
	_fill(game)
	var farm: Dictionary = _me(game)
	var me: int = game.current_farm()
	for trade: String in ["", "smith", "carpenter", "office", "official"]:
		_child(game, farm, 20, {"learned": trade})
	farm["days"] = 80
	farm["buildings"]["barn"]["condition"] = 1
	farm["wish"]["hay"] = 1
	farm["stock"]["hay"] = 200
	farm["fields"][0].merge({"crop": "rye", "harvested": false}, true)
	end_turns(game, 1)
	ok(farm["cows"].all(func(c: Dictionary) -> bool: return c["cared"] or not Cows.is_adult(game.data, c)), "Vieh versorgt")
	ok(farm["fields"][0]["harvested"], "Schmiedlehre erntet")
	same(farm["buildings"]["barn"]["condition"], 0, "Zimmerlehre flickt")
	same(farm["stock"]["hay"], Fodder.store((farm["cows"] as Array).size() * 48, 40, Closing.SUMMER), "Kontorlehre verkauft über dem Wunschpreis, das Winterfutter bleibt")
	same(farm["corvee"], "work", "Amtslehre erledigt den Frondienst")
	ok(game.state["sales"].any(func(e: Dictionary) -> bool: return e["to"] == me and e["key"] == "CHORE_CARED"), "steht im Bericht")


func test_helper_sows_by_plan() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	_child(game, farm, 20, {"learned": "smith"})
	farm["stock"]["oats"] = 100
	for field: Dictionary in farm["fields"]:
		field["crop"] = ""
	accept(game, _move(game, "plan_field", {"field": 0, "crop": "oats"}))
	accept(game, _move(game, "plan_field", {"field": 1, "crop": "rest"}))
	refuse(game, _move(game, "plan_field", {"field": 1, "crop": "weizen"}), "no_such_crop")
	farm["days"] = 80
	end_turns(game, 1)
	same([farm["fields"][0]["crop"], farm["fields"][1]["crop"]], ["oats", ""], "nach Plan")
	var sown: Array = range(farm["fields"].size()).filter(func(i: int) -> bool: return farm["fields"][i]["crop"] == "oats")
	same(sown, [0, 2, 3], "im ersten Jahr von selbst Feld 3 und 4 Hafer, dazu das geplante Feld 1")


func test_illness_comes_before_death() -> void:
	var data: Dictionary = epoch()
	data["rules"]["family"]["cough_percent"] = 100
	data["rules"]["family"]["cough_old_percent"] = 100
	data["rules"]["family"]["bed_percent"] = 100
	data["rules"]["family"]["death_percent"] = 100
	var game: Game = _game(5, data)
	var farm: Dictionary = game.state["farms"][0]
	_child(game, farm, 20)
	var best: int = farm["cows"][1]["id"]
	farm["cows"][1]["milk"] = 500
	end_turns(game, 4)
	same([farm["head"]["health"], farm["heir_due"]], [1, false], "erst Husten")
	_fill(game)
	end_turns(game, 4)
	same([farm["head"]["health"], farm["heir_due"]], [2, false], "dann Bett")
	same(farm["days"], 20 + 10 - 10, "im Bett arbeitet man nicht")
	_fill(game)
	end_turns(game, 4)
	same(farm["heir_due"], true, "dann der Tod")
	ok(not farm["cows"].any(func(c: Dictionary) -> bool: return c["id"] == best), "der Lehnsherr nimmt die beste Kuh")


func test_heir() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	_marry(farm)
	var heir: Dictionary = _child(game, farm, 20, {"learned": "official"})
	_child(game, farm, 4)
	var hof: Array = [{"id": "hb_walls", "level": 2}]
	farm.merge({"xp": 500, "traits": [{"id": "good_nursery", "level": 2}], "heir_due": true, "favor": 40, "hof_xp": 800, "hof": hof.duplicate(true), "mastered": true}, true)
	refuse(game, _move(game, "end_turn"), "heir_first")
	refuse(game, _move(game, "care", {"cow": farm["cows"][0]["id"]}), "heir_first")
	refuse(game, _move(game, "choose_heir", {"child": 1234567}), "no_such_child")
	same(game.legal_moves(game.current_farm()).map(func(m: Dictionary) -> String: return m["type"]), ["choose_heir", "choose_heir"], "nur die Wahl")
	accept(game, _move(game, "choose_heir", {"child": heir["id"]}))
	same([farm["head"]["name"], farm["partner"], farm["elder"], farm["kids"].size()], [heir["name"], {}, "Talke", 1], "Erbe führt, Elternteil hilft")
	same([farm["xp"], farm["traits"], farm["bonus_points"], farm["lead"], farm["favor"]], [416, [], 2, "official", 45], "frischer Baum, 5 von 6 Jahren XP, Gute Kinderstube, Amt")
	same([farm["hof_xp"], farm["hof"], farm["mastered"]], [800, hof, true], "was der Hof kann, bleibt")
	same(farm["days"], 20, "Arbeitstage neu gezählt")
	same(farm["suitors"].size(), 3, "der Erbe ist ledig")
	refuse(game, _move(game, "choose_heir", {"child": heir["id"]}), "no_heir_due")


## Je älter das Kind, desto mehr XP bringt es mit; mit heir_even_years Jahren hat es gleichgezogen. Alter in Runden, 4 sind ein Jahr.
func test_heir_brings_xp_by_age() -> void:
	var want: Dictionary = {
		0: {0: 0, 8: 0, 16: 0, 24: 0, 32: 0},
		4: {0: 0, 1: 12, 8: 102, 15: 191, 16: 204, 24: 204, 32: 204},
		6: {0: 0, 1: 8, 8: 68, 16: 136, 23: 195, 24: 204, 32: 204}}
	for years: int in want:
		for age: int in want[years]:
			# Mal ohne Lehre, mal ausgelernt, mal mittendrin: An der XP ändert das nichts, nur am Gelernten.
			for study: Array in [[{}, "home"], [{"learned": "office"}, "office"], [{"trade": "smith", "until": 99}, ""]]:
				var data: Dictionary = epoch()
				data["rules"]["family"]["heir_even_years"] = years
				var game: Game = _game(1, data)
				var farm: Dictionary = _me(game)
				farm.merge({"xp": 204, "xp_rest": 5, "hof_xp": 300, "traits": [{"id": "good_nursery", "level": 2}], "heir_due": true}, true)
				var heir: Dictionary = _child(game, farm, age, study[0])
				var days: int = 20 + (3 if study[1] == "home" else 0)
				accept(game, _move(game, "choose_heir", {"child": heir["id"]}))
				var what: String = "%d Runden alt bei %d Jahren, %s" % [age, years, study[0]]
				same([farm["xp"], farm["xp_rest"], farm["traits"], farm["bonus_points"], farm["lead"]], [want[years][age], 0, [], 2, study[1]], what)
				same([farm["hof_xp"], farm["days"]], [300, days], "Hof und Arbeitstage: " + what)
				var talents: Dictionary = game.view(game.current_farm())["me"]["talents"]
				same(talents["points"], int(talents["level"]) + 2, "alle Punkte sind neu zu verteilen: " + what)
				var got: Dictionary = Game.from_json(data, game.to_json())
				ok(got["ok"], "lädt nicht: %s, %s" % [got["reason"], what])


## Ausgeliefert sind 6 Jahre: Mit 3 bringt ein Kind die Hälfte mit, mit 6 alles. Was bei 0 gilt, prüft test_heir_brings_xp_by_age.
func test_heir_evens_out_at_six_by_default() -> void:
	same(epoch()["rules"]["family"]["heir_even_years"], 6, "6 Jahre")
	for want: Array in [[0, 0], [12, 100], [24, 200], [60, 200]]:
		var game: Game = _game()
		var farm: Dictionary = _me(game)
		farm.merge({"xp": 200, "heir_due": true}, true)
		var heir: Dictionary = _child(game, farm, want[0])
		accept(game, _move(game, "choose_heir", {"child": heir["id"]}))
		same(farm["xp"], want[1], "%d Runden alt" % want[0])


## Ein Stand der Fassung 16 von vor heir_even_years bleibt, wie er ist, nur der Prüfwert der Spieldaten ist neu. Im Fallbeispiel steht
## Hof 0 (Sturkopf) vor der Erbenwahl, das Kind ist eine Runde alt: Die Regel gilt schon für diese Wahl.
func test_save_before_heir_even_years() -> void:
	var file: Dictionary = Canon.parse(FileAccess.get_file_as_string("res://tests/faelle/fassung16_erbfall.json"))["value"]
	same([file["state"]["format"], file["state"]["data_hash"]], [16, Game.HASH_BEFORE_HEIR], "Fassung und Spieldaten")
	var got: Dictionary = Session.from_data(epoch(), file)
	same(got["reason"], "", "lädt")
	if not got["ok"]:
		return
	var game: Game = got["session"].game
	var after: Dictionary = game.state.duplicate(true)
	same([after["format"], after["data_hash"]], [Game.FORMAT, Game.HASH_NOW], "angehoben")
	after["data_hash"] = Game.HASH_BEFORE_HEIR
	same(Canon.hash_of(after), Canon.hash_of(file["state"]), "sonst unverändert")
	same(Game.from_json(epoch(), game.to_json())["reason"], "", "lässt sich wieder speichern und laden")
	var heir: Game = copy_of(game)
	heir.state["turn"] = (heir.state["order"] as Array).find(0)
	var farm: Dictionary = heir.state["farms"][0]
	same([farm["xp"], farm["nature"], farm["heir_due"]], [66, "mule", true], "vor der Wahl")
	accept(heir, {"farm": 0, "type": "choose_heir", "child": farm["kids"][0]["id"]})
	same([farm["xp"], farm["nature"], farm["traits"]], [2, "mule", []], "66 XP mal 1 durch 24 Runden, die Eigenart bleibt")
	got["session"].run_to_end()
	ok(game.is_over() and got["session"].rejections.is_empty(), "zu Ende gespielt")


func test_lead_bonuses() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	var me: int = game.current_farm()
	var tool: int = game.view(me)["smith"]["tools"][0]["price"]
	var build: int = game.view(me)["carpenter"]["buildings"][0]["build"]["price"]
	var sell: int = game.view(me)["market"]["rye"]["sell_percent"]
	farm["lead"] = "smith"
	same(game.view(me)["smith"]["tools"][0]["price"], tool * 75 / 100, "Ausrüstung 25 % billiger")
	farm["lead"] = "carpenter"
	same(game.view(me)["carpenter"]["buildings"][0]["build"]["price"], build * 75 / 100, "Ausbau 25 % billiger")
	farm["lead"] = "office"
	same(game.view(me)["market"]["rye"]["sell_percent"], sell + 5, "5 % bessere Verkaufspreise")
	farm["lead"] = "home"
	same(Closing.days_of(game.data, game.state, farm), 23, "3 Arbeitstage mehr")
	to_season(game, Closing.AUTUMN)
	farm = game.state["farms"][0]
	var plain: int = preload("res://core/bailiff.gd").chance(game.data, game.state, farm, "hide_cow")["percent"]
	farm["lead"] = "official"
	same(int(preload("res://core/bailiff.gd").chance(game.data, game.state, farm, "hide_cow")["percent"]) - plain, 10, "Vogt +10")


## Regel 16: Was aus der Lehre kommt, ist kein Talent und bleibt beim Umlernen.
func test_relearning_keeps_the_lead() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	farm.merge({"lead": "smith", "xp": 100, "traits": [{"id": "charmer", "level": 1}]}, true)
	var price: int = game.view(game.current_farm())["smith"]["tools"][0]["price"]
	accept(game, _move(game, "relearn"))
	same([farm["traits"], farm["lead"]], [[], "smith"], "Lehre bleibt")
	same(game.view(game.current_farm())["smith"]["tools"][0]["price"], price, "Nachlass bleibt")


## Ohne Kinder rückt ein Neffe oder eine Nichte nach: sofort, ohne Wahl, der Hof lebt weiter.
func test_childless_death_brings_a_relative() -> void:
	var data: Dictionary = epoch()
	for key: String in ["cough_percent", "cough_old_percent", "bed_percent", "death_percent"]:
		data["rules"]["family"][key] = 100
	# Auch wenn Kinder XP mitbekommen: Verwandte nicht.
	data["rules"]["family"]["heir_even_years"] = 6
	var female: Dictionary = {}
	for start: int in range(1, 13):
		var game: Game = _game(start, data)
		var farm: Dictionary = game.state["farms"][0]
		_marry(farm)
		farm.merge({"xp": 500, "traits": [{"id": "good_nursery", "level": 2}], "lead": "smith", "hof_xp": 800, "hof": [{"id": "hb_kin", "level": 1}], "mastered": true}, true)
		# Geburten aus, sonst gäbe es womöglich doch ein Kind.
		data["rules"]["family"]["birth_percent"] = 0
		var old: String = farm["head"]["name"]
		for i: int in 3:
			_fill(game)
			end_turns(game, 4)
		ok(farm["alive"] and farm["head"]["name"] != old, "neuer Kopf, Start %d" % start)
		same([farm["heir_due"], farm["kids"], farm["xp"], farm["traits"], farm["lead"], farm["bonus_points"]], [false, [], 0, [], "", 2], "wie ein Erbe, nichts gelernt")
		same([farm["hof_xp"] >= 800, farm["hof"], farm["mastered"]], [true, [{"id": "hb_kin", "level": 1}], true], "der Hof behält seins")
		same([farm["partner"], farm["elder"]], [{}, "Talke"], "Verwitwete bleiben zweite Kraft")
		var age: int = Family.years(game.state, farm["head"]["born"])
		ok(age >= 36 and age <= 44, "Alter wie beim Start: %d" % age)
		var news: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] in ["NEWS_NEPHEW", "NEWS_NIECE"] and e["args"]["farm"] == farm["name"])
		same([news.size(), int(news[0]["to"]), news[0]["key"] == "NEWS_NIECE"], [1, -1, farm["head"]["female"]], "Meldung an alle")
		female[farm["head"]["female"]] = true
	same(female.size(), 2, "Neffen und Nichten")


## Auch wenn jeder sofort stirbt, läuft die Partie bis zum Ende und lässt sich unterwegs laden.
func test_every_head_dies_and_the_game_goes_on() -> void:
	var data: Dictionary = epoch()
	for key: String in ["cough_percent", "cough_old_percent", "bed_percent", "death_percent"]:
		data["rules"]["family"][key] = 100
	var session: Session = Session.for_game(new_game(6, 4, "rule", data))
	for i: int in 700:
		session.step()
	var got: Dictionary = Session.from_data(data, Canon.parse(JSON.stringify(session.to_data()))["value"])
	ok(got["ok"], "lädt nicht: " + got["reason"])
	session.run_to_end()
	got["session"].run_to_end()
	ok(session.game.is_over(), "Partie zu Ende")
	same(got["session"].game.state_hash(), session.game.state_hash(), "nach dem Laden gleich")
	same(session.rejections, [], "nichts abgelehnt")


func test_save_keeps_the_family() -> void:
	var data: Dictionary = epoch()
	data["rules"]["family"]["cough_old_percent"] = 30
	data["rules"]["family"]["cough_percent"] = 30
	var session: Session = Session.for_game(new_game(10, 4, "rule", data))
	var loads: int = 0
	var heirs: bool = false
	while session.step():
		var due: bool = session.game.state["farms"].any(func(f: Dictionary) -> bool: return f["alive"] and f["heir_due"])
		if session.log.size() % 400 < 3 or (due and not heirs):
			heirs = heirs or due
			var got: Dictionary = Session.from_data(data, Canon.parse(JSON.stringify(session.to_data()))["value"])
			ok(got["ok"], "lädt nicht: " + got["reason"])
			if got["ok"]:
				same(got["session"].game.state_hash(), session.game.state_hash(), "Prüfwert")
				session = got["session"]
				loads += 1
	ok(loads > 3, "zu wenige Ladepunkte")
	ok(heirs, "kein offenes Erbe erwischt")


func test_computer_farms_use_the_family() -> void:
	var married: int = 0
	var learned: int = 0
	var kids: int = 0
	for start: int in [21, 22, 23]:
		var session: Session = Session.for_game(new_game(start, 4, "rule"))
		session.run_to_end()
		same(session.rejections, [], "keine abgelehnten KI-Züge")
		for move: Dictionary in session.log:
			learned += 1 if move["type"] == "apprentice" else 0
		for farm: Dictionary in session.game.state["farms"]:
			married += 1 if not farm["partner"].is_empty() else 0
			kids += farm["kids"].size()
	ok(married >= 6 and kids >= 6 and learned >= 3, "verheiratet %d, Kinder %d, Lehrversuche %d" % [married, kids, learned])


## Mehr als eine Fuhre im Lager: Angeboten wird nur, was in einem Zug geht, und der Kontor-Helfer verkauft diese Menge.
func test_sell_offers_stay_within_one_load() -> void:
	var game: Game = _game()
	var who: int = game.current_farm()
	var farm: Dictionary = _me(game)
	farm["stock"]["milk"] = 723
	farm["money"] = 100000
	for move: Dictionary in game.legal_moves(who):
		if not move.has("qty_max"):
			continue
		var full: Dictionary = move.duplicate()
		for key: String in ["qty", "price", "due_in"]:
			if full.has(key + "_max"):
				full[key] = full[key + "_max"] if key == "qty" else full[key + "_min"]
				full.erase(key + "_min")
				full.erase(key + "_max")
		same(game.check(full), "", "%s mit Höchstmenge" % full["type"])
	_child(game, farm, 20, {"learned": "office"})
	farm["wish"]["milk"] = 1
	end_turns(game, 1)
	same(farm["stock"]["milk"], 223, "der Helfer verkauft 500")


func test_clerk_keeps_food_and_seed() -> void:
	var game: Game = _game()
	to_season(game, Closing.SUMMER)
	_fill(game)
	var farm: Dictionary = _me(game)
	_child(game, farm, 20, {"learned": "office"})
	farm["wish"]["rye"] = 1
	farm["stock"]["rye"] = 200
	for field: Dictionary in farm["fields"]:
		field["crop"] = ""
	var seed: int = Reserve.sowing_need(game.data, game.state, farm, "rye")
	var keep: int = Reserve.food(game.data, game.state, farm, range(4)) + seed
	ok(seed > 0, "im Herbst steht Roggensaat an")
	var me: int = game.current_farm()
	end_turns(game, 1)
	var sold: Array = game.state["sales"].filter(func(e: Dictionary) -> bool: return e["to"] == me and e["key"] == "CHORE_SOLD")
	same(sold.map(func(e: Dictionary) -> int: return e["args"]["n"]), [200 - keep], "verkauft wird nur, was nach Essen und Saat übrig ist")
