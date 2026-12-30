extends "res://tests/case.gd"
## Ertrag und Reife einer selbst gebauten Nebenbei-Sache.

const Sidelines := preload("res://core/sidelines.gd")


func _data() -> Dictionary:
	return {
		"traits": {},
		"sidelines": {
			"test": {
				"income": [10, 10, 10, 10],
				"by_weather": {"summer_sun": 5},
				"bonus_with": "bonus_sideline",
				"bonus": 7,
				"after_rounds": 3
			},
			"bonus_sideline": {
				"income": [0, 0, 0, 0],
				"by_weather": {},
				"bonus_with": "",
				"bonus": 0,
				"after_rounds": 0
			}
		}
	}


func _farm(owned: Array) -> Dictionary:
	var farm: Dictionary = {"sidelines": {}, "traits": [], "hof": []}
	for id: String in owned:
		farm["sidelines"][id] = 2
	return farm


func test_yield_with_bonus() -> void:
	var data: Dictionary = _data()
	var farm: Dictionary = _farm(["test", "bonus_sideline"])
	same(Sidelines.yield_of(data, farm, "test", 0, "summer_sun"), 22, "Ertrag plus Bonus")


func test_yield_without_bonus_sideline() -> void:
	var data: Dictionary = _data()
	var farm: Dictionary = _farm(["test"])
	same(Sidelines.yield_of(data, farm, "test", 0, "summer_sun"), 15, "ohne Bonus-Sache")


func test_yield_no_bonus_if_income_zero() -> void:
	var data: Dictionary = _data()
	data["sidelines"]["test"]["income"] = [0, 0, 0, 0]
	data["sidelines"]["test"]["by_weather"] = {}
	var farm: Dictionary = _farm(["test", "bonus_sideline"])
	same(Sidelines.yield_of(data, farm, "test", 0, ""), 0, "Ertrag ohne Bonus muss > 0 sein")


func test_yield_no_bonus_if_bonus_with_empty() -> void:
	var data: Dictionary = _data()
	data["sidelines"]["test"]["bonus_with"] = ""
	var farm: Dictionary = _farm(["test", "bonus_sideline"])
	same(Sidelines.yield_of(data, farm, "test", 0, ""), 10, "Bonus-Sache fehlt")


func test_ripe_exactly_after_rounds() -> void:
	var data: Dictionary = _data()
	var state: Dictionary = {"round": 5}
	var farm: Dictionary = _farm(["test"])
	ok(Sidelines.is_ripe(data, state, farm, "test"), "genau ab after_rounds")


func test_not_ripe_before_rounds() -> void:
	var data: Dictionary = _data()
	var state: Dictionary = {"round": 4}
	var farm: Dictionary = _farm(["test"])
	ok(not Sidelines.is_ripe(data, state, farm, "test"), "vor after_rounds nicht reif")
