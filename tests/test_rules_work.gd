extends "res://tests/case.gd"
## Regeln 3, 8, 9 und 13: Was Arbeit und Gesinde kosten, Frondienst, Schmied und Zimmerei.
## Zahlen, die sich beim Ausbalancieren ändern dürfen, setzt jeder Test selbst; die Erwartung steht dann von Hand daneben.

const Smith := preload("res://core/smith.gd")


## Ohne Krankheit, Kälber, Schwund, Verfall und Wetterzuschläge.
func _quiet(change: Callable = Callable()) -> Game:
	var data: Dictionary = epoch()
	data["rules"]["cow"]["health"]["ill_percent"] = 0
	data["rules"]["cow"]["calving_percent"] = [0, 0, 0, 0]
	data["rules"]["buildings"]["wear_rounds"] = [300, 300]
	data["rules"]["buildings"]["storm_percent"] = 0
	for good: String in data["goods"]:
		data["goods"][good]["spoil_percent"] = 0
	if change.is_valid():
		change.call(data)
	return new_game(1, 4, "human", data)


## Springt zur Jahreszeit und dort zu Hof 0.
func _at(game: Game, season: int) -> Dictionary:
	to_season(game, season)
	while game.current_farm() != 0:
		end_turns(game, 1)
	return game.state["farms"][0]


func test_care_costs_a_day_per_grown_cow() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = game.state["farms"][0]
	var days: int = farm["days"]
	accept(game, {"farm": 0, "type": "care", "cow": farm["cows"][0]["id"]})
	same(farm["days"], days - 1, "eine Kuh, ein Tag")
	farm["cows"][1]["quirks"] = ["singer"]
	accept(game, {"farm": 0, "type": "care", "cow": farm["cows"][1]["id"]})
	same(farm["days"], days - 3, "wer vorsingen lässt, braucht einen Tag mehr")


func test_field_and_meadow_work_costs_days() -> void:
	var game: Game = _quiet()
	var work: Dictionary = game.data["rules"]["work"]
	same([work["sow"], work["harvest"], work["mow"], work["manure"]], [2, 3, 3, 1], "Tabelle aus Regel 3")
	var farm: Dictionary = _at(game, Closing.SUMMER)
	farm["days"] = 20
	farm["manure"] = 6
	accept(game, {"farm": 0, "type": "harvest", "field": 0})
	same(farm["days"], 17, "Feld ernten 3")
	accept(game, {"farm": 0, "type": "mow", "meadow": 0})
	same(farm["days"], 14, "Wiese mähen 3")
	accept(game, {"farm": 0, "type": "manure", "field": 0})
	same(farm["days"], 13, "Mist fahren 1")
	farm["days"] = 2
	refuse(game, {"farm": 0, "type": "harvest", "field": 1}, "no_days")
	refuse(game, {"farm": 0, "type": "mow", "meadow": 1}, "no_days")


func test_corvee_worked_costs_days() -> void:
	for row: Array in [[Closing.SUMMER, 2], [Closing.AUTUMN, 3]]:
		var game: Game = _quiet(func(d: Dictionary) -> void: d["rules"]["lord"]["corvee_days"] = [0, 2, 3, 0])
		var farm: Dictionary = _at(game, row[0])
		farm["days"] = 20
		var money: int = farm["money"]
		accept(game, {"farm": 0, "type": "corvee", "mode": "work"})
		same([farm["days"], farm["money"]], [20 - int(row[1]), money], "Frondienst in Jahreszeit %d" % row[0])
		farm["corvee"] = "open"
		farm["days"] = int(row[1]) - 1
		refuse(game, {"farm": 0, "type": "corvee", "mode": "work"}, "no_days")


func test_corvee_bought_off_costs_money() -> void:
	for row: Array in [[Closing.SUMMER, 28], [Closing.AUTUMN, 42]]:
		var game: Game = _quiet(func(d: Dictionary) -> void:
			d["rules"]["lord"]["corvee_days"] = [0, 2, 3, 0]
			d["rules"]["lord"]["corvee_day_price"] = 14)
		var farm: Dictionary = _at(game, row[0])
		farm["money"] = 1000
		farm["days"] = 20
		accept(game, {"farm": 0, "type": "corvee", "mode": "pay"})
		same([farm["money"], farm["days"]], [1000 - int(row[1]), 20], "Freikaufen in Jahreszeit %d" % row[0])


## Tagelöhner kosten Geld, bringen 3 Tage, werden teurer, je mehr gemietet sind, und sind nicht unbegrenzt.
func test_day_labourers() -> void:
	var game: Game = _quiet(func(d: Dictionary) -> void:
		d["rules"]["labor"]["day_price"] = [0, 100, 100, 0]
		d["rules"]["labor"]["day_step_percent"] = 10
		d["rules"]["labor"]["laborers_max"] = 2)
	to_season(game, Closing.SUMMER)
	var first: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][first]
	farm["money"] = 1000
	farm["days"] = 0
	var hire: Dictionary = {"farm": first, "type": "hire_laborer"}
	accept(game, hire)
	same([farm["money"], farm["days"]], [900, 3], "erster Tagelöhner")
	accept(game, hire)
	same([farm["money"], farm["days"]], [790, 6], "der zweite ist 10 Prozent teurer")
	refuse(game, hire, "nobody_left")
	end_turns(game, 1)
	var other: Dictionary = game.state["farms"][game.current_farm()]
	other["money"] = 1000
	accept(game, {"farm": game.current_farm(), "type": "hire_laborer"})
	same(other["money"], 880, "auch für den Nachbarn teurer")
	to_season(game, Closing.AUTUMN)
	var next: Dictionary = game.state["farms"][game.current_farm()]
	next["money"] = 1000
	accept(game, {"farm": game.current_farm(), "type": "hire_laborer"})
	same(next["money"], 900, "neue Jahreszeit, wieder der alte Preis")


func test_bad_reputation_gets_no_farmhand() -> void:
	var game: Game = _quiet(func(d: Dictionary) -> void: d["rules"]["labor"]["hand_reputation_min"] = 15)
	var farm: Dictionary = _at(game, Closing.AUTUMN)
	farm["reputation"] = 14
	refuse(game, {"farm": 0, "type": "hire_hand"}, "bad_reputation")
	farm["reputation"] = 15
	accept(game, {"farm": 0, "type": "hire_hand"})


## Zu Martini für ein ganzes Jahr: vier Jahreszeiten da, danach nur, wer neu eingestellt wird.
func test_farmhand_stays_one_year() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = game.state["farms"][0]
	game.state["round"] = 2
	farm["hands_next"] = 1
	for r: int in range(2, 6):
		farm["money"] = 5000
		farm["stock"]["rye"] = 100
		game.state["round"] = r
		Closing.close_round(game.data, game.state)
		same(farm["hands"], 1, "Jahreszeit %d des Dienstjahrs" % (r - 1))
	farm["hands_next"] = 1
	farm["money"] = 5000
	game.state["round"] = 6
	Closing.close_round(game.data, game.state)
	same(farm["hands"], 1, "neu eingestellt ist einer, nicht zwei")
	for r: int in range(7, 11):
		farm["money"] = 5000
		farm["stock"]["rye"] = 100
		game.state["round"] = r
		Closing.close_round(game.data, game.state)
	same(farm["hands"], 0, "ohne neuen Vertrag ist die Stelle leer")


func test_wage_follows_reputation() -> void:
	for row: Array in [[50, 100], [100, 60], [75, 80], [0, 140]]:
		var game: Game = _quiet(func(d: Dictionary) -> void:
			d["rules"]["labor"]["hand_wage"] = 100
			d["rules"]["labor"]["wage_reputation_percent"] = 40)
		var farm: Dictionary = game.state["farms"][0]
		farm["hands"] = 1
		farm["reputation"] = row[0]
		farm["money"] = 1000
		farm["stock"]["rye"] = 100
		Closing.close_round(game.data, game.state)
		same(farm["money"], 1000 - int(row[1]), "Lohn bei Ansehen %d" % row[0])


## Mit dem beschlagenen Wagen reichen 2 Tage zum Ernten, ohne ihn nicht.
func test_wagon_lets_the_last_two_days_harvest() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = _at(game, Closing.SUMMER)
	farm["days"] = 2
	refuse(game, {"farm": 0, "type": "harvest", "field": 0}, "no_days")
	farm["tools"] = ["wagon"]
	accept(game, {"farm": 0, "type": "harvest", "field": 0})
	same(farm["days"], 0, "Ernten 2")


func test_no_sowing_without_days() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = game.state["farms"][0]
	farm["days"] = 1
	refuse(game, {"farm": 0, "type": "sow", "field": 2, "crop": "oats"}, "no_days")
	farm["tools"] = ["plough"]
	accept(game, {"farm": 0, "type": "sow", "field": 2, "crop": "oats"})
	same(farm["days"], 0, "mit Eisenpflug reicht ein Tag")


## Flicken stellt die Uhr neu: Was eben noch kurz vor der nächsten Stufe stand, ist danach nicht gleich wieder abgenutzt.
func test_repair_resets_the_wear() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = game.state["farms"][0]
	farm["buildings"]["barn"].merge({"condition": 1, "wear": 1}, true)
	accept(game, {"farm": 0, "type": "repair", "buildings": ["barn"]})
	Closing.close_round(game.data, game.state)
	same(farm["buildings"]["barn"]["condition"], 0, "bleibt heil")
