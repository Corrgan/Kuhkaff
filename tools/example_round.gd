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
	_do({"type": "sell_good", "good": "rye", "qty": 5})
	var offer: Dictionary = session.game.view(0)["offers"][0]
	print("# offers[0] = ", JSON.stringify(offer))
	_do({"type": "look", "cow": offer["id"]})
	print("# offers[0] = ", JSON.stringify(session.game.view(0)["offers"][0]))
	_do({"type": "bid_cow", "cow": offer["id"], "amount": int(offer["ask"]) * 8 / 10})
	if session.game.view(0)["me"]["cows"].size() < 3:
		_do({"type": "buy_cows", "cows": [offer["id"]]})
	var own: Dictionary = session.game.view(0)["me"]["cows"][0]
	_do({"type": "list_cow", "cow": own["id"], "price": int(own["value"]) * 12 / 10, "floor": own["value"], "told": own["quirks"]})
	_do({"type": "care", "cow": offer["id"]})
	var stock: Dictionary = session.game.view(0)["me"]["stock"]
	var notices: Array = session.game.view(0)["office"]["notices"].filter(func(c: Dictionary) -> bool: return int(c["due_in"]) > 0 and int(stock.get(c["good"], 0)) >= 2)
	var notice: Dictionary = notices[0]
	print("# aus office.notices: ", JSON.stringify(notice))
	_do({"type": "take_contract", "contract": notice["id"]})
	_do({"type": "deliver", "contract": notice["id"], "qty": 2, "cow": 0})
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
