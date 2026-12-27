extends "res://tests/case.gd"
## Familie: Helfer, Jahre und Küchenbedarf.

const Family := preload("res://core/family.gd")


func _farm(kids: Array) -> Dictionary:
	return {"kids": kids, "head": {"name": "Kopf", "female": false, "born": -40, "health": 0},
		"partner": {}, "lead": "", "people": 2, "hands": 0}


func _state(round: int) -> Dictionary:
	return {"round": round}


func test_is_grown_exactly_at_adult_rounds() -> void:
	var data: Dictionary = epoch()
	var adult: int = int(Family.rules(data)["adult_rounds"])
	var state: Dictionary = _state(100)
	var kid_exact: Dictionary = {"born": 100 - adult}
	var kid_one_short: Dictionary = {"born": 100 - adult + 1}
	ok(Family.is_grown(data, state, kid_exact), "genau bei adult_rounds Runden")
	ok(not Family.is_grown(data, state, kid_one_short), "eine Runde zu früh")


func test_helpers_only_grown_without_trade() -> void:
	var data: Dictionary = epoch()
	var adult: int = int(Family.rules(data)["adult_rounds"])
	var state: Dictionary = _state(100)
	var farm: Dictionary = _farm([
		{"id": 1, "born": 100 - adult, "learned": "smith", "trade": ""},
		{"id": 2, "born": 100 - adult, "learned": "home", "trade": "carpenter"},
		{"id": 3, "born": 100 - adult + 1, "learned": "office", "trade": ""},
		{"id": 4, "born": 100 - adult, "learned": "", "trade": ""}
	])
	same(Family.helpers(data, state, farm), ["smith", "home"], "nur erwachsene Kinder ohne Lehre")


func test_extra_days_grows_per_helper() -> void:
	var data: Dictionary = epoch()
	var adult: int = int(Family.rules(data)["adult_rounds"])
	var per: int = int(data["rules"]["work"]["days_per_person"])
	var state: Dictionary = _state(100)
	var farm_empty: Dictionary = _farm([])
	same(Family.extra_days(data, state, farm_empty), 0, "ohne Helfer keine Tage")
	var farm_one: Dictionary = _farm([{"id": 1, "born": 100 - adult, "learned": "smith", "trade": ""}])
	same(Family.extra_days(data, state, farm_one), per, "ein Helfer")
	var farm_two: Dictionary = _farm([
		{"id": 1, "born": 100 - adult, "learned": "smith", "trade": ""},
		{"id": 2, "born": 100 - adult, "learned": "home", "trade": ""}
	])
	same(Family.extra_days(data, state, farm_two), 2 * per, "zwei Helfer")
