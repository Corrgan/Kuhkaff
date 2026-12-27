extends "res://tests/case.gd"
## Regel 13, Schmied: freie Ernte und angefangener Arbeitsgang.

const Smith := preload("res://core/smith.gd")


func test_no_work_left_is_zeros() -> void:
	var data: Dictionary = epoch()
	same(Smith.no_work_left(), {"sow": 0, "harvest": 0, "mow": 0, "manure": 0}, "alle Nullen")


func test_days_are_zero_for_free_harvest_and_partial_work() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	var data: Dictionary = epoch()
	farm["free_harvest"] = true
	same(Smith.days(data, farm, "harvest"), 0, "freie Ernte")
	farm["free_harvest"] = false
	farm["work_left"]["mow"] = 1
	same(Smith.days(data, farm, "mow"), 0, "angefangener Arbeitsgang")


func test_spend_free_harvest_changes_nothing() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	var data: Dictionary = epoch()
	farm["free_harvest"] = true
	farm["days"] = 5
	farm["work_left"]["harvest"] = 2
	var before_days: int = farm["days"]
	var before_work_left: int = farm["work_left"]["harvest"]
	Smith.spend(data, farm, "harvest")
	same(farm["days"], before_days, "Tage unverändert")
	same(farm["work_left"]["harvest"], before_work_left, "work_left unverändert")


func test_spend_with_partial_work_only_decrements_work_left() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	var data: Dictionary = epoch()
	farm["days"] = 5
	farm["work_left"]["mow"] = 2
	Smith.spend(data, farm, "mow")
	same(farm["days"], 5, "Tage unverändert")
	same(farm["work_left"]["mow"], 1, "nur work_left sinkt")
