extends "res://tests/case.gd"
## Fehlen im Sommer Arbeitstage für die Kühe, sagt es „Das steht an“. Vor unversorgten Kühen warnt der Feierabend immer.

const Screen := preload("res://ui/game.gd")
const Match := preload("res://ui/match.gd")


## Sommer, nichts zu ernten, nichts zu mähen, keine Fron: Arbeit machen nur die Kühe.
func _summer() -> Game:
	var game: Game = new_game()
	end_turns(game, 4)
	var farm: Dictionary = game.state["farms"][0]
	for field: Dictionary in farm["fields"]:
		field["crop"] = ""
	for meadow: Dictionary in farm["meadows"]:
		meadow["mowed"] = true
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = false
	farm["corvee"] = "work"
	farm["money"] = 2000
	farm["days"] = 0
	return game


## [fehlende Tage, „days“ steht an, der Feierabend warnt wegen der Kühe]
func _warned(game: Game) -> Array:
	var match_: RefCounted = Match.new()
	match_.data = game.data
	var screen: Control = Screen.new(match_)
	screen._view = game.view(0)
	var id: Callable = func(w: Dictionary) -> String: return w["id"]
	var out: Array = [screen.days_short(), screen.open_work().map(id).has("days"), screen.lost_work().map(id).has("care")]
	screen.free()
	return out


func _care_days(game: Game) -> int:
	return game.view(0)["me"]["cows"].reduce(func(s: int, c: Dictionary) -> int: return s + int(c["care_days"]), 0)


func test_cows_without_days() -> void:
	var game: Game = _summer()
	var need: int = _care_days(game)
	same([int(game.view(0)["season"]), need > 0, int(game.view(0)["day_price"]) > 0], [1, true, true], "Sommer mit Kühen und Tagelöhnern")
	same(_warned(game), [need, true, true], "kein Tag mehr da")
	game.state["farms"][0]["days"] = need - 1
	same(_warned(game), [1, true, true], "ein Tag zu wenig")


func test_enough_days() -> void:
	var game: Game = _summer()
	game.state["farms"][0]["days"] = _care_days(game)
	same(_warned(game), [0, false, true], "die Tage reichen, die Kühe sind nur vergessen")
	game.state["farms"][0]["days"] = 0
	for cow: Dictionary in game.state["farms"][0]["cows"]:
		cow["cared"] = true
	same(_warned(game), [0, false, false], "alle versorgt, keine Tage nötig")


func test_cows_on_top_of_the_meadows() -> void:
	var game: Game = _summer()
	var farm: Dictionary = game.state["farms"][0]
	for meadow: Dictionary in farm["meadows"]:
		meadow["mowed"] = false
	farm["days"] = 100
	same(_warned(game), [0, false, true], "genug für beides, versorgt ist noch keine")
	farm["days"] = 0
	var both: int = _warned(game)[0]
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
	same(both - int(_warned(game)[0]), _care_days(game), "die Kühe zählen zur Mahd dazu")


func test_one_cow_is_enough() -> void:
	var game: Game = _summer()
	var farm: Dictionary = game.state["farms"][0]
	farm["days"] = 100
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
	same(_warned(game), [0, false, false], "alle versorgt: keine Warnung")
	farm["cows"][0]["cared"] = false
	same(_warned(game), [0, false, true], "eine vergessen, Tage reichlich: Warnung")


## Ohne Geld für einen Tagelöhner nennt nichts einen, vor den Kühen warnt der Feierabend trotzdem: Die Tage fehlen ja.
func test_no_money_still_warns() -> void:
	var game: Game = _summer()
	var need: int = _care_days(game)
	game.state["farms"][0]["money"] = 0
	same(_warned(game), [0, false, true], "kein Tagelöhner zu bezahlen")
	same(_missing(game), need, "die Tage fehlen trotzdem")
	game.state["farms"][0]["days"] = need
	same(_missing(game), 0, "genug Tage, nichts fehlt")


func _missing(game: Game) -> int:
	var match_: RefCounted = Match.new()
	match_.data = game.data
	var screen: Control = Screen.new(match_)
	screen._view = game.view(0)
	var out: int = screen.days_missing()
	screen.free()
	return out
