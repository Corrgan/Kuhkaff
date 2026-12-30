extends "res://tests/case.gd"
## Das Schild am Nebenbei sagt, was die Sache einbringt oder kostet. Die Zahlen kommen aus den Daten.

const Texts := preload("res://io/texts.gd")
const Page := preload("res://ui/pages/sidelines.gd")


## Der Satz am Schild einer Sache, die Hof 0 vor so vielen Runden gekauft hat.
func _line(id: String, data: Dictionary = epoch(), others: Array = [], age: int = 20) -> String:
	Texts.setup()
	var game: Game = new_game(1, 4, "human", data)
	game.state["round"] = 20
	var farm: Dictionary = game.state["farms"][0]
	for other: String in [id] + others:
		farm["sidelines"][other] = 20 - age
		farm["side_places"][farm["side_places"].find("")] = other
	return Page.places(null, game.view(0))[0]["line"]


func test_every_sign_names_the_amount() -> void:
	var want: Dictionary = {"henhouse": "Hahn Eike, 1 ₲ je Runde", "garden": "Spart im Sommer und Herbst je 2 Scheffel", "beehives": "Honig im Sommer, 2 bis 8 ₲",
		"geese": "Zu Martini, 6 ₲ im Jahr", "orchard": "Obst im Herbst, 9 ₲ im Jahr", "spinning": "Garn im Winter, 5 ₲ im Jahr", "horse": "Frisst 6 ₲ und 2 Tage je Runde"}
	same(want.keys(), epoch()["sidelines"].keys(), "alle Sachen")
	for id: String in want:
		same(_line(id), want[id], id)
	same(_line("orchard", epoch(), [], 11), "Trägt in 1 Runde, dann 9 ₲ im Jahr", "junger Baumgarten")
	same(_line("beehives", epoch(), ["orchard"]), "Honig im Sommer, 4 bis 10 ₲", "Bienen neben dem Baumgarten")


func test_numbers_follow_the_data() -> void:
	var data: Dictionary = epoch()
	data["sidelines"]["henhouse"]["income"] = [36, 36, 36, 36]
	data["sidelines"]["garden"]["grain"] = [0, 5, 5, 0]
	data["sidelines"]["horse"]["upkeep"] = 84
	same([_line("henhouse", data), _line("garden", data), _line("horse", data)],
		["Hahn Eike, 3 ₲ je Runde", "Spart im Sommer und Herbst je 5 Scheffel", "Frisst 7 ₲ und 2 Tage je Runde"], "andere Daten, andere Zahlen")


func test_henhouse_note_says_per_round() -> void:
	Texts.setup()
	same(Texts.say("UI_SIDE_NOTE_HENHOUSE", {"money_text": "1 ₲"}), "1 ₲ je Runde, mit Hahn Eike. Ab und zu kommt der Fuchs.", "Fußnote der Kachel")
