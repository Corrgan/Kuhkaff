extends "res://tests/case.gd"
## Regel 14, Kontor: Aufträge aus dem Dorf, von Mitspielern und für Kühe.

const Office := preload("res://core/office.gd")


func _quiet_game(start_seed: int = 1) -> Game:
	var data: Dictionary = epoch()
	data["rules"]["buildings"]["storm_percent"] = 0
	data["rules"]["cow"]["calving_percent"] = [0, 0, 0, 0]
	for good: String in ["rye", "oats", "hay"]:
		data["goods"][good]["spoil_percent"] = 0
	var game: Game = new_game(start_seed, 4, "human", data)
	game.state["contracts"] = []
	for farm: Dictionary in game.state["farms"]:
		farm["stock"] = {"rye": 60, "oats": 60, "hay": 20, "milk": 30}
		farm["money"] = 2000
	return game


## Hängt einen Zettel aus dem Dorf aus und liefert seine Nummer.
func _notice(game: Game, change: Dictionary = {}) -> int:
	var c: Dictionary = {"id": game.state["next_id"], "owner": -1, "taker": -1, "good": "rye", "qty": 12, "delivered": 0, "price": 200, "due": int(game.state["round"]) + 1, "color": "", "max_years": 0, "counts": true}
	c.merge(change, true)
	game.state["next_id"] += 1
	game.state["contracts"].append(c)
	return c["id"]


func _take(farm: int, id: int) -> Dictionary:
	return {"farm": farm, "type": "take_contract", "contract": id}


func _bring(farm: int, id: int, qty: int = 12, cow: int = 0) -> Dictionary:
	return {"farm": farm, "type": "deliver", "contract": id, "qty": qty, "cow": cow}


func _post(qty: int, price: int, due_in: int, good: String = "rye") -> Dictionary:
	return {"farm": 0, "type": "post_contract", "good": good, "qty": qty, "price": price, "due_in": due_in}


func _stats(game: Game, farm: int) -> Array:
	var s: Dictionary = game.state["farms"][farm]["stats"]
	return [s["contracts_taken"], s["contracts_done"], s["contracts_failed"]]


## Viele Jahreszeiten: drei verschiedene Zettel, 15 bis 25 Prozent über Tagespreis, Milch nur mit Frist in derselben Runde.
func test_three_notices_each_season() -> void:
	var cows: int = 0
	var goods: Dictionary = {}
	for start: int in 150:
		var game: Game = new_game(start)
		game.state["round"] = start % 40
		Office.hang_out(game.data, game.state, start % 4)
		var list: Array = game.state["contracts"]
		same(list.size(), 3, "drei Zettel")
		var kinds: Dictionary = {}
		for c: Dictionary in list:
			kinds[c["good"]] = true
			goods[c["good"]] = true
			cows += 1 if c["good"] == "cattle" else 0
			ok(int(c["due"]) >= int(game.state["round"]) and int(c["due"]) <= 39, "Frist in der Partie: %s" % c)
			ok(c["good"] != "milk" or int(c["due"]) == int(game.state["round"]), "Milch nur in derselben Jahreszeit: %s" % c)
			var exact: int = Office.day_value(game.data, game.state, c, 10000)
			ok(int(c["price"]) * 100 <= exact * 125 / 100 and (int(c["price"]) + 1) * 100 > exact * 115 / 100, "Preis 15 bis 25 Prozent über %d: %s" % [exact / 100, c])
		same(kinds.size(), 3, "drei verschiedene Waren")
	same(goods.size(), 5, "alles kommt vor")
	ok(cows > 10 and cows < 100, "ab und zu eine Kuh: %d von 150 Jahreszeiten" % cows)


func test_old_notices_come_down() -> void:
	var game: Game = _quiet_game()
	var stale: int = _notice(game, {"due": 9})
	var kept: int = _notice(game, {"due": 9})
	accept(game, _take(0, kept))
	end_turns(game, 4)
	ok(Office.find(game.state, stale).is_empty(), "keiner wollte ihn, also ab")
	ok(not Office.find(game.state, kept).is_empty(), "angenommen bleibt angenommen")
	same(game.view(1)["office"]["notices"].size(), 3, "drei neue")


func test_deliver_in_time() -> void:
	var game: Game = _quiet_game()
	var id: int = _notice(game)
	refuse(game, _bring(0, id), "no_such_contract")
	accept(game, _take(0, id))
	same(game.view(0)["office"]["held"][0]["delivered"], 0, "noch nichts geliefert")
	var farm: Dictionary = game.state["farms"][0]
	farm["stock"]["rye"] = 11
	refuse(game, _bring(0, id), "no_stock")
	refuse(game, _bring(0, id, 1, 5), "move_shape")
	farm["stock"]["rye"] = 12
	accept(game, _bring(0, id))
	same([farm["stock"]["rye"], farm["money"], farm["reputation"]], [0, 2200, 52], "Ware weg, Geld da, 2 Ansehen")
	same(_stats(game, 0), [1, 1, 0], "Zähler")
	refuse(game, _bring(0, id), "no_such_contract")
	same([game.view(0)["office"]["done"], game.view(0)["office"]["failed"]], [1, 0], "Zähler in der Sicht")


## In Teilen: Geld, Ansehen und Zähler kommen genau einmal, mit dem letzten Stück.
func test_deliver_in_parts() -> void:
	var game: Game = _quiet_game()
	var id: int = _notice(game)
	accept(game, _take(0, id))
	var farm: Dictionary = game.state["farms"][0]
	farm["stock"]["rye"] = 20
	refuse(game, _bring(0, id, 0), "bad_quantity")
	refuse(game, _bring(0, id, -3), "bad_quantity")
	refuse(game, _bring(0, id, 13), "more_than_open")
	same(accept(game, _bring(0, id, 5)), [{"key": "CONTRACT_PART", "args": {"money": 200, "season": "SEASON_1", "n": 5, "good": "GOOD_RYE", "unit": "UNIT_RYE", "rest": 7}}], "Meldung")
	same([farm["stock"]["rye"], farm["money"], farm["reputation"], _stats(game, 0)], [15, 2000, 50, [1, 0, 0]], "erster Teil: nur die Ware ist weg")
	var held: Dictionary = game.view(0)["office"]["held"][0]
	same([held["qty"], held["delivered"], held["open"], held["qty_max"], held["reason"]], [12, 5, 7, 7, ""], "Sicht")
	refuse(game, _bring(0, id, 8), "more_than_open")
	accept(game, _bring(0, id, 6))
	same([farm["money"], farm["reputation"]], [2000, 50], "eins fehlt noch, also noch kein Geld")
	accept(game, _bring(0, id, 1))
	same([farm["stock"]["rye"], farm["money"], farm["reputation"], _stats(game, 0)], [8, 2200, 52, [1, 1, 0]], "alles da")
	refuse(game, _bring(0, id, 1), "no_such_contract")


func test_parts_are_lost_when_late() -> void:
	var game: Game = _quiet_game()
	var id: int = _notice(game, {"due": 0})
	accept(game, _take(0, id))
	accept(game, _bring(0, id, 11))
	var farm: Dictionary = game.state["farms"][0]
	Closing.close_round(game.data, game.state)
	# 60 Roggen, 11 geliefert, 6 gegessen.
	same([farm["stock"]["rye"], farm["money"], farm["reputation"], _stats(game, 0)], [43, 2000, 46, [1, 0, 1]], "Ware weg, kein Geld, 4 Ansehen weniger")
	var lost: Array = game.view(0)["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_CONTRACT_LOST")
	same(lost.map(func(e: Dictionary) -> int: return e["args"]["n"]), [11], "steht im Bericht")


## Der Zettel eines Hofs: Die Teile liegen im Kontor. Er bekommt sie erst, wenn alles da ist, und bei geplatztem Auftrag nur sein Geld.
func test_parts_for_a_neighbour() -> void:
	for whole: bool in [false, true]:
		var game: Game = _quiet_game()
		accept(game, _post(10, 150, 0))
		var id: int = game.state["contracts"][0]["id"]
		end_turns(game, 1)
		accept(game, _take(1, id))
		accept(game, _bring(1, id, 4))
		same(game.state["farms"][0]["stock"]["rye"], 60, "noch nichts angekommen")
		if whole:
			accept(game, _bring(1, id, 6))
			same([game.state["farms"][0]["stock"]["rye"], game.state["farms"][1]["money"]], [70, 2150], "alles auf einmal da")
		Closing.close_round(game.data, game.state)
		same([game.state["farms"][0]["stock"]["rye"], game.state["farms"][0]["money"]], [64, 1850] if whole else [54, 2000], "nach dem Abschluss, 6 gegessen")


func test_save_with_part_delivered() -> void:
	var game: Game = _quiet_game()
	var id: int = _notice(game)
	accept(game, _take(0, id))
	accept(game, _bring(0, id, 5))
	var loaded: Dictionary = Game.from_json(game.data, game.to_json())
	ok(loaded["ok"], "lädt nicht: " + loaded["reason"])
	for g: Game in [game, loaded["game"]]:
		same(Office.find(g.state, id)["delivered"], 5, "Teilmenge ist noch da")
		end_turns(g, 4)
		while g.current_farm() != 0:
			end_turns(g, 1)
		refuse(g, _bring(0, id, 8), "more_than_open")
		accept(g, _bring(0, id, 7))
		same(_stats(g, 0), [1, 1, 0], "erfüllt")
	same(loaded["game"].state_hash(), game.state_hash(), "gleicher Verlauf")


## Der Computerspieler bringt einen Teil nur, wenn der Rest wohl noch kommt.
func test_ai_brings_parts_only_if_sure() -> void:
	for row: Array in [[0, 0, false], [5000, 0, true], [0, 2, true]]:
		var game: Game = _quiet_game()
		to_season(game, Closing.SUMMER)
		game.state["contracts"] = []
		game.state["harvest_grade"] = 1
		accept(game, _take(game.current_farm(), _notice(game)))
		var who: int = game.current_farm()
		var farm: Dictionary = game.state["farms"][who]
		farm["money"] = row[0]
		farm["stock"]["rye"] = 5
		for i: int in 6:
			farm["fields"][i] = Closing.new_field(60)
			farm["fields"][i]["crop"] = "rye"
			farm["fields"][i]["harvested"] = i < int(row[1])
		var ai := preload("res://control/rule_ai.gd").new(game.data, game.data["characters"]["zocker"])
		var plan: Dictionary = ai._part_plan(game.view(who), game.view(who)["office"]["held"][0])
		same(not plan.is_empty(), row[2], "Geld %d, geerntete Felder %d" % [row[0], row[1]])
		if not plan.is_empty():
			same(accept(game, plan["moves"][0])[0]["key"], "CONTRACT_PART", "Zug gilt")


## Frist nächste Runde: Diese und nächste Runde zählt noch, danach ist er geplatzt.
func test_late_means_burst() -> void:
	for late: bool in [false, true]:
		var game: Game = _quiet_game()
		var id: int = _notice(game)
		accept(game, _take(0, id))
		end_turns(game, 4)
		var farm: Dictionary = game.state["farms"][0]
		same(farm["reputation"], 50, "Frist läuft noch")
		while game.current_farm() != 0:
			end_turns(game, 1)
		if not late:
			accept(game, _bring(0, id))
			same(farm["reputation"], 52, "am letzten Tag ist pünktlich")
			continue
		farm["corvee"] = "work"
		Closing.close_round(game.data, game.state)
		same(farm["reputation"], 46, "geplatzt kostet 4 Ansehen")
		same(_stats(game, 0), [1, 0, 1], "Zähler")
		ok(game.view(0)["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_CONTRACT_FAILED"), "wird gemeldet")
		ok(not game.view(1)["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_CONTRACT_FAILED"), "aber nur dem Hof")


func test_only_two_at_a_time() -> void:
	var game: Game = _quiet_game()
	var ids: Array = [_notice(game), _notice(game), _notice(game)]
	accept(game, _take(0, ids[0]))
	accept(game, _take(0, ids[1]))
	refuse(game, _take(0, ids[2]), "contracts_full")
	accept(game, _bring(0, ids[0]))
	accept(game, _take(0, ids[2]))


func test_first_come_first_served() -> void:
	var game: Game = _quiet_game()
	var id: int = _notice(game, {"due": 5})
	ok(game.view(1)["office"]["notices"].any(func(c: Dictionary) -> bool: return c["id"] == id), "alle sehen denselben Zettel")
	accept(game, _take(0, id))
	refuse(game, _take(0, id), "contract_taken")
	end_turns(game, 1)
	refuse(game, _take(1, id), "contract_taken")
	refuse(game, _bring(1, id, 10), "no_such_contract")
	ok(not game.view(1)["office"]["notices"].any(func(c: Dictionary) -> bool: return c["id"] == id), "hängt nicht mehr")
	refuse(game, _take(1, 987654), "no_such_contract")


func test_cow_must_fit() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	var id: int = _notice(game, {"good": "cattle", "qty": 1, "price": 500, "color": "COLOR_RED", "max_years": 5})
	accept(game, _take(0, id))
	var cow: Dictionary = farm["cows"][0]
	refuse(game, _bring(0, id, 1), "no_such_cow")
	refuse(game, _bring(0, id, 2, cow["id"]), "more_than_open")
	refuse(game, _bring(0, id, 1, game.state["farms"][1]["cows"][0]["id"]), "no_such_cow")
	for row: Array in [["COLOR_BLACK", 16, "wrong_cow"], ["COLOR_RED", 24, "wrong_cow"], ["COLOR_RED", 4, "wrong_cow"]]:
		cow["color"] = row[0]
		cow["age"] = row[1]
		refuse(game, _bring(0, id, 1, cow["id"]), row[2])
	cow["age"] = 23
	cow["revealed"] = false
	refuse(game, _bring(0, id, 1, cow["id"]), "cow_too_new")
	cow["revealed"] = true
	var shown: Dictionary = game.view(0)["office"]["held"][0]
	same([shown["reason"], shown["cows"]], ["", [cow["id"]]], "Sicht nennt die passende Kuh")
	accept(game, _bring(0, id, 1, cow["id"]))
	same([(farm["cows"] as Array).size(), farm["money"], farm["reputation"]], [1, 2500, 52], "Kuh weg, Geld da")


func test_own_notice_and_deposit() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 199
	refuse(game, _post(10, 200, 1), "no_money")
	refuse(game, _post(0, 100, 1), "bad_quantity")
	refuse(game, _post(10, 0, 1), "bad_quantity")
	refuse(game, _post(10, 100, -1), "bad_due")
	refuse(game, _post(10, 100, 4), "bad_due")
	refuse(game, _post(10, 100, 1, "cattle"), "no_such_good")
	refuse(game, _post(10, 100, 1, "milk"), "goods_spoil")
	refuse(game, {"farm": 0, "type": "withdraw_contract"}, "no_such_contract")
	var worth: int = Closing.wealth(game.data, game.state, farm)
	accept(game, _post(10, 150, 1))
	same(farm["money"], 49, "Geld ist hinterlegt")
	same(Closing.wealth(game.data, game.state, farm), worth, "zählt aber weiter zum Vermögen")
	refuse(game, _post(10, 10, 1), "notice_up")
	refuse(game, _take(0, game.state["contracts"][0]["id"]), "own_contract")
	accept(game, {"farm": 0, "type": "withdraw_contract"})
	same([farm["money"], game.state["contracts"]], [199, []], "abgenommen, Geld zurück")
	accept(game, _post(10, 100, 0, "milk"))


func test_neighbour_serves_the_notice() -> void:
	var game: Game = _quiet_game()
	accept(game, _post(10, 150, 1))
	var id: int = game.state["contracts"][0]["id"]
	end_turns(game, 1)
	same(game.view(1)["office"]["notices"][0]["owner"], 0, "man sieht, von wem er ist")
	accept(game, _take(1, id))
	same(game.view(0)["office"]["own"]["reason"], "contract_taken", "zurückziehen geht nicht mehr")
	accept(game, _bring(1, id, 10))
	same([game.state["farms"][0]["stock"]["rye"], game.state["farms"][0]["money"]], [70, 1850], "Ware ist da, Geld ist weg")
	same([game.state["farms"][1]["stock"]["rye"], game.state["farms"][1]["money"], game.state["farms"][1]["reputation"]], [50, 2150, 52], "Lieferant")
	same(game.state["farms"][1]["stats"]["contracts_near"], 1, "für einen Hof geliefert, eigens gezählt")
	end_turns(game, 3)
	ok(game.view(0)["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_NOTICE_SERVED"), "steht im Bericht")


## Zettel über ein Butterbrot: Das Geld fließt, Ansehen gibt es dafür nicht. Platzen kostet trotzdem.
func test_tiny_notice_brings_no_fame() -> void:
	for keep: bool in [true, false]:
		var game: Game = _quiet_game()
		game.state["market"]["rye"]["level"] = 10000
		accept(game, _post(1, 1, 0))
		var id: int = game.state["contracts"][0]["id"]
		end_turns(game, 1)
		same(game.view(1)["office"]["notices"][0]["counts"], false, "steht am Zettel")
		accept(game, _take(1, id))
		if keep:
			accept(game, _bring(1, id, 1))
			same([game.state["farms"][1]["money"], game.state["farms"][1]["reputation"]], [2001, 50], "Geld ja, Ansehen nein")
		else:
			Closing.close_round(game.data, game.state)
			same(game.state["farms"][1]["reputation"], 46, "geplatzt ist geplatzt")


func test_deposit_comes_back() -> void:
	for taken: bool in [false, true]:
		var game: Game = _quiet_game()
		var data: Dictionary = game.data
		accept(game, _post(10, 150, 0))
		if taken:
			end_turns(game, 1)
			accept(game, _take(1, game.state["contracts"][0]["id"]))
		Closing.close_round(data, game.state)
		same(game.state["farms"][0]["money"], 2000, "Geld zurück, angenommen: %s" % taken)
		same(game.state["farms"][1]["reputation"], 46 if taken else 50, "wer zugesagt hat, büßt")
		same(game.state["contracts"], [], "Zettel ist ab")


func _ruin(game: Game, farm: int) -> void:
	var f: Dictionary = game.state["farms"][farm]
	f["bust"] = 2
	f["money"] = -5000
	f["stock"] = {"rye": 6, "oats": 0, "hay": 0, "milk": 0}


func test_farm_falls_with_open_contract() -> void:
	var game: Game = _quiet_game()
	accept(game, _post(10, 150, 3))
	var id: int = game.state["contracts"][0]["id"]
	end_turns(game, 1)
	accept(game, _take(1, id))
	_ruin(game, 1)
	Closing.close_round(game.data, game.state)
	ok(not game.state["farms"][1]["alive"], "Hof 1 ist weg")
	same(game.state["contracts"], [], "sein Auftrag auch")
	same(game.state["farms"][0]["money"], 2000, "Hof 0 bekommt sein Geld zurück")
	same(_stats(game, 1), [1, 0, 1], "zählt als geplatzt")


func test_poster_falls() -> void:
	for taken: bool in [false, true]:
		var game: Game = _quiet_game()
		accept(game, _post(10, 150, 3))
		var id: int = game.state["contracts"][0]["id"]
		end_turns(game, 1)
		if taken:
			accept(game, _take(1, id))
		_ruin(game, 0)
		Closing.close_round(game.data, game.state)
		ok(not game.state["farms"][0]["alive"], "Hof 0 ist weg")
		same((game.state["contracts"] as Array).size(), 1 if taken else 0, "angenommen gilt weiter, sonst kommt er ab")
		if taken:
			game.state["round"] += 1
			Closing.start_round(game.data, game.state)
			while game.current_farm() != 1:
				end_turns(game, 1)
			var before: int = game.state["farms"][1]["money"]
			accept(game, _bring(1, id, 10))
			same(game.state["farms"][1]["money"], before + 150, "das Geld lag im Kontor")


## Sonst ließe sich vor der Pleite Geld im Kontor verstecken.
func test_no_hiding_money_from_ruin() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	accept(game, _post(10, 2000, 3))
	farm["stock"] = {"rye": 6, "oats": 0, "hay": 0, "milk": 0}
	farm["money"] = -100
	Closing.close_round(game.data, game.state)
	same([farm["bust"], farm["money"], game.state["contracts"]], [0, 1900, []], "erst kommt der Zettel ab")


func test_save_with_contracts() -> void:
	var game: Game = new_game(12)
	for farm: Dictionary in game.state["farms"]:
		farm["stock"]["rye"] = 80
	accept(game, _post(10, 150, 3))
	accept(game, _take(0, game.view(0)["office"]["notices"][0]["id"]))
	var loaded: Dictionary = Game.from_json(game.data, game.to_json())
	ok(loaded["ok"], "lädt nicht: " + loaded["reason"])
	for g: Game in [game, loaded["game"]]:
		end_turns(g, 13)
	same(loaded["game"].state_hash(), game.state_hash(), "gleicher Verlauf")


func test_broken_town_in_saves() -> void:
	var game: Game = new_game(12)
	accept(game, _post(10, 150, 3))
	for change: Callable in [
			func(s: Dictionary) -> void: s["contracts"][0]["taker"] = 9,
			func(s: Dictionary) -> void: s["contracts"][0]["good"] = "gold",
			func(s: Dictionary) -> void: s["contracts"][0].erase("due"),
			func(s: Dictionary) -> void: s["contracts"][0]["delivered"] = 999,
			func(s: Dictionary) -> void: s["farms"][0]["tools"] = ["pferd"],
			func(s: Dictionary) -> void: s["farms"][0]["buildings"]["barn"]["level"] = 7,
			func(s: Dictionary) -> void: s["farms"][0]["buildings"]["barn"]["condition"] = 4,
			func(s: Dictionary) -> void: s["farms"][0]["buildings"].erase("barn"),
			func(s: Dictionary) -> void: s["farms"][0]["site"] = "burg"]:
		var state: Dictionary = game.state.duplicate(true)
		change.call(state)
		same(Game.from_json(game.data, Canon.to_text(state))["reason"], "save_broken", "kaputter Stand")
	var old: Dictionary = game.state.duplicate(true)
	old["format"] = 5
	old.erase("contracts")
	same(Game.from_json(game.data, Canon.to_text(old))["reason"], "save_format", "alter Spielstand wird abgelehnt")


func test_pull_when_broke() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 0
	var id: int = _notice(game, {"owner": 0, "taker": -1, "price": 100})
	var out: Array = Office.pull_when_broke(game.state, 0)
	ok(Office.find(game.state, id).is_empty(), "eigener Zettel verschwindet")
	same(out[0]["key"], "CLOSE_NOTICE_BACK", "Rückgabe hat CLOSE_NOTICE_BACK")
	var taken: Game = _quiet_game()
	_notice(taken, {"owner": 0, "taker": 1, "price": 100})
	ok(Office.pull_when_broke(taken.state, 0).is_empty(), "angenommener Zettel: nichts")
	var no_notice: Game = _quiet_game()
	ok(Office.pull_when_broke(no_notice.state, 0).is_empty(), "kein Zettel: nichts")
