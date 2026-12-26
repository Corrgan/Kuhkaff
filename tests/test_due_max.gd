extends "res://tests/case.gd"
## Kontor: Frist bei verderblicher Ware.

const Office := preload("res://core/office.gd")


func test_spoil_100_is_zero() -> void:
	var game: Game = new_game(1)
	game.state["round"] = 5
	same(Office.due_max(game.data, game.state, "milk"), 0, "Milch verdirbt in einer Runde: %d" % Office.due_max(game.data, game.state, "milk"))


func test_rye_due_max_is_capped() -> void:
	var game: Game = new_game(1)
	game.state["round"] = 10
	var cap: int = mini(int(game.data["rules"]["contracts"]["own_due_max"]), int(game.state["rounds"]) - 1 - int(game.state["round"]))
	var due: int = Office.due_max(game.data, game.state, "rye")
	ok(due <= cap, "Roggen-Frist höchstens %d, bekommen %d" % [cap, due])
