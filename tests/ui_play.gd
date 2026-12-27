extends SceneTree
## Spielt eine ganze Partie nur über Eingaben eines Geräts und vergleicht sie mit derselben Partie ohne Oberfläche.
## Mit --rounds 3 nur die ersten drei Runden.
## --humans 2: zwei Menschen mit Weitergeben, jeder kauft etwas Nebenbei, Hof 1 hängt einen Zettel aus, Hof 2 beliefert ihn.
## --idle: der Mensch tut nur das Nötigste (Vogt, Erbe, Feierabend), bis der Hof fällt.
## --save-at 200 speichert vor dem 201. eigenen Zug und beendet; --load 200 mit demselben --saves spielt von dort weiter.
## --find 100 sucht ab --seed Startwerte, in denen der eigene Bauer stirbt, und spielt nichts.
## --shots ordner: Bilder von Erbenwahl, Weitergeben, Untergang und Endstand. Braucht einen Bildschirm oder Xvfb.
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



var _shots: String = ""
var _seen: Array = []


## Die Oberfläche handelt nur in ganzen Groschen; der Vergleichsspieler muss das auch.
class Whole extends RuleAi:
	func next_moves(view: Dictionary) -> Array:
		var whole: Array = []
		for move: Dictionary in super(view):
			var out: Dictionary = move.duplicate(true)
			for key: String in ["amount", "price", "floor"]:
				if out.has(key):
					out[key] = maxi(12, int(out[key]) / 12 * 12)
			# Heu geht in ganzen Fudern.
			if out["type"] in ["buy_good", "sell_good"] and out["good"] == "hay":
				out["qty"] = int(out["qty"]) / 12 * 12
				if out["qty"] == 0:
					continue
			# Die Oberfläche flickt ein Gebäude oder alle auf einmal, nichts dazwischen.
			if out["type"] == "repair" and (out["buildings"] as Array).size() > 1:
				for b: String in out["buildings"]:
					whole.append(out.merged({"buildings": [b]}, true))
			else:
				whole.append(out)
		# Blieb nichts übrig, kommt der nächste Schritt dran: Ein leerer Zug beendet die Partie.
		return next_moves(view) if whole.is_empty() else whole


## Zwei Menschen: Beide kaufen einmal etwas Nebenbei, der erste hängt einen Zettel aus, der zweite beliefert ihn.
## Sonst entscheiden beide wie die Regel-KI.
class Pair extends Whole:
	var bought: bool = false
	var posted: bool = false
	var taken: int = -1

	func next_moves(view: Dictionary) -> Array:
		var me: int = view["farm"]
		if not bool(view["me"]["family"]["heir_due"]):
			if not bought:
				for o: Dictionary in view["me"]["sidelines"]["offers"]:
					if o["reason"] == "" and int(view["me"]["sidelines"]["free"]) > 0:
						bought = true
						print("Nebenbei: Hof %d kauft %s" % [me + 1, o["id"]])
						return [{"farm": me, "type": "buy_sideline", "sideline": o["id"]}]
			if me == 0 and not posted and view["office"]["post"]["reason"] == "" and int(view["round"]) >= 3:
				var due: int = clampi(int(view["office"]["post"]["due_max"]["oats"]), 0, 2)
				var price: int = maxi(12, int(view["market"]["oats"]["price"]) * 4 * 2 / 12 * 12)
				if int(view["me"]["money"]) >= price + 240:
					posted = true
					print("Zettel: Hof 1 hängt ihn aus, Runde %d" % (int(view["round"]) + 1))
					return [{"farm": me, "type": "post_contract", "good": "oats", "qty": 4, "price": price, "due_in": due}]
			if me == 1:
				for c: Dictionary in view["office"]["notices"]:
					if taken == -1 and int(c["owner"]) == 0 and int(view["me"]["stock"]["oats"]) >= int(c["qty"]):
						taken = c["id"]
						print("Zettel: Hof 2 nimmt ihn an, Runde %d" % (int(view["round"]) + 1))
						return [{"farm": me, "type": "take_contract", "contract": c["id"]}]
				for c: Dictionary in view["office"]["held"]:
					if int(c["id"]) == taken and int(view["me"]["stock"]["oats"]) >= int(c["qty"]):
						taken = -2
						print("Zettel: Hof 2 beliefert ihn, Runde %d" % (int(view["round"]) + 1))
						return [{"farm": me, "type": "deliver", "contract": c["id"], "qty": c["qty"], "cow": 0}]
		return super(view)


func _initialize() -> void:
	_go()


func _go() -> void:
	var args: Dictionary = Args.parse({"device": "mouse", "seed": 7, "farms": 4, "character": "zocker", "rounds": 0, "saves": "user://test_%d" % OS.get_process_id(),
		"humans": 1, "idle": false, "save-at": -1, "load": -1, "find": 0, "shots": ""})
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
	_shots = args["shots"]
	if _shots != "":
		DirAccess.make_dir_recursive_absolute(_shots)
		RenderingServer.render_loop_enabled = false
	var started: int = Time.get_ticks_msec()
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
	var humans: int = args["humans"]
	for h: int in range(1, humans):
		for i: int in 8:
			if main.setup["seats"][h]["who"] == "human" or hand.trouble != "":
				break
			await hand.press("who:%d" % h)
	if int(args["find"]) > 0:
		_find(main, args)
		quit(0)
		return
	var reference: Session = _reference(main.data, main.config(), args)
	var moves: Array = reference.log.filter(func(m: Dictionary) -> bool: return int(m["farm"]) < humans)
	var first: int = maxi(0, args["load"])
	if int(args["load"]) >= 0:
		await hand.press("load")
		await hand.press("slot:1")
	else:
		await hand.press("go")
	var kinds: Dictionary = {}
	for i: int in range(first, moves.size()):
		var m: Dictionary = moves[i]
		await _wait_turn(main, hand, int(m["farm"]))
		if hand.trouble != "":
			break
		if i == int(args["save-at"]):
			await hand.leave()
			await hand.menu()
			await hand.press("save")
			await hand.press("slot:1")
			print("Gespeichert vor Zug %d in Runde %d, Prüfwert %s, Fehler: %s %s" % [i, int(main.game.play.session.game.state["round"]) + 1, main.game.play.session.game.state_hash(), watch.errors.slice(0, 5), hand.trouble])
			OS.remove_logger(watch)
			quit(0 if hand.trouble == "" and watch.errors.is_empty() else 1)
			return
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
		await _look(main)
		if main.sheet_name == "report":
			await hand.press("next")
		elif main.sheet_name == "handover":
			await hand.press("seat")
		await process_frame
	await _look(main)
	var play: RefCounted = main.game.play if main.game != null else null
	var got: String = play.session.game.state_hash() if play != null else ""
	var full: bool = int(args["rounds"]) == 0
	var same_moves: bool = play != null and play.session.log.slice(0, reference.log.size()) == reference.log
	print("Gerät %s, Startwert %d, %d Höfe: %d eigene Züge über %d Knopfdrücke, Arten %s" % [args["device"], args["seed"], args["farms"], moves.size(), hand.presses, kinds])
	if play != null:
		var state: Dictionary = play.session.game.state
		print("Runde %d von %d, %d Züge im Protokoll, Dauer %d s, Fehlerzeilen %d, Prüfwerte je Runde %d" % [int(state["round"]) + 1, state["rounds"], play.session.log.size(), (Time.get_ticks_msec() - started) / 1000, watch.errors.size(), play.session.marks.size()])
		for h: int in humans:
			var farm: Dictionary = state["farms"][h]
			print("Hof %d: steht %s, Pleiten %d, Geld %d" % [h, farm["alive"], farm["bust"], farm["money"]])
	var good: bool = hand.trouble == "" and same_moves and watch.errors.is_empty()
	if full:
		good = good and got == reference.game.state_hash() and play.session.log.size() == reference.log.size() and main.sheet_name == "over"
		print("Prüfwert mit Oberfläche  ", got)
		print("Prüfwert ohne Oberfläche ", reference.game.state_hash())
	print("Züge gleich: ", same_moves, ", Endstand gezeigt: ", main.sheet_name == "over", ", Fehler: ", watch.errors.slice(0, 5), " ", hand.trouble)
	print("BESTANDEN" if good else "FEHLGESCHLAGEN")
	OS.remove_logger(watch)
	quit(0 if good else 1)


## Dieselbe Partie ohne Oberfläche: Die ersten Höfe gelten als Menschen, entschieden wird von einer Regel-KI.
func _reference(data: Dictionary, config: Dictionary, args: Dictionary) -> Session:
	var session: Session = Session.for_game(Core.create(data, config)["game"])
	for h: int in int(args["humans"]):
		var character: Dictionary = data["characters"][args["character"]]
		var who: Whole = Pair.new(data, character) if int(args["humans"]) > 1 else Whole.new(data, character)
		# Eigene Zettel gibt es in der Bedienung nur mit mehreren Menschen. Dazu nur in ganzen Groschen und mit fester
		# Frist; die Regel-KI bietet in Pfennigen. Den Zettel zu zweit hängt Pair selbst aus.
		who.closed = ["post"]
		if args["idle"]:
			who.closed = RuleAi.STAGES.filter(func(s: String) -> bool: return not s in ["heir", "bailiff", "end"])
		session.controllers[h] = who
	while (int(args["rounds"]) == 0 or int(session.game.state["round"]) < int(args["rounds"])) and session.step():
		pass
	return session


## Wann stirbt der eigene Bauer, und wer folgt?
func _find(main: Control, args: Dictionary) -> void:
	for start: int in range(args["seed"], int(args["seed"]) + int(args["find"])):
		var config: Dictionary = main.config()
		config["seed"] = start
		var game_args: Dictionary = args.duplicate()
		game_args["rounds"] = 1
		var session: Session = _reference(main.data, config, game_args)
		var head: String = session.game.state["farms"][0]["head"]["name"]
		var born: int = session.game.state["farms"][0]["head"]["born"]
		var found: Array = []
		var due: bool = false
		var sick: bool = false
		while session.step():
			var farm: Dictionary = session.game.state["farms"][0]
			sick = sick or int(farm["head"]["health"]) > 0
			if farm["heir_due"] and not due:
				found.append("Runde %d Erbenwahl (%d Kinder)" % [int(session.game.state["round"]) + 1, farm["kids"].size()])
			elif not due and not farm["heir_due"] and (farm["head"]["name"] != head or int(farm["head"]["born"]) != born):
				found.append("Runde %d Verwandtschaft ohne Kinder" % [int(session.game.state["round"]) + 1])
			due = farm["heir_due"]
			head = farm["head"]["name"]
			born = farm["head"]["born"]
		var end: Dictionary = session.game.state["farms"][0]
		if args["idle"]:
			print("Startwert %d: Pleiten %s, Hof steht %s, Partie zu Ende in Runde %d" % [start, end["bust_rounds"], end["alive"], int(session.game.state["round"]) + 1])
		elif not found.is_empty():
			print("Startwert %d: %s, krank gewesen %s, Hof steht %s" % [start, found, sick, end["alive"]])


## Hält jedes Blatt einmal fest, und je Blattwechsel eine Zeile, damit man sieht, was der Mensch sieht.
func _look(main: Control) -> void:
	var name: String = main.sheet_name
	if main.game == null or main.game.play == null:
		return
	var farm: Dictionary = main.game.play.session.game.state["farms"][0]
	var key: String = name
	if not farm["alive"] and name != "over":
		key = "untergang" if name == "report" else "untergang-%s" % name
	if not (name in ["heir", "handover", "over"] or key.begins_with("untergang")) or key in _seen:
		return
	_seen.append(key)
	print("Gesehen: %s in Runde %d" % [key, int(main.game.play.session.game.state["round"]) + 1])
	if _shots == "" or key == "untergang-":
		return
	RenderingServer.render_loop_enabled = true
	for i: int in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(_shots.path_join(key + ".png"))
	RenderingServer.render_loop_enabled = false


func _wait_turn(main: Control, hand: Driver, farm: int = 0) -> void:
	for i: int in 3000:
		await _look(main)
		if main.sheet_name == "report":
			await hand.press("next")
		elif main.sheet_name == "handover":
			await hand.press("seat")
		# Ist ein Erbe fällig, liegt statt des Hofs das Erbenblatt oben.
		elif main.sheet_name in ["", "heir"] and main.game.play.actor() == farm and main.game.awake and not main.game._dirty and main.game.viewer == farm:
			return
		if hand.trouble != "":
			return
		await process_frame
	hand.fail("Kommt nicht mehr an die Reihe")
