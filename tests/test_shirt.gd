extends "res://tests/case.gd"
## Kleiderkaro: mehr Besitz, kleineres Kleid.


func _farm(fields: int, meadows: int, cows: int) -> Dictionary:
	return {"fields": range(fields).map(func(i: int) -> Dictionary: return {"crop": "", "plan": ""}),
		"meadows": range(meadows).map(func(i: int) -> Dictionary: return {"mowed": false}),
		"cows": range(cows).map(func(i: int) -> Dictionary: return {"id": i})}


## Leerer Hof: Tischdecke, Stufe 1.
func test_empty_farm_is_step_one() -> void:
	var data: Dictionary = epoch()
	same(Closing.shirt_check(data, _farm(0, 0, 0)), 1, "leer")


## Genau die erste Stufe: 2.
func test_exactly_first_step_is_step_two() -> void:
	var data: Dictionary = epoch()
	var w: Dictionary = data["rules"]["shirt"]
	var farm: Dictionary = _farm(int(w["steps"][0]), 0, 0)
	same(Closing.shirt_check(data, farm), 2, "genau erste Stufe")


## Sehr viel Besitz: größte Stufe plus eins.
func test_much_wealth_is_max_step() -> void:
	var data: Dictionary = epoch()
	var w: Dictionary = data["rules"]["shirt"]
	var farm: Dictionary = _farm(100, 100, 100)
	same(Closing.shirt_check(data, farm), w["steps"].size() + 1, "sehr viel Besitz")
