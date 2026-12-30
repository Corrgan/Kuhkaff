extends "res://tests/case.gd"
## Der Baum des Hofs: eigene Punkte aus denselben XP, zwölf Talente, bleibt beim Erben. Dazu alte Stände aus Nr. 6.

const Talents := preload("res://core/talents.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Office := preload("res://core/office.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Match := preload("res://ui/match.gd")
## Mit dem Stand von Nr. 6 gespielt: Herbst, ein Teil der Höfe hat schon ein Meisterstück.
const NR6: String = "res://tests/faelle/nr6_herbst.json"


func _me(game: Game) -> Dictionary:
	return game.state["farms"][game.current_farm()]


func _learn(game: Game, id: String) -> Dictionary:
	return {"farm": game.current_farm(), "type": "learn_hof", "talent": id}


## Der Hof hat das Talent so oft gelernt, wie es geht oder wie level sagt.
func _give(data: Dictionary, farm: Dictionary, id: String, level: int = 0) -> void:
	farm["hof"].append({"id": id, "level": level if level > 0 else Talents.hof_max(data, id)})
	if id == "hb_fourth":
		farm["side_places"].append("")


func _entry(game: Game, id: String) -> Dictionary:
	return game.view(game.current_farm())["me"]["hof"]["talents"].filter(func(t: Dictionary) -> bool: return t["id"] == id)[0]


func test_curve() -> void:
	var data: Dictionary = epoch()
	for row: Array in [[1, 40], [2, 84], [4, 184], [8, 432], [12, 744], [16, 1120], [20, 1560]]:
		same(Talents.hof_xp_for(data, row[0]), row[1], "Hofpunkt %d" % row[0])
	for row: Array in [[0, 0], [39, 0], [40, 1], [83, 1], [84, 2], [432, 8], [1559, 19], [1560, 20], [99999, 20]]:
		same(Talents.hof_points(data, {"hof_xp": row[0]}), row[1], "Punkte bei %d XP" % row[0])


func test_every_xp_counts_twice() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _me(game)
	farm["xp"] = 7
	farm["hof_xp"] = 500
	var data: Dictionary = game.data
	Talents.sold(data, farm, "rye", 240)
	Talents.cow_sold(data, farm, {"cost": 100}, 220)
	Talents.contract_done(data, farm)
	Talents.bailiff_fooled(data, farm)
	Talents.minigame(data, farm, 100)
	same([farm["xp"], farm["hof_xp"]], [7 + 55, 500 + 55], "Ware 10, Kuh 10, Auftrag 10, Vogt 10, Minispiel 15")


func test_learning_and_reasons() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _me(game)
	refuse(game, _learn(game, "crop_rotation"), "no_such_talent")
	refuse(game, _learn(game, "hb_walls"), "no_points")
	refuse(game, _learn(game, "hb_house"), "row_locked")
	farm["hof_xp"] = 84
	same(accept(game, _learn(game, "hb_walls")), [{"key": "HOF_LEARNED", "args": {"name": "TRAIT_HB_WALLS", "n": 1}}], "Meldung")
	accept(game, _learn(game, "hb_walls"))
	refuse(game, _learn(game, "hb_walls"), "talent_full")
	refuse(game, _learn(game, "hb_regular"), "no_points")
	refuse(game, {"farm": game.current_farm(), "type": "learn", "talent": "hb_walls"}, "no_such_talent")
	farm["hof_xp"] = 1560
	refuse(game, _learn(game, "hb_house"), "row_locked")
	accept(game, _learn(game, "hb_regular"))
	accept(game, _learn(game, "hb_house"))
	refuse(game, _learn(game, "hb_school"), "row_locked")
	accept(game, _learn(game, "hb_house"))
	accept(game, _learn(game, "hb_kin"))
	accept(game, _learn(game, "hb_school"))
	refuse(game, _learn(game, "hb_school"), "talent_full")
	same([farm["xp"], farm["traits"]], [0, []], "der Baum des Bauern bleibt unberührt")
	for t: Dictionary in game.data["hof"].values():
		while Talents.check_learn_hof(game.data, farm, t["id"]) == "":
			accept(game, _learn(game, t["id"]))
	same(Talents.hof_spent(farm), 20, "zwanzig Punkte füllen den Baum")
	ok(Game.from_json(game.data, game.to_json())["ok"], "auch voll lässt er sich speichern und laden")


func test_view_and_legal_moves() -> void:
	var game: Game = new_game()
	var who: int = game.current_farm()
	var farm: Dictionary = _me(game)
	farm["hof_xp"] = 90
	accept(game, _learn(game, "hb_servants"))
	var hof: Dictionary = game.view(who)["me"]["hof"]
	same([hof["xp"], hof["points"], hof["xp_next"], hof["talents"].size()], [90, 1, 132, 12], "XP, freie Punkte, Schwelle zum nächsten")
	same(_entry(game, "hb_servants"), {"id": "hb_servants", "row": 1, "col": 2, "level": 1, "max": 2, "reason": "", "hint": {"key": "TRAIT_HB_SERVANTS_HINT", "args": {"n": 8, "money": 8}}}, "Eintrag")
	same([_entry(game, "hb_orders")["max"], _entry(game, "hb_orders")["reason"]], [1, "row_locked"], "Reihe 3 je ein Punkt")
	same(game.view(who)["me"]["mastered"], false, "noch kein Meisterstück")
	var legal: Array = game.legal_moves(who).filter(func(m: Dictionary) -> bool: return m["type"] == "learn_hof").map(func(m: Dictionary) -> String: return m["talent"])
	same(legal, ["hb_walls", "hb_regular", "hb_servants", "hb_standing"], "die erste Reihe steht zur Wahl")
	farm["hof_xp"] = 5000
	same(game.view(who)["me"]["hof"]["xp_next"], 0, "alle Punkte verdient")


func test_masterpiece_is_remembered() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _me(game)
	farm["xp"] = Talents.xp_for(game.data, 13)
	for t: Dictionary in game.data["talents"].values():
		if t["tree"] == "cow" and int(t["row"]) < Talents.MASTER_ROW:
			farm["traits"].append({"id": t["id"], "level": 2})
	accept(game, {"farm": game.current_farm(), "type": "learn", "talent": "breeding_bull"})
	same(farm["mastered"], true, "gemerkt")
	farm["money"] = 5000
	farm["hof_xp"] = 100
	accept(game, _learn(game, "hb_walls"))
	accept(game, {"farm": game.current_farm(), "type": "relearn"})
	same([farm["traits"], farm["hof"], farm["hof_xp"], farm["mastered"]], [[], [{"id": "hb_walls", "level": 1}], 100, true], "Umlernen lässt den Hof in Ruhe")


# --- Was die Talente bewirken ---------------------------------------------------------------------

func test_first_row() -> void:
	var game: Game = new_game()
	var data: Dictionary = game.data
	var farm: Dictionary = _me(game)
	var who: int = game.current_farm()
	var wage: int = game.view(who)["me"]["hand_wage"]
	var tool: int = game.view(who)["smith"]["tools"][0]["price"]
	var build: int = game.view(who)["carpenter"]["buildings"][0]["build"]["price"]
	for id: String in ["hb_walls", "hb_regular", "hb_servants", "hb_standing"]:
		_give(data, farm, id)
	same(game.view(who)["me"]["hand_wage"], wage * 84 / 100, "Gesinde 16 % billiger")
	same([game.view(who)["smith"]["tools"][0]["price"], game.view(who)["carpenter"]["buildings"][0]["build"]["price"]], [tool * 90 / 100, build * 90 / 100], "Schmied und Zimmerei 10 % billiger")
	farm["lead"] = "smith"
	same(game.view(who)["smith"]["tools"][0]["price"], tool * 65 / 100, "mit Schmiedelehre 35 %")
	# Gleicher Wurf, vier Runden mehr.
	var twin: Game = copy_of(game)
	twin.state["farms"][who]["hof"] = []
	for g: Game in [game, twin]:
		g.state["farms"][who]["buildings"]["barn"]["condition"] = 1
		g.state["farms"][who]["money"] = 5000
		accept(g, {"farm": who, "type": "repair", "buildings": ["barn"]})
	same(int(game.state["farms"][who]["buildings"]["barn"]["wear"]) - int(twin.state["farms"][who]["buildings"]["barn"]["wear"]), 4, "hält vier Runden länger")
	for g: Game in [game, twin]:
		g.state["round"] = 3
		g.state["farms"][who]["favor"] = 40
		Closing.start_round(g.data, g.state)
		same(g.state["farms"][who]["favor"], 40, "im Winter nichts")
		g.state["round"] = 4
		Closing.start_round(g.data, g.state)
	same([game.state["farms"][who]["favor"], twin.state["farms"][who]["favor"]], [44, 40], "im Frühling 4 Gunst")
	farm["favor"] = 99
	Closing.start_round(game.data, game.state)
	same(farm["favor"], 100, "nie über 100")


func test_second_row() -> void:
	var game: Game = new_game()
	to_season(game, Closing.SUMMER)
	var data: Dictionary = game.data
	var farm: Dictionary = _me(game)
	var who: int = game.current_farm()
	var fee: int = game.view(who)["me"]["corvee_fee"]
	farm["favor"] = 50
	var land: int = game.view(who)["land"]["field"]["price"]
	for id: String in ["hb_house", "hb_oldlaw", "hb_neighbor", "hb_kin"]:
		_give(data, farm, id)
	same(game.view(who)["me"]["corvee_fee"], fee * 70 / 100, "Ablöse 30 % billiger")
	farm["money"] = 1000
	accept(game, {"farm": who, "type": "corvee", "mode": "pay"})
	same(farm["money"], 1000 - fee * 70 / 100, "und genau das kostet sie")
	same([game.view(who)["land"]["field"]["price"], game.view(who)["land"]["field"]["full_price"]], [land * 90 / 100, land], "Land 10 % billiger")
	farm["favor"] = 100
	same(Land.price(data, game.state, farm, "field"), 270 * 90 / 100, "nach dem Nachlass für Gunst")
	farm["sidelines"] = {"beehives": 0, "orchard": int(game.state["round"])}
	same(Sidelines.yield_of(data, farm, "beehives", Closing.SUMMER, "summer_sun"), 120 * 120 / 100, "Nebenbei 20 % mehr, auch auf den Zuschlag")
	var bees: Dictionary = game.view(who)["me"]["sidelines"]["offers"].filter(func(o: Dictionary) -> bool: return o["id"] == "beehives")[0]
	same([bees["weather_low"], bees["weather_high"], bees["bonus"]], [24 * 120 / 100, 96 * 120 / 100, 24 * 120 / 100], "so steht es auch da")


func test_family_gives_more_in_need() -> void:
	for level: int in [0, 1, 2]:
		var game: Game = new_game()
		var farm: Dictionary = game.state["farms"][0]
		if level > 0:
			_give(game.data, farm, "hb_kin", level)
		farm["stock"] = {"rye": 0, "oats": 0, "hay": 0, "milk": 0}
		farm["money"] = -5000
		Closing._insolvency(game.data, game.state, 0, farm)
		same([farm["bust"], farm["money"]], [1, 480 + 120 * level], "Stufe %d" % level)


## Die Alte Schule rechnet über die Summe und nur auf die Prozente des Bauern-Baums.
func test_old_school() -> void:
	var data: Dictionary = epoch()
	var farm: Dictionary = {"traits": [], "hof": [{"id": "hb_school", "level": 1}]}
	for id: String in ["full_sheaves", "full_pails", "hay_saver", "haggling", "calf_luck", "stone_face", "early_riser", "cow_eye"]:
		farm["traits"].append({"id": id, "level": 2})
	var plain: Dictionary = {"traits": farm["traits"], "hof": []}
	var want: Dictionary = {"harvest_percent": [6, 7], "milk_percent": [8, 10], "hay_percent": [-20, -25], "goodwill": [4, 5], "calf_percent": [10, 12], "bailiff": [10, 10], "days": [2, 2], "look_percent": [40, 40]}
	for on: String in want:
		same([Talents.effect(data, plain, on), Talents.effect(data, farm, on)], want[on], on)


func test_fourth_place() -> void:
	var game: Game = new_game()
	var farm: Dictionary = _me(game)
	var who: int = game.current_farm()
	farm["money"] = 5000
	farm["hof_xp"] = 1000
	farm["hof"] = [{"id": "hb_walls", "level": 2}, {"id": "hb_regular", "level": 2}, {"id": "hb_house", "level": 2}]
	var buy: Callable = func(id: String) -> Dictionary: return {"farm": who, "type": "buy_sideline", "sideline": id}
	for id: String in ["garden", "geese", "orchard"]:
		accept(game, buy.call(id))
	refuse(game, buy.call("henhouse"), "no_free_slot")
	accept(game, _learn(game, "hb_fourth"))
	same([game.view(who)["me"]["sidelines"]["slots"], game.view(who)["me"]["sidelines"]["free"]], [4, 1], "ein Platz mehr")
	accept(game, buy.call("henhouse"))
	refuse(game, buy.call("beehives"), "no_free_slot")
	same(farm["side_places"], ["garden", "geese", "orchard", "henhouse"], "auf Platz vier")
	var loaded: Dictionary = Game.from_json(game.data, game.to_json())
	ok(loaded["ok"], "lädt: " + loaded["reason"])
	# Vier Plätze ohne das Talent und das Talent ohne vierten Platz passen nicht zusammen.
	for broken: Callable in [func(f: Dictionary) -> void: f["hof"].pop_back(), func(f: Dictionary) -> void: f["side_places"].pop_back(),
			func(f: Dictionary) -> void: f["hof"].append({"id": "hb_fourth", "level": 1}), func(f: Dictionary) -> void: f["hof"][-1]["level"] = 2,
			func(f: Dictionary) -> void: f["hof"][0]["level"] = 0, func(f: Dictionary) -> void: f["hof"][0]["id"] = "crop_rotation", func(f: Dictionary) -> void: f["hof"][0] = 5,
			func(f: Dictionary) -> void: f["hof_xp"] = -1, func(f: Dictionary) -> void: f["mastered"] = 1, func(f: Dictionary) -> void: f.erase("hof")]:
		var state: Dictionary = game.state.duplicate(true)
		broken.call(state["farms"][who])
		same(Game.from_json(game.data, Canon.to_text(state))["reason"], "save_broken", "kaputt: %s" % [state["farms"][who].get("hof")])


func test_two_pieces_of_land_a_year() -> void:
	for far: bool in [false, true]:
		var game: Game = new_game()
		to_season(game, Closing.WINTER)
		var farm: Dictionary = _me(game)
		farm["money"] = 5000
		if far:
			_give(game.data, farm, "hb_land")
		var buy: Dictionary = {"farm": game.current_farm(), "type": "buy_land", "kind": "field"}
		accept(game, buy)
		if far:
			accept(game, buy)
		refuse(game, buy, "land_limit")
		same(farm["fields"].size(), 8 if far else 7, "Äcker")


func test_three_orders_at_once() -> void:
	for big: bool in [false, true]:
		var game: Game = new_game()
		var who: int = game.current_farm()
		if big:
			_give(game.data, _me(game), "hb_orders")
		var ids: Array = []
		for i: int in 4:
			ids.append(9000 + i)
			game.state["contracts"].append({"id": 9000 + i, "owner": -1, "taker": -1, "good": "rye", "qty": 12, "delivered": 0, "price": 200, "due": 1, "color": "", "max_years": 0, "counts": true})
		var most: int = 3 if big else 2
		for i: int in most:
			accept(game, {"farm": who, "type": "take_contract", "contract": ids[i]})
		refuse(game, {"farm": who, "type": "take_contract", "contract": ids[most]}, "contracts_full")
		same(game.view(who)["office"]["held_max"], most, "Sicht")


# --- Computerhöfe ---------------------------------------------------------------------------------

## Erst der Geschmack des Charakters, dann die Reihenfolge der Daten, immer nur, was gerade geht.
func test_computer_farms_choose_by_taste() -> void:
	var want: Dictionary = {"geizhals": ["hb_servants", "hb_servants", "hb_walls", "hb_oldlaw", "hb_oldlaw", "hb_walls"], "zocker": ["hb_walls", "hb_walls", "hb_regular", "hb_regular", "hb_servants", "hb_servants", "hb_land", "hb_orders"],
		"kuhnaerrin": ["hb_walls", "hb_walls", "hb_regular", "hb_regular", "hb_servants", "hb_servants", "hb_school"], "aberglaeubischer": ["hb_standing", "hb_standing", "hb_walls", "hb_kin", "hb_kin", "hb_walls"]}
	for id: String in want:
		var game: Game = new_game()
		var farm: Dictionary = _me(game)
		farm["hof_xp"] = 1560
		var ai: RefCounted = RuleAi.new(game.data, game.data["characters"][id])
		var got: Array = []
		for i: int in want[id].size():
			var move: Dictionary = ai._plans_talents(game.view(game.current_farm()))[0]["moves"][0]
			got.append(move["talent"])
			accept(game, move)
		same(got, want[id], id)


func test_computer_farms_play_with_the_tree() -> void:
	var learned: int = 0
	for start: int in [21, 22]:
		var session: Session = Session.for_game(new_game(start, 4, "rule"))
		# Mit vollem Baum müssen auch die Möglichkeiten sauber durchlaufen.
		for farm: Dictionary in session.game.state["farms"]:
			farm["hof_xp"] = 1560 if start == 22 else 0
		session.run_to_end()
		same(session.rejections, [], "keine abgelehnten KI-Züge")
		learned += session.log.filter(func(m: Dictionary) -> bool: return m["type"] == "learn_hof").size()
		for farm: Dictionary in session.game.state["farms"]:
			ok(int(farm["hof_xp"]) >= int(farm["xp"]), "der Hof verliert nichts")
			if farm["alive"]:
				ok(start != 22 or (farm["side_places"] as Array).size() == 4, "voller Baum, vier Plätze")
				ok(not farm["hof"].is_empty(), "Hof ohne Hof-Talent: %s mit %d XP" % [farm["character"], farm["hof_xp"]])
	ok(learned > 40, "gelernt: %d" % learned)


## Weitblick und Auftragsbuch nützen auch einem Computerhof.
func test_computer_farm_buys_twice() -> void:
	for far: bool in [false, true]:
		var game: Game = new_game()
		to_season(game, Closing.WINTER)
		var who: int = game.current_farm()
		var farm: Dictionary = _me(game)
		farm["money"] = 20000
		farm["stock"].merge({"rye": 200, "oats": 200, "hay": 2000}, true)
		if far:
			_give(game.data, farm, "hb_land")
		var who_plays: Dictionary = game.data["characters"]["geizhals"].duplicate(true)
		who_plays["whim"] = 0
		who_plays["land"] = "field"
		var ai: RefCounted = RuleAi.new(game.data, who_plays)
		var bought: int = 0
		for i: int in 200:
			var moves: Array = ai.next_moves(game.view(who))
			if moves.is_empty() or moves[0]["type"] == "end_turn":
				break
			for m: Dictionary in moves:
				accept(game, m)
				bought += 1 if m["type"] == "buy_land" else 0
		same(bought, 2 if far else 1, "Weitblick %s" % far)


# --- Stände aus Nr. 6 -----------------------------------------------------------------------------

func test_save_from_number_six() -> void:
	var file: Dictionary = Canon.parse(FileAccess.get_file_as_string(NR6))["value"]
	var was: Dictionary = file["match"]["session"]["state"]
	same([was["format"], was["data_hash"]], [12, Game.HASH_BEFORE_HOF], "Fassung und Daten von Nr. 6")
	same(Match.from_data(epoch(), file["match"])["reason"], "", "als ganze Datei")
	var got: Dictionary = Session.from_data(epoch(), file["match"]["session"])
	ok(got["ok"], "lädt: %s" % got["reason"])
	if not got["ok"]:
		return
	var game: Game = got["session"].game
	var masters: Array = []
	for i: int in was["farms"].size():
		var farm: Dictionary = game.state["farms"][i]
		var old: Dictionary = was["farms"][i]
		same([farm["hof_xp"], farm["hof"], farm["side_places"], farm["traits"], farm["money"]], [old["xp"], [], old["side_places"], old["traits"], old["money"]], "Hof %d" % i)
		same(farm["mastered"], old["traits"].any(func(t: Dictionary) -> bool: return int(game.data["talents"][t["id"]]["row"]) == 4), "Meisterstück")
		masters.append(farm["mastered"])
	ok(masters.has(true) and masters.has(false), "beides kommt vor")
	ok(Game.from_json(epoch(), game.to_json())["ok"], "lässt sich wieder speichern und laden")
	var session: Session = got["session"]
	for farm: Dictionary in game.state["farms"]:
		farm["control"] = "rule"
	session = Session.for_game(game)
	session.run_to_end()
	ok(game.is_over() and session.rejections.is_empty(), "spielt sich zu Ende")


func test_broken_save_from_number_six() -> void:
	var text: String = Canon.to_text(Canon.parse(FileAccess.get_file_as_string(NR6))["value"]["match"]["session"]["state"])
	for change: Callable in [func(s: Dictionary) -> void: s["data_hash"] = "0".repeat(64), func(s: Dictionary) -> void: s["farms"][0]["traits"] = 5,
			func(s: Dictionary) -> void: s["farms"][0]["traits"] = [5], func(s: Dictionary) -> void: s["farms"][0].erase("xp"), func(s: Dictionary) -> void: s["farms"] = 5]:
		var state: Dictionary = Canon.parse(text)["value"]
		change.call(state)
		same(Game.from_json(epoch(), Canon.to_text(state))["reason"], "save_format", "kaputt")
	var changed: Dictionary = epoch()
	changed["rules"]["hof"]["first"] = 41
	same(Game.from_json(changed, text)["reason"], "save_format", "veränderte Spieldaten")
