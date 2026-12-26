extends "res://tests/case.gd"

const RuleAi := preload("res://control/rule_ai.gd")


## Alle vorgeschlagenen Pläne müssen gültig sein, nicht nur der gewählte – später wählt vielleicht ein Sprachmodell.
func test_all_plans_are_valid() -> void:
	var tried: Dictionary = {}
	var wanted: Array = ["corvee_work", "corvee_pay", "harvest_helped", "harvest_alone", "sow_rest", "sow_full", "sell_all", "hold_grain", "look", "bid", "buy", "list_cow", "unlist_cow", "sell_market", "ask_land", "manure", "buy_tool", "build", "repair", "take_deliver", "bet", "hunt_cow", "deliver", "deliver_part"]
	# Manche Pläne sind selten (Teillieferung). Nach vier Partien geht es weiter, bis jeder einmal vorkam, höchstens dreißig.
	for start: int in range(31, 61):
		if start > 34 and wanted.all(func(id: String) -> bool: return tried.has(id)):
			break
		var game: Game = new_game(start, 4, "rule")
		var session: Session = Session.for_game(game)
		for i: int in 2500:
			if game.is_over():
				break
			var who: int = game.current_farm()
			if i % 3 == 0:
				var view: Dictionary = game.view(who)
				# Am Rundenanfang steht die Steuerung noch auf dem alten Arbeitsschritt, dann antwortet eine frische.
				var asked: RefCounted = session.controllers[who]
				if asked._round != int(view["round"]):
					asked = RuleAi.new(game.data, asked.character)
				for plan: Dictionary in asked.plaene(view):
					var twin: Game = copy_of(game)
					tried[plan["id"]] = true
					for move: Dictionary in plan["moves"]:
						var got: Dictionary = twin.apply(move)
						ok(got["ok"], "Plan %s: %s abgelehnt mit %s" % [plan["id"], move, got["reason"]])
			session.step()
		same(session.rejections, [], "Kern lehnt Züge der Computerspieler ab")
	for id: String in wanted:
		ok(tried.has(id), "Plan kam nie vor: " + id)


## Wer zweimal nachkauft, zahlt beim zweiten Mal mehr. Bei jedem Geldbetrag muss der ganze Saatplan bezahlbar sein.
func test_seed_plan_is_affordable() -> void:
	var bought: int = 0
	for money: int in range(0, 700, 7):
		var game: Game = new_game(3, 4, "rule")
		var farm: Dictionary = game.state["farms"][0]
		farm["money"] = money
		farm["stock"]["oats"] = 0
		for field: Dictionary in farm["fields"]:
			field["crop"] = ""
		var ai := RuleAi.new(game.data, game.data["characters"]["zocker"])
		for plan: Dictionary in ai._plans_sow(game.view(0)):
			var twin: Game = copy_of(game)
			for move: Dictionary in plan["moves"]:
				bought += 1 if move["type"] == "buy_good" else 0
				same(twin.apply(move)["reason"], "", "mit %d Pfennig: %s" % [money, move])
	ok(bought > 100, "Test hat kaum Käufe gesehen: %d" % bought)


func test_hay_plan_is_affordable() -> void:
	var some: int = 0
	for money: int in range(0, 2500, 25):
		var game: Game = new_game(3, 8, "rule")
		game.state["round"] = 3
		var farm: Dictionary = game.state["farms"][0]
		farm["money"] = money
		for i: int in 10:
			var cow: Dictionary = farm["cows"][0].duplicate(true)
			cow["id"] = 900 + i
			farm["cows"].append(cow)
		var ai := RuleAi.new(game.data, game.data["characters"]["kuhnaerrin"])
		for plan: Dictionary in ai._plans_hay(game.view(0)):
			some += 1 if plan["id"] == "buy_some_hay" else 0
			var twin: Game = copy_of(game)
			for move: Dictionary in plan["moves"]:
				same(twin.apply(move)["reason"], "", "mit %d Pfennig: %s" % [money, move])
	ok(some > 10, "Test hat kaum Teilkäufe gesehen: %d" % some)


## Die Charaktere müssen sich im Verhalten unterscheiden, nicht nur im Namen.
func test_characters_differ() -> void:
	var sums: Dictionary = {}
	# Mit nur zwölf Partien entscheidet beim Handeln in jedem vierten Fall der Zufall.
	for start: int in range(50, 98):
		var session: Session = Session.for_game(new_game(start, 4, "rule"))
		session.run_to_end()
		for farm: Dictionary in session.game.state["farms"]:
			var s: Dictionary = sums.get_or_add(farm["character"], {"looks": 0, "bought": 0, "cows": 0, "reputation": 0})
			s["looks"] += int(farm["stats"]["looks"])
			s["bought"] += int(farm["stats"]["bought"]) + int(farm["stats"]["near_bought"]) + int(farm["stats"]["sold"]) + int(farm["stats"]["near_sold"])
			s["cows"] += (farm["cows"] as Array).size()
			s["reputation"] += int(farm["reputation"])
	ok(sums["kuhnaerrin"]["cows"] > sums["geizhals"]["cows"] * 5 / 4, "Kuhnärrin hat die meisten Kühe: %s" % [sums])
	# Gemessen über je 48 bis 96 Partien liegt das Verhältnis zwischen 1,2 und 1,43, auch ohne Änderung am Spiel. Ein Fünftel reicht als Abstand.
	ok(sums["zocker"]["bought"] > sums["geizhals"]["bought"] * 6 / 5, "Zocker handelt am meisten: %s" % [sums])
	ok(sums["aberglaeubischer"]["reputation"] > sums["zocker"]["reputation"], "Zocker flunkert, der Abergläubische nicht: %s" % [sums])


func test_superstition_shows() -> void:
	var black: int = 0
	var others: int = 0
	for start: int in range(70, 78):
		var s: Session = Session.for_game(new_game(start, 4, "rule"))
		while not s.game.is_over():
			var who: int = s.game.current_farm()
			var before: Array = s.game.state["offers"].filter(func(o: Dictionary) -> bool: return o["cow"]["color"] == "COLOR_BLACK").map(func(o: Dictionary) -> int: return o["cow"]["id"])
			s.step()
			if s.last_result["events"].any(func(e: Dictionary) -> bool: return e["key"] in ["COW_BOUGHT", "BID_YES"]) and before.has(s.game.state["farms"][who]["cows"][-1]["id"]):
				if s.game.state["farms"][who]["character"] == "aberglaeubischer":
					black += 1
				else:
					others += 1
	ok(others > 0, "es gab gar keine schwarzen Kühe zu kaufen")
	same(black, 0, "Der Abergläubische kauft keine schwarze Kuh")


## Schmied, Zimmerei und Kontor: Jeder geht anders damit um.
func test_characters_differ_in_town() -> void:
	var sums: Dictionary = {}
	for start: int in range(50, 62):
		var session: Session = Session.for_game(new_game(start, 4, "rule"))
		session.run_to_end()
		for move: Dictionary in session.log:
			var s: Dictionary = sums.get_or_add(session.game.state["farms"][move["farm"]]["character"], {"house": 0, "repairs": 0, "buys": 0, "taken": 0})
			s["house"] += 1 if move.get("building", "") == "house" else 0
			s["repairs"] += (move["buildings"] as Array).size() if move["type"] == "repair" else 0
			s["buys"] += 1 if move["type"] == "buy_tool" else 0
			s["taken"] += 1 if move["type"] == "take_contract" else 0
	for who: String in sums:
		ok(sums[who]["buys"] > 0 and sums[who]["taken"] > 0 and sums[who]["repairs"] > 0, "%s geht nie ins Dorf: %s" % [who, sums[who]])
	ok(sums["zocker"]["house"] > 0 and sums["geizhals"]["house"] == 0, "Der Zocker zeigt, was er hat, der Geizhals nicht: %s" % [sums])
	ok(sums["geizhals"]["repairs"] > sums["zocker"]["repairs"], "Der Geizhals flickt früh, der Zocker spät: %s" % [sums])


func test_human_waits() -> void:
	var game: Game = new_game(3)
	var session: Session = Session.for_game(game)
	ok(not session.step(), "Mensch hat noch nichts gesagt")
	session.controllers[0].submit({"farm": 0, "type": "end_turn"})
	ok(session.step(), "Zug angenommen")
	same(game.current_farm(), 1, "nächster Hof")


func test_stuck_controller_cannot_block() -> void:
	var session: Session = Session.for_game(new_game(3))
	session.controllers[0] = Endless.new()
	for i: int in 500:
		session.step()
	same(session.game.current_farm(), 1, "Endlosschleife einer Steuerung wird beendet")


class Endless extends "res://control/controller.gd":
	func next_moves(view: Dictionary) -> Array:
		return [{"farm": view["farm"], "type": "buy_good", "good": "rye", "qty": 1}]


## Verderb geht vor dem Füttern ab: Ein Computerhof mit großem Stall kauft und behält so viel Heu, dass keine Kuh hungert.
func test_winter_hay_survives_spoiling() -> void:
	var winters: Array = []
	for id: String in epoch()["weather_by_id"]:
		if id.begins_with("winter"):
			winters.append(id)
	ok(winters.size() > 1, "Winterwetter gefunden")
	for weather: String in winters:
		for stored: int in [0, 200]:
			var game: Game = new_game(4, 4, "rule")
			to_season(game, 3)
			game.state["weather"] = weather
			var who: int = game.current_farm()
			var farm: Dictionary = game.state["farms"][who]
			var model: Dictionary = farm["cows"][0]
			model["quirks"] = []
			model["revealed"] = true
			model["age"] = 20
			farm["cows"] = [model]
			while (farm["cows"] as Array).size() < 16:
				var cow: Dictionary = model.duplicate(true)
				cow["id"] = 900000 + (farm["cows"] as Array).size()
				cow["age"] = 20
				farm["cows"].append(cow)
			farm["money"] = 100000
			farm["stock"]["hay"] = stored
			farm["stock"]["rye"] = 200
			var session: Session = Session.for_game(game)
			while not game.is_over() and game.current_farm() == who:
				session.step()
			game.state["report"] = []
			var round_: int = game.state["round"]
			while not game.is_over() and int(game.state["round"]) == round_:
				session.step()
			var hungry: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY" and int(e["to"]) == who)
			same(hungry.size(), 0, "%s, %d Heu im Lager" % [weather, stored])
