extends "res://tests/case.gd"
## Winterfutter: Heu in Bund, Preis je Fuder, Bedarf und Schwund, und die Stände der Testversionen in alten Fudern.

const Fodder := preload("res://core/fodder.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Words := preload("res://ui/words.gd")
const CowsPage := preload("res://ui/pages/cows.gd")
const Texts := preload("res://io/texts.gd")
const Trough := preload("res://ui/yard_trough.gd")
const Pen := preload("res://ui/pen.gd")
const Match := preload("res://ui/match.gd")
const Reserve := preload("res://core/reserve.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const NR4: String = "res://tests/faelle/nr4_winter.json"
const NR5: String = "res://tests/faelle/nr5_fruehling.json"


# --- Preis je Fuder, Menge in Bund ----------------------------------------------------------------

## So rechnete der Markt, bevor es „lot“ gab: Grundpreis und Druck je Stück.
func _by_piece(data: Dictionary, farms: int, good: String, level: int, qty: int, buying: bool, percent: int) -> Dictionary:
	var g: Dictionary = data["goods"][good]
	var step: int = maxi(1, int(g["impact"]) * 4 / farms)
	var sign_: int = 1 if buying else -1
	var moving: int = mini(qty, absi(int(g["level_max" if buying else "level_min"]) - level) / step)
	var end_level: int = level + sign_ * step * moving
	var raw: int = int(g["base"]) * (moving * level + sign_ * step * (moving * (moving + 1) / 2) + (qty - moving) * end_level) * percent
	return {"total": maxi(1, (raw + 999999) / 1000000) if buying else raw / 1000000, "level": end_level}


func _quote(data: Dictionary, farms: int, good: String, level: int, qty: int, buying: bool, percent: int) -> Dictionary:
	var many: Array = []
	many.resize(farms)
	return Market.quote(data, {"market": {good: {"level": level}}, "farms": many}, good, qty, buying, percent)


func test_goods_by_the_piece_cost_as_before() -> void:
	var data: Dictionary = epoch()
	var r: Array = Rng.seeded(12)
	for good: String in data["goods"]:
		if good == "hay":
			continue
		same(data["goods"][good]["lot"], 1, good + " zählt einzeln")
		for i: int in 400:
			var farms: int = Rng.between(r, 4, 8)
			var level: int = Rng.between(r, data["goods"][good]["level_min"], data["goods"][good]["level_max"])
			var qty: int = Rng.between(r, 1, 500)
			var buying: bool = Rng.chance(r, 50)
			same(_quote(data, farms, good, level, qty, buying, 106), _by_piece(data, farms, good, level, qty, buying, 106), "%s: %d zu %d bei %d Höfen, Kauf %s" % [good, qty, level, farms, buying])


func test_twelve_bundles_cost_a_cartload() -> void:
	var data: Dictionary = epoch()
	same(data["goods"]["hay"]["lot"], 12, "ein Fuder")
	for farms: int in range(4, 9):
		for level: int in range(4000, 28001, 1500):
			for loads: int in [1, 2, 3, 8, 20, 41]:
				for buying: bool in [true, false]:
					var now: Dictionary = _quote(data, farms, "hay", level, loads * 12, buying, 106 if buying else 100)
					var was: Dictionary = _by_piece(data, farms, "hay", level, loads, buying, 106 if buying else 100)
					var what: String = "%d Fuder zu %d bei %d Höfen, Kauf %s: %s statt %s" % [loads, level, farms, buying, now, was]
					# Nahe der Grenze rückt das letzte angebrochene Fuder jetzt noch mit.
					ok(absi(int(now["total"]) - int(was["total"])) <= (3 if loads > 20 else 2), what)
					ok(absi(int(now["level"]) - int(was["level"])) < maxi(1, 240 / farms), what)


func test_splitting_and_trading_back_never_pays() -> void:
	var data: Dictionary = epoch()
	var r: Array = Rng.seeded(48)
	for i: int in 3000:
		var farms: int = Rng.between(r, 4, 8)
		var level: int = Rng.between(r, 4000, 28000)
		var qty: int = Rng.between(r, 2, 300)
		for buying: bool in [true, false]:
			var percent: int = 106 if buying else 105
			var whole: Dictionary = _quote(data, farms, "hay", level, qty, buying, percent)
			var parts: int = 0
			var at: int = level
			var left: int = qty
			while left > 0:
				var n: int = mini(left, Rng.between(r, 1, 40))
				var q: Dictionary = _quote(data, farms, "hay", at, n, buying, percent)
				parts += int(q["total"])
				at = q["level"]
				left -= n
			ok(parts >= int(whole["total"]) if buying else parts <= int(whole["total"]), "Stückeln lohnt: %d Bund zu %d, %d statt %d" % [qty, level, parts, whole["total"]])
			if buying:
				# Verkauft wird mit dem besten Aufschlag, den es gibt (Kontorlehre, 105 %).
				var back: int = _quote(data, farms, "hay", whole["level"], qty, false, 105)["total"]
				ok(back <= int(whole["total"]), "hin und her lohnt: %d Bund zu %d, %d zurück für %d" % [qty, level, back, whole["total"]])
			# Direkt vor der Grenze darf ein Rest bleiben, der kleiner ist als der Druck eines Bunds.
			if int(whole["level"]) < 4006 or int(whole["level"]) > 27994:
				continue
			ok(at >= int(whole["level"]) if buying else at <= int(whole["level"]), "Stückeln schont den Preis: %d Bund zu %d, Stand %d statt %d" % [qty, level, at, whole["level"]])


func test_worth_counts_by_the_cartload() -> void:
	var data: Dictionary = epoch()
	same([Market.worth(data, "hay", 96, 10000), Market.worth(data, "hay", 1, 10000), Market.worth(data, "rye", 10, 5000)], [192, 2, 70], "8 Fuder zu 2 Groschen, 1 Bund, Roggen zum halben Preis")
	var game: Game = new_game()
	var farm: Dictionary = game.state["farms"][0]
	var before: int = Closing.wealth(data, game.state, farm)
	farm["stock"]["hay"] += 96
	same(Closing.wealth(data, game.state, farm) - before, 153, "in der Wertung zu 80 Prozent")


func test_hay_notices_ask_for_whole_cartloads() -> void:
	var asked: Dictionary = {}
	for start: int in 60:
		var game: Game = new_game(start)
		game.state["round"] = 2
		game.state["contracts"] = []
		preload("res://core/office.gd").hang_out(game.data, game.state, 2)
		for c: Dictionary in game.state["contracts"]:
			if c["good"] == "hay":
				asked[c["qty"]] = true
				var day: int = int(c["qty"]) * 24 * int(game.state["market"]["hay"]["level"]) / 120000
				ok(int(c["price"]) >= day * 115 / 100 - 1 and int(c["price"]) <= day * 126 / 100 + 1, "Preis nach Fudern: %s bei %d Tageswert" % [c, day])
	ok(asked.size() > 2 and asked.keys().all(func(n: int) -> bool: return n % 12 == 0 and n >= 36 and n <= 96), "3 bis 8 Fuder: %s" % [asked.keys()])


# --- Bedarf ---------------------------------------------------------------------------------------

func test_need_uses_known_quirks_only() -> void:
	var data: Dictionary = epoch()
	var cow: Dictionary = {"age": 20, "quirks": ["glutton"], "revealed": true, "info": {}}
	var calf: Dictionary = {"age": 3, "quirks": [], "revealed": true, "info": {}}
	same([Fodder.need(data, [cow, calf], 100, 100), Fodder.need(data, [cow, calf], 125, 100), Fodder.need(data, [cow, calf], 90, 85)], [120, 150, 93], "Vielfraß 96, Kalb 24; langer Winter; Matsch mit Heusparer (87 + 22 - 16)")
	cow.merge({"revealed": false, "info": {"told": [], "found": []}}, true)
	same(Fodder.need(data, [cow], 100, 100), 48, "unbekannte Macke zählt nicht")
	cow["info"]["found"] = ["glutton"]
	same(Fodder.need(data, [cow], 100, 100), 96, "selbst entdeckte zählt")
	cow["info"]["told"] = ["glutton"]
	same(Fodder.need(data, [cow], 100, 100), 96, "zugegeben und entdeckt zählt nur einmal")
	cow["info"]["found"] = []
	same(Fodder.need(data, [cow], 100, 100), 96, "zugegebene zählt")
	same([Fodder.store(192, 40, 3), Fodder.store(192, 40, 2), Fodder.store(192, 40, 1), Fodder.store(192, 40, 0)], [199, 207, 215, 223], "Schwund bis zum Winter, vier Kühe")


## Was die Anzeige im Herbst nennt, reicht nach zwei Abschlüssen für jede Kuh, und ein Bund weniger reicht nicht.
func test_autumn_store_lasts_through_winter() -> void:
	for cows: int in [1, 2, 4, 9]:
		for short: int in [0, 1]:
			var data: Dictionary = epoch()
			data["rules"]["buildings"]["storm_percent"] = 0
			data["rules"]["buildings"]["wear_rounds"] = [300, 300]
			data["species"]["cow"]["birth_percent"] = [0, 0, 0, 0]
			for w: Dictionary in data["weather"]:
				w["feed_percent"] = 100
			var game: Game = new_game(5, 4, "human", data)
			to_season(game, Closing.AUTUMN)
			var farm: Dictionary = game.state["farms"][0]
			var model: Dictionary = farm["cows"][0].merged({"age": 20, "health": 90, "quirks": []}, true)
			farm["cows"] = range(cows).map(func(i: int) -> Dictionary: return model.duplicate(true).merged({"id": 9000 + i}, true))
			farm["money"] = 100000
			farm["stock"].merge({"rye": 200, "hay": preload("res://ui/pages/cows.gd").winter_hay(game.view(0)) - short}, true)
			Closing.close_round(data, game.state)
			game.state["round"] += 1
			Closing.start_round(data, game.state)
			Closing.close_round(data, game.state)
			var hungry: int = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY" and int(e["to"]) == 0).size()
			same(hungry, short, "%d Kühe, %d Bund zu wenig" % [cows, short])


# --- Füttern --------------------------------------------------------------------------------------

## Winter ohne Zufälle: kein Kalb, keine Krankheit, kein Tod, kein Schwund. Der erste Hof hat cows gleiche, versorgte Kühe.
func _winter(cows: int = 2, stock: Dictionary = {}, percent: int = 100, season: int = Closing.WINTER) -> Game:
	var data: Dictionary = epoch()
	var c: Dictionary = data["rules"]["cow"]
	data["species"]["cow"].merge({"birth_percent": [0, 0, 0, 0], "ill_percent": 0}, true)
	c["health"].merge({"weak_death_percent": 0, "ancient_death_percent": 0}, true)
	data["rules"]["buildings"]["storm_percent"] = 0
	data["rules"]["buildings"]["wear_rounds"] = [300, 300]
	for good: String in ["rye", "oats", "hay"]:
		data["goods"][good]["spoil_percent"] = 0
	for w: Dictionary in data["weather"]:
		w["feed_percent"] = percent
	var game: Game = new_game(5, 4, "human", data)
	to_season(game, season)
	var farm: Dictionary = _farm(game)
	var model: Dictionary = farm["cows"][0].merged({"age": 20, "health": 60, "milk": 400, "quirks": [], "cared": true}, true)
	farm["cows"] = range(cows).map(func(i: int) -> Dictionary: return model.duplicate(true).merged({"id": 9000 + i, "name": "K%d" % i}, true))
	farm["money"] = 100000
	farm["stock"].merge({"rye": 0, "oats": 0, "hay": 0, "milk": 0}, true)
	farm["stock"].merge(stock, true)
	return game


func _farm(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


## Prozent Hafer und Roggen, der Rest ist Heu.
func _feed(game: Game, oats: int, rye: int = 0) -> Dictionary:
	return {"farm": game.current_farm(), "type": "feed", "oats": oats, "rye": rye}


## Abschluss, ohne dass sonst jemand zieht. Liefert die Meldungen für diesen Hof als {Schlüssel: Argumente}.
func _close(game: Game, i: int = game.current_farm()) -> Dictionary:
	Closing.close_round(game.data, game.state)
	var out: Dictionary = {"hungry": 0}
	for e: Dictionary in game.state["report"]:
		if int(e["to"]) == i:
			out["hungry"] += 1 if e["key"] == "CLOSE_HUNGRY" else 0
			out[e["key"]] = e["args"]
			if e["key"] == "CLOSE_FED_GRAIN":
				out[e["args"]["good"]] = e["args"]["n"]
	return out


## [mehr Milch in Prozent, mehr Gesundheit], von Hand gerechnet: je zehn Prozent vom kleineren Teil 2 und 1.
func _bonus(mix: int) -> Array:
	return [mix / 5, mix / 10]


## [Mehrmilch, Gesundheit über dem, was eine versorgte Kuh ohnehin gewinnt] der ersten Kuh nach dem Abschluss.
func _got(game: Game, who: int) -> Array:
	var cow: Dictionary = game.state["farms"][who]["cows"][0]
	return [cow["well_fed"], int(cow["health"]) - 60 - int(game.data["rules"]["cow"]["health"]["cared"])]


## Zur nächsten Runde, ohne Züge.
func _next(game: Game) -> void:
	game.state["round"] += 1
	Closing.start_round(game.data, game.state)


func _food(game: Game) -> int:
	return game.view(game.current_farm())["me"]["food_need"]


func test_plan_splits_the_need() -> void:
	var data: Dictionary = epoch()
	# [Bedarf, Hafer %, Roggen %, Bund, Scheffel Hafer, Scheffel Roggen]
	for row: Array in [[48, 0, 0, 48, 0, 0], [48, 100, 0, 0, 16, 0], [48, 50, 0, 24, 8, 0], [44, 100, 0, 0, 15, 0], [60, 50, 0, 30, 10, 0], [192, 50, 0, 96, 32, 0], [192, 0, 50, 96, 0, 32], [480, 30, 20, 240, 48, 32],
			# Ein Kalb: 2,4 Bund je zehn Prozent. Aufgerundet wird die Summe, nicht jede Sorte.
			[24, 10, 0, 21, 1, 0], [24, 10, 10, 18, 1, 1], [24, 20, 10, 15, 2, 1], [24, 50, 50, 0, 4, 4], [24, 60, 40, 0, 4, 4], [24, 90, 0, 0, 8, 0], [0, 50, 0, 0, 0, 0]]:
		var p: Dictionary = Fodder.wanted(data, {"oats": row[1], "rye": row[2]}, row[0])
		same([p["hay"], p["want"]["oats"], p["want"]["rye"]], row.slice(3), "Fall %s" % [row])
		same(p["mix"], mini(int(row[1]) + int(row[2]), 100 - int(row[1]) - int(row[2])) if int(row[0]) > 0 else 0, "es zählt die gewählte Mischung, nicht die Rundung: %s" % [row])


## Alle elf Stufen, mit einer und mit zwei Sorten, für zwei Kühe und für ein Kalb: Was die Regler zeigen, kommt an der Kuh an.
func test_every_step_gives_its_bonus() -> void:
	for season: int in [Closing.AUTUMN, Closing.WINTER]:
		for share: int in range(0, 101, 10):
			for rye: int in [0, share / 20 * 10, share]:
				for calf: bool in [false, true]:
					var game: Game = _winter(1 if calf else 2, {"hay": 500, "oats": 500, "rye": 500}, 100, season)
					var who: int = game.current_farm()
					var farm: Dictionary = _farm(game)
					if calf:
						farm["cows"][0]["age"] = 2
					var what: String = "Jahreszeit %d, %d %% Getreide, davon Roggen %d, Kalb %s" % [season, share, rye, calf]
					if share > 0:
						accept(game, _feed(game, share - rye, rye))
					var shown: Dictionary = game.view(who)["me"]["fodder"]
					same([shown["milk"], shown["health"]], _bonus(mini(share, 100 - share)), what)
					same([shown["milk_now"], shown["health_now"]], [shown["milk"], shown["health"]], what + ": alles da")
					same(int(shown["share"]["hay"]) + int(shown["share"]["oats"]) + int(shown["share"]["rye"]), 100, what)
					if season == Closing.AUTUMN:
						Closing.close_round(game.data, game.state)
						_next(game)
						farm["cows"][0].merge({"health": 60, "cared": true}, true)
						game.state["report"] = []
					Closing.close_round(game.data, game.state)
					same(_got(game, who), [shown["milk"], shown["health"]], what + ": an der Kuh")
					var said: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) == who and e["key"] in ["CLOSE_WELL_FED", "CLOSE_FED_SHORT"])
					same(said, [{"to": who, "key": "CLOSE_WELL_FED", "args": {"milk": shown["milk"], "health": shown["health"]}}] if share % 100 > 0 else [], what + ": im Bericht")
					same(farm["fodder"], {"oats": 0, "rye": 0}, what + ": danach wieder Heu")


## Gesundheit geht nicht über den Deckel, mehr Milch gibt es trotzdem.
func test_bonus_stops_at_the_health_cap() -> void:
	var game: Game = _winter(1, {"hay": 500, "oats": 500, "rye": 500})
	var who: int = game.current_farm()
	var cared: int = game.data["rules"]["cow"]["health"]["cared"]
	_farm(game)["cows"][0]["health"] = 100 - cared - 2
	accept(game, _feed(game, 50))
	Closing.close_round(game.data, game.state)
	var cow: Dictionary = game.state["farms"][who]["cows"][0]
	same([cow["health"], cow["well_fed"]], [100, 10], "nur 2 von 5 Punkten passen noch drauf")


## Heu springt für fehlendes Getreide ein, nie umgekehrt. Der Bonus richtet sich nach dem, was wirklich im Trog war.
func test_hay_steps_in_grain_never_does() -> void:
	# Zwei Kühe, 96 Bund. [Hafer %, Roggen %, Bund da, Hafer da, Roggen da] → [Bund weg, Hafer weg, Roggen weg, hungrig, Mischung]
	for row: Array in [
			[[50, 0, 200, 15, 0], [51, 15, 0, 0, 40]], [[50, 0, 200, 16, 0], [48, 16, 0, 0, 50]], [[50, 0, 200, 3, 0], [87, 3, 0, 0, 0]], [[50, 0, 200, 4, 0], [84, 4, 0, 0, 10]],
			# Zwei Sorten: Fehlt die eine, ersetzt Heu sie, nicht die andere.
			[[20, 20, 200, 50, 0], [78, 6, 0, 0, 20]], [[20, 20, 200, 50, 50], [57, 6, 7, 0, 40]], [[30, 30, 200, 50, 3], [57, 10, 3, 0, 40]],
			# Mehr Getreide als Heu gewählt: Mit Heu als Ersatz wird die Mischung sogar runder.
			[[80, 0, 200, 16, 0], [48, 16, 0, 0, 50]], [[100, 0, 200, 20, 0], [36, 20, 0, 0, 40]], [[100, 0, 200, 32, 0], [0, 32, 0, 0, 0]],
			# Wer hungern lässt, bekommt nichts.
			[[50, 0, 47, 200, 0], [47, 16, 0, 1, 0]], [[100, 0, 0, 31, 0], [0, 31, 0, 1, 0]], [[0, 0, 95, 200, 200], [95, 0, 0, 1, 0]], [[0, 0, 0, 200, 0], [0, 0, 0, 2, 0]], [[50, 0, 0, 0, 0], [0, 0, 0, 2, 0]]]:
		var have: Array = row[0]
		var game: Game = _winter(2, {"hay": have[2], "oats": have[3], "rye": have[4]})
		# Wer isst, verschiebt nur die Rechnung: Hier isst keiner mit.
		game.data["rules"]["food"]["adult"] = 0
		var who: int = game.current_farm()
		var farm: Dictionary = _farm(game)
		farm["cows"][0]["health"] = 60
		if have[0] + have[1] > 0:
			accept(game, _feed(game, have[0], have[1]))
		var food: int = _food(game)
		if food > 0:
			farm["stock"]["rye"] += food
		var shown: Dictionary = game.view(who)["me"]["fodder"]
		var said: Dictionary = _close(game)
		same([int(have[2]) - int(farm["stock"]["hay"]), int(have[3]) - int(farm["stock"]["oats"]), int(have[4]) - int(farm["stock"]["rye"]), said["hungry"]], row[1].slice(0, 4), "Fall %s" % [row])
		same(farm["cows"][0]["well_fed"], _bonus(row[1][4])[0], "Bonus: %s" % [row])
		same([shown["milk_now"], shown["health_now"]], _bonus(row[1][4]), "die Anzeige wusste es vorher: %s" % [row])
		same(said.get("CLOSE_WELL_FED", {}), {} if row[1][4] == 0 else {"milk": _bonus(row[1][4])[0], "health": _bonus(row[1][4])[1]}, "Bericht: %s" % [row])
		same(said.has("CLOSE_FED_SHORT"), int(row[1][4]) < mini(have[0] + have[1], 100 - have[0] - have[1]), "„nicht gereicht“ nur, wenn weniger herauskommt: %s" % [row])


## Erst die Leute, dann das Vieh, und die Sorte, die nicht gewählt ist, bleibt unberührt.
func test_people_eat_first() -> void:
	var need: int = _food(_winter())
	ok(need > 0, "der Haushalt isst")
	# [Sorte, Roggen da, Hafer da, Roggen im Trog, Hafer im Trog]
	for row: Array in [["rye", need + 10, 50, 10, 0], ["rye", need - 1, 50, 0, 0], ["oats", need, 20, 0, 20], ["oats", need - 2, 20, 0, 18], ["oats", 0, need - 1, 0, 0]]:
		var game: Game = _winter(2, {"hay": 500, "rye": row[1], "oats": row[2]})
		var farm: Dictionary = _farm(game)
		accept(game, _feed(game, 100, 0) if row[0] == "oats" else _feed(game, 0, 100))
		var said: Dictionary = _close(game)
		var eaten_rye: int = mini(need, row[1])
		var eaten_oats: int = mini(need - eaten_rye, row[2])
		same([farm["stock"]["rye"], farm["stock"]["oats"], said["hungry"]], [int(row[1]) - eaten_rye - int(row[3]), int(row[2]) - eaten_oats - int(row[4]), 0], "Fall %s" % [row])
		same(said.has("CLOSE_FOOD_BOUGHT"), int(row[1]) + int(row[2]) < need, "Not-Korn nur, wenn wirklich keins da ist: %s" % [row])


## Heusparer, Vielfraß und Wetter ändern den Bedarf, das Getreide folgt mit einem Drittel davon, aufgerundet.
func test_need_follows_quirk_weather_and_talent() -> void:
	for percent: int in [90, 100, 125]:
		for saver: int in [0, 2]:
			for glutton: bool in [false, true]:
				var game: Game = _winter(2, {"hay": 900, "oats": 900, "rye": 200}, percent)
				var farm: Dictionary = _farm(game)
				farm["cows"][0]["quirks"] = ["glutton"] if glutton else []
				if saver > 0:
					farm["traits"].append({"id": "hay_saver", "level": saver})
				var full: int = (87 if glutton else 44) + 44 if percent == 90 else (96 if glutton else 48) + 48 if percent == 100 else (120 if glutton else 60) + 60
				var hay_percent: int = game.view(game.current_farm())["me"]["hay_percent"]
				ok((hay_percent < 100) == (saver > 0), "Heusparer wirkt")
				var need: int = full - (full * (100 - hay_percent) + 50) / 100
				var what: String = "Wetter %d, Heusparer %d, Vielfraß %s: Bedarf %d" % [percent, saver, glutton, need]
				accept(game, _feed(game, 50))
				var shown: Dictionary = game.view(game.current_farm())["me"]["fodder"]
				var want: int = ceili(need / 6.0)
				same([shown["bundles"], shown["need"], shown["lack"], shown["milk_now"]], [need, {"hay": need - 3 * want, "oats": want, "rye": 0}, {"hay": 0, "oats": 0, "rye": 0}, 10], what)
				var said: Dictionary = _close(game)
				same([900 - int(farm["stock"]["oats"]), 900 - int(farm["stock"]["hay"]), said["hungry"], said.has("CLOSE_WELL_FED")], [want, need - 3 * want, 0, true], what)


## Zehn Prozent mehr Milch, vom Winterabschluss bis zum Herbstabschluss danach: genau viermal.
func test_bonus_lasts_four_closings() -> void:
	var milk: Dictionary = {}
	for mixed: bool in [false, true]:
		var game: Game = _winter(9, {"hay": 2000, "oats": 2000, "rye": 2000})
		var farm: Dictionary = _farm(game)
		game.data["rules"]["fodder"]["health"] = 0
		var who: int = game.current_farm()
		if mixed:
			accept(game, _feed(game, 50))
		milk[mixed] = []
		for i: int in 5:
			for cow: Dictionary in farm["cows"]:
				cow["cared"] = true
				cow["health"] = 80
			farm["stock"]["milk"] = 0
			Closing.close_round(game.data, game.state)
			milk[mixed].append(farm["stock"]["milk"])
			same(farm["cows"].all(func(c: Dictionary) -> bool: return c["well_fed"] == (10 if mixed and i < 4 else 0)), true, "Abschluss %d" % (i + 1))
			same(game.view(who)["me"]["cows"][0]["well_fed"], 10 if mixed and i < 4 else 0, "in der Sicht")
			_next(game)
	for i: int in 5:
		var plain: int = milk[false][i]
		ok(plain >= 20, "genug Milch zum Vergleichen: %d" % plain)
		if i < 4:
			ok(absi(int(milk[true][i]) * 10 - plain * 11) <= 20, "Abschluss %d: %d statt %d Kannen" % [i + 1, milk[true][i], plain])
		else:
			same(milk[true][i], plain, "im nächsten Winter mit Heu ist es vorbei")


func test_bonus_for_calf_neglected_and_sold_cow() -> void:
	var game: Game = _winter(4, {"hay": 500, "oats": 500, "rye": 500})
	var seller: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	var health: Dictionary = game.data["rules"]["cow"]["health"]
	farm["cows"][1]["cared"] = false
	farm["cows"][2].merge({"age": 3, "cared": false}, true)
	farm["cows"][3]["health"] = 100
	accept(game, _feed(game, 0, 50))
	var said: Dictionary = _close(game)
	same([said["CLOSE_FED"]["n"], said["CLOSE_FED_GRAIN"]["n"]], [84, 28], "drei Kühe und ein Kalb: 168 Bund")
	same(farm["cows"].map(func(c: Dictionary) -> int: return c["health"]), [60 + int(health["cared"]) + 5, 60 - int(health["neglected"]), 60 + int(health["cared"]) + 5, 100], "versorgt, vernachlässigt, Kalb, am Deckel")
	ok(farm["cows"].all(func(c: Dictionary) -> bool: return c["well_fed"] == 10), "mehr Milch für alle")
	_next(game)
	# Verkauf an den Nachbarn: Der Vorteil geht mit.
	game.state["order"].erase(seller)
	game.state["order"].push_front(seller)
	var cow: Dictionary = farm["cows"][0]
	accept(game, {"farm": seller, "type": "list_cow", "cow": cow["id"], "price": 60, "floor": 60, "told": []})
	end_turns(game, 1)
	var buyer: int = game.current_farm()
	game.state["farms"][buyer]["money"] = 5000
	accept(game, {"farm": buyer, "type": "buy_cows", "cows": [cow["id"]]})
	var bought: Dictionary = game.state["farms"][buyer]["cows"][-1]
	same([bought["id"], bought["well_fed"]], [cow["id"], 10], "gekauft und noch gut genährt")
	ok(not game.view(buyer)["me"]["cows"][-1].has("well_fed"), "der Käufer weiß es erst, wenn sie sich eingelebt hat")


func test_choice_is_refused() -> void:
	for season: int in 4:
		var game: Game = _winter(2, {}, 100, season)
		var open: bool = season >= Closing.AUTUMN
		same(game.view(game.current_farm())["me"]["fodder"]["reason"], "" if open else "wrong_season", "Jahreszeit %d" % season)
		var offered: Array = game.legal_moves(game.current_farm()).filter(func(m: Dictionary) -> bool: return m["type"] == "feed")
		same(offered.reduce(func(sum: int, m: Dictionary) -> int: return sum + (int(m["oats_max"]) - int(m["oats_min"])) / 10 + 1, 0), 65 if open else 0, "Jahreszeit %d: alle Verteilungen außer der geltenden" % season)
		for wrong: Array in [[5, 0], [-10, 0], [110, 0], [60, 50], [0, 1 << 62], [100, 10]]:
			refuse(game, _feed(game, wrong[0], wrong[1]), "bad_quantity")
		refuse(game, {"farm": game.current_farm(), "type": "feed", "oats": 10}, "move_shape")
		if open:
			refuse(game, _feed(game, 0), "already_done")
			same(accept(game, _feed(game, 10, 40)), [{"key": "FEED_SET", "args": {"hay": 50, "rye": 40, "oats": 10}}], "gemischt")
			refuse(game, _feed(game, 10, 40), "already_done")
			for m: Dictionary in game.legal_moves(game.current_farm()).filter(func(m: Dictionary) -> bool: return m["type"] == "feed"):
				ok(not (m["rye"] == 40 and 10 in [m["oats_min"], m["oats_max"]]), "die geltende steht an keiner Grenze: %s" % [m])
			same(accept(game, _feed(game, 0)), [{"key": "FEED_SET_HAY", "args": {}}], "zurück auf Heu")
		else:
			refuse(game, _feed(game, 0, 50), "wrong_season")


## Im Herbst gewählt, gespeichert, geladen, im Winter verfüttert.
func test_choice_survives_saving() -> void:
	var game: Game = _winter(2, {"hay": 500, "oats": 500, "rye": 500}, 100, Closing.AUTUMN)
	var who: int = game.current_farm()
	accept(game, _feed(game, 30, 20))
	var got: Dictionary = Game.from_json(game.data, game.to_json())
	ok(got["ok"], "lädt: %s" % got["reason"])
	game = got["game"]
	Closing.close_round(game.data, game.state)
	same(game.state["farms"][who]["fodder"], {"oats": 30, "rye": 20}, "nach dem Herbst steht sie noch")
	_next(game)
	Closing.close_round(game.data, game.state)
	# 96 Bund: 16 Scheffel zusammen, davon Roggen 6,4 aufgerundet.
	same([game.state["farms"][who]["stock"]["hay"], game.state["farms"][who]["stock"]["oats"]], [452, 491], "verfüttert wie gewählt")
	for wrong: Dictionary in [{"oats": 5, "rye": 0}, {"oats": 60, "rye": 50}, {"oats": -10, "rye": 0}, {"oats": true, "rye": 0}, {"oats": 10}, {"hay": true, "grain": ""}]:
		var broken: Game = copy_of(game)
		broken.state["farms"][who]["fodder"] = wrong
		same(Game.from_json(game.data, broken.to_json())["ok"], false, "kaputte Wahl: %s" % [wrong])


## Der Bedarf in der Sicht nennt nie, was der Hof nicht wissen kann, und was fehlt, reicht genau.
func test_view_hides_the_glutton() -> void:
	var game: Game = _winter(2, {}, 100, Closing.AUTUMN)
	var who: int = game.current_farm()
	var cow: Dictionary = _farm(game)["cows"][0]
	cow.merge({"revealed": false, "info": {"spans": {}, "told": [], "found": []}}, true)
	var plain: Dictionary = game.view(who)["me"]
	cow["quirks"] = ["glutton"]
	same(game.view(who)["me"]["fodder"], plain["fodder"], "unbekannter Vielfraß")
	same(game.view(who)["me"]["reserve"], plain["reserve"], "auch in der Reserve nicht")
	cow["info"]["found"] = ["glutton"]
	var known: Dictionary = game.view(who)["me"]
	ok(int(known["fodder"]["need"]["hay"]) > int(plain["fodder"]["need"]["hay"]) and int(known["fodder"]["bundles"]) == 144, "selbst entdeckt zählt er")
	cow["info"].merge({"told": ["glutton"], "found": []}, true)
	same([game.view(who)["me"]["fodder"], game.view(who)["me"]["reserve"]], [known["fodder"], known["reserve"]], "zugegeben genauso")
	for f: Dictionary in game.view(who)["farms"]:
		ok(not f.has("fodder"), "von anderen Höfen nichts")


## Darauf verlässt sich der Bedarf: Händler und Höfe verschweigen Macken, nennen aber nie eine, die nicht da ist.
func test_sellers_never_invent_a_quirk() -> void:
	var told: int = 0
	var silent: int = 0
	var game: Game = _winter()
	for i: int in 300:
		Closing._set_traders(game.data, game.state)
		for o: Dictionary in game.state["offers"]:
			ok((o["told"] as Array).all(func(id: String) -> bool: return (o["cow"]["quirks"] as Array).has(id)), "erfunden: %s bei %s" % [o["told"], o["cow"]["quirks"]])
			told += (o["told"] as Array).size()
			silent += (o["cow"]["quirks"] as Array).size() - (o["told"] as Array).size()
	ok(told > 0 and silent > 0, "zugegeben %d, verschwiegen %d" % [told, silent])
	game = _winter()
	var cow: Dictionary = _farm(game)["cows"][0]
	cow["quirks"] = []
	same(game.check({"farm": game.current_farm(), "type": "list_cow", "cow": cow["id"], "price": 100, "floor": 100, "told": ["glutton"]}), "no_such_quirk", "auch ein Hof kann keine erfinden")


func test_shown_lack_is_exact() -> void:
	var cases: int = 0
	for season: int in [Closing.AUTUMN, Closing.WINTER]:
		for shares: Array in [[50, 0], [0, 50], [100, 0], [0, 100], [30, 30], [20, 60]]:
			for stock: Array in [[0, 0], [60, 5], [5, 60], [30, 30]]:
				# Ein Scheffel zu wenig, bei Hafer oder bei Roggen.
				for short: String in ["", "oats", "rye"]:
					var game: Game = _winter(3, {"rye": stock[0], "oats": stock[1]}, 100, season)
					game.data["goods"]["rye"]["spoil_percent"] = 5
					game.data["goods"]["oats"]["spoil_percent"] = 5
					game.data["goods"]["hay"]["spoil_percent"] = 4
					var who: int = game.current_farm()
					var farm: Dictionary = _farm(game)
					accept(game, _feed(game, shares[0], shares[1]))
					var shown: Dictionary = game.view(who)["me"]["fodder"]
					if short != "" and int(shown["lack"][short]) == 0:
						continue
					cases += 1
					for good: String in ["hay", "oats", "rye"]:
						farm["stock"][good] += int(shown["lack"][good]) - (1 if good == short else 0)
					var now: Dictionary = game.view(who)["me"]["fodder"]
					if short == "":
						same([now["lack"], now["milk_now"]], [{"hay": 0, "oats": 0, "rye": 0}, now["milk"]], "gekauft, was fehlte")
					if season == Closing.AUTUMN:
						Closing.close_round(game.data, game.state)
						_next(game)
					game.state["report"] = []
					var said: Dictionary = _close(game, who)
					var want: Dictionary = Fodder.wanted(game.data, farm["fodder"].merged({"oats": shares[0], "rye": shares[1]}, true), 144)["want"]
					var what: String = "Jahreszeit %d, %s, Lager %s, zu wenig %s" % [season, shares, stock, short]
					var fed: int = int(said.get("GOOD_OATS", 0)) + int(said.get("GOOD_RYE", 0))
					same(fed, int(want["oats"]) + int(want["rye"]) - (0 if short == "" else 1), what)
					same(farm["cows"][0]["well_fed"], now["milk_now"], what + ": die Anzeige stimmt auch mit Mangel")
	ok(cases >= 60, "zu wenige Fälle: %d" % cases)


## Auch mit einem Verderb, den nur ein Mod hat, kommt die Rechnung zu einem Ende.
func test_lack_with_absurd_spoiling() -> void:
	var data: Dictionary = epoch()
	for permille: int in [990, 999, 1000]:
		var lack: int = Fodder.grain_lack(data, {"rye": 0, "oats": 0}, {"rye": permille, "oats": permille}, [6, 6, 6, 6], Closing.AUTUMN, "oats", 32)
		ok(lack >= 32, "%d Tausendstel: %d" % [permille, lack])
		ok(Fodder.store(96, permille, 0) >= 96, "Heu bei %d Tausendsteln" % permille)


## Was die Wahl braucht, hält die Reserve fest, und der Kontorlehrling verkauft es nicht.
func test_reserve_keeps_the_fodder() -> void:
	var game: Game = _winter(4, {"rye": 300, "oats": 300, "hay": 300}, 100, Closing.AUTUMN)
	var who: int = game.current_farm()
	var farm: Dictionary = _farm(game)
	var before: Dictionary = {}
	for good: String in ["rye", "oats", "hay"]:
		before[good] = game._spare_stock(farm, good)
	same([game.view(who)["me"]["reserve"]["rye"]["fodder"], game.view(who)["me"]["reserve"]["oats"]["fodder"], 300 - int(before["hay"])], [0, 0, 192], "mit Heu")
	accept(game, _feed(game, 50))
	same([game.view(who)["me"]["reserve"]["rye"]["fodder"], game.view(who)["me"]["reserve"]["oats"]["fodder"]], [0, 32], "halb Hafer")
	same([game._spare_stock(farm, "rye"), game._spare_stock(farm, "oats"), game._spare_stock(farm, "hay")], [before["rye"], int(before["oats"]) - 32, 204], "der Lehrling lässt es liegen")
	accept(game, _feed(game, 0, 100))
	same([game._spare_stock(farm, "rye"), game._spare_stock(farm, "oats"), game._spare_stock(farm, "hay")], [maxi(0, int(before["rye"]) - 64), before["oats"], 300], "nur Roggen")
	accept(game, _feed(game, 30, 20))
	same([game.view(who)["me"]["reserve"]["rye"]["fodder"], game.view(who)["me"]["reserve"]["oats"]["fodder"], 300 - game._spare_stock(farm, "hay")], [13, 19, 96], "beide Sorten")


## Mit Heu läuft alles wie vor der Regel: Die Wahl kostet keinen Würfelwurf.
func test_choice_rolls_no_dice() -> void:
	var game: Game = new_game(9)
	to_season(game, Closing.WINTER)
	var other: Game = copy_of(game)
	accept(other, _feed(other, 50))
	Closing.close_round(game.data, game.state)
	Closing.close_round(other.data, other.state)
	same(other.state["rng"], game.state["rng"], "gleiche Würfel danach")


# --- Stände aus den Testversionen -----------------------------------------------------------------

func _file(path: String) -> Dictionary:
	return Canon.parse(FileAccess.get_file_as_string(path))["value"]


## Alles, was in Fudern gespeichert war, mal zwölf; alles, was ein Preis je Fuder ist, bleibt.
func test_old_hay_becomes_bundles() -> void:
	for path: String in [NR4, NR5]:
		var file: Dictionary = _file(path)
		var state: Dictionary = file["match"]["session"]["state"]
		state["farms"][0]["wish"]["hay"] = 30
		state["farms"][0]["owed"]["hay"] = 55
		var paper: Dictionary = {"id": 90001, "owner": -1, "taker": 0, "good": "hay", "qty": 6, "delivered": 2, "price": 180, "due": int(state["round"]) + 1, "color": "", "max_years": 0, "counts": true}
		state["contracts"] += [paper, paper.merged({"id": 90002, "good": "rye", "qty": 9, "delivered": 4}, true)]
		state["sales"] += [{"to": 0, "key": "CLOSE_NOTICE_SERVED", "args": {"n": 5, "good": "GOOD_HAY", "unit": "UNIT_HAY", "money": 100, "season": "SEASON_1", "other": "X"}},
			{"to": 0, "key": "CHORE_SOLD", "args": {"n": 3, "money": 80, "d_rye": 0, "d_oats": 0, "d_hay": -3, "d_milk": 0, "good": "GOOD_HAY", "unit": "UNIT_HAY"}},
			{"to": 0, "key": "CHORE_FIELDS", "args": {"n": 2, "money": 0, "d_rye": -20, "d_oats": 0, "d_hay": 0, "d_milk": 0}}]
		file["match"]["reports"] = {"0": {"round": state["round"], "before": {}, "after": {}, "lines": [{"to": 0, "key": "CLOSE_FED", "args": {"n": 4}}]}}
		state["report"] = [{"to": 0, "key": "CLOSE_FED", "args": {"n": 4}}]
		var was: Dictionary = state.duplicate(true)
		var got: Dictionary = Match.from_data(epoch(), file["match"])
		ok(got["ok"], "%s lädt: %s" % [path, got["reason"]])
		if not got["ok"]:
			continue
		var now: Dictionary = got["match"].session.game.state
		for i: int in 4:
			same(now["farms"][i]["stock"], was["farms"][i]["stock"].merged({"hay": int(was["farms"][i]["stock"]["hay"]) * 12}, true), "Lager von Hof %d" % i)
		same([now["farms"][0]["wish"]["hay"], now["farms"][0]["owed"]["hay"], now["market"]], [30, 55, was["market"]], "Wunschpreis, Einkaufswert und Preisstand bleiben")
		var papers: Array = now["contracts"].slice(-2).map(func(c: Dictionary) -> Array: return [c["qty"], c["delivered"], c["price"]])
		same(papers, [[72, 24, 180], [9, 4, 180]], "halb gelieferter Heuauftrag, Roggenauftrag bleibt")
		var lines: Array = now["sales"].slice(was["sales"].size() - 3, was["sales"].size())
		same(lines.map(func(e: Dictionary) -> Array: return [e["args"]["n"], e["args"].get("d_hay", 0), e["args"].get("d_rye", 0), e["args"]["money"]]), [[60, 0, 0, 100], [36, -36, 0, 80], [2, 0, -20, 0]], "Meldungen für den nächsten Bericht")
		same([now["report"], got["match"].reports], [[], {0: {}}], "der gelesene Bericht nennt keine Fuder mehr")
		var game: Game = got["match"].session.game
		game.state["farms"][0]["stock"]["hay"] = 48
		if game.current_farm() == 0:
			accept(game, {"farm": 0, "type": "deliver", "contract": 90001, "qty": 48, "cow": 0})
		ok(Game.from_json(epoch(), game.to_json())["ok"], "lässt sich wieder speichern und laden")
		var session: Session = got["match"].session
		for farm: Dictionary in game.state["farms"]:
			farm["control"] = "rule"
		session = Session.for_game(game)
		session.run_to_end()
		ok(game.is_over() and session.rejections.is_empty(), "bis zum Ende gespielt: %s" % [session.rejections])


func test_broken_hay_is_refused() -> void:
	var breaks: Array = [
		func(s: Dictionary) -> void: s["farms"][1]["stock"] = 7,
		func(s: Dictionary) -> void: s["farms"][1]["stock"].erase("hay"),
		func(s: Dictionary) -> void: s["farms"][1]["stock"]["hay"] = "viel",
		func(s: Dictionary) -> void: s["contracts"] = null,
		func(s: Dictionary) -> void: s["contracts"].append({"good": "hay", "qty": "x"}),
		func(s: Dictionary) -> void: s["contracts"].append(5),
		func(s: Dictionary) -> void: s["sales"].append({"args": 3}),
		func(s: Dictionary) -> void: s.erase("report")]
	for i: int in breaks.size():
		var saved: Dictionary = _file(NR5)["match"]["session"]
		breaks[i].call(saved["state"])
		same(Session.from_data(epoch(), saved)["ok"], false, "kaputt, Fall %d" % i)


# --- Was die Anzeige daraus macht -----------------------------------------------------------------

func _seen(rye: Array, oats: Array, food: int) -> Dictionary:
	return {"season": Closing.WINTER, "me": {"stock": {"rye": rye[0], "oats": oats[0], "hay": 0}, "reserve": {"rye": {"seed": rye[1], "food": food}, "oats": {"seed": oats[1]}},
		"spoil_permille": {"rye": 0, "oats": 0}, "food_by_season": [food, 0, 0, 0]}}


func _need(oats: int, rye: int) -> Dictionary:
	return {"need": {"hay": 0, "oats": oats, "rye": rye}, "lack": {"hay": 0, "oats": 0, "rye": 0}, "want": {"oats": oats, "rye": rye}, "eaten": 0}


## [Roggen da, Saat], [Hafer da, Saat], Essen, Futter Hafer, Futter Roggen, so viel muss dazu. Essen bis zum Füttern zählt hier nicht.
func test_missing_counts_seed_and_kitchen() -> void:
	for row: Array in [
			[[100, 0], [60, 20], 30, 40, 0, []], [[100, 0], [59, 20], 30, 40, 0, [["oats", 1]]],
			# Roggen reicht nicht zum Essen: Der Rest kommt aus dem Hafer.
			[[20, 0], [60, 20], 30, 30, 0, []], [[20, 0], [60, 20], 30, 31, 0, [["oats", 1]]],
			[[100, 0], [0, 20], 30, 40, 0, [["oats", 60]]], [[100, 0], [5, 20], 30, 40, 0, [["oats", 55]]],
			# Nur Roggen im Trog: Was an Essen fehlt, darf trotzdem Hafer sein.
			[[100, 40], [90, 20], 30, 0, 40, []], [[70, 40], [20, 20], 0, 0, 40, [["rye", 10]]], [[70, 40], [20, 20], 30, 0, 40, [["oats", 30], ["rye", 10]]],
			# Beide Sorten auf einmal.
			[[70, 40], [50, 20], 0, 40, 40, [["oats", 10], ["rye", 10]]], [[90, 40], [50, 20], 0, 40, 40, [["oats", 10]]], [[90, 40], [70, 20], 10, 40, 40, []],
			# Wird kein Korn verfüttert, fehlt dem Vieh auch keins.
			[[0, 40], [0, 40], 30, 0, 0, []],
			# Roggen 15, Reserve 16: Genannt wird er, sobald das Vieh Korn braucht, das nicht frei ist, sonst nicht.
			[[15, 16], [100, 0], 0, 0, 1, [["rye", 2]]], [[15, 16], [100, 0], 0, 0, 0, []], [[15, 16], [100, 0], 0, 10, 0, []]]:
		same(Words.fodder_missing(_seen(row[0], row[1], row[2]), _need(row[3], row[4])), row[5], str(row))


## Fehlt nur Heu, ist nur vom Vieh die Rede. Steht Korn dabei, auch von Saat und Küche.
func test_only_hay_promises_only_the_cattle() -> void:
	for row: Array in [[0, "_HAY", [["hay", 126]]], [1, "", [["hay", 126], ["rye", 2]]]]:
		var v: Dictionary = _seen([15, 16], [100, 0], 0)
		var o: Dictionary = _need(0, row[0])
		o["lack"]["hay"] = 126
		same(Words.fodder_missing(v, o), row[2], "Fehlmenge")
		var what: String = Words.amounts(row[2])
		same(Trough.warning(v, o), Texts.say("UI_ASK_FODDER" + row[1], {"what": what}), "Rückfrage %s" % [row[2]])
		same(Trough.cost_line(row[2], 300), Texts.say("UI_FODDER_COST" + row[1], {"what": what, "money": 300}), "Zeile %s" % [row[2]])
		ok(Trough.warning(v, o).contains("Saat") == (row[1] == ""), "Saat nur mit Korn: %s" % Trough.warning(v, o))


## Wer kauft, was unter den Reglern steht, ist wirklich versorgt: keine Zeile mehr rot, keine Rückfrage, und nach dem gespielten
## Winter sind alle Tiere satt, der Bonus ist voll, und Saat und Essen fürs Frühjahr liegen da. Mit echten Partien und echtem Schwund.
func test_what_is_missing_is_enough() -> void:
	var bought: Dictionary = {}
	for start: int in [1, 3, 5, 9, 14]:
		var data: Dictionary = epoch()
		# Ohne Zufälle, die keiner vorher wissen kann: Winterwetter, Geburten, Sturm.
		data["species"]["cow"]["birth_percent"] = [0, 0, 0, 0]
		data["species"]["cow"]["ill_percent"] = 0
		data["rules"]["cow"]["health"].merge({"weak_death_percent": 0, "ancient_death_percent": 0}, true)
		data["rules"]["buildings"]["storm_percent"] = 0
		data["rules"]["family"]["birth_percent"] = 0
		for w: Dictionary in data["weather"]:
			w["feed_percent"] = 100
		var played: Game = new_game(start, 4, "human", data)
		var session: Session = Session.for_game(played)
		for i: int in 4:
			session.controllers[i] = RuleAi.new(data, data["characters"]["kuhnaerrin"])
		for until: int in [2, 3, 6, 7]:
			while int(played.state["round"]) < until:
				session.step()
			for shares: Array in [[50, 0], [0, 50], [30, 30], [40, 20], [100, 0], [0, 100], [20, 0], [0, 0]]:
				for empty: bool in [false, true]:
					var game: Game = copy_of(played)
					var who: int = game.current_farm()
					var farm: Dictionary = game.state["farms"][who]
					# Genug für den Zins, sonst holt der Vogt das Lager.
					farm["money"] = 100000
					farm["fodder"] = {"oats": shares[0], "rye": shares[1]}
					if empty:
						farm["stock"].merge({"hay": 0, "oats": 0, "rye": 0}, true)
					var what: String = "Startwert %d, Runde %d, %s, leer %s" % [start, until, shares, empty]
					var v: Dictionary = game.view(who)
					for m: Array in Words.fodder_missing(v, v["me"]["fodder"]):
						farm["stock"][m[0]] += int(m[1])
						bought[m[0]] = true
					v = game.view(who)
					var o: Dictionary = v["me"]["fodder"]
					ok(Trough.ROWS.all(func(g: String) -> bool: return not Trough.row(v, o, g)["red"] and int(o["lack"][g]) == 0), what + ": nichts mehr rot, nichts fehlt")
					same([Trough.warning(v, o), o["milk_now"]], ["", o["milk"]], what + ": keine Rückfrage, voller Bonus")
					if shares == [0, 0]:
						continue
					# Im Herbst kommt der Roggen in die Erde, bevor jemand davon isst.
					farm["stock"]["rye"] -= int(v["me"]["reserve"]["rye"]["seed"])
					var closings: int = 2 if until % 4 == Closing.AUTUMN else 1
					for i: int in closings:
						game.state["report"] = []
						Closing.close_round(game.data, game.state)
						var said: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) == who and e["key"] in ["CLOSE_HUNGRY", "CLOSE_FED_SHORT", "CLOSE_FOOD_BOUGHT"])
						same(said, [], what + ": keiner hungert")
						_next(game)
					var seed_: int = Reserve.sowing_need(game.data, game.state, farm, "oats")
					var food: int = Reserve.food(game.data, game.state, farm, [Closing.SPRING])
					ok(int(farm["stock"]["oats"]) >= seed_ and int(farm["stock"]["oats"]) - seed_ + int(farm["stock"]["rye"]) >= food, what + ": im Frühling da %s, Saat %d, Essen %d" % [farm["stock"], seed_, food])
	same(bought.size(), 3, "gekauft wurde von allem: %s" % [bought])


class FakeYard extends Control:
	var _view: Dictionary = {}
	var window: Dictionary = {}
	var mode: String = ""
	var game: Object


class FakeGame extends RefCounted:
	var data: Dictionary = {}
	var moves: Array = []

	func act(move: Dictionary) -> void:
		moves.append(move)


## „Nein“ in der Rückfrage heißt: erst nachkaufen. Die Regler stehen beim nächsten Öffnen noch so.
func test_no_keeps_the_choice() -> void:
	var game: Game = _winter(2)
	var yard := FakeYard.new()
	yard.game = FakeGame.new()
	yard.game.data = game.data
	yard._view = game.view(game.current_farm())
	var trough := Trough.new(yard)
	var chosen: Dictionary = {"oats": 30, "rye": 0}
	trough.open()
	trough.shares = chosen.duplicate()
	trough.confirm()
	ok(trough.asking, "das Korn fehlt, also wird gefragt")
	ok(trough.back(), "Nein")
	ok(not trough.back(), "Blatt zu")
	trough.open()
	same(trough.shares, chosen, "nach „Nein“ steht die Wahl noch")
	trough.shares = {"oats": 40, "rye": 0}
	trough.open()
	same(trough.shares, {"oats": 40, "rye": 0}, "auch nach dem Weiterdrehen")
	var round_: int = yard._view["round"]
	for other: Array in [["round", round_ + 1], ["farm", int(yard._view["farm"]) + 1]]:
		var was: Variant = yard._view[other[0]]
		yard._view[other[0]] = other[1]
		trough.open()
		same(trough.shares, {"oats": 0, "rye": 0}, "andere %s: wieder, was gilt" % other[0])
		yard._view[other[0]] = was
		trough.shares = chosen.duplicate()
		trough.confirm()
		trough.back()
	trough.shares = chosen.duplicate()
	trough.confirm()
	trough.confirm()
	same(yard.game.moves.size(), 1, "trotzdem gefüttert")
	trough.open()
	same(trough.shares, {"oats": 0, "rye": 0}, "nach „Trotzdem füttern“ zählt wieder, was gilt")
	yard.free()


## Jede Knopffolge endet bei hundert Prozent, kein Anteil läuft über, und jeder Schritt bewegt genau zehn Prozent.
func test_sliders_always_add_up() -> void:
	var r: Array = Rng.seeded(27)
	var shares: Dictionary = {"oats": 0, "rye": 0}
	var seen: Dictionary = {}
	for i: int in 6000:
		var good: String = Rng.pick(r, Trough.ROWS)
		var up: bool = Rng.chance(r, 50)
		var next: Dictionary = Trough.turn(shares, good, up)
		var was: Dictionary = {"hay": Fodder.hay_share(shares), "oats": shares["oats"], "rye": shares["rye"]}
		var now: Dictionary = {"hay": Fodder.hay_share(next), "oats": next["oats"], "rye": next["rye"]}
		ok(Fodder.fits(next) and now.values().all(func(n: int) -> bool: return n >= 0 and n <= 100), "%s nach %s %s" % [now, good, up])
		if next == shares:
			same(was[good], 100 if up else 0, "nur am Anschlag geht nichts: %s %s bei %s" % [good, up, was])
		else:
			same(int(now[good]) - int(was[good]), 10 if up else -10, "zehn Prozent: %s" % good)
			same(Trough.ROWS.filter(func(g: String) -> bool: return now[g] != was[g]).size(), 2, "genau ein anderer gibt oder nimmt")
		shares = next
	var open: Array = [{"oats": 0, "rye": 0}]
	while not open.is_empty():
		var from: Dictionary = open.pop_back()
		if seen.has(from):
			continue
		seen[from] = true
		for good: String in Trough.ROWS:
			open.append_array([Trough.turn(from, good, true), Trough.turn(from, good, false)])
	same(seen.size(), 66, "alle Verteilungen sind zu erreichen")
	# [vorher Hafer, Roggen], Knopf, nachher
	for row: Array in [[[0, 0], "hay", false, [10, 0]], [[0, 20], "hay", false, [0, 30]], [[20, 20], "hay", false, [30, 20]], [[20, 20], "hay", true, [20, 10]], [[20, 0], "hay", true, [10, 0]],
			[[40, 20], "oats", true, [50, 20]], [[40, 60], "oats", true, [50, 50]], [[40, 60], "rye", true, [30, 70]], [[40, 60], "rye", false, [40, 50]], [[0, 100], "rye", true, [0, 100]], [[50, 50], "hay", false, [50, 50]]]:
		same(Trough.turn({"oats": row[0][0], "rye": row[0][1]}, row[1], row[2]), {"oats": row[3][0], "rye": row[3][1]}, "Fall %s" % [row])


func _numbers(line: String) -> Array:
	var regex := RegEx.create_from_string("\\d+")
	return regex.search_all(line).map(func(m: RegExMatch) -> int: return int(m.get_string()))


## Die Zeilen rechnen mit der Vorschau: frei und Reserve ergeben zusammen den Vorrat, das Essen zählt über beide Sorten nur
## einmal, und gefragt wird genau dann, wenn eine Zeile rot ist. Gewählt ist im Spiel etwas anderes als in der Vorschau.
func test_rows_show_the_reserve_of_the_preview() -> void:
	var seen: Dictionary = {}
	for season: int in [Closing.AUTUMN, Closing.WINTER]:
		for chosen: Array in [[0, 0], [100, 0], [0, 50]]:
			for stock: Array in [[0, 0], [30, 10], [10, 30], [45, 45], [20, 90], [90, 20], [60, 130], [130, 60], [300, 300]]:
				var game: Game = _winter(3, {"hay": 100, "rye": 0, "oats": 0}, 100, season)
				var who: int = game.current_farm()
				if chosen != [0, 0]:
					accept(game, _feed(game, chosen[0], chosen[1]))
				_farm(game)["stock"].merge({"rye": stock[0], "oats": stock[1]}, true)
				var v: Dictionary = game.view(who)
				var all_food: int = v["me"]["reserve"]["rye"]["food"]
				for oats: int in range(0, 101, 10):
					for rye: int in range(0, 101 - oats, 10):
						var o: Dictionary = Fodder.offer(game.data, v["me"], v["me"]["fodder"]["bundles"], season, {"oats": oats, "rye": rye})
						var what: String = "Jahreszeit %d, gewählt %s, Vorschau %s, Lager %s" % [season, chosen, [oats, rye], stock]
						var food: int = 0
						var red: bool = false
						for good: String in Trough.ROWS:
							var row: Dictionary = Trough.row(v, o, good)
							red = red or row["red"]
							same(_numbers(row["need"]), [o["need"][good]], what)
							if good == "hay":
								same([row["kept"], row["red"]], [Texts.say("UI_FODDER_ONLY"), int(o["lack"]["hay"]) > 0], what)
								continue
							var kept: Array = _numbers(row["kept"])
							var seed_: int = v["me"]["reserve"][good]["seed"]
							var reserve: int = kept.reduce(func(sum: int, n: int) -> int: return sum + n, 0)
							same(row["kept"].contains(Texts.say("UI_KEEP_SEED", {"n": seed_})), seed_ > 0, what + ": Saat")
							food += reserve - seed_
							same(_numbers(row["have"]), [v["me"]["stock"][good], maxi(0, int(v["me"]["stock"][good]) - reserve)], what + ": Vorrat = frei + Reserve")
							same(row["red"], int(o["need"][good]) > int(_numbers(row["have"])[1]), what + ": rot, wenn das Vieh mehr braucht")
							ok(row["red"] or int(o["lack"][good]) == 0, what + ": was dem Vieh fehlt, ist rot")
							if row["red"] and int(o["lack"][good]) == 0:
								seen["saat"] = true
						same(food, all_food, what + ": das Essen zählt einmal")
						same(Trough.warning(v, o) != "", red, what + ": gefragt wird genau bei Rot")
						seen["rot" if red else "frei"] = true
	same(seen.size(), 3, "alle Fälle kommen vor: %s" % [seen])


## Auch ein voller Stall passt in die Zeilen: 24 Kühe je 48 Bund, dazu Mehrbedarf im strengen Winter.
func test_slider_texts_fit() -> void:
	ok(Pen.wrap(Texts.say("UI_FODDER_COST", {"what": Words.amounts([["hay", 1500], ["oats", 500], ["rye", 500]]), "money": 99999}), Trough.WIDE - 16).size() <= 2, "Nachkaufen passt in zwei Zeilen")
	var room: float = Trough.WIDE - 12 - 157 - 2
	for good: String in Trough.ROWS:
		ok(Pen.title_width(Words.good(good)) <= 79 - 31 - 2, "%s stößt an den Knopf" % good)
	for n: Array in [[1500, 0], [0, 1500], [750, 750], [1400, 100]]:
		for line: String in [Texts.say("UI_FODDER_NEED", {"n": n[0] + n[1], "unit": Words.unit("hay")}), Texts.say("UI_FODDER_NEED", {"n": (n[0] + n[1]) / 3, "unit": Words.unit("oats")}), Texts.say("UI_FODDER_HAVE", {"n": 9999, "free": 9999})]:
			ok(Pen.width(line) <= room, "„%s“ ist %d breit, Platz ist für %d" % [line, Pen.width(line), room])
	ok(Pen.width(Texts.say("UI_FODDER_KEPT", {"what": Texts.say("UI_KEEP_SEED", {"n": 9999}) + ", " + Texts.say("UI_KEEP_FOOD", {"n": 9999})})) <= Trough.WIDE - 12 - 31 - 2, "die Reserve passt unter den Namen")
	for line: String in [Texts.say("UI_FODDER_LATER"), Texts.say("UI_FODDER_FULL", {"bonus": Trough.bonus(10, 5, ", ")})] + Pen.wrap(Texts.say("UI_FODDER_COST", {"what": Words.amounts([["hay", 1500], ["oats", 500], ["rye", 500]]), "money": 99999}), Trough.WIDE - 16):
		ok(Pen.width(line) <= Trough.WIDE - 12, "„%s“ ist %d breit" % [line, Pen.width(line)])


## Die Seiten brauchen vom Spielfenster nur die Daten.
class Ui:
	var data: Dictionary


func test_shown_cows_fed_follow_the_choice() -> void:
	var game: Game = _winter(4, {"hay": 96, "oats": 500, "rye": 500})
	var ui := Ui.new()
	ui.data = game.data
	var said: Callable = func(more: int) -> String: return CowsPage.feeds(ui, game.view(game.current_farm()), more)
	same(said.call(1), Texts.say("UI_HAY_FEEDS", {"n": 2, "all": 5}), "nur Heu: zwei Kühe")
	accept(game, _feed(game, 50))
	same(said.call(1), Texts.say("UI_HAY_FEEDS", {"n": 4, "all": 5}), "halb und halb reicht es für vier")
	accept(game, _feed(game, 100))
	same(said.call(1), Texts.say("UI_HAY_FEEDS", {"n": 5, "all": 5}), "nur Hafer für alle")
