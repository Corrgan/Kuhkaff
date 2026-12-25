extends SceneTree
## Erzeugt das Beispiel „eine ganze Runde“ für docs/schnittstelle.md aus echten Kernantworten.

const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Game := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")

var session: Session


func _init() -> void:
	Texts.setup()
	var data: Dictionary = Loader.load_epoch("res://data/lehnszeit")["data"]
	var farms: Array = [{"name": "Hof Achterdiek", "control": "human"}]
	for who: String in ["geizhals", "zocker", "kuhnaerrin"]:
		farms.append({"name": "Hof " + who, "control": "rule", "character": who})
	session = Session.for_game(Game.create(data, {"seed": 7, "farms": farms})["game"])
	var view: Dictionary = session.game.view(0)
	print("# ", Texts.say("SEASON_%d" % view["season"]), ", Tage ", view["me"]["days"], ", ", Texts.money(view["me"]["money"]), ", ", Texts.say("WEATHER_" + str(view["weather"]).to_upper()))
	for cow: Dictionary in view["me"]["cows"]:
		_do({"type": "care", "cow": cow["id"]})
	_do({"type": "sow", "field": 2, "crop": "oats"})
	_do({"type": "sow", "field": 3, "crop": "oats"})
	_do({"type": "market_day"})
	_do({"type": "sell_good", "good": "rye", "qty": 5})
	var offer: Dictionary = session.game.view(0)["offers"][0]
	print("# offers[0] = ", JSON.stringify(offer))
	_do({"type": "look", "cow": offer["id"], "aspect": "age"})
	_do({"type": "look", "cow": offer["id"], "aspect": "health"})
	_do({"type": "look", "cow": offer["id"], "aspect": "milk"})
	_do({"type": "haggle_buy", "cow": offer["id"]})
	_do({"type": "complain", "what": "health"})
	_do({"type": "silence"})
	var n: Dictionary = session.game.view(0)["negotiation"]
	if not n.is_empty() and n["status"] == "open":
		_do({"type": "bid", "amount": int(n["price"]) * 6 / 10})
	print("# negotiation = ", JSON.stringify(session.game.view(0)["negotiation"]))
	if not session.game.view(0)["negotiation"].is_empty():
		_do({"type": "shake"})
	_do({"type": "care", "cow": offer["id"]})
	_do({"type": "end_turn"})
	while session.step():
		pass
	view = session.game.view(0)
	print("# ", Texts.say("SEASON_%d" % view["season"]), ", ", Texts.money(view["me"]["money"]), ", report:")
	for e: Dictionary in view["report"]:
		print("    ", Texts.say(e["key"], e["args"]))
	print("# state_hash = ", session.game.state_hash())
	quit()


func _do(move: Dictionary) -> void:
	move["farm"] = 0
	session.controllers[0].submit(move)
	session.step()
	var r: Dictionary = session.last_result
	print(JSON.stringify(move), "" if r["ok"] else "   -> " + str(r["reason"]) + ": " + Texts.reason(r["reason"]))
	for e: Dictionary in r["events"]:
		print("    ", Texts.say(e["key"], e["args"]))
