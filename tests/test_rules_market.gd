extends "res://tests/case.gd"
## Regeln 6, 7 und 14: Gegengebot, Preise, Gerüchte, Verderb und die Ränder des Kontors.

const Office := preload("res://core/office.gd")


func _quiet(change: Callable = Callable()) -> Game:
	var data: Dictionary = epoch()
	data["species"]["cow"]["ill_percent"] = 0
	data["species"]["cow"]["birth_percent"] = [0, 0, 0, 0]
	data["rules"]["buildings"]["storm_percent"] = 0
	data["rules"]["buildings"]["wear_rounds"] = [300, 300]
	for good: String in data["goods"]:
		data["goods"][good]["spoil_percent"] = 0
	if change.is_valid():
		change.call(data)
	var game: Game = new_game(1, 4, "human", data)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 5000
		farm["stock"] = {"rye": 100, "oats": 100, "hay": 100, "milk": 0}
	return game


func _to_farm(game: Game, farm: int) -> void:
	while game.current_farm() != farm:
		end_turns(game, 1)


## Ein Gegengebot je Kuh und Runde: In der nächsten Runde darf man wieder.
func test_one_bid_per_cow_and_round() -> void:
	var game: Game = _quiet()
	var id: int = game.state["farms"][0]["cows"][0]["id"]
	accept(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 600, "floor": 500, "told": []})
	_to_farm(game, 1)
	var bid: Dictionary = {"farm": 1, "type": "bid_cow", "cow": id, "amount": 400}
	accept(game, bid)
	refuse(game, bid, "already_bid")
	var round_: int = game.state["round"]
	while int(game.state["round"]) == round_:
		end_turns(game, 1)
	_to_farm(game, 1)
	same(accept(game, bid)[0]["key"], "BID_NO", "neue Runde, neues Gebot")


## Ein schlechtes Jahr macht Korn für alle teurer, ein gutes billiger.
func test_bad_harvest_makes_grain_dear() -> void:
	var levels: Array = []
	for grade: int in 3:
		var game: Game = _quiet()
		for good: String in ["rye", "oats"]:
			game.data["goods"][good].merge({"season": [100, 100, 100, 100], "harvest": [120, 100, 80], "recover": 100}, true)
			game.state["market"][good].merge({"level": 10000, "shock": 100}, true)
		game.state["harvest_grade"] = grade
		Market.recover(game.data, game.state, 0)
		levels.append([game.state["market"]["rye"]["level"], game.state["market"]["oats"]["level"]])
	same(levels, [[12000, 12000], [10000, 10000], [8000, 8000]], "schlecht, mittel, gut")


## Wer beliebt ist, zahlt weniger: je 5 Punkte Ansehen über 50 und je 8 Punkte Erinnerung 1 %.
func test_goodwill_moves_the_price() -> void:
	for row: Array in [[50, 0, 1000, 800], [100, 0, 900, 720], [100, 80, 800, 640], [0, 0, 1100, 880]]:
		var game: Game = _quiet(func(d: Dictionary) -> void:
			d["rules"]["cow_trade"].merge({"reputation_per_percent": 5, "memory_per_percent": 8}, true))
		var offer: Dictionary = game.state["offers"][0]
		offer.merge({"ask": 1000, "floor": 800}, true)
		game.state["farms"][0]["reputation"] = row[0]
		game.state["traders"][offer["trader"]]["memory"][0] = row[1]
		var l: Dictionary = Trade.listing(game.data, game.state, 0, offer["cow"]["id"])
		same([l["ask"], l["floor"]], [row[2], row[3]], "Ansehen %d, Erinnerung %d" % [row[0], row[1]])
		accept(game, {"farm": 0, "type": "buy_cows", "cows": [offer["cow"]["id"]]})
		same(game.state["farms"][0]["money"], 5000 - int(row[2]), "bezahlt wird der genannte Preis")


## Das Gerücht stimmt meistens. Gemessen wird an den Preisen gegen einen Zwilling ohne Ruck, gleich ob der Ruck
## sofort oder erst beim nächsten Abschluss wirkt.
func test_rumours_are_mostly_true() -> void:
	var real: Dictionary = epoch()
	var calm: Dictionary = epoch()
	calm["rules"]["rumour"]["shock_percent"] = 0
	var right: int = 0
	var seen: int = 0
	for start: int in 300:
		var game: Game = new_game(start, 4, "human", real)
		var twin: Game = new_game(start, 4, "human", calm)
		Closing.close_round(game.data, game.state)
		Closing.close_round(twin.data, twin.state)
		var rumour: Dictionary = game.state["rumour"].duplicate()
		var good: String = rumour["good"]
		var moved: int = int(game.state["market"][good]["level"]) - int(twin.state["market"][good]["level"])
		if moved == 0:
			Closing.close_round(game.data, game.state)
			Closing.close_round(twin.data, twin.state)
			moved = int(game.state["market"][good]["level"]) - int(twin.state["market"][good]["level"])
		if moved == 0:
			continue
		seen += 1
		right += 1 if (moved > 0) == rumour["up"] else 0
	ok(seen > 250, "Gerüchte bewegen keine Preise: %d von 300" % seen)
	var want: int = real["rules"]["rumour"]["true_percent"]
	ok(want > 50 and absi(right * 100 / maxi(1, seen) - want) <= 10, "%d von %d stimmen, erwartet etwa %d %%" % [right, seen, want])


## Was nicht im neuen Speicher liegt, verdirbt; Milch hält nur eine Runde.
func test_stores_rot() -> void:
	var game: Game = _quiet(func(d: Dictionary) -> void:
		for row: Array in [["rye", 5], ["oats", 10], ["hay", 4], ["milk", 100]]:
			d["goods"][row[0]]["spoil_percent"] = row[1])
	var farm: Dictionary = game.state["farms"][0]
	farm["stock"] = {"rye": 100, "oats": 100, "hay": 100, "milk": 30}
	farm["cows"] = []
	Closing.close_round(game.data, game.state)
	# Erst verdirbt es, dann werden 6 Scheffel Roggen gegessen.
	same([farm["stock"]["rye"], farm["stock"]["oats"], farm["stock"]["hay"], farm["stock"]["milk"]], [89, 90, 96, 0], "nach einer Runde")


## „Heu und Korn verderben entsprechend mehr“, wenn Schober oder Speicher herunterkommen.
func test_broken_stores_rot_faster() -> void:
	var game: Game = _quiet(func(d: Dictionary) -> void:
		d["goods"]["rye"]["spoil_percent"] = 5
		d["goods"]["hay"]["spoil_percent"] = 4
		d["condition_list"][3]["spoil_permille"] = 100)
	var farm: Dictionary = game.state["farms"][0]
	farm["cows"] = []
	farm["buildings"]["granary"]["condition"] = 3
	farm["buildings"]["hayloft"]["condition"] = 3
	Closing.close_round(game.data, game.state)
	# 5 % + 10 Punkte = 15 Roggen und 6 gegessen; 4 % + 10 Punkte = 14 Heu.
	same([farm["stock"]["rye"], farm["stock"]["hay"]], [79, 86], "baufällig")


# --- Kontor ---------------------------------------------------------------------------------------

func _notice(game: Game, change: Dictionary = {}) -> int:
	var c: Dictionary = {"id": game.state["next_id"], "owner": -1, "taker": -1, "good": "rye", "qty": 5, "delivered": 0, "price": 200, "due": int(game.state["round"]) + 1, "color": "", "max_years": 0, "counts": true}
	c.merge(change, true)
	game.state["next_id"] += 1
	game.state["contracts"].append(c)
	return c["id"]


## Ein Zettel eines Hofs, den noch keiner hat, bleibt über den Jahreszeitenwechsel hängen. Sonst wäre das Geld weg.
func test_farm_notice_stays_up() -> void:
	var game: Game = _quiet()
	accept(game, {"farm": 0, "type": "post_contract", "good": "rye", "qty": 5, "price": 100, "due_in": 2})
	var id: int = game.state["contracts"][-1]["id"]
	end_turns(game, 4)
	ok(not Office.find(game.state, id).is_empty(), "hängt noch")
	same(Office.deposit(game.state, 0), 100, "Geld liegt weiter im Kontor")


func test_contract_reputation_stays_in_bounds() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = game.state["farms"][0]
	farm["reputation"] = 99
	var id: int = _notice(game)
	accept(game, {"farm": 0, "type": "take_contract", "contract": id})
	accept(game, {"farm": 0, "type": "deliver", "contract": id, "qty": 5, "cow": 0})
	same(farm["reputation"], 100, "höchstens 100")
	farm["reputation"] = 1
	id = _notice(game, {"due": int(game.state["round"])})
	accept(game, {"farm": 0, "type": "take_contract", "contract": id})
	Closing.close_round(game.data, game.state)
	same(farm["reputation"], 0, "nie unter 0")


## Die gesuchte Kuh wird nach dem Wert einer passenden bezahlt, also mehr als ein Kalbspreis und je nach Viehpreis.
func test_cow_notice_pays_for_a_cow() -> void:
	var game: Game = _quiet(func(d: Dictionary) -> void:
		for breed: Dictionary in d["breeds"].values():
			breed.merge({"weight": [170, 170], "milk": [400, 400], "health": [100, 100], "temper": [50, 50]}, true)
		d["rules"]["cow"]["old_years"] = 9
		d["species"]["cow"].merge({"adult_age": 8, "useful_years": 13, "horizon_max": 7, "meat_per_10kg": 14, "perf_value_permille": 300}, true))
	var wanted: Dictionary = {"good": "cattle", "qty": 1, "color": "COLOR_RED", "max_years": 6}
	# Mittleres Alter (8 + 24) / 2 = 16. Fleisch 170 x 14 / 10 = 238, Milch 400 x 7 x 0,3 = 840, zusammen 1078.
	game.state["market"]["cattle"]["level"] = 10000
	same(Office.day_value(game.data, game.state, wanted), 1078, "üblicher Viehpreis")
	same(Office.day_value(game.data, game.state, wanted, 120), 1293, "mit 20 % Aufschlag")
	game.state["market"]["cattle"]["level"] = 5000
	same(Office.day_value(game.data, game.state, wanted), 539, "halber Viehpreis")


## Heu wird im Frühling nicht gesucht (Gewicht 0 in contracts.json), was die Jahreszeit nicht hergibt, hängt nicht aus.
func test_notices_fit_the_season() -> void:
	var game: Game = _quiet()
	for season: int in 4:
		var never: Array = game.data["contract_list"].filter(func(k: Dictionary) -> bool: return int(k["weight"][season]) == 0).map(func(k: Dictionary) -> String: return k["good"])
		for i: int in 60:
			Office.hang_out(game.data, game.state, season)
			for c: Dictionary in game.state["contracts"]:
				ok(not never.has(c["good"]), "%s in Jahreszeit %d" % [c["good"], season])
	same(int(game.data["contract_list"].filter(func(k: Dictionary) -> bool: return k["good"] == "hay")[0]["weight"][0]), 0, "im Frühling sucht keiner Heu")
