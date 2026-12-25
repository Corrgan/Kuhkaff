extends SceneTree
## Viele Probepartien ohne Grafik. Schreibt je Hof eine CSV-Zeile und eine kurze Auswertung.
## Aufruf: godot --headless --path . --script res://tools/batch.gd -- --games 300 --farms 4 --lineup characters --out out/probe
## --lineup characters: die vier Charaktere reihum auf allen Plätzen
## --lineup strategies: reiner Ackerbau, Ackerbau mit Ausreden für den Vogt, Sorgfalt und Blindkauf aus tools/strategies.json, Rest Charaktere
## --set rules.lord.rent_per_plot=30,goods.rye.base=20 ändert Datenwerte nur für diesen Lauf

const Args := preload("res://tools/args.gd")
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Game := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const Closing := preload("res://core/closing.gd")

const COLUMNS: Array[String] = ["seed", "farms", "seat", "character", "rank", "score", "wealth", "money", "cows", "plots", "reputation", "bust", "first_bust_round", "alive", "bought", "spent", "sold", "earned", "looks", "near_bought", "near_spent", "near_sold", "near_earned"]

var rows: Array = []
var prices: Dictionary = {}
var years: Dictionary = {}
var rejected: Dictionary = {}


func _init() -> void:
	quit(_run())


func _run() -> int:
	var args: Dictionary = Args.parse({"games": 100, "farms": 4, "rounds": 40, "first": 1, "lineup": "characters", "goal": "estate", "target": 6000, "out": "", "set": ""})
	if args.is_empty():
		return 2
	Texts.setup()
	var loaded: Dictionary = Loader.load_epoch("res://data/lehnszeit")
	if not loaded["ok"]:
		for e: Dictionary in loaded["errors"]:
			printerr(Texts.say(e["key"], e["args"]))
		return 1
	var data: Dictionary = loaded["data"]
	for change: String in (args["set"] as String).split(",", false):
		if not _change(data, change):
			printerr("? --set ", change)
			return 2
	var strategies: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tools/strategies.json"))
	var lineup: Array = data["character_list"].duplicate()
	if args["lineup"] == "strategies":
		lineup = strategies.keys() + lineup
	for good: String in data["goods_list"]:
		prices[good] = [1 << 30, 0]
	for g: int in int(args["games"]):
		_play(data, strategies, lineup, args, int(args["first"]) + g)
	_report(args, lineup, data)
	return 0


static func _change(data: Dictionary, change: String) -> bool:
	var parts: PackedStringArray = change.split("=")
	var path: PackedStringArray = parts[0].split(".")
	var at: Variant = data
	for i: int in path.size() - 1:
		at = at[int(path[i])] if at is Array else at.get(path[i])
		if at == null:
			return false
	if at is Array:
		at[int(path[-1])] = int(parts[1])
		return true
	if not at.has(path[-1]):
		return false
	at[path[-1]] = parts[1] == "true" if at[path[-1]] is bool else int(parts[1])
	return true


func _play(data: Dictionary, strategies: Dictionary, lineup: Array, args: Dictionary, game_seed: int) -> void:
	var count: int = args["farms"]
	var farms: Array = []
	for i: int in count:
		# Jede Partie rückt die Besetzung einen Platz weiter, damit Platz und Charakter getrennt messbar sind.
		farms.append({"name": "H%d" % i, "control": "rule", "character": lineup[(i + game_seed) % lineup.size()]})
	var made: Dictionary = Game.create(data, {"seed": game_seed, "farms": farms, "rounds": args["rounds"], "goal": {"type": args["goal"], "target": args["target"]}})
	var session: Session = Session.for_game(made["game"], strategies)
	var game: Game = session.game
	var last_round: int = 0
	while session.step():
		for good: String in prices:
			var level: int = game.state["market"][good]["level"]
			prices[good][0] = mini(prices[good][0], level)
			prices[good][1] = maxi(prices[good][1], level)
		if int(game.state["round"]) != last_round:
			last_round = game.state["round"]
			if last_round % 8 == 0:
				_note_year(data, game, last_round / 4)
	for r: Dictionary in session.rejections:
		var key: String = "%s/%s" % [r["move"]["type"], r["reason"]]
		rejected[key] = int(rejected.get(key, 0)) + 1
	for k: int in (game.state["ranking"] as Array).size():
		var i: int = game.state["ranking"][k][1]
		var f: Dictionary = game.state["farms"][i]
		var first: int = int(f["bust_rounds"][0]) + 1 if int(f["bust"]) > 0 else 0
		rows.append([game_seed, count, i, f["character"], k + 1, game.state["ranking"][k][0], Closing.wealth(data, game.state, f), f["money"], (f["cows"] as Array).size(),
			(f["fields"] as Array).size() + (f["meadows"] as Array).size(), f["reputation"], f["bust"], first, 1 if f["alive"] else 0,
			f["stats"]["bought"], f["stats"]["spent"], f["stats"]["sold"], f["stats"]["earned"], f["stats"]["looks"],
			f["stats"]["near_bought"], f["stats"]["near_spent"], f["stats"]["near_sold"], f["stats"]["near_earned"]])


func _note_year(data: Dictionary, game: Game, year: int) -> void:
	for f: Dictionary in game.state["farms"]:
		var key: String = f["character"]
		if not years.has(key):
			years[key] = {}
		if not years[key].has(year):
			years[key][year] = [0, 0]
		years[key][year][0] += Closing.wealth(data, game.state, f)
		years[key][year][1] += 1


func _report(args: Dictionary, lineup: Array, data: Dictionary) -> void:
	var text: PackedStringArray = []
	text.append(Texts.say("BATCH_HEAD", {"games": args["games"], "farms": args["farms"], "first": args["first"], "lineup": args["lineup"]}))
	text.append(Texts.say("BATCH_COLUMNS"))
	for who: String in lineup:
		text.append(_line(who, rows.filter(func(r: Array) -> bool: return r[3] == who)))
	for seat: int in int(args["farms"]):
		text.append(_line("Platz %d" % (seat + 1), rows.filter(func(r: Array) -> bool: return r[2] == seat)))
	for who: String in years:
		var parts: PackedStringArray = []
		for year: int in years[who]:
			parts.append("%d:%d" % [year, years[who][year][0] / years[who][year][1] / 12])
		text.append(Texts.say("BATCH_YEARS", {"who": who, "list": " ".join(parts)}))
	for good: String in prices:
		text.append(Texts.say("BATCH_PRICE", {"good": "GOOD_" + good.to_upper(), "low": prices[good][0] / 100, "high": prices[good][1] / 100, "min": int(data["goods"][good]["level_min"]) / 100, "max": int(data["goods"][good]["level_max"]) / 100}))
	var busts: Array = rows.filter(func(r: Array) -> bool: return r[12] > 0).map(func(r: Array) -> int: return r[12])
	text.append(Texts.say("BATCH_BUST", {"n": busts.size(), "all": rows.size(), "first": busts.min() if not busts.is_empty() else 0, "early": busts.filter(func(b: int) -> bool: return b <= 4).size()}))
	text.append(Texts.say("BATCH_REJECTED", {"list": str(rejected)}))
	print("\n".join(text))
	if args["out"] == "":
		return
	DirAccess.make_dir_recursive_absolute((args["out"] as String).get_base_dir())
	var csv := FileAccess.open(args["out"] + ".csv", FileAccess.WRITE)
	csv.store_line(";".join(COLUMNS))
	for r: Array in rows:
		csv.store_line(";".join(r.map(func(v: Variant) -> String: return str(v))))
	FileAccess.open(args["out"] + ".txt", FileAccess.WRITE).store_string("\n".join(text) + "\n")


static func _line(who: String, list: Array) -> String:
	if list.is_empty():
		return who
	var n: int = list.size()
	var wins: int = 0
	var sum: Array = []
	sum.resize(COLUMNS.size())
	sum.fill(0)
	var bust: int = 0
	var lost: int = 0
	var wealth: Array = []
	for r: Array in list:
		wins += 1 if r[4] == 1 else 0
		bust += 1 if r[11] > 0 else 0
		lost += 1 - int(r[13])
		wealth.append(int(r[6]))
		for i: int in range(4, COLUMNS.size()):
			sum[i] += int(r[i])
	wealth.sort()
	return "%-17s %5d %5.1f%% %5.2f %6d %6d %6d %5.1f %5.1f %5.1f %5.1f%% %5.1f%% %5.1f %5d %5.1f %5d %5.1f %5.2f %5d %5.2f %5d" % [who, n, 100.0 * wins / n, 1.0 * sum[4] / n, sum[6] / n / 12, wealth[n / 2] / 12, wealth[n / 10] / 12,
		1.0 * sum[8] / n, 1.0 * sum[9] / n, 1.0 * sum[10] / n, 100.0 * bust / n, 100.0 * lost / n, 1.0 * sum[14] / n, sum[15] / maxi(1, sum[14]) / 12, 1.0 * sum[16] / n, sum[17] / maxi(1, sum[16]) / 12, 1.0 * sum[18] / n,
		1.0 * sum[19] / n, sum[20] / maxi(1, sum[19]) / 12, 1.0 * sum[21] / n, sum[22] / maxi(1, sum[21]) / 12]
