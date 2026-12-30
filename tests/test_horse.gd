extends "res://tests/case.gd"
## Das Pferd aus dem Nebenbei: kostet jede Runde Geld und Arbeitstage und bringt nichts.

const Sidelines := preload("res://core/sidelines.gd")
const Family := preload("res://core/family.gd")
const Words := preload("res://ui/words.gd")
const NR7: String = "res://tests/faelle/nr7_herbst.json"


## Zwei gleiche Partien, in der ersten hat Hof 0 ein Pferd.
func _pair(start: int = 3, season: int = Closing.SPRING) -> Array[Game]:
	var game: Game = new_game(start)
	to_season(game, season)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 5000
		farm["stock"]["rye"] = 100
	var twin: Game = copy_of(game)
	_give(game)
	return [game, twin]


func _give(game: Game, who: int = 0) -> void:
	game.state["farms"][who]["sidelines"]["horse"] = int(game.state["round"])
	game.state["farms"][who]["side_places"][0] = "horse"


func _told(game: Game, start: String) -> Array:
	return game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) == 0 and str(e["key"]).begins_with(start))


func test_buying_and_clearing() -> void:
	var game: Game = new_game()
	var who: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][who]
	farm["money"] = 239
	refuse(game, {"farm": who, "type": "buy_sideline", "sideline": "horse"}, "no_money")
	farm["money"] = 300
	var said: Array = accept(game, {"farm": who, "type": "buy_sideline", "sideline": "horse"})
	same([farm["money"], farm["side_places"], said[0]["key"]], [60, ["horse", "", ""], "SIDELINE_BOUGHT_HORSE"], "20 Groschen, ein Platz")
	var o: Dictionary = game.view(who)["me"]["sidelines"]["offers"][-1]
	same([o["id"], o["price"], o["upkeep"], o["days_off"], o["income"]], ["horse", 240, 72, 2, [0, 0, 0, 0]], "die Sicht nennt die Kosten")
	said = accept(game, {"farm": who, "type": "clear_sideline", "sideline": "horse"})
	same([farm["money"], farm["side_places"], said[0]["key"]], [60, ["", "", ""], "SIDELINE_CLEARED_HORSE"], "Weggeben gibt nichts zurück")


func test_upkeep_every_season() -> void:
	for season: int in 4:
		var games: Array[Game] = _pair(3, season)
		for g: Game in games:
			Closing.close_round(g.data, g.state)
		same(int(games[1].state["farms"][0]["money"]) - int(games[0].state["farms"][0]["money"]), 72, "6 Groschen in Jahreszeit %d, sonst nichts" % season)
		same(_told(games[0], "CLOSE_UPKEEP"), [{"to": 0, "key": "CLOSE_UPKEEP", "args": {"money": 72}}], "Meldung")
		same(_told(games[1], "CLOSE_UPKEEP"), [], "ohne Pferd keine")


func test_two_days_less_and_never_below_zero() -> void:
	var games: Array[Game] = _pair()
	for g: Game in games:
		end_turns(g, 4)
	same(int(games[1].state["farms"][0]["days"]) - int(games[0].state["farms"][0]["days"]), 2, "2 Arbeitstage weniger")
	same(games[1].state["farms"][1]["days"], games[0].state["farms"][1]["days"], "Nachbarn behalten ihre")
	var farm: Dictionary = games[0].state["farms"][0]
	farm["people"] = 0
	same(Closing.days_of(games[0].data, games[0].state, farm), 0, "nie unter 0")


## Es nimmt nur, was da ist, und zwar erst nach allem anderen.
func test_never_the_reason_for_going_bust() -> void:
	for row: Array in [[100, 28, 72, "CLOSE_UPKEEP"], [72, 0, 72, "CLOSE_UPKEEP"], [50, 0, 50, "CLOSE_UPKEEP_SHORT"], [0, 0, 0, "CLOSE_UPKEEP_NONE"]]:
		var game: Game = _pair(3, Closing.AUTUMN)[0]
		var farm: Dictionary = game.state["farms"][0]
		farm["corvee"] = "work"
		# Danach ist genau so viel übrig, wie in der ersten Spalte steht.
		farm["money"] = (farm["fields"].size() + farm["meadows"].size()) * int(game.data["rules"]["lord"]["rent_per_plot"]) + int(row[0])
		Closing.close_round(game.data, game.state)
		same([farm["money"], farm["bust"], farm["alive"], farm["sidelines"].has("horse")], [row[1], 0, true, true], "nach dem Zins noch %d" % row[0])
		same(_told(game, "CLOSE_UPKEEP").map(func(e: Dictionary) -> Array: return [e["key"], e["args"]["money"]]), [[row[3], row[2]]], "Meldung bei %d" % row[0])
		same(_told(game, "CLOSE_RENT_UNPAID"), [], "der Zins ist bezahlt")


func test_a_broke_farm_keeps_the_horse() -> void:
	var game: Game = _pair(3, Closing.AUTUMN)[0]
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 0
	for good: String in farm["stock"]:
		farm["stock"][good] = 0
	Closing.close_round(game.data, game.state)
	same([farm["bust"], farm["alive"], farm["sidelines"].has("horse")], [1, true, true], "pleite wegen Zins und Küche, das Pferd bleibt")
	same(farm["money"], int(game.data["rules"]["bankruptcy"]["family_money"]) - 72, "bezahlt von der Verwandtschaft")


func test_family_is_happy() -> void:
	var game: Game = _pair()[0]
	var farm: Dictionary = game.state["farms"][0]
	farm["partner"] = {}
	farm["kids"] = []
	Closing.close_round(game.data, game.state)
	same(_told(game, "CLOSE_HORSE"), [], "allein freut sich keiner")
	farm["partner"] = {"name": "Levke", "female": true, "kind": "diligent", "look": 0}
	farm["kids"] = [{"id": 900, "name": "Gesche", "female": true, "born": -20, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1},
		{"id": 901, "name": "Baby", "female": true, "born": 0, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1},
		{"id": 902, "name": "Fort", "female": true, "born": -20, "gift": "smith", "learned": "", "trade": "smith", "until": 99, "asked": -1}]
	var names: Array = []
	var keys: Array = []
	for round_: int in 10:
		game.state["round"] = round_
		farm["money"] = 5000
		Closing._upkeep(game.data, game.state, 0, farm)
	for e: Dictionary in _told(game, "CLOSE_HORSE"):
		names.append(e["args"]["name"])
		keys.append(e["key"])
	same([names.size(), names.count("Levke"), names.count("Gesche")], [10, 5, 5], "reihum, wer zu Hause ist und reden kann")
	for key: String in Closing.HORSE_JOY:
		same(keys.count(key), 2, key)


func test_line_at_the_end() -> void:
	var game: Game = new_game(3, 4, "human", epoch(), 4)
	_give(game)
	_give(game, 1)
	_give(game, 2)
	game.state["farms"][1]["alive"] = false
	while not game.is_over():
		game.state["farms"][0]["money"] = 5000
		game.state["farms"][2]["money"] = 5000
		end_turns(game, 1)
	var got: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "GAME_OVER_HORSE").map(func(e: Dictionary) -> int: return e["to"])
	same(got, [0, 2], "wer am Ende eins hat und noch da ist")


## Gleicher Würfel, gleiche Partie: Nur der Zuschlag aus den Daten verschiebt die Grenze.
func test_data_shifts_the_spring_roll() -> void:
	var data: Dictionary = epoch()
	same([data["rules"]["family"]["birth_percent"], data["sidelines"]["horse"]["birth_percent"]], [35, 7], "Werte")
	for id: String in data["sidelines"]:
		same(int(data["sidelines"][id]["birth_percent"]) > 0, id == "horse", id)
	var game: Game = new_game(3, 4, "human", data)
	game.state["round"] = 4
	var farm: Dictionary = game.state["farms"][0]
	farm["partner"] = {"name": "Levke", "female": true, "kind": "diligent", "look": 0}
	var born: Array = [0, 0]
	var lost: int = 0
	for start: int in 2000:
		var got: Array = []
		for i: int in 2:
			farm["sidelines"] = {"horse": 0} if i == 1 else {}
			farm["kids"] = []
			game.state["rng"] = Rng.seeded(start + 1)
			Family.new_round(data, game.state, 0, true)
			got.append(farm["kids"].size())
			born[i] += farm["kids"].size()
		lost += 1 if got[0] > got[1] else 0
	same(lost, 0, "nie eins weniger")
	ok(absi(born[0] - 700) < 70 and absi(born[1] - 840) < 70, "35 und 42 %% von 2000: %s" % [born])


func test_bill_names_the_horse() -> void:
	var lines: Array = [{"key": "CLOSE_RENT", "args": {"money": 100}}, {"key": "CLOSE_UPKEEP_SHORT", "args": {"money": 50}}]
	same(Words.money_bill({"before": {"money": 150}, "after": {"money": 0}, "lines": lines}, ""),
		[["UI_BILL_BEFORE", 150, true], ["UI_BILL_RENT", -100, false], ["SIDELINE_HORSE", -50, false], ["UI_BILL_AFTER", 0, true]], "Rechnung geht auf")


## Ein echter Stand aus Nr. 7 kennt das Pferd nicht, sonst ist er wie jetzt.
func test_saves_of_nr_7_load() -> void:
	var saved: Dictionary = Canon.parse(FileAccess.get_file_as_string(NR7))["value"]
	same([saved["state"]["format"], saved["state"]["data_hash"]], [14, Game.HASH_BEFORE_HORSE], "Fassung und Daten von Nr. 7")
	var got: Dictionary = Session.from_data(epoch(), saved)
	same(got["reason"], "", "lädt")
	if not got["ok"]:
		return
	var session: Session = got["session"]
	var after: Dictionary = session.game.state.duplicate(true)
	same(after["data_hash"], Game.HASH_NOW, "angehoben")
	after["data_hash"] = saved["state"]["data_hash"]
	# Gestalt, Aussehen und Eigenart kamen erst danach dazu, siehe test_figure.gd und test_nature.gd.
	after["format"] = saved["state"]["format"]
	for farm: Dictionary in after["farms"]:
		farm.erase("figure")
		farm.erase("look")
		farm["head"].erase("chosen")
		farm.erase("nature")
	same(Canon.hash_of(after), Canon.hash_of(saved["state"]), "sonst unverändert")
	same([session.origin, session.marks], [{}, []], "von vorn nachspielen geht damit nicht mehr")
	ok(Session.from_data(epoch(), Canon.parse(Canon.to_text(session.to_data()))["value"])["ok"], "lässt sich wieder speichern und laden")
	session.run_to_end()
	ok(session.game.is_over() and session.rejections.is_empty(), "zu Ende gespielt")
	var other: Dictionary = epoch()
	other["sidelines"]["horse"]["price"] = 241
	same(Session.from_data(other, saved)["reason"], "save_format", "mit fremden Spieldaten nicht")
