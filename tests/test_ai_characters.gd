extends "res://tests/case.gd"
## Steht für sich: Die 48 Partien brauchen länger als alles andere aus test_ai.gd zusammen, und check.sh
## lässt jede Datei als eigenen Schritt neben den anderen laufen. Aufteilen lässt sich der Vergleich nicht,
## er gilt der Summe über alle Partien.


## Die Charaktere müssen sich im Verhalten unterscheiden, nicht nur im Namen.
func test_characters_differ() -> void:
	var sums: Dictionary = {}
	# Mit nur zwölf Partien entscheidet beim Handeln in jedem vierten Fall der Zufall.
	for start: int in range(50, 98):
		var session: Session = Session.for_game(new_game(start, 4, "rule"))
		session.run_to_end()
		for farm: Dictionary in session.game.state["farms"]:
			var s: Dictionary = sums.get_or_add(farm["character"], {"looks": 0, "bought": 0, "cows": 0, "reputation": 0})
			s["looks"] += int(farm["stats"]["looks"])
			s["bought"] += int(farm["stats"]["bought"]) + int(farm["stats"]["near_bought"]) + int(farm["stats"]["sold"]) + int(farm["stats"]["near_sold"])
			s["cows"] += (farm["cows"] as Array).size()
			s["reputation"] += int(farm["reputation"])
	ok(sums["kuhnaerrin"]["cows"] > sums["geizhals"]["cows"] * 5 / 4, "Kuhnärrin hat die meisten Kühe: %s" % [sums])
	# Gemessen über je 48 bis 96 Partien liegt das Verhältnis zwischen 1,2 und 1,43, auch ohne Änderung am Spiel. Ein Fünftel reicht als Abstand.
	ok(sums["zocker"]["bought"] > sums["geizhals"]["bought"] * 6 / 5, "Zocker handelt am meisten: %s" % [sums])
	ok(sums["aberglaeubischer"]["reputation"] > sums["zocker"]["reputation"], "Zocker flunkert, der Abergläubische nicht: %s" % [sums])
