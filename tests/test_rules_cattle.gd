extends "res://tests/case.gd"
## Regel 5: Kalben, Milch, Versorgung, Alter und Futter.


## Keine Krankheit, kein Schwund, Wetter ohne Zuschläge; Kälber nur, wenn ein Test sie will.
func _quiet(change: Callable = Callable()) -> Game:
	var data: Dictionary = epoch()
	data["rules"]["cow"]["health"]["ill_percent"] = 0
	data["rules"]["cow"]["calving_percent"] = [0, 0, 0, 0]
	data["rules"]["cow"]["milk_season"] = [40, 40, 40, 40]
	for good: String in data["goods"]:
		data["goods"][good]["spoil_percent"] = 0
	for w: Dictionary in data["weather"]:
		w["feed_percent"] = 100
	if change.is_valid():
		change.call(data)
	return new_game(1, 4, "human", data)


## Zwei gesunde, versorgte Kühe im besten Alter, volle Speicher.
func _farm(game: Game) -> Dictionary:
	var farm: Dictionary = game.state["farms"][0]
	for cow: Dictionary in farm["cows"]:
		cow.merge({"age": 16, "milk": 1000, "health": 100, "quirks": [], "cared": true}, true)
	farm["money"] = 5000
	farm["stock"] = {"rye": 100, "oats": 0, "hay": 1200, "milk": 0}
	return farm


func _calvings(game: Game) -> int:
	return game.state["report"].filter(func(e: Dictionary) -> bool: return int(e["to"]) == 0 and (e["key"] == "CLOSE_CALF" or e["key"] == "CLOSE_BULL_CALF")).size()


func test_a_cow_calves_once_a_year() -> void:
	var game: Game = _quiet(func(d: Dictionary) -> void: d["rules"]["cow"]["calving_percent"] = [100, 100, 100, 100])
	var farm: Dictionary = _farm(game)
	var mothers: Array = farm["cows"].duplicate()
	for year: int in 2:
		var born: int = 0
		for season: int in 4:
			game.state["round"] = year * 4 + season
			farm["money"] = 5000
			farm["stock"]["hay"] = 1200
			farm["stock"]["rye"] = 100
			for cow: Dictionary in mothers:
				cow["cared"] = true
				cow["health"] = 100
			Closing.close_round(game.data, game.state)
			born += _calvings(game)
		same(born, 2, "Jahr %d: zwei Kühe, zwei Kälber, keins mehr" % (year + 1))


## Liefert die Kannen nach einer Runde im Frühling.
func _milk(cared: bool, hungry: bool = false, age: int = 16) -> int:
	var game: Game = _quiet(func(d: Dictionary) -> void:
		d["rules"]["cow"]["milk_peak_years"] = 8
		d["rules"]["cow"]["milk_drop_per_year"] = 10)
	var farm: Dictionary = _farm(game)
	for cow: Dictionary in farm["cows"]:
		cow["cared"] = cared
		cow["age"] = age
	if hungry:
		game.state["round"] = 3
		farm["stock"]["hay"] = 0
	Closing.close_round(game.data, game.state)
	return farm["stock"]["milk"]


func test_unkempt_or_hungry_cows_give_less_milk() -> void:
	# 2 Kühe zu 1000 Kilo, 40 % in der Jahreszeit = 800 Kilo, 10 Kilo je Kanne.
	same(_milk(true), 80, "versorgt und satt")
	# Die Regeln nennen kein Maß, der Kern setzt ein Drittel: 133 + 133 Kilo.
	same(_milk(false), 26, "vernachlässigt")
	same(_milk(true, true), 26, "hungrig")


func test_milk_falls_with_age() -> void:
	# Bis 8 Jahre voll, danach je Jahr 10 % weniger: mit 11 Jahren (44 Jahreszeiten) noch 70 %.
	same(_milk(true, false, 32), 80, "8 Jahre")
	same(_milk(true, false, 44), 56, "11 Jahre")


## „Frisst für zwei“, und eine Kuh braucht 48 Bund im Winter.
func test_the_glutton_eats_for_two() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = _farm(game)
	farm["cows"][0]["quirks"] = ["glutton"]
	farm["stock"]["hay"] = 240
	game.state["round"] = 3
	Closing.close_round(game.data, game.state)
	same(farm["stock"]["hay"], 96, "96 Bund für den Vielfraß, 48 für die andere")
	ok(not game.state["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY" and int(e["to"]) == 0), "keine hungert")


## Kuhstall 2: seltener krank. Das muss im Stall ankommen, nicht nur in der Rechnung der Zimmerei.
func test_new_stable_means_fewer_sick_cows() -> void:
	var sick: Array = []
	for level: int in [1, 2]:
		var game: Game = _quiet(func(d: Dictionary) -> void:
			d["rules"]["cow"]["health"]["ill_percent"] = 100
			d["buildings"]["stable"]["levels"][0]["effects"] = [{"on": "milk", "value": 110}, {"on": "ill", "value": 0}])
		var farm: Dictionary = _farm(game)
		farm["buildings"]["stable"]["level"] = level
		farm["cows"][0]["health"] = 60
		Closing.close_round(game.data, game.state)
		sick.append(farm["cows"][0]["health"])
	var health: Dictionary = epoch()["rules"]["cow"]["health"]
	same(sick, [60 + int(health["cared"]) - int(health["ill"]), 60 + int(health["cared"])], "alter Stall krank, neuer (hier auf 0 % gestellt) nicht")


## Folgen im Stall (Regel 13): Nur der Zustand der Gebäude, die mit Milch zu tun haben, kostet Milch.
func test_only_the_stable_costs_milk() -> void:
	var game: Game = _quiet()
	var farm: Dictionary = _farm(game)
	for id: String in ["house", "barn", "granary", "hayloft"]:
		farm["buildings"][id]["condition"] = 3
	Closing.close_round(game.data, game.state)
	same(farm["stock"]["milk"], 80, "alles andere baufällig, der Stall heil")
