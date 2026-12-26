extends "res://tests/case.gd"
## Namen aus Berichten: kurze Hofnamen nur als ganzes Wort.

const Privacy := preload("res://io/privacy.gd")


func test_short_names_only_as_whole_words() -> void:
	Privacy.set_names(["Ute"])
	same(Privacy.clean("Ute und Utensil"), "Spieler 1 und Utensil", "kurzer Name nur als ganzes Wort")
	Privacy.set_names([])


func test_long_names_replace_mid_word() -> void:
	Privacy.set_names(["Quittenbaum"])
	same(Privacy.clean("Quittenbaum und Quittenbaums"), "Spieler 1 und Spieler 1s", "Name ab 4 Zeichen ersetzt auch mitten im Wort")
	Privacy.set_names([])


func test_addresses_become_placeholders() -> void:
	same(Privacy.clean("192.0.2.17"), "<Adresse>", "Adresse verschwindet")


func test_players_are_numbered() -> void:
	same(Privacy.players(2), ["Spieler 1", "Spieler 2"], "Spieler werden nummeriert")
