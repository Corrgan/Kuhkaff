extends "res://tests/case.gd"
## Kontor: Frist bei verderblicher Ware.

const Office := preload("res://core/office.gd")


func test_spoil_100_is_zero() -> void:
	var game: Game = new_game(1)
	game.state["round"] = 5
	same(Office.due_max(game.data, game.state, "milk"), 0, "Milch verdirbt in einer Runde: %d" % Office.due_max(game.data, game.state, "milk"))


func test_rye_due_max_early_and_late() -> void:
	var game: Game = new_game(1)
	game.state["round"] = 1
	same(Office.due_max(game.data, game.state, "rye"), int(game.data["rules"]["contracts"]["own_due_max"]), "früh: die volle Frist")
	game.state["round"] = int(game.state["rounds"]) - 3
	same(Office.due_max(game.data, game.state, "rye"), 2, "kurz vor Schluss: nur noch bis zur letzten Runde davor")
