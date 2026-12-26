extends "res://tests/case.gd"
## Regel 13: Gründe von check_repair und before_spoil.
## "no_damage" existiert als Grund nicht und wird hier nicht getestet.

const Carpenter := preload("res://core/carpenter.gd")


## Hof ohne Gebäude-Zustand: alles gut, Geld und Tage groß genug.
func _farm(data: Dictionary) -> Dictionary:
	var out: Dictionary = {"money": 200, "days": 10, "site": "", "reputation": 50, "buildings": {}}
	for id: String in data["buildings"]:
		out["buildings"][id] = {"level": 1, "condition": 0, "wear": 300}
	return out


func test_check_repair_move_shape() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	farm["buildings"]["stable"]["condition"] = 1
	same(Carpenter.check_repair(data, farm, ["stable", "stable"]), "move_shape", "doppelter Name")
	same(Carpenter.check_repair(data, farm, ["stable", 5]), "move_shape", "kein String")


func test_check_repair_no_such_building() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	same(Carpenter.check_repair(data, farm, ["burg"]), "no_such_building", "unbekanntes Gebäude")


func test_check_repair_nothing_to_repair() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	same(Carpenter.check_repair(data, farm, ["stable"]), "nothing_to_repair", "gut")
	same(Carpenter.check_repair(data, farm, []), "nothing_to_repair", "leer")


func test_check_repair_under_scaffold() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	farm["site"] = "stable"
	farm["buildings"]["stable"]["condition"] = 1
	same(Carpenter.check_repair(data, farm, ["stable"]), "under_scaffold", "unter Gerüst")


func test_check_repair_no_money() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	farm["buildings"]["stable"]["condition"] = 2
	farm["money"] = 1
	same(Carpenter.check_repair(data, farm, ["stable"]), "no_money", "zu wenig Geld")


func test_check_repair_no_days() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	farm["buildings"]["stable"]["condition"] = 2
	farm["money"] = 200
	farm["days"] = 0
	same(Carpenter.check_repair(data, farm, ["stable"]), "no_days", "zu wenig Tage")


func test_check_repair_ok() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = _farm(data)
	farm["buildings"]["stable"]["condition"] = 2
	farm["money"] = 200
	farm["days"] = 10
	same(Carpenter.check_repair(data, farm, ["stable"]), "", "alles ok")


func test_before_spoil_permille_zero() -> void:
	ok(Carpenter.before_spoil(7, 0) == 7, "ohne Verderb")


func test_before_spoil_need_not_positive() -> void:
	ok(Carpenter.before_spoil(0, 500) == 0, "need 0")
	ok(Carpenter.before_spoil(-3, 500) == 0, "need negativ")


func test_before_spoil_rounds_up() -> void:
	var need: int = 10
	var permille: int = 100
	var n: int = Carpenter.before_spoil(need, permille)
	ok(n - n * permille / 1000 >= need, "nach dem Verderb noch genug")
	ok((n - 1) - (n - 1) * permille / 1000 < need, "eine Einheit weniger geht nicht")
