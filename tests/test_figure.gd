extends "res://tests/case.gd"
## Die eigene Figur: Gestalt, Hemd, Vorname und Aussehen aus der Konfig. Sie ändert nur, wie der Hof aussieht und heißt, nie das Spiel.

const Family := preload("res://core/family.gd")
const Looks := preload("res://core/looks.gd")
const Match := preload("res://ui/match.gd")
const Replay := preload("res://control/replay.gd")
const Report := preload("res://io/report.gd")
## Alte Stände: Datei und Fassung.
const OLD: Dictionary = {"nr4_herbst": 10, "nr4_winter": 10, "nr5_fruehling": 11, "nr6_herbst": 12, "nr6_vieh": 12, "nr7_herbst": 14, "fassung14_herbst": 14}


## Ein auffälliges Aussehen, das zur Gestalt passt.
func _dressed(figure: int) -> Dictionary:
	var out: Dictionary = {"figure": figure, "look": {}}
	for part: String in Looks.PARTS:
		out["look"][part] = Looks.choices(figure, part)[-1]
	return out


## chosen: je Hof, was zur Figur dazukommt.
func _config(start: int, chosen: Array) -> Dictionary:
	var farms: Array = []
	for i: int in chosen.size():
		farms.append({"name": "Hof %d" % i, "control": "human", "shirt": i}.merged(chosen[i]))
	return {"seed": start, "farms": farms}


func _game(start: int, chosen: Array) -> Game:
	return Game.create(epoch(), _config(start, chosen))["game"]


## Der Spielstand ohne das, was die Figur ändern darf. Auch die Freier heißen anders: Sie tragen nie den Namen des Kopfs.
## Und wenn der Kopf hustet, steht er mit Namen in der Meldung.
func _without_figure(game: Game) -> Dictionary:
	var out: Dictionary = game.state.duplicate(true)
	for farm: Dictionary in out["farms"]:
		farm.erase("figure")
		farm.erase("look")
		farm["head"].erase("chosen")
		farm["head"].erase("name")
		farm["head"].erase("female")
		for s: Dictionary in farm["suitors"]:
			s.erase("name")
	for e: Dictionary in out["report"] + out["sales"]:
		e["args"].erase("name")
	return out


func test_same_game_with_and_without() -> void:
	var other: int = 0
	for start: int in range(1, 41):
		var plain: Game = _game(start, [{}, {}, {}, {}])
		var chosen: Game = _game(start, [_dressed(start % 8), {"figure": (start + 1) % 8}, {"figure": 0, "person": "Momme"}, {"figure": 5, "person": "Okka"}])
		for g: Game in [plain, chosen]:
			end_turns(g, 0 if start > 5 else 16)
		same(chosen.state["rng"], plain.state["rng"], "Zufallsstand, Startwert %d" % start)
		same(chosen.state["market"], plain.state["market"], "Markt, Startwert %d" % start)
		for i: int in 4:
			same(chosen.state["farms"][i]["cows"], plain.state["farms"][i]["cows"], "Kühe von Hof %d, Startwert %d" % [i, start])
			other += int(chosen.state["farms"][i]["head"]["name"] != plain.state["farms"][i]["head"]["name"])
		same(Canon.hash_of(_without_figure(chosen)), Canon.hash_of(_without_figure(plain)), "alles andere, Startwert %d" % start)
	ok(other > 80, "der Kopf ist ein anderer: %d von 160" % other)


## Auch eine ganze Partie der Computerhöfe endet gleich, mit Heirat, Kindern und Erben.
func test_whole_game_is_the_same() -> void:
	var ends: Array = []
	for chosen: bool in [false, true]:
		var config: Dictionary = _config(7, [{}, {}, {}, {}])
		for i: int in 4:
			config["farms"][i].merge({"control": "rule", "character": epoch()["character_list"][i]}, true)
			if chosen:
				config["farms"][i].merge(_dressed(7 - i))
		var session: Session = Session.start(epoch(), config)["session"]
		session.run_to_end()
		ends.append([session.game.state["rng"], session.game.state["ranking"], session.log])
	same(ends[1], ends[0], "Zufallsstand, Wertung und jeder Zug")


## Ohne Wahl ist alles wie bisher: die Gestalt nach dem Hemd, das Geschlecht gewürfelt.
func test_without_choice() -> void:
	var women: int = 0
	for start: int in range(1, 41):
		var game: Game = _game(start, [{}, {}, {}, {}, {}, {}, {}, {}])
		same(game.state["farms"].map(func(f: Dictionary) -> int: return f["figure"]), [0, 1, 2, 3, 4, 0, 5, 1], "Gestalt nach dem Hemd")
		ok(game.state["farms"].all(func(f: Dictionary) -> bool: return f["look"] == Looks.USUAL[f["figure"]] and not f["head"]["chosen"]), "und so gezeichnet")
		women += game.state["farms"].filter(func(f: Dictionary) -> bool: return f["head"]["female"]).size()
	ok(women > 120 and women < 200, "beides kommt vor: %d Frauen von 320" % women)


func test_head_fits_the_figure() -> void:
	var data: Dictionary = epoch()
	for figure: int in 8:
		var female: bool = figure in [1, 3, 4, 5]
		var names: Array = data["names"]["people_f" if female else "people_m"]
		for start: int in range(1, 11):
			var game: Game = _game(start, [{"figure": figure}, {"figure": figure, "person": names[start]}, {"figure": figure, "person": ""}, {}])
			for i: int in 3:
				var farm: Dictionary = game.state["farms"][i]
				same([farm["figure"], farm["head"]["female"]], [figure, female], "Gestalt %d, Hof %d" % [figure, i])
				ok(names.has(farm["head"]["name"]), "Gestalt %d heißt %s" % [figure, farm["head"]["name"]])
			same(game.state["farms"][1]["head"]["name"], names[start], "der gewählte Name")
			same(game.view(3)["farms"][0]["figure"], figure, "alle sehen die Gestalt")


func test_refuses_what_does_not_fit() -> void:
	var data: Dictionary = epoch()
	for row: Array in [[{"figure": 8}, "unbekannte Gestalt"], [{"figure": -1}, "negativ"], [{"figure": "1"}, "Text"], [{"figure": 1.0}, "Kommazahl"], [{"figure": null}, "nichts"],
			[{"figure": 1, "person": "Momme"}, "Männername für eine Frau"], [{"figure": 0, "person": "Okka"}, "Frauenname für einen Mann"], [{"figure": 0, "person": "Kevin"}, "nicht in der Liste"],
			[{"person": "Okka"}, "Name ohne Gestalt"], [{"figure": 0, "person": 3}, "Name als Zahl"]]:
		same(Game.create(data, _config(1, [{}, row[0], {}, {}]))["reason"], "config_farm", row[1])
	same(Game.create(data, _config(1, [{}, {"figure": 1, "person": "Okka"}, {}, {}]))["reason"], "", "was passt, geht")


func test_replays_and_saves_with_figure() -> void:
	var data: Dictionary = epoch()
	var config: Dictionary = _config(5, [_dressed(4).merged({"person": "Silja"}), {"figure": 2, "person": "Onno"}, {}, {}])
	for f: Dictionary in config["farms"]:
		f.merge({"control": "rule", "character": "geizhals"}, true)
	var session: Session = Session.start(data, config)["session"]
	for i: int in 200:
		session.step()
	var got: Dictionary = Session.from_data(data, Canon.parse(Canon.to_text(session.to_data()))["value"])
	same([got["reason"], got["session"].origin], ["", config], "der Stand behält die Figur und lässt sich von vorn nachspielen")
	same(Replay.run(data, Report.record_of(data, session))["reason"], "", "nachgespielt mit gleichem Prüfwert")


# --- Alte Stände ----------------------------------------------------------------------------------

func _saved(name: String) -> Dictionary:
	var out: Dictionary = Canon.parse(FileAccess.get_file_as_string("res://tests/faelle/%s.json" % name))["value"]
	for key: String in ["match", "session", "state"]:
		out = out.get(key, out)
	return out


func test_old_saves_keep_their_looks() -> void:
	var shirts: Dictionary = {}
	for name: String in OLD:
		var old: Dictionary = _saved(name)
		same(old["format"], OLD[name], name + ": Fassung")
		var got: Dictionary = Game.from_json(epoch(), Canon.to_text(old))
		same(got["reason"], "", name + " lädt")
		if not got["ok"]:
			continue
		var state: Dictionary = got["game"].state
		same([state["format"], state["data_hash"]], [Game.FORMAT, Game.HASH_NOW], name + ": angehoben")
		for i: int in old["farms"].size():
			var farm: Dictionary = state["farms"][i]
			shirts[int(farm["shirt"])] = true
			same([farm["figure"], farm["shirt"]], [[0, 1, 2, 3, 4, 0, 5, 1][old["farms"][i]["shirt"]], old["farms"][i]["shirt"]], "%s: Hof %d sieht aus wie vorher" % [name, i])
			same(farm["look"], Looks.USUAL[farm["figure"]], "%s: Hut und Haar von Hof %d" % [name, i])
			same(farm["head"], old["farms"][i]["head"].merged({"chosen": false}), "%s: Kopf von Hof %d" % [name, i])
		same(Game.from_json(epoch(), got["game"].to_json())["reason"], "", name + " lässt sich wieder speichern und laden")
	same(shirts.size(), 8, "jedes Hemd kommt vor")


## Seit Fassung 14 kamen nur Gestalt, Aussehen und die leere Eigenart dazu, und die Partie läuft weiter.
func test_save_of_format_14() -> void:
	var file: Dictionary = Canon.parse(FileAccess.get_file_as_string("res://tests/faelle/fassung14_herbst.json"))["value"]
	same(file["state"]["data_hash"], Game.HASH_BEFORE_FIGURE, "Spieldaten der Fassung 14")
	var got: Dictionary = Session.from_data(epoch(), file)
	same(got["reason"], "", "lädt")
	if not got["ok"]:
		return
	var session: Session = got["session"]
	var after: Dictionary = session.game.state.duplicate(true)
	for farm: Dictionary in after["farms"]:
		farm.erase("figure")
		farm.erase("look")
		farm["head"].erase("chosen")
		farm.erase("nature")
	after["format"] = 14
	after["data_hash"] = Game.HASH_BEFORE_FIGURE
	same(Canon.hash_of(after), Canon.hash_of(file["state"]), "sonst unverändert")
	session.run_to_end()
	ok(session.game.is_over() and session.rejections.is_empty(), "zu Ende gespielt")
	for broken: Callable in [func(s: Dictionary) -> void: s["farms"][1]["shirt"] = "rot", func(s: Dictionary) -> void: s["farms"][1].erase("shirt"), func(s: Dictionary) -> void: s["farms"][1]["head"] = 5, func(s: Dictionary) -> void: s["farms"] = 5, func(s: Dictionary) -> void: s["farms"][0] = 5]:
		var state: Dictionary = file["state"].duplicate(true)
		broken.call(state)
		same(Game.from_json(epoch(), Canon.to_text(state))["ok"], false, "kaputter alter Stand")


func test_refuses_saves_with_a_wrong_figure() -> void:
	var game: Game = _game(1, [{}, {}, {}, {}])
	for value: Variant in [8, -1, "1", 1.5, null]:
		var state: Dictionary = game.state.duplicate(true)
		state["farms"][2]["figure"] = value
		same(Game.from_json(game.data, Canon.to_text(state))["reason"], "save_broken", "Gestalt %s" % [value])


# --- Heirat: Wer wen nimmt, geht keinen etwas an --------------------------------------------------

func test_anyone_may_marry_anyone() -> void:
	for figure: int in [1, 0]:
		var seen: Dictionary = {}
		var wed: Dictionary = {}
		for start: int in range(1, 121):
			var game: Game = _game(start, [{"figure": figure}, {"figure": figure}, {"figure": figure}, {"figure": figure}])
			var who: int = game.current_farm()
			var farm: Dictionary = game.state["farms"][who]
			for s: Dictionary in farm["suitors"]:
				seen[s["female"]] = int(seen.get(s["female"], 0)) + 1
			# Derselbe Antrag, nur dass der Freier das andere Geschlecht hat: gleiche Chance, gleiche Antwort.
			var suitor: Dictionary = farm["suitors"][0]
			var twin: Game = copy_of(game)
			twin.state["farms"][who]["suitors"][0]["female"] = not suitor["female"]
			var move: Dictionary = {"farm": who, "type": "propose", "suitor": suitor["id"], "present": false, "dance": false, "brag": false}
			var chances: Array = [game, twin].map(func(g: Game) -> Dictionary: return Family.courting_chance(g.data, g.state["farms"][who], g.state["farms"][who]["suitors"][0], false, false, false))
			same(chances[1], chances[0], "gleiche Chance, Startwert %d" % start)
			var said: Array = [accept(game, move), accept(twin, move)]
			same(said[1], said[0], "gleiche Antwort, Startwert %d" % start)
			for g: Game in [game, twin]:
				var partner: Dictionary = g.state["farms"][who]["partner"]
				if not partner.is_empty():
					wed[partner["female"]] = int(wed.get(partner["female"], 0)) + 1
		var name: String = "Frau" if figure == 1 else "Mann"
		ok(int(seen.get(true, 0)) > 100 and int(seen.get(false, 0)) > 100, "%s: Freier beider Geschlechter: %s" % [name, seen])
		ok(int(wed.get(true, 0)) > 5 and int(wed.get(false, 0)) > 5, "%s: beide sagen Ja: %s" % [name, wed])
