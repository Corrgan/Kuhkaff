extends SceneTree
## Viele Probepartien ohne Grafik. Schreibt je Hof eine CSV-Zeile und eine kurze Auswertung.
## Aufruf: godot --headless --path . --script res://tools/batch.gd -- --games 300 --farms 4 --lineup characters --out out/probe
## --lineup characters: die vier Charaktere reihum auf allen Plätzen
## --lineup strategies: reiner Ackerbau, Ackerbau mit Ausreden für den Vogt, Sorgfalt und Blindkauf aus tools/strategies.json, Rest Charaktere
## --probe scythe: Je Partie kauft ein Hof reihum nur dieses eine Stück (sobald es geht), mit --probe none gar nichts.
##   Die anderen spielen wie immer. Zwei Läufe mit gleichen Startwerten zeigen, was das Stück seinem Käufer bringt.
##   Mit --probed 4 gilt das für alle Höfe einer Partie. Das misst genauer, weil viermal so viele Höfe zählen.
##   --probe office: Dieser Hof geht nie ins Kontor. --probe repair: Er flickt nie. --probe self: Er spielt wie immer.
##   --probe nature:mule: Er spielt wie immer, hat aber diese Eigenart (traits.json). Vergleich mit --probe self.
##   --probe feed_hay: Er füttert nie Getreide. --probe feed_mix: halb und halb, sooft er es bezahlen kann.
## Mit --out entstehen auch <out>_town.csv: wer wann was gekauft, geflickt, angenommen und geliefert hat, und
## <out>_prices.csv: Preisstände zu Beginn jedes Zuges je Ware und Jahreszeit (Summe, Anzahl, davon am Boden).
## <out>_heirs.csv hat je Erbfall mit Kindern eine Zeile: Runde (ab 1), Alter des Kindes in Runden, XP und Stufe vorher und nachher,
## dazu Vermögen und Rang am Ende. --set rules.family.heir_even_years=0 misst zum Vergleich ohne das Mitbekommene.
## --set rules.lord.rent_per_plot=30,goods.rye.base=20 ändert Datenwerte nur für diesen Lauf

const Args := preload("res://tools/args.gd")
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Game := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const Closing := preload("res://core/closing.gd")
const Market := preload("res://core/market.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Talents := preload("res://core/talents.gd")

const COLUMNS: Array[String] = ["seed", "farms", "seat", "character", "rank", "score", "wealth", "money", "cows", "plots", "reputation", "bust", "first_bust_round", "alive", "bought", "spent", "sold", "earned", "looks", "near_bought", "near_spent", "near_sold", "near_earned", "probe", "tools", "levels", "ruined", "taken", "done", "done_near", "failed", "land_bought", "land_spent", "field_out", "meadow_out", "land_sold", "land_earned",
	"winters", "fed_hay", "fed_grain", "mixed", "grain_only", "hungry", "food_bought", "fallow", "more_milk", "nature"]
const NATURE: String = "nature:"
const TOWN_MOVES: Array[String] = ["buy_tool", "build", "repair", "take_contract", "deliver", "post_contract"]

var rows: Array = []
var prices: Dictionary = {}
## Je Ware und Jahreszeit [Summe der Preisstände, Anzahl, davon am Boden], gesehen zu Beginn jedes Zuges.
var means: Dictionary = {}
## Je Charakter [Winterzüge, davon mit Hafer, der als alleiniges Futter billiger war als Heu].
var cheap: Dictionary = {}
var years: Dictionary = {}
var rejected: Dictionary = {}
## [Startwert, Platz, Charakter, Runde, Zug, was, Geld]
var town: Array = []
## Erbfälle mit Kindern: [Startwert, Platz, Charakter, Runde, Alter in Runden, XP und Stufe vorher, XP und Stufe nachher, Vermögen, Rang]
var heirs: Array = []


func _init() -> void:
	quit(_run())


func _run() -> int:
	var args: Dictionary = Args.parse({"games": 100, "farms": 4, "rounds": 40, "first": 1, "lineup": "characters", "goal": "estate", "target": 6000, "out": "", "set": "", "probe": "", "probed": 1})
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
	var known: Array = ["", "none", "office", "repair", "self", "feed_hay", "feed_mix"] + data["tools"].keys() + data["buildings"].keys() + Talents.natures(data).map(func(id: String) -> String: return NATURE + id)
	if not known.has(args["probe"]):
		printerr("? --probe ", args["probe"])
		return 2
	for good: String in data["goods_list"]:
		prices[good] = [1 << 30, 0]
		means[good] = range(4).map(func(_s: int) -> Array: return [0, 0, 0])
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
	var watched: Array = []
	for k: int in int(args["probed"]) if args["probe"] != "" else 0:
		watched.append((game_seed / count + k) % count)
		if (args["probe"] as String).begins_with(NATURE):
			farms[watched[-1]]["nature"] = (args["probe"] as String).trim_prefix(NATURE)
	var made: Dictionary = Game.create(data, {"seed": game_seed, "farms": farms, "rounds": args["rounds"], "goal": {"type": args["goal"], "target": args["target"]}})
	var session: Session = Session.for_game(made["game"], strategies)
	var game: Game = session.game
	for i: int in watched:
		var ai: RuleAi = session.controllers[i]
		ai.character = _probe(data, ai.character, args["probe"])
		ai.closed = {"office": ["office", "post"], "repair": ["repair"], "feed_hay": ["feed"]}.get(args["probe"], [])
		ai.mix_extra = 1000000 if args["probe"] == "feed_mix" else 0
	var last_round: int = 0
	var logged: int = 0
	# Je Sorte die Runde, in der der Lehnsherr zum ersten Mal nichts mehr hatte, 0 = nie.
	var out: Dictionary = {"field": 0, "meadow": 0}
	var stable: Array = range(count).map(func(_i: int) -> Dictionary: return {"winters": 0, "fed_hay": 0, "fed_grain": 0, "mixed": 0, "grain_only": 0, "hungry": 0, "food_bought": 0, "fallow": 0, "more_milk": 0})
	var turn: Array = [0, 0]
	_note_prices(data, game)
	# Je Hof, was der alte Kopf an XP hatte, solange die Wahl offen ist.
	var due: Dictionary = {}
	var first_heir: int = heirs.size()
	while session.step():
		_note_heirs(data, game, session.log.slice(logged), due, game_seed)
		if not game.is_over() and turn != [game.state["round"], game.state["turn"]]:
			turn = [game.state["round"], game.state["turn"]]
			_note_prices(data, game)
			_note_cheap(data, game)
		for kind: String in out:
			if out[kind] == 0 and int(game.state["land"][kind]["free"]) == 0:
				out[kind] = last_round + 1
		_note_town(game, session.log, logged, last_round, game_seed)
		logged = session.log.size()
		for good: String in prices:
			var level: int = game.state["market"][good]["level"]
			prices[good][0] = mini(prices[good][0], level)
			prices[good][1] = maxi(prices[good][1], level)
		if int(game.state["round"]) != last_round:
			last_round = game.state["round"]
			_note_stable(game, stable, last_round - 1)
			if last_round % 8 == 0:
				_note_year(data, game, last_round / 4)
	_note_stable(game, stable, last_round)
	for r: Dictionary in session.rejections:
		var key: String = "%s/%s" % [r["move"]["type"], r["reason"]]
		rejected[key] = int(rejected.get(key, 0)) + 1
	for k: int in (game.state["ranking"] as Array).size():
		var i: int = game.state["ranking"][k][1]
		var f: Dictionary = game.state["farms"][i]
		var first: int = int(f["bust_rounds"][0]) + 1 if int(f["bust"]) > 0 else 0
		for h: Array in heirs.slice(first_heir):
			if h[1] == i:
				h.append_array([Closing.wealth(data, game.state, f), k + 1])
		rows.append([game_seed, count, i, f["character"], k + 1, game.state["ranking"][k][0], Closing.wealth(data, game.state, f), f["money"], (f["cows"] as Array).size(),
			(f["fields"] as Array).size() + (f["meadows"] as Array).size(), f["reputation"], f["bust"], first, 1 if f["alive"] else 0,
			f["stats"]["bought"], f["stats"]["spent"], f["stats"]["sold"], f["stats"]["earned"], f["stats"]["looks"],
			f["stats"]["near_bought"], f["stats"]["near_spent"], f["stats"]["near_sold"], f["stats"]["near_earned"],
			1 if watched.has(i) else 0, (f["tools"] as Array).size(), f["buildings"].values().reduce(func(n: int, b: Dictionary) -> int: return n + int(b["level"]) - 1, 0),
			f["buildings"].values().filter(func(b: Dictionary) -> bool: return int(b["condition"]) == 3).size(),
			f["stats"]["contracts_taken"], f["stats"]["contracts_done"], f["stats"]["contracts_near"], f["stats"]["contracts_failed"],
			f["stats"]["land_bought"], f["stats"]["land_spent"], out["field"], out["meadow"], f["stats"]["land_sold"], f["stats"]["land_earned"]] + stable[i].values() + [f["nature"]])


func _note_heirs(data: Dictionary, game: Game, moves: Array, due: Dictionary, game_seed: int) -> void:
	for m: Dictionary in moves:
		if m["type"] == "choose_heir":
			var f: Dictionary = game.state["farms"][m["farm"]]
			heirs.append([game_seed, m["farm"], f["character"], int(game.state["round"]) + 1, int(game.state["round"]) - int(f["head"]["born"]),
				due[m["farm"]], Talents.level(data, due[m["farm"]]), f["xp"], Talents.level(data, f["xp"])])
	for i: int in (game.state["farms"] as Array).size():
		if game.state["farms"][i]["heir_due"]:
			due[i] = game.state["farms"][i]["xp"]


func _note_prices(data: Dictionary, game: Game) -> void:
	for good: String in means:
		var level: int = game.state["market"][good]["level"]
		var m: Array = means[good][Closing.season(game.state)]
		m[0] += level
		m[1] += 1
		m[2] += 1 if level <= int(data["goods"][good]["level_min"]) else 0


## Ob eine Kuh diesen Winter mit gekauftem Hafer billiger satt wird als mit gekauftem Heu.
func _note_cheap(data: Dictionary, game: Game) -> void:
	if game.is_over() or Closing.season(game.state) != Closing.WINTER:
		return
	var who: String = game.state["farms"][game.current_farm()]["character"]
	var n: Array = cheap.get_or_add(who, [0, 0])
	var hay: int = data["rules"]["cow"]["hay_adult"]
	n[0] += 1
	n[1] += 1 if Market.worth(data, "oats", hay * 100 / int(data["rules"]["fodder"]["hay_per_grain"]), game.state["market"]["oats"]["level"]) < Market.worth(data, "hay", hay * 100, game.state["market"]["hay"]["level"]) else 0


## Aus dem Bericht von Runde round_: Futter, Hunger und Notkäufe; nach dem Frühling die Äcker, die leer geblieben sind.
func _note_stable(game: Game, stable: Array, round_: int) -> void:
	var hay: Dictionary = {}
	var grain: Dictionary = {}
	for e: Dictionary in game.state["report"]:
		var s: Dictionary = {} if int(e["to"]) < 0 else stable[e["to"]]
		match e["key"]:
			"CLOSE_FED":
				s["fed_hay"] += int(e["args"]["n"])
				hay[e["to"]] = true
			"CLOSE_FED_GRAIN":
				s["fed_grain"] += int(e["args"]["n"])
				grain[e["to"]] = true
			"CLOSE_WELL_FED":
				s["mixed"] += 1
				s["more_milk"] += int(e["args"]["milk"])
			"CLOSE_HUNGRY":
				s["hungry"] += 1
			"CLOSE_FOOD_BOUGHT":
				s["food_bought"] += int(e["args"]["n"])
	for i: int in stable.size():
		stable[i]["winters"] += 1 if hay.has(i) or grain.has(i) else 0
		stable[i]["grain_only"] += 1 if grain.has(i) and not hay.has(i) else 0
	if round_ % 4 != Closing.SPRING:
		return
	for i: int in stable.size():
		stable[i]["fallow"] += game.state["farms"][i]["fields"].filter(func(f: Dictionary) -> bool: return f["crop"] == "").size()


## Derselbe Charakter, nur mit anderem Einkaufszettel.
static func _probe(data: Dictionary, who: Dictionary, what: String) -> Dictionary:
	var out: Dictionary = who.duplicate(true)
	if what in ["self", "office", "repair", "feed_hay", "feed_mix"] or what.begins_with(NATURE):
		return out
	for id: String in data["tools"].keys() + data["buildings"].keys():
		out["wish"][id] = 1000000 if id == what else -1000000
	return out


func _note_town(game: Game, moves: Array, from: int, round_: int, game_seed: int) -> void:
	for m: Dictionary in moves.slice(from):
		if TOWN_MOVES.has(m["type"]):
			for what: Variant in m["buildings"] if m["type"] == "repair" else [m.get("tool", m.get("building", m.get("good", "")))]:
				town.append([game_seed, m["farm"], game.state["farms"][m["farm"]]["character"], round_, m["type"], what])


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
	for good: String in means:
		text.append(Texts.say("BATCH_MEAN", {"good": "GOOD_" + good.to_upper(), "list": " / ".join(means[good].map(func(m: Array) -> String: return "%.1f" % (1.0 * int(data["goods"][good]["base"]) * m[0] / maxi(1, m[1]) / 10000))),
			"floor": " / ".join(means[good].map(func(m: Array) -> String: return "%.1f" % (100.0 * m[2] / maxi(1, m[1]))))}))
	var busts: Array = rows.filter(func(r: Array) -> bool: return r[12] > 0).map(func(r: Array) -> int: return r[12])
	text.append(Texts.say("BATCH_BUST", {"n": busts.size(), "all": rows.size(), "first": busts.min() if not busts.is_empty() else 0, "early": busts.filter(func(b: int) -> bool: return b <= 4).size()}))
	text.append(Texts.say("BATCH_REJECTED", {"list": str(rejected)}))
	_report_land(text, int(args["games"]))
	_report_stable(text, lineup)
	_report_town(text, lineup)
	print("\n".join(text))
	if args["out"] == "":
		return
	DirAccess.make_dir_recursive_absolute((args["out"] as String).get_base_dir())
	var csv := FileAccess.open(args["out"] + ".csv", FileAccess.WRITE)
	csv.store_line(";".join(COLUMNS))
	for r: Array in rows:
		csv.store_line(";".join(r.map(func(v: Variant) -> String: return str(v))))
	var town_csv := FileAccess.open(args["out"] + "_town.csv", FileAccess.WRITE)
	town_csv.store_line("seed;seat;character;round;type;what")
	for r: Array in town:
		town_csv.store_line(";".join(r.map(func(v: Variant) -> String: return str(v))))
	var heir_csv := FileAccess.open(args["out"] + "_heirs.csv", FileAccess.WRITE)
	heir_csv.store_line("seed;seat;character;round;age;xp_old;level_old;xp_new;level_new;wealth;rank")
	for r: Array in heirs:
		heir_csv.store_line(";".join(r.map(func(v: Variant) -> String: return str(v))))
	var price_csv := FileAccess.open(args["out"] + "_prices.csv", FileAccess.WRITE)
	price_csv.store_line("good;season;sum;n;floor")
	for good: String in means:
		for s: int in 4:
			price_csv.store_line("%s;%d;%d;%d;%d" % ([good, s] + means[good][s]))
	FileAccess.open(args["out"] + ".txt", FileAccess.WRITE).store_string("\n".join(text) + "\n")


func _report_land(text: PackedStringArray, games: int) -> void:
	var bought: int = 0
	var spent: int = 0
	# Was ein Hof verkauft, steht beim Käufer als Kauf: abziehen, was unter Höfen lief.
	var sold: int = 0
	var earned: int = 0
	var most: int = 0
	for r: Array in rows:
		sold += int(r[COLUMNS.find("land_sold")])
		earned += int(r[COLUMNS.find("land_earned")])
		most = maxi(most, r[COLUMNS.find("plots")])
		bought += int(r[COLUMNS.find("land_bought")]) - int(r[COLUMNS.find("land_sold")])
		spent += int(r[COLUMNS.find("land_spent")]) - int(r[COLUMNS.find("land_earned")])
	for kind: String in ["field", "meadow"]:
		# Die Runde steht bei jedem Hof der Partie, gezählt wird sie einmal.
		var when: Array = rows.filter(func(r: Array) -> bool: return r[2] == 0).map(func(r: Array) -> int: return r[COLUMNS.find(kind + "_out")]).filter(func(n: int) -> bool: return n > 0)
		var sum: int = when.reduce(func(a: int, n: int) -> int: return a + n, 0)
		text.append(Texts.say("BATCH_LAND", {"kind": "UI_LAND_" + kind.to_upper(), "n": when.size(), "games": games, "round": sum / maxi(1, when.size()),
			"bought": "%.2f" % (1.0 * bought / rows.size()), "each": spent / maxi(1, bought) / 12}))
	text.append(Texts.say("BATCH_LAND_TRADE", {"n": "%.2f" % (1.0 * sold / games), "each": earned / maxi(1, sold) / 12, "most": most}))


## Je Charakter und Hof: Winter mit Vieh, Futter je Winter, hungrige Kühe, Not-Korn und leere Äcker je Jahr.
func _report_stable(text: PackedStringArray, lineup: Array) -> void:
	for who: String in lineup:
		var list: Array = rows.filter(func(r: Array) -> bool: return r[3] == who)
		if list.is_empty():
			continue
		var sum: Dictionary = {}
		for key: String in ["winters", "fed_hay", "fed_grain", "mixed", "grain_only", "hungry", "food_bought", "fallow", "more_milk"]:
			var at: int = COLUMNS.find(key)
			sum[key] = list.reduce(func(n: int, r: Array) -> int: return n + int(r[at]), 0)
		text.append(Texts.say("BATCH_STABLE", {"who": who, "winters": "%.1f" % (1.0 * sum["winters"] / list.size()),
			"hungry": "%.2f" % (1.0 * sum["hungry"] / list.size()), "food": "%.1f" % (1.0 * sum["food_bought"] / list.size()), "fallow": "%.1f" % (1.0 * sum["fallow"] / list.size())}))
		text.append(Texts.say("BATCH_FODDER", {"who": who, "hay": "%.1f" % (1.0 * sum["fed_hay"] / maxi(1, sum["winters"])),
			"grain": "%.1f" % (1.0 * sum["fed_grain"] / maxi(1, sum["winters"])), "mixed": "%.1f" % (100.0 * sum["mixed"] / maxi(1, sum["winters"])), "milk": "%.1f" % (1.0 * sum["more_milk"] / maxi(1, sum["winters"])), "only": "%.1f" % (100.0 * sum["grain_only"] / maxi(1, sum["winters"])),
			"cheap": "%.1f" % (100.0 * cheap.get(who, [0, 0])[1] / maxi(1, cheap.get(who, [0, 0])[0]))}))


## Je Charakter: Anteil der Höfe, die ein Stück kaufen, mit mittlerer Runde des ersten Kaufs, und die Aufträge.
func _report_town(text: PackedStringArray, lineup: Array) -> void:
	for who: String in lineup:
		var list: Array = rows.filter(func(r: Array) -> bool: return r[3] == who)
		if list.is_empty():
			continue
		var first: Dictionary = {}
		var repairs: int = 0
		for t: Array in town:
			if t[2] != who:
				continue
			repairs += 1 if t[4] == "repair" else 0
			if t[4] in ["buy_tool", "build"]:
				var farms: Dictionary = first.get_or_add(t[5], {})
				farms.get_or_add("%d/%d" % [t[0], t[1]], int(t[3]) + 1)
		var bought: PackedStringArray = []
		for what: String in first:
			var when: Array = first[what].values()
			when.sort()
			bought.append("%s %d %% (R%d)" % [what, 100 * when.size() / list.size(), when[when.size() / 2]])
		var sums: Array = [0, 0, 0, 0]
		for r: Array in list:
			for k: int in 4:
				sums[k] += int(r[COLUMNS.find("taken") + k])
		text.append(Texts.say("BATCH_TOWN", {"who": who, "list": ", ".join(bought), "repairs": "%.1f" % (1.0 * repairs / list.size()), "taken": "%.1f" % (1.0 * sums[0] / list.size()),
			"done": "%.1f" % (1.0 * sums[1] / list.size()), "near": "%.2f" % (1.0 * sums[2] / list.size()), "failed": "%.2f" % (1.0 * sums[3] / list.size())}))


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
