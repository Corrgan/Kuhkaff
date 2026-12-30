extends "res://tests/case.gd"

const Texts := preload("res://io/texts.gd")
const FOLDER: String = "res://data/lehnszeit"


func _raw() -> Dictionary:
	var raw: Dictionary = {}
	for part: String in Loader.PARTS:
		raw[part] = Canon.parse(FileAccess.get_file_as_string(FOLDER.path_join(part + ".json")))["value"]
	return raw


func _expect(raw: Dictionary, key: String, path: String) -> void:
	var errors: Array = Schema.check(raw)
	ok(errors.any(func(e: Dictionary) -> bool: return e["key"] == key and e["args"]["path"] == path), "erwartet %s bei %s, bekommen %s" % [key, path, errors.slice(0, 3)])


func test_shipped_data_is_fine() -> void:
	var loaded: Dictionary = Loader.load_epoch(FOLDER)
	same(loaded["errors"], [], "Fehler in den mitgelieferten Daten")


func test_broken_values_are_named() -> void:
	var raw: Dictionary = _raw()
	raw["goods"][2]["base"] = "teuer"
	_expect(raw, "DATA_ERR_INT", "goods[2].base")
	raw = _raw()
	raw["goods"][0]["base"] = -4
	_expect(raw, "DATA_ERR_INT", "goods[0].base")
	raw = _raw()
	raw["rules"]["lord"].erase("rent_per_plot")
	_expect(raw, "DATA_ERR_MISSING", "rules.lord.rent_per_plot")
	raw = _raw()
	raw["traders"][1]["geduld"] = 3
	_expect(raw, "DATA_ERR_UNKNOWN", "traders[1].geduld")
	raw = _raw()
	raw["quirks"][1]["id"] = raw["quirks"][0]["id"]
	_expect(raw, "DATA_ERR_DOUBLE", "quirks[1]")
	raw = _raw()
	raw["traders"][0]["ask"] = [150, 90]
	_expect(raw, "DATA_ERR_PAIR", "traders[0].ask")
	raw = _raw()
	raw["rules"]["land"]["field"]["max"] = int(raw["rules"]["start"]["fields"]) - 1
	_expect(raw, "DATA_ERR_PAIR", "rules.land.field.max")
	raw = _raw()
	raw["quirks"][0]["hint"] = "schwanz"
	_expect(raw, "DATA_ERR_LINK", "quirks[0].hint")
	raw = _raw()
	raw["goods"].remove_at(3)
	_expect(raw, "DATA_ERR_NEEDED", "goods")
	raw = _raw()
	raw["tools"][1]["work"] = "melken"
	_expect(raw, "DATA_ERR_LINK", "tools[1].work")
	raw = _raw()
	raw["buildings"][0]["levels"][0]["effects"][0]["on"] = "laune"
	_expect(raw, "DATA_ERR_LINK", "buildings[0].levels")
	raw = _raw()
	raw["buildings"][3]["levels"][0]["days"] = "drei"
	_expect(raw, "DATA_ERR_INT", "buildings[3].levels[0].days")
	raw = _raw()
	raw["contracts"][3]["due"] = [0, 1]
	_expect(raw, "DATA_ERR_DUE", "contracts[3].due")
	raw = _raw()
	raw["characters"][0]["wish"]["pferd"] = 5
	_expect(raw, "DATA_ERR_LINK", "characters[0].wish")
	raw = _raw()
	raw["hof"][1]["effects"][0]["on"] = "milk_percent"
	_expect(raw, "DATA_ERR_LINK", "hof[1].effects")
	raw = _raw()
	raw["hof"][1]["col"] = 0
	_expect(raw, "DATA_ERR_LINK", "hof[1]")
	raw = _raw()
	raw["hof"][1]["id"] = "cow_eye"
	_expect(raw, "DATA_ERR_DOUBLE", "hof[1]")
	raw = _raw()
	raw["rules"]["hof"]["rows"] = [0, 3]
	_expect(raw, "DATA_ERR_COUNT", "rules.hof.rows")
	raw = _raw()
	raw["characters"][0]["hof_talents"] = ["hb_quatsch"]
	_expect(raw, "DATA_ERR_LINK", "characters[0].hof_talents")
	raw = _raw()
	raw["breeds"] = {}
	_expect(raw, "DATA_ERR_LIST", "breeds")


func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	FileAccess.open(path, FileAccess.WRITE).store_string(text)


func test_broken_file_gives_clear_message() -> void:
	Texts.setup()
	var mod: String = "res://out/test_mods/kaputt"
	_write(mod.path_join("goods.json"), "[\n  {\"id\": \"rye\",\n  oops\n]")
	var loaded: Dictionary = Loader.load_epoch(FOLDER, [mod])
	ok(not loaded["ok"], "kaputte Datei angenommen")
	var text: String = Texts.say(loaded["errors"][0]["key"], loaded["errors"][0]["args"])
	ok(text.contains("goods.json") and text.contains("Zeile"), "Meldung unklar: " + text)
	_write(mod.path_join("goods.json"), "[{\"id\": \"rye\", \"base\": 1.5}]")
	text = Texts.say(Loader.load_epoch(FOLDER, [mod])["errors"][0]["key"], Loader.load_epoch(FOLDER, [mod])["errors"][0]["args"])
	ok(text.contains("goods.json") and text.contains("Kommazahl"), "Meldung unklar: " + text)
	ok(not Loader.load_epoch("res://gibt/es/nicht")["ok"], "fehlender Ordner angenommen")


func test_mod_changes_and_adds() -> void:
	var mod: String = "res://out/test_mods/gut"
	_write(mod.path_join("goods.json"), "[{\"id\": \"rye\", \"base\": 99}]")
	_write(mod.path_join("rules.json"), "{\"start\": {\"money\": 1200}}")
	_write(mod.path_join("quirks.json"), JSON.stringify([_raw()["quirks"][0].merged({"id": "opera", "hint": "milk"}, true)]))
	_write(mod.path_join("locale_de.json"), "{\"QUIRK_OPERA\": \"muht in Moll\"}")
	var loaded: Dictionary = Loader.load_epoch(FOLDER, [mod])
	same(loaded["errors"], [], "Mod abgelehnt")
	if not loaded["ok"]:
		return
	same(loaded["data"]["goods"]["rye"]["base"], 99, "Mod ändert Preis")
	same(loaded["data"]["goods"]["rye"]["impact"], epoch()["goods"]["rye"]["impact"], "Rest bleibt")
	same(loaded["data"]["rules"]["start"]["money"], 1200, "Mod ändert Startgeld")
	same(loaded["data"]["rules"]["start"]["people"], 2, "Rest der Regeln bleibt")
	Texts.setup(loaded["texts"])
	same(Texts.say("QUIRK_OPERA"), "muht in Moll", "Mod bringt eigene Texte mit")
	var game: Game = new_game(4, 4, "rule", loaded["data"])
	Session.for_game(game).run_to_end()
	ok(game.is_over(), "Partie mit Mod läuft durch")


func _sources(folders: Array) -> Dictionary:
	var out: Dictionary = {}
	for folder: String in folders:
		for file: String in DirAccess.get_files_at("res://" + folder):
			if file.ends_with(".gd"):
				out[folder + "/" + file] = FileAccess.get_file_as_string("res://%s/%s" % [folder, file])
	return out


## Jeder Schlüssel im Programm und jede Kennung in den Daten braucht einen deutschen Satz.
## Was bei einer Eigenart nicht wirken kann, fällt beim Laden auf statt nie.
func test_natures_only_with_known_effects() -> void:
	for wrong: Array in [["harvest", 5], ["trade", 5], ["heir_points", 1], ["side_slots", 1], ["held_max", 1], ["land_per_year", 1], ["free_harvest", 1], ["bull", 1], ["weatherproof", 1], ["reputation_floor", 5], ["bauer_boost", 25], ["spring_favor", -1]]:
		var raw: Dictionary = _raw()
		raw["traits"][2]["effects"][1].merge({"on": wrong[0], "value": wrong[1]}, true)
		_expect(raw, "DATA_ERR_LINK", "traits[2].effects")
	for fine: Array in [["spring_favor", 1], ["hand_wage", 5], ["trade_discount", -5]]:
		var raw: Dictionary = _raw()
		raw["traits"][2]["effects"][1].merge({"on": fine[0], "value": fine[1]}, true)
		same(Schema.check(raw), [], fine[0])
	var raw: Dictionary = _raw()
	raw["traits"][1]["effects"].pop_back()
	_expect(raw, "DATA_ERR_NATURE", "traits[1].effects")
	raw = _raw()
	raw["traits"][3]["id"] = raw["talents"][0]["id"]
	_expect(raw, "DATA_ERR_DOUBLE", "traits[3]")


func test_every_text_exists() -> void:
	Texts.setup()
	var keys: Dictionary = {}
	var upper := RegEx.create_from_string("\"([A-Z]+(?:_[A-Z0-9]+)+)\"")
	var reasons := RegEx.create_from_string("(?:return |else |\"reason\": )\"([a-z]+(?:_[a-z]+)+)\"")
	var sources: Dictionary = _sources(["core", "io", "control", "tools"])
	for file: String in sources:
		for hit: RegExMatch in upper.search_all(sources[file]):
			keys[hit.get_string(1)] = file
		if file in ["core/game.gd", "core/trade.gd", "core/smith.gd", "core/carpenter.gd", "core/office.gd", "core/talents.gd", "core/family.gd", "core/sidelines.gd", "core/land.gd", "core/fodder.gd"]:
			for hit: RegExMatch in reasons.search_all(sources[file]):
				keys["REASON_" + hit.get_string(1).to_upper()] = file
	var data: Dictionary = epoch()
	for pair: Array in [["GOOD_", "goods"], ["CROP_", "crops"], ["BREED_", "breeds"], ["QUIRK_", "quirks"], ["TRADER_", "traders"], ["CHARACTER_", "characters"], ["WEATHER_", "weather_by_id"], ["TOOL_", "tools"], ["BUILDING_", "buildings"], ["CONDITION_", "conditions"]]:
		for id: String in data[pair[1]]:
			keys[pair[0] + id.to_upper()] = pair[1]
			if pair[1] == "quirks":
				keys["QUIRK_%s_EVENT" % id.to_upper()] = pair[1]
	for id: String in data["talents"]:
		keys["TRAIT_" + id.to_upper()] = "talents"
		keys["TRAIT_%s_HINT" % id.to_upper()] = "talents"
		keys["TREE_" + str(data["talents"][id]["tree"]).to_upper()] = "talents"
	for id: String in preload("res://core/talents.gd").natures(data):
		for end: String in ["", "_TEXT", "_UP", "_DOWN"]:
			keys["TRAIT_" + id.to_upper() + end] = "traits"
	for id: String in data["hof"]:
		keys["TRAIT_" + id.to_upper()] = "hof"
		keys["TRAIT_%s_HINT" % id.to_upper()] = "hof"
	for id: String in data["suitors"]:
		keys["SUITOR_" + id.to_upper()] = "suitors"
	for trade: String in preload("res://core/family.gd").TRADES:
		keys["TRADE_" + trade.to_upper()] = "Lehre"
	for id: String in data["sidelines"]:
		keys["SIDELINE_" + id.to_upper()] = "sidelines"
	for breed: Dictionary in data["breeds"].values():
		for color: String in breed["colors"]:
			keys[color] = "breeds"
	for good: String in data["rules"]["start"]["stock"]:
		keys["UNIT_" + good.to_upper()] = "goods"
	for tool: Dictionary in data["tools"].values():
		for part: String in ["DAYS", "BATCH"]:
			keys["EFFECT_%s_%s" % [part, str(tool["work"]).to_upper()]] = "tools"
	for goal: String in Game.GOALS:
		keys["GOAL_" + goal.to_upper()] = "Ziele"
	for aspect: String in Cows.ASPECTS:
		keys["ASPECT_" + aspect.to_upper()] = "Blicke"
	for i: int in 4:
		keys["SEASON_%d" % i] = "Jahreszeiten"
	for i: int in 3:
		keys["NEWS_HARVEST_%d" % i] = "Ernte"
	ok(keys.size() > 150, "zu wenige Schlüssel gefunden: %d" % keys.size())
	for key: String in keys:
		ok(Texts.has_key(key), "Text fehlt: %s (%s)" % [key, keys[key]])


## Der Kern bleibt nachrechenbar: kein fremder Zufall, keine Uhr, keine Dateien, keine Knoten, keine Kommazahlen.
func test_core_stays_pure() -> void:
	var sources: Dictionary = _sources(["core"])
	ok(sources.size() >= 9, "Kern nicht gefunden")
	for file: String in sources:
		for word: String in ["randi", "randf", "RandomNumberGenerator", ".shuffle()", "pick_random", "Time.", "OS.", "Engine.", "FileAccess", "DirAccess", "HTTP", "extends Node", "get_tree", "await "]:
			ok(not (sources[file] as String).contains(word), "%s benutzt %s" % [file, word])
		if file != "core/canon.gd":
			ok(not (sources[file] as String).contains("float"), file + " benutzt Kommazahlen")


func test_merge_keeps_entries_without_id_apart() -> void:
	var got: Array = Loader._merged([{"a": 1}, {"id": "x", "v": 1}], [{"b": 2}, {"id": "x", "w": 2}])
	same(got, [{"a": 1}, {"id": "x", "v": 1, "w": 2}, {"b": 2}], "ohne id kommt ein Eintrag hinzu")
