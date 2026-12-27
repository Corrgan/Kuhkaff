extends SceneTree
## Spielt eine ganze Partie mit Computerspielern und zeigt Endstand und Prüfwert.
## Aufruf: godot --headless --path . --script res://tools/play.gd -- --seed 7 --farms 4 [--rounds 40] [--goal estate] [--story]
## --story erzählt die Partie, --replay spielt das Zugprotokoll zusätzlich nach und vergleicht den Prüfwert.

const Args := preload("res://tools/args.gd")
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Game := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const Closing := preload("res://core/closing.gd")


func _init() -> void:
	quit(_run())


func _run() -> int:
	var args: Dictionary = Args.parse({"seed": 1, "farms": 4, "rounds": 40, "goal": "estate", "target": 6000, "story": false, "replay": false, "mod": ""})
	if args.is_empty():
		return 2
	var loaded: Dictionary = Loader.load_epoch("res://data/lehnszeit", [] if args["mod"] == "" else [args["mod"]])
	Texts.setup(loaded["texts"])
	if not loaded["ok"]:
		for e: Dictionary in loaded["errors"]:
			printerr(Texts.say(e["key"], e["args"]))
		return 1
	var data: Dictionary = loaded["data"]
	var farms: Array = []
	for i: int in int(args["farms"]):
		farms.append({"name": data["names"]["farms"][i % (data["names"]["farms"] as Array).size()], "control": "rule", "character": data["character_list"][i % (data["character_list"] as Array).size()], "shirt": i})
	var config: Dictionary = {"seed": args["seed"], "farms": farms, "rounds": args["rounds"], "goal": {"type": args["goal"], "target": args["target"]}}
	var made: Dictionary = Game.create(data, config)
	if not made["ok"]:
		printerr(Texts.reason(made["reason"]))
		return 1
	var session: Session = Session.for_game(made["game"])
	var told_round: int = -1
	while true:
		var game: Game = session.game
		if args["story"] and int(game.state["round"]) != told_round:
			told_round = game.state["round"]
			_tell_round(game)
		var who: int = game.current_farm()
		if not session.step():
			break
		if args["story"]:
			for e: Dictionary in session.last_result["events"]:
				print("  ", game.state["farms"][who]["name"], ": ", Texts.say(e["key"], e["args"]))
	if args["story"]:
		_tell_report(session.game)
	_tell_ranking(data, session)
	print(Texts.say("PLAY_HASH", {"hash": session.game.state_hash()}))
	if args["replay"]:
		var again: Game = Game.create(data, config)["game"]
		for move: Dictionary in session.log:
			again.apply(move)
		print(Texts.say("PLAY_REPLAY", {"n": session.log.size(), "hash": again.state_hash()}))
	return 0


func _tell_report(game: Game) -> void:
	for e: Dictionary in game.state["report"]:
		var who: String = "" if int(e["to"]) < 0 else str(game.state["farms"][e["to"]]["name"]) + ": "
		print("  ", who, Texts.say(e["key"], e["args"]))


func _tell_round(game: Game) -> void:
	_tell_report(game)
	print()
	print(Texts.say("PLAY_ROUND", {"n": int(game.state["round"]) + 1, "season": "SEASON_%d" % Closing.season(game.state), "year": int(game.state["round"]) / 4 + 1}))
	print("  ", Texts.say("WEATHER_" + str(game.state["weather"]).to_upper()))
	var rumour: Dictionary = game.state["rumour"]
	if not rumour.is_empty():
		print("  ", Texts.say("RUMOUR_UP" if rumour["up"] else "RUMOUR_DOWN", {"good": "GOOD_" + str(rumour["good"]).to_upper()}))


func _tell_ranking(data: Dictionary, session: Session) -> void:
	var game: Game = session.game
	print(Texts.say("PLAY_END", {"n": int(game.state["round"]) + 1}))
	for k: int in (game.state["ranking"] as Array).size():
		var farm: Dictionary = game.state["farms"][game.state["ranking"][k][1]]
		print(Texts.say("PLAY_RANK", {"rank": k + 1, "farm": farm["name"], "character": "CHARACTER_" + str(farm["character"]).to_upper(), "score": game.state["ranking"][k][0],
			"money": farm["money"], "cows": (farm["cows"] as Array).size(), "plots": (farm["fields"] as Array).size() + (farm["meadows"] as Array).size(),
			"reputation": farm["reputation"], "bust": farm["bust"], "check": Closing.shirt_check(data, farm)}))
	print(Texts.say("PLAY_REJECTED", {"n": session.rejections.size()}))
	for r: Dictionary in session.rejections:
		print("  ", r)
