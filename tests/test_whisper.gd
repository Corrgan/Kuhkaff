extends "res://tests/case.gd"
## „Kuhflüsterer“: alle Werte genau, alle Macken als Kopie, und der niedrigste Preis.


func _cow() -> Dictionary:
	var cow: Dictionary = {"name": "Kuhtest", "age": 5, "milk": 120, "health": 80, "temper": 50, "quirks": ["kicker", "singer"]}
	return cow


func test_whisper_quirks_are_a_copy() -> void:
	var cow: Dictionary = _cow()
	var l: Dictionary = {"cow": cow, "seen": {}}
	Trade.whisper(l)
	same(l["seen"]["quirks"], ["kicker", "singer"], "Macken")
	l["seen"]["quirks"].append("nachtmaren")
	same(cow["quirks"], ["kicker", "singer"], "Kuh unverändert")
