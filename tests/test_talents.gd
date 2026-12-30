extends "res://tests/case.gd"
## Stufen und Talente (Regel 16), Satz für Satz.

const Talents := preload("res://core/talents.gd")
const Bailiff := preload("res://core/bailiff.gd")
const Carpenter := preload("res://core/carpenter.gd")


func _game(start: int = 1) -> Game:
	var game: Game = new_game(start)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 100000
		farm["stock"]["rye"] = 100
	return game


func _me(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _move(game: Game, type: String, args: Dictionary = {}) -> Dictionary:
	var move: Dictionary = {"farm": game.current_farm(), "type": type}
	move.merge(args)
	return move


func _give(farm: Dictionary, ids: Array, n: int = 2) -> void:
	for id: String in ids:
		farm["traits"].append({"id": id, "level": n})


func test_levels() -> void:
	var data: Dictionary = epoch()
	same(Talents.xp_for(data, 1), 15, "Stufe 1")
	same(Talents.xp_for(data, 2), 33, "jede weitere braucht 3 mehr")
	same(Talents.xp_for(data, 3), 54, "Stufe 3")
	same([Talents.level(data, 14), Talents.level(data, 15), Talents.level(data, 32), Talents.level(data, 33)], [0, 1, 1, 2], "Schwellen")


func test_goods_xp_one_per_two_groschen() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	farm["stock"]["rye"] = 200
	var before: int = farm["money"]
	for i: int in 10:
		accept(game, _move(game, "sell_good", {"good": "rye", "qty": 5}))
	same(farm["xp"], (int(farm["money"]) - before) / 24, "1 XP je 2 Groschen, auch in kleinen Mengen")


func test_buying_and_selling_back_gives_nothing() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	for i: int in 5:
		accept(game, _move(game, "buy_good", {"good": "hay", "qty": 50}))
		accept(game, _move(game, "sell_good", {"good": "hay", "qty": 50}))
	same(farm["xp"], 0, "Hin und her bringt nichts")


func test_cattle_xp_only_on_profit() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = {"xp": 0, "hof_xp": 0}
	Talents.cow_sold(data, farm, {"cost": 600}, 500)
	same(farm["xp"], 0, "Verlust bringt nichts")
	Talents.cow_sold(data, farm, {"cost": 600}, 840)
	same(farm["xp"], 20, "1 XP je Groschen Gewinn")


## Zwei Höfe schieben sich eine Kuh hin und her: Gewinn zählt nur über dem höchsten je bezahlten Preis.
func test_cow_ping_pong_gives_nothing_twice() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	var cow: Dictionary = farm["cows"][0]
	var other: int = game.state["order"][1]
	var got: Array = []
	for price: int in [2400, 12, 2400]:
		var seller: int = game.current_farm()
		var buyer: int = other if seller != other else int(game.state["order"][0])
		accept(game, _move(game, "list_cow", {"cow": cow["id"], "price": price, "floor": 1, "told": cow["quirks"].duplicate()}))
		while game.current_farm() != buyer:
			end_turns(game, 1)
		var xp: int = game.state["farms"][seller]["xp"]
		accept(game, _move(game, "buy_cows", {"cows": [cow["id"]]}))
		got.append(int(game.state["farms"][seller]["xp"]) - xp)
		cow["revealed"] = true
	ok(got[0] > 0, "erster Verkauf über dem Wert: %s" % [got])
	same([got[1], got[2]], [0, 0], "Wiederholung bringt nichts")


func test_contract_xp_only_when_it_counts() -> void:
	for counts: bool in [true, false]:
		var game: Game = _game()
		var farm: Dictionary = _me(game)
		var c: Dictionary = game.state["contracts"][0]
		c.merge({"good": "rye", "qty": 5, "counts": counts, "color": "", "max_years": 0}, true)
		accept(game, _move(game, "take_contract", {"contract": c["id"]}))
		accept(game, _move(game, "deliver", {"contract": c["id"], "qty": 5, "cow": 0}))
		same(farm["xp"], 10 if counts else 0, "Auftrag, counts=%s" % counts)


func test_bailiff_xp() -> void:
	for fooled: bool in [true, false]:
		var data: Dictionary = epoch()
		data["rules"]["bailiff"]["min"] = 100 if fooled else 0
		data["rules"]["bailiff"]["max"] = 100 if fooled else 0
		var game: Game = new_game(1, 4, "human", data)
		to_season(game, Closing.AUTUMN)
		var farm: Dictionary = _me(game)
		var before: int = farm["xp"]
		accept(game, _move(game, "bailiff", {"answer": "ham" if int(farm["money"]) >= 48 else "bad_year"}))
		same(int(farm["xp"]) - before, 10 if fooled else 0, "Vogt, gelungen=%s" % fooled)


func test_minigame_xp() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = {"xp": 0, "hof_xp": 0}
	same(Talents.minigame(data, farm, 0), 5, "schlecht")
	same(Talents.minigame(data, farm, 100), 15, "gut")
	same(farm["xp"], 20, "Summe")


func test_learning_rules() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	refuse(game, _move(game, "learn", {"talent": "crop_rotation"}), "no_points")
	refuse(game, _move(game, "learn", {"talent": "quatsch"}), "no_such_talent")
	farm["xp"] = Talents.xp_for(game.data, 20)
	refuse(game, _move(game, "learn", {"talent": "full_sheaves"}), "row_locked")
	refuse(game, _move(game, "learn", {"talent": "all_hands"}), "tree_not_full")
	accept(game, _move(game, "learn", {"talent": "crop_rotation"}))
	accept(game, _move(game, "learn", {"talent": "crop_rotation"}))
	refuse(game, _move(game, "learn", {"talent": "crop_rotation"}), "talent_full")
	refuse(game, _move(game, "learn", {"talent": "full_sheaves"}), "row_locked")
	accept(game, _move(game, "learn", {"talent": "crop_rotation"}) if false else _move(game, "learn", {"talent": "sparing_hand"}))
	# 3 Punkte: Reihe 2 ist offen, Reihe 3 nicht.
	refuse(game, _move(game, "learn", {"talent": "deep_furrows"}), "row_locked")
	accept(game, _move(game, "learn", {"talent": "full_sheaves"}))
	accept(game, _move(game, "learn", {"talent": "full_sheaves"}))
	accept(game, _move(game, "learn", {"talent": "sparing_hand"}))
	# 6 Punkte, aber über „early_riser“ steht „dung_expert“ noch ohne Punkt.
	refuse(game, _move(game, "learn", {"talent": "early_riser"}), "needs_above")
	for id: String in ["dung_expert", "dung_expert", "deep_furrows", "deep_furrows", "early_riser", "early_riser"]:
		accept(game, _move(game, "learn", {"talent": id}))
	same(Talents.tree_points(game.data, farm, "field"), 12, "voller Baum")
	same(Talents.points_free(game.data, farm), 8, "12 von 20 vergeben")
	accept(game, _move(game, "learn", {"talent": "weatherproof"}))
	same(Talents.points_free(game.data, farm), 8, "Meisterstück kostet keinen Punkt")
	refuse(game, _move(game, "learn", {"talent": "all_hands"}), "master_chosen")
	refuse(game, _move(game, "learn", {"talent": "weatherproof"}), "talent_full")


func test_relearn() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	refuse(game, _move(game, "relearn"), "nothing_learned")
	for price: int in [120, 240, 360]:
		farm["xp"] = 100
		accept(game, _move(game, "learn", {"talent": "haggling"}))
		var before: int = farm["money"]
		accept(game, _move(game, "relearn"))
		same(before - int(farm["money"]), price, "Umlernen")
		same(farm["traits"], [], "Baum leer")
	accept(game, _move(game, "learn", {"talent": "haggling"}))
	farm["money"] = 0
	refuse(game, _move(game, "relearn"), "no_money")


## Zwillinge: einer mit zwei Punkten im Talent, einer ohne, beide schließen dieselbe Runde ab.
func _twins(talent: String, setup: Callable, season: int = 1, start: int = 3) -> Array:
	var game: Game = _game(start)
	to_season(game, season)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 100000
		farm["stock"]["rye"] = 100
	setup.call(game, game.state["farms"][0])
	var twin: Game = copy_of(game)
	_give(game.state["farms"][0], [talent])
	return [game, twin]


func _close(pair: Array) -> Array:
	for game: Game in pair:
		Closing.close_round(game.data, game.state)
	return [pair[0].state["farms"][0], pair[1].state["farms"][0]]


func test_field_talents() -> void:
	var rest: Array = _close(_twins("crop_rotation", func(_g: Game, f: Dictionary) -> void:
		f["fields"][2].merge({"crop": "", "soil": 30}, true)))
	same(int(rest[0]["fields"][2]["soil"]) - int(rest[1]["fields"][2]["soil"]), 4, "Fruchtfolge: +2 je Punkt")
	var sown: Array = _close(_twins("deep_furrows", func(_g: Game, f: Dictionary) -> void:
		f["fields"][2].merge({"crop": "oats", "soil": 50}, true)))
	same(int(sown[0]["fields"][2]["soil"]) - int(sown[1]["fields"][2]["soil"]), 2, "Tiefe Furchen: 1 weniger Verlust je Punkt")
	var sheaves: Array = _close(_twins("full_sheaves", func(_g: Game, f: Dictionary) -> void:
		for field: Dictionary in f["fields"]:
			field.merge({"crop": "rye", "harvested": true, "soil": 60}, true)
		f["stock"]["rye"] = 1000
		f["stock"]["oats"] = 0))
	ok(int(sheaves[0]["stock"]["rye"]) > int(sheaves[1]["stock"]["rye"]), "Volle Garben: mehr Ernte")
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	_give(farm, ["sparing_hand"])
	farm["stock"]["oats"] = 8
	accept(game, _move(game, "sow", {"field": 2, "crop": "oats"}))
	same(farm["stock"]["oats"], 0, "Sparsame Hand: 8 statt 10 Scheffel Saatgut")
	same(game.view(game.current_farm())["me"]["seed"]["oats"], 8, "Saatgut in der Sicht")
	_give(farm, ["dung_expert"])
	farm["manure"] = 6
	farm["fields"][3]["soil"] = 40
	accept(game, _move(game, "manure", {"field": 3}))
	same(farm["fields"][3]["soil"], 45, "Mistkenner: 3 + 2")
	_give(farm, ["early_riser"])
	var days: int = 0
	end_turns(game, 4)
	for f: Dictionary in game.state["farms"]:
		if (f["traits"] as Array).any(func(t: Dictionary) -> bool: return t["id"] == "early_riser"):
			days = f["days"]
	same(days, 22, "Frühaufsteher: 1 Tag je Punkt")


func test_cow_talents() -> void:
	var heal: Array = _close(_twins("calm_hand", func(_g: Game, f: Dictionary) -> void:
		f["cows"][0].merge({"health": 40, "cared": true}, true)))
	same(int(heal[0]["cows"][0]["health"]) - int(heal[1]["cows"][0]["health"]), 4, "Ruhige Hand: +2 je Punkt")
	var pails: Array = _close(_twins("full_pails", func(_g: Game, f: Dictionary) -> void:
		f["stock"]["milk"] = 0
		for cow: Dictionary in f["cows"]:
			cow["cared"] = true))
	ok(int(pails[0]["stock"]["milk"]) > int(pails[1]["stock"]["milk"]), "Volle Eimer: mehr Milch")
	var hay: Array = _close(_twins("hay_saver", func(_g: Game, f: Dictionary) -> void:
		f["stock"]["hay"] = 1200, Closing.WINTER))
	ok(int(hay[0]["stock"]["hay"]) > int(hay[1]["stock"]["hay"]), "Heusparer: weniger Heu")
	var calves: Array = [0, 0]
	for start: int in 60:
		var born: Array = _close(_twins("calf_luck", func(_g: Game, f: Dictionary) -> void:
			for cow: Dictionary in f["cows"]:
				cow.merge({"cared": true, "calved": false}, true), Closing.SPRING, start + 1))
		for i: int in 2:
			calves[i] += born[i]["cows"].filter(func(c: Dictionary) -> bool: return c["calved"]).size()
	ok(calves[0] > calves[1] + 5, "Kälberglück: mehr Kälber, %s" % [calves])
	for season: int in [Closing.SUMMER, Closing.AUTUMN, Closing.WINTER]:
		var same_born: Array = [0, 0]
		for start: int in 60:
			var born: Array = _close(_twins("calf_luck", func(_g: Game, f: Dictionary) -> void:
				for cow: Dictionary in f["cows"]:
					cow.merge({"cared": true, "calved": false}, true), season, start + 1))
			for i: int in 2:
				same_born[i] += born[i]["cows"].filter(func(c: Dictionary) -> bool: return c["calved"] or c["age"] <= 1).size()
		same(same_born[0], same_born[1], "Kälberglück wirkt nur im Frühling, Jahreszeit %d" % season)
	var data: Dictionary = epoch()
	var width: Array = []
	for points: int in [0, 2]:
		var game: Game = _game()
		var farm: Dictionary = _me(game)
		if points > 0:
			_give(farm, ["cow_eye"], points)
		var id: int = game.state["offers"][0]["cow"]["id"]
		accept(game, _move(game, "look", {"cow": id}))
		var seen: Dictionary = game.state["offers"][0]["seen"][game.current_farm()]
		width.append(int(seen["milk"][1]) - int(seen["milk"][0]))
	same(width, [data["rules"]["look"]["milk"], int(data["rules"]["look"]["milk"]) * 60 / 100], "Kuhblick: 20 % enger je Punkt")
	var found: Array = [0, 0]
	for start: int in 80:
		for i: int in 2:
			var game: Game = _game(start + 1)
			var farm: Dictionary = _me(game)
			if i == 0:
				_give(farm, ["quirk_nose"])
			var cow: Dictionary = game.state["offers"][0]["cow"]
			cow["quirks"] = ["kicker"]
			accept(game, _move(game, "look", {"cow": cow["id"]}))
			found[i] += 1 if game.state["offers"][0]["seen"][game.current_farm()].has("quirks") else 0
	ok(found[0] > found[1] + 5, "Mackenriecher: öfter erkannt, %s" % [found])


func test_talk_talents() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	var ask: int = game.view(game.current_farm())["offers"][0]["ask"]
	_give(farm, ["haggling"])
	var cheaper: int = game.view(game.current_farm())["offers"][0]["ask"]
	ok(cheaper < ask and cheaper >= ask * 95 / 100, "Feilschen: 2 %% je Punkt, %d statt %d" % [cheaper, ask])
	_give(farm, ["good_name"])
	var c: Dictionary = game.state["contracts"][0]
	c.merge({"good": "rye", "qty": 5, "counts": true, "color": "", "max_years": 0}, true)
	accept(game, _move(game, "take_contract", {"contract": c["id"]}))
	var rep: int = farm["reputation"]
	accept(game, _move(game, "deliver", {"contract": c["id"], "qty": 5, "cow": 0}))
	same(int(farm["reputation"]) - rep, 4, "Guter Ruf: 2 + 1 je Punkt")
	var base: int = Bailiff.chance(game.data, game.state, farm, "hide_cow")["percent"]
	_give(farm, ["stone_face"])
	same(int(Bailiff.chance(game.data, game.state, farm, "hide_cow")["percent"]) - base, 10, "Steinernes Gesicht: Vogt +5")
	var told: Array = [0, 0]
	for start: int in 80:
		var pair: Array = _close(_twins("farmer_cunning", func(_g: Game, f: Dictionary) -> void:
			f["lies"] = [{"farm": 1, "cow": "Alma", "quirk": "kicker"}], Closing.SPRING, start + 1))
		for i: int in 2:
			told[i] += 1 if int(pair[i]["reputation"]) < 48 else 0
	ok(told[0] < told[1] - 10, "Bauernschläue: fliegt seltener auf, %s" % [told])


func test_all_hands_harvest_once_a_year() -> void:
	var game: Game = _game()
	to_season(game, Closing.SUMMER)
	var farm: Dictionary = _me(game)
	refuse(game, _move(game, "use_master", {"talent": "all_hands", "cow": 0}), "not_learned")
	_give(farm, ["all_hands"], 1)
	accept(game, _move(game, "use_master", {"talent": "all_hands", "cow": 0}))
	farm["days"] = 0
	for i: int in 2:
		accept(game, _move(game, "harvest", {"field": i}))
	same(farm["days"], 0, "Ernte ohne Arbeitstage")
	refuse(game, _move(game, "use_master", {"talent": "all_hands", "cow": 0}), "used_this_year")
	to_season(game, Closing.SPRING)
	for f: Dictionary in game.state["farms"]:
		same(f["free_harvest"], false, "gilt nur eine Runde")
		same(f["used"], [], "Frühling lädt wieder auf")


func test_wrong_season_and_passive() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	_give(farm, ["all_hands", "bull"], 1)
	refuse(game, _move(game, "use_master", {"talent": "all_hands", "cow": 0}), "wrong_season")
	refuse(game, _move(game, "use_master", {"talent": "weatherproof", "cow": 0}), "no_such_talent")


func test_whisperer_sees_everything() -> void:
	var game: Game = _game()
	var me: int = game.current_farm()
	var offer: Dictionary = game.state["offers"][0]
	offer["cow"]["quirks"] = ["kicker", "singer"] if game.data["quirks"].has("singer") else ["kicker"]
	_give(_me(game), ["cow_whisperer"], 1)
	refuse(game, _move(game, "use_master", {"talent": "cow_whisperer", "cow": 999999}), "no_such_cow")
	accept(game, _move(game, "use_master", {"talent": "cow_whisperer", "cow": offer["cow"]["id"]}))
	var shown: Dictionary = game.view(me)["offers"].filter(func(o: Dictionary) -> bool: return o["id"] == offer["cow"]["id"])[0]
	same(shown["found"], offer["cow"]["quirks"], "alle Macken")
	for aspect: String in Cows.ASPECTS:
		same([shown["spans"][aspect]["from"], shown["spans"][aspect]["to"]], [offer["cow"][aspect], offer["cow"][aspect]], "genau: " + aspect)
	ok(shown.has("floor") and int(shown["floor"]) <= int(shown["ask"]), "niedrigster Preis")
	var others: Array = game.view(me)["offers"].filter(func(o: Dictionary) -> bool: return o["id"] != offer["cow"]["id"])
	ok(others.all(func(o: Dictionary) -> bool: return not o.has("floor")), "nur diese eine")


func test_handshake() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	var me: int = game.current_farm()
	_give(farm, ["handshake"], 1)
	var offer: Dictionary = game.state["offers"][0]
	offer["ask"] = 1000
	offer["floor"] = 900
	var id: int = offer["cow"]["id"]
	var floor_: int = Trade.listing(game.data, game.state, me, id)["floor"]
	accept(game, _move(game, "use_master", {"talent": "handshake", "cow": 0}))
	var events: Array = accept(game, _move(game, "bid_cow", {"cow": id, "amount": floor_ * 80 / 100}))
	same(events[0]["key"], "BID_YES", "nicht unverschämt: sicher angenommen")
	same(farm["armed"], false, "verbraucht")


func test_passive_masters() -> void:
	var weather: Array = _close(_twins("weatherproof", func(g: Game, f: Dictionary) -> void:
		g.state["harvest_grade"] = 0
		for field: Dictionary in f["fields"]:
			field.merge({"crop": "rye", "harvested": true, "soil": 60}, true)
		f["stock"]["rye"] = 1000
		f["stock"]["oats"] = 0))
	ok(int(weather[0]["stock"]["rye"]) > int(weather[1]["stock"]["rye"]), "Wetterfest: schlechtes Jahr wie mittleres")
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	var mother: Dictionary = farm["cows"][0]
	mother["milk"] = 500
	_give(farm, ["breeding_bull"], 1)
	for i: int in 20:
		ok(int(Cows.newborn(game.data, game.state, mother, [], true)["milk"]) >= 500, "Zuchtbulle: beste Milch vererbt")
	_give(farm, ["village_greatness"], 1)
	farm["reputation"] = 45
	accept(game, _move(game, "care", {"cow": farm["cows"][0]["id"]}))
	same(farm["reputation"], 50, "Dorfgröße: nie unter 50")


func test_save_keeps_talents() -> void:
	var session: Session = Session.for_game(new_game(9, 4, "rule"))
	for i: int in 700:
		session.step()
	ok(session.game.state["farms"].any(func(f: Dictionary) -> bool: return not f["traits"].is_empty()), "Computerhöfe lernen")
	var got: Dictionary = Session.from_data(session.game.data, Canon.parse(JSON.stringify(session.to_data()))["value"])
	ok(got["ok"], "lädt nicht: " + got["reason"])
	session.run_to_end()
	got["session"].run_to_end()
	same(got["session"].game.state_hash(), session.game.state_hash(), "gleicher Verlauf")
	same(session.rejections, [], "keine abgelehnten KI-Züge")


func test_computer_farms_use_talents() -> void:
	var session: Session = Session.for_game(new_game(21, 4, "rule"))
	session.run_to_end()
	same(session.rejections, [], "keine abgelehnten KI-Züge")
	for farm: Dictionary in session.game.state["farms"]:
		if farm["alive"]:
			ok(not farm["traits"].is_empty(), "Hof ohne Talent: %s mit %d XP" % [farm["character"], farm["xp"]])


## Genau der Bedarf, den Sicht und Computerspieler nennen, reicht: keine Kuh hungert, das Lager ist danach leer.
func test_hay_saver_shown_need_is_enough() -> void:
	for level: int in [0, 1, 2]:
		for start: int in range(1, 31):
			var game: Game = _game(start)
			to_season(game, Closing.WINTER)
			var farm: Dictionary = game.state["farms"][0]
			if level > 0:
				_give(farm, ["hay_saver"], level)
			var percent: int = game.data["weather_by_id"][game.state["weather"]]["feed_percent"]
			var need: int = 0
			for cow: Dictionary in farm["cows"]:
				need += Cows.hay_need(game.data, cow, percent)
			farm["stock"]["hay"] = Carpenter.before_spoil(need - (need * (100 - int(game.view(0)["me"]["hay_percent"])) + 50) / 100, Carpenter.spoil_permille(game.data, farm, "hay"))
			farm["money"] = 100000
			farm["stock"]["rye"] = 100
			game.state["report"] = []
			Closing.close_round(game.data, game.state)
			var hungry: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY" and int(e["to"]) == 0)
			same([hungry.size(), farm["stock"]["hay"]], [0, 0], "Heusparer %d, Start %d" % [level, start])
