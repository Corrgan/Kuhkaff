extends "res://tests/case.gd"
## Befunde der unabhängigen Prüfung.

const MOD: String = "user://mod_findings"


## Wahres „wird teurer“: in der Leserunde steht der Preis noch wie ohne Ruck, erst danach läuft er.
func test_rumour_comes_before_the_price() -> void:
	var calm: Dictionary = epoch()
	calm["rules"]["rumour"]["shock_percent"] = 0
	var checked: int = 0
	for start: int in range(1, 40):
		var game: Game = new_game(start)
		var twin: Game = copy_of(game)
		twin.data = calm
		end_turns(game, 4)
		end_turns(twin, 4)
		var good: String = game.state["rumour"]["good"]
		if not game.state["rumour"]["up"] or int(game.state["market"][good]["shock"]) <= 100:
			continue
		same(game.state["market"][good]["level"], twin.state["market"][good]["level"], "Leserunde, Start %d" % start)
		end_turns(game, 4)
		end_turns(twin, 4)
		ok(int(game.state["market"][good]["level"]) > int(twin.state["market"][good]["level"]), "Folgerunde, Start %d" % start)
		checked += 1
	ok(checked >= 5, "zu wenige wahre Gerüchte: %d" % checked)


func _end_now(game: Game) -> void:
	game.state["round"] = int(game.state["rounds"]) - 1
	Closing._check_end(game.data, game.state)


func _fall(game: Game, i: int, round_: int) -> void:
	var farm: Dictionary = game.state["farms"][i]
	farm["alive"] = false
	farm["money"] = 0
	farm["cows"] = []
	farm["bust"] = 3
	farm["bust_rounds"] = [round_]


func test_the_living_stand_before_the_fallen() -> void:
	for goal: String in Game.GOALS:
		var game: Game = new_game()
		game.state["goal"] = {"type": goal, "target": 999999}
		for i: int in 3:
			_fall(game, i, 3 + i)
		game.state["farms"][3]["cows"] = []
		game.state["farms"][3]["money"] = 0
		_end_now(game)
		same(game.state["ranking"].map(func(r: Array) -> int: return r[1]), [3, 2, 1, 0], "Rangfolge " + goal)


func test_nobody_wins_when_all_fall() -> void:
	var game: Game = new_game()
	for i: int in 4:
		_fall(game, i, 5)
	_end_now(game)
	same(game.state["report"][-1]["key"], "GAME_OVER_NOBODY", "Meldung ohne Sieger")


func test_tie_goes_to_reputation() -> void:
	var game: Game = new_game()
	game.state["goal"] = {"type": "breeder", "target": 0}
	game.state["farms"][2]["reputation"] = 60
	_end_now(game)
	same(game.state["ranking"].map(func(r: Array) -> int: return r[1]), [2, 0, 1, 3], "Gleichstand: erst Ansehen, dann Nummer")


## Der Anfang geht reihum unter den Lebenden. Mit nur zwei Höfen wechseln sie sich streng ab.
func test_order_after_a_fall() -> void:
	for setup: Array in [[4, [2]], [4, [1, 3]], [5, [1]], [5, [0, 3]]]:
		var game: Game = new_game(1, setup[0])
		var counts: Dictionary = {}
		var autumn: Dictionary = {}
		var before: int = -1
		for r: int in 40:
			# Erst nach ein paar Runden fallen die Höfe, damit auch der Übergang geprüft wird.
			if r == 6:
				for i: int in setup[1]:
					_fall(game, i, r)
			for farm: Dictionary in game.state["farms"]:
				farm["money"] = 100000
			end_turns(game, (game.state["order"] as Array).size())
			if game.is_over():
				break
			var first: int = game.state["order"][0]
			var where: String = "%s, Runde %d" % [setup, r + 1]
			ok(game.state["farms"][first]["alive"], "Gefallener fängt an: " + where)
			ok(first != before, "zweimal hintereinander derselbe: " + where)
			before = first
			if r >= 6:
				counts[first] = int(counts.get(first, 0)) + 1
				if Closing.season(game.state) == Closing.AUTUMN:
					autumn[first] = true
		var alive: int = int(setup[0]) - (setup[1] as Array).size()
		same(counts.size(), alive, "%s: jeder fängt einmal an" % [setup])
		ok(counts.values().max() - counts.values().min() <= 2, "%s: Anfänge ungleich %s" % [setup, counts])
		if alive > 2:
			same(autumn.size(), alive, "%s: Herbst trifft nicht alle" % [setup])


func test_found_quirk_stays_while_listed() -> void:
	var data: Dictionary = epoch()
	data["quirks"]["kicker"]["find_percent"] = 100
	var game: Game = new_game(8, 4, "human", data)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 100000
		farm["stock"]["rye"] = 100
	var cow: Dictionary = game.state["farms"][0]["cows"][0]
	cow["quirks"] = ["kicker"]
	accept(game, {"farm": 0, "type": "list_cow", "cow": cow["id"], "price": 600, "floor": 500, "told": []})
	end_turns(game, 1)
	accept(game, {"farm": 1, "type": "look", "cow": cow["id"]})
	end_turns(game, 4)
	while game.current_farm() != 1:
		end_turns(game, 1)
	var offer: Dictionary = game.view(1)["offers"].filter(func(o: Dictionary) -> bool: return o["id"] == cow["id"])[0]
	same(offer["found"], ["kicker"], "Macke vergessen")
	same(offer["looked"], false, "Die Spannen sind verfallen")
	accept(game, {"farm": 1, "type": "buy_cows", "cows": [cow["id"]]})
	same(game.state["farms"][0]["lies"], [], "Selbst Entdecktes wurde nicht untergejubelt")


## Jeder Fall einzeln: ablehnen mit Grund, ohne Laufzeitfehler.
func test_broken_states_are_refused() -> void:
	var game: Game = new_game(17, 4, "rule")
	var session: Session = Session.for_game(game)
	while int(game.state["round"]) < 6:
		session.step()
	ok(Game.from_json(game.data, game.to_json())["ok"], "der heile Stand lädt")
	var cases: Array = [
		[["data_hash"], 5], [["phase"], "quatsch"], [["weather"], "quatsch"], [["harvest_grade"], -7], [["harvest_grade"], 3], [["rounds"], 999999],
		[["farms", 0, "money"], -1], [["farms", 0, "stock", "rye"], -500], [["farms", 0, "manure"], -1], [["farms", 0, "fields", 0, "crop"], "quatsch"],
		[["farms", 0, "cows", 0, "quirks"], ["quatsch"]], [["farms", 0, "cows", 0, "quirks"], [5]], [["farms", 0, "cows", 0, "breed"], "quatsch"],
		[["offers", 0, "cow", "quirks"], ["quatsch"]], [["offers", 0, "cow"], {}], [["offers", 0, "trader"], 99], [["traders", 0, "type"], "quatsch"],
		[["rumour"], {"good": "quatsch", "up": true}], [["rumour"], {"good": 5, "up": true}], [["goal", "type"], "quatsch"],
	]
	for case: Array in cases:
		var saved: Dictionary = Canon.parse(game.to_json())["value"]
		var at: Variant = saved
		for i: int in (case[0] as Array).size() - 1:
			at = at[case[0][i]]
		at[case[0][-1]] = case[1]
		var got: Dictionary = Game.from_json(game.data, Canon.to_text(saved))
		ok(not got["ok"] and got["reason"] != "", "angenommen: %s = %s" % case)


## Der Spielstand darf kein Geld unter null kennen, also darf es auch zwischen zwei Zügen keins geben.
func test_money_never_below_zero_between_moves() -> void:
	var lowest: int = 0
	for start: int in [3, 17, 29]:
		var session: Session = Session.for_game(new_game(start, 6, "rule"))
		while session.step():
			for farm: Dictionary in session.game.state["farms"]:
				lowest = mini(lowest, int(farm["money"]))
	same(lowest, 0, "kleinster Kontostand")


func test_schema_limits() -> void:
	var raw: Dictionary = {}
	for part: String in Loader.PARTS:
		raw[part] = Canon.parse(FileAccess.get_file_as_string("res://data/lehnszeit/%s.json" % part))["value"]
	raw["characters"][0]["land"] = "castle"
	ok(Schema.check(raw).any(func(e: Dictionary) -> bool: return e["args"]["path"] == "characters[0].land"), "land=castle angenommen")
	raw["characters"][0]["land"] = "field"
	raw["species"][0]["feed_adult"] = 0
	ok(Schema.check(raw).any(func(e: Dictionary) -> bool: return e["args"]["path"] == "species[0].feed_adult"), "feed_adult=0 angenommen")


func test_mod_with_number_as_id() -> void:
	DirAccess.make_dir_recursive_absolute(MOD)
	var file := FileAccess.open(MOD + "/goods.json", FileAccess.WRITE)
	file.store_string('[{"id": 5, "base": 9}]')
	file.close()
	var got: Dictionary = Loader.load_epoch("res://data/lehnszeit", [MOD])
	ok(not got.is_empty() and not got["ok"], "Mod mit Zahl als id angenommen")
	ok(not got.is_empty() and got["errors"].any(func(e: Dictionary) -> bool: return e["key"] == "DATA_ERR_ID"), "keine passende Meldung: %s" % [got.get("errors")])


func test_seed_limit() -> void:
	var farms: Array = []
	for i: int in 4:
		farms.append({"name": "Hof %d" % i, "control": "human"})
	var data: Dictionary = epoch()
	for bad: int in [1000000, 9007199254740993, -1000000]:
		same(Game.check_config(data, {"seed": bad, "farms": farms}), "config_seed", "Startwert %d" % bad)
	same(Game.check_config(data, {"seed": 999999, "farms": farms}), "", "größter Startwert")


## Regel 7: Wer Korn lagert, verdient daran. 40 Scheffel im Herbst eingelagert und im Frühling verkauft
## bringen nach Schwund 10 bis 20 % mehr, und der Frühling ist die teuerste Jahreszeit.
func test_storing_grain_pays() -> void:
	for good: String in ["rye", "oats"]:
		_storing_pays(good)


func _storing_pays(good: String) -> void:
	var autumn_sum: int = 0
	var spring_sum: int = 0
	var level: Array = [0, 0, 0, 0]
	# Ohne Krankheit: Sonst wartet ein Hof mittendrin auf die Wahl des Erben, und die Schleife hängt.
	var healthy: Dictionary = epoch()
	healthy["rules"]["family"]["cough_percent"] = 0
	healthy["rules"]["family"]["cough_old_percent"] = 0
	for start: int in range(1, 31):
		var game: Game = new_game(start, 4, "human", healthy)
		for year: int in 3:
			_stocked_to(game, Closing.AUTUMN, good)
			var held: Game = copy_of(game)
			var before: int = game.state["farms"][0]["money"]
			accept(game, {"farm": 0, "type": "sell_good", "good": good, "qty": 40})
			autumn_sum += int(game.state["farms"][0]["money"]) - before
			for g: Game in [game, held]:
				to_season(g, Closing.SPRING)
				while g.current_farm() != 0:
					end_turns(g, 1)
			var more: int = int(held.state["farms"][0]["stock"][good]) - int(game.state["farms"][0]["stock"][good])
			before = held.state["farms"][0]["money"]
			accept(held, {"farm": 0, "type": "sell_good", "good": good, "qty": more})
			spring_sum += int(held.state["farms"][0]["money"]) - before
			for i: int in 4:
				level[Closing.season(game.state)] += int(game.state["market"][good]["level"])
				_stocked_to(game, (Closing.season(game.state) + 1) % 4, good)
	var gain: int = (spring_sum - autumn_sum) * 1000 / autumn_sum
	ok(gain >= 100 and gain <= 200, "Lagern (%s) bringt %d Promille (Herbst %d, Frühling %d)" % [good, gain, autumn_sum, spring_sum])
	ok(level[Closing.SPRING] == level.max(), "Frühling ist am teuersten (%s): %s" % [good, level])


## Volle Kassen und Speicher, damit kein Notverkauf die Preise verschiebt.
func _stocked_to(game: Game, season: int, good: String = "rye") -> void:
	while true:
		for farm: Dictionary in game.state["farms"]:
			farm["money"] = 100000
			farm["stock"]["rye"] = 100
			farm["stock"][good] = 100
		if Closing.season(game.state) == season and game.current_farm() == 0:
			return
		end_turns(game, 1)


## Vor Martini alles Geld in Kühe zu stecken darf sich nicht lohnen: Die Kühe über dem Anfangsbestand werden
## notverkauft, bevor die Verwandtschaft hilft. Ohne Notverkauf brachte der Trick im Mittel 726 Pfennig mehr Vermögen.
## Ganz auf null kommt er nicht: Die Hilfe von 40 Gr ist mehr, als manchem ehrlichen Hof nach dem Zins bleibt.
func test_broke_on_purpose_hardly_pays() -> void:
	var gain: int = 0
	for start: int in range(1, 41):
		var worth: Array = []
		for trick: bool in [false, true]:
			worth.append(_martinmas(start, trick))
		gain += worth[1] - worth[0]
	ok(gain / 40 <= 120, "im Mittel %d Pfennig mehr als ehrlich" % [gain / 40])


## Der Fall des Prüfers: 1000 Pfennig vor Martini, entweder behalten oder ganz in Kühe stecken.
func _martinmas(start: int, trick: bool) -> int:
	var game: Game = new_game(start)
	to_season(game, Closing.AUTUMN)
	while game.current_farm() != 0:
		end_turns(game, 1)
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 1000
	farm["stock"] = {"rye": 6, "oats": 0, "hay": 0, "milk": 0}
	farm["corvee"] = "work"
	var again: bool = trick
	while again:
		again = false
		for offer: Dictionary in game.view(0)["offers"]:
			if int(offer["ask"]) <= int(farm["money"]):
				accept(game, {"farm": 0, "type": "buy_cows", "cows": [offer["id"]]})
				again = true
				break
	var round_: int = game.state["round"]
	while int(game.state["round"]) == round_:
		end_turns(game, 1)
	return Closing.wealth(game.data, game.state, farm)


## Decken die überzähligen Kühe die Schulden, ist es keine Pleite, aber eine eigene Meldung. Die wertvollsten bleiben.
func test_forced_sale_covers_the_debt() -> void:
	var game: Game = new_game(5)
	var farm: Dictionary = game.state["farms"][0]
	for i: int in 2:
		var cow: Dictionary = farm["cows"][0].duplicate(true)
		cow["id"] = game.state["next_id"]
		cow["milk"] = 100
		game.state["next_id"] += 1
		farm["cows"].append(cow)
	var kept: Array = [farm["cows"][0]["id"], farm["cows"][1]["id"]]
	farm["money"] = -10
	farm["stock"] = {"rye": 40, "oats": 0, "hay": 0, "milk": 0}
	Closing._insolvency(game.data, game.state, 0, farm)
	same(int(farm["money"]) >= 0, true, "gedeckt")
	same(farm["bust"], 0, "keine Pleite")
	farm["money"] = -10
	farm["stock"]["rye"] = 0
	game.state["report"] = []
	Closing._insolvency(game.data, game.state, 0, farm)
	same([farm["cows"].size(), farm["bust"]], [3, 0], "eine Kuh reicht")
	same(game.state["report"].map(func(e: Dictionary) -> String: return e["key"]), ["CLOSE_FORCED_SALE"], "eigene Meldung")
	farm["money"] = -100000
	Closing._insolvency(game.data, game.state, 0, farm)
	same([farm["cows"].size(), farm["bust"]], [2, 1], "reicht es nicht, geht es weiter wie bisher")
	ok(farm["cows"].all(func(c: Dictionary) -> bool: return kept.has(c["id"])), "die wertvollsten bleiben")
