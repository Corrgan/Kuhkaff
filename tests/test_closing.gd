extends "res://tests/case.gd"
## Rechnet Abgaben, Futter und Ernte an festen Lagen nach. Erwartete Zahlen stehen von Hand gerechnet dabei.


## Ein Hof ohne Zufälle: keine Krankheit, kein Kalben, keine Macken, kein Schwund.
func _quiet_game() -> Game:
	var data: Dictionary = epoch()
	data["rules"]["cow"]["health"]["ill_percent"] = 0
	data["rules"]["cow"]["calving_percent"] = [0, 0, 0, 0]
	for good: String in data["goods"]:
		data["goods"][good]["spoil_percent"] = 0
	for w: Dictionary in data["weather"]:
		w["hay_percent"] = 100
		w["feed_percent"] = 100
	return new_game(1, 4, "human", data)


func _close(game: Game) -> void:
	Closing.close_round(game.data, game.state)


func test_tithe_and_harvest() -> void:
	var game: Game = _quiet_game()
	to_season(game, Closing.SUMMER)
	var farm: Dictionary = game.state["farms"][0]
	game.state["harvest_grade"] = 1
	farm["stock"]["rye"] = 100
	for i: int in 6:
		farm["fields"][i] = Closing.new_field(60)
	farm["fields"][0]["crop"] = "rye"
	farm["fields"][0]["harvested"] = true
	farm["fields"][1]["crop"] = "rye"
	farm["fields"][1]["harvested"] = true
	farm["fields"][1]["soil"] = 35
	farm["fields"][2]["crop"] = "rye"
	_close(game)
	# Feld 0: 10 Saat x 3 bei Boden 60 = 30. Feld 1: Boden 35 gibt 75 % = 22. Feld 2 blieb stehen. Zehnter von 52 = 5, Essen 6.
	same(farm["stock"]["rye"], 100 + 52 - 5 - 6, "Roggen nach Ernte, Zehntem und Essen")
	same(farm["fields"][0]["soil"], 54, "bestelltes Feld verliert Kraft")
	same(farm["fields"][5]["soil"], 72, "Brache erholt sich")
	same(farm["fields"][2]["crop"], "", "nicht geerntetes Korn ist weg")


## Drei Sommer auf Feld 0. crops sagt je Jahr, ob es bestellt ist. Liefert je Jahr [geerntet, Boden danach].
func _three_years(game: Game, crops: Array) -> Array:
	var farm: Dictionary = game.state["farms"][0]
	farm["fields"][0] = Closing.new_field(60)
	var out: Array = []
	for year: int in crops.size():
		for i: int in range(1, (farm["fields"] as Array).size()):
			farm["fields"][i] = Closing.new_field(60)
		farm["fields"][0]["crop"] = "rye" if crops[year] else ""
		farm["fields"][0]["harvested"] = crops[year]
		farm["money"] = 5000
		farm["stock"]["rye"] = 100
		game.state["round"] = year * 4 + Closing.SUMMER
		game.state["harvest_grade"] = 1
		Closing.close_round(game.data, game.state)
		var got: int = 0
		for e: Dictionary in game.state["report"]:
			if e["key"] == "CLOSE_HARVEST" and int(e["to"]) == 0:
				got += int(e["args"]["n"])
		out.append([got, farm["fields"][0]["soil"]])
	return out


## Regel 4: Jedes dritte Jahr Brache hält den Boden, sonst sinkt der Ertrag von Jahr zu Jahr.
func test_three_field_keeps_soil() -> void:
	var rotation: Array = [true, true, false, true]
	var real: Array = _three_years(_quiet_game(), rotation)
	ok(int(real[2][1]) >= 60, "nach zwei Ernten und einer Brache ist der Boden wieder da: %s" % [real])
	ok(int(real[3][0]) >= int(real[0][0]), "im vierten Jahr so viel wie im ersten: %s" % [real])
	var greedy: Array = _three_years(_quiet_game(), [true, true, true, true])
	for year: int in range(1, 4):
		ok(int(greedy[year][1]) < int(greedy[year - 1][1]) and int(greedy[year][0]) < int(greedy[year - 1][0]), "ohne Brache jedes Jahr weniger: %s" % [greedy])
	# Von Hand: 10 Saat, mittleres Jahr das Dreifache, Ertrag bei Boden + 40 Prozent; bestellt -6, Brache +12.
	var game: Game = _quiet_game()
	game.data["rules"]["field"].merge({"soil_min": 10, "soil_max": 75, "soil_offset": 40, "rest_gain": 12, "crop_loss": 6}, true)
	game.data["crops"]["rye"].merge({"seed": 10, "yield_tenths": [20, 30, 40]}, true)
	same(_three_years(game, rotation), [[30, 54], [28, 48], [0, 60], [30, 54]], "Dreifelderwirtschaft nachgerechnet")


func test_rent_at_martini() -> void:
	var game: Game = _quiet_game()
	to_season(game, Closing.AUTUMN)
	var farm: Dictionary = game.state["farms"][0]
	farm["corvee"] = "work"
	farm["money"] = 2000
	farm["stock"]["rye"] = 50
	var favor: int = farm["favor"]
	_close(game)
	same(farm["money"], 2000 - 8 * int(game.data["rules"]["lord"]["rent_per_plot"]), "Grundzins für 8 Stück Land")
	same(farm["favor"], favor + int(game.data["rules"]["lord"]["favor_paid"]), "pünktlich zahlen hebt die Gunst")


func test_no_rent_in_other_seasons() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	_close(game)
	same(farm["money"], 720, "Frühling kostet keinen Zins")


func test_wages_and_food() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["hands"] = 2
	farm["reputation"] = 50
	farm["stock"]["rye"] = 10
	farm["stock"]["oats"] = 9
	_close(game)
	same(farm["money"], 720 - 2 * int(game.data["rules"]["labor"]["hand_wage"]), "Lohn für zwei")
	# Vier Esser, je 3 Scheffel = 12: erst Roggen, dann Hafer.
	same(farm["stock"]["rye"], 0, "Roggen")
	same(farm["stock"]["oats"], 7, "Hafer")


func test_missing_food_is_bought_dear() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["stock"]["rye"] = 0
	farm["stock"]["oats"] = 0
	var normal: int = Market.quote(game.data, game.state, "rye", 6, true, 100)["total"]
	_close(game)
	ok(720 - int(farm["money"]) >= normal * 14 / 10, "Notkauf muss teurer sein: %d gegen %d" % [720 - int(farm["money"]), normal])


func test_winter_hay_and_hunger() -> void:
	var game: Game = _quiet_game()
	to_season(game, Closing.WINTER)
	var farm: Dictionary = game.state["farms"][0]
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
		cow["health"] = 60
	farm["stock"]["hay"] = 6
	farm["stock"]["rye"] = 50
	_close(game)
	same(farm["stock"]["hay"], 0, "Heu verfüttert")
	# Die erste Kuh bekommt ihre 4 Fuder, für die zweite bleiben nur 2.
	same(farm["cows"][0]["health"], 60 + int(game.data["rules"]["cow"]["health"]["cared"]), "satt")
	same(farm["cows"][1]["health"], 60 + int(game.data["rules"]["cow"]["health"]["cared"]) - int(game.data["rules"]["cow"]["health"]["hungry"]), "hungrig")


func test_skipped_corvee_costs() -> void:
	var game: Game = _quiet_game()
	to_season(game, Closing.SUMMER)
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 1000
	farm["stock"]["rye"] = 50
	farm["favor"] = 50
	_close(game)
	var lord: Dictionary = game.data["rules"]["lord"]
	same(farm["money"], 1000 - int(lord["corvee_days"][1]) * int(lord["corvee_day_price"]) * int(lord["corvee_skip_percent"]) / 100, "vergessener Frondienst")
	same(farm["favor"], 50 - int(lord["favor_skip"]), "Gunst")


func test_three_steps_of_ruin() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["stock"] = {"rye": 6, "oats": 0, "hay": 0, "milk": 0}
	farm["money"] = -100
	_close(game)
	same(farm["bust"], 1, "erste Pleite")
	same(farm["money"], int(game.data["rules"]["bankruptcy"]["family_money"]), "Hilfe der Verwandtschaft")
	same((farm["cows"] as Array).size(), 2, "Vieh bleibt beim ersten Mal")
	farm["stock"] = {"rye": 6, "oats": 0, "hay": 0, "milk": 0}
	farm["money"] = -100
	_close(game)
	same(farm["bust"], 2, "zweite Pleite")
	same((farm["cows"] as Array).size(), 1, "eine Kuh gepfändet")
	ok(farm["alive"] and int(farm["money"]) >= 0, "Hof lebt noch")
	farm["stock"] = {"rye": 6, "oats": 0, "hay": 0, "milk": 0}
	farm["money"] = -100
	_close(game)
	same(farm["bust"], 3, "dritte Pleite")
	ok(not farm["alive"], "Hof fällt an den Lehnsherrn")
	Closing.start_round(game.data, game.state)
	ok(not (game.state["order"] as Array).has(0), "gefallener Hof ist nicht mehr dran")


func test_stock_goes_before_ruin() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["stock"] = {"rye": 60, "oats": 0, "hay": 0, "milk": 0}
	farm["money"] = -100
	_close(game)
	same(farm["bust"], 0, "voller Kornboden ist keine Pleite")
	same(farm["stock"]["rye"], 0, "Notverkauf")


func test_land_goes_by_favor() -> void:
	var game: Game = _quiet_game()
	to_season(game, Closing.WINTER)
	for i: int in 4:
		game.state["farms"][i]["stock"] = {"rye": 50, "oats": 0, "hay": 20, "milk": 0}
		game.state["farms"][i]["money"] = 5000
		game.state["farms"][i]["land_bid"] = "field"
		game.state["farms"][i]["favor"] = 90 if i == 2 else 20
	_close(game)
	same((game.state["farms"][2]["fields"] as Array).size(), 7, "Land für den Liebling")
	same((game.state["farms"][1]["fields"] as Array).size(), 6, "kein Land für die anderen")


func test_prices_recover_and_stay_in_bounds() -> void:
	var game: Game = _quiet_game()
	var m: Dictionary = game.state["market"]["rye"]
	m["level"] = 4000
	Market.recover(game.data, game.state, 0)
	ok(int(m["level"]) > 4000 and int(m["level"]) < 12000, "Preis erholt sich schrittweise")
	var q: Dictionary = Market.quote(game.data, game.state, "rye", 100000, true, 100)
	same(q["level"] <= int(game.data["goods"]["rye"]["level_max"]), true, "Höchstpreis")
	m["level"] = 10000
	var one: int = Market.quote(game.data, game.state, "rye", 10, false, 100)["total"]
	ok(Market.quote(game.data, game.state, "rye", 100, false, 100)["total"] < one * 10, "Verkaufen drückt den Preis")


## Die Bedienung erklärt den Abschluss aus den Meldungen. Also muss jede Änderung bei Geld und Vorräten darin stehen.
func test_report_explains_every_change() -> void:
	var minus: Array = ["CLOSE_CORVEE_SKIPPED", "CLOSE_FOOD_BOUGHT", "CLOSE_WAGES", "CLOSE_RENT", "CLOSE_RENT_UNPAID", "CLOSE_RENT_LESS", "CLOSE_RENT_CAUGHT", "CLOSE_LAND"]
	var plus: Array = ["CLOSE_BULL_CALF", "CLOSE_EMERGENCY_SALE", "CLOSE_FORCED_SALE", "CLOSE_NOTICE_BACK", "CLOSE_SIDELINE"]
	var closings: int = 0
	for start: int in [61, 62]:
		var session: Session = Session.for_game(new_game(start, 4, "rule"))
		var game: Game = session.game
		while not game.is_over():
			var before: Array = game.state["farms"].duplicate(true)
			var round_: int = game.state["round"]
			var who: int = game.current_farm()
			session.step()
			if int(game.state["round"]) == round_:
				continue
			closings += 1
			for i: int in before.size():
				var farm: Dictionary = game.state["farms"][i]
				if int(farm["bust"]) != int(before[i]["bust"]) or farm["alive"] != before[i]["alive"]:
					continue
				var money: int = before[i]["money"]
				var stock: Dictionary = before[i]["stock"].duplicate()
				for e: Dictionary in game.state["report"]:
					var args: Dictionary = e["args"]
					if int(e["to"]) != i and not (e["key"] == "CLOSE_LAND" and args["farm"] == farm["name"]):
						continue
					if minus.has(e["key"]):
						money -= int(args["money"])
					elif plus.has(e["key"]):
						money += int(args["money"])
					var good: String = str(args.get("good", "")).trim_prefix("GOOD_").to_lower()
					# Was die Kinder getan haben, steht mit Vorzeichen dabei. Es zählt nur der Hof, dessen Zug die Runde beendet hat.
					if str(e["key"]).begins_with("CHORE_") and i == who:
						money += int(args["money"])
						for item: String in stock:
							stock[item] += int(args.get("d_" + item, 0))
					match e["key"]:
						"CLOSE_SPOIL", "CLOSE_EATEN", "CLOSE_EMERGENCY_SALE":
							stock[good] -= int(args["n"])
						"CLOSE_HARVEST":
							stock[good] += int(args["n"]) - int(args["tithe"])
						"CLOSE_HAY":
							stock["hay"] += int(args["n"])
						"CLOSE_FED":
							stock["hay"] -= int(args["n"])
						"CLOSE_MILK":
							stock["milk"] += int(args["n"])
				same(farm["money"], money, "Geld von Hof %d, Runde %d" % [i, round_ + 1])
				same(farm["stock"], stock, "Vorräte von Hof %d, Runde %d" % [i, round_ + 1])
	ok(closings > 60, "zu wenige Abschlüsse")
