extends "res://tests/case.gd"
## Nebenbei (Regel 17), Satz für Satz.

const Sidelines := preload("res://core/sidelines.gd")
const Carpenter := preload("res://core/carpenter.gd")


func _game(start: int = 1, data: Dictionary = epoch()) -> Game:
	var game: Game = new_game(start, 4, "human", data)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 5000
		farm["stock"]["rye"] = 100
	return game


func _me(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _move(game: Game, type: String, id: String) -> Dictionary:
	return {"farm": game.current_farm(), "type": type, "sideline": id}


## Ertrag einer Sache in einer Jahreszeit, gemessen an einem Zwilling ohne sie.
func _earned(id: String, season: int, weather: String = "", extra: Dictionary = {}, start: int = 3, age: int = 0, data: Dictionary = epoch()) -> int:
	var game: Game = _game(start, data)
	to_season(game, season)
	var twin: Game = copy_of(game)
	for g: Game in [game, twin]:
		for farm: Dictionary in g.state["farms"]:
			farm["money"] = 5000
			farm["stock"]["rye"] = 100
		if weather != "":
			g.state["weather"] = weather
	game.state["farms"][0]["sidelines"] = {id: int(game.state["round"]) - age}
	game.state["farms"][0]["sidelines"].merge(extra)
	for g: Game in [game, twin]:
		Closing.close_round(g.data, g.state)
	return int(game.state["farms"][0]["money"]) - int(twin.state["farms"][0]["money"])


func _calm() -> Dictionary:
	var data: Dictionary = epoch()
	data["sidelines"]["henhouse"]["fox_percent"] = 0
	return data


func test_prices_and_slots() -> void:
	var data: Dictionary = epoch()
	var prices: Dictionary = {"henhouse": 96, "garden": 60, "beehives": 120, "geese": 144, "orchard": 144, "spinning": 108, "horse": 240}
	for id: String in prices:
		same(data["sidelines"][id]["price"], prices[id], "Preis " + id)
	same(data["sidelines"].size(), 7, "sieben Sachen")
	same(Sidelines.slots(data, new_game().state["farms"][0]), 3, "drei Plätze")


func test_buying_and_clearing() -> void:
	var game: Game = _game()
	var farm: Dictionary = _me(game)
	refuse(game, _move(game, "buy_sideline", "quatsch"), "no_such_sideline")
	refuse(game, _move(game, "buy_sideline", "spinning"), "mudder_busy")
	farm["money"] = 50
	refuse(game, _move(game, "buy_sideline", "garden"), "no_money")
	farm["money"] = 5000
	var days: int = farm["days"]
	accept(game, _move(game, "buy_sideline", "garden"))
	same([farm["money"], farm["days"]], [4940, days], "kostet Geld, keine Arbeitstage")
	refuse(game, _move(game, "buy_sideline", "garden"), "already_owned")
	accept(game, _move(game, "buy_sideline", "geese"))
	accept(game, _move(game, "buy_sideline", "orchard"))
	refuse(game, _move(game, "buy_sideline", "henhouse"), "no_free_slot")
	refuse(game, _move(game, "clear_sideline", "henhouse"), "not_owned")
	accept(game, _move(game, "clear_sideline", "geese"))
	same(farm["money"], 4652, "Räumen gibt nichts zurück")
	farm["retired"] = true
	accept(game, _move(game, "buy_sideline", "spinning"))
	var view: Dictionary = game.view(game.current_farm())["me"]["sidelines"]
	same([view["free"], view["slots"], view["offers"].size()], [0, 3, 7], "Sicht")


func test_henhouse_and_the_fox() -> void:
	for season: int in 4:
		same(_earned("henhouse", season, "", {}, 3, 0, _calm()), 12, "1 Gr jede Jahreszeit %d" % season)
	var lost: int = 0
	for start: int in 200:
		lost += 1 if _earned("henhouse", 0, "", {}, start + 1) == 0 else 0
	ok(lost > 8 and lost < 36, "Fuchs 10 %%: %d von 200" % lost)


func test_garden_saves_grain_in_summer_and_autumn() -> void:
	var game: Game = _game()
	var farm: Dictionary = game.state["farms"][0]
	farm["sidelines"] = {"garden": 0}
	for season: int in 4:
		same(Sidelines.grain(game.data, farm, season), 2 if season in [1, 2] else 0, "Jahreszeit %d" % season)
	to_season(game, Closing.SUMMER)
	farm["stock"]["rye"] = 100
	var twin: Game = copy_of(game)
	twin.state["farms"][0]["sidelines"] = {}
	for g: Game in [game, twin]:
		Closing.close_round(g.data, g.state)
	same(int(game.state["farms"][0]["stock"]["rye"]) - int(twin.state["farms"][0]["stock"]["rye"]), 2, "2 Scheffel weniger")


func test_bees_by_weather_and_orchard() -> void:
	var seen: Array = []
	for weather: String in ["summer_hail", "summer_rain", "summer_drizzle", "summer_sun"]:
		seen.append(_earned("beehives", Closing.SUMMER, weather))
	same(seen, [24, 36, 60, 96], "2 bis 8 Gr, je nach Wetter")
	same(_earned("beehives", Closing.SPRING), 0, "nur im Sommer")
	same(_earned("beehives", Closing.SUMMER, "summer_sun", {"orchard": 1}), 120, "auch ein junger Baumgarten bringt 2 Gr mehr")


func test_geese_at_martinmas_before_the_rent() -> void:
	same(_earned("geese", Closing.AUTUMN), 72, "6 Gr zu Martini")
	same(_earned("geese", Closing.SUMMER), 0, "sonst nichts")
	var game: Game = _game()
	to_season(game, Closing.AUTUMN)
	var farm: Dictionary = game.state["farms"][0]
	farm["money"] = 8 * int(game.data["rules"]["lord"]["rent_per_plot"]) - 72
	farm["stock"]["rye"] = 100
	farm["corvee"] = "work"
	farm["sidelines"] = {"geese": 0}
	Closing.close_round(game.data, game.state)
	same([farm["bust"], farm["money"]], [0, 0], "die Gänse kommen vor dem Zins")


func test_orchard_from_the_fourth_year() -> void:
	for age: int in [0, 4, 8]:
		same(_earned("orchard", Closing.AUTUMN, "", {}, 3, age), 0, "nach %d Runden" % age)
	same(_earned("orchard", Closing.AUTUMN, "", {}, 3, 12), 108, "nach 12 Runden 9 Gr")


func test_spinning_in_winter() -> void:
	same(_earned("spinning", Closing.WINTER), 60, "5 Gr im Winter")
	same(_earned("spinning", Closing.AUTUMN), 0, "sonst nichts")


func test_save_and_computer_farms() -> void:
	var session: Session = Session.for_game(new_game(9, 4, "rule"))
	for i: int in 900:
		session.step()
	var got: Dictionary = Session.from_data(session.game.data, Canon.parse(JSON.stringify(session.to_data()))["value"])
	ok(got["ok"], "lädt nicht: " + got["reason"])
	session.run_to_end()
	got["session"].run_to_end()
	same(got["session"].game.state_hash(), session.game.state_hash(), "gleicher Verlauf")
	same(session.rejections, [], "keine abgelehnten KI-Züge")
	var bought: Dictionary = {}
	for move: Dictionary in session.log:
		if move["type"] == "buy_sideline":
			bought[move["sideline"]] = true
	ok(bought.size() >= 3, "gekauft: %s" % [bought.keys()])
	ok(not bought.has("horse"), "ein Pferd kauft kein Computerhof")


## Der Gemüsegarten zählt in der Anzeige mit: Genau der angezeigte Bedarf im Lager reicht, nichts wird zugekauft.
func test_shown_food_need_counts_the_garden() -> void:
	for season: int in 4:
		for garden: bool in [false, true]:
			var game: Game = _game()
			to_season(game, season)
			var farm: Dictionary = game.state["farms"][0]
			if garden:
				farm["sidelines"] = {"garden": int(game.state["round"])}
			farm["money"] = 5000
			var me: Dictionary = game.view(0)["me"]
			same(me["food_need"], me["food_by_season"][season], "laufende Jahreszeit")
			farm["stock"]["rye"] = Carpenter.before_spoil(me["food_need"], me["spoil_permille"]["rye"])
			farm["stock"]["oats"] = 0
			game.state["report"] = []
			Closing.close_round(game.data, game.state)
			var bought: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_FOOD_BOUGHT" and int(e["to"]) == 0)
			same(bought, [], "nichts zugekauft, Jahreszeit %d, Garten %s" % [season, garden])


## Jede Sache hat ihren festen Platz, und die Sicht liest sich nach dem Laden genauso wie davor.
func test_places_stay_and_the_view_survives_loading() -> void:
	var game: Game = _game()
	var who: int = game.current_farm()
	for id: String in ["geese", "garden", "henhouse"]:
		accept(game, _move(game, "buy_sideline", id))
	var places: Callable = func() -> Array: return game.view(who)["farms"][who]["sidelines"].map(func(s: Dictionary) -> Array: return [s["id"], s["place"]])
	same(places.call(), [["henhouse", 3], ["garden", 2], ["geese", 1]], "Reihenfolge der Daten, Platz nach Kauf")
	accept(game, _move(game, "clear_sideline", "garden"))
	same(places.call(), [["henhouse", 3], ["geese", 1]], "keiner rückt auf")
	accept(game, _move(game, "buy_sideline", "beehives"))
	same(places.call(), [["henhouse", 3], ["beehives", 2], ["geese", 1]], "der freie Platz wird wieder belegt")
	same(game.view(who)["me"]["sidelines"]["offers"].map(func(o: Dictionary) -> int: return o["place"]), [3, 0, 2, 1, 0, 0, 0], "auch im Angebot")
	var session: Session = Session.for_game(game)
	var got: Dictionary = Session.from_data(game.data, Canon.parse(JSON.stringify(session.to_data()))["value"])
	ok(got["ok"], "lädt nicht: " + got["reason"])
	if got["ok"]:
		for i: int in game.state["farms"].size():
			same(JSON.stringify(got["session"].game.view(i)), JSON.stringify(game.view(i)), "Sicht von Hof %d" % i)
