extends "res://tests/case.gd"
## Handelsfenster: kaufen, ein Gegengebot, ansehen, verkaufen, anbieten. Hof 0 ist am Zug.

const RuleAi := preload("res://control/rule_ai.gd")
const Match := preload("res://ui/match.gd")
const Words := preload("res://ui/words.gd")


func _game(quirks: Array = [], start: int = 8) -> Game:
	var game: Game = new_game(start)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 5000
	game.state["farms"][0]["cows"][0]["quirks"] = quirks
	return game


func _money(game: Game) -> int:
	return game.state["farms"].reduce(func(sum: int, f: Dictionary) -> int: return sum + int(f["money"]), 0)


func _cows(game: Game) -> Array:
	var ids: Array = []
	for farm: Dictionary in game.state["farms"]:
		ids.append_array(farm["cows"].map(func(c: Dictionary) -> int: return c["id"]))
	ids.sort()
	return ids


func _offer(game: Game, i: int = 0) -> Dictionary:
	return game.view(game.current_farm())["offers"][i]


## Hof 0 bietet seine erste Kuh an, danach ist Hof 1 dran.
func _listed(price: int = 600, floor_: int = 500, told: Array = [], quirks: Array = []) -> Game:
	var game: Game = _game(quirks)
	accept(game, {"farm": 0, "type": "list_cow", "cow": game.state["farms"][0]["cows"][0]["id"], "price": price, "floor": floor_, "told": told})
	end_turns(game, 1)
	return game


func _from_farm(game: Game, owner: int = 0) -> Dictionary:
	return game.view(game.current_farm())["offers"].filter(func(o: Dictionary) -> bool: return int(o["owner"]) == owner)[0]


func test_buy_one_and_many() -> void:
	var game: Game = _game()
	var days: int = game.view(0)["me"]["days"]
	var a: Dictionary = _offer(game, 0)
	var b: Dictionary = _offer(game, 1)
	var c: Dictionary = _offer(game, 2)
	same(accept(game, {"farm": 0, "type": "buy_cows", "cows": [a["id"]]}).size(), 1, "ein Handschlag")
	same(game.view(0)["me"]["money"], 5000 - int(a["ask"]), "genannter Preis")
	b = game.view(0)["offers"].filter(func(o: Dictionary) -> bool: return o["id"] == b["id"])[0]
	c = game.view(0)["offers"].filter(func(o: Dictionary) -> bool: return o["id"] == c["id"])[0]
	accept(game, {"farm": 0, "type": "buy_cows", "cows": [c["id"], b["id"]]})
	same(game.view(0)["me"]["money"], 5000 - int(a["ask"]) - int(b["ask"]) - int(c["ask"]), "Summe stimmt mit der Anzeige")
	same(game.state["farms"][0]["cows"].size(), 5, "drei neue Kühe")
	same(game.view(0)["me"]["days"], days, "Handeln kostet keine Arbeitstage")
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": [a["id"]]}, "no_such_cow")


func test_buy_is_all_or_nothing() -> void:
	var game: Game = _game()
	var a: Dictionary = _offer(game, 0)
	var b: Dictionary = _offer(game, 1)
	game.state["farms"][0]["money"] = int(a["ask"]) + int(b["ask"]) - 1
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": [a["id"], b["id"]]}, "no_money")
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": [a["id"], a["id"]]}, "move_shape")
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": []}, "move_shape")
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": [float(a["id"])]}, "move_shape")
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": [game.state["farms"][1]["cows"][0]["id"]]}, "no_such_cow")
	game.state["farms"][0]["money"] += 1
	accept(game, {"farm": 0, "type": "buy_cows", "cows": [a["id"], b["id"]]})
	same(game.state["farms"][0]["money"], 0, "genau aufgegangen")


## Der geheime niedrigste Preis entscheidet auf den Pfennig genau.
func test_one_counter_bid() -> void:
	var game: Game = _game()
	var l: Dictionary = Trade.listings(game.data, game.state, 0)[0]
	var id: int = l["cow"]["id"]
	refuse(game, {"farm": 0, "type": "bid_cow", "cow": id, "amount": l["ask"]}, "bid_above_price")
	refuse(game, {"farm": 0, "type": "bid_cow", "cow": id, "amount": 0}, "bad_quantity")
	var twin: Game = copy_of(game)
	same(accept(twin, {"farm": 0, "type": "bid_cow", "cow": id, "amount": l["floor"]})[0]["key"], "BID_YES", "am niedrigsten Preis")
	same(twin.state["farms"][0]["money"], 5000 - int(l["floor"]), "gekauft zum Gebot")
	same(twin.state["farms"][0]["cows"][-1]["id"], id, "Kuh im Stall")
	same(accept(game, {"farm": 0, "type": "bid_cow", "cow": id, "amount": int(l["floor"]) - 1})[0]["key"], "BID_NO", "einen Pfennig darunter")
	same(_offer(game)["ask"], l["ask"], "genannter Preis gilt weiter")
	ok(_offer(game)["bid_done"], "Gebot ist verbraucht")
	refuse(game, {"farm": 0, "type": "bid_cow", "cow": id, "amount": int(l["ask"]) - 1}, "already_bid")
	accept(game, {"farm": 0, "type": "buy_cows", "cows": [id]})


func test_insult_ends_it_for_this_round() -> void:
	var game: Game = _game()
	var l: Dictionary = Trade.listings(game.data, game.state, 0)[0]
	var id: int = l["cow"]["id"]
	var edge: int = (int(l["floor"]) * int(game.data["rules"]["cow_trade"]["insult_percent"]) + 99) / 100
	same(accept(copy_of(game), {"farm": 0, "type": "bid_cow", "cow": id, "amount": edge})[0]["key"], "BID_NO", "gerade noch anständig")
	same(accept(game, {"farm": 0, "type": "bid_cow", "cow": id, "amount": edge - 1})[0]["key"], "BID_INSULT", "unverschämt")
	refuse(game, {"farm": 0, "type": "buy_cows", "cows": [id]}, "seller_done")
	refuse(game, {"farm": 0, "type": "bid_cow", "cow": id, "amount": int(l["ask"]) - 1}, "seller_done")
	ok(_offer(game)["blocked"], "steht in der Sicht")
	end_turns(game, 1)
	ok(not _offer(game)["blocked"], "nur für diesen Hof")
	accept(game, {"farm": 1, "type": "buy_cows", "cows": [id]})


func test_insult_line_is_data() -> void:
	var data: Dictionary = epoch()
	data["rules"]["cow_trade"]["insult_percent"] = 0
	var game: Game = new_game(8, 4, "human", data)
	same(accept(game, {"farm": 0, "type": "bid_cow", "cow": _offer(game)["id"], "amount": 1})[0]["key"], "BID_NO", "Grenze 0: nichts ist unverschämt")


func test_look_costs_a_day_and_narrows() -> void:
	var game: Game = _game()
	for o: Dictionary in game.view(0)["offers"]:
		var id: int = o["id"]
		var before: int = game.view(0)["me"]["days"]
		accept(game, {"farm": 0, "type": "look", "cow": id})
		same(game.view(0)["me"]["days"], before - 1, "ein Arbeitstag")
		var l: Dictionary = Trade.listing(game.data, game.state, 0, id)
		var now: Dictionary = Trade.known(l)
		for aspect: String in Cows.ASPECTS:
			var truth: int = l["cow"][aspect]
			ok(int(now[aspect]["from"]) <= truth and truth <= int(now[aspect]["to"]) and not now[aspect]["said"], "%s stimmt nach dem Hinsehen" % aspect)
			if o["spans"].has(aspect):
				ok(int(now[aspect]["to"]) - int(now[aspect]["from"]) < int(o["spans"][aspect]["to"]) - int(o["spans"][aspect]["from"]), aspect + " ist enger")
	game.state["farms"][0]["days"] = 0
	refuse(game, {"farm": 0, "type": "look", "cow": _offer(game)["id"]}, "no_days")


## Ohne den Zusatz „laut Verkäufer“ muss die Spanne stimmen, mit ihm darf sie auch mal nicht stimmen.
func test_spans_are_honest_unless_marked() -> void:
	var said: int = 0
	var wrong: int = 0
	for start: int in 60:
		var game: Game = new_game(start, 8)
		for l: Dictionary in Trade.listings(game.data, game.state, 0):
			for aspect: String in Cows.SHOWN:
				var s: Dictionary = l["spans"][aspect]
				var fits: bool = int(s["from"]) <= int(l["cow"][aspect]) and int(l["cow"][aspect]) <= int(s["to"])
				ok(fits or s["said"], "falsche Angabe ohne Hinweis: %s" % aspect)
				said += 1 if s["said"] else 0
				wrong += 0 if fits else 1
	ok(said > 300, "zu wenige Angaben laut Verkäufer: %d" % said)
	ok(wrong > 40, "es wird gar nicht geflunkert: %d" % wrong)


func test_selection_by_season() -> void:
	for count: int in [4, 8]:
		var game: Game = new_game(3, count)
		var sizes: Array = []
		for season: int in 4:
			to_season(game, season)
			sizes.append((game.state["offers"] as Array).size())
		ok(sizes[2] > sizes[0] and sizes[0] > sizes[1] and sizes[1] >= 2 and sizes[1] == sizes[3], "Auswahl je Jahreszeit bei %d Höfen: %s" % [count, sizes])


func test_sell_to_market() -> void:
	var game: Game = _game()
	var mine: Array = game.view(0)["me"]["cows"]
	var level: int = game.view(0)["market"]["cattle"]["level"]
	var sum: int = Trade.day_prices(game.data, game.view(0), mine).reduce(func(s: int, p: int) -> int: return s + p, 0)
	accept(game, {"farm": 0, "type": "sell_cows", "cows": mine.map(func(c: Dictionary) -> int: return c["id"])})
	same(game.view(0)["me"]["money"], 5000 + sum, "Vorschau der Bedienung stimmt")
	same(game.view(0)["me"]["cows"], [], "Stall leer")
	ok(int(game.view(0)["market"]["cattle"]["level"]) < level, "drückt den Preis")
	var id: int = _offer(game)["id"]
	accept(game, {"farm": 0, "type": "buy_cows", "cows": [id]})
	refuse(game, {"farm": 0, "type": "sell_cows", "cows": [id]}, "cow_too_new")
	refuse(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 9, "floor": 9, "told": []}, "cow_too_new")


func test_listing_rules() -> void:
	var game: Game = _game(["kicker"])
	var id: int = game.state["farms"][0]["cows"][0]["id"]
	refuse(game, {"farm": 0, "type": "unlist_cow", "cow": id}, "not_listed")
	refuse(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 500, "floor": 501, "told": []}, "floor_above_price")
	refuse(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 500, "floor": 0, "told": []}, "bad_quantity")
	refuse(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 1 << 40, "floor": 5, "told": []}, "bad_quantity")
	refuse(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 500, "floor": 400, "told": ["singer"]}, "no_such_quirk")
	refuse(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 500, "floor": 400, "told": ["kicker", "kicker"]}, "no_such_quirk")
	accept(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 500, "floor": 400, "told": ["kicker"]})
	same(game.view(0)["me"]["cows"][0]["sale"], {"price": 500, "floor": 400, "told": ["kicker"]}, "eigener Hof sieht seinen niedrigsten Preis")
	ok(game.view(0)["offers"].all(func(o: Dictionary) -> bool: return o["id"] != id), "nicht im eigenen Angebot")
	accept(game, {"farm": 0, "type": "list_cow", "cow": id, "price": 450, "floor": 450, "told": []})
	end_turns(game, 1)
	same(_from_farm(game)["ask"], 450, "Preis geändert")
	end_turns(game, 4)
	while game.current_farm() != 0:
		end_turns(game, 1)
	accept(game, {"farm": 0, "type": "unlist_cow", "cow": id})
	end_turns(game, 1)
	ok(game.view(game.current_farm())["offers"].all(func(o: Dictionary) -> bool: return o["id"] != id), "zurückgezogen")


func test_farm_sells_to_farm() -> void:
	var game: Game = _listed()
	var before: int = _money(game)
	var cows: Array = _cows(game)
	var o: Dictionary = _from_farm(game)
	same(accept(game, {"farm": 1, "type": "bid_cow", "cow": o["id"], "amount": 499})[0]["key"], "BID_NO", "unter dem niedrigsten Preis")
	end_turns(game, 1)
	same(accept(game, {"farm": 2, "type": "bid_cow", "cow": o["id"], "amount": 500})[0]["key"], "BID_YES", "am niedrigsten Preis, ohne Rückfrage")
	same(_money(game), before, "Geld wechselt nur den Besitzer")
	same(_cows(game), cows, "keine Kuh entsteht oder verschwindet")
	same(game.state["farms"][0]["money"], 5500, "Verkäufer hat sein Geld")
	same(game.state["farms"][2]["cows"][-1]["sale"], {}, "nicht mehr im Angebot")
	end_turns(game, 2)
	ok(game.view(0)["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_COW_SOLD"), "Verkäufer erfährt es beim Abschluss")
	ok(game.view(1)["report"].all(func(e: Dictionary) -> bool: return e["key"] != "CLOSE_COW_SOLD"), "andere nicht")


## Das Geld für eine Kuh kommt beim Handschlag, also vor dem Abschluss. „Vorher“ enthält es schon, und die Abrechnung zählt
## es nicht noch einmal. So wie in der Partie: verkauft im Herbst, danach holt der Vogt den Zins.
func test_sold_cow_is_not_billed_twice() -> void:
	var bills: Array = []
	for sells: bool in [false, true]:
		var game: Game = _game()
		to_season(game, Closing.AUTUMN)
		while game.current_farm() != 0:
			end_turns(game, 1)
		var match_: Match = Match.start(game.data, Session.for_game(game))
		var round_: int = game.state["round"]
		var cow: int = game.state["farms"][0]["cows"][0]["id"]
		match_.submit({"farm": 0, "type": "list_cow", "cow": cow, "price": 600, "floor": 500, "told": []})
		var before: int = game.state["farms"][0]["money"]
		while int(game.state["round"]) == round_:
			var who: int = game.current_farm()
			if sells and who != 0 and before == int(game.state["farms"][0]["money"]):
				ok(match_.submit({"farm": who, "type": "bid_cow", "cow": cow, "amount": 500})["ok"], "verkauft")
			match_.submit({"farm": who, "type": "end_turn"})
		var report: Dictionary = match_.reports[0]
		same(int(report["before"]["money"]) - before, 500 if sells else 0, "das Geld steht schon in „Vorher“")
		same(report["lines"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_COW_SOLD"), sells, "der Verkauf steht im Bericht")
		bills.append(Words.money_bill(report, game.state["farms"][0]["name"]))
	var posts: Callable = func(bill: Array) -> Array: return bill.filter(func(r: Array) -> bool: return not r[2])
	ok(not bills[0].is_empty(), "der Zins steht in der Abrechnung: %s" % [bills[0]])
	same(posts.call(bills[1]), posts.call(bills[0]), "dieselben Posten mit und ohne Verkauf")


## Wichtigste Prüfung: Der niedrigste Preis darf bei keinem anderen Hof auftauchen – nicht als Feld und nicht als Zahl.
func test_floor_stays_secret() -> void:
	var game: Game = _listed(60000, 54321)
	for i: int in [1, 2, 3]:
		ok(not Canon.to_text(game.view(i)).contains("54321"), "niedrigster Preis in der Sicht von Hof %d" % i)
		ok(not Canon.to_text(game.view(i)["offers"]).contains("floor"), "Feld floor in den Angeboten")
	for o: Dictionary in game.state["offers"]:
		o["floor"] = 98765
	for i: int in 4:
		ok(not Canon.to_text(game.view(i)).contains("98765"), "niedrigster Preis eines Händlers bei Hof %d" % i)
	var id: int = _from_farm(game)["id"]
	game.state["farms"][1]["money"] = 60000
	for amount: int in [54320, 3]:
		var events: Array = accept(copy_of(game), {"farm": 1, "type": "bid_cow", "cow": id, "amount": amount})
		ok(not Canon.to_text(events).contains("54321"), "Antwort verrät den niedrigsten Preis")
	ok(not Canon.to_text(game.legal_moves(1)).contains("54321"), "erlaubte Züge verraten ihn")
	var other: Game = copy_of(game)
	other.state["farms"][0]["cows"][0]["sale"]["floor"] = 12
	for i: int in [1, 2, 3]:
		same(Canon.to_text(other.view(i)), Canon.to_text(game.view(i)), "Sicht von Hof %d hängt am niedrigsten Preis" % i)


## Der Käufer darf vor dem Kauf nicht merken, dass etwas verschwiegen wurde.
func test_silence_is_not_visible() -> void:
	var clean: Game = _listed(600, 500, [], [])
	var hidden: Game = _listed(600, 500, [], ["kicker"])
	same(Canon.to_text(hidden.view(1)), Canon.to_text(clean.view(1)), "verschwiegene Macke sichtbar")
	var honest: Game = _listed(600, 500, ["kicker"], ["kicker"])
	same(_from_farm(honest)["told"], ["kicker"], "zugegebene Macke steht da")


func _bought(told: Array, looked: bool, found_percent: int) -> Game:
	var game: Game = _listed(600, 500, told, ["kicker"])
	game.data = game.data.duplicate(true)
	game.data["rules"]["cow_trade"]["lie_found_percent"] = found_percent
	game.data["quirks"]["kicker"]["find_percent"] = 100
	var id: int = _from_farm(game)["id"]
	if looked:
		accept(game, {"farm": 1, "type": "look", "cow": id})
		same(_from_farm(game)["found"], ["kicker"], "beim Hinsehen gefunden")
	accept(game, {"farm": 1, "type": "buy_cows", "cows": [id]})
	end_turns(game, 3)
	return game


func test_hidden_fault_has_consequences() -> void:
	var rules: Dictionary = epoch()["rules"]["cow_trade"]
	var game: Game = _bought([], false, 100)
	same(game.state["farms"][0]["reputation"], 50 - int(rules["lie_reputation"]), "Ansehen sinkt")
	ok(int(game.state["farms"][1]["memory"][0]) < -15, "Käufer merkt es sich: %s" % [game.state["farms"][1]["memory"]])
	same(game.view(1)["farms"][0]["grudge"], -1, "steht in seiner Sicht")
	ok(game.view(3)["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_LIE_TOLD"), "das Dorf redet")
	game = _bought([], false, 0)
	same(game.state["farms"][0]["reputation"], 50, "nicht herumerzählt")
	same(game.view(1)["farms"][0]["grudge"], -1, "gemerkt hat er es trotzdem")
	for honest: Game in [_bought(["kicker"], false, 100), _bought([], true, 100)]:
		same(honest.state["farms"][0]["reputation"], 50, "zugegeben oder selbst gesehen: keine Folgen")
		same(honest.view(1)["farms"][0]["grudge"], 0, "kein Groll")


func test_new_cow_is_unknown_until_closing() -> void:
	var game: Game = _game()
	var o: Dictionary = _offer(game)
	accept(game, {"farm": 0, "type": "buy_cows", "cows": [o["id"]]})
	var cow: Dictionary = game.view(0)["me"]["cows"][-1]
	ok(not cow.has("value") and not cow.has("age") and not cow.has("day_price"), "wahre Werte einer frischen Kuh sichtbar")
	same(cow["info"]["spans"], o["spans"], "aber das, was man beim Kauf wusste")
	end_turns(game, 4)
	ok(game.view(0)["me"]["cows"][-1]["revealed"], "nach einer Jahreszeit kennt man die Kuh")


func test_save_and_replay_with_listings() -> void:
	var game: Game = _listed()
	accept(game, {"farm": 1, "type": "look", "cow": _from_farm(game)["id"]})
	var got: Dictionary = Game.from_json(game.data, game.to_json())
	ok(got["ok"], "lädt nicht: " + got["reason"])
	var twin: Game = got["game"]
	for g: Game in [game, twin]:
		accept(g, {"farm": 1, "type": "bid_cow", "cow": _from_farm(g)["id"], "amount": 555})
		end_turns(g, 3)
	same(twin.state_hash(), game.state_hash(), "weiter wie vorher")
	var text: String = _listed().to_json()
	same(Game.from_json(game.data, text.replace("\"floor\":500,", ""))["reason"], "save_broken", "Angebot ohne niedrigsten Preis")


## Kauft blind alles, was er bezahlen kann, und verkauft es in der nächsten Runde wieder an den Markt.
class Flipper extends "res://control/controller.gd":
	var data: Dictionary
	var percent: int
	var most: int
	var _round: int = -1

	func _init(epoch_data: Dictionary, bid_percent: int, cows_per_round: int) -> void:
		data = epoch_data
		percent = bid_percent
		most = cows_per_round

	func next_moves(view: Dictionary) -> Array:
		var who: int = view["farm"]
		if int(view["round"]) != _round:
			_round = view["round"]
			var old: Array = view["me"]["cows"].filter(func(c: Dictionary) -> bool: return c["revealed"]).map(func(c: Dictionary) -> int: return c["id"])
			if not old.is_empty():
				return [{"farm": who, "type": "sell_cows", "cows": old}]
		if int(view["rounds"]) - int(view["round"]) > 1 and (view["me"]["cows"] as Array).size() < most:
			for o: Dictionary in view["offers"]:
				if o["blocked"] or o["bid_done"] or int(o["owner"]) >= 0:
					continue
				var amount: int = int(o["ask"]) * percent / 100
				if percent >= 100 and int(view["me"]["money"]) >= int(o["ask"]):
					return [{"farm": who, "type": "buy_cows", "cows": [o["id"]]}]
				if percent < 100 and int(view["me"]["money"]) >= amount:
					return [{"farm": who, "type": "bid_cow", "cow": o["id"], "amount": amount}]
		return [{"farm": who, "type": "end_turn"}]


## Blindes Kaufen und Weiterverkaufen darf kein Geld drucken, egal wie frech geboten wird.
func test_blind_flipping_loses_money() -> void:
	_flip(50, 0, 99)
	_flip(50, 0, 1)


## Auch nicht, wenn der Hof überall beliebt ist und jeder Händler ihm entgegenkommt.
func test_blind_flipping_loses_money_among_friends() -> void:
	_flip(100, 100, 99)
	_flip(100, 100, 1)


func _flip(reputation: int, memory: int, most: int) -> void:
	for percent: int in [100, 80, 60]:
		var spent: int = 0
		var earned: int = 0
		var traded: int = 0
		for start: int in range(200, 206):
			var game: Game = new_game(start, 4, "rule")
			var session: Session = Session.for_game(game)
			game.state["farms"][0]["cows"] = []
			game.state["farms"][0]["money"] = 200000
			session.controllers[0] = Flipper.new(game.data, percent, most)
			while not game.is_over():
				game.state["farms"][0]["reputation"] = maxi(reputation, game.state["farms"][0]["reputation"])
				for t: Dictionary in game.state["traders"]:
					t["memory"][0] = maxi(memory, t["memory"][0])
				session.step()
			var stats: Dictionary = game.state["farms"][0]["stats"]
			spent += int(stats["spent"])
			earned += int(stats["earned"])
			traded += int(stats["bought"])
		ok(traded >= 5, "bei %d %% kaum gekauft: %d" % [percent, traded])
		ok(earned < spent, "bei %d %% Gebot bleibt etwas über: %d eingenommen, %d ausgegeben, %d Kühe" % [percent, earned, spent, traded])
		print("        Blind bei %3d %% der Forderung, höchstens %d je Runde: %4d Kühe, je 100 ausgegebene Pfennig %d zurück" % [percent, most, traded, 100 * earned / maxi(1, spent)])
