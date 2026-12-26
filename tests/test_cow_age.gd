extends "res://tests/case.gd"
## Alter, Gesundheit und Pflegetage: die drei Regeln aus core/cows.gd.
## Erwartungen werden aus epoch()["rules"] berechnet, nicht fest kodiert.


## Ein alter, erwachsener Kuh-Datensatz mit einer Macke, die Pflegetage kostet.
func _adult_cow(data: Dictionary, revealed: bool, quirks: Array = []) -> Dictionary:
	var c: Dictionary = data["rules"]["cow"]
	return {"age": int(c["adult_age"]), "revealed": revealed, "quirks": quirks}


## Eine Macke mit Pflegetage-Aufschlag, falls es eine gibt.
func _quirk_with_care_extra(data: Dictionary) -> String:
	for id: String in data["quirks"]:
		if int(data["quirks"][id]["care_extra"]) > 0:
			return id
	return ""


func test_health_cap_is_100_until_old_years_and_never_below_10() -> void:
	var data: Dictionary = epoch()
	var c: Dictionary = data["rules"]["cow"]
	var old_years: int = int(c["old_years"])
	var drop: int = int(c["old_health_drop"])
	same(Cows.health_cap(data, 0), 100, "junges Kalb: 100")
	same(Cows.health_cap(data, old_years * 4), 100, "bis zum alten Jahr: 100")
	same(Cows.health_cap(data, (old_years + 1) * 4), 100 - drop, "ein Vierteljahr später: 100 minus Abzug")
	same(Cows.health_cap(data, 100), 10, "sehr alt: nie unter 10")


func test_age_milk_percent_is_zero_for_calves() -> void:
	var data: Dictionary = epoch()
	var c: Dictionary = data["rules"]["cow"]
	var adult_age: int = int(c["adult_age"])
	var peak_years: int = int(c["milk_peak_years"])
	var drop: int = int(c["milk_drop_per_year"])
	same(Cows.age_milk_percent(data, 0), 0, "Kalb: 0")
	same(Cows.age_milk_percent(data, adult_age - 1), 0, "ein Vierteljahr vor dem Erwachsenenalter: 0")
	var expected: int = clampi(100 - maxi(0, adult_age / 4 - peak_years) * drop, 10, 100)
	same(Cows.age_milk_percent(data, adult_age), expected, "Erwachsenes: Milch nach Jahren")
	same(Cows.age_milk_percent(data, 100), 10, "sehr alt: 10")


func test_care_days_counts_quirk_extra_only_when_revealed() -> void:
	var data: Dictionary = epoch()
	var c: Dictionary = data["rules"]["cow"]
	var work: int = int(data["rules"]["work"]["care"])
	var id: String = _quirk_with_care_extra(data)
	var extra: int = int(data["quirks"][id]["care_extra"])
	same(Cows.care_days(data, {"age": 0, "revealed": true, "quirks": [id]}), 0, "Kalb: 0")
	same(Cows.care_days(data, _adult_cow(data, false, [id])), work, "verborgen: nur Grundtage")
	same(Cows.care_days(data, _adult_cow(data, true, [id])), work + extra, "sichtbar: extra Pflegetage")


func test_seen_weight_rounds_to_ten() -> void:
	same(Cows.seen_weight({"weight": 174}), 170, "174 -> 170")
	same(Cows.seen_weight({"weight": 175}), 180, "175 -> 180")
	same(Cows.seen_weight({"weight": 169}), 170, "169 -> 170")
	same(Cows.seen_weight({"weight": 165}), 170, "165 -> 170")
