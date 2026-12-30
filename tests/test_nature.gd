extends "res://tests/case.gd"
## Die Eigenart: sechs zur Wahl oder keine, jede mit Vor- und Nachteil. Geprüft wird, was am Ende auf dem Hof ankommt.

const Talents := preload("res://core/talents.gd")
const Bailiff := preload("res://core/bailiff.gd")
const Family := preload("res://core/family.gd")
const CowsPage := preload("res://ui/pages/cows.gd")
const Replay := preload("res://control/replay.gd")
const Report := preload("res://io/report.gd")
const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const ALL: Array[String] = ["field_fool", "barn_soul", "chatterer", "mule", "soft_heart", "lucky"]
const FORMAT_15: String = "res://tests/faelle/fassung15_herbst.json"


func _config(natures: Array, control: String = "human") -> Dictionary:
	var farms: Array = []
	for i: int in natures.size():
		farms.append({"name": "Hof %d" % i, "control": control, "character": epoch()["character_list"][i % 4], "nature": natures[i]})
	return {"seed": 3, "farms": farms}


func _move(game: Game, type: String, args: Dictionary = {}) -> Dictionary:
	return {"farm": game.current_farm(), "type": type}.merged(args)


## Zwei gleiche Partien, in der ersten hat Hof 0 die Eigenart, in der zweiten keine.
func _twins(nature: String, season: int = 0, setup: Callable = Callable(), start: int = 3, data: Dictionary = epoch()) -> Array:
	var game: Game = new_game(start, 4, "human", data)
	to_season(game, season)
	for farm: Dictionary in game.state["farms"]:
		farm["money"] = 100000
		farm["stock"]["rye"] = 1000
	if setup.is_valid():
		setup.call(game.state["farms"][0])
	var twin: Game = copy_of(game)
	game.state["farms"][0]["nature"] = nature
	return [game, twin]


## Schließt beide Partien ab und liefert, was key in der Meldung an Hof 0 zählt.
func _closed(pair: Array, key: String) -> Array:
	return pair.map(func(game: Game) -> int:
		Closing.close_round(game.data, game.state)
		var hits: Array = game.state["report"].filter(func(e: Dictionary) -> bool: return e["key"] == key and int(e["to"]) == 0)
		return -1 if hits.is_empty() else int(hits[0]["args"]["n"]))


func _harvest(nature: String) -> Array:
	return _closed(_twins(nature, Closing.SUMMER, func(f: Dictionary) -> void:
		for field: Dictionary in f["fields"]:
			field.merge({"crop": "rye", "harvested": true, "soil": 80}, true)), "CLOSE_HARVEST")


func _milk(nature: String) -> Array:
	return _closed(_twins(nature, Closing.SPRING, func(f: Dictionary) -> void:
		while (f["cows"] as Array).size() < 12:
			f["cows"].append(f["cows"][0].duplicate(true).merged({"id": 9000 + (f["cows"] as Array).size()}, true))
		for cow: Dictionary in f["cows"]:
			cow.merge({"age": 16, "milk": 900, "health": 100, "quirks": [], "cared": true}, true)), "CLOSE_MILK")


## Gemeldet wird abgerundet, deshalb darf eine Kanne fehlen.
func _percent(got: Array, percent: int, what: String) -> void:
	ok(got[1] > 100 and absi(got[0] * 100 - got[1] * percent) <= 100, "%s: %d statt %d sollen %d %% sein" % [what, got[0], got[1], percent])


# --- Je Eigenart Vorteil und Nachteil -------------------------------------------------------------

func test_field_fool_harvests_more() -> void:
	_percent(_harvest("field_fool"), 104, "Ackernarr, Ernte")


func test_field_fool_milks_less() -> void:
	_percent(_milk("field_fool"), 88, "Ackernarr, Milch")


func test_barn_soul_milks_more() -> void:
	_percent(_milk("barn_soul"), 112, "Stallmensch, Milch")


func test_barn_soul_harvests_less() -> void:
	_percent(_harvest("barn_soul"), 97, "Stallmensch, Ernte")


func test_chatterer_buys_cheaper() -> void:
	var pair: Array = _twins("chatterer")
	var asks: Array = pair.map(func(g: Game) -> Array: return g.view(0)["offers"].map(func(o: Dictionary) -> int: return o["ask"]))
	ok(asks[0].size() > 2, "Angebote: %d" % asks[0].size())
	for i: int in asks[0].size():
		var o: Dictionary = pair[0].state["offers"][i]
		same(asks[0][i], maxi(12, int(o["ask"]) * (94 - Trade.goodwill(pair[1].data, pair[1].state, 0, o["trader"])) / 100), "6 % vom Preis des Händlers")
		ok(asks[0][i] < asks[1][i], "%d ist billiger als %d" % [asks[0][i], asks[1][i]])
	# Und so viel geht auch aus der Kasse.
	var farm: Dictionary = pair[0].state["farms"][0]
	accept(pair[0], _move(pair[0], "buy_cows", {"cows": [pair[0].state["offers"][0]["cow"]["id"]]}))
	same(100000 - int(farm["money"]), asks[0][0], "bezahlt")


func test_chatterer_has_a_day_less() -> void:
	var game: Game = Game.create(epoch(), _config(["chatterer", "", "", ""]))["game"]
	same(game.state["farms"].map(func(f: Dictionary) -> int: return f["days"]), [19, 20, 20, 20], "schon in der ersten Runde")
	end_turns(game, 4)
	same([game.state["round"], game.state["farms"][0]["days"]], [1, 19], "und in jeder weiteren")


func test_mule_talks_back_to_the_bailiff() -> void:
	var pair: Array = _twins("mule", Closing.AUTUMN)
	for id: String in ["ham", "bad_year", "hide_cow"]:
		var got: Array = pair.map(func(g: Game) -> Dictionary: return Bailiff.chance(g.data, g.state, g.state["farms"][0], id))
		same(int(got[0]["percent"]) - int(got[1]["percent"]), 8, "Ausrede " + id)
		ok(got[0]["parts"].has({"source": "skill", "id": "mule", "value": 8}), "steht dabei: %s" % [got[0]["parts"]])
	Texts.setup()
	same(Words.influence({"source": "skill", "id": "mule", "value": 8}), "Eigenart: Sturkopf", "so heißt sie dort")


func test_mule_courts_badly() -> void:
	var kid: Dictionary = {"id": 7000, "name": "Lütte", "female": true, "born": -40, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1}
	var pair: Array = _twins("mule", 0, func(f: Dictionary) -> void: f["kids"].append(kid))
	var got: Array = pair.map(func(g: Game) -> Array:
		var family: Dictionary = g.view(0)["me"]["family"]
		return [family["suitors"][0]["choices"][0]["percent"], family["children"][0]["apply"][0]["percent"]])
	same([int(got[0][0]) - int(got[1][0]), int(got[0][1]) - int(got[1][1])], [-8, -8], "Partnersuche und Lehre")


func test_soft_heart_heals_more() -> void:
	var health: Array = _twins("soft_heart", Closing.SPRING, func(f: Dictionary) -> void:
		for cow: Dictionary in f["cows"]:
			cow.merge({"age": 16, "health": 50, "quirks": [], "cared": true}, true)).map(func(g: Game) -> int:
		g.data["species"]["cow"]["ill_percent"] = 0
		Closing.close_round(g.data, g.state)
		return g.state["farms"][0]["cows"][0]["health"])
	same([health[0] - health[1], health[1] > 50], [2, true], "Versorgen heilt 2 mehr")


## Der Bedarf in der Anzeige ist genau das, was der Winter dann frisst, und zwar 10 % mehr als sonst.
func test_soft_heart_feeds_more() -> void:
	for start: int in range(1, 9):
		var pair: Array = _twins("soft_heart", Closing.WINTER, func(f: Dictionary) -> void:
			while (f["cows"] as Array).size() < 5 + start:
				f["cows"].append(f["cows"][0].duplicate(true).merged({"id": 9000 + (f["cows"] as Array).size()}, true))
			for cow: Dictionary in f["cows"]:
				cow.merge({"quirks": [], "revealed": true, "age": 16}, true), start)
		var fed: Array = []
		for game: Game in pair:
			var farm: Dictionary = game.state["farms"][0]
			var need: int = CowsPage.winter_hay(game.view(0))
			farm["stock"]["hay"] = need
			var hay: int = _closed([game], "CLOSE_FED")[0]
			ok(not game.state["report"].any(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_HUNGRY" and int(e["to"]) == 0), "keiner hungert, Startwert %d" % start)
			same(farm["stock"]["hay"], 0, "die Anzeige stimmt, Startwert %d: %d" % [start, need])
			fed.append(hay)
		# Aufs Bund gerundet, wie beim Heusparer.
		same(fed[0], fed[1] + (fed[1] * 10 - 50) / 100, "10 %% mehr als %d Bund, Startwert %d" % [fed[1], start])


func test_lucky_calves_more_in_spring() -> void:
	var data: Dictionary = epoch()
	data["species"]["cow"]["birth_percent"] = [92, 92, 92, 92]
	var missed: Dictionary = {}
	for season: int in [Closing.SPRING, Closing.SUMMER]:
		var none: Array = [0, 0]
		for start: int in range(1, 61):
			var pair: Array = _twins("lucky", season, func(f: Dictionary) -> void:
				for cow: Dictionary in f["cows"]:
					cow.merge({"age": 16, "health": 100, "calved": false, "cared": true}, true), start, data)
			for i: int in 2:
				Closing.close_round(data, pair[i].state)
				none[i] += pair[i].state["farms"][0]["cows"].filter(func(c: Dictionary) -> bool: return int(c["age"]) == 17 and not c["calved"]).size()
		missed[season] = none
	ok(missed[Closing.SPRING][0] == 0 and missed[Closing.SPRING][1] > 0, "92 und 8 sind 100: %s ohne Kalb" % [missed])
	same(missed[Closing.SUMMER][0], missed[Closing.SUMMER][1], "nur im Frühling")


func test_lucky_looks_badly() -> void:
	var pair: Array = _twins("lucky")
	var width: Array = pair.map(func(g: Game) -> int:
		accept(g, _move(g, "look", {"cow": g.state["offers"][0]["cow"]["id"]}))
		var seen: Array = g.state["offers"][0]["seen"][0]["milk"]
		return int(seen[1]) - int(seen[0]))
	var usual: int = epoch()["rules"]["look"]["milk"]
	same(width, [usual * 120 / 100, usual], "Spanne nach dem Ansehen")


# --- Umlernen, Alte Schule, Erben -----------------------------------------------------------------

## Umlernen nimmt nur den gelernten Tag weg. Den Tag des Schnackers gibt es nicht zurück, auch nicht in der nächsten Runde.
func test_relearn_gives_no_day_away() -> void:
	for nature: String in ["chatterer", ""]:
		var usual: int = 19 if nature != "" else 20
		var game: Game = Game.create(epoch(), _config([nature, "", "", ""]))["game"]
		var farm: Dictionary = game.state["farms"][0]
		refuse(game, _move(game, "relearn"), "nothing_learned")
		farm["money"] = 100000
		farm["xp"] = 1000
		farm["traits"] = [{"id": "crop_rotation", "level": 2}, {"id": "sparing_hand", "level": 2}, {"id": "dung_expert", "level": 2}]
		same(farm["days"], usual, "vorher")
		accept(game, _move(game, "learn", {"talent": "early_riser"}))
		same(farm["days"], usual + 1, "mit Frühaufsteher")
		var twin: Game = copy_of(game)
		accept(game, _move(game, "relearn"))
		same([farm["days"], farm["traits"], farm["nature"]], [usual, [], nature], "gleich danach")
		refuse(game, _move(game, "relearn"), "nothing_learned")
		end_turns(game, 4)
		same(farm["days"], usual, "nächste Runde")
		# Auch wer erst eine Runde später umlernt, bekommt nichts geschenkt.
		end_turns(twin, 4)
		while twin.current_farm() != 0:
			end_turns(twin, 1)
		farm = twin.state["farms"][0]
		farm["money"] = 100000
		same(farm["days"], usual + 1, "eine Runde später")
		accept(twin, _move(twin, "relearn"))
		same(farm["days"], usual, "eine Runde später umgelernt")


func test_old_school_leaves_it_alone() -> void:
	var data: Dictionary = epoch()
	for id: String in ALL:
		for e: Dictionary in data["traits"][id]["effects"]:
			var farm: Dictionary = {"traits": [], "hof": [{"id": "hb_school", "level": 1}], "nature": id}
			same(Talents.effect(data, farm, e["on"]), e["value"], "%s, %s" % [id, e["on"]])


func test_heirs_keep_it() -> void:
	var game: Game = _twins("mule")[0]
	var farm: Dictionary = game.state["farms"][0]
	farm["kids"].append({"id": 7000, "name": "Lütte", "female": true, "born": -40, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1})
	farm.merge({"traits": [{"id": "charmer", "level": 1}], "heir_due": true}, true)
	accept(game, _move(game, "choose_heir", {"child": 7000}))
	same([farm["head"]["name"], farm["traits"], farm["nature"]], ["Lütte", [], "mule"], "das eigene Kind")
	# Beides beim selben Erbfall: Die Eigenart bleibt ganz, die XP kommen nach dem Alter, hier 3 von 6 Jahren.
	game = _twins("mule")[0]
	farm = game.state["farms"][0]
	farm["kids"].append({"id": 7000, "name": "Lütte", "female": true, "born": int(game.state["round"]) - 12, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1})
	farm.merge({"xp": 200, "traits": [{"id": "charmer", "level": 1}], "heir_due": true}, true)
	accept(game, _move(game, "choose_heir", {"child": 7000}))
	same([farm["nature"], farm["xp"], farm["traits"]], ["mule", 100, []], "Eigenart und XP zusammen")
	# Ohne Kinder kommt ein Neffe oder eine Nichte, und die sind auch nicht anders.
	var data: Dictionary = epoch()
	for key: String in ["cough_percent", "cough_old_percent", "bed_percent", "death_percent"]:
		data["rules"]["family"][key] = 100
	game = _twins("soft_heart", 0, Callable(), 3, data)[0]
	farm = game.state["farms"][0]
	var old: String = farm["head"]["name"]
	for i: int in 3:
		farm["money"] = 100000
		farm["stock"]["rye"] = 1000
		end_turns(game, 4)
	same([farm["head"]["name"] != old, farm["nature"]], [true, "soft_heart"], "die Verwandtschaft")


# --- Konfig, Sicht, Spielstand --------------------------------------------------------------------

func test_config() -> void:
	var data: Dictionary = epoch()
	same(Talents.natures(data), ALL, "diese sechs")
	for id: String in ALL + [""]:
		var made: Dictionary = Game.create(data, _config(["", id, "", ""]))
		same(made["reason"], "", "geht: „%s“" % id)
		same(made["game"].state["farms"].map(func(f: Dictionary) -> String: return f["nature"]), ["", id, "", ""], "steht im Stand")
	for wrong: Variant in ["honest_soul", "cousin", "haggling", "hb_school", "MULE", " ", 1, null, ["mule"]]:
		same(Game.create(data, _config(["", wrong, "", ""]))["reason"], "config_farm", "geht nicht: %s" % [wrong])
	same(new_game().state["farms"].map(func(f: Dictionary) -> String: return f["nature"]), ["", "", "", ""], "ohne Wahl keine")


## Die Wahl selbst würfelt nichts: gleiche Kühe, gleicher Markt.
func test_choice_does_not_touch_the_dice() -> void:
	var states: Array = [["", "", "", ""], ["lucky", "mule", "barn_soul", "field_fool"]].map(func(n: Array) -> Dictionary:
		var state: Dictionary = Game.create(epoch(), _config(n))["game"].state
		for farm: Dictionary in state["farms"]:
			farm.erase("nature")
		return state)
	same(Canon.hash_of(states[1]), Canon.hash_of(states[0]), "sonst derselbe Anfang")


## Jeder sieht nur die eigene, mit den Zahlen aus den Daten.
func test_only_the_own_view_knows() -> void:
	var data: Dictionary = epoch()
	data["traits"]["mule"]["effects"][0]["value"] = 9
	var game: Game = Game.create(data, _config(["mule", "soft_heart", "", ""]))["game"]
	same(game.view(0)["me"]["nature"], {"id": "mule", "up": {"key": "TRAIT_MULE_UP", "args": {"n": 9}}, "down": {"key": "TRAIT_MULE_DOWN", "args": {"n": 8}}}, "die eigene")
	same(game.view(2)["me"]["nature"], {}, "keine")
	for i: int in 4:
		var text: String = Canon.to_text(game.view(i))
		for k: int in 2:
			same(text.contains(["mule", "soft_heart"][k]), i == k, "Hof %d in der Sicht von Hof %d" % [k, i])
		ok(game.view(i)["farms"].all(func(f: Dictionary) -> bool: return not f.has("nature")), "nichts Öffentliches")


func test_sentences() -> void:
	Texts.setup()
	var data: Dictionary = epoch()
	same(Words.nature(Talents.nature_view(data, "chatterer")), ["+ Vieh beim Händler 6 % billiger", "− 1 Arbeitstag weniger je Runde"], "Schnacker")
	data["traits"]["chatterer"]["effects"][1]["value"] = -2
	same(Words.nature(Talents.nature_view(data, "chatterer"))[1], "− 2 Arbeitstage weniger je Runde", "Mehrzahl")
	for id: String in ALL:
		var lines: Array = Words.nature(Talents.nature_view(data, id))
		for i: int in 2:
			ok(str(lines[i]).contains(str(absi(data["traits"][id]["effects"][i]["value"]))), "die Zahl steht da: %s" % lines[i])


func test_saves_and_replays() -> void:
	var data: Dictionary = epoch()
	var session: Session = Session.start(data, _config(ALL.slice(0, 4), "rule"))["session"]
	for i: int in 200:
		session.step()
	var got: Dictionary = Session.from_data(data, Canon.parse(Canon.to_text(session.to_data()))["value"])
	same(got["reason"], "", "lädt")
	same(got["session"].game.state["farms"].map(func(f: Dictionary) -> String: return f["nature"]), ALL.slice(0, 4), "behalten")
	same(Replay.run(data, Report.record_of(data, session))["reason"], "", "nachgespielt mit gleichem Prüfwert")
	for wrong: Variant in ["haggling", "nix", 3, null]:
		var state: Dictionary = session.game.state.duplicate(true)
		state["farms"][2]["nature"] = wrong
		same(Game.from_json(data, Canon.to_text(state))["reason"], "save_broken", "kaputt: %s" % [wrong])
	var state: Dictionary = session.game.state.duplicate(true)
	state["farms"][2].erase("nature")
	same(Game.from_json(data, Canon.to_text(state))["reason"], "save_broken", "fehlt")


## Ein Stand der Fassung 15 bekommt nur die leere Eigenart dazu, und die Partie läuft weiter.
func test_save_of_format_15() -> void:
	var file: Dictionary = Canon.parse(FileAccess.get_file_as_string(FORMAT_15))["value"]
	same([file["state"]["format"], file["state"]["data_hash"]], [15, Game.HASH_BEFORE_NATURE], "Fassung und Spieldaten")
	var got: Dictionary = Session.from_data(epoch(), file)
	same(got["reason"], "", "lädt")
	if not got["ok"]:
		return
	var session: Session = got["session"]
	var after: Dictionary = session.game.state.duplicate(true)
	same([after["format"], after["data_hash"]], [Game.FORMAT, Game.HASH_NOW], "angehoben")
	for farm: Dictionary in after["farms"]:
		same(farm["nature"], "", farm["name"])
		farm.erase("nature")
	after["format"] = 15
	after["data_hash"] = Game.HASH_BEFORE_NATURE
	same(Canon.hash_of(after), Canon.hash_of(file["state"]), "sonst unverändert")
	same(Game.from_json(epoch(), session.game.to_json())["reason"], "", "lässt sich wieder speichern und laden")
	session.run_to_end()
	ok(session.game.is_over() and session.rejections.is_empty(), "zu Ende gespielt")
	for broken: Callable in [func(s: Dictionary) -> void: s["farms"] = 5, func(s: Dictionary) -> void: s["farms"][0] = 5, func(s: Dictionary) -> void: s["data_hash"] = "0".repeat(64)]:
		var state: Dictionary = file["state"].duplicate(true)
		broken.call(state)
		same(Game.from_json(epoch(), Canon.to_text(state))["reason"], "save_format", "kaputter alter Stand")
