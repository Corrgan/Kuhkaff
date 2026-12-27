extends "res://tests/case.gd"
## Was die Oberfläche als fällig anzeigt, stimmt mit dem überein, was beim Abschluss abgeht. Prüffall: Herbst, nach der
## Antwort an den Vogt: Er hat die 16 Gr 8 aus dem Haus schon mitgenommen, von 60 Gr Zins sind 43 Gr 4 offen.

const Words := preload("res://ui/words.gd")
const Replay := preload("res://control/replay.gd")
const CASE: String = "res://tests/faelle/herbst_16gr.json"


func _autumn() -> Game:
	var parsed: Dictionary = Canon.parse(FileAccess.get_file_as_string(CASE))
	var got: Dictionary = Replay.run(epoch(), parsed["value"])
	ok(got["ok"], "Zugfolge geht durch: %s" % got["reason"])
	return got["game"]


func test_short_is_shown() -> void:
	var game: Game = _autumn()
	var view: Dictionary = game.view(0)
	same([view["me"]["money"], Words.rent_ahead(view)], [0, 520], "Haus leer, 43 Gr 4 Zins offen")
	same(Words.due(game.data, view), [["UI_DUE_RENT_REST", 520], ["UI_DUE_CORVEE", 63]], "dazu der noch offene Frondienst")
	same(Words.short(game.data, view), 583, "es fehlen 48 Gr 7")


func test_bill_adds_up() -> void:
	var game: Game = _autumn()
	var before: int = game.view(0)["me"]["money"]
	game.state["report"] = []
	Closing.close_round(game.data, game.state)
	var after: int = game.view(0)["me"]["money"]
	var mine: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) in [-1, 0])
	var rows: Array = Words.money_bill({"before": {"money": before}, "after": {"money": after}, "lines": mine}, game.view(0)["me"]["name"])
	ok(after >= 0, "das Geld steht nie im Minus")
	ok(rows.any(func(r: Array) -> bool: return r[0] == "UI_BILL_RENT" and r[1] == -720), "der Zins steht in der Rechnung: %s" % [rows])
	var sum: int = rows.slice(1, -1).reduce(func(s: int, r: Array) -> int: return s + int(r[1]), int(rows[0][1]))
	same(sum, int(rows[-1][1]), "die Rechnung geht auf: %s" % [rows])
