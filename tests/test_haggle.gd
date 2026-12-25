extends "res://tests/case.gd"

const RULES: Dictionary = {"accept_base": 0, "insult_percent": 60, "silence_fade": 20, "callback_gap_percent": 50}


func _kind(changes: Dictionary = {}) -> Dictionary:
	var kind: Dictionary = {"concession": 50, "silence_percent": 100, "silence_cost": 1, "complain_percent": 10, "wrong_cost": 2, "callback_percent": 100}
	kind.merge(changes, true)
	return kind


func _buy() -> Dictionary:
	return Haggle.open("buy", 0, 0, 1, 1000, 600, 6)


func test_bid() -> void:
	var n: Dictionary = _buy()
	same(Haggle.bid(RULES, _kind(), Rng.seeded(1), n, 500), "HAGGLE_COUNTER", "zu wenig, aber anständig")
	ok(int(n["price"]) < 1000 and int(n["price"]) >= 600, "Händler kommt entgegen: %d" % n["price"])
	same(n["patience"], 5, "kostet Geduld")
	same(Haggle.check_bid(n, 500), "bid_must_rise", "gleiches Gebot")
	same(Haggle.check_bid(n, int(n["price"]) + 1), "bid_above_price", "mehr als verlangt")
	same(Haggle.bid(RULES, _kind(), Rng.seeded(1), n, n["price"]), "HAGGLE_ACCEPT", "voller Preis")
	same(n["status"], "agreed", "einig")
	n = _buy()
	same(Haggle.bid(RULES, _kind(), Rng.seeded(1), n, 100), "HAGGLE_INSULT", "Frechheit")
	same(n["price"], 1000, "kein Entgegenkommen")
	same(n["patience"], 4, "kostet doppelt Geduld")


func test_bid_never_beats_the_limit() -> void:
	for start: int in 200:
		var r: Array = Rng.seeded(start)
		var n: Dictionary = _buy()
		n["patience"] = 50
		while n["status"] == "open" and int(n["last_bid"]) + 20 <= int(n["price"]):
			Haggle.bid(RULES, _kind(), r, n, maxi(400, int(n["last_bid"]) + 20))
		ok(int(n["price"]) >= 600, "unter der Schmerzgrenze: %d" % n["price"])


func test_complain() -> void:
	var n: Dictionary = _buy()
	same(Haggle.complain(_kind(), n, "health", true), "HAGGLE_RIGHT", "berechtigt")
	same(n["price"], 900, "10 % billiger")
	same(n["limit"], 550, "Schmerzgrenze sinkt mit")
	same(n["patience"], 6, "kostet nichts")
	same(Haggle.complain(_kind(), n, "age", false), "HAGGLE_WRONG", "unberechtigt")
	same(n["price"], 900, "Preis bleibt")
	same(n["patience"], 4, "kostet Geduld")


func test_silence() -> void:
	var n: Dictionary = _buy()
	same(Haggle.silence(RULES, _kind(), Rng.seeded(1), n), "HAGGLE_HM_YES", "gibt nach")
	same(n["price"], 800, "halbe Lücke")
	same(Haggle.silence(RULES, _kind({"silence_percent": -500}), _never(), n), "HAGGLE_HM_NO", "wird ihm zu dumm")
	same(n["patience"], 5, "kostet Geduld")


## Zufallszustand, dessen nächster Wurf bis 100 über 5 liegt.
func _never() -> Array:
	for start: int in 100:
		if Rng.roll(Rng.seeded(start), 100) > 50:
			return Rng.seeded(start)
	return []


func test_walk() -> void:
	var n: Dictionary = _buy()
	same(Haggle.walk(RULES, _kind(), Rng.seeded(1), n), "HAGGLE_CALLBACK", "ruft zurück")
	same(n["price"], 800, "mit besserem Preis")
	same(n["status"], "open", "geht weiter")
	same(Haggle.walk(RULES, _kind(), Rng.seeded(1), n), "HAGGLE_GONE", "nur einmal")
	same(n["status"], "left", "weg")
	n = _buy()
	same(Haggle.walk(RULES, _kind({"callback_percent": 0}), Rng.seeded(1), n), "HAGGLE_GONE", "ruft nicht")


func test_patience_ends_it() -> void:
	var n: Dictionary = _buy()
	n["patience"] = 2
	Haggle.complain(_kind(), n, "age", false)
	same(n["status"], "refused", "Geduld alle")
	same(Haggle.mood(n), 0, "Laune")


func test_sell_mode_is_mirrored() -> void:
	var n: Dictionary = Haggle.open("sell", 0, 0, 1, 600, 1000, 6)
	same(Haggle.check_bid(n, 599), "bid_below_offer", "weniger als geboten")
	Haggle.bid(RULES, _kind(), Rng.seeded(1), n, 1200)
	ok(int(n["price"]) > 600 and int(n["price"]) <= 1000, "Angebot steigt: %d" % n["price"])
	same(Haggle.check_bid(n, 1200), "bid_must_fall", "gleiche Forderung")
	var before: int = n["price"]
	same(Haggle.complain(_kind(), n, "milk", true), "HAGGLE_RIGHT", "Loben")
	ok(int(n["price"]) > before, "Lob hebt das Angebot")


func test_handshake_moves_cow_and_money() -> void:
	var game: Game = new_game(8)
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 3000
	accept(game, {"farm": 0, "type": "market_day"})
	var id: int = game.state["offers"][0]["id"]
	var ask: int = game.view(0)["offers"][0]["ask"]
	accept(game, {"farm": 0, "type": "haggle_buy", "cow": id})
	accept(game, {"farm": 0, "type": "shake"})
	same(farm["money"], 3000 - ask, "bezahlt")
	same(farm["cows"][-1]["id"], id, "Kuh im Stall")
	ok(not game.state["offers"].any(func(o: Dictionary) -> bool: return o["id"] == id), "Kuh noch am Markt")
	refuse(game, {"farm": 0, "type": "shake"}, "no_negotiation")
	refuse(game, {"farm": 0, "type": "quick_sell_cow", "cow": id}, "cow_too_new")


func test_walked_away_is_over() -> void:
	var game: Game = new_game(8)
	for kind: String in game.data["traders"]:
		game.data["traders"][kind]["callback_percent"] = 0
	accept(game, {"farm": 0, "type": "market_day"})
	var id: int = game.state["offers"][0]["id"]
	accept(game, {"farm": 0, "type": "haggle_buy", "cow": id})
	accept(game, {"farm": 0, "type": "walk"})
	same(game.state["negotiation"], {}, "Verhandlung beendet")
	refuse(game, {"farm": 0, "type": "haggle_buy", "cow": id}, "trader_done")


func _seller(quirk: String) -> Game:
	var game: Game = new_game(8)
	for kind: String in game.data["traders"]:
		game.data["traders"][kind]["eye_percent"] = 0
	game.data["rules"]["haggle"]["lie_found_percent"] = 100
	game.state["farms"][0]["cows"][0]["quirks"] = [quirk]
	accept(game, {"farm": 0, "type": "market_day"})
	return game


func _market_trader(game: Game) -> int:
	for t: int in (game.state["traders"] as Array).size():
		if game.state["traders"][t]["place"] == "market":
			return t
	return -1


func test_lies_come_out() -> void:
	var game: Game = _seller("sour_milk")
	var t: int = _market_trader(game)
	var farm: Dictionary = game.state["farms"][0]
	var cow: int = farm["cows"][0]["id"]
	accept(game, {"farm": 0, "type": "haggle_sell", "cow": cow, "trader": t, "disclose": []})
	accept(game, {"farm": 0, "type": "shake"})
	var memory: int = game.state["traders"][t]["memory"][0]
	end_turns(game, 4)
	ok(int(farm["reputation"]) < 50, "Ansehen sinkt")
	ok(int(game.state["traders"][t]["memory"][0]) < memory - 20, "Händler merkt es sich")


func test_honesty_has_no_aftermath() -> void:
	var game: Game = _seller("sour_milk")
	var farm: Dictionary = game.state["farms"][0]
	accept(game, {"farm": 0, "type": "haggle_sell", "cow": farm["cows"][0]["id"], "trader": _market_trader(game), "disclose": ["sour_milk"]})
	accept(game, {"farm": 0, "type": "shake"})
	end_turns(game, 4)
	same(farm["reputation"], 50, "Ansehen bleibt")


func test_hidden_fault_brings_more_money() -> void:
	var lied: Game = _seller("sour_milk")
	var honest: Game = _seller("sour_milk")
	var t: int = _market_trader(lied)
	var cow: int = lied.state["farms"][0]["cows"][0]["id"]
	accept(lied, {"farm": 0, "type": "haggle_sell", "cow": cow, "trader": t, "disclose": []})
	accept(honest, {"farm": 0, "type": "haggle_sell", "cow": cow, "trader": t, "disclose": ["sour_milk"]})
	ok(int(lied.state["negotiation"]["price"]) > int(honest.state["negotiation"]["price"]), "Flunkern lohnt sich kurz")


func test_looks_tell_the_truth_in_ranges() -> void:
	var game: Game = new_game(8)
	var o: Dictionary = game.state["offers"][0]
	for aspect: String in Cows.ASPECTS:
		var last: int = 1 << 30
		for i: int in 6:
			Cows.look(game.data, game.state, o["cow"], o["seen"][0], aspect)
			var span: Array = o["seen"][0][aspect]
			ok(int(span[0]) <= int(o["cow"][aspect]) and int(o["cow"][aspect]) <= int(span[1]), "wahrer Wert außerhalb der Spanne")
			ok(int(span[1]) - int(span[0]) <= last, "Spanne wird breiter")
			last = int(span[1]) - int(span[0])
