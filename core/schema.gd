extends RefCounted
## Bauplan der Epochendaten und seine Prüfung. Fehler kommen als {key, args} mit genauem Pfad zurück.
##
## Kurzschreibweise: "int:0:100" Ganzzahl in Grenzen, "text", "id" (klein, a-z 0-9 _), "bool",
## "pair:0:100" zwei aufsteigende Ganzzahlen, "seasons:0:100" vier Ganzzahlen (Frühling bis Winter),
## "ints:0:100" beliebig viele, "texts" nicht leere Textliste, "string" auch leerer Text, {"*": …} freie Schlüssel gleicher Bauart,
## [Bauplan] Liste gleicher Einträge, auch leer.

const Chance := preload("res://core/chance.gd")
const Cows := preload("res://core/cows.gd")
const Smith := preload("res://core/smith.gd")
const Talents := preload("res://core/talents.gd")
const Land := preload("res://core/land.gd")

## Was ein Ausbau bewirken kann. Bei reputation zählen Punkte, sonst Prozent des Üblichen.
const BUILDING_EFFECTS: Array[String] = ["milk", "ill", "harvest", "spoil", "reputation"]

const RULES: Dictionary = {
	"id": "id",
	"start": {"money": "int:0:100000", "people": "int:1:10", "fields": "int:1:30", "meadows": "int:1:30", "rye_fields": "int:0:30",
		"stock": {"*": "int:0:10000"}, "soil": "int:0:100", "manure": "int:0:1000", "reputation": "int:0:100", "favor": "int:0:100"},
	"game": {"rounds": "int:4:400", "rounds_min": "int:1:400", "rounds_max": "int:4:400", "farms_min": "int:2:8", "farms_max": "int:2:8"},
	"work": {"days_per_person": "int:1:90", "hand_days": "int:1:90", "sow": "int:0:30", "harvest": "int:0:30", "mow": "int:0:30", "care": "int:0:30",
		"manure": "int:0:30", "look": "int:0:30", "laborer_days": "int:1:30"},
	"labor": {"hand_wage": "int:0:10000", "wage_reputation_percent": "int:0:100", "hands_max": "int:0:20", "hand_reputation_min": "int:0:100",
		"day_price": "seasons:0:10000", "day_step_percent": "int:0:100", "laborers_max": "int:0:50"},
	"field": {"soil_min": "int:0:100", "soil_max": "int:1:200", "soil_offset": "int:0:200", "rest_gain": "int:0:100", "crop_loss": "int:0:100",
		"manure_per_field": "int:1:100", "manure_gain": "int:0:100", "hay_per_meadow": "int:0:1000"},
	"fodder": {"hay_per_grain": "int:1:100", "milk_percent": "int:0:100", "health": "int:0:100"},
	"food": {"per_person": "int:0:100", "goods": "texts", "emergency_percent": "int:100:1000"},
	"cow": {"calf_quirk_percent": "int:0:100", "calf_value_percent": "int:0:100",
		"milk_peak_years": "int:1:30", "milk_drop_per_year": "int:0:100", "milk_season": "seasons:0:100", "old_years": "int:1:40", "old_health_drop": "int:0:100",
		"calving_max_years": "int:1:40", "calving_min_health": "int:0:100",
		"health": {"cared": "int:0:100", "neglected": "int:0:100", "hungry": "int:0:100", "ill": "int:0:100", "weak_below": "int:0:100",
			"weak_death_percent": "int:0:100", "ancient_years": "int:1:60", "ancient_death_percent": "int:0:100"}},
	"look": {"age": "int:1:100", "milk": "int:1:9000", "health": "int:1:100", "temper": "int:1:100"},
	"cattle_market": {"offers_percent": "seasons:0:1000", "traders": "seasons:1:50", "said_percent": "int:0:100", "floor_max_percent": "int:1:100", "age": "pair:0:80"},
	"trade": {"sell_percent": "int:1:100", "buy_percent": "int:100:300", "max_qty": "int:1:100000"},
	"cow_trade": {"sell_percent": "int:1:100", "insult_percent": "int:0:100", "price_max": "int:1:1000000", "span": {"age": "int:1:100", "milk": "int:1:9000", "health": "int:1:100"},
		"reputation_per_percent": "int:1:100", "memory_per_percent": "int:1:100", "insult_memory": "int:0:100", "deal_memory": "int:0:100",
		"lie_found_percent": "int:0:100", "lie_memory": "int:0:100", "lie_reputation": "int:0:100"},
	"lord": {"tithe_divisor": "int:2:100", "rent_per_plot": "int:0:10000", "corvee_days": "seasons:0:60", "corvee_day_price": "int:0:1000", "corvee_skip_percent": "int:100:1000",
		"favor_skip": "int:0:100", "favor_corvee": "int:0:100", "favor_paid": "int:0:100", "favor_unpaid": "int:0:100"},
	"land": {"field": {"per_farm": "int:0:20", "price": "int:0:100000", "max": "int:1:30"}, "meadow": {"per_farm": "int:0:20", "price": "int:0:100000", "max": "int:1:30"},
		"scarce_percent": "int:0:1000", "favor_from": "int:0:99", "favor_discount_percent": "int:0:90", "per_year": "int:0:20", "sale_min_percent": "int:0:100"},
	"bailiff": {"min": "int:0:100", "max": "int:0:100", "distrust_fades": "int:0:100", "favor_caught": "int:0:100",
		"influences": [{"source": "id", "when": "string", "per": "int:1:100", "value": "int:-100:100", "answers": "list"}]},
	"buildings": {"wear_rounds": "pair:1:400", "storm_weather": "list", "storm_percent": "int:0:100"},
	"contracts": {"notices": "int:0:20", "held_max": "int:0:20", "premium": "pair:1:1000", "reputation_done": "int:0:100", "reputation_failed": "int:0:100", "own_due_max": "int:0:40", "own_value_min": "int:0:100000"},
	"bankruptcy": {"family_money": "int:0:100000", "reputation": "int:0:100", "emergency_sale_percent": "int:1:100", "seizure_percent": "int:1:100"},
	"takeover": {"min_percent": "int:0:200", "reputation": "int:0:100", "favor": "int:0:100", "haul_days": "int:0:30"},
	"rumour": {"shock_percent": "int:0:90", "true_percent": "int:0:100"},
	"score": {"stock_percent": "int:0:100", "plot_value": "int:0:100000", "reputation_value": "int:0:10000", "breeder_cows": "int:1:100"},
	"talents": {"first_level_xp": "int:1:10000", "level_step": "int:0:1000", "talent_max": "int:1:10", "row_points": "ints:0:100", "goods_per_xp": "int:1:100000",
		"cattle_per_xp": "int:1:100000", "contract_xp": "int:0:1000", "bailiff_xp": "int:0:1000", "minigame_xp": "pair:0:1000", "relearn_price": "int:0:100000"},
	"hof": {"first": "int:1:10000", "step": "int:0:1000", "rows": "ints:0:100"},
	"family": {"head_age": "pair:16:90", "old_years": "int:1:120", "cough_percent": "int:0:100", "cough_old_percent": "int:0:100", "bed_percent": "int:0:100", "death_percent": "int:0:100", "birth_percent": "int:0:100", "child_food_percent": "int:0:100", "chance_min": "int:0:100", "chance_max": "int:0:100", "brag_found_percent": "int:0:100", "bribe_found_percent": "int:0:100", "lead_discount": "int:0:100", "apprentice_base": "int:0:100", "children_max": "int:0:100", "heir_even_years": "int:0:100", "suitors": "int:0:100", "house_value": "int:0:100", "reputation_value": "int:0:100", "present_value": "int:0:100", "dance_days": "int:0:100", "dance_value": "int:0:100", "brag_value": "int:0:100", "brag_reputation": "int:0:100", "rejected_reputation": "int:0:100", "gift_bonus": "int:0:100", "bribe_value": "int:0:100", "bribe_reputation": "int:0:100", "closed_rounds": "int:0:100", "lead_days": "int:0:100", "lead_sell": "int:0:100", "lead_bailiff": "int:0:100", "lead_favor": "int:0:100", "adult_rounds": "int:1:400", "apprentice_from": "int:1:400", "apprentice_rounds": "int:1:400", "reputation_step": "int:1:100", "present_price": "int:0:100000", "apprentice_price": "int:0:100000", "bribe_price": "int:0:100000"},
	"sidelines": {"slots": "int:0:20"},
	"shirt": {"per_plot": "int:0:100", "per_cow": "int:0:100", "steps": "ints:0:10000"},
}

## goods.lot: so viele Stück gelten für base und impact. Höchstens 30, sonst sprengt Market.quote bei den größten erlaubten Werten 64 Bit.
const LISTS: Dictionary = {
	"goods": {"id": "id", "base": "int:1:100000", "impact": "int:0:5000", "lot": "int:1:30", "recover": "int:1:100", "level_min": "int:100:10000", "level_max": "int:10000:100000",
		"season": "seasons:10:1000", "harvest": "ints:10:1000", "spoil_percent": "int:0:100"},
	"crops": {"id": "id", "good": "id", "sow_season": "int:0:3", "seed": "int:1:1000", "yield_tenths": "ints:0:1000"},
	"species": {"id": "id", "unit": "int:1:16", "adult_age": "int:1:40", "young_weight": "int:1:200", "adult_weight": "int:1:900", "meat_per_10kg": "int:0:1000", "perf_value_permille": "int:0:100000",
		"useful_years": "int:1:30", "horizon_max": "int:1:30", "feed_good": "id", "feed_adult": "int:1:1000", "feed_young": "int:0:1000", "young_price": "int:0:10000", "birth_percent": "seasons:0:100",
		"litter": "pair:1:6", "ill_percent": "int:0:100", "herd_illness": "bool", "raise_percent": "int:0:100", "byre2_price": "int:0:100000", "start": "int:1:40",
		"start_cow": {"age": "int:1:60", "weight": "int:1:900", "milk": "int:0:9000", "health": "int:1:100", "temper": "int:0:100"}},
	"breeds": {"id": "id", "weight_in_herd": "int:1:1000", "colors": "texts", "weight": "pair:50:900", "milk": "pair:0:9000", "health": "pair:1:100", "temper": "pair:0:100"},
	"quirks": {"id": "id", "weight": "int:1:1000", "defect": "bool", "hint": "id", "find_percent": "int:0:100", "value_percent": "int:10:300", "milk_percent": "int:0:300",
		"hay_percent": "int:0:500", "care_extra": "int:0:10", "trouble_percent": "seasons:0:100", "reputation": "int:-50:50", "favor": "int:-50:50"},
	"traders": {"id": "id", "names": "texts", "honesty": "int:0:100", "ask": "pair:50:400", "floor": "pair:10:200", "quirk_load": "int:0:100"},
	"weather": {"id": "id", "season": "int:0:3", "weight": "int:1:1000", "growth": "int:-3:3", "hay_percent": "int:0:300", "feed_percent": "int:10:300"},
	"characters": {"id": "id", "looks": "bool", "trust_claims": "int:0:100", "margin": "int:-100:90", "trade_cows": "bool", "flip": "bool", "herd": "int:0:30", "max_buys": "int:0:10",
		"bid_percent": "int:10:100", "ask_percent": "int:1:400", "floor_percent": "int:1:400", "conceal": "bool", "hold_grain": "int:0:100", "rest_fields": "bool",
		"talents": "list", "hof_talents": "list", "sidelines": "list", "cheat": "int:0:100", "cheat_from": "int:0:100", "hands": "int:0:10", "reserve": "int:0:100000", "land": "id", "profit": "int:0:1000", "risk": "int:0:1000", "cow_love": "int:0:100000", "whim": "int:0:100000",
		"wish": {"*": "int:-1000000:1000000"}, "repair_from": "int:1:10", "contracts": "int:0:20", "contract_bet": "bool", "contract_goods": "list", "posts": "int:0:1000",
		"omens": {"colors": "list", "rounds_mod": "int:0:40", "weather": "list"}},
	"answers": {"id": "id", "base": "int:0:100", "cut_percent": "int:0:100", "fine_percent": "int:0:1000", "cost": "int:0:10000", "needs_cow": "bool", "distrust": "int:0:100"},
	"tools": {"id": "id", "price": "int:0:100000", "work": "id", "days": "int:0:30", "batch": "int:1:30"},
	"buildings": {"id": "id", "goods": "list", "levels": [{"price": "int:0:100000", "days": "int:0:90", "effects": [{"on": "id", "value": "int:0:1000"}]}]},
	"conditions": {"id": "id", "days": "int:0:90", "price": "int:0:100000", "milk_percent": "int:0:100", "spoil_permille": "int:0:1000", "reputation": "int:-100:0"},
	"contracts": {"id": "id", "good": "id", "weight": "seasons:0:1000", "qty": "pair:1:10000", "due": "pair:0:40", "max_years": "pair:0:30"},
	"talents": {"id": "id", "tree": "id", "row": "int:1:4", "col": "int:0:1", "effects": [{"on": "id", "value": "int:-100:100"}]},
	"hof": {"id": "id", "row": "int:1:3", "col": "int:0:3", "effects": [{"on": "id", "value": "int:-1000:1000"}]},
	"suitors": {"id": "id", "tier": "int:0:9", "weight": "int:1:1000", "chance": "int:0:100", "money": "int:0:100000", "cows": "int:0:10", "calves": "int:0:10", "fields": "int:0:10", "days": "int:0:30"},
	"sidelines": {"id": "id", "price": "int:0:100000", "income": "seasons:0:100000", "grain": "seasons:0:1000", "by_weather": {"*": "int:0:100000"}, "fox_percent": "int:0:100",
		"bonus_with": "string", "bonus": "int:0:100000", "after_rounds": "int:0:400", "needs_retired": "bool",
		"upkeep": "int:0:100000", "days_off": "int:0:90", "birth_percent": "int:0:100"},
	"traits": {"id": "id", "kind": "id", "effects": [{"on": "id", "answers": "list", "value": "int:-100:100"}]},
}
## Diese Listen dürfen leer sein.
const OPTIONAL: Array[String] = ["sidelines", "talents", "hof", "traits", "tools", "buildings", "contracts"]
## Woher ein Einfluss auf eine Chance kommen kann. Skills, Talente und Perks stehen in traits.
const SOURCES: Array[String] = ["reputation", "distrust", "repeat", "situation"]
const SITUATIONS: Array[String] = ["harvest_0", "harvest_1", "harvest_2"]

const NAMES: Dictionary = {"cows": "texts", "farms": "texts", "people_f": "texts", "people_m": "texts"}
const FIXED_GOODS: Array[String] = ["rye", "oats", "hay", "milk", "cattle"]
const ASPECTS: Array[String] = ["age", "milk", "health", "temper"]


## raw: {"rules": Dictionary, "goods": Array, …}. Liefert eine Fehlerliste, leer = in Ordnung.
static func check(raw: Dictionary) -> Array:
	var errors: Array = []
	_check(raw.get("rules"), RULES, "rules", errors)
	_check(raw.get("names"), NAMES, "names", errors)
	for part: String in LISTS:
		var list: Variant = raw.get(part)
		if typeof(list) != TYPE_ARRAY or ((list as Array).is_empty() and not OPTIONAL.has(part)):
			_err(errors, "DATA_ERR_LIST", part)
			continue
		var ids: Dictionary = {}
		for i: int in (list as Array).size():
			var path: String = "%s[%d]" % [part, i]
			_check(list[i], LISTS[part], path, errors)
			if typeof(list[i]) == TYPE_DICTIONARY and typeof(list[i].get("id")) == TYPE_STRING:
				if ids.has(list[i]["id"]):
					_err(errors, "DATA_ERR_DOUBLE", path, {"id": list[i]["id"]})
				ids[list[i]["id"]] = true
	if errors.is_empty():
		_check_links(raw, errors)
	return errors


static func _err(errors: Array, key: String, path: String, extra: Dictionary = {}) -> void:
	var args: Dictionary = {"path": path}
	args.merge(extra)
	errors.append({"key": key, "args": args})


static func _check(value: Variant, spec: Variant, path: String, errors: Array) -> void:
	if typeof(spec) == TYPE_DICTIONARY:
		if typeof(value) != TYPE_DICTIONARY:
			_err(errors, "DATA_ERR_OBJECT", path)
			return
		if spec.has("*"):
			for key: Variant in value:
				_check(value[key], spec["*"], "%s.%s" % [path, key], errors)
			return
		for key: String in spec:
			if value.has(key):
				_check(value[key], spec[key], "%s.%s" % [path, key], errors)
			else:
				_err(errors, "DATA_ERR_MISSING", "%s.%s" % [path, key])
		for key: Variant in value:
			if not spec.has(key):
				_err(errors, "DATA_ERR_UNKNOWN", "%s.%s" % [path, key])
		return
	if typeof(spec) == TYPE_ARRAY:
		if typeof(value) != TYPE_ARRAY:
			_err(errors, "DATA_ERR_LIST", path)
			return
		for i: int in (value as Array).size():
			_check(value[i], spec[0], "%s[%d]" % [path, i], errors)
		return
	var parts: PackedStringArray = (spec as String).split(":")
	var lo: int = int(parts[1]) if parts.size() > 1 else 0
	var hi: int = int(parts[2]) if parts.size() > 2 else 0
	match parts[0]:
		"int":
			_check_int(value, lo, hi, path, errors)
		"bool":
			if typeof(value) != TYPE_BOOL:
				_err(errors, "DATA_ERR_BOOL", path, {"found": str(value)})
		"string":
			if typeof(value) != TYPE_STRING:
				_err(errors, "DATA_ERR_TEXT", path, {"found": str(value)})
		"text":
			if typeof(value) != TYPE_STRING or value == "":
				_err(errors, "DATA_ERR_TEXT", path, {"found": str(value)})
		"id":
			if typeof(value) != TYPE_STRING or not _is_id(value):
				_err(errors, "DATA_ERR_ID", path, {"found": str(value)})
		"texts", "list":
			if typeof(value) != TYPE_ARRAY or (parts[0] == "texts" and (value as Array).is_empty()):
				_err(errors, "DATA_ERR_LIST", path)
				return
			for i: int in (value as Array).size():
				if typeof(value[i]) != TYPE_STRING or value[i] == "":
					_err(errors, "DATA_ERR_TEXT", "%s[%d]" % [path, i], {"found": str(value[i])})
		"pair", "seasons", "ints":
			var want: int = 2 if parts[0] == "pair" else 4 if parts[0] == "seasons" else 0
			if typeof(value) != TYPE_ARRAY or (want > 0 and (value as Array).size() != want) or (value as Array).is_empty():
				_err(errors, "DATA_ERR_COUNT", path, {"n": want})
				return
			for i: int in (value as Array).size():
				_check_int(value[i], lo, hi, "%s[%d]" % [path, i], errors)
			if want == 2 and typeof(value[0]) == TYPE_INT and typeof(value[1]) == TYPE_INT and value[0] > value[1]:
				_err(errors, "DATA_ERR_PAIR", path)


static func _check_int(value: Variant, lo: int, hi: int, path: String, errors: Array) -> void:
	if typeof(value) != TYPE_INT or value < lo or value > hi:
		_err(errors, "DATA_ERR_INT", path, {"min": lo, "max": hi, "found": str(value)})


static func _is_id(text: String) -> bool:
	if text == "":
		return false
	for ch: String in text:
		if not "abcdefghijklmnopqrstuvwxyz0123456789_".contains(ch):
			return false
	return true


## Verweise zwischen den Dateien und Bedingungen, ohne die der Kern nicht rechnen kann.
static func _check_links(raw: Dictionary, errors: Array) -> void:
	var goods: Array = raw["goods"].map(func(g: Dictionary) -> String: return g["id"])
	for id: String in FIXED_GOODS:
		if not goods.has(id):
			_err(errors, "DATA_ERR_NEEDED", "goods", {"id": id})
	for i: int in (raw["goods"] as Array).size():
		if (raw["goods"][i]["harvest"] as Array).size() != 3:
			_err(errors, "DATA_ERR_COUNT", "goods[%d].harvest" % i, {"n": 3})
	for i: int in (raw["crops"] as Array).size():
		if not goods.has(raw["crops"][i]["good"]) or raw["crops"][i]["good"] == "cattle":
			_err(errors, "DATA_ERR_LINK", "crops[%d].good" % i, {"id": raw["crops"][i]["good"]})
		if (raw["crops"][i]["yield_tenths"] as Array).size() != 3:
			_err(errors, "DATA_ERR_COUNT", "crops[%d].yield_tenths" % i, {"n": 3})
	if not raw["crops"].any(func(c: Dictionary) -> bool: return c["id"] == "rye"):
		_err(errors, "DATA_ERR_NEEDED", "crops", {"id": "rye"})
	for i: int in (raw["quirks"] as Array).size():
		if not ASPECTS.has(raw["quirks"][i]["hint"]):
			_err(errors, "DATA_ERR_LINK", "quirks[%d].hint" % i, {"id": raw["quirks"][i]["hint"]})
	if not raw["species"].any(func(s: Dictionary) -> bool: return s["id"] == Cows.COW):
		_err(errors, "DATA_ERR_NEEDED", "species", {"id": Cows.COW})
	for i: int in (raw["species"] as Array).size():
		var s: Dictionary = raw["species"][i]
		if not goods.has(s["feed_good"]) or s["feed_good"] == "cattle":
			_err(errors, "DATA_ERR_LINK", "species[%d].feed_good" % i, {"id": s["feed_good"]})
		# Nur Erwachsene geben Milch und lassen sich pflegen; mit Jungtieren fängt kein Hof an.
		if int(s["start_cow"]["age"]) < int(s["adult_age"]):
			_err(errors, "DATA_ERR_PAIR", "species[%d].start_cow.age" % i)
	for season: int in 4:
		if not raw["weather"].any(func(w: Dictionary) -> bool: return int(w["season"]) == season):
			_err(errors, "DATA_ERR_WEATHER", "weather", {"n": season})
	for id: Variant in raw["rules"]["food"]["goods"] + raw["rules"]["start"]["stock"].keys():
		if not goods.has(id) or id == "cattle":
			_err(errors, "DATA_ERR_LINK", "rules.food/start.stock", {"id": id})
	_check_bailiff(raw, errors)
	_check_talents(raw, errors)
	_check_traits(raw, errors)
	_check_hof(raw, errors)
	_check_sidelines(raw, errors)
	_check_town(raw, goods, errors)
	var game: Dictionary = raw["rules"]["game"]
	if int(game["farms_min"]) > int(game["farms_max"]) or int(game["rounds_min"]) > int(game["rounds"]) or int(game["rounds"]) > int(game["rounds_max"]):
		_err(errors, "DATA_ERR_PAIR", "rules.game")
	if int(raw["rules"]["start"]["rye_fields"]) > int(raw["rules"]["start"]["fields"]):
		_err(errors, "DATA_ERR_PAIR", "rules.start.rye_fields")
	for kind: String in Land.KINDS:
		if int(raw["rules"]["start"][Land.KINDS[kind]]) > int(raw["rules"]["land"][kind]["max"]):
			_err(errors, "DATA_ERR_PAIR", "rules.land.%s.max" % kind)


static func _check_bailiff(raw: Dictionary, errors: Array) -> void:
	var answers: Array = raw["answers"].map(func(a: Dictionary) -> String: return a["id"])
	if not raw["answers"].any(func(a: Dictionary) -> bool: return a["id"] == "honest" and int(a["cut_percent"]) == 0 and int(a["cost"]) == 0):
		_err(errors, "DATA_ERR_NEEDED", "answers", {"id": "honest"})
	var limits: Dictionary = raw["rules"]["bailiff"]
	if int(limits["min"]) > int(limits["max"]):
		_err(errors, "DATA_ERR_PAIR", "rules.bailiff")
	for i: int in (limits["influences"] as Array).size():
		var f: Dictionary = limits["influences"][i]
		if not SOURCES.has(f["source"]) or (not SITUATIONS.has(f["when"]) if f["source"] == "situation" else f["when"] != ""):
			_err(errors, "DATA_ERR_LINK", "rules.bailiff.influences[%d].source" % i, {"id": "%s %s" % [f["source"], f["when"]]})
		_check_answers(f["answers"], answers, "rules.bailiff.influences[%d].answers" % i, errors)
	for i: int in (raw["traits"] as Array).size():
		if not Chance.KINDS.has(raw["traits"][i]["kind"]):
			_err(errors, "DATA_ERR_LINK", "traits[%d].kind" % i, {"id": raw["traits"][i]["kind"]})
		for e: Dictionary in raw["traits"][i]["effects"]:
			if e["on"] == "bailiff":
				_check_answers(e["answers"], answers, "traits[%d].effects" % i, errors)


static func _check_town(raw: Dictionary, goods: Array, errors: Array) -> void:
	for i: int in (raw["tools"] as Array).size():
		if not Smith.WORKS.has(raw["tools"][i]["work"]):
			_err(errors, "DATA_ERR_LINK", "tools[%d].work" % i, {"id": raw["tools"][i]["work"]})
	for i: int in (raw["buildings"] as Array).size():
		for good: String in raw["buildings"][i]["goods"]:
			if not goods.has(good) or good == "cattle":
				_err(errors, "DATA_ERR_LINK", "buildings[%d].goods" % i, {"id": good})
		for level: Dictionary in raw["buildings"][i]["levels"]:
			for e: Dictionary in level["effects"]:
				if not BUILDING_EFFECTS.has(e["on"]):
					_err(errors, "DATA_ERR_LINK", "buildings[%d].levels" % i, {"id": e["on"]})
	var weather: Array = raw["weather"].map(func(w: Dictionary) -> String: return w["id"])
	for id: String in raw["rules"]["buildings"]["storm_weather"]:
		if not weather.has(id):
			_err(errors, "DATA_ERR_LINK", "rules.buildings.storm_weather", {"id": id})
	for i: int in (raw["contracts"] as Array).size():
		var c: Dictionary = raw["contracts"][i]
		if not goods.has(c["good"]):
			_err(errors, "DATA_ERR_LINK", "contracts[%d].good" % i, {"id": c["good"]})
		elif int(c["due"][1]) > 0 and raw["goods"].any(func(g: Dictionary) -> bool: return g["id"] == c["good"] and int(g["spoil_percent"]) >= 100):
			_err(errors, "DATA_ERR_DUE", "contracts[%d].due" % i)
	var sold: Array = (raw["tools"] + raw["buildings"]).map(func(x: Dictionary) -> String: return x["id"])
	for i: int in (raw["characters"] as Array).size():
		if not raw["characters"][i]["land"] in ["field", "meadow"]:
			_err(errors, "DATA_ERR_LINK", "characters[%d].land" % i, {"id": raw["characters"][i]["land"]})
		for id: String in raw["characters"][i]["wish"]:
			if not sold.has(id):
				_err(errors, "DATA_ERR_LINK", "characters[%d].wish" % i, {"id": id})
		for good: String in raw["characters"][i]["contract_goods"]:
			if not goods.has(good):
				_err(errors, "DATA_ERR_LINK", "characters[%d].contract_goods" % i, {"id": good})


static func _check_sidelines(raw: Dictionary, errors: Array) -> void:
	var ids: Array = raw["sidelines"].map(func(s: Dictionary) -> String: return s["id"])
	var weather: Array = raw["weather"].map(func(w: Dictionary) -> String: return w["id"])
	for i: int in (raw["sidelines"] as Array).size():
		var s: Dictionary = raw["sidelines"][i]
		if s["bonus_with"] != "" and not ids.has(s["bonus_with"]):
			_err(errors, "DATA_ERR_LINK", "sidelines[%d].bonus_with" % i, {"id": s["bonus_with"]})
		for id: String in s["by_weather"]:
			if not weather.has(id):
				_err(errors, "DATA_ERR_LINK", "sidelines[%d].by_weather" % i, {"id": id})
	for i: int in (raw["characters"] as Array).size():
		for id: String in raw["characters"][i]["sidelines"]:
			if not ids.has(id):
				_err(errors, "DATA_ERR_LINK", "characters[%d].sidelines" % i, {"id": id})


static func _check_talents(raw: Dictionary, errors: Array) -> void:
	var taken: Dictionary = {}
	var ids: Array = raw["talents"].map(func(t: Dictionary) -> String: return t["id"])
	for i: int in (raw["talents"] as Array).size():
		var t: Dictionary = raw["talents"][i]
		var place: String = "%s/%d/%d" % [t["tree"], t["row"], t["col"]]
		if not Talents.TREES.has(t["tree"]) or taken.has(place) or (t["effects"] as Array).is_empty():
			_err(errors, "DATA_ERR_LINK", "talents[%d]" % i, {"id": place})
		taken[place] = true
		for e: Dictionary in t["effects"]:
			if not Talents.ON.has(e["on"]):
				_err(errors, "DATA_ERR_LINK", "talents[%d].effects" % i, {"id": e["on"]})
	if (raw["rules"]["talents"]["row_points"] as Array).size() != Talents.MASTER_ROW - 1:
		_err(errors, "DATA_ERR_COUNT", "rules.talents.row_points", {"n": Talents.MASTER_ROW - 1})
	for i: int in (raw["characters"] as Array).size():
		for id: String in raw["characters"][i]["talents"]:
			if not ids.has(id):
				_err(errors, "DATA_ERR_LINK", "characters[%d].talents" % i, {"id": id})


## Unbekanntes bei on fiele im Spiel nie auf, es täte nur nichts. Eine Eigenart hat genau zwei Wirkungen: erst den Vorteil, dann den Nachteil.
static func _check_traits(raw: Dictionary, errors: Array) -> void:
	var talents: Array = raw["talents"].map(func(t: Dictionary) -> String: return t["id"])
	for i: int in (raw["traits"] as Array).size():
		var t: Dictionary = raw["traits"][i]
		if talents.has(t["id"]):
			_err(errors, "DATA_ERR_DOUBLE", "traits[%d]" % i, {"id": t["id"]})
		if t["kind"] == "skill" and (t["effects"] as Array).size() != 2:
			_err(errors, "DATA_ERR_NATURE", "traits[%d].effects" % i)
		for e: Dictionary in t["effects"]:
			# Die Gunst im Frühling hat keine Untergrenze.
			if not (Talents.ON + Talents.HOF_ON).has(e["on"]) or Talents.NOT_IN_TRAITS.has(e["on"]) or (e["on"] == "spring_favor" and int(e["value"]) < 0):
				_err(errors, "DATA_ERR_LINK", "traits[%d].effects" % i, {"id": e["on"]})


static func _check_hof(raw: Dictionary, errors: Array) -> void:
	var taken: Dictionary = {}
	var ids: Array = raw["hof"].map(func(t: Dictionary) -> String: return t["id"])
	# Alle Wirkungen liegen in einem Topf, dort darf kein Name zweimal stehen.
	var others: Array = (raw["talents"] + raw["traits"]).map(func(t: Dictionary) -> String: return t["id"])
	for i: int in (raw["hof"] as Array).size():
		var t: Dictionary = raw["hof"][i]
		if others.has(t["id"]):
			_err(errors, "DATA_ERR_DOUBLE", "hof[%d]" % i, {"id": t["id"]})
		var place: String = "%d/%d" % [t["row"], t["col"]]
		if taken.has(place) or (t["effects"] as Array).is_empty():
			_err(errors, "DATA_ERR_LINK", "hof[%d]" % i, {"id": place})
		taken[place] = true
		for e: Dictionary in t["effects"]:
			if not Talents.HOF_ON.has(e["on"]):
				_err(errors, "DATA_ERR_LINK", "hof[%d].effects" % i, {"id": e["on"]})
	if (raw["rules"]["hof"]["rows"] as Array).size() != Talents.HOF_LAST_ROW:
		_err(errors, "DATA_ERR_COUNT", "rules.hof.rows", {"n": Talents.HOF_LAST_ROW})
	for i: int in (raw["characters"] as Array).size():
		for id: String in raw["characters"][i]["hof_talents"]:
			if not ids.has(id):
				_err(errors, "DATA_ERR_LINK", "characters[%d].hof_talents" % i, {"id": id})


static func _check_answers(named: Array, known: Array, path: String, errors: Array) -> void:
	for id: String in named:
		if not known.has(id):
			_err(errors, "DATA_ERR_LINK", path, {"id": id})


## Baut aus geprüften Rohdaten die Form, mit der der Kern rechnet (Zugriff über id).
static func assemble(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {"rules": raw["rules"].duplicate(true), "names": raw["names"].duplicate(true), "weather": raw["weather"].duplicate(true), "weather_by_id": {}}
	for w: Dictionary in out["weather"]:
		out["weather_by_id"][w["id"]] = w
	for part: String in ["goods", "crops", "species", "breeds", "quirks", "traders", "characters", "answers", "suitors", "sidelines", "traits", "tools", "buildings", "conditions", "contracts"]:
		out[part] = {}
		for item: Dictionary in raw[part]:
			out[part][item["id"]] = item.duplicate(true)
	for part: String in ["talents", "hof"]:
		out[part] = {}
		for t: Dictionary in raw[part]:
			out[part][t["id"]] = t.duplicate(true)
			# Die Wirkung liest der Kern wie jede andere Fähigkeit, die Meisterstücke heißen Vorteil.
			out["traits"][t["id"]] = {"id": t["id"], "kind": "perk" if int(t["row"]) == Talents.MASTER_ROW else "talent",
				"effects": (t["effects"] as Array).map(func(e: Dictionary) -> Dictionary: return {"on": e["on"], "answers": [], "value": e["value"]})}
	# Abkürzung: Bedienung und Computerspieler fragen das Kuhfutter noch hier ab. Fällt weg, sobald sie je Tierart rechnen.
	out["rules"]["cow"]["hay_adult"] = out["species"][Cows.COW]["feed_adult"]
	out["goods_list"] = out["goods"].keys()
	out["trader_list"] = out["traders"].keys()
	out["character_list"] = out["characters"].keys()
	out["quirk_list"] = out["quirks"].values()
	out["quirk_list_ids"] = out["quirks"].keys()
	out["condition_list"] = out["conditions"].values()
	out["contract_list"] = out["contracts"].values()
	out["breed_list"] = []
	for breed: Dictionary in out["breeds"].values():
		out["breed_list"].append({"id": breed["id"], "weight": breed["weight_in_herd"]})
	for id: String in out["goods_list"]:
		if id != "cattle" and not out["rules"]["start"]["stock"].has(id):
			out["rules"]["start"]["stock"][id] = 0
	return out
