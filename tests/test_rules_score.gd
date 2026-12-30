extends "res://tests/case.gd"
## Regel 11 und was ins Vermögen zählt.


func _data() -> Dictionary:
	var data: Dictionary = epoch()
	data["rules"]["score"].merge({"stock_percent": 80, "plot_value": 100, "reputation_value": 10, "breeder_cows": 6}, true)
	data["species"]["cow"].merge({"adult_age": 8, "useful_years": 13, "horizon_max": 7, "meat_per_10kg": 14, "perf_value_permille": 300}, true)
	return data


func _cow(game: Game, milk: int) -> Dictionary:
	var cow: Dictionary = (game.state["farms"][0]["cows"][0] as Dictionary).duplicate(true)
	cow.merge({"age": 16, "weight": 170, "milk": milk, "health": 100, "temper": 50, "quirks": []}, true)
	return cow


## Hofwertung ist Vermögen und Ansehen, reichster Bauer nur Vermögen.
func test_estate_counts_reputation() -> void:
	var game: Game = new_game(1, 4, "human", _data())
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 1000
	farm["cows"] = []
	farm["stock"] = {"rye": 0, "oats": 0, "hay": 0, "milk": 0}
	for row: Array in [[0, 1800], [50, 2300], [100, 2800]]:
		farm["reputation"] = row[0]
		game.state["goal"] = {"type": "estate", "target": 0}
		same(Closing.score(game.data, game.state, farm), row[1], "Geld 1000, 8 Stück Land zu 100, Ansehen %d zu 10" % row[0])
		game.state["goal"] = {"type": "richest", "target": 0}
		same(Closing.score(game.data, game.state, farm), 1800, "reichster Bauer")


## Bester Züchter: nur die sechs besten Tiere.
func test_breeder_counts_the_best_six() -> void:
	var game: Game = new_game(1, 4, "human", _data())
	game.state["goal"] = {"type": "breeder", "target": 0}
	var farm: Dictionary = game.state["farms"][0]
	# Je Kuh: Fleisch 238 + Milch 840 = 1078 Pfennig = 89 Groschen. Die schwache: 238 + 420 = 658 = 54 Groschen.
	var herd: Array = [_cow(game, 200), _cow(game, 200)]
	for i: int in 6:
		herd.append(_cow(game, 400))
	farm["cows"] = herd
	same(Closing.score(game.data, game.state, farm), 534, "8 Kühe, 6 zählen")
	farm["cows"] = herd.slice(0, 3)
	same(Closing.score(game.data, game.state, farm), 54 + 54 + 89, "weniger als 6: alle")


## Ausrüstung und Ausbau zählen nicht zum Vermögen.
func test_tools_and_buildings_are_not_wealth() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 2000
	var before: int = Closing.wealth(game.data, game.state, farm)
	accept(game, {"farm": 0, "type": "buy_tool", "tool": "plough"})
	accept(game, {"farm": 0, "type": "build", "building": "hayloft"})
	same(Closing.wealth(game.data, game.state, farm), before - 216 - 180, "nur das Geld ist weg")
