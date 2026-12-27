extends "res://tests/case.gd"
## Gedächtnisgrenzen und Stimmung: Trade.remember klemmt auf -100..100, Trade.feeling mappt die Grenzen.

func test_remember_bounds() -> void:
	var who: Dictionary = {"memory": [0, 0]}
	Trade.remember(who, 0, 250)
	same(who["memory"][0], 100, "oben geklemmt")
	Trade.remember(who, 0, -250)
	same(who["memory"][0], -100, "unten geklemmt")
	Trade.remember(who, 1, 7)
	same(who["memory"][1], 7, "im Bereich bleibt")


func test_feeling_boundaries() -> void:
	same(Trade.feeling(-16), -1, "unter -15")
	same(Trade.feeling(-15), 0, "Grenze -15")
	same(Trade.feeling(8), 0, "Grenze 8")
	same(Trade.feeling(9), 1, "über 8")
