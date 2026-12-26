extends "res://tests/case.gd"
## Saat, Essen und Heu: was liegen bleiben soll. Prüffall: Frühling im dritten Jahr, kein Korn, kein Heu, sechs leere
## Felder und zu wenig Geld für die Saat eines Felds.

const Words := preload("res://ui/words.gd")
const Replay := preload("res://control/replay.gd")
const CASE: String = "res://tests/faelle/fruehling_ohne_saat.json"


func _spring() -> Game:
	var parsed: Dictionary = Canon.parse(FileAccess.get_file_as_string(CASE))
	var got: Dictionary = Replay.run(epoch(), parsed["value"])
	ok(got["ok"], "Zugfolge geht durch: %s" % got["reason"])
	return got["game"]


func test_broke_in_spring() -> void:
	var game: Game = _spring()
	var view: Dictionary = game.view(0)
	var sow: Dictionary = Words.sowing(game.data, view)
	same([sow["good"], sow["empty"], sow["fits"], sow["one"], sow["lack"]], ["oats", 6, 0, 10, 60], "kein Korn für die sechs Felder")
	same([view["me"]["money"], view["me"]["cows"].size(), view["me"]["meadows"].size()], [118, 2, 2], "nach heutigen Preisen, zum Spielstand fehlen nur die neuen Haferpreise")
	ok(Words.affordable(game.data, view, "oats") < sow["one"], "nicht einmal ein Feld ist bezahlbar")


func test_kept_back() -> void:
	var game: Game = _spring()
	game.state["farms"][0]["stock"]["oats"] = 100
	game.state["farms"][0]["stock"]["rye"] = 100
	var view: Dictionary = game.view(0)
	var rye: Array = Words.reserved(game.data, view, "rye")
	var oats: Array = Words.reserved(game.data, view, "oats")
	same(oats, [["UI_KEEP_SEED", 60]], "Hafer: nur die Saat, das Essen deckt der Roggen")
	same(rye.map(func(p: Array) -> String: return p[0]), ["UI_KEEP_FOOD"], "Roggen im Frühling: Essen bis zur Ernte, noch keine Herbstsaat")
	same(Words.reserved(game.data, view, "hay"), [], "im Frühling braucht es kein Winterheu")
	game.state["round"] += 2
	view = game.view(0)
	ok(Words.reserved(game.data, view, "rye").any(func(p: Array) -> bool: return p == ["UI_KEEP_SEED", 60]), "im Herbst auch die Roggensaat")
	ok(Words.kept(game.data, view, "hay") > 0, "und Heu für den Winter")
