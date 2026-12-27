extends "res://tests/case.gd"
## Viehpreis bleibt nach Kauf in den Grenzen.

func test_cattle_price_stays_in_bounds() -> void:
	var data: Dictionary = epoch()
	var max_level: int = int(data["goods"]["cattle"]["level_max"])
	var min_level: int = int(data["goods"]["cattle"]["level_min"])
	var game: Game = new_game(1, 4, "human", data)
	for i: int in 500:
		Market.push_cattle(game.data, game.state, 1)
	same(int(game.state["market"]["cattle"]["level"]), max_level, "nach 500 Käufen: Preis am oberen Rand")
	var down: Game = new_game(1, 4, "human", data)
	for i: int in 500:
		Market.push_cattle(down.data, down.state, -1)
	same(int(down.state["market"]["cattle"]["level"]), min_level, "nach 500 Verkäufen: Preis am unteren Rand")
