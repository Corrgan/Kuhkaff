extends "res://tests/case.gd"
## Saat, Essen und Heu: was liegen bleiben soll. Prüffall: Frühling im dritten Jahr, kein Korn, kein Heu, sechs leere
## Felder und zu wenig Geld für die Saat eines Felds.

const Words := preload("res://ui/words.gd")
const Replay := preload("res://control/replay.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Reserve := preload("res://core/reserve.gd")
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
	same([sow["good"], sow["empty"], sow["fits"], sow["one"], sow["lack"]], ["oats", 2, 0, 10, 20], "kein Korn für die zwei Haferfelder, vier ruhen oder tragen Roggen")
	same([view["me"]["money"], view["me"]["cows"].size(), view["me"]["meadows"].size()], [118, 2, 2], "nach heutigen Preisen, zum Spielstand fehlen nur die neuen Haferpreise")
	ok(Words.affordable(game.data, view, "oats") < sow["one"], "nicht einmal ein Feld ist bezahlbar")


func test_kept_back() -> void:
	var game: Game = _spring()
	game.state["farms"][0]["stock"]["oats"] = 100
	game.state["farms"][0]["stock"]["rye"] = 100
	var view: Dictionary = game.view(0)
	var rye: Array = Words.reserved(game.data, view, "rye")
	var oats: Array = Words.reserved(game.data, view, "oats")
	same(oats, [["UI_KEEP_SEED", 20]], "Hafer: nur die Saat, das Essen deckt der Roggen")
	same(rye.map(func(p: Array) -> String: return p[0]), ["UI_KEEP_FOOD"], "Roggen im Frühling: Essen bis zur Ernte, noch keine Herbstsaat")
	same(Words.reserved(game.data, view, "hay"), [], "im Frühling braucht es kein Winterheu")
	game.state["round"] += 2
	view = game.view(0)
	ok(Words.reserved(game.data, view, "rye").any(func(p: Array) -> bool: return p == ["UI_KEEP_SEED", 20]), "im Herbst auch die Roggensaat")
	ok(Words.kept(game.data, view, "hay") > 0, "und Heu für den Winter")


## Die Drehung passt zum Start: Zu den zwei Roggenfeldern kommen zwei Haferfelder, so weit der Vorrat reicht.
func test_rotation_fits_the_start() -> void:
	var game: Game = new_game()
	var me: Dictionary = game.view(0)["me"]
	var farm: Dictionary = game.state["farms"][0]
	same(me["sow_now"], [2, 3], "erster Frühling: Hafer auf Feld 3 und 4")
	same([Reserve.sowing_need(game.data, game.state, farm, "oats"), int(farm["stock"]["oats"])], [20, 20], "Hafersaat gleich Vorrat")
	same(range(6).filter(func(i: int) -> bool: return Reserve.rotation(farm, i, 0) == "rest"), [4, 5], "Feld 5 und 6 ruhen")
	var after: Dictionary = {"rye": "oats", "oats": "rest", "rest": "rye"}
	for year: int in 3:
		var here: Array = range(6).map(func(i: int) -> String: return Reserve.rotation(farm, i, 4 * year))
		same([here.count("rye"), here.count("oats"), here.count("rest")], [2, 2, 2], "Jahr %d: je zwei Felder" % (year + 1))
		for i: int in 6:
			same(Reserve.rotation(farm, i, 4 * year + 4), after[here[i]], "Jahr %d, Feld %d: nächstes Jahr" % [year + 1, i + 1])
			same(Reserve.rotation(farm, i, 4 * year + 2), Reserve.rotation(farm, i, 4 * year + 4), "Herbstsaat zählt zur nächsten Ernte")


## Jedes Feld bekommt nur eine Saat: Roggen und Hafer zusammen nie mehr als die Felder, Brache zählt nicht.
func test_one_seed_per_field() -> void:
	for season: int in [1, 2]:
		var game: Game = _spring()
		game.state["round"] += season
		var farm: Dictionary = game.state["farms"][0]
		for field: Dictionary in farm["fields"]:
			field["crop"] = ""
			field["plan"] = ""
		var each: int = 10
		var rye: int = Reserve.sowing_need(game.data, game.state, farm, "rye")
		var oats: int = Reserve.sowing_need(game.data, game.state, farm, "oats")
		# Was nach dem Verderb bis zur Aussaat übrig bleibt, deckt je bestelltem Feld genau eine Saat.
		var left: int = 0
		for item: Array in [["rye", rye], ["oats", oats]]:
			var n: int = item[1]
			for i: int in posmod(int(game.data["crops"][item[0]]["sow_season"]) - season, 4):
				n -= n * Carpenter.spoil_permille(game.data, farm, item[0]) / 1000
			ok(n > 0, "Jahreszeit %d: %s hält etwas zurück" % [season, item[0]])
			left += n
		same(left, 4 * each, "Jahreszeit %d: zwei Drittel bestellt, ein Drittel ruht" % season)
		for field: Dictionary in farm["fields"]:
			field["plan"] = "rest"
		same([Reserve.sowing_need(game.data, game.state, farm, "rye"), Reserve.sowing_need(game.data, game.state, farm, "oats")], [0, 0], "Brache nach Plan hält nichts zurück")
