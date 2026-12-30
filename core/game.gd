extends RefCounted
## Der Spielkern. Alles Spielbare läuft über create, view, legal_moves und apply.
## data sind die geprüften Epochendaten (unveränderlich), state ist der ganze Spielstand als reine Daten.

const Rng := preload("res://core/rng.gd")
const Canon := preload("res://core/canon.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Closing := preload("res://core/closing.gd")
const View := preload("res://core/view.gd")
const StateCheck := preload("res://core/state_check.gd")
const Trade := preload("res://core/trade.gd")
const Bailiff := preload("res://core/bailiff.gd")
const Smith := preload("res://core/smith.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Office := preload("res://core/office.gd")
const Talents := preload("res://core/talents.gd")
const Reserve := preload("res://core/reserve.gd")
const Family := preload("res://core/family.gd")
const Looks := preload("res://core/looks.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Land := preload("res://core/land.gd")
const Fodder := preload("res://core/fodder.gd")

const FORMAT: int = 16
## Testversion Nr. 3 und Nr. 4 (10), Nr. 5 (11), Nr. 6 (12) und Nr. 7 (14) lassen sich weiterspielen, siehe _upgrade. Bis Nr. 5 wurden alle
## mit denselben Daten ausgeliefert, das hier ist deren Prüfwert.
const FORMATS_BEFORE_LAND: Array[int] = [10, 11]
const HASH_BEFORE_LAND: String = "ac45c618f654a90da6a8c71f3c5f4fae7ba605581fb1e6177d1d2357d92c7f11"
## Nr. 6, noch ohne den Baum des Hofs.
const FORMAT_BEFORE_HOF: int = 12
const HASH_BEFORE_HOF: String = "5bc05e6f71e80427c7c51d2c429ed68fc6ab881853a0a54d34fdefaee863efe3"
## Mit dem Baum des Hofs, aber die Tiere hatten noch keine Art, siehe _upgrade_kinds. Diese Fassung wurde nie ausgeliefert.
const FORMAT_BEFORE_KINDS: int = 13
const HASH_BEFORE_KINDS: String = "efe8f9864da6af3a79fca90dfce6696b646875ac54dcd21861d073b562a09e1e"
## Nr. 7: noch ohne das Pferd in den Spieldaten.
const HASH_BEFORE_HORSE: String = "43bb2e911746d6379249ee2e5c2e25d03be57e432cc227c3c1e1f00731c50d7d"
## Mit dem Pferd, aber die Hofleute hatten noch keine gewählte Gestalt und kein Aussehen, siehe _upgrade_figure.
const FORMAT_BEFORE_FIGURE: int = 14
const HASH_BEFORE_FIGURE: String = "dcbbb0ffd7681986691f37f3b107e86bb0524a0ad22c8cf680b304991d5638c6"
## Mit gewählter Gestalt und Aussehen, aber noch ohne Eigenart, siehe _upgrade_nature. Diese Fassung wurde nie ausgeliefert.
const FORMAT_BEFORE_NATURE: int = 15
const HASH_BEFORE_NATURE: String = "dcbbb0ffd7681986691f37f3b107e86bb0524a0ad22c8cf680b304991d5638c6"
## Mit Eigenart, aber noch ohne heir_even_years in den Spieldaten. Auch das wurde nie ausgeliefert.
const HASH_BEFORE_HEIR: String = "a4969cf2ff4fea1ffc70722b9db4128b00d94b0de170c70c8c8b98c30cf13deb"
## Nur auf genau diese Daten wird angehoben. Wer die Spieldaten ändert, trägt hier den neuen Prüfwert ein und sieht nach, ob
## die alten Stände damit noch stimmen; mit fremden oder veränderten Daten bleiben sie draußen.
const HASH_NOW: String = "a9504810930a30d989ca3734e660a7ca3c7b1a200d2fe4b4bc4450ee61578eeb"
const GOALS: Array[String] = ["estate", "richest", "breeder", "race"]
## Größere Zahlen überstehen den Weg durch JSON nicht sicher, und die Bedienung bietet nicht mehr an.
const SEED_MAX: int = 999999

## Form jedes Zugs. „farm“ und „type“ kommen immer dazu, unbekannte Felder werden abgelehnt.
const MOVES: Dictionary = {
	"sow": {"field": TYPE_INT, "crop": TYPE_STRING},
	"harvest": {"field": TYPE_INT},
	"manure": {"field": TYPE_INT},
	"mow": {"meadow": TYPE_INT},
	# In allen Zügen heißt „cow“ jedes Tier, gleich welcher Art.
	"care": {"cow": TYPE_INT},
	"corvee": {"mode": TYPE_STRING},
	"buy_good": {"good": TYPE_STRING, "qty": TYPE_INT},
	"sell_good": {"good": TYPE_STRING, "qty": TYPE_INT},
	"hire_hand": {},
	"hire_laborer": {},
	"buy_land": {"kind": TYPE_STRING},
	"list_land": {"plot": TYPE_INT, "price": TYPE_INT, "floor": TYPE_INT},
	"unlist_land": {"plot": TYPE_INT},
	"take_land": {"plot": TYPE_INT},
	"bid_land": {"plot": TYPE_INT, "amount": TYPE_INT},
	"buy_cows": {"cows": TYPE_ARRAY},
	"bid_cow": {"cow": TYPE_INT, "amount": TYPE_INT},
	"look": {"cow": TYPE_INT},
	"sell_cows": {"cows": TYPE_ARRAY},
	"list_cow": {"cow": TYPE_INT, "price": TYPE_INT, "floor": TYPE_INT, "told": TYPE_ARRAY},
	"unlist_cow": {"cow": TYPE_INT},
	"bailiff": {"answer": TYPE_STRING},
	"buy_tool": {"tool": TYPE_STRING},
	"build": {"building": TYPE_STRING},
	"repair": {"buildings": TYPE_ARRAY},
	"take_contract": {"contract": TYPE_INT},
	"deliver": {"contract": TYPE_INT, "qty": TYPE_INT, "cow": TYPE_INT},
	"post_contract": {"good": TYPE_STRING, "qty": TYPE_INT, "price": TYPE_INT, "due_in": TYPE_INT},
	"withdraw_contract": {},
	"learn": {"talent": TYPE_STRING},
	"learn_hof": {"talent": TYPE_STRING},
	"relearn": {},
	"use_master": {"talent": TYPE_STRING, "cow": TYPE_INT},
	"propose": {"suitor": TYPE_INT, "present": TYPE_BOOL, "dance": TYPE_BOOL, "brag": TYPE_BOOL},
	"apprentice": {"child": TYPE_INT, "trade": TYPE_STRING, "bribe": TYPE_BOOL},
	"choose_heir": {"child": TYPE_INT},
	"plan_field": {"field": TYPE_INT, "crop": TYPE_STRING},
	"set_wish": {"good": TYPE_STRING, "price": TYPE_INT},
	"feed": {"rye": TYPE_INT, "oats": TYPE_INT},
	"buy_sideline": {"sideline": TYPE_STRING},
	"clear_sideline": {"sideline": TYPE_STRING},
	"end_turn": {},
}
const WISH_MAX: int = 100000
const COW_TRADE: Array[String] = ["buy_cows", "bid_cow", "look", "sell_cows", "list_cow", "unlist_cow"]
const LAND_TRADE: Array[String] = ["list_land", "unlist_land", "take_land", "bid_land"]
const CONTRACTS: Array[String] = ["take_contract", "deliver", "post_contract", "withdraw_contract"]

var data: Dictionary
var state: Dictionary


# --- Anlegen, Speichern, Laden --------------------------------------------------------------------

## config: {seed, farms: [{name, control, character, shirt, figure?, person?, look?, nature?}], rounds?, goal?: {type, target}, debug?}
## figure ist die Gestalt des Kopfs, person sein Vorname aus der Liste zu dieser Gestalt, look sein
## Aussehen (looks.gd). Ohne figure entscheiden Hemd und Zufall, ohne look sieht die Gestalt aus wie gezeichnet.
## nature ist die Eigenart (traits.json), "" = keine. Als Einziges davon ändert sie die Regeln für diesen Hof.
## Liefert {ok, reason, game}.
static func create(epoch: Dictionary, config: Dictionary) -> Dictionary:
	var reason: String = check_config(epoch, config)
	if reason != "":
		return {"ok": false, "reason": reason, "game": null}
	var game := new()
	game.data = epoch
	game._setup(config)
	return {"ok": true, "reason": "", "game": game}


static func check_config(epoch: Dictionary, config: Dictionary) -> String:
	var limits: Dictionary = epoch["rules"]["game"]
	if typeof(config.get("seed")) != TYPE_INT or config["seed"] > SEED_MAX or config["seed"] < -SEED_MAX:
		return "config_seed"
	if typeof(config.get("debug", false)) != TYPE_BOOL:
		return "config_debug"
	if typeof(config.get("farms")) != TYPE_ARRAY:
		return "config_farms"
	var count: int = (config["farms"] as Array).size()
	if count < int(limits["farms_min"]) or count > int(limits["farms_max"]):
		return "config_farm_count"
	for farm: Variant in config["farms"]:
		if typeof(farm) != TYPE_DICTIONARY or typeof(farm.get("name")) != TYPE_STRING or typeof(farm.get("control")) != TYPE_STRING:
			return "config_farm"
		if typeof(farm.get("character", "")) != TYPE_STRING or typeof(farm.get("shirt", 0)) != TYPE_INT:
			return "config_farm"
		var figure: Variant = farm.get("figure", 0)
		var person: Variant = farm.get("person", "")
		if typeof(figure) != TYPE_INT or figure < 0 or figure >= Family.FIGURE_IS_FEMALE.size() or typeof(person) != TYPE_STRING:
			return "config_farm"
		if person != "" and not (farm.has("figure") and Family.names_for(epoch, Family.FIGURE_IS_FEMALE[figure]).has(person)):
			return "config_farm"
		if farm.has("look") and not (farm.has("figure") and Looks.fits(figure, farm["look"])):
			return "config_farm"
		if not Talents.is_nature(epoch, farm.get("nature", "")):
			return "config_farm"
	var rounds: Variant = config.get("rounds", limits["rounds"])
	if typeof(rounds) != TYPE_INT or rounds < int(limits["rounds_min"]) or rounds > int(limits["rounds_max"]):
		return "config_rounds"
	var goal: Variant = config.get("goal", {"type": "estate", "target": 0})
	if typeof(goal) != TYPE_DICTIONARY or not GOALS.has(goal.get("type")) or typeof(goal.get("target", 0)) != TYPE_INT:
		return "config_goal"
	if goal["type"] == "race" and int(goal.get("target", 0)) <= 0:
		return "config_goal"
	return ""


func _setup(config: Dictionary) -> void:
	var rules: Dictionary = data["rules"]
	var goal: Dictionary = config.get("goal", {"type": "estate"})
	state = {
		"format": FORMAT, "epoch": rules["id"], "data_hash": Canon.hash_of(data), "rng": Rng.seeded(config["seed"]), "public_code": 0,
		"phase": "play", "round": 0, "rounds": config.get("rounds", rules["game"]["rounds"]), "goal": {"type": goal["type"], "target": goal.get("target", 0)},
		"order": [], "turn": 0, "farms": [], "market": {}, "offers": [], "traders": [], "sales": [], "contracts": [], "weather": "", "growth": 0, "harvest_grade": 1,
		"laborers_hired": 0, "next_id": 1, "next_plot": 1, "land": Land.start(data, (config["farms"] as Array).size()), "report": [], "rumour": {}, "ranking": [], "debug": config.get("debug", false),
	}
	var r: Array = state["rng"]
	state["public_code"] = Rng.roll(r, 1000000)
	for good: String in data["goods_list"]:
		state["market"][good] = {"level": int(data["goods"][good]["season"][0]) * 100, "shock": 100}
	var count: int = (config["farms"] as Array).size()
	for f: Dictionary in config["farms"]:
		state["farms"].append(_new_farm(f, count))
	for kind: String in data["trader_list"]:
		var memory: Array = []
		memory.resize(count)
		memory.fill(0)
		state["traders"].append({"type": kind, "name": Rng.pick(r, data["traders"][kind]["names"]), "memory": memory})
	Closing.start_round(data, state)


func _new_farm(f: Dictionary, count: int) -> Dictionary:
	var start: Dictionary = data["rules"]["start"]
	var figure: int = f.get("figure", Family.figure_for(f.get("shirt", 0)))
	var farm: Dictionary = {
		"name": f["name"], "control": f["control"], "character": f.get("character", ""), "shirt": f.get("shirt", 0), "figure": figure, "look": (f.get("look", Looks.USUAL[figure]) as Dictionary).duplicate(), "alive": true, "money": start["money"],
		"people": start["people"], "hands": 0, "hands_next": 0, "days": 0, "stock": start["stock"].duplicate(), "manure": start["manure"],
		"fields": [], "meadows": [], "cows": [], "reputation": start["reputation"], "favor": start["favor"], "bust": 0, "bust_rounds": [],
		"corvee": "none", "land_year": 0, "laborers": 0, "bids": [], "blocked": [], "land_bids": [], "land_blocked": [], "lies": [], "memory": [],
		"nature": f.get("nature", ""), "traits": [], "bailiff": "", "caught": false, "bill_rent": -1, "bill_paid": 0, "distrust": 0, "tricks": {},
		"xp": 0, "xp_rest": 0, "owed": {}, "bonus_points": 0, "relearned": 0, "used": [], "armed": false, "free_harvest": false,
		"hof_xp": 0, "hof": [], "mastered": false,
		"fodder": Fodder.only_hay(), "sidelines": {}, "side_places": range(data["rules"]["sidelines"]["slots"]).map(func(_i: int) -> String: return ""), "tools": [], "work_left": Smith.no_work_left(), "buildings": Carpenter.new_buildings(data, state), "site": "",
		"stats": {"bought": 0, "spent": 0, "sold": 0, "earned": 0, "looks": 0, "near_bought": 0, "near_spent": 0, "near_sold": 0, "near_earned": 0, "tricks": 0, "caught": 0,
			"contracts_taken": 0, "contracts_done": 0, "contracts_near": 0, "contracts_failed": 0, "land_bought": 0, "land_spent": 0, "land_sold": 0, "land_earned": 0},
	}
	farm.merge(Family.start(data, state, f))
	farm["wish"] = {}
	for good: String in data["goods_list"]:
		if start["stock"].has(good):
			farm["owed"][good] = 0
			farm["wish"][good] = 0
	for id: String in data["answers"]:
		farm["tricks"][id] = 0
	farm["memory"].resize(count)
	farm["memory"].fill(0)
	for i: int in int(start["fields"]):
		var field: Dictionary = Land.add(data, state, farm, "field")
		if i < int(start["rye_fields"]):
			field["crop"] = "rye"
	for i: int in int(start["meadows"]):
		Land.add(data, state, farm, "meadow")
	var herd: Dictionary = data["species"][Cows.COW]
	var first: Dictionary = herd["start_cow"]
	for i: int in int(herd["start"]):
		# Gleiche Ausgangslage für alle: gleiche Eckwerte, nur Name und Aussehen unterscheiden sich.
		var cow: Dictionary = Cows.own(Cows.generate(data, state, first["age"], first["age"], 0, farm["cows"]), true)
		for key: String in ["weight", "milk", "health", "temper"]:
			cow[key] = first[key]
		# Die Startkühe gelten als zum üblichen Wert erworben, sonst wäre schon ihr Verkauf reiner Gewinn.
		cow["cost"] = Cows.value(data, cow, Market.FULL)
		farm["cows"].append(cow)
	return farm


func to_json() -> String:
	return Canon.to_text(state)


func state_hash() -> String:
	return Canon.hash_of(state)


## Liefert {ok, reason, game}. Ein Spielstand passt nur zu den Daten, mit denen er entstanden ist.
static func from_json(epoch: Dictionary, text: String) -> Dictionary:
	var parsed: Dictionary = Canon.parse(text)
	if not parsed["ok"] or typeof(parsed["value"]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "save_broken", "game": null}
	var loaded: Dictionary = parsed["value"]
	_upgrade(epoch, loaded)
	if not is_same(typeof(loaded.get("format")), TYPE_INT) or loaded["format"] != FORMAT:
		return {"ok": false, "reason": "save_format", "game": null}
	if typeof(loaded.get("data_hash")) != TYPE_STRING:
		return {"ok": false, "reason": "save_broken", "game": null}
	if loaded["data_hash"] != Canon.hash_of(epoch):
		return {"ok": false, "reason": "save_other_data", "game": null}
	var game := new()
	game.data = epoch
	var count: Variant = loaded.get("farms")
	if typeof(count) != TYPE_ARRAY or (count as Array).size() < 1:
		return {"ok": false, "reason": "save_broken", "game": null}
	var farms: Array = []
	for i: int in (count as Array).size():
		farms.append({"name": "", "control": ""})
	game._setup({"seed": 0, "farms": farms})
	if not StateCheck.fits(epoch, game.state, loaded) or not GOALS.has(loaded["goal"]["type"]):
		return {"ok": false, "reason": "save_broken", "game": null}
	game.state = loaded
	return {"ok": true, "reason": "", "game": game}


## Hebt einen Stand seit Nr. 3 Stufe für Stufe auf diese Fassung.
static func _upgrade(epoch: Dictionary, loaded: Dictionary) -> void:
	if Canon.hash_of(epoch) != HASH_NOW:
		return
	_upgrade_land(epoch, loaded)
	_upgrade_hof(epoch, loaded)
	_upgrade_kinds(loaded)
	# Das Pferd steht nur in den Daten, am Stand selbst ändert sich nichts.
	if is_same(loaded.get("format"), FORMAT_BEFORE_FIGURE) and is_same(loaded.get("data_hash"), HASH_BEFORE_HORSE):
		loaded["data_hash"] = HASH_BEFORE_FIGURE
	_upgrade_figure(loaded)
	_upgrade_nature(loaded)
	# heir_even_years steht auch nur in den Daten.
	if is_same(loaded.get("format"), FORMAT) and is_same(loaded.get("data_hash"), HASH_BEFORE_HEIR):
		loaded["data_hash"] = HASH_NOW


## Nr. 3 bis Nr. 5 auf den Stand von Nr. 6. Bis Nr. 4 ist beim Vogt noch nichts gezahlt: Dort geht alles beim
## Abschluss ab. Alle kennen noch keinen Landvorrat. Eine offene Bitte um Land hat noch nichts gekostet und verfällt.
## Heu lag dort in Fudern, jetzt in Bund, und gefüttert wurde nur damit.
static func _upgrade_land(epoch: Dictionary, loaded: Dictionary) -> void:
	if typeof(loaded.get("format")) != TYPE_INT or not loaded["format"] in FORMATS_BEFORE_LAND or not is_same(loaded.get("data_hash"), HASH_BEFORE_LAND):
		return
	var farms: Variant = loaded.get("farms")
	if typeof(farms) != TYPE_ARRAY or typeof(loaded.get("sales")) != TYPE_ARRAY or not (farms as Array).all(_had_land) or not _had_hay(loaded):
		return
	loaded["land"] = Land.adopted(epoch, farms)
	loaded["next_plot"] = 1
	for i: int in (farms as Array).size():
		var farm: Dictionary = farms[i]
		if not farm["alive"]:
			farm["fields"] = []
			farm["meadows"] = []
		if farm["land_bid"] != "":
			# In sales, nicht in report: Den Bericht der vorigen Runde hat der Hof schon gelesen.
			loaded["sales"].append({"to": i, "key": "NEWS_LAND_BID_VOID", "args": {}})
		farm.erase("land_bid")
		farm.merge({"bill_rent": -1, "bill_paid": 0, "land_year": 0, "land_bids": [], "land_blocked": []})
		farm["stats"].merge({"land_bought": 0, "land_spent": 0, "land_sold": 0, "land_earned": 0})
		for plot: Dictionary in farm["fields"] + farm["meadows"]:
			plot["sale"] = {}
			Land.number(loaded, plot)
	_hay_in_bundles(epoch, loaded)
	loaded["data_hash"] = HASH_BEFORE_HOF
	loaded["format"] = FORMAT_BEFORE_HOF


## Nr. 6 kennt den Baum des Hofs nicht. Er bekommt, was der jetzige Bauer an XP hat; was frühere hatten, steht nirgends mehr.
static func _upgrade_hof(epoch: Dictionary, loaded: Dictionary) -> void:
	if not is_same(loaded.get("format"), FORMAT_BEFORE_HOF) or not is_same(loaded.get("data_hash"), HASH_BEFORE_HOF):
		return
	var farms: Variant = loaded.get("farms")
	if typeof(farms) != TYPE_ARRAY or not (farms as Array).all(_had_talents):
		return
	for farm: Dictionary in farms:
		farm["hof_xp"] = farm["xp"]
		farm["hof"] = []
		farm["mastered"] = farm["traits"].any(func(own: Dictionary) -> bool: return int(epoch["talents"].get(own["id"], {}).get("row", 0)) == Talents.MASTER_ROW)
	loaded["data_hash"] = HASH_BEFORE_KINDS
	loaded["format"] = FORMAT_BEFORE_KINDS


## Bis Nr. 6 ist jedes Tier eine Kuh, im Stall wie im Angebot.
static func _upgrade_kinds(loaded: Dictionary) -> void:
	if not is_same(loaded.get("format"), FORMAT_BEFORE_KINDS) or not is_same(loaded.get("data_hash"), HASH_BEFORE_KINDS):
		return
	if typeof(loaded.get("farms")) != TYPE_ARRAY or typeof(loaded.get("offers")) != TYPE_ARRAY:
		return
	var cows: Array = loaded["offers"].map(func(o: Variant) -> Variant: return o.get("cow") if typeof(o) == TYPE_DICTIONARY else null)
	for farm: Variant in loaded["farms"]:
		if typeof(farm) != TYPE_DICTIONARY or typeof(farm.get("cows")) != TYPE_ARRAY:
			return
		cows.append_array(farm["cows"])
	if not cows.all(func(c: Variant) -> bool: return typeof(c) == TYPE_DICTIONARY):
		return
	for cow: Dictionary in cows:
		cow["kind"] = Cows.COW
	loaded["data_hash"] = HASH_BEFORE_HORSE
	loaded["format"] = FORMAT_BEFORE_FIGURE


## Bisher gehörte zu jedem Hemd eine feste Gestalt mit festem Hut und Haar. Sie bleibt, auch wenn der Kopf auf dem Papier anders heißt.
static func _upgrade_figure(loaded: Dictionary) -> void:
	if not is_same(loaded.get("format"), FORMAT_BEFORE_FIGURE) or not is_same(loaded.get("data_hash"), HASH_BEFORE_FIGURE):
		return
	var farms: Variant = loaded.get("farms")
	if typeof(farms) != TYPE_ARRAY or not (farms as Array).all(func(f: Variant) -> bool: return typeof(f) == TYPE_DICTIONARY and typeof(f.get("shirt")) == TYPE_INT and typeof(f.get("head")) == TYPE_DICTIONARY):
		return
	for farm: Dictionary in farms:
		farm["figure"] = Family.figure_for(farm["shirt"])
		farm["look"] = Looks.USUAL[farm["figure"]].duplicate()
		farm["head"]["chosen"] = false
	loaded["data_hash"] = HASH_BEFORE_NATURE
	loaded["format"] = FORMAT_BEFORE_NATURE


## Wer schon spielt, hat keine Eigenart und bekommt auch keine.
static func _upgrade_nature(loaded: Dictionary) -> void:
	if not is_same(loaded.get("format"), FORMAT_BEFORE_NATURE) or not is_same(loaded.get("data_hash"), HASH_BEFORE_NATURE):
		return
	var farms: Variant = loaded.get("farms")
	if typeof(farms) != TYPE_ARRAY or not (farms as Array).all(func(f: Variant) -> bool: return typeof(f) == TYPE_DICTIONARY):
		return
	for farm: Dictionary in farms:
		farm["nature"] = ""
	loaded["data_hash"] = HASH_BEFORE_HEIR
	loaded["format"] = FORMAT


## Hat der Hof alles, was _upgrade_hof anfasst?
static func _had_talents(farm: Variant) -> bool:
	return typeof(farm) == TYPE_DICTIONARY and typeof(farm.get("xp")) == TYPE_INT and typeof(farm.get("traits")) == TYPE_ARRAY \
		and farm["traits"].all(func(own: Variant) -> bool: return typeof(own) == TYPE_DICTIONARY and typeof(own.get("id")) == TYPE_STRING)


## Hat dieser Hof aus einem alten Stand alles, was _upgrade anfasst? Den Rest prüft StateCheck.
static func _had_land(farm: Variant) -> bool:
	return typeof(farm) == TYPE_DICTIONARY and typeof(farm.get("alive")) == TYPE_BOOL and typeof(farm.get("fields")) == TYPE_ARRAY \
		and typeof(farm.get("meadows")) == TYPE_ARRAY and (farm["fields"] + farm["meadows"]).all(func(p: Variant) -> bool: return typeof(p) == TYPE_DICTIONARY) and typeof(farm.get("stats")) == TYPE_DICTIONARY and typeof(farm.get("land_bid")) == TYPE_STRING


## Ein Fuder sind zwölf Bund. Preise je Fuder bleiben: Preisstand, Wunschpreis im Kontor und der Lohn eines Auftrags.
static func _hay_in_bundles(epoch: Dictionary, loaded: Dictionary) -> void:
	var lot: int = epoch["goods"]["hay"]["lot"]
	for farm: Dictionary in loaded["farms"]:
		farm["stock"]["hay"] *= lot
		farm["fodder"] = Fodder.only_hay()
		for cow: Dictionary in farm["cows"]:
			cow["well_fed"] = 0
	for c: Dictionary in loaded["contracts"]:
		if is_same(c.get("good"), "hay"):
			c["qty"] *= lot
			c["delivered"] *= lot
	for e: Dictionary in loaded["sales"]:
		var args: Dictionary = e["args"]
		for key: String in ["n", "rest", "qty", "d_hay"]:
			if typeof(args.get(key)) == TYPE_INT and (key == "d_hay" or is_same(args.get("good"), "GOOD_HAY")):
				args[key] *= lot
	# Der Bericht der vorigen Runde ist gelesen und nennt noch Fuder.
	loaded["report"] = []


## Hat der Stand alles, was _hay_in_bundles anfasst?
static func _had_hay(loaded: Dictionary) -> bool:
	return typeof(loaded.get("contracts")) == TYPE_ARRAY and typeof(loaded.get("report")) == TYPE_ARRAY \
		and loaded["farms"].all(func(f: Dictionary) -> bool: return typeof(f.get("stock")) == TYPE_DICTIONARY and typeof(f["stock"].get("hay")) == TYPE_INT \
			and typeof(f.get("cows")) == TYPE_ARRAY and f["cows"].all(func(c: Variant) -> bool: return typeof(c) == TYPE_DICTIONARY)) \
		and loaded["contracts"].all(func(c: Variant) -> bool: return typeof(c) == TYPE_DICTIONARY and typeof(c.get("qty")) == TYPE_INT and typeof(c.get("delivered")) == TYPE_INT) \
		and loaded["sales"].all(func(e: Variant) -> bool: return typeof(e) == TYPE_DICTIONARY and typeof(e.get("args")) == TYPE_DICTIONARY)


# --- Abfragen -------------------------------------------------------------------------------------

func view(farm_id: int) -> Dictionary:
	return View.build(data, state, farm_id)


## Verborgene Werte aller Kühe für die Fehlersuche. Leer, außer die Partie wurde mit Debug-Modus begonnen.
func hidden() -> Dictionary:
	return View.hidden(data, state)


func current_farm() -> int:
	return state["order"][state["turn"]] if state["phase"] == "play" else -1


func is_over() -> bool:
	return state["phase"] == "over"


## Alle erlaubten Züge des Hofs. Mengen und Preise stehen als Grenzen dabei:
## {type: "sell_good", good, qty_min, qty_max}, ebenso amount bei bid_cow und bid_land, price und floor bei list_cow und list_land, qty bei deliver sowie qty, price und due_in bei post_contract.
## Kühe und Gebäude stehen einzeln da; buy_cows, sell_cows und repair nehmen auch mehrere auf einmal.
func legal_moves(farm_id: int) -> Array:
	var out: Array = []
	if farm_id != current_farm():
		return out
	var farm: Dictionary = state["farms"][farm_id]
	# Solange ein Erbe offen ist, gibt es nur die Wahl.
	if farm["heir_due"]:
		return farm["kids"].map(func(k: Dictionary) -> Dictionary: return {"type": "choose_heir", "child": k["id"], "farm": farm_id})
	var tries: Array = _farm_candidates(farm, farm_id, out)
	for t: Dictionary in tries:
		t["farm"] = farm_id
		if check(t) == "":
			out.append(t)
	return out


func _farm_candidates(farm: Dictionary, farm_id: int, out: Array) -> Array:
	for id: String in data["talents"]:
		var use: Dictionary = {"type": "use_master", "talent": id, "cow": 0}
		var cows: Array = [0]
		if Talents.active_of(data, id) == "whisper":
			cows = Trade.listings(data, state, farm_id).map(func(l: Dictionary) -> int: return l["cow"]["id"])
		if Talents.active_of(data, id) != "":
			for cow_id: int in cows:
				out.append_array([use.merged({"farm": farm_id, "cow": cow_id}, true)].filter(func(m: Dictionary) -> bool: return check(m) == ""))
	for s: Dictionary in farm["suitors"]:
		for mask: int in 8:
			out.append_array([{"farm": farm_id, "type": "propose", "suitor": s["id"], "present": mask & 1 != 0, "dance": mask & 2 != 0, "brag": mask & 4 != 0}].filter(func(m: Dictionary) -> bool: return check(m) == ""))
	for good: String in farm["wish"]:
		if check({"farm": farm_id, "type": "set_wish", "good": good, "price": 0}) == "":
			out.append({"farm": farm_id, "type": "set_wish", "good": good, "price_min": 0, "price_max": WISH_MAX})
	if Fodder.check_season(_season()) == "":
		out.append_array(Fodder.moves(farm).map(func(m: Dictionary) -> Dictionary: return {"farm": farm_id}.merged(m)))
	var tries: Array = [{"type": "relearn"}, {"type": "end_turn"}, {"type": "hire_hand"}, {"type": "hire_laborer"},
		{"type": "corvee", "mode": "work"}, {"type": "corvee", "mode": "pay"}, {"type": "buy_land", "kind": "field"}, {"type": "buy_land", "kind": "meadow"}]
	for id: String in data["answers"]:
		tries.append({"type": "bailiff", "answer": id})
	for id: String in data["talents"]:
		tries.append({"type": "learn", "talent": id})
	for id: String in data["hof"]:
		tries.append({"type": "learn_hof", "talent": id})
	for id: String in data["sidelines"]:
		tries.append({"type": "buy_sideline", "sideline": id})
		tries.append({"type": "clear_sideline", "sideline": id})
	for k: Dictionary in farm["kids"]:
		tries.append({"type": "choose_heir", "child": k["id"]})
		for trade: String in Family.TRADES:
			for bribe: bool in [false, true]:
				tries.append({"type": "apprentice", "child": k["id"], "trade": trade, "bribe": bribe})
	for i: int in (farm["fields"] as Array).size():
		for crop: String in ["", "rest"] + data["crops"].keys():
			tries.append({"type": "plan_field", "field": i, "crop": crop})
	for i: int in (farm["fields"] as Array).size():
		for crop: String in data["crops"]:
			tries.append({"type": "sow", "field": i, "crop": crop})
		tries.append({"type": "harvest", "field": i})
		tries.append({"type": "manure", "field": i})
	for i: int in (farm["meadows"] as Array).size():
		tries.append({"type": "mow", "meadow": i})
	for cow: Dictionary in farm["cows"]:
		tries.append({"type": "care", "cow": cow["id"]})
		tries.append({"type": "sell_cows", "cows": [cow["id"]]})
		tries.append({"type": "unlist_cow", "cow": cow["id"]})
		if cow["revealed"]:
			var most: int = data["rules"]["cow_trade"]["price_max"]
			out.append({"farm": farm_id, "type": "list_cow", "cow": cow["id"], "told": [], "price_min": 1, "price_max": most, "floor_min": 1, "floor_max": most})
	for l: Dictionary in Trade.listings(data, state, farm_id):
		var id: int = l["cow"]["id"]
		tries.append({"type": "buy_cows", "cows": [id]})
		tries.append({"type": "look", "cow": id})
		var bid: Dictionary = {"farm": farm_id, "type": "bid_cow", "cow": id}
		if check(bid.merged({"amount": 1})) == "":
			out.append(bid.merged({"amount_min": 1, "amount_max": mini(int(l["ask"]) - 1, farm["money"])}))
	_land_candidates(farm, farm_id, tries, out)
	_town_candidates(farm, farm_id, tries, out)
	for good: String in data["goods_list"]:
		if not farm["stock"].has(good):
			continue
		if int(farm["stock"][good]) > 0:
			out.append({"farm": farm_id, "type": "sell_good", "good": good, "qty_min": 1, "qty_max": mini(farm["stock"][good], int(data["rules"]["trade"]["max_qty"]))})
		var most: int = _affordable(farm, good)
		if most > 0:
			out.append({"farm": farm_id, "type": "buy_good", "good": good, "qty_min": 1, "qty_max": most})
	return tries


func _land_candidates(farm: Dictionary, farm_id: int, tries: Array, out: Array) -> void:
	for kind: String in Land.KINDS:
		var least: int = Land.sale_min(data, kind)
		var most: int = data["rules"]["cow_trade"]["price_max"]
		for plot: Dictionary in farm[Land.KINDS[kind]]:
			tries.append({"type": "unlist_land", "plot": plot["id"]})
			var offer: Dictionary = {"farm": farm_id, "type": "list_land", "plot": plot["id"]}
			if check(offer.merged({"price": least, "floor": least})) == "":
				out.append(offer.merged({"price_min": least, "price_max": most, "floor_min": least, "floor_max": most}))
	for o: Dictionary in Land.offers(state, farm_id):
		tries.append({"type": "take_land", "plot": o["plot"]["id"]})
		var bid: Dictionary = {"farm": farm_id, "type": "bid_land", "plot": o["plot"]["id"]}
		if check(bid.merged({"amount": 1})) == "":
			out.append(bid.merged({"amount_min": 1, "amount_max": mini(int(o["plot"]["sale"]["price"]) - 1, farm["money"])}))


func _town_candidates(farm: Dictionary, farm_id: int, tries: Array, out: Array) -> void:
	for id: String in data["tools"]:
		tries.append({"type": "buy_tool", "tool": id})
	for id: String in data["buildings"]:
		tries.append({"type": "build", "building": id})
		tries.append({"type": "repair", "buildings": [id]})
	for c: Dictionary in state["contracts"]:
		tries.append({"type": "take_contract", "contract": c["id"]})
		if c["good"] == Office.COW:
			for cow: Dictionary in farm["cows"]:
				tries.append({"type": "deliver", "contract": c["id"], "qty": 1, "cow": cow["id"]})
			continue
		var bring: Dictionary = {"farm": farm_id, "type": "deliver", "contract": c["id"], "cow": 0}
		if check(bring.merged({"qty": 1})) == "":
			out.append(bring.merged({"qty_min": 1, "qty_max": mini(Office.open_qty(c), farm["stock"][c["good"]])}))
	tries.append({"type": "withdraw_contract"})
	for good: String in data["goods_list"]:
		var post: Dictionary = {"farm": farm_id, "type": "post_contract", "good": good}
		if check(post.merged({"qty": 1, "price": 1, "due_in": 0})) == "":
			out.append(post.merged({"qty_min": 1, "qty_max": data["rules"]["trade"]["max_qty"], "price_min": 1, "price_max": farm["money"], "due_in_min": 0, "due_in_max": Office.due_max(data, state, good)}))


func _affordable(farm: Dictionary, good: String) -> int:
	var lo: int = 0
	var hi: int = data["rules"]["trade"]["max_qty"]
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if int(Market.quote(data, state, good, mid, true, Market.percent(data, true))["total"]) <= int(farm["money"]):
			lo = mid
		else:
			hi = mid - 1
	return lo


# --- Züge -----------------------------------------------------------------------------------------

## Prüft und führt aus. Liefert {ok, reason, events}; bei Ablehnung bleibt der Zustand unberührt.
func apply(move: Variant) -> Dictionary:
	var reason: String = check(move)
	if reason != "":
		return {"ok": false, "reason": reason, "events": []}
	var events: Array = _execute(move)
	for farm: Dictionary in state["farms"]:
		Talents.keep_reputation(data, farm)
	return {"ok": true, "reason": "", "events": events}


static func _shape_reason(move: Variant) -> String:
	if typeof(move) != TYPE_DICTIONARY:
		return "move_shape"
	if typeof(move.get("type")) != TYPE_STRING or not MOVES.has(move["type"]):
		return "move_unknown"
	var fields: Dictionary = MOVES[move["type"]]
	if typeof(move.get("farm")) != TYPE_INT or (move as Dictionary).size() != fields.size() + 2:
		return "move_shape"
	for key: String in fields:
		if typeof(move.get(key)) != int(fields[key]):
			return "move_shape"
	return ""


## Leerer Text = erlaubt, sonst der Grundschlüssel.
func check(move: Variant) -> String:
	var shape: String = _shape_reason(move)
	if shape != "":
		return shape
	if state["phase"] != "play":
		return "game_over"
	if int(move["farm"]) != current_farm():
		return "not_your_turn"
	var type: String = move["type"]
	var farm: Dictionary = state["farms"][move["farm"]]
	# Nach einem Todesfall geht nichts, bevor der Erbe feststeht.
	if farm["heir_due"] and type != "choose_heir":
		return "heir_first"
	if COW_TRADE.has(type):
		return Trade.check(data, state, move)
	if LAND_TRADE.has(type):
		return Land.check_trade(data, state, move)
	if CONTRACTS.has(type):
		return Office.check(data, state, move)
	match type:
		"sow", "harvest", "manure":
			return _check_field(move, farm)
		"mow":
			return _check_mow(move, farm)
		"care":
			return _check_care(move, farm)
		"corvee":
			return _check_corvee(move, farm)
		"buy_good", "sell_good":
			return _check_trade(move, farm)
		"hire_hand", "hire_laborer":
			return _check_hire(type, farm)
		"buy_land":
			return Land.check(data, state, farm, move["kind"])
		"bailiff":
			return Bailiff.check(data, state, move, _season())
		"buy_tool":
			return Smith.check(data, farm, move["tool"])
		"learn":
			return Talents.check_learn(data, farm, move["talent"])
		"learn_hof":
			return Talents.check_learn_hof(data, farm, move["talent"])
		"propose":
			return Family.check_propose(data, farm, move["suitor"], move["present"], move["dance"])
		"apprentice":
			return Family.check_apprentice(data, state, farm, move["child"], move["trade"], move["bribe"])
		"choose_heir":
			return Family.check_heir(farm, move["child"])
		"plan_field":
			if int(move["field"]) < 0 or int(move["field"]) >= (farm["fields"] as Array).size():
				return "no_such_field"
			return "" if move["crop"] in ["", "rest"] or data["crops"].has(move["crop"]) else "no_such_crop"
		"buy_sideline":
			return Sidelines.check_buy(data, farm, move["sideline"])
		"clear_sideline":
			return Sidelines.check_clear(farm, move["sideline"])
		"set_wish":
			if not farm["wish"].has(move["good"]):
				return "no_such_good"
			return "" if int(move["price"]) >= 0 and int(move["price"]) <= WISH_MAX else "bad_quantity"
		"feed":
			return Fodder.check(farm, {"rye": move["rye"], "oats": move["oats"]}, _season())
		"relearn":
			return Talents.check_relearn(data, farm)
		"use_master":
			return _check_master(move, farm)
		"build":
			return Carpenter.check_build(data, farm, move["building"])
		"repair":
			return Carpenter.check_repair(data, farm, move["buildings"])
	return ""


func _season() -> int:
	return Closing.season(state)


func _need_days(farm: Dictionary, days: int) -> String:
	return "" if int(farm["days"]) >= days else "no_days"


func _check_master(move: Dictionary, farm: Dictionary) -> String:
	var reason: String = Talents.check_ready(data, farm, move["talent"], _season())
	if reason != "":
		return reason
	if Talents.active_of(data, move["talent"]) != "whisper":
		return "" if int(move["cow"]) == 0 else "move_shape"
	return "no_such_cow" if Trade.listing(data, state, move["farm"], move["cow"]).is_empty() else ""


func _check_field(move: Dictionary, farm: Dictionary) -> String:
	if int(move["field"]) < 0 or int(move["field"]) >= (farm["fields"] as Array).size():
		return "no_such_field"
	var field: Dictionary = farm["fields"][move["field"]]
	match move["type"]:
		"sow":
			if not data["crops"].has(move["crop"]):
				return "no_such_crop"
			var crop: Dictionary = data["crops"][move["crop"]]
			if int(crop["sow_season"]) != _season():
				return "wrong_season"
			if field["crop"] != "":
				return "field_taken"
			if int(farm["stock"][crop["good"]]) < Talents.seed_need(data, farm, crop):
				return "no_seed"
			return _need_days(farm, Smith.days(data, farm, "sow"))
		"harvest":
			if _season() != Closing.SUMMER:
				return "wrong_season"
			if field["crop"] == "":
				return "field_empty"
			if field["harvested"]:
				return "already_done"
			return _need_days(farm, Smith.days(data, farm, "harvest"))
	if field["manured"]:
		return "already_done"
	if int(farm["manure"]) < int(data["rules"]["field"]["manure_per_field"]):
		return "no_manure"
	return _need_days(farm, Smith.days(data, farm, "manure"))


func _check_mow(move: Dictionary, farm: Dictionary) -> String:
	if _season() != Closing.SUMMER:
		return "wrong_season"
	if int(move["meadow"]) < 0 or int(move["meadow"]) >= (farm["meadows"] as Array).size():
		return "no_such_meadow"
	if farm["meadows"][move["meadow"]]["mowed"]:
		return "already_done"
	return _need_days(farm, Smith.days(data, farm, "mow"))


func _check_care(move: Dictionary, farm: Dictionary) -> String:
	var cow: Dictionary = Trade.own_cow(farm, move["cow"])
	if cow.is_empty():
		return "no_such_cow"
	if cow["cared"] or not Cows.is_adult(data, cow):
		return "already_done"
	return _need_days(farm, Cows.care_days(data, cow))


func _check_corvee(move: Dictionary, farm: Dictionary) -> String:
	if farm["corvee"] == "none":
		return "wrong_season"
	if farm["corvee"] != "open":
		return "already_done"
	if move["mode"] == "work":
		return _need_days(farm, data["rules"]["lord"]["corvee_days"][_season()])
	if move["mode"] == "pay":
		return "" if int(farm["money"]) >= Closing.corvee_fee(data, state, farm) else "no_money"
	return "move_shape"


func _check_trade(move: Dictionary, farm: Dictionary) -> String:
	if not (farm["stock"] as Dictionary).has(move["good"]):
		return "no_such_good"
	var qty: int = move["qty"]
	if qty < 1 or qty > int(data["rules"]["trade"]["max_qty"]):
		return "bad_quantity"
	if move["type"] == "sell_good":
		return "" if int(farm["stock"][move["good"]]) >= qty else "no_stock"
	var cost: int = Market.quote(data, state, move["good"], qty, true, Market.percent(data, true))["total"]
	return "" if int(farm["money"]) >= cost else "no_money"


func _check_hire(type: String, farm: Dictionary) -> String:
	var labor: Dictionary = data["rules"]["labor"]
	if type == "hire_laborer":
		if int(labor["day_price"][_season()]) == 0:
			return "wrong_season"
		if int(farm["laborers"]) >= int(labor["laborers_max"]):
			return "nobody_left"
		return "" if int(farm["money"]) >= Closing.day_price(data, state) else "no_money"
	if _season() != Closing.AUTUMN:
		return "wrong_season"
	if int(farm["reputation"]) < int(labor["hand_reputation_min"]):
		return "bad_reputation"
	return "" if int(farm["hands_next"]) < int(labor["hands_max"]) else "nobody_left"


# --- Ausführen (nur nach check) -------------------------------------------------------------------

func _execute(move: Dictionary) -> Array:
	var farm: Dictionary = state["farms"][move["farm"]]
	var work: Dictionary = data["rules"]["work"]
	if COW_TRADE.has(move["type"]):
		return Trade.execute(data, state, move)
	if LAND_TRADE.has(move["type"]):
		return Land.trade(data, state, move)
	if CONTRACTS.has(move["type"]):
		return Office.execute(data, state, move)
	match move["type"]:
		"sow":
			var crop: Dictionary = data["crops"][move["crop"]]
			Smith.spend(data, farm, "sow")
			farm["stock"][crop["good"]] -= Talents.seed_need(data, farm, crop)
			farm["fields"][move["field"]]["crop"] = move["crop"]
		"harvest":
			Smith.spend(data, farm, "harvest")
			farm["fields"][move["field"]]["harvested"] = true
		"manure":
			var field: Dictionary = farm["fields"][move["field"]]
			Smith.spend(data, farm, "manure")
			farm["manure"] -= int(data["rules"]["field"]["manure_per_field"])
			field["manured"] = true
			field["soil"] = mini(int(data["rules"]["field"]["soil_max"]), int(field["soil"]) + int(data["rules"]["field"]["manure_gain"]) + Talents.effect(data, farm, "manure_gain"))
		"mow":
			Smith.spend(data, farm, "mow")
			farm["meadows"][move["meadow"]]["mowed"] = true
		"care":
			var cow: Dictionary = Trade.own_cow(farm, move["cow"])
			farm["days"] -= Cows.care_days(data, cow)
			cow["cared"] = true
		"corvee":
			farm["corvee"] = move["mode"]
			if move["mode"] == "pay":
				farm["money"] -= Closing.corvee_fee(data, state, farm)
			else:
				farm["days"] -= int(data["rules"]["lord"]["corvee_days"][_season()])
				farm["favor"] = mini(100, int(farm["favor"]) + int(data["rules"]["lord"]["favor_corvee"]))
		"buy_good", "sell_good":
			return _trade(move, farm)
		"hire_hand":
			farm["hands_next"] += 1
		"hire_laborer":
			farm["money"] -= Closing.day_price(data, state)
			farm["days"] += int(work["laborer_days"])
			farm["laborers"] += 1
			state["laborers_hired"] += 1
		"buy_land":
			return Land.buy(data, state, farm, move["kind"])
		"bailiff":
			return Bailiff.execute(data, state, move)
		"buy_tool":
			return Smith.execute(data, farm, move["tool"])
		"learn":
			var events: Array = Talents.learn(data, farm, move["talent"])
			# Frühaufsteher gilt schon ab der laufenden Runde.
			for e: Dictionary in data["traits"][move["talent"]]["effects"]:
				if e["on"] == "days":
					farm["days"] += int(e["value"])
			return events
		"learn_hof":
			return Talents.learn_hof(data, farm, move["talent"])
		"relearn":
			# Nur was das Gelernte brachte. Den Tag, den eine Eigenart kostet, gibt es dafür nicht zurück.
			farm["days"] = maxi(0, int(farm["days"]) - Talents.sum_of(data, farm["traits"], "days"))
			return Talents.relearn(data, farm)
		"use_master":
			return _use_master(move, farm)
		"propose":
			return Family.propose(data, state, move["farm"], move["suitor"], move["present"], move["dance"], move["brag"])
		"apprentice":
			return Family.apprentice(data, state, move["farm"], move["child"], move["trade"], move["bribe"])
		"choose_heir":
			var points: int = Talents.effect(data, farm, "heir_points")
			var chosen: Array = Family.inherit(data, state, move["farm"], move["child"], points)
			# Vor der Wahl ging kein Zug, die Tage lassen sich also neu zählen.
			farm["days"] = Closing.days_of(data, state, farm)
			return chosen
		"plan_field":
			farm["fields"][move["field"]]["plan"] = move["crop"]
		"buy_sideline":
			return Sidelines.buy(data, state, farm, move["sideline"])
		"clear_sideline":
			return Sidelines.clear(farm, move["sideline"])
		"set_wish":
			farm["wish"][move["good"]] = move["price"]
		"feed":
			return Fodder.choose(farm, {"rye": move["rye"], "oats": move["oats"]})
		"build":
			return Carpenter.build(data, farm, move["building"])
		"repair":
			return Carpenter.repair(data, state, farm, move["buildings"])
		"end_turn":
			_end_turn()
	return []


func _use_master(move: Dictionary, farm: Dictionary) -> Array:
	farm["used"].append(move["talent"])
	match Talents.active_of(data, move["talent"]):
		"free_harvest":
			farm["free_harvest"] = true
		"handshake":
			farm["armed"] = true
		"whisper":
			Trade.whisper(Trade.listing(data, state, move["farm"], move["cow"]))
	return [_event("MASTER_USED", {"name": "TRAIT_" + str(move["talent"]).to_upper()})]


static func _event(key: String, args: Dictionary = {}) -> Dictionary:
	return {"key": key, "args": args}


func _trade(move: Dictionary, farm: Dictionary) -> Array:
	var buying: bool = move["type"] == "buy_good"
	var percent: int = Market.percent(data, buying) + (0 if buying else Family.sell_bonus(data, farm))
	var q: Dictionary = Market.quote(data, state, move["good"], move["qty"], buying, percent)
	state["market"][move["good"]]["level"] = q["level"]
	farm["stock"][move["good"]] += int(move["qty"]) if buying else -int(move["qty"])
	farm["money"] += -int(q["total"]) if buying else int(q["total"])
	if buying:
		Talents.bought(farm, move["good"], q["total"])
	else:
		Talents.sold(data, farm, move["good"], q["total"])
	return [_event("GOOD_BOUGHT" if buying else "GOOD_SOLD", {"good": "GOOD_" + str(move["good"]).to_upper(), "unit": "UNIT_" + str(move["good"]).to_upper(), "n": move["qty"], "money": q["total"]})]


## Was die erwachsenen Kinder zu Hause tun, nachdem der Hof selbst fertig ist. Sie nehmen dessen Arbeitstage und
## dieselben Züge wie ein Mensch; was nicht geht, bleibt liegen. Zu lesen ist es im nächsten Bericht.
func _help(farm_id: int) -> void:
	var farm: Dictionary = state["farms"][farm_id]
	if not farm["alive"] or farm["heir_due"]:
		return
	var jobs: Array = Family.helpers(data, state, farm)
	var done: Array = []
	var was: Dictionary = {}
	var cared: int = 0
	var sown: int = 0
	var reaped: int = 0
	if jobs.has("official") and farm["corvee"] == "open":
		was = _purse(farm)
		for mode: String in ["work", "pay"]:
			if _try({"farm": farm_id, "type": "corvee", "mode": mode}, done) == 1:
				_chore(farm_id, "CHORE_CORVEE", 1, was)
	was = _purse(farm)
	if jobs.has(Family.HOME):
		for cow: Dictionary in farm["cows"]:
			cared += _try({"farm": farm_id, "type": "care", "cow": cow["id"]}, done)
	_chore(farm_id, "CHORE_CARED", cared, was)
	was = _purse(farm)
	if jobs.has("smith"):
		for i: int in (farm["fields"] as Array).size():
			reaped += _try({"farm": farm_id, "type": "harvest", "field": i}, done)
			var crop: String = planned(farm, i)
			if crop != "":
				sown += _try({"farm": farm_id, "type": "sow", "field": i, "crop": crop}, done)
	_chore(farm_id, "CHORE_FIELDS", sown + reaped, was)
	was = _purse(farm)
	var mended: int = 0
	if jobs.has("carpenter"):
		for id: String in data["buildings"]:
			# Der Grundzins bleibt liegen, soweit der Vogt ihn noch nicht hat.
			var held: int = Bailiff.rent(data, farm)
			if _season() == Closing.AUTUMN and farm["bailiff"] != "":
				held = int(Bailiff.bill(data, farm, farm["bailiff"], farm["caught"])["total"]) - int(farm["bill_paid"])
			var price: int = data["condition_list"][farm["buildings"][id]["condition"]]["price"]
			if price == 0 or int(farm["money"]) - price >= held:
				mended += _try({"farm": farm_id, "type": "repair", "buildings": [id]}, done)
	_chore(farm_id, "CHORE_REPAIRED", mended, was)
	if jobs.has("office"):
		for good: String in data["goods_list"]:
			if not farm["wish"].has(good):
				continue
			var spare: int = mini(_spare_stock(farm, good), int(data["rules"]["trade"]["max_qty"]))
			if int(farm["wish"][good]) > 0 and spare > 0 and int(data["goods"][good]["base"]) * int(state["market"][good]["level"]) / Market.FULL >= int(farm["wish"][good]):
				was = _purse(farm)
				if _try({"farm": farm_id, "type": "sell_good", "good": good, "qty": spare}, done) == 1:
					_chore(farm_id, "CHORE_SOLD", spare, was, {"good": "GOOD_" + good.to_upper(), "unit": "UNIT_" + good.to_upper()})


func _purse(farm: Dictionary) -> Dictionary:
	return {"money": farm["money"], "stock": farm["stock"].duplicate()}


## Eine Meldung im Bericht. Sie führt mit, was sich an Geld und Vorräten geändert hat, mit Vorzeichen.
func _chore(farm_id: int, key: String, n: int, was: Dictionary, extra: Dictionary = {}) -> void:
	if n <= 0:
		return
	var farm: Dictionary = state["farms"][farm_id]
	var args: Dictionary = {"n": n, "money": int(farm["money"]) - int(was["money"])}
	for good: String in farm["stock"]:
		args["d_" + good] = int(farm["stock"][good]) - int(was["stock"].get(good, 0))
	args.merge(extra)
	state["sales"].append({"to": farm_id, "key": key, "args": args})


func _try(move: Dictionary, events: Array) -> int:
	if check(move) != "":
		return 0
	events.append_array(_execute(move))
	return 1


## Was der Kontorist verkaufen darf: nicht, was bis zur Ernte gegessen, gesät oder im Winter verfüttert wird.
func _spare_stock(farm: Dictionary, good: String) -> int:
	var keep: int = 0
	if good == "rye":
		keep = Reserve.food(data, state, farm, range(4)) + Reserve.sowing_need(data, state, farm, "rye") + Reserve.fodder(data, state, farm, "rye")
	elif good == "oats":
		keep = Reserve.view(data, state, farm)["oats"].values().reduce(func(a: int, b: int) -> int: return a + b, 0)
	elif good == "hay":
		keep = Reserve.fodder(data, state, farm, "hay")
	return maxi(0, int(farm["stock"][good]) - keep)


## Was auf dem Feld nach Plan jetzt zu säen ist, "" = nichts. Ohne eigenen Plan dreht sich die Dreifelderwirtschaft:
## je Erntejahr ein Drittel Roggen (im Herbst davor), ein Drittel Hafer (im Frühling) und ein Drittel Brache.
func planned(farm: Dictionary, i: int) -> String:
	var crop: String = Reserve.rotation(farm, i, int(state["round"]))
	if not data["crops"].has(crop) or int(data["crops"][crop]["sow_season"]) != _season():
		return ""
	return crop


func _end_turn() -> void:
	_help(current_farm())
	state["turn"] += 1
	if int(state["turn"]) < (state["order"] as Array).size():
		return
	Closing.close_round(data, state)
	if state["phase"] == "play":
		state["round"] += 1
		Closing.start_round(data, state)
