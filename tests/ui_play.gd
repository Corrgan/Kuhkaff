extends SceneTree
## Spielt eine ganze Partie nur über Eingaben eines Geräts und vergleicht sie mit derselben Partie ohne Oberfläche.
## Aufruf: godot --headless --path . --script res://tests/ui_play.gd -- --device keys --seed 7 --farms 4 --character zocker

const Args := preload("res://tools/args.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Core := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Saves := preload("res://io/saves.gd")
const Main := preload("res://ui/main.tscn")
const Run := preload("res://tests/run.gd")



## Spielt wie die Regel-KI, aber ohne zu feilschen: Vieh nur per Schnellhandel, Anfragen von Nachbarn lehnt sie ab.
## So viel kann die Bedienung zurzeit (HAGGLING in ui/game.gd).
class PlainAi extends RuleAi:
	func next_moves(view: Dictionary) -> Array:
		if not (view["deal"] as Dictionary).is_empty():
			return [{"farm": view["farm"], "type": "walk"}]
		if not (view["negotiation"] as Dictionary).is_empty():
			return [{"farm": view["farm"], "type": "shake"}]
		var out: Array = []
		for m: Dictionary in super(view):
			match m["type"]:
				"haggle_buy":
					var ask: int = view["offers"].filter(func(o: Dictionary) -> bool: return int(o["id"]) == int(m["cow"]))[0]["ask"]
					if ask > int(view["me"]["money"]):
						return [{"farm": view["farm"], "type": "end_turn"}]
					out.append(m)
				"haggle_sell":
					out.append({"farm": view["farm"], "type": "quick_sell_cow", "cow": m["cow"]})
				_:
					out.append(m)
		return out


func _initialize() -> void:
	_go()


func _go() -> void:
	var args: Dictionary = Args.parse({"device": "mouse", "seed": 7, "farms": 4, "character": "zocker", "saves": "user://test_%d" % OS.get_process_id()})
	if args.is_empty():
		quit(2)
		return
	var watch := Run.ErrorWatch.new()
	OS.add_logger(watch)
	Saves.folder = args["saves"]
	seed(int(args["seed"]))
	var main: Control = Main.instantiate()
	root.add_child(main)
	await process_frame
	var hand := Driver.new(self, main, args["device"])
	# Ausgangslage: Startwert knapp daneben, den Rest stellt das Gerät selbst ein.
	main.setup["seed"] = int(args["seed"]) + 11
	main._dirty = true
	await hand.frames(3)
	await hand.press("count:%d" % args["farms"])
	await hand.press("seed:-10")
	await hand.press("seed:-1")
	await hand.press("name:0")
	var reference: Session = _reference(main.data, main.config(), args["character"])
	var moves: Array = reference.log.filter(func(m: Dictionary) -> bool: return int(m["farm"]) == 0)
	await hand.press("go")
	var kinds: Dictionary = {}
	for i: int in moves.size():
		var m: Dictionary = moves[i]
		# Den Handschlag zum Schnellkauf und die Absage an Nachbarn macht die Bedienung selbst.
		if m["type"] in ["walk", "shake"]:
			continue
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
		if main.sheet_name == "over" or hand.trouble != "":
			break
		if main.sheet_name == "report":
			await hand.press("next")
		await process_frame
	var play: RefCounted = main.game.play if main.game != null else null
	var got: String = play.session.game.state_hash() if play != null else ""
	var good: bool = hand.trouble == "" and got == reference.game.state_hash() and play.session.log == reference.log and main.sheet_name == "over" and watch.errors.is_empty()
	print("Gerät %s, Startwert %d, %d Höfe: %d eigene Züge über %d Knopfdrücke, Arten %s" % [args["device"], args["seed"], args["farms"], moves.size(), hand.presses, kinds])
	print("Prüfwert mit Oberfläche  ", got)
	print("Prüfwert ohne Oberfläche ", reference.game.state_hash())
	print("Züge gleich: ", play != null and play.session.log == reference.log, ", Endstand gezeigt: ", main.sheet_name == "over", ", Fehler: ", watch.errors.slice(0, 5), " ", hand.trouble)
	print("BESTANDEN" if good else "FEHLGESCHLAGEN")
	OS.remove_logger(watch)
	quit(0 if good else 1)


## Dieselbe Partie ohne Oberfläche: Hof 0 gilt als Mensch, entschieden wird von einer Regel-KI.
func _reference(data: Dictionary, config: Dictionary, character: String) -> Session:
	var session: Session = Session.for_game(Core.create(data, config)["game"])
	var mind: Dictionary = data["characters"][character].duplicate()
	mind["near_percent"] = 0
	session.controllers[0] = PlainAi.new(data, mind)
	session.run_to_end()
	return session


func _wait_turn(main: Control, hand: Driver) -> void:
	for i: int in 3000:
		if main.sheet_name == "report":
			await hand.press("next")
		elif main.sheet_name == "" and main.game.play.actor() == 0 and main.game._side.visible and not main.game._dirty and main.game.viewer == 0:
			return
		if hand.trouble != "":
			return
		await process_frame
	hand.fail("Kommt nicht mehr an die Reihe")
