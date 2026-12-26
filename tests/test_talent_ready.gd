extends "res://tests/case.gd"
## Meisterstücke bereit und Ruf: check_ready und keep_reputation.

const Talents := preload("res://core/talents.gd")


func _game(start: int = 1) -> Game:
	var game: Game = new_game(start)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 100000
		farm["stock"]["rye"] = 100
	return game


func _me(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _give(farm: Dictionary, ids: Array, n: int = 1) -> void:
	for id: String in ids:
		farm["traits"].append({"id": id, "level": n})


func test_check_ready_unknown_id() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	same(Talents.check_ready(data, farm, "no_such_talent", Closing.SUMMER), "no_such_talent", "unbekanntes Talent")


func test_check_ready_not_learned() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	same(Talents.check_ready(data, farm, "all_hands", Closing.SUMMER), "not_learned", "unerlerntes Meisterstück")


func test_check_ready_used_this_year() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	_give(farm, ["all_hands"], 1)
	farm["used"] = ["all_hands"]
	same(Talents.check_ready(data, farm, "all_hands", Closing.SUMMER), "used_this_year", "schon dieses Jahr benutzt")


func test_check_ready_wrong_season() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	_give(farm, ["all_hands"], 1)
	same(Talents.check_ready(data, farm, "all_hands", Closing.SPRING), "wrong_season", "Ernte nur im Sommer")


func test_check_ready_ready() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	_give(farm, ["all_hands"], 1)
	same(Talents.check_ready(data, farm, "all_hands", Closing.SUMMER), "", "bereit im Sommer")


func test_keep_reputation_raises_to_floor() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	_give(farm, ["village_greatness"], 1)
	farm["reputation"] = 45
	Talents.keep_reputation(data, farm)
	same(farm["reputation"], 50, "Dorfgröße: nie unter 50")


func test_keep_reputation_never_lowers() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	_give(farm, ["village_greatness"], 1)
	farm["reputation"] = 80
	Talents.keep_reputation(data, farm)
	same(farm["reputation"], 80, "Ruf bleibt")


func test_keep_reputation_without_talent() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _me(_game())
	farm["reputation"] = 30
	Talents.keep_reputation(data, farm)
	same(farm["reputation"], 30, "ohne Talent unverändert")
