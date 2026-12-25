extends "res://tests/case.gd"
## Kuhhandel von Hof zu Hof. Hof 0 ist am Zug, Hof 1 der Nachbar.

const Neighbours := preload("res://core/neighbours.gd")

const SELLER: int = 0
const BUYER: int = 1


func _game(quirks: Array = [], start: int = 8) -> Game:
	var game: Game = new_game(start)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 2000
	game.state["farms"][SELLER]["cows"][0]["quirks"] = quirks
	return game


func _cow(game: Game, farm: int = SELLER, i: int = 0) -> int:
	return game.state["farms"][farm]["cows"][i]["id"]


func _offer(game: Game, price: int = 600, told: Array = [], quick: bool = false) -> Dictionary:
	return {"farm": SELLER, "type": "offer_cow", "cow": _cow(game), "to": BUYER, "price": price, "disclose": told, "quick": quick}


func _ask(game: Game, price: int = 0, quick: bool = false) -> Dictionary:
	return {"farm": 0, "type": "ask_cow", "cow": _cow(game, 1), "to": 1, "price": price, "quick": quick}


func _money(game: Game) -> int:
	return game.state["farms"].reduce(func(sum: int, f: Dictionary) -> int: return sum + int(f["money"]), 0)


func _all_cows(game: Game) -> Array:
	var ids: Array = []
	for farm: Dictionary in game.state["farms"]:
		for cow: Dictionary in farm["cows"]:
			ids.append(cow["id"])
	ids.sort()
	return ids


func test_offer_to_handshake() -> void:
	var game: Game = _game()
	var id: int = _cow(game)
	var cows: Array = _all_cows(game)
	var before: int = _money(game)
	accept(game, _offer(game))
	same(game.current_farm(), BUYER, "der Nachbar antwortet")
	same(game.view(BUYER)["current"], BUYER, "auch in der Sicht")
	refuse(game, {"farm": SELLER, "type": "end_turn"}, "not_your_turn")
	refuse(game, {"farm": BUYER, "type": "end_turn"}, "negotiation_open")
	accept(game, {"farm": BUYER, "type": "bid", "amount": 400})
	same(game.current_farm(), SELLER, "jetzt wieder der Verkäufer")
	refuse(game, {"farm": SELLER, "type": "bid", "amount": 600}, "bid_must_fall")
	refuse(game, {"farm": SELLER, "type": "bid", "amount": 399}, "bid_below_offer")
	accept(game, {"farm": SELLER, "type": "bid", "amount": 500})
	refuse(game, {"farm": BUYER, "type": "bid", "amount": 400}, "bid_must_rise")
	refuse(game, {"farm": BUYER, "type": "bid", "amount": 501}, "bid_above_price")
	accept(game, {"farm": BUYER, "type": "shake"})
	same(game.state["farms"][SELLER]["money"], 2500, "Verkäufer bekommt")
	same(game.state["farms"][BUYER]["money"], 1500, "Käufer zahlt")
	same(_money(game), before, "Geld bleibt im Dorf")
	same(_all_cows(game), cows, "kein Tier doppelt, keins weg")
	same(game.state["farms"][BUYER]["cows"][-1]["id"], id, "Tier umgezogen")
	same(game.current_farm(), SELLER, "der Zug geht weiter")
	same(game.state["deal"], {}, "Verhandlung vorbei")


func test_ask_to_handshake() -> void:
	var game: Game = _game()
	var id: int = _cow(game, 1)
	accept(game, _ask(game))
	refuse(game, {"farm": 1, "type": "shake"}, "must_answer")
	refuse(game, {"farm": 1, "type": "answer_ask", "price": 0, "disclose": []}, "bad_quantity")
	refuse(game, {"farm": 1, "type": "answer_ask", "price": 500, "disclose": ["kicker"]}, "no_such_quirk")
	accept(game, {"farm": 1, "type": "answer_ask", "price": 500, "disclose": []})
	accept(game, {"farm": 0, "type": "bid", "amount": 450})
	accept(game, {"farm": 1, "type": "shake"})
	same(game.state["farms"][0]["money"], 1550, "bezahlt wird das Gebot, nicht die Forderung")
	same(game.state["farms"][0]["cows"][-1]["id"], id, "Tier umgezogen")
	refuse(game, {"farm": 0, "type": "offer_cow", "cow": id, "to": 2, "price": 900, "disclose": [], "quick": false}, "cow_too_new")
	refuse(game, {"farm": 0, "type": "quick_sell_cow", "cow": id}, "cow_too_new")


func test_neighbour_may_refuse() -> void:
	var game: Game = _game()
	accept(game, _ask(game, 300))
	accept(game, {"farm": 1, "type": "walk"})
	same(game.current_farm(), 0, "weiter geht der Zug")
	refuse(game, _ask(game, 400), "neighbour_done")
	same(game.state["farms"][0]["money"], 2000, "kostet kein Geld")


func test_quick_deal_needs_both() -> void:
	var game: Game = _game(["sour_milk"])
	refuse(game, _offer(game, 500, ["sour_milk"], true), "quick_deal")
	accept(game, _offer(game, 500, [], true))
	same(game.state["farms"][BUYER]["money"], 2000, "ohne Ja vom Nachbarn passiert nichts")
	refuse(game, {"farm": BUYER, "type": "bid", "amount": 400}, "quick_deal")
	refuse(game, {"farm": BUYER, "type": "look", "cow": _cow(game), "aspect": "age"}, "quick_deal")
	accept(game, {"farm": BUYER, "type": "shake"})
	same(game.state["farms"][BUYER]["money"], 1500, "verkauft")
	same(game.state["farms"][SELLER]["lies"], [], "ohne Auskunft auch keine Lüge")


func test_refusals() -> void:
	var game: Game = _game()
	refuse(game, _offer(game).merged({"to": 0}, true), "no_such_farm")
	refuse(game, _offer(game).merged({"to": 9}, true), "no_such_farm")
	refuse(game, _offer(game).merged({"to": -1}, true), "no_such_farm")
	refuse(game, _offer(game).merged({"cow": _cow(game, 2)}, true), "no_such_cow")
	refuse(game, _offer(game, 0), "bad_quantity")
	refuse(game, _offer(game, 9223372036854775807), "bad_quantity")
	refuse(game, _offer(game, 500, ["kicker"]), "no_such_quirk")
	refuse(game, _ask(game).merged({"cow": _cow(game, 2)}, true), "no_such_cow")
	refuse(game, _ask(game, 2001), "no_money")
	refuse(game, {"farm": 0, "type": "answer_ask", "price": 5, "disclose": []}, "no_negotiation")
	game.state["farms"][0]["cows"][0]["age"] = 3
	refuse(game, _offer(game), "cow_too_young")
	game.state["farms"][0]["cows"][0]["age"] = 20
	game.state["farms"][0]["days"] = 0
	refuse(game, _offer(game), "no_days")


func test_no_money_no_stall() -> void:
	var game: Game = _game()
	game.state["farms"][BUYER]["money"] = 100
	accept(game, _offer(game, 500))
	refuse(game, {"farm": BUYER, "type": "shake"}, "no_money")
	refuse(game, {"farm": BUYER, "type": "bid", "amount": 101}, "no_money")
	accept(game, {"farm": BUYER, "type": "walk"})
	var places: int = game.data["rules"]["neighbours"]["stall_places"]
	for who: int in [0, 1]:
		var full: Game = _game()
		var cows: Array = full.state["farms"][who]["cows"]
		while cows.size() < places:
			var more: Dictionary = cows[0].duplicate(true)
			more["id"] = 500 + cows.size()
			cows.append(more)
		refuse(full, _ask(full, 100) if who == 0 else _offer(full), "no_stall")


func test_number_of_talks_is_limited() -> void:
	var game: Game = _game()
	var most: int = game.data["rules"]["neighbours"]["deals_per_turn"]
	for i: int in most:
		accept(game, {"farm": 0, "type": "offer_cow", "cow": _cow(game), "to": i + 1, "price": 500, "disclose": [], "quick": false})
		accept(game, {"farm": i + 1, "type": "walk"})
	refuse(game, {"farm": 0, "type": "offer_cow", "cow": _cow(game), "to": most + 1, "price": 500, "disclose": [], "quick": false}, "deals_used")
	game.state["farms"][0]["deals"] = 0
	game.state["farms"][3]["visited"] = game.data["rules"]["neighbours"]["visits_per_round"]
	refuse(game, {"farm": 0, "type": "offer_cow", "cow": _cow(game), "to": 3, "price": 500, "disclose": [], "quick": false}, "neighbour_busy")


func test_patience_ends_it() -> void:
	var game: Game = _game()
	accept(game, _offer(game))
	var turns: int = 0
	while not game.state["deal"].is_empty() and turns < 50:
		accept(game, {"farm": game.current_farm(), "type": "silence"})
		turns += 1
	same(turns, int(game.data["rules"]["neighbours"]["patience"]), "irgendwann wird es dunkel")
	same(_all_cows(game).size(), 8, "Tier bleibt da")


func test_looks_are_limited_and_private() -> void:
	var game: Game = _game()
	var id: int = _cow(game)
	accept(game, _offer(game))
	for aspect: String in ["age", "milk", "health"]:
		accept(game, {"farm": BUYER, "type": "look", "cow": id, "aspect": aspect})
	refuse(game, {"farm": BUYER, "type": "look", "cow": id, "aspect": "temper"}, "no_looks")
	ok(game.view(BUYER)["deal"].has("seen"), "Käufer sieht seine Blicke")
	ok(not game.view(SELLER)["deal"].has("seen"), "Verkäufer sieht sie nicht")
	same(game.view(2)["deal"], {}, "Dritte sehen nichts")


## Der Kern der Sache: Zwei Tiere, eins gesund und eins mit verschwiegenen Macken. Solange der Käufer nicht hinguckt,
## müssen Sicht, erlaubte Züge und jede Antwort des Kerns Zeichen für Zeichen gleich sein.
func test_buyer_never_learns_the_truth() -> void:
	var good: Game = _game([])
	var bad: Game = _game(["sour_milk", "glutton"])
	bad.state["farms"][SELLER]["cows"][0].merge({"age": 48, "milk": 120, "health": 12, "temper": 3}, true)
	good.state["farms"][SELLER]["cows"][0].merge({"age": 12, "milk": 480, "health": 95, "temper": 90}, true)
	var script: Array = [
		_offer(good, 700),
		{"farm": BUYER, "type": "complain", "what": "milk"},
		{"farm": BUYER, "type": "complain", "what": "sour_milk"},
		{"farm": BUYER, "type": "bid", "amount": 300},
		{"farm": SELLER, "type": "silence"},
		{"farm": BUYER, "type": "shake"},
	]
	for move: Dictionary in script:
		var a: Dictionary = good.apply(move)
		var b: Dictionary = bad.apply(move)
		ok(a["ok"], "Zug muss gehen: %s %s" % [move, a["reason"]])
		same(Canon.to_text(b), Canon.to_text(a), "Antwort auf %s" % [move])
		same(Canon.to_text(bad.view(BUYER)), Canon.to_text(good.view(BUYER)), "Sicht des Käufers nach %s" % [move])
		same(Canon.to_text(bad.legal_moves(BUYER)), Canon.to_text(good.legal_moves(BUYER)), "erlaubte Züge nach %s" % [move])
	ok(good.state["farms"][BUYER]["cows"].size() == 3, "am Ende gekauft")


func test_complaint_needs_a_look() -> void:
	var game: Game = _game(["sour_milk"])
	var id: int = _cow(game)
	game.state["farms"][SELLER]["cows"][0]["milk"] = 100
	accept(game, _offer(game, 500))
	same(accept(game, {"farm": BUYER, "type": "complain", "what": "sour_milk"})[0]["key"], "NEAR_WRONG", "geraten zählt nicht, auch wenn es stimmt")
	accept(game, {"farm": BUYER, "type": "look", "cow": id, "aspect": "milk"})
	same(accept(game, {"farm": BUYER, "type": "complain", "what": "milk"})[0]["key"], "NEAR_RIGHT", "gesehen zählt")
	same(game.state["deal"]["price"], 450, "zehn Prozent runter")


func _sold_with(told: Array, chance: int) -> Game:
	var game: Game = _game(["sour_milk"])
	game.data["rules"]["haggle"]["lie_found_percent"] = chance
	accept(game, _offer(game, 500, told))
	accept(game, {"farm": BUYER, "type": "shake"})
	return game


func test_lie_comes_out() -> void:
	var game: Game = _sold_with([], 100)
	same(game.state["farms"][SELLER]["reputation"], 50, "noch weiß es keiner")
	end_turns(game, 4)
	same(game.state["farms"][SELLER]["reputation"], 43, "Ansehen sinkt")
	same(game.view(BUYER)["farms"][SELLER]["grudge"], -1, "der Betrogene merkt es sich")
	same(game.view(SELLER)["farms"][BUYER]["attitude"], -1, "und der Verkäufer spürt es")
	ok(game.view(2)["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_NEAR_LIE_TOLD"), "das Dorf redet")
	game = _sold_with([], 0)
	end_turns(game, 4)
	same(game.state["farms"][SELLER]["reputation"], 50, "der Betrogene schämt sich und schweigt")
	same(game.view(BUYER)["farms"][SELLER]["grudge"], -1, "gemerkt hat er es sich trotzdem")
	ok(not game.view(2)["report"].any(func(e: Dictionary) -> bool: return str(e["key"]).begins_with("CLOSE_NEAR_LIE")), "sonst weiß es keiner")


func test_honesty_and_seen_faults_have_no_aftermath() -> void:
	var game: Game = _sold_with(["sour_milk"], 100)
	end_turns(game, 4)
	same(game.state["farms"][SELLER]["reputation"], 50, "ehrlich verkauft")
	game = _game(["sour_milk"])
	accept(game, _offer(game, 500))
	game.state["deal"]["seen"]["quirks"] = ["sour_milk"]
	accept(game, {"farm": BUYER, "type": "shake"})
	same(game.state["farms"][SELLER]["lies"], [], "selbst entdeckt ist nicht untergejubelt")


func test_new_owner_gets_used_to_it() -> void:
	var game: Game = _game()
	game.state["farms"][SELLER]["cows"][0]["calved"] = true
	accept(game, _offer(game, 500))
	accept(game, {"farm": BUYER, "type": "shake"})
	var mine: Dictionary = game.view(BUYER)["me"]["cows"][-1]
	ok(not mine["revealed"] and not mine.has("value"), "noch unbekannt")
	ok(game.state["farms"][BUYER]["cows"][-1]["calved"], "ein Umzug macht aus einem Kalb im Jahr nicht zwei")
	end_turns(game, 4)
	ok(game.view(BUYER)["me"]["cows"].any(func(c: Dictionary) -> bool: return c["id"] == mine["id"] and c["revealed"]), "nach dem Abschluss bekannt")


func test_view_during_a_deal_hides_the_rest() -> void:
	var game: Game = _game(["sour_milk"])
	accept(game, _offer(game))
	var text: String = Canon.to_text(game.view(BUYER))
	for word: String in ["\"patience\"", "\"lies\"", "\"memory\"", "sour_milk"]:
		ok(not text.contains(word), "Käufer sieht " + word)


func test_save_and_replay_in_a_deal() -> void:
	var session: Session = Session.for_game(new_game(21, 6, "rule"))
	var seen: int = 0
	var twin: Game = null
	var from: int = 0
	while session.step():
		if not session.game.state["deal"].is_empty():
			seen += 1
			if seen == 9:
				var loaded: Dictionary = Game.from_json(session.game.data, session.game.to_json())
				ok(loaded["ok"], "lädt mitten im Handel: " + loaded["reason"])
				twin = loaded["game"]
				from = session.log.size()
	ok(twin != null, "kein Handel gesehen")
	for move: Dictionary in session.log.slice(from):
		twin.apply(Canon.parse(JSON.stringify(move))["value"])
	same(twin.state_hash(), session.game.state_hash(), "nach dem Laden nachgespielt")


## Über ganze Partien: Ein Handel unter Nachbarn schafft weder Geld noch Vieh, und keine Kuh steht in zwei Ställen.
func test_balance_over_whole_games() -> void:
	var deals: int = 0
	for start: int in [41, 42, 43]:
		var session: Session = Session.for_game(new_game(start, 8, "rule"))
		var game: Game = session.game
		while true:
			var in_deal: bool = not game.state["deal"].is_empty()
			var money: int = _money(game)
			var cows: Array = _all_cows(game)
			if not session.step():
				break
			if in_deal:
				same(_money(game), money, "Geld im Dorf")
				same(_all_cows(game), cows, "Tiere im Dorf")
				deals += 1 if game.state["deal"].is_empty() else 0
		var ids: Array = _all_cows(game)
		for i: int in range(1, ids.size()):
			ok(ids[i] != ids[i - 1], "Kuh doppelt")
	ok(deals > 30, "zu wenig Handel für diese Prüfung: %d" % deals)
