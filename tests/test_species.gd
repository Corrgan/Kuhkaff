extends "res://tests/case.gd"
## Das Tiermodell: Jedes Tier trägt seine Art, und was die Art ausmacht, steht in species.json. Für Kühe hat sich dabei
## nichts geändert. Die festen Zahlen hier sind die von vor dem Umbau.

const View := preload("res://core/view.gd")
## Je ein Stand aus den Testversionen Nr. 4 und Nr. 5 und einer mit den Regeln von Nr. 6: Kühe im Stall und im Angebot.
const OLD: Array[String] = ["res://tests/faelle/nr4_winter.json", "res://tests/faelle/nr5_fruehling.json", "res://tests/faelle/nr6_vieh.json"]


func _cow(values: Dictionary) -> Dictionary:
	return {"kind": "cow", "age": 16, "weight": 175, "milk": 350, "health": 75, "temper": 60, "quirks": []}.merged(values, true)


func _state(path: String) -> Dictionary:
	return Canon.parse(FileAccess.get_file_as_string(path))["value"]["match"]["session"]["state"]


func _animals(state: Dictionary) -> Array:
	var out: Array = state["offers"].map(func(o: Dictionary) -> Dictionary: return o["cow"])
	for farm: Dictionary in state["farms"]:
		out.append_array(farm["cows"])
	return out


func test_cow_is_worth_the_same() -> void:
	var data: Dictionary = epoch()
	# Fleisch 175 x 14 / 10 = 245, Milch 350 x 7 x 0,3 = 735, mit Gemüt 749. Davon 82 % für die Gesundheit.
	same(Cows.value(data, _cow({}), 10000), 815, "Startkuh")
	same(Cows.value(data, _cow({}), 5000), 407, "halber Viehpreis")
	same(Cows.value(data, _cow({"age": 4, "weight": 100, "milk": 400, "health": 80, "temper": 50}), 10000), 567, "Kalb")
	same(Cows.value(data, _cow({"age": 48, "weight": 170, "milk": 300, "health": 50, "temper": 50}), 10000), 213, "alte Kuh")
	same([Cows.hay_need(data, _cow({}), 100), Cows.hay_need(data, _cow({"age": 7}), 100)], [48, 24], "Winterheu, groß und klein")
	same([Cows.is_adult(data, _cow({"age": 7})), Cows.is_adult(data, _cow({"age": 8}))], [false, true], "erwachsen ab zwei Jahren")
	same(new_game().state["farms"][0]["cows"].map(func(c: Dictionary) -> int: return c["cost"]), [815, 815], "zwei Startkühe")


## Milch, Mist und Bullenkalb einer Runde, für zwei gepflegte Startkühe im Frühling.
func test_cow_gives_the_same() -> void:
	var data: Dictionary = epoch()
	data["species"]["cow"].merge({"ill_percent": 0, "birth_percent": [100, 0, 0, 0]}, true)
	var seen: Dictionary = {}
	for start: int in 12:
		var game: Game = new_game(start, 4, "human", data)
		var farm: Dictionary = game.state["farms"][0]
		for cow: Dictionary in farm["cows"]:
			cow["cared"] = true
		var manure: int = farm["manure"]
		end_turns(game, 4)
		# 350 x 30 % = 105 Liter, mit Gesundheit 91, zweimal 182: 18 Kannen.
		var report: Array = View.report_for(game.state["report"], 0)
		same(report.filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_MILK").map(func(e: Dictionary) -> int: return e["args"]["n"]), [18], "Milch")
		same(int(farm["manure"]) - manure, 2, "eine Fuhre Mist je Kuh")
		for e: Dictionary in report:
			if e["key"] == "CLOSE_BULL_CALF":
				same(e["args"]["money"], 60, "Bullenkalb")
				seen["bull"] = true
		for calf: Dictionary in farm["cows"].slice(2):
			same([calf["kind"], calf["weight"], calf["age"]], ["cow", 35, 0], "Kuhkalb")
			seen["calf"] = true
	same(seen.size(), 2, "beide Arten Kalb kamen vor")


## Jede Zahl kommt aus der Art des Tiers und nicht mehr aus festen Kuhregeln.
func test_values_come_from_the_kind() -> void:
	var data: Dictionary = epoch()
	data["species"]["pig"] = data["species"]["cow"].duplicate(true)
	data["species"]["pig"].merge({"id": "pig", "adult_age": 4, "young_weight": 10, "adult_weight": 70, "meat_per_10kg": 30, "perf_value_permille": 23000, "useful_years": 6, "horizon_max": 4,
		"feed_adult": 12, "feed_young": 6, "unit": 2, "birth_percent": [0, 0, 0, 0], "ill_percent": 0}, true)
	var pig: Dictionary = _cow({"kind": "pig", "age": 8, "weight": 70, "milk": 3})
	# Fleisch 70 x 30 / 10 = 210, Leistung 3 x 4 x 23 = 276, mit Gemüt 281. Davon 82 %.
	same(Cows.value(data, pig, 10000), 402, "Wert")
	same([Cows.is_adult(data, _cow({"kind": "pig", "age": 4})), Cows.is_adult(data, _cow({"age": 4}))], [true, false], "erwachsen")
	same([Cows.hay_need(data, pig, 100), Cows.hay_need(data, pig.merged({"age": 3}, true), 100)], [12, 6], "Futter")
	var game: Game = new_game(3, 4, "human", data)
	var farm: Dictionary = game.state["farms"][0]
	farm["cows"][0].merge({"kind": "pig", "age": 1, "weight": 10}, true)
	farm["cows"][1].merge({"kind": "pig", "cared": true}, true)
	var young: Dictionary = Cows.newborn(data, game.state, farm["cows"][1], farm["cows"])
	same([young["kind"], young["weight"]], ["pig", 10], "Junges nach der Mutter")
	var manure: int = farm["manure"]
	farm["cows"].append(farm["cows"][1].duplicate(true).merged({"id": 9001}, true))
	end_turns(game, 4)
	same(farm["cows"][0]["weight"], 10 + (70 - 10) / 4, "wächst wie seine Art")
	same(int(farm["manure"]) - manure, 1, "zwei halbe Einheiten sind eine Fuhre")


func test_every_animal_has_a_kind() -> void:
	var game: Game = new_game(8, 5, "rule")
	var session: Session = Session.for_game(game)
	for i: int in 700:
		session.step()
		if i % 50 == 0:
			ok(_animals(game.state).all(func(c: Dictionary) -> bool: return is_same(c.get("kind"), "cow")), "Tier ohne Art nach Schritt %d" % i)
	ok(game.view(0)["me"]["cows"].all(func(c: Dictionary) -> bool: return c["kind"] == "cow"), "auch in der Sicht")


## Ein alter Stand bekommt nur die Art dazu, sonst bleibt jedes Tier und jede Zahl, wie sie war.
func test_old_saves_stay_the_same() -> void:
	for path: String in OLD:
		var old: Dictionary = _state(path)
		var got: Dictionary = Game.from_json(epoch(), Canon.to_text(old))
		ok(got["ok"], "%s lädt: %s" % [path, got["reason"]])
		if not got["ok"]:
			continue
		var animals: Array = _animals(got["game"].state)
		ok(animals.size() > 8 and animals.all(func(c: Dictionary) -> bool: return c["kind"] == "cow"), "alles Kühe: " + path)
		ok(Game.from_json(epoch(), got["game"].to_json())["ok"], "lässt sich wieder speichern und laden: " + path)
	var before: Dictionary = _state(OLD[2])
	same(before["format"], 12, "Fassung von Nr. 6")
	var after: Dictionary = Game.from_json(epoch(), Canon.to_text(before))["game"].state.duplicate(true)
	same([after["format"], after["data_hash"]], [Game.FORMAT, Game.HASH_NOW], "angehoben")
	for cow: Dictionary in _animals(after):
		cow.erase("kind")
	# Spätere Fassungen dürfen Felder ergänzen. Was damals im Stand war, steht noch genauso da.
	for i: int in before["farms"].size():
		after["farms"][i]["head"].erase("chosen")
		for key: String in before["farms"][i]:
			same(after["farms"][i].get(key), before["farms"][i][key], "Hof %d, %s" % [i, key])
	for key: String in before:
		if not key in ["format", "data_hash", "farms"]:
			same(after.get(key), before[key], key)


func test_broken_kinds_are_refused() -> void:
	var game: Game = new_game()
	for change: Callable in [func(c: Dictionary) -> void: c["kind"] = "horse", func(c: Dictionary) -> void: c["kind"] = 3, func(c: Dictionary) -> void: c.erase("kind")]:
		for part: int in 2:
			var twin: Game = copy_of(game)
			change.call(twin.state["farms"][1]["cows"][0] if part == 0 else twin.state["offers"][0]["cow"])
			same(Game.from_json(game.data, twin.to_json())["reason"], "save_broken", "Stall" if part == 0 else "Angebot")
	for broken: Callable in [func(s: Dictionary) -> void: s["farms"] = 7, func(s: Dictionary) -> void: s["farms"][0] = 7, func(s: Dictionary) -> void: s["farms"][0]["cows"] = [7],
			func(s: Dictionary) -> void: s["offers"] = {}, func(s: Dictionary) -> void: s["offers"][0] = 7, func(s: Dictionary) -> void: s["offers"][0].erase("cow")]:
		var old: Dictionary = _state(OLD[2])
		broken.call(old)
		same(Game.from_json(epoch(), Canon.to_text(old))["ok"], false, "kaputter alter Stand")


func test_data_needs_the_cow() -> void:
	for wrong: Array in [["DATA_ERR_NEEDED", "species", func(s: Dictionary) -> void: s["id"] = "pig"], ["DATA_ERR_LINK", "species[0].feed_good", func(s: Dictionary) -> void: s["feed_good"] = "cattle"],
			["DATA_ERR_PAIR", "species[0].start_cow.age", func(s: Dictionary) -> void: s["start_cow"]["age"] = 7]]:
		var raw: Dictionary = {}
		for part: String in Loader.PARTS:
			raw[part] = Canon.parse(FileAccess.get_file_as_string("res://data/lehnszeit/%s.json" % part))["value"]
		wrong[2].call(raw["species"][0])
		ok(Schema.check(raw).any(func(e: Dictionary) -> bool: return e["key"] == wrong[0] and e["args"]["path"] == wrong[1]), "erwartet %s" % [wrong.slice(0, 2)])
