extends "res://tests/case.gd"
## Hofnamen tauschen: rename ändert das Original nicht, hash_without_names ignoriert die Namen.

const Replay := preload("res://control/replay.gd")


func test_rename_swaps_names() -> void:
	var state: Dictionary = {"farms": [{"name": "A"}, {"name": "B"}], "report": [{"args": {"farm": "A", "other": "B"}}], "sales": []}
	var renamed: Dictionary = Replay.rename(state, ["X", "Y"])
	same(renamed["farms"][0]["name"], "X", "erste Hof")
	same(renamed["farms"][1]["name"], "Y", "zweite Hof")
	same(renamed["report"][0]["args"]["farm"], "X", "farm-Argument")
	same(renamed["report"][0]["args"]["other"], "Y", "other-Argument")
	same(state["farms"][0]["name"], "A", "Original unverändert")
	same(state["farms"][1]["name"], "B", "Original unverändert")
	same(state["report"][0]["args"]["farm"], "A", "Original unverändert")
	same(state["report"][0]["args"]["other"], "B", "Original unverändert")


func test_rename_without_list_empties_names() -> void:
	var state: Dictionary = {"farms": [{"name": "A"}, {"name": "B"}], "report": [{"args": {"farm": "A", "other": "B"}}], "sales": []}
	var renamed: Dictionary = Replay.rename(state)
	same(renamed["farms"][0]["name"], "", "erste Hof")
	same(renamed["farms"][1]["name"], "", "zweite Hof")
	same(renamed["report"][0]["args"]["farm"], "", "farm-Argument")
	same(renamed["report"][0]["args"]["other"], "", "other-Argument")


func test_hash_without_names_ignores_farm_names() -> void:
	var state_a: Dictionary = {"farms": [{"name": "A"}, {"name": "B"}], "report": [{"args": {"farm": "A", "other": "B"}}], "sales": []}
	var state_b: Dictionary = {"farms": [{"name": "X"}, {"name": "Y"}], "report": [{"args": {"farm": "X", "other": "Y"}}], "sales": []}
	same(Replay.hash_without_names(state_a), Replay.hash_without_names(state_b), "gleicher Prüfwert")
