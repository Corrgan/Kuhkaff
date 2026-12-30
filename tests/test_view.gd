extends "res://tests/case.gd"


## Kernprüfung: Alles Geheime wird umgeschrieben. Die Sicht von Hof 0 darf sich davon um kein Zeichen ändern.
func _scramble_secrets(state: Dictionary) -> void:
	var r: Array = Rng.seeded(4711)
	state["rng"] = Rng.seeded(1)
	state["growth"] = 1 - int(state["growth"])
	for good: String in state["market"]:
		state["market"][good]["shock"] = 55
	for o: Dictionary in state["offers"]:
		_scramble_cow(r, o["cow"])
		o["floor"] = 9
		for i: int in range(1, (o["seen"] as Array).size()):
			o["seen"][i] = {"age": [1, 2]}
	for i: int in range(1, (state["farms"] as Array).size()):
		var other: Dictionary = state["farms"][i]
		other["money"] = 77777
		other["favor"] = 3
		other["stock"]["rye"] = 555
		other["memory"][2] = -50
		other["bids"] = [1]
		other["tools"] = ["scythe"]
		other["hof_xp"] = 4321
		other["hof"] = [{"id": "hb_kin", "level": 2}]
		other["mastered"] = true
		other["nature"] = "mule"
		other["stats"]["contracts_done"] = 99
		other["lies"] = [{"farm": 0, "cow": "X", "quirk": "kicker"}]
		for cow: Dictionary in other["cows"]:
			_scramble_cow(r, cow)
	for farm: Dictionary in state["farms"]:
		for b: Dictionary in farm["buildings"].values():
			b["wear"] = 1
	for t: Dictionary in state["traders"]:
		for i: int in range(1, (t["memory"] as Array).size()):
			t["memory"][i] = -90
	for cow: Dictionary in state["farms"][0]["cows"]:
		if not cow["revealed"]:
			_scramble_cow(r, cow)


func _scramble_cow(r: Array, cow: Dictionary) -> void:
	cow["age"] = Rng.between(r, 9, 50)
	cow["milk"] = Rng.between(r, 100, 900)
	cow["health"] = Rng.between(r, 1, 100)
	cow["temper"] = Rng.between(r, 1, 100)
	cow["quirks"] = ["sour_milk", "singer"]


func _compare(game: Game, when: String) -> void:
	var twin: Game = copy_of(game)
	_scramble_secrets(twin.state)
	ok(twin.state_hash() != game.state_hash(), "nichts verändert")
	same(Canon.to_text(twin.view(0)), Canon.to_text(game.view(0)), when)


func test_view_is_blind_to_secrets() -> void:
	var game: Game = new_game(8)
	_compare(game, "Rundenanfang")
	var id: int = game.state["offers"][0]["cow"]["id"]
	accept(game, {"farm": 0, "type": "look", "cow": id})
	_compare(game, "nach genauem Hinsehen")
	game.state["farms"][0]["money"] = 5000
	accept(game, {"farm": 0, "type": "bid_cow", "cow": game.state["offers"][1]["cow"]["id"], "amount": 1})
	_compare(game, "nach einem Gegengebot")
	accept(game, {"farm": 0, "type": "buy_cows", "cows": [id]})
	_compare(game, "frisch gekauft")


func test_view_changes_do_not_reach_the_game() -> void:
	var game: Game = new_game(8)
	accept(game, {"farm": 0, "type": "look", "cow": game.state["offers"][0]["cow"]["id"]})
	accept(game, {"farm": 0, "type": "list_cow", "cow": game.state["farms"][0]["cows"][0]["id"], "price": 500, "floor": 400, "told": []})
	accept(game, {"farm": 0, "type": "list_land", "plot": game.state["farms"][0]["fields"][0]["id"], "price": 500, "floor": 400})
	var before: String = game.state_hash()
	_poison(game.view(0))
	_poison(game.view(1))
	same(game.state_hash(), before, "Sicht teilt Speicher mit dem Zustand")


func _poison(v: Variant) -> void:
	if v is Dictionary:
		for key: Variant in v.keys():
			_poison(v[key])
			v[key] = 0
	elif v is Array:
		for x: Variant in v:
			_poison(x)
		v.clear()


func test_no_secret_words() -> void:
	var game: Game = new_game(8)
	var text: String = Canon.to_text(game.view(0))
	for word: String in ["\"floor\"", "\"rng\"", "\"shock\"", "\"memory\"", "\"lies\"", "\"growth\"", "\"sales\"", "\"wear\"", "\"taker\""]:
		ok(not text.contains(word), "Sicht enthält " + word)
	ok(not game.view(1)["farms"][0].has("money"), "fremdes Geld")
	same(game.view(0)["harvest_grade"], -1, "Ernte schon im Frühling bekannt")


func test_private_news_stay_private() -> void:
	var game: Game = new_game(8)
	end_turns(game, 4)
	var mine: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["to"] == 0 or e["to"] == -1)
	same(game.view(0)["report"].size(), mine.size(), "Meldungen für Hof 0")
	ok(game.state["report"].size() > mine.size(), "Test braucht fremde Meldungen")
