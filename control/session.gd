extends RefCounted
## Verbindet Kern und Steuerungen. Führt Protokoll, mit dem sich jede Partie nachspielen lässt.

const Game := preload("res://core/game.gd")
const Human := preload("res://control/human.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Canon := preload("res://core/canon.gd")
const Replay := preload("res://control/replay.gd")

## Schutz gegen eine Steuerung, die nie „Zug beenden“ sagt.
const MAX_MOVES_PER_TURN: int = 400

var game: Game
var controllers: Array = []
var log: Array = []
## Womit die Partie begann (config von Game.create). Leer = unbekannt, dann werden auch keine Prüfwerte mitgeschrieben.
var origin: Dictionary = {}
## Prüfwert am Ende jeder Runde: {round, moves, hash}, ohne Hofnamen gerechnet.
var marks: Array = []
var rejections: Array = []
var last_result: Dictionary = {}
var _moves_this_turn: int = 0


## Neue Partie, die sich später nachspielen lässt. Liefert {ok, reason, session}.
static func start(data: Dictionary, config: Dictionary) -> Dictionary:
	var made: Dictionary = Game.create(data, config)
	if not made["ok"]:
		return {"ok": false, "reason": made["reason"], "session": null}
	var session: RefCounted = for_game(made["game"])
	session.origin = config.duplicate(true)
	return {"ok": true, "reason": "", "session": session}


## Steuerungen nach dem Feld „control“ des Hofs: „human“ oder „rule“.
static func for_game(new_game: Game, extra_characters: Dictionary = {}) -> RefCounted:
	var session := new()
	session.game = new_game
	for farm: Dictionary in new_game.state["farms"]:
		if farm["control"] == "human":
			session.controllers.append(Human.new())
			continue
		var characters: Dictionary = new_game.data["characters"]
		var character: Dictionary = extra_characters.get(farm["character"], characters.get(farm["character"], characters.values()[0]))
		session.controllers.append(RuleAi.new(new_game.data, character))
	return session


## Ein Schritt: fragt den Hof, der dran ist, und führt seine Züge aus.
## false = es geht gerade nicht weiter (Mensch überlegt noch oder Partie vorbei).
func step() -> bool:
	if game.is_over():
		return false
	var farm_id: int = game.current_farm()
	var controller: RefCounted = controllers[farm_id]
	var moves: Array = controller.next_moves(game.view(farm_id))
	if moves.is_empty():
		return false
	for wanted: Dictionary in moves:
		var move: Dictionary = wanted
		var round_: int = game.state["round"]
		_moves_this_turn += 1
		if not controller is Human and _moves_this_turn > MAX_MOVES_PER_TURN:
			move = {"farm": farm_id, "type": "end_turn"}
		last_result = game.apply(move)
		if not last_result["ok"]:
			rejections.append({"move": move, "reason": last_result["reason"]})
			controller.rejected(move, last_result["reason"])
			break
		log.append(move)
		if not origin.is_empty() and (int(game.state["round"]) != round_ or game.is_over()):
			marks.append({"round": round_, "moves": log.size(), "hash": Replay.hash_without_names(game.state)})
		if move["type"] == "end_turn":
			_moves_this_turn = 0
			break
	return true


## Für Spielstände: Zustand, Protokoll und was sich die Computerspieler innerhalb der Runde gemerkt haben.
func to_data() -> Dictionary:
	return {"state": game.state.duplicate(true), "log": log.duplicate(true), "origin": origin.duplicate(true), "marks": marks.duplicate(true), "minds": controllers.map(func(c: RefCounted) -> Dictionary: return c.to_data())}


## Liefert {ok, reason, session}.
static func from_data(epoch: Dictionary, saved: Dictionary) -> Dictionary:
	if typeof(saved.get("state")) != TYPE_DICTIONARY or typeof(saved.get("log")) != TYPE_ARRAY or typeof(saved.get("minds")) != TYPE_ARRAY:
		return {"ok": false, "reason": "save_broken", "session": null}
	var loaded: Dictionary = Game.from_json(epoch, Canon.to_text(saved["state"]))
	if not loaded["ok"]:
		return {"ok": false, "reason": loaded["reason"], "session": null}
	var session: RefCounted = for_game(loaded["game"])
	session.log = saved["log"]
	# Ein angehobener alter Stand lässt sich nicht mehr von Anfang an nachspielen.
	if saved["state"]["format"] == Game.FORMAT and saved["state"]["data_hash"] == Canon.hash_of(epoch) and typeof(saved.get("origin")) == TYPE_DICTIONARY and typeof(saved.get("marks")) == TYPE_ARRAY and Game.check_config(epoch, saved["origin"]) == "" \
			and (saved["marks"] as Array).all(func(m: Variant) -> bool: return typeof(m) == TYPE_DICTIONARY and typeof(m.get("round")) == TYPE_INT and typeof(m.get("moves")) == TYPE_INT and typeof(m.get("hash")) == TYPE_STRING):
		session.origin = saved["origin"]
		session.marks = saved["marks"]
	for i: int in mini(session.controllers.size(), (saved["minds"] as Array).size()):
		if typeof(saved["minds"][i]) == TYPE_DICTIONARY:
			session.controllers[i].from_data(saved["minds"][i])
	return {"ok": true, "reason": "", "session": session}


func run_to_end() -> void:
	while step():
		pass
