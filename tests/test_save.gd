extends "res://tests/case.gd"


func test_same_hash_after_loading() -> void:
	var game: Game = new_game(5, 4, "rule")
	var session: Session = Session.for_game(game)
	var with_listing: bool = false
	for i: int in 900:
		session.step()
		var listed: bool = game.state["farms"].any(func(f: Dictionary) -> bool: return f["cows"].any(func(c: Dictionary) -> bool: return not c["sale"].is_empty()))
		if i % 60 == 0 or (listed and not with_listing):
			with_listing = with_listing or listed
			var loaded: Dictionary = Game.from_json(game.data, game.to_json())
			ok(loaded["ok"], "lädt nicht: %s" % loaded["reason"])
			if loaded["ok"]:
				same(loaded["game"].state_hash(), game.state_hash(), "Prüfwert nach dem Laden, Schritt %d" % i)
	ok(with_listing, "kein Speicherpunkt mit angebotener Kuh erwischt")


func test_goes_on_the_same_after_loading() -> void:
	var game: Game = new_game(6)
	for farm: Dictionary in game.state["farms"]:
		farm["stock"].merge({"rye": 300, "oats": 300, "hay": 3600}, true)
	end_turns(game, 9)
	var twin: Game = Game.from_json(game.data, game.to_json())["game"]
	for i: int in 10:
		end_turns(game, 3)
		end_turns(twin, 3)
		same(twin.state_hash(), game.state_hash(), "Verlauf nach dem Laden, Schritt %d" % i)
	same(twin.state_hash(), game.state_hash(), "Verlauf nach dem Laden")


func test_only_whole_numbers() -> void:
	var game: Game = new_game(5, 5, "rule")
	Session.for_game(game).run_to_end()
	ok(not _has_fraction(game.state), "Kommazahl im Zustand")


func _has_fraction(v: Variant) -> bool:
	if v is Dictionary:
		return v.values().any(_has_fraction)
	if v is Array:
		return v.any(_has_fraction)
	return v is float


func test_refuses_broken_saves() -> void:
	var game: Game = new_game()
	var text: String = game.to_json()
	same(Game.from_json(game.data, text.left(500))["reason"], "save_broken", "abgeschnitten")
	same(Game.from_json(game.data, "[]")["reason"], "save_broken", "falsche Form")
	same(Game.from_json(game.data, text.replace("\"format\":%d" % Game.FORMAT, "\"format\":99"))["reason"], "save_format", "Fassung")
	same(Game.from_json(game.data, text.replace("\"money\":720", "\"money\":\"viel\""))["reason"], "save_broken", "Text statt Zahl")
	same(Game.from_json(game.data, text.replace("\"money\":720", "\"money\":7.5"))["reason"], "save_broken", "Kommazahl")
	var other: Dictionary = epoch()
	other["rules"]["start"]["money"] = 9999
	same(Game.from_json(other, text)["reason"], "save_other_data", "andere Daten")


## Die Bedienung speichert mitten in der Runde. Danach müssen auch die Computerspieler weitermachen, als wäre nichts gewesen.
func test_session_goes_on_the_same() -> void:
	for stop: int in [137, 612, 1203]:
		var session: Session = Session.for_game(new_game(17, 5, "rule"))
		for i: int in stop:
			session.step()
		var text: String = JSON.stringify(session.to_data())
		var got: Dictionary = Session.from_data(session.game.data, Canon.parse(text)["value"])
		ok(got["ok"], "lädt nicht: " + got["reason"])
		session.run_to_end()
		got["session"].run_to_end()
		same(got["session"].game.state_hash(), session.game.state_hash(), "nach Schritt %d" % stop)
		same(got["session"].log.size(), session.log.size(), "Protokoll")


func test_session_refuses_junk() -> void:
	var data: Dictionary = epoch()
	same(Session.from_data(data, {})["reason"], "save_broken", "leer")
	var saved: Dictionary = Session.for_game(new_game(17, 4, "rule")).to_data()
	saved["minds"] = [{"round": "x"}, 5, {"stage": 99}, null]
	var got: Dictionary = Session.from_data(data, saved)
	ok(got["ok"], "Unsinn im Gedächtnis ist kein Grund zum Abbruch")
	got["session"].run_to_end()
	ok(got["session"].game.is_over(), "läuft durch")


## Im Stall heißt jede Kuh anders, auch Startkühe und Kälber aus derselben Nacht.
func test_cow_names_are_unique_on_a_farm() -> void:
	for start: int in 150:
		var game: Game = new_game(start, 8)
		for i: int in 8:
			_expect_names(game.state["farms"][i]["cows"], "Start %d, Hof %d" % [start, i])
		var farm: Dictionary = game.state["farms"][0]
		var born: Array = []
		for k: int in 8:
			born.append(Cows.newborn(game.data, game.state, farm["cows"][0], farm["cows"] + born))
		_expect_names(farm["cows"] + born, "Start %d, Kälber" % start)


func _expect_names(cows: Array, where: String) -> void:
	var names: Dictionary = {}
	for cow: Dictionary in cows:
		names[cow["name"]] = true
	same(names.size(), cows.size(), "%s: doppelter Name" % where)
