extends "res://tests/case.gd"
## Computerhöfe und Winterfutter: wählen, kaufen, zurückhalten.

const RuleAi := preload("res://control/rule_ai.gd")


## Ein Computerhof am Zug, bekannter Stall, sonst alles leer.


func _stable_farm(season: int, cows: int, stock: Dictionary, money: int, start: int = 4) -> Game:
	var game: Game = new_game(start, 4, "rule")
	to_season(game, season)
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	var model: Dictionary = farm["cows"][0].merged({"age": 20, "health": 60, "milk": 400, "quirks": [], "revealed": true}, true)
	farm["cows"] = range(cows).map(func(i: int) -> Dictionary: return model.duplicate(true).merged({"id": 900000 + i}, true))
	farm["money"] = money
	# Kein Zukauf: Von einer frisch gekauften Kuh kennt der Hof den Appetit nicht.
	game.state["offers"] = []
	farm["stock"].merge({"rye": 0, "oats": 0, "hay": 0}, true)
	farm["stock"].merge(stock, true)
	return game

func _ai(game: Game, who: String) -> RuleAi:
	return RuleAi.new(game.data, game.data["characters"][who])

## Jeder Plan am Heuschober gilt und ist bezahlbar, auch wenn erst gewählt und dann gekauft wird.


func test_feed_plans_are_valid() -> void:
	var seen: Dictionary = {}
	for season: int in [Closing.AUTUMN, Closing.WINTER]:
		for who: String in epoch()["character_list"]:
			for money: int in [0, 150, 400, 900, 3000]:
				for stock: Dictionary in [{}, {"oats": 200}, {"rye": 250}, {"hay": 300, "oats": 90}, {"hay": 90, "rye": 60, "oats": 120}]:
					var game: Game = _stable_farm(season, 5, stock, money)
					var ai: RuleAi = _ai(game, who)
					var me: int = game.current_farm()
					var plans: Array = ai._plans_hay(game.view(me))
					if not plans.is_empty() and plans[0]["id"] == "feed":
						same(plans.size(), 1, "erst wählen")
						accept(game, plans[0]["moves"][0])
						plans = ai._plans_hay(game.view(me))
						ok(plans.is_empty() or plans[0]["id"] != "feed", "die Wahl steht danach fest: %s" % [plans])
					var choice: Dictionary = game.state["farms"][me]["fodder"]
					seen["heu" if choice["oats"] + choice["rye"] == 0 else "getreide" if choice["oats"] + choice["rye"] == 100 else "gemischt"] = true
					for plan: Dictionary in plans:
						var twin: Game = copy_of(game)
						for move: Dictionary in plan["moves"]:
							seen[plan["id"]] = true
							same(twin.apply(move)["reason"], "", "%s, %d Pf, %s: %s" % [who, money, stock, move])
							ok(season == Closing.WINTER or move.get("good", "hay") == "hay", "im Herbst wird nur Heu gekauft")
	for what: String in ["heu", "getreide", "gemischt", "buy_hay", "buy_some_hay", "cull"]:
		ok(seen.has(what), "kam nie vor: %s in %s" % [what, seen.keys()])

## Gewählt wird nach Preis: teures Heu und viel Hafer → Hafer, billiges Heu → Heu. Wer Kühe liebt, mischt.


func test_feed_follows_the_price() -> void:
	for row: Array in [["geizhals", 25000, 4000, 400, 100], ["geizhals", 4000, 20000, 400, 0], ["kuhnaerrin", 11000, 11000, 400, 50], ["geizhals", 25000, 26000, 0, 0]]:
		var game: Game = _stable_farm(Closing.WINTER, 4, {"hay": 220, "oats": row[3], "rye": 60}, 3000)
		game.state["market"]["hay"]["level"] = row[1]
		game.state["market"]["oats"]["level"] = row[2]
		game.state["market"]["rye"]["level"] = 26000
		var best: Dictionary = _ai(game, row[0])._best_feed(game.view(game.current_farm()))
		same(best, {"oats": row[4], "rye": 0}, "Fall %s" % [row])
	var hay_only: Game = _stable_farm(Closing.WINTER, 4, {"oats": 400}, 0)
	var ai: RuleAi = _ai(hay_only, "kuhnaerrin")
	ai.closed = ["feed"]
	same(ai._best_feed(hay_only.view(hay_only.current_farm())), {"oats": 0, "rye": 0}, "abgeschaltet: nur Heu")

## Eine ganze Winterrunde: Keine Kuh hungert, solange Geld da ist, und in den Trog kommt weder Brot noch Saat.


func test_feeding_spares_bread_and_seed() -> void:
	var fed: Dictionary = {}
	for start: int in 12:
		for who: String in epoch()["character_list"]:
			for stock: Dictionary in [{"rye": 40, "oats": 40}, {"rye": 90, "oats": 150, "hay": 60}, {}]:
				var game: Game = _stable_farm(Closing.WINTER, 4, stock, 5000, start)
				var me: int = game.current_farm()
				game.state["farms"][me]["character"] = who
				var session: Session = Session.for_game(game)
				while game.current_farm() == me:
					session.step()
				var farm: Dictionary = game.state["farms"][me]
				var view: Dictionary = game.view(me)
				var left: Dictionary = {"rye": farm["stock"]["rye"], "oats": farm["stock"]["oats"]}
				# Was dieser Hof ohne Futter bis zur Ernte braucht, soweit es am Anfang da war.
				var bread: int = mini(int(stock.get("rye", 0)) + int(stock.get("oats", 0)), 2 * int(view["me"]["food_need"]))
				var choice: Dictionary = farm["fodder"].duplicate()
				game.state["report"] = []
				var round_: int = game.state["round"]
				while int(game.state["round"]) == round_:
					session.step()
				var mine: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) == me)
				var what: String = "Start %d, %s, %s, Wahl %s" % [start, who, stock, choice]
				ok(not mine.any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY"), "hungrig: " + what)
				ok(not mine.any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_FED_SHORT"), "für die Mischung nicht gereicht: " + what)
				var trough: int = 0
				for e: Dictionary in mine:
					trough += int(e["args"]["n"]) if e["key"] == "CLOSE_FED_GRAIN" else 0
				ok(left["rye"] + left["oats"] - trough >= bread, "Brot im Trog: %s, Lager %s, Trog %d, Brot %d" % [what, left, trough, bread])
				fed["Getreide" if trough > 0 else "Heu"] = true
	same(fed.size(), 2, "beides kommt vor: %s" % [fed])

## Vor dem Heuschober kommt der Speicher dran: Dort bleibt liegen, was gleich in den Trog soll.


func test_goods_keep_the_fodder() -> void:
	var kept: int = 0
	for season: int in [Closing.AUTUMN, Closing.WINTER]:
		for who: String in epoch()["character_list"]:
			var game: Game = _stable_farm(season, 4, {"rye": 120, "oats": 300, "hay": 150}, 4000)
			var me: int = game.current_farm()
			var ai: RuleAi = _ai(game, who)
			var best: Dictionary = ai._best_feed(game.view(me))
			for plan: Dictionary in ai._plans_goods(game.view(me)):
				var twin: Game = copy_of(game)
				for move: Dictionary in plan["moves"]:
					accept(twin, move)
				var grain: String = "oats" if int(best["oats"]) > 0 else "rye"
				if int(best[grain]) == 0:
					continue
				kept += 1
				var amounts: Dictionary = ai._feed_amounts(twin.view(me), best)
				same(amounts["lack"][grain], 0, "%s, Jahreszeit %d, %s: Futter verkauft" % [who, season, plan["id"]])
	ok(kept > 0, "nie Getreide gewählt")


## Brot und Saat sind kein Futter: Was davon in den Trog soll, muss vorher gekauft sein.
func test_bread_and_seed_are_no_fodder() -> void:
	var grain: int = 0
	for who: String in epoch()["character_list"]:
		for good: String in ["rye", "oats"]:
			for n: int in range(0, 120, 6):
				var game: Game = _stable_farm(Closing.WINTER, 4, {good: n, "hay": 110}, 6000)
				# Nur Getreide ist billig, dann will jeder davon füttern.
				game.state["market"]["hay"]["level"] = 28000
				game.state["market"][good]["level"] = 4000
				var me: int = game.current_farm()
				var ai: RuleAi = _ai(game, who)
				var before: int = ai._left(game.view(me), good)
				ok(n - before >= 2 * int(game.view(me)["me"]["food_need"]) or good == "oats", "Brot bis zur Ernte zählt nicht als übrig")
				for i: int in 2:
					for move: Dictionary in ai._plans_hay(game.view(me)).filter(func(p: Dictionary) -> bool: return p["id"] in ["feed", "buy_hay"]).reduce(func(all: Array, p: Dictionary) -> Array: return all + p["moves"], []):
						accept(game, move)
				var view: Dictionary = game.view(me)
				if int(view["me"]["fodder"]["share"][good]) == 0:
					continue
				grain += 1
				ok(ai._left(view, good) - int(view["me"]["reserve"][good]["fodder"]) >= mini(0, before), "%s, %d %s: %d übrig, davon %d in den Trog, vorher %d" % [who, n, good, ai._left(view, good), view["me"]["reserve"][good]["fodder"], before])
	ok(grain > 50, "zu selten Getreide: %d" % grain)
