extends "res://tests/case.gd"
## Regel 13, Zimmerei: Ausbau, Verfall, Flicken.

const Carpenter := preload("res://core/carpenter.gd")


## Ohne Krankheit, Kälber und Sturm; Verfall nur, wenn ein Test ihn stellt.
func _quiet_game(change: Callable = Callable()) -> Game:
	var data: Dictionary = epoch()
	data["rules"]["cow"]["health"]["ill_percent"] = 0
	data["rules"]["cow"]["calving_percent"] = [0, 0, 0, 0]
	data["rules"]["buildings"]["wear_rounds"] = [300, 300]
	data["rules"]["buildings"]["storm_percent"] = 0
	if change.is_valid():
		change.call(data)
	return new_game(1, 4, "human", data)


func _close(game: Game) -> void:
	Closing.close_round(game.data, game.state)


func _keys(game: Game, farm: int) -> Array:
	return game.view(farm)["report"].map(func(e: Dictionary) -> String: return e["key"])


func test_prices_as_agreed() -> void:
	var rows: Array = []
	for b: Dictionary in epoch()["buildings"].values():
		for l: Dictionary in b["levels"]:
			rows.append([b["id"], int(l["price"]) / 12, l["days"]])
	same(rows, [["house", 45, 6], ["house", 80, 10], ["stable", 40, 6], ["barn", 28, 5], ["granary", 22, 4], ["hayloft", 15, 3]], "Preis in Groschen und Arbeitstage")
	same(epoch()["condition_list"].map(func(c: Dictionary) -> Array: return [c["id"], c["days"], int(c["price"]) / 12, c["milk_percent"], c["reputation"]]),
		[["good", 0, 0, 100, 0], ["worn", 1, 0, 100, 0], ["damaged", 3, 4, 90, 0], ["ruined", 5, 10, 80, -1]], "Flicken und Folgen")


func test_build_needs_money_days_and_a_free_site() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 335
	refuse(game, {"farm": 0, "type": "build", "building": "barn"}, "no_money")
	refuse(game, {"farm": 0, "type": "build", "building": "burg"}, "no_such_building")
	farm["money"] = 2000
	farm["days"] = 4
	refuse(game, {"farm": 0, "type": "build", "building": "barn"}, "no_days")
	farm["days"] = 20
	accept(game, {"farm": 0, "type": "build", "building": "barn"})
	same([farm["money"], farm["days"], farm["site"]], [2000 - 336, 15, "barn"], "bezahlt, gearbeitet, Gerüst steht")
	refuse(game, {"farm": 0, "type": "build", "building": "stable"}, "already_building")
	refuse(game, {"farm": 0, "type": "build", "building": "barn"}, "already_building")
	same(farm["buildings"]["barn"]["level"], 1, "noch das alte Gebäude")
	end_turns(game, 4)
	same([farm["buildings"]["barn"]["level"], farm["site"]], [2, ""], "nächste Runde fertig")
	ok(_keys(game, 0).has("CLOSE_BUILT"), "wird gemeldet")
	while game.current_farm() != 0:
		end_turns(game, 1)
	refuse(game, {"farm": 0, "type": "build", "building": "barn"}, "top_level")
	accept(game, {"farm": 0, "type": "build", "building": "stable"})


func test_house_twice() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	for level: int in [2, 3]:
		farm["money"] = 5000
		farm["stock"]["rye"] = 100
		farm["corvee"] = "none"
		var before: int = farm["reputation"]
		farm["site"] = "house"
		_close(game)
		same([farm["buildings"]["house"]["level"], farm["reputation"]], [level, before + 5], "Haupthaus %d" % level)
	same(game.view(0)["carpenter"]["buildings"][0]["build"], {}, "mehr geht nicht")


## Während das Gerüst steht, gilt noch das alte Gebäude; danach 5 % mehr, vor dem Zehnten.
func test_barn_gives_more_corn() -> void:
	for level: int in [1, 2]:
		var game: Game = _quiet_game()
		to_season(game, Closing.SUMMER)
		var farm: Dictionary = game.state["farms"][0]
		farm["buildings"]["barn"]["level"] = level
		farm["stock"]["rye"] = 0
		farm["stock"]["oats"] = 40
		game.state["harvest_grade"] = 1
		for i: int in 6:
			farm["fields"][i] = Closing.new_field(60)
			farm["fields"][i]["crop"] = "rye" if i < 4 else ""
			farm["fields"][i]["harvested"] = i < 4
		farm["site"] = "barn" if level == 1 else ""
		_close(game)
		# 4 Felder zu 30 = 120, mit Scheune 126. Zehnter 12, dann 6 Scheffel Essen.
		var got: int = 120 if level == 1 else 126
		same(farm["stock"]["rye"], got - 12 - 6, "Scheune %d" % level)


func test_stores_stop_rot() -> void:
	for level: int in [1, 2]:
		var game: Game = _quiet_game()
		var farm: Dictionary = game.state["farms"][0]
		farm["stock"] = {"rye": 100, "oats": 100, "hay": 100, "milk": 10}
		farm["buildings"]["granary"]["level"] = level
		farm["buildings"]["hayloft"]["level"] = level
		_close(game)
		same([farm["stock"]["rye"], farm["stock"]["oats"], farm["stock"]["hay"]], [89, 95, 96] if level == 1 else [94, 100, 100], "Schwund bei Stufe %d, 6 Roggen gegessen" % level)


## Durch ein kaputtes Dach regnet es aufs Korn. Ein ausgebauter Speicher hält auch beschädigt dicht.
func test_broken_stores_lose_more() -> void:
	var left: Array = []
	for row: Array in [[1, 0], [1, 1], [1, 2], [1, 3], [2, 2], [2, 3]]:
		var game: Game = _quiet_game()
		var farm: Dictionary = game.state["farms"][0]
		farm["stock"] = {"rye": 200, "oats": 200, "hay": 200, "milk": 0}
		for id: String in ["granary", "hayloft"]:
			farm["buildings"][id].merge({"level": row[0], "condition": row[1]}, true)
		_close(game)
		left.append([farm["stock"]["oats"], farm["stock"]["hay"]])
	same(left, [[190, 192], [190, 192], [180, 182], [170, 172], [200, 200], [200, 200]], "Hafer und Heu: gut, abgenutzt, beschädigt, baufällig, ausgebaut")


func _milk(level: int, condition: int) -> int:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["buildings"]["stable"]["level"] = level
	farm["buildings"]["stable"]["condition"] = condition
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = true
		cow["milk"] = 5000
		cow["health"] = 100
	farm["stock"]["milk"] = 0
	_close(game)
	return farm["stock"]["milk"]


func test_stable_and_its_state_change_milk() -> void:
	# 2 Kühe zu 5000 Kilo, davon 30 % im Frühling = 300 Kannen.
	same([_milk(1, 0), _milk(1, 1), _milk(1, 2), _milk(1, 3)], [300, 300, 270, 240], "gut, abgenutzt, beschädigt, baufällig")
	same([_milk(2, 0), _milk(2, 3)], [330, 264], "mit Ausbau, gut und baufällig")


func test_stable_keeps_cows_healthier() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = new_game(1, 4, "human", data).state["farms"][0]
	same(Carpenter.percent(data, farm, "ill"), 100, "alter Stall")
	farm["buildings"]["stable"]["level"] = 2
	ok(Carpenter.percent(data, farm, "ill") < 100, "neuer Stall")


## Alle Runden zählen: von gut bis baufällig in drei Schritten, dann bleibt es stehen und kostet jede Runde Ansehen.
func test_decay_goes_down_step_by_step() -> void:
	var game: Game = _quiet_game(func(d: Dictionary) -> void: d["rules"]["buildings"]["wear_rounds"] = [12, 12])
	var farm: Dictionary = game.state["farms"][0]
	var seen: Array = []
	for i: int in 48:
		farm["reputation"] = 50
		farm["bust"] = 0
		farm["money"] = 5000
		farm["alive"] = true
		game.state["report"] = []
		game.state["order"] = [0]
		game.state["phase"] = "play"
		game.state["weather"] = "autumn_fog"
		_close(game)
		seen.append(farm["buildings"]["stable"]["condition"])
	same([seen[10], seen[11], seen[22], seen[23], seen[34], seen[35], seen[47]], [0, 1, 1, 2, 2, 3, 3], "alle drei Jahre eine Stufe, unter baufällig geht es nicht")


func test_wear_takes_about_three_years() -> void:
	var data: Dictionary = epoch()
	var span: Array = data["rules"]["buildings"]["wear_rounds"]
	same(int(span[0]) + int(span[1]), 24, "im Schnitt 12 Runden")


func test_ruined_building_costs_reputation() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["buildings"]["house"]["condition"] = 3
	farm["buildings"]["barn"]["condition"] = 3
	farm["buildings"]["stable"]["condition"] = 2
	_close(game)
	same(farm["reputation"], 48, "zwei baufällige Gebäude, je 1 Ansehen")


func test_storm_costs_an_extra_step() -> void:
	for percent: int in [0, 100]:
		var game: Game = _quiet_game(func(d: Dictionary) -> void: d["rules"]["buildings"]["storm_percent"] = percent)
		var farm: Dictionary = game.state["farms"][0]
		farm["buildings"]["barn"]["wear"] = 1
		game.state["round"] = 2
		game.state["weather"] = "autumn_storm"
		_close(game)
		same([farm["buildings"]["house"]["condition"], farm["buildings"]["barn"]["condition"]], [0, 1] if percent == 0 else [1, 2], "Sturm mit %d Prozent" % percent)
		game.state["round"] = 3
		_close(game)
		same(farm["buildings"]["house"]["condition"], 0 if percent == 0 else 1, "Sturm zählt nur im Herbst")
	var chance: int = epoch()["rules"]["buildings"]["storm_percent"]
	ok(chance > 0 and chance < 100, "ein Sturm kann, muss aber nicht")


func test_repair_every_state() -> void:
	for row: Array in [[1, 1, 0], [2, 3, 48], [3, 5, 120]]:
		var game: Game = _quiet_game()
		var farm: Dictionary = game.state["farms"][0]
		var fix: Dictionary = {"farm": 0, "type": "repair", "buildings": ["stable"]}
		refuse(game, fix, "nothing_to_repair")
		farm["buildings"]["stable"]["condition"] = row[0]
		farm["money"] = 200
		farm["days"] = int(row[1]) - 1
		refuse(game, fix, "no_days")
		farm["days"] = 10
		if row[2] > 0:
			farm["money"] = int(row[2]) - 1
			refuse(game, fix, "no_money")
			farm["money"] = 200
		accept(game, fix)
		same([farm["buildings"]["stable"]["condition"], farm["days"], farm["money"]], [0, 10 - int(row[1]), 200 - int(row[2])], "geflickt aus Zustand %d" % row[0])


func test_repair_all_at_once() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	refuse(game, {"farm": 0, "type": "repair", "buildings": []}, "nothing_to_repair")
	farm["buildings"]["barn"]["condition"] = 1
	farm["buildings"]["house"]["condition"] = 3
	var all: Dictionary = game.view(0)["carpenter"]["repair_all"]
	same([all["buildings"], all["days"], all["price"], all["reason"]], [["house", "barn"], 6, 120, ""], "alles, was nötig ist")
	refuse(game, {"farm": 0, "type": "repair", "buildings": ["barn", "barn"]}, "move_shape")
	refuse(game, {"farm": 0, "type": "repair", "buildings": ["barn", 7]}, "move_shape")
	refuse(game, {"farm": 0, "type": "repair", "buildings": ["barn", "stable"]}, "nothing_to_repair")
	accept(game, {"farm": 0, "type": "repair", "buildings": all["buildings"]})
	same([farm["days"], farm["money"]], [14, 600], "6 Tage und 10 Groschen")


func test_no_repair_under_scaffold_and_new_is_whole() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["buildings"]["barn"]["condition"] = 2
	accept(game, {"farm": 0, "type": "build", "building": "barn"})
	refuse(game, {"farm": 0, "type": "repair", "buildings": ["barn"]}, "under_scaffold")
	same(game.view(0)["carpenter"]["repair_all"]["buildings"], [], "steht nicht bei „alles flicken“")
	_close(game)
	same(farm["buildings"]["barn"]["condition"], 0, "neu gebaut ist heil")


func test_view_tells_all() -> void:
	var game: Game = _quiet_game()
	var farm: Dictionary = game.state["farms"][0]
	farm["buildings"]["stable"]["condition"] = 3
	var stable: Dictionary = game.view(0)["carpenter"]["buildings"][1]
	same([stable["id"], stable["condition_id"], stable["build"]["price"], stable["build"]["days"], stable["build"]["reason"]], ["stable", "ruined", 480, 6, ""], "Ausbau")
	ok(stable["build"]["effects"].has({"key": "EFFECT_MILK", "args": {"before": 80, "after": 110}}), "Milch vorher und nachher: %s" % [stable["build"]["effects"]])
	same(stable["repair"]["effects"], [{"key": "EFFECT_MILK", "args": {"before": 80, "after": 100}}, {"key": "EFFECT_SHABBY", "args": {"before": -1, "after": 0}}], "Flicken vorher und nachher")
	var loft: Dictionary = game.view(0)["carpenter"]["buildings"][4]
	same(loft["build"]["effects"], [{"key": "EFFECT_SPOIL", "args": {"before": 4, "after": 0, "good": "GOOD_HAY"}}], "Heuschober")
	same(game.view(2)["farms"][0]["buildings"]["stable"], {"level": 1, "condition": 3, "site": false}, "Nachbarn sehen den Zustand")
	ok(not Canon.to_text(game.view(0)).contains("\"wear\""), "wann es bröckelt, bleibt geheim")


## Speichern mitten im Bau: Danach geht es genauso weiter.
func test_save_during_building() -> void:
	var game: Game = new_game(9)
	game.state["farms"][0]["money"] = 2000
	accept(game, {"farm": 0, "type": "build", "building": "stable"})
	accept(game, {"farm": 0, "type": "buy_tool", "tool": "dung_fork"})
	var loaded: Dictionary = Game.from_json(game.data, game.to_json())
	ok(loaded["ok"], "lädt nicht: " + loaded["reason"])
	for g: Game in [game, loaded["game"]]:
		end_turns(g, 9)
	same(loaded["game"].state_hash(), game.state_hash(), "gleicher Verlauf")
	same(loaded["game"].state["farms"][0]["buildings"]["stable"]["level"], 2, "Stall ist fertig")
