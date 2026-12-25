extends "res://tests/case.gd"


func _played(start_seed: int, count: int) -> Session:
	var session: Session = Session.for_game(new_game(start_seed, count, "rule"))
	session.run_to_end()
	return session


func test_whole_game_twice() -> void:
	for count: int in [4, 8]:
		var a: Session = _played(11, count)
		var b: Session = _played(11, count)
		ok(a.game.is_over(), "Partie nicht zu Ende")
		same(a.game.state["round"], 39, "40 Runden")
		same(b.game.state_hash(), a.game.state_hash(), "gleicher Startwert, %d Höfe" % count)
		ok(_played(12, count).game.state_hash() != a.game.state_hash(), "anderer Startwert muss anders laufen")


func test_replay_from_log() -> void:
	var session: Session = _played(13, 5)
	var again: Game = new_game(13, 5, "rule")
	for move: Dictionary in session.log:
		# Züge reisen später als JSON; danach müssen sie dasselbe bewirken.
		again.apply(Canon.parse(JSON.stringify(move))["value"])
	same(again.state_hash(), session.game.state_hash(), "Nachspielen aus dem Protokoll")


func test_goals_and_race() -> void:
	var data: Dictionary = epoch()
	for goal: String in Game.GOALS:
		var farms: Array = []
		for i: int in 4:
			farms.append({"name": "Hof %d" % i, "control": "rule", "character": data["character_list"][i]})
		var game: Game = Game.create(data, {"seed": 3, "farms": farms, "goal": {"type": goal, "target": 7000}})["game"]
		Session.for_game(game).run_to_end()
		ok(game.is_over(), goal)
		var ranking: Array = game.state["ranking"]
		same(ranking.size(), 4, "Rangliste " + goal)
		ok(ranking[0][0] >= ranking[3][0], "Reihenfolge " + goal)
		if goal == "race":
			ok(int(game.state["round"]) < 39 and int(ranking[0][0]) >= 7000, "Wettlauf endet am Ziel")


func test_start_order_is_fair() -> void:
	for count: int in range(4, 9):
		var game: Game = new_game(1, count)
		var firsts: Dictionary = {}
		var before: int = -1
		for i: int in 32:
			for farm: Dictionary in game.state["farms"]:
				farm["money"] = 100000
			if Closing.season(game.state) == Closing.AUTUMN:
				firsts[game.state["order"][0]] = true
			ok(int(game.state["order"][0]) != before, "Anfang muss jede Runde wechseln")
			before = game.state["order"][0]
			end_turns(game, (game.state["order"] as Array).size())
		ok(firsts.size() == count, "Herbstmarkt bei %d Höfen beginnen nur %s" % [count, firsts.keys()])
