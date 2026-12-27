extends "res://tests/case.gd"

const View := preload("res://core/view.gd")


func test_own_cow_unrevealed_hides_milk_quirks_value() -> void:
	var game: Game = new_game()
	var cow: Dictionary = game.state["farms"][0]["cows"][0].duplicate(true)
	cow["revealed"] = false
	var out: Dictionary = View.own_cow(game.data, game.state, cow)
	ok(not out.has("milk"), "kein Milch")
	ok(not out.has("quirks"), "keine Quirks")
	ok(not out.has("value"), "kein Wert")
	ok(out.has("info"), "info vorhanden")
	same(out["weight"], Cows.seen_weight(cow), "Gewicht geschätzt")


func test_own_cow_revealed_shows_milk_quirks_value() -> void:
	var game: Game = new_game()
	var cow: Dictionary = game.state["farms"][0]["cows"][0].duplicate(true)
	var out: Dictionary = View.own_cow(game.data, game.state, cow)
	ok(out.has("milk"), "Milch")
	ok(out.has("quirks"), "Quirks")
	ok(out.has("value"), "Wert")
	same(out["weight"], cow["weight"], "Gewicht")
