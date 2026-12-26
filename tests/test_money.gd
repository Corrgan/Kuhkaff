extends "res://tests/case.gd"

const Texts := preload("res://io/texts.gd")

var _epoch: Dictionary = epoch()


func test_money() -> void:
	same(Texts.money(5), Texts.say("MONEY_PFENNIG", {"p": 5}), "5 Pfennig")
	same(Texts.money(24), Texts.say("MONEY_GROSCHEN", {"g": 2}), "24 Pfennig")
	ok(Texts.money(-30).begins_with("-"), "minus 30 Pfennig beginnt mit -")
	same(Texts.money(-30).substr(1), Texts.money(30), "minus 30 Pfennig gleich 30 Pfennig")
