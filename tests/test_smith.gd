extends "res://tests/case.gd"
## Regel 13, Schmied. Preise in Pfennig, 12 = 1 Groschen.

const Smith := preload("res://core/smith.gd")


func test_prices_and_effects_as_agreed() -> void:
	var data: Dictionary = epoch()
	same(data["tools"].keys(), ["dung_fork", "scythe", "plough", "wagon"], "Angebot")
	same(data["tools"].values().map(func(t: Dictionary) -> int: return int(t["price"]) / 12), [6, 10, 18, 36], "Preise in Groschen")
	same(Smith.work(data, [], "manure"), {"days": 1, "batch": 1}, "Mist ohne Forke")
	same(Smith.work(data, ["dung_fork"], "manure"), {"days": 1, "batch": 2}, "Mist mit Forke")
	for row: Array in [["mow", "scythe", 3, 2], ["sow", "plough", 2, 1], ["harvest", "wagon", 3, 2]]:
		same(Smith.work(data, [], row[0])["days"], row[2], row[0] + " ohne")
		same(Smith.work(data, ["dung_fork", "scythe", "plough", "wagon"], row[0])["days"], row[3], row[0] + " mit")


func test_buy_once_and_only_with_money() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 215
	refuse(game, {"farm": 0, "type": "buy_tool", "tool": "plough"}, "no_money")
	refuse(game, {"farm": 0, "type": "buy_tool", "tool": "pferd"}, "no_such_tool")
	farm["money"] = 500
	accept(game, {"farm": 0, "type": "buy_tool", "tool": "plough"})
	same(farm["money"], 500 - 216, "bezahlt")
	refuse(game, {"farm": 0, "type": "buy_tool", "tool": "plough"}, "already_owned")
	same(farm["days"], 20, "Einkaufen kostet keine Arbeitstage")
	same(game.state["farms"][1]["tools"], [], "gilt nur für den eigenen Hof")


func test_work_gets_shorter() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 5000
	accept(game, {"farm": 0, "type": "sow", "field": 2, "crop": "oats"})
	same(farm["days"], 18, "Bestellen ohne Pflug")
	accept(game, {"farm": 0, "type": "buy_tool", "tool": "plough"})
	accept(game, {"farm": 0, "type": "sow", "field": 3, "crop": "oats"})
	same(farm["days"], 17, "Bestellen mit Pflug")
	for tool: String in ["scythe", "wagon"]:
		accept(game, {"farm": 0, "type": "buy_tool", "tool": tool})
	to_season(game, Closing.SUMMER)
	while game.current_farm() != 0:
		end_turns(game, 1)
	farm["days"] = 4
	accept(game, {"farm": 0, "type": "harvest", "field": 0})
	accept(game, {"farm": 0, "type": "mow", "meadow": 0})
	same(farm["days"], 0, "Ernten 2 und Mähen 2")
	refuse(game, {"farm": 0, "type": "mow", "meadow": 1}, "no_days")


## Der zweite Acker ist im bezahlten Tag mit drin, auch wenn sonst kein Tag mehr da ist. Der halbe Tag verfällt am Rundenende.
func test_dung_fork_covers_two_fields() -> void:
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["manure"] = 60
	farm["days"] = 3
	accept(game, {"farm": 0, "type": "manure", "field": 0})
	same(farm["days"], 2, "ohne Forke")
	accept(game, {"farm": 0, "type": "buy_tool", "tool": "dung_fork"})
	accept(game, {"farm": 0, "type": "manure", "field": 1})
	same(farm["days"], 1, "erster Acker mit Forke")
	accept(game, {"farm": 0, "type": "manure", "field": 2})
	same(farm["days"], 1, "zweiter Acker ohne Aufpreis")
	accept(game, {"farm": 0, "type": "manure", "field": 3})
	same(farm["days"], 0, "dritter Acker kostet wieder")
	same(game.view(0)["me"]["work"]["manure"], {"days": 1, "batch": 2, "next": 0}, "Sicht kennt den halben Tag")
	accept(game, {"farm": 0, "type": "manure", "field": 4})
	refuse(game, {"farm": 0, "type": "manure", "field": 5}, "no_days")
	farm["days"] = 1
	accept(game, {"farm": 0, "type": "manure", "field": 5})
	end_turns(game, 4)
	same(farm["work_left"]["manure"], 0, "halber Tag verfällt")


func test_view_tells_all() -> void:
	var game: Game = new_game()
	game.state["farms"][0]["money"] = 130
	accept(game, {"farm": 0, "type": "buy_tool", "tool": "scythe"})
	var tools: Array = game.view(0)["smith"]["tools"]
	same(tools.map(func(t: Dictionary) -> String: return t["reason"]), ["no_money", "already_owned", "no_money", "no_money"], "Gründe")
	same(tools[1]["effects"], [{"key": "EFFECT_DAYS_MOW", "args": {"before": 3, "after": 2}}], "Wirkung bleibt nach dem Kauf lesbar")
	same(tools[0]["effects"], [{"key": "EFFECT_BATCH_MANURE", "args": {"before": 1, "after": 2}}], "Forke")
	same(game.view(1)["farms"][0].has("tools"), false, "Ausrüstung ist nicht öffentlich")
