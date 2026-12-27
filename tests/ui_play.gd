extends SceneTree
## Spielt eine ganze Partie nur über Eingaben eines Geräts und vergleicht sie mit derselben Partie ohne Oberfläche.
## Mit --rounds 3 nur die ersten drei Runden.
## Aufruf: godot --headless --path . --script res://tests/ui_play.gd -- --device keys --seed 7 --farms 4 --character zocker

const Args := preload("res://tools/args.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Core := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Main := preload("res://ui/main.tscn")
const Run := preload("res://tests/run.gd")



## Die Oberfläche handelt nur in ganzen Groschen; der Vergleichsspieler muss das auch.
class Whole extends RuleAi:
	func next_moves(view: Dictionary) -> Array:
		var whole: Array = []
		for move: Dictionary in super(view):
			var out: Dictionary = move.duplicate(true)
			for key: String in ["amount", "price", "floor"]:
				if out.has(key):
					out[key] = maxi(12, int(out[key]) / 12 * 12)
			# Die Oberfläche flickt ein Gebäude oder alle auf einmal, nichts dazwischen.
			if out["type"] == "repair" and (out["buildings"] as Array).size() > 1:
				for b: String in out["buildings"]:
					whole.append(out.merged({"buildings": [b]}, true))
			else:
				whole.append(out)
		return whole


func _initialize() -> void:
	_go()


func _go() -> void:
	var args: Dictionary = Args.parse({"device": "mouse", "seed": 7, "farms": 4, "character": "zocker", "rounds": 0, "saves": "user://test_%d" % OS.get_process_id()})
	if args.is_empty():
		quit(2)
		return
	var watch := Run.ErrorWatch.new()
	OS.add_logger(watch)
	Saves.folder = args["saves"]
	Journal.folder = Saves.folder.path_join("protokolle")
	Report.folder = Saves.folder.path_join("berichte")
	Settings.path = Saves.folder.path_join("einstellungen.json")
	seed(int(args["seed"]))
	var main: Control = Main.instantiate()
	root.add_child(main)
	var hand := Driver.new(self, main, args["device"])
	await hand.arrive()
	# Ausgangslage: Startwert knapp daneben, den Rest stellt das Gerät selbst ein.
	main.setup["seed"] = int(args["seed"]) + 11
	main._dirty = true
	await hand.frames(3)
	await hand.press("count:%d" % args["farms"])
	await hand.press("more")
	await hand.press("seed:-10")
	await hand.press("seed:-1")
	await hand.press("name:0")
	var reference: Session = _reference(main.data, main.config(), args["character"], args["rounds"])
	var moves: Array = reference.log.filter(func(m: Dictionary) -> bool: return int(m["farm"]) == 0)
	await hand.press("go")
	var kinds: Dictionary = {}
	for i: int in moves.size():
		var m: Dictionary = moves[i]
		await _wait_turn(main, hand)
		if hand.trouble != "":
			break
		var done: int = main.game.play.session.log.size()
		await hand.perform(m)
		if hand.trouble == "" and (main.game.play.session.log.size() <= done or main.game.play.session.log[done] != m):
			hand.fail("Anderer Zug als gewollt: %s statt %s" % [main.game.play.session.log.slice(done, done + 1), m])
		if hand.trouble != "":
			print("bei Zug ", m)
			break
		if OS.has_environment("KUHKAFF_TRACE"):
			print(Time.get_ticks_msec(), " ", Engine.get_frames_drawn(), " ", hand.presses, " ", m)
		kinds[m["type"]] = int(kinds.get(m["type"], 0)) + 1
	for i: int in 3000:
		if main.sheet_name == "over" or hand.trouble != "" or (int(args["rounds"]) > 0 and main.game.play.session.log.size() >= reference.log.size()):
			break
		if main.sheet_name == "report":
			await hand.press("next")
		await process_frame
	var play: RefCounted = main.game.play if main.game != null else null
	var got: String = play.session.game.state_hash() if play != null else ""
	var full: bool = int(args["rounds"]) == 0
	var same_moves: bool = play != null and play.session.log.slice(0, reference.log.size()) == reference.log
	print("Gerät %s, Startwert %d, %d Höfe: %d eigene Züge über %d Knopfdrücke, Arten %s" % [args["device"], args["seed"], args["farms"], moves.size(), hand.presses, kinds])
	var good: bool = hand.trouble == "" and same_moves and watch.errors.is_empty()
	if full:
		good = good and got == reference.game.state_hash() and play.session.log.size() == reference.log.size() and main.sheet_name == "over"
		print("Prüfwert mit Oberfläche  ", got)
		print("Prüfwert ohne Oberfläche ", reference.game.state_hash())
	print("Züge gleich: ", same_moves, ", Endstand gezeigt: ", main.sheet_name == "over", ", Fehler: ", watch.errors.slice(0, 5), " ", hand.trouble)
	print("BESTANDEN" if good else "FEHLGESCHLAGEN")
	OS.remove_logger(watch)
	quit(0 if good else 1)


## Dieselbe Partie ohne Oberfläche: Hof 0 gilt als Mensch, entschieden wird von einer Regel-KI.
func _reference(data: Dictionary, config: Dictionary, character: String, rounds: int) -> Session:
	var session: Session = Session.for_game(Core.create(data, config)["game"])
	session.controllers[0] = Whole.new(data, data["characters"][character])
	# Eigene Zettel gibt es in der Bedienung nur mit mehreren Menschen, hier spielt einer. Dazu nur in ganzen Groschen
	# und mit fester Frist; die Regel-KI bietet in Pfennigen. Geprüft wird das Aushängen in ui_round.gd.
	session.controllers[0].closed = ["post"]
	while (rounds == 0 or int(session.game.state["round"]) < rounds) and session.step():
		pass
	return session


func _wait_turn(main: Control, hand: Driver) -> void:
	for i: int in 3000:
		if main.sheet_name == "report":
			await hand.press("next")
		# Ist ein Erbe fällig, liegt statt des Hofs das Erbenblatt oben.
		elif main.sheet_name in ["", "heir"] and main.game.play.actor() == 0 and main.game.awake and not main.game._dirty and main.game.viewer == 0:
			return
		if hand.trouble != "":
			return
		await process_frame
	hand.fail("Kommt nicht mehr an die Reihe")
