extends "res://tests/case.gd"

const Chance := preload("res://core/chance.gd")


func test_trait_parts_counts_per_level() -> void:
	var data: Dictionary = {"traits": {"a": {"kind": "skill", "effects": [{"on": "bailiff", "answers": ["ham"], "value": 5}]}}}
	var farm: Dictionary = {"traits": [{"id": "a", "level": 2}]}
	same(Chance.trait_parts(data, farm, "bailiff", "ham"), [{"source": "skill", "id": "a", "value": 10}], "2 Stufen je 5")


func test_trait_parts_ignores_foreign_on_and_wrong_answer() -> void:
	var data: Dictionary = {"traits": {"a": {"kind": "skill", "effects": [{"on": "bailiff", "answers": ["ham"], "value": 5}, {"on": "other", "answers": [], "value": 5}]}}}
	var farm: Dictionary = {"traits": [{"id": "a", "level": 1}]}
	same(Chance.trait_parts(data, farm, "bailiff", "bad_year"), [], "falsche Antwort zählt nicht")
	same(Chance.trait_parts(data, farm, "bailiff", "ham"), [{"source": "skill", "id": "a", "value": 5}], "fremdes on zählt nicht")
	same(Chance.trait_parts(data, farm, "other", "ham"), [{"source": "skill", "id": "a", "value": 5}], "fremdes on gilt nur bei on")


func test_trait_parts_skips_unknown_id() -> void:
	var data: Dictionary = {"traits": {"a": {"kind": "skill", "effects": [{"on": "bailiff", "answers": [], "value": 5}]}}}
	var farm: Dictionary = {"traits": [{"id": "b", "level": 3}]}
	same(Chance.trait_parts(data, farm, "bailiff", "ham"), [], "unbekannte id wird übergangen")


func test_total_below_lo_adds_limit_part() -> void:
	var all: Array = [{"source": "reputation", "id": "", "value": 20}]
	var got: Dictionary = Chance.total(5, all, 30, 80)
	same(got["percent"], 30, "Grenze")
	same(got["parts"], [{"source": "base", "id": "", "value": 5}, {"source": "reputation", "id": "", "value": 20}, {"source": "limit", "id": "", "value": 5}], "Summe 25 unter lo=30")


func test_total_within_bounds_has_no_limit() -> void:
	var all: Array = [{"source": "reputation", "id": "", "value": 20}]
	var got: Dictionary = Chance.total(10, all, 5, 80)
	same(got["percent"], 30, "innerhalb")
	same(got["parts"], [{"source": "base", "id": "", "value": 10}, {"source": "reputation", "id": "", "value": 20}], "kein limit-Teil")
