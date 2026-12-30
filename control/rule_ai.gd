extends "res://control/controller.gd"
## Computerspieler nach festen Regeln. plaene() rechnet gültige Möglichkeiten aus, waehle() entscheidet nach Charakter.
## Er sieht nur die Sicht seines Hofs. Ein späteres Sprachmodell braucht nur waehle() zu ersetzen.
##
## Ein Plan: {id, moves, gain, risk, cows, omen, next}
## gain und risk in Pfennig, next = nach diesem Plan zum nächsten Arbeitsschritt weitergehen.

const Rng := preload("res://core/rng.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Fodder := preload("res://core/fodder.gd")
const Trade := preload("res://core/trade.gd")

const SPRING: int = 0
const SUMMER: int = 1
const AUTUMN: int = 2
const WINTER: int = 3
const STAGES: Array[String] = ["heir", "talents", "court", "apprentice", "corvee", "care", "tools", "summer", "sow", "office", "goods", "sell_cows", "buy_cows", "care", "hay", "hands", "land", "land_sale", "sidelines", "build", "repair", "manure", "post", "bailiff", "end"]
## Arbeitsschritte bei Schmied, Zimmerei und Kontor.
const TOWN: Array[String] = ["tools", "office", "build", "repair", "post"]
## Was einem Computerspieler ein freier Arbeitstag wert ist, in Pfennig: im Sommer knapp, sonst selten.
const DAY_SUMMER: int = 14
const DAY_ELSE: int = 7
## So viele Äcker schafft ein Hof ohne Gesinde, und so viele mehr je Knecht.
const FIELDS_ALONE: int = 9
const FIELDS_PER_HAND: int = 3
## Was ein Stück Land im Jahr mehr einbringt, in Pfennig. Geschätzt.
const LAND_YEAR: Dictionary = {"field": 170, "meadow": 120}

var data: Dictionary
var character: Dictionary
## Arbeitsschritte, die ausfallen, etwa TOWN, solange eine Bedienung diese Orte noch nicht kennt. „feed“ heißt: nur Heu.
var closed: Array = []
## Für Messungen: Pfennig, die halb und halb zusätzlich wert ist.
var mix_extra: int = 0
## Ergebnis von _best_feed für die Sicht, für die zuletzt gerechnet wurde.
var _fed_view: Dictionary = {}
var _fed_best: Dictionary = {}
var _round: int = -1
var _stage: int = 0
## Eigene Kühe, über die in dieser Runde schon entschieden ist.
var _tried: Array = []
var _rng: Array = []


func _init(epoch: Dictionary, who: Dictionary) -> void:
	data = epoch
	character = who


func next_moves(view: Dictionary) -> Array:
	if int(view["round"]) != _round:
		_round = view["round"]
		_stage = 0
		_tried = []
		_rng = Rng.seeded(int(view["public_code"]) * 1000 + int(view["round"]) * 10 + int(view["farm"]))
	while true:
		var plans: Array = plaene(view)
		var plan: Dictionary = plans[waehle(view, plans)]
		if plan["next"]:
			_stage += 1
		if plan["id"] == "list_cow":
			_tried.append(plan["moves"][0]["cow"])
		if not (plan["moves"] as Array).is_empty():
			return plan["moves"]
	return []


func to_data() -> Dictionary:
	return {"round": _round, "stage": _stage, "tried": _tried.duplicate(), "rng": _rng.duplicate()}


## Passt etwas nicht, denkt der Computerspieler die Runde einfach neu durch.
func from_data(saved: Dictionary) -> void:
	var now: Dictionary = to_data()
	for key: String in now:
		if typeof(saved.get(key)) != typeof(now[key]):
			return
	if int(saved["stage"]) < 0 or int(saved["stage"]) >= STAGES.size() or not [0, 4].has((saved["rng"] as Array).size()) or (saved["rng"] as Array).any(func(x: Variant) -> bool: return typeof(x) != TYPE_INT):
		return
	_round = saved["round"] if (saved["rng"] as Array).size() == 4 else -1
	_stage = saved["stage"]
	_tried = saved["tried"]
	_rng = saved["rng"]


func rejected(_move: Dictionary, _reason: String) -> void:
	_stage = mini(_stage + 1, STAGES.size() - 1)


# --- Wählen ---------------------------------------------------------------------------------------

func waehle(_view: Dictionary, plans: Array) -> int:
	var best: int = 0
	var best_score: int = -9223372036854775807
	for i: int in plans.size():
		var p: Dictionary = plans[i]
		var score: int = int(p["gain"]) * int(character["profit"]) / 100 - int(p["risk"]) * int(character["risk"]) / 100 + int(p["cows"]) * int(character["cow_love"])
		if int(character["whim"]) > 0 and plans.size() > 1:
			score += Rng.between(_rng, -int(character["whim"]), int(character["whim"]))
		if p["omen"]:
			score -= 1000000
		if score > best_score:
			best_score = score
			best = i
	return best


# --- Pläne ----------------------------------------------------------------------------------------

func plaene(view: Dictionary) -> Array:
	while _stage < STAGES.size() - 1:
		var plans: Array = [] if closed.has(STAGES[_stage]) else call("_plans_" + STAGES[_stage], view)
		if not plans.is_empty():
			return plans
		_stage += 1
	return [_plan("end", [_move(view, "end_turn")])]


func _plan(id: String, moves: Array, gain: int = 0, risk: int = 0, next: bool = true, cows: int = 0, omen: bool = false) -> Dictionary:
	return {"id": id, "moves": moves, "gain": gain, "risk": risk, "cows": cows, "omen": omen, "next": next}


func _move(view: Dictionary, type: String, args: Dictionary = {}) -> Dictionary:
	var m: Dictionary = {"farm": view["farm"], "type": type}
	m.merge(args)
	return m


func _work(name: String) -> int:
	return data["rules"]["work"][name]


## Tage je Feld oder Wiese, mit der eigenen Ausrüstung.
func _days(view: Dictionary, name: String) -> int:
	return 0 if name == "harvest" and view["me"]["talents"]["free_harvest"] else view["me"]["work"][name]["days"]


func _price(view: Dictionary, good: String) -> int:
	return maxi(1, view["market"][good]["price"])


## Was eine Menge zum heutigen Preis wert ist. Der Preis gilt beim Heu je Fuder, die Menge zählt in Bund.
func _worth(view: Dictionary, good: String, qty: int) -> int:
	return qty * _price(view, good) / int(view["market"][good]["lot"])


## Kaufzüge für diese Menge, nötigenfalls mehrere: Ein Zug trägt höchstens max_qty.
func _buy_moves(view: Dictionary, good: String, qty: int) -> Array:
	var most: int = data["rules"]["trade"]["max_qty"]
	var moves: Array = []
	while qty > 0:
		moves.append(_move(view, "buy_good", {"good": good, "qty": mini(qty, most)}))
		qty -= most
	return moves


## Genauer Kaufpreis samt neuem Preisstand. Schätzen reicht nicht: Schon der eigene Kauf davor hebt den Preis.
## Gestückelt wie in _buy_moves.
func _buy_quote(view: Dictionary, good: String, qty: int, level: int) -> Dictionary:
	var out: Dictionary = {"total": 0, "level": level}
	for move: Dictionary in _buy_moves(view, good, qty):
		var part: Dictionary = Market.quote(data, {"market": {good: {"level": out["level"]}}, "farms": view["farms"]}, good, move["qty"], true, view["market"][good]["buy_percent"])
		out = {"total": int(out["total"]) + int(part["total"]), "level": part["level"]}
	return out


## Korn in dieser Jahreszeit, mit dem Gesinde, das schon zugesagt ist.
func _food(me: Dictionary, season: int) -> int:
	return int(me["food_by_season"][season % 4]) + maxi(0, int(me["hands_next"]) - int(me["hands"])) * int(data["rules"]["food"]["per_person"])


## Was bis Martini sicher noch abgeht, damit niemand Kühe vom Zins kauft.
func _dues(view: Dictionary) -> int:
	var me: Dictionary = view["me"]
	var sum: int = int(me["hands"]) * int(me["hand_wage"])
	if view["season"] == AUTUMN:
		# Hat der Vogt schon kassiert, fehlt nur noch der Rest.
		var answered: bool = view["bailiff"].get("answer", "") != ""
		sum += int(view["bailiff"]["bill"]["open"]) if answered else int(me["rent"])
	elif view["season"] == SUMMER:
		sum += int(me["rent"]) / 3
	return sum


func _plans_corvee(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	if me["corvee"] != "open":
		return []
	var days: int = data["rules"]["lord"]["corvee_days"][view["season"]]
	var short: int = clampi(_day_need(view) + days - int(me["days"]), 0, days)
	var plans: Array = []
	if int(me["days"]) >= days:
		plans.append(_plan("corvee_work", [_move(view, "corvee", {"mode": "work"})], -short * 22))
	if int(me["money"]) >= int(me["corvee_fee"]) + _dues(view):
		plans.append(_plan("corvee_pay", [_move(view, "corvee", {"mode": "pay"})], -int(me["corvee_fee"])))
	return plans


func _day_need(view: Dictionary) -> int:
	var me: Dictionary = view["me"]
	var need: int = 0
	for cow: Dictionary in me["cows"]:
		need += int(cow["care_days"])
	if view["season"] == SUMMER:
		need += (me["meadows"] as Array).size() * _days(view, "mow")
		for field: Dictionary in me["fields"]:
			need += _days(view, "harvest") if field["crop"] != "" else 0
	elif view["season"] == AUTUMN:
		need += (me["fields"] as Array).size() / 3 * _days(view, "sow") + (2 * _work("look") if character["looks"] else 0)
	return need


## Punkte nach dem Geschmack des Charakters: das erste auf seiner Liste, das gerade geht. Danach der Rest, dann der Baum des Hofs.
func _plans_talents(view: Dictionary) -> Array:
	var reasons: Dictionary = {}
	var order: Array = []
	for tree: Dictionary in view["me"]["talents"]["trees"]:
		for t: Dictionary in tree["talents"] + tree["masters"]:
			reasons[t["id"]] = t["reason"]
			order.append(t["id"])
	for id: String in (character["talents"] as Array) + order:
		if reasons.get(id, "x") == "":
			return [_plan("learn", [_move(view, "learn", {"talent": id})], 0, 0, false)]
	reasons = {}
	order = []
	for t: Dictionary in view["me"]["hof"]["talents"]:
		reasons[t["id"]] = t["reason"]
		order.append(t["id"])
	for id: String in (character["hof_talents"] as Array) + order:
		if reasons.get(id, "x") == "":
			return [_plan("learn_hof", [_move(view, "learn_hof", {"talent": id})], 0, 0, false)]
	return []


## Die id des aktiven Meisterstücks dieser Art, wenn es bereit ist, sonst "".
func _ready_master(view: Dictionary, effect: String) -> String:
	for tree: Dictionary in view["me"]["talents"]["trees"]:
		for t: Dictionary in tree["masters"]:
			if t["effect"] == effect and t.get("ready", "x") == "":
				return t["id"]
	return ""


# --- Familie ----------------------------------------------------------------------------------------

func _plans_heir(view: Dictionary) -> Array:
	var family: Dictionary = view["me"]["family"]
	if not family["heir_due"]:
		return []
	var best: Dictionary = {}
	for kid: Dictionary in family["children"]:
		if best.is_empty() or int(kid["rounds"]) > int(best["rounds"]):
			best = kid
	return [_plan("heir", [_move(view, "choose_heir", {"child": best["id"]})], 0, 0, false)]


## Die Anzeige, die nach Mitgift mal Chance am meisten verspricht. Geschenk und Tanz, wenn es nicht wehtut,
## Schönreden nur, wer auch beim Vogt gern flunkert.
func _plans_court(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var family: Dictionary = me["family"]
	if family["asked"] or (family["suitors"] as Array).is_empty():
		return []
	var present: bool = int(me["money"]) - _dues(view) - int(character["reserve"]) >= int(family["present_price"]) * 3
	var dance: bool = view["season"] == WINTER and int(me["days"]) >= int(family["dance_days"]) + me["cows"].size()
	var brag: bool = int(character["cheat"]) >= 70
	var best: Dictionary = {}
	var best_value: int = 0
	for s: Dictionary in family["suitors"]:
		var d: Dictionary = s["dowry"]
		var worth: int = int(d["money"]) + int(d["cows"]) * 500 + int(d["calves"]) * 200 + int(d["fields"]) * 1200 + int(d["days"]) * 300
		for c: Dictionary in s["choices"]:
			if c["present"] == present and c["dance"] == dance and c["brag"] == brag and c["reason"] == "":
				# Verheiratet zu sein ist auch ohne Mitgift viel wert: ohne Ehe keine Erben.
				var value: int = (worth + 900) * int(c["percent"])
				if value > best_value:
					best_value = value
					best = {"suitor": s["id"], "present": present, "dance": dance, "brag": brag}
	return [] if best.is_empty() else [_plan("propose", [_move(view, "propose", best)])]


func _plans_apprentice(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var family: Dictionary = me["family"]
	var spare: int = int(me["money"]) - _dues(view) - int(character["reserve"])
	for kid: Dictionary in family["children"]:
		for a: Dictionary in kid["apply"]:
			if a["trade"] != kid["gift"] or a["reason"] != "" or spare < int(family["apprentice_price"]):
				continue
			var bribe: bool = int(character["cheat"]) >= 70 and a["bribe"]["reason"] == "" and spare >= int(family["apprentice_price"]) + int(family["bribe_price"])
			return [_plan("apprentice", [_move(view, "apprentice", {"child": kid["id"], "trade": a["trade"], "bribe": bribe})])]
	return []


## Was eine Sache im Jahr ungefähr bringt, in Pfennig. Die Bienen bei mittlerem Wetter.
func _sideline_year(view: Dictionary, o: Dictionary) -> int:
	var sum: int = 0
	for s: int in 4:
		sum += int(o["income"][s]) + _worth(view, "rye", o["grain"][s])
	sum += (int(o["weather_low"]) + int(o["weather_high"])) / 2
	for other: Dictionary in view["me"]["sidelines"]["offers"]:
		if other["id"] == o["bonus_with"] and other["owned"]:
			sum += int(o["bonus"])
	return sum * (100 - int(o["fox_percent"])) / 100


## Gekauft wird nur, was sich vor dem Ende noch lohnt, zuerst nach Geschmack.
func _plans_sidelines(view: Dictionary) -> Array:
	var box: Dictionary = view["me"]["sidelines"]
	if int(box["free"]) <= 0 or _bad_day(view):
		return []
	var plans: Array = []
	for o: Dictionary in box["offers"]:
		var rank: int = (character["sidelines"] as Array).find(o["id"])
		if o["reason"] != "" or rank < 0 or int(o["price"]) > _budget(view):
			continue
		var years: int = _years_left(view) - int(o["after_rounds"]) / 4
		var gain: int = _sideline_year(view, o) * maxi(0, years) - int(o["price"])
		if gain > 0:
			plans.append(_plan("buy_sideline", [_move(view, "buy_sideline", {"sideline": o["id"]})], gain + (3 - rank) * 200, _stake(view, o["price"]), false))
	return [] if plans.is_empty() else [_plan("no_sideline", [])] + plans


func _plans_care(view: Dictionary) -> Array:
	var days: int = view["me"]["days"]
	var moves: Array = []
	for cow: Dictionary in view["me"]["cows"]:
		if cow["adult"] and not cow["cared"] and days >= int(cow["care_days"]):
			days -= int(cow["care_days"])
			moves.append(_move(view, "care", {"cow": cow["id"]}))
	return [] if moves.is_empty() else [_plan("care", moves)]


func _plans_summer(view: Dictionary) -> Array:
	if view["season"] != SUMMER:
		return []
	var me: Dictionary = view["me"]
	var jobs: Array = []
	for i: int in (me["fields"] as Array).size():
		var field: Dictionary = me["fields"][i]
		if field["crop"] != "" and not field["harvested"]:
			var crop: Dictionary = data["crops"][field["crop"]]
			var amount: int = int(crop["seed"]) * int(crop["yield_tenths"][view["harvest_grade"]]) * (int(field["soil"]) + int(data["rules"]["field"]["soil_offset"])) / 1000
			jobs.append([_worth(view, crop["good"], amount * 9 / 10), _move(view, "harvest", {"field": i})])
	for i: int in (me["meadows"] as Array).size():
		if not me["meadows"][i]["mowed"]:
			var needed: bool = i * 2 < (me["cows"] as Array).size()
			jobs.append([_worth(view, "hay", data["rules"]["field"]["hay_per_meadow"]) + (300 if needed else 0), _move(view, "mow", {"meadow": i})])
	if jobs.is_empty():
		return []
	jobs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else str(a[1]) < str(b[1]))
	var all_hands: String = _ready_master(view, "free_harvest")
	if all_hands != "" and _day_need(view) > int(view["me"]["days"]):
		return [_plan("all_hands", [_move(view, "use_master", {"talent": all_hands, "cow": 0})], 0, 0, false)]
	return [_summer_plan(view, jobs, true), _summer_plan(view, jobs, false)]


func _summer_plan(view: Dictionary, jobs: Array, with_help: bool) -> Dictionary:
	var me: Dictionary = view["me"]
	var labor: Dictionary = data["rules"]["labor"]
	var days: int = me["days"]
	var money: int = int(me["money"]) - 20
	var wage: int = view["day_price"]
	var raise: int = int(labor["day_price"][SUMMER]) * int(labor["day_step_percent"]) * 4 / (view["farms"] as Array).size() / 100 + 1
	var hired: int = me["laborers"]
	var moves: Array = []
	var gain: int = 0
	for job: Array in jobs:
		var cost: int = _days(view, job[1]["type"])
		if with_help and days < cost and money >= wage and wage < int(job[0]) and hired < int(labor["laborers_max"]):
			moves.append(_move(view, "hire_laborer"))
			days += _work("laborer_days")
			money -= wage
			gain -= wage
			wage += raise
			hired += 1
		if days >= cost:
			days -= cost
			moves.append(job[1])
			gain += int(job[0])
	return _plan("harvest_helped" if with_help else "harvest_alone", moves, gain)


func _plans_sow(view: Dictionary) -> Array:
	var crop_id: String = ""
	for id: String in data["crops"]:
		if int(data["crops"][id]["sow_season"]) == int(view["season"]):
			crop_id = id
	if crop_id == "":
		return []
	var me: Dictionary = view["me"]
	var free: Array = []
	for i: int in (me["fields"] as Array).size():
		if me["fields"][i]["crop"] == "":
			free.append([me["fields"][i]["streak"], i])
	free.sort()
	var total: int = (me["fields"] as Array).size()
	var autumn: bool = view["season"] == AUTUMN
	var rested: int = (total + 1) / 3 if autumn else maxi(0, free.size() - total / 3)
	var full: int = (total + 1) / 2 if autumn else free.size()
	var soil: int = 0
	for field: Dictionary in me["fields"]:
		soil += int(field["soil"])
	# Auch wer sonst alles bestellt, lässt ruhen, sobald der Boden sichtbar schlappmacht.
	var rests: bool = character["rest_fields"] or soil < total * 70
	var plans: Array = []
	for variant: Array in [["sow_rest", rested], ["sow_full", full]]:
		var plan: Dictionary = _sow_plan(view, crop_id, free, variant[1])
		plan["id"] = variant[0]
		plan["gain"] = _worth(view, data["crops"][crop_id]["good"], (plan["moves"] as Array).size() * 12)
		# Ob man Felder ruhen lässt, ist Glaubenssache, keine Rechnung einer einzelnen Runde.
		if (variant[0] == "sow_rest") == rests:
			plan["gain"] += 4000
		plans.append(plan)
	return plans


func _sow_plan(view: Dictionary, crop_id: String, free: Array, count: int) -> Dictionary:
	var me: Dictionary = view["me"]
	var crop: Dictionary = data["crops"][crop_id]
	var seed_: int = me["seed"][crop_id]
	var stock: int = me["stock"][crop["good"]]
	var money: int = int(me["money"]) - _dues(view)
	var days: int = me["days"]
	var level: int = view["market"][crop["good"]]["level"]
	var moves: Array = []
	for k: int in mini(count, free.size()):
		if days < _days(view, "sow"):
			break
		if stock < seed_:
			var lack: int = seed_ - stock
			var quote: Dictionary = _buy_quote(view, crop["good"], lack, level)
			if money < int(quote["total"]):
				break
			moves.append(_move(view, "buy_good", {"good": crop["good"], "qty": lack}))
			money -= int(quote["total"])
			level = quote["level"]
			stock += lack
		stock -= seed_
		days -= _days(view, "sow")
		moves.append(_move(view, "sow", {"field": free[k][1], "crop": crop_id}))
	return _plan("sow", moves)


func _bad_day(view: Dictionary) -> bool:
	var omens: Dictionary = character["omens"]
	var mod: int = omens["rounds_mod"]
	return (omens["weather"] as Array).has(view["weather"]) or (mod > 0 and (int(view["round"]) + 1) % mod == 0)


## Was übrig ist, wenn Essen, Saat und Winterfutter zurückgelegt sind.
func _spare(view: Dictionary, good: String) -> int:
	return _free(view, good) - _promised(view, good)


func _promised(view: Dictionary, good: String) -> int:
	var sum: int = 0
	for c: Dictionary in view["office"]["held"]:
		sum += int(c["open"]) if c["good"] == good else 0
	return sum


## Was davon weg kann. Das Futter der besten Wahl bleibt liegen, sonst wäre es vor dem Winterabschluss verkauft.
func _free(view: Dictionary, good: String) -> int:
	if good in data["rules"]["food"]["goods"]:
		return _left(view, good) - int(_feed_amounts(view, _best_feed(view))["need"].get(good, 0))
	if good == "hay":
		return int(view["me"]["stock"]["hay"]) - int(_feed_amounts(view, _best_feed(view))["need"]["hay"]) if view["season"] == WINTER else 0
	return view["me"]["stock"][good]


## Korn, das nach Essen und Saat bis zur nächsten Ernte übrig bleibt.
func _left(view: Dictionary, good: String) -> int:
	var me: Dictionary = view["me"]
	var stock: Dictionary = me["stock"]
	var season: int = view["season"]
	var food: int = 0
	for k: int in [1, 0, 3, 2][season]:
		food += _food(me, season + k)
	food = Carpenter.before_spoil(food * 108 / 100, int(me["spoil_permille"]["rye"]))
	var seed_oats: int = 0
	if season == AUTUMN or season == WINTER:
		for field: Dictionary in me["fields"]:
			seed_oats += int(me["seed"]["oats"]) * 11 / 10 if field["crop"] == "" else 0
		if character["rest_fields"]:
			seed_oats = maxi(0, seed_oats - (me["fields"] as Array).size() / 3 * 11)
	if good == "rye":
		return int(stock["rye"]) - food
	return int(stock["oats"]) - seed_oats - maxi(0, food - int(stock["rye"]))


# --- Winterfutter ---------------------------------------------------------------------------------

## Bedarf des Stalls in Bund. Vor dem Winter kennt der Hof dessen Wetter noch nicht und rechnet mit etwas mehr.
func _feed_need(view: Dictionary) -> int:
	var percent: int = data["weather_by_id"][view["weather"]]["feed_percent"] if view["season"] == WINTER else 105
	return Fodder.need(data, view["me"]["cows"], percent, view["me"]["hay_percent"])


## Was diese Verteilung kostet: need = so viel davon muss jetzt im Lager liegen, lack = so viel davon fehlt. Getreide zählt
## nur, soweit es nicht Essen, Saat oder schon versprochen ist.
func _feed_amounts(view: Dictionary, shares: Dictionary) -> Dictionary:
	var me: Dictionary = view["me"]
	var p: Dictionary = Fodder.wanted(data, shares, _feed_need(view))
	var need: Dictionary = {"hay": Fodder.store(p["hay"], me["spoil_permille"]["hay"], view["season"])}
	var lack: Dictionary = {"hay": maxi(0, int(need["hay"]) - int(me["stock"]["hay"]))}
	for good: String in Fodder.GRAINS:
		if int(shares[good]) == 0:
			continue
		need[good] = Fodder.store(p["want"][good], me["spoil_permille"][good], view["season"])
		# Fehlt sogar Brot, isst der Haushalt vom Zugekauften mit: Dann gilt, was beim Füttern wirklich fehlt.
		lack[good] = maxi(Fodder.grain_lack(data, me["stock"], me["spoil_permille"], me["food_by_season"], view["season"], good, p["want"][good]),
			clampi(int(need[good]) - _left(view, good) + _promised(view, good), 0, need[good]))
	return {"need": need, "lack": lack}


func _lack_cost(view: Dictionary, lack: Dictionary) -> int:
	var sum: int = 0
	for good: String in lack:
		sum += int(_buy_quote(view, good, lack[good], view["market"][good]["level"])["total"])
	return sum


## Die Verteilung, die unterm Strich am wenigsten kostet, bei Gleichstand die mit mehr Heu. Nur eine Getreidesorte auf
## einmal. Eigenes zählt zum Tagespreis, Fehlendes zum Kaufpreis. Wer es nicht bezahlen kann, rechnet wie hope_for_hay in
## _plans_hay mit hungrigen Kühen. Ohne Würfel. Gefragt wird je Sicht mehrmals, gerechnet einmal.
func _best_feed(view: Dictionary) -> Dictionary:
	var best: Dictionary = Fodder.only_hay()
	if closed.has("feed") or view["me"]["fodder"]["reason"] != "":
		return best
	if is_same(view, _fed_view):
		return _fed_best
	var spare_money: int = int(view["me"]["money"]) - _dues(view)
	var full: int = _mix_gain(view)
	var top: int = -(1 << 60)
	for share: int in range(0, 101, Fodder.STEP):
		for grain: String in Fodder.GRAINS if share > 0 else ["rye"]:
			var shares: Dictionary = Fodder.only_hay().merged({grain: share}, true)
			var amounts: Dictionary = _feed_amounts(view, shares)
			# Getreide kauft er erst im Winter dazu, im Herbst zählt nur das eigene.
			if view["season"] == AUTUMN and int(amounts["lack"].get(grain, 0)) > 0:
				continue
			var cost: int = _lack_cost(view, amounts["lack"])
			var gain: int = -cost * _hunger_tenths(view) / 10 if cost > spare_money else full * mini(share, 100 - share) / 50 - cost
			for good: String in amounts["need"]:
				gain -= _worth(view, good, maxi(0, int(amounts["need"][good]) - int(amounts["lack"][good])))
			if gain > top:
				top = gain
				best = shares
	_fed_view = view
	_fed_best = best
	return best


## Was fehlendes Futter wiegt, in Zehnteln seines Preises: im Herbst lässt es sich noch holen.
func _hunger_tenths(view: Dictionary) -> int:
	return 12 if view["season"] == AUTUMN else 30


## Was halb und halb bringt, weniger gemischt entsprechend weniger: Milch, solange die Partie noch läuft (höchstens ein Jahr), und den Zuwachs beim Preis am
## Viehmarkt. Gesundheit über dem Deckel zählt nicht. Bekannt sind nur eingelebte Kühe.
func _mix_gain(view: Dictionary) -> int:
	var f: Dictionary = data["rules"]["fodder"]
	var closings: int = clampi(int(view["rounds"]) - int(view["round"]) - (WINTER - int(view["season"])), 0, 4)
	var cared: int = data["rules"]["cow"]["health"]["cared"]
	var level: int = view["market"]["cattle"]["level"]
	var sum: int = mix_extra
	for cow: Dictionary in view["me"]["cows"]:
		if not cow["revealed"]:
			continue
		if cow["adult"]:
			var kg: int = int(cow["milk"]) * Cows.age_milk_percent(data, cow["age"]) / 100 * (50 + int(cow["health"]) / 2) / 100
			sum += kg * int(f["milk_percent"]) * int(data["goods"]["milk"]["base"]) * closings / 4000
		var top: int = Cows.health_cap(data, cow["age"])
		var plain: int = mini(top, int(cow["health"]) + cared)
		var glossy: int = mini(top, plain + int(f["health"]))
		sum += Trade.day_price(data, cow.merged({"health": glossy}, true), level) - Trade.day_price(data, cow.merged({"health": plain}, true), level)
	return sum


func _plans_goods(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var now: Array = []
	var later: Array = []
	var gain_hold: int = 0
	var value_held: int = 0
	var must: int = maxi(0, _dues(view) + 60 - int(me["money"]))
	for good: String in ["milk", "hay", "oats", "rye"]:
		var n: int = mini(_spare(view, good), int(data["rules"]["trade"]["max_qty"]))
		if n <= 0:
			continue
		now.append(_move(view, "sell_good", {"good": good, "qty": n}))
		var price: int = _price(view, good)
		var lot: int = view["market"][good]["lot"]
		var keeps: bool = (good == "rye" or good == "oats") and (view["season"] == AUTUMN or view["season"] == WINTER) and int(view["rounds"]) - int(view["round"]) > 3
		if not keeps:
			later.append(now[-1])
			must -= n * price * 85 / (100 * lot)
			continue
		var forced: int = clampi(must * 100 / 80 * lot / price + 1, 0, n) if must > 0 else 0
		if forced > 0:
			later.append(_move(view, "sell_good", {"good": good, "qty": forced}))
			must -= forced * price * 80 / (100 * lot)
		var spring: int = int(data["goods"][good]["base"]) * int(data["goods"][good]["season"][SPRING]) / 100 * 92 / 100
		gain_hold += (n - forced) * (spring - price) / lot
		value_held += (n - forced) * price / lot
	if now.is_empty():
		return []
	return [_plan("sell_all", now), _plan("hold_grain", later, gain_hold * int(character["hold_grain"]) / 50, value_held * 12 / 100)]


# --- Vieh -----------------------------------------------------------------------------------------

func _cow_room(view: Dictionary) -> int:
	var fodder: int = (view["me"]["meadows"] as Array).size() * int(data["rules"]["field"]["hay_per_meadow"]) / int(data["rules"]["cow"]["hay_adult"])
	return mini(int(character["herd"]), fodder + (3 if int(character["cow_love"]) >= 50 else 2))


func _adults(view: Dictionary) -> int:
	return view["me"]["cows"].filter(func(c: Dictionary) -> bool: return c["adult"]).size()


## Verkauft wird zuerst an die Nachbarn, das bringt mehr. Was nach einer Runde noch dasteht, geht eher an den Markt.
func _plans_sell_cows(view: Dictionary) -> Array:
	if not character["trade_cows"] or int(view["rounds"]) - int(view["round"]) <= 2:
		return []
	var plans: Array = []
	var spare: int = _adults(view) - _cow_room(view)
	for cow: Dictionary in view["me"]["cows"]:
		if not cow["revealed"] or not cow["adult"] or _tried.has(cow["id"]):
			continue
		var listed: bool = not (cow["sale"] as Dictionary).is_empty()
		var gain: int = _wish_to_sell(view, cow, spare)
		if gain > 0:
			plans.append(_plan("sell_market", [_move(view, "sell_cows", {"cows": [cow["id"]]})], gain - (int(cow["value"]) - int(cow["day_price"])) + (60 if listed else 0), 0, false, -1))
			if not listed:
				plans.append(_plan("list_cow", [_move(view, "list_cow", _asking(view, cow))], gain, 0, false))
		elif listed:
			plans.append(_plan("unlist_cow", [_move(view, "unlist_cow", {"cow": cow["id"]})], 1, 0, false))
	return [] if plans.is_empty() else [_plan("sell_no_cow", [])] + plans


func _wish_to_sell(view: Dictionary, cow: Dictionary, spare: int) -> int:
	var gain: int = 0
	if int(cow["age"]) >= 38:
		gain += int(cow["value"]) / 3 + 40
	if (cow["quirks"] as Array).any(func(q: String) -> bool: return data["quirks"][q]["defect"]):
		gain += 60
	if spare > 0:
		gain += 150 - int(cow["value"]) / 20
	if character["flip"] and _adults(view) > int(character["herd"]) / 2:
		gain += 70
	return gain


## Preis nach dem, was der Käufer zu hören bekommt; der niedrigste Preis nach dem, was sie wirklich wert ist.
## Geflunkert wird nur, solange noch genug Ansehen zum Verbrauchen da ist.
func _asking(view: Dictionary, cow: Dictionary) -> Dictionary:
	var told: Array = [] if character["conceal"] and int(view["me"]["reputation"]) >= 38 else (cow["quirks"] as Array).duplicate()
	var shown: Dictionary = cow.duplicate(true)
	shown["quirks"] = told
	var price: int = maxi(12, Cows.value(data, shown, view["market"]["cattle"]["level"]) * int(character["ask_percent"]) / 100)
	return {"cow": cow["id"], "price": price, "floor": clampi(int(cow["value"]) * int(character["floor_percent"]) / 100, 1, price), "told": told}


## Schätzt das Tier aus den Spannen. Was nur der Verkäufer behauptet, zählt so weit, wie der Charakter ihm traut.
func estimate(offer: Dictionary) -> Dictionary:
	var typical: Dictionary = {"age": 30, "milk": 345, "health": 58, "temper": 50}
	var known: Dictionary = {"weight": offer["weight"], "quirks": (offer["told"] as Array).duplicate()}
	for aspect: String in Cows.ASPECTS:
		known[aspect] = typical[aspect]
		if offer["spans"].has(aspect):
			var span: Dictionary = offer["spans"][aspect]
			var trust: int = character["trust_claims"] if span["said"] else 100
			known[aspect] = ((int(span["from"]) + int(span["to"])) / 2 * trust + int(typical[aspect]) * (100 - trust)) / 100
	for id: String in offer["found"]:
		if not (known["quirks"] as Array).has(id):
			known["quirks"].append(id)
	return known


func _estimate_value(view: Dictionary, offer: Dictionary) -> int:
	var doubt: int = 0 if offer["looked"] else (100 - int(character["trust_claims"])) / 8
	return Cows.value(data, estimate(offer), view["market"]["cattle"]["level"]) * (100 - doubt) / 100


func _plans_buy_cows(view: Dictionary) -> Array:
	if not character["trade_cows"] or int(view["rounds"]) - int(view["round"]) <= 4 or _bad_day(view):
		return []
	var me: Dictionary = view["me"]
	var room: int = _cow_room(view) - _adults(view) + (1 if character["flip"] else 0)
	var budget: int = int(me["money"]) - _dues(view) - int(character["reserve"])
	# Frisch Gekaufte sind bis zum Abschluss noch unbekannt, daran lassen sie sich zählen.
	var bought: int = me["cows"].filter(func(c: Dictionary) -> bool: return not c["revealed"]).size()
	if room <= 0 or bought >= int(character["max_buys"]):
		return []
	var plans: Array = [_plan("buy_no_cow", [])]
	var insult: int = data["rules"]["cow_trade"]["insult_percent"]
	for offer: Dictionary in view["offers"]:
		if offer["blocked"] or (int(offer["owner"]) >= 0 and int(view["farms"][offer["owner"]]["grudge"]) < 0):
			continue
		var ask: int = offer["ask"]
		var value: int = _estimate_value(view, offer)
		var top: int = mini(value * (100 - int(character["margin"])) / 100, budget)
		var chance: int = top - ask * insult / 100
		if chance <= 0:
			continue
		var omen: bool = (character["omens"]["colors"] as Array).has(offer["color"])
		var whisper: String = _ready_master(view, "whisper")
		if whisper != "" and not omen and ask > 600:
			plans.append(_plan("whisper", [_move(view, "use_master", {"talent": whisper, "cow": offer["id"]})], chance + 60, 0, false))
		var handshake: String = _ready_master(view, "handshake")
		# Mit Handschlag reicht ein Gebot knapp über unverschämt.
		var low: int = ask * (insult + 1) / 100
		if handshake != "" and not offer["bid_done"] and low <= top and low < ask and (not character["looks"] or offer["looked"]):
			plans.append(_plan("handshake", [_move(view, "use_master", {"talent": handshake, "cow": 0}), _move(view, "bid_cow", {"cow": offer["id"], "amount": low})], value - low + 40, 0, false, 1, omen))
		if character["looks"] and not offer["looked"]:
			if int(me["days"]) >= _work("look"):
				plans.append(_plan("look", [_move(view, "look", {"cow": offer["id"]})], chance, 0, false, 0, omen))
			continue
		var bid: int = clampi(top * int(character["bid_percent"]) / 100, ask * insult / 100, ask * 97 / 100)
		if not offer["bid_done"] and bid <= top and bid < ask:
			plans.append(_plan("bid", [_move(view, "bid_cow", {"cow": offer["id"], "amount": bid})], value - bid + 40, 0, false, 1, omen))
		elif ask <= top:
			plans.append(_plan("buy", [_move(view, "buy_cows", {"cows": [offer["id"]]})], value - ask, 0, false, 1, omen))
	return plans if plans.size() > 1 else []


func _plans_hay(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	if view["season"] != WINTER and view["season"] != AUTUMN:
		return []
	var best: Dictionary = _best_feed(view)
	if Fodder.GRAINS.any(func(good: String) -> bool: return best[good] != me["fodder"]["share"][good]):
		return [_plan("feed", [_move(view, "feed", best)], 0, 0, false)]
	var lack: Dictionary = _feed_amounts(view, best)["lack"]
	var cost: int = _lack_cost(view, lack)
	if cost <= 0:
		return []
	var spare_money: int = int(me["money"]) - _dues(view)
	var plans: Array = [_plan("hope_for_hay", [], -cost * _hunger_tenths(view) / 10)]
	if spare_money >= cost:
		var moves: Array = []
		for good: String in lack:
			moves.append_array(_buy_moves(view, good, lack[good]))
		plans.append(_plan("buy_hay", moves, -cost, 0, true, 1))
	elif view["season"] == WINTER:
		# Für alles reicht das Geld nicht. Auch fehlendes Getreide ersetzt er dann mit Heu, das sättigt billiger.
		var level: int = view["market"]["hay"]["level"]
		var some: int = lack["hay"]
		for good: String in lack:
			some += 0 if good == "hay" else int(lack[good]) * int(data["rules"]["fodder"]["hay_per_grain"])
		while some > 0 and int(_buy_quote(view, "hay", some, level)["total"]) > spare_money:
			some -= 1
		if some > 0:
			plans.append(_plan("buy_some_hay", _buy_moves(view, "hay", some), -cost * 2, 0, true, 1))
	# Lieber die schlechteste Kuh verkaufen als alle hungern lassen.
	var worst: Dictionary = {}
	for cow: Dictionary in me["cows"]:
		if cow["revealed"] and (worst.is_empty() or int(cow["value"]) < int(worst["value"])):
			worst = cow
	if not worst.is_empty() and (me["cows"] as Array).size() > 1:
		plans.append(_plan("cull", [_move(view, "sell_cows", {"cows": [worst["id"]]})], int(worst["day_price"]) - int(worst["value"]) - 60, 0, false, -1))
	return plans


# --- Leute, Land, Mist ----------------------------------------------------------------------------

func _plans_hands(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	if view["season"] != AUTUMN or int(me["hands_next"]) >= int(character["hands"]) or int(view["rounds"]) - int(view["round"]) < 5:
		return []
	if int(me["reputation"]) < int(data["rules"]["labor"]["hand_reputation_min"]):
		return []
	var year_cost: int = 4 * int(me["hand_wage"]) + _worth(view, "rye", 12)
	if int(me["money"]) - _dues(view) < year_cost / 2:
		return []
	var fields: int = (me["fields"] as Array).size() * 2 / 3
	var cows: int = _adults(view)
	var own: int = int(me["people"]) * _work("days_per_person") + int(me["hands_next"]) * _work("hand_days")
	var summer: int = fields * _days(view, "harvest") + (me["meadows"] as Array).size() * _days(view, "mow") + cows + 2
	var autumn: int = cows + fields + 9
	# Freie Tage im übrigen Jahr bringen auch etwas: mehr Blicke, mehr Mist auf dem Feld.
	var gain: int = (maxi(0, summer - own) + maxi(0, autumn - own)) * 20 + 200 - year_cost
	return [_plan("no_hand", []), _plan("hire_hand", [_move(view, "hire_hand")], gain, 60, false)]


## Land im Winter: vom Lehnsherrn die Lieblingssorte, ist sie aus, die andere, oder was ein Nachbar anbietet. Dem bietet er
## erst weniger. Der Zins fürs neue Stück und alles Fällige bleiben liegen. Darf der Hof zwei Stücke nehmen, überlegt er danach neu.
func _plans_land(view: Dictionary) -> Array:
	var years: int = _years_left(view)
	if years < 2:
		return []
	var plans: Array = []
	var kind: String = character["land"]
	if int(view["land"][kind]["free"]) == 0:
		kind = "meadow" if kind == "field" else "field"
	var lord: Dictionary = view["land"][kind]
	if lord["reason"] == "" and _can_take(view, kind, lord["price"]):
		plans.append(_plan("buy_land", [_move(view, "buy_land", {"kind": kind})], years * int(LAND_YEAR[kind]) - int(lord["price"]), 80, false))
	for offer: Dictionary in view["land"]["offers"]:
		if not offer["reason"] in ["", "no_money"] or int(view["farms"][offer["owner"]]["grudge"]) < 0:
			continue
		var ask: int = offer["price"]
		var gain: int = years * int(LAND_YEAR[offer["kind"]])
		var top: int = mini(gain, _land_price(offer["kind"], 100)) * (100 - int(character["margin"])) / 100
		# Nie so wenig, dass der Nachbar es übel nimmt: Sein niedrigster Preis liegt höchstens beim genannten.
		var bid: int = mini(ask - 1, ask * maxi(int(character["bid_percent"]), int(data["rules"]["cow_trade"]["insult_percent"]) + 1) / 100)
		if not offer["bid_done"] and bid <= top and _can_take(view, offer["kind"], bid):
			plans.append(_plan("bid_land", [_move(view, "bid_land", {"plot": offer["plot"], "amount": bid})], gain - bid, 80, false))
		elif ask <= top and _can_take(view, offer["kind"], ask):
			plans.append(_plan("take_land", [_move(view, "take_land", {"plot": offer["plot"]})], gain - ask, 80, false))
	return [] if plans.is_empty() else [_plan("no_land", [])] + plans


func _can_take(view: Dictionary, kind: String, cost: int) -> bool:
	var me: Dictionary = view["me"]
	if int(me["money"]) < cost + _dues(view) + int(character["reserve"]) / 2 + int(data["rules"]["lord"]["rent_per_plot"]):
		return false
	# Mehr Äcker, als die Leute ernten können, bringen nichts.
	return kind != "field" or (me["fields"] as Array).size() < FIELDS_ALONE + FIELDS_PER_HAND * int(me["hands"])


## Was ein Stück unter Nachbarn wert ist, so wie der Charakter Preise macht.
func _land_price(kind: String, percent: int) -> int:
	return int(data["rules"]["land"][kind]["price"]) * int(character["ask_percent"]) * percent / 10000


## Höchstens ein Stück zur Zeit anbieten. Fällt der Anlass weg, kommt das Schild wieder ab.
func _plans_land_sale(view: Dictionary) -> Array:
	var offer: Dictionary = {} if int(view["rounds"]) - int(view["round"]) <= 2 else _land_offer(view)
	for plot: Dictionary in view["me"]["fields"] + view["me"]["meadows"]:
		if not (plot["sale"] as Dictionary).is_empty():
			return [_plan("unlist_land", [_move(view, "unlist_land", {"plot": plot["id"]})])] if offer.is_empty() else []
	return [] if offer.is_empty() else [_plan("list_land", [_move(view, "list_land", offer)])]


## Verkauft wird aus Geldnot, oder teurer, wenn der Lehnsherr nichts mehr hat und der Hof über den Anfang gewachsen ist.
## Weg kommt von der Sorte, von der am meisten da ist, das schlechteste Stück ohne Saat zuerst.
func _land_offer(view: Dictionary) -> Dictionary:
	var me: Dictionary = view["me"]
	var poor: bool = int(me["money"]) < _dues(view) + int(character["reserve"]) / 2
	var best: String = ""
	var most: int = -1000
	for kind: String in ["field", "meadow"]:
		var n: int = (me[kind + "s"] as Array).size()
		var extra: int = n - int(data["rules"]["start"][kind + "s"])
		if n > (1 if kind == "field" else 0) and extra > most and (poor or extra > 0 and int(view["land"][kind]["free"]) == 0):
			best = kind
			most = extra
	if best == "":
		return {}
	var order: Array = (me[best + "s"] as Array).map(func(p: Dictionary) -> Array: return [0 if p.get("crop", "") == "" else 1, p.get("soil", 0), p["id"]])
	order.sort()
	var least: int = view["land"][best]["sale_min"]
	var price: int = maxi(least, _land_price(best, 100 if poor else 150))
	return {"plot": order[0][2], "price": price, "floor": clampi(int(data["rules"]["land"][best]["price"]) * int(character["floor_percent"]) / 100, least, price)}


func _plans_manure(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var loads: int = int(me["manure"]) / int(data["rules"]["field"]["manure_per_field"])
	var days: int = me["days"]
	var work: Dictionary = me["work"]["manure"]
	var left: int = int(work["batch"]) - 1 if int(work["next"]) == 0 else 0
	var order: Array = []
	for i: int in (me["fields"] as Array).size():
		if not me["fields"][i]["manured"]:
			order.append([me["fields"][i]["soil"], i])
	order.sort()
	var moves: Array = []
	for entry: Array in order:
		if loads > 0 and (left > 0 or days >= int(work["days"])) and int(entry[0]) < int(data["rules"]["field"]["soil_max"]):
			moves.append(_move(view, "manure", {"field": entry[1]}))
			loads -= 1
			days -= 0 if left > 0 else int(work["days"])
			left = left - 1 if left > 0 else int(work["batch"]) - 1
	return [] if moves.is_empty() else [_plan("manure", moves)]


# --- Schmied, Zimmerei, Kontor ---------------------------------------------------------------------

func _years_left(view: Dictionary) -> int:
	return (int(view["rounds"]) - int(view["round"])) / 4


## Was für Schmied, Zimmerei und eigene Zettel übrig ist. Vor der Ernte bleibt der halbe Grundzins liegen, sonst fehlt er zu Martini.
func _budget(view: Dictionary) -> int:
	var rent: int = int(view["me"]["rent"]) / 2 if view["season"] == SPRING or view["season"] == SUMMER else 0
	return int(view["me"]["money"]) - _dues(view) - int(character["reserve"]) - rent


## Wer sein letztes Geld ausgibt, wagt den ganzen Preis; wer reichlich hat, nur einen Teil davon.
func _stake(view: Dictionary, price: int) -> int:
	return price * price / maxi(1, _budget(view))


func _plans_tools(view: Dictionary) -> Array:
	if _bad_day(view):
		return []
	var plans: Array = []
	for t: Dictionary in view["smith"]["tools"]:
		if t["reason"] == "" and int(t["price"]) <= _budget(view):
			plans.append(_plan("buy_tool", [_move(view, "buy_tool", {"tool": t["id"]})], _years_left(view) * _tool_year(view, t["id"]) - int(t["price"]) + int(character["wish"].get(t["id"], 0)), _stake(view, t["price"]), false))
	return [] if plans.is_empty() else [_plan("no_tool", [])] + plans


## Gesparte Arbeitstage im Jahr, in Pfennig.
func _tool_year(view: Dictionary, id: String) -> int:
	var me: Dictionary = view["me"]
	var tool: Dictionary = data["tools"][id]
	var now: Dictionary = me["work"][tool["work"]]
	var jobs: int = (me["fields"] as Array).size() * 2 / 3
	match tool["work"]:
		"mow":
			jobs = (me["meadows"] as Array).size()
		"manure":
			jobs = mini((me["fields"] as Array).size(), _adults(view) * 4 / int(data["rules"]["field"]["manure_per_field"]))
	var before: int = (jobs + int(now["batch"]) - 1) / int(now["batch"]) * int(now["days"])
	var batch: int = maxi(now["batch"], tool["batch"])
	var after: int = (jobs + batch - 1) / batch * mini(now["days"], tool["days"])
	return (before - after) * (DAY_SUMMER if tool["work"] in ["mow", "harvest"] else DAY_ELSE)


func _plans_build(view: Dictionary) -> Array:
	if _bad_day(view):
		return []
	var plans: Array = []
	for b: Dictionary in view["carpenter"]["buildings"]:
		var next: Dictionary = b["build"]
		if not next.is_empty() and next["reason"] == "" and int(next["price"]) <= _budget(view):
			plans.append(_plan("build", [_move(view, "build", {"building": b["id"]})], _years_left(view) * _building_year(view, next["effects"]) - int(next["price"]) + int(character["wish"].get(b["id"], 0)), _stake(view, next["price"])))
	return [] if plans.is_empty() else [_plan("no_build", [])] + plans


## Grobe Schätzung, was der Ausbau im Jahr bringt, in Pfennig.
func _building_year(view: Dictionary, effects: Array) -> int:
	var me: Dictionary = view["me"]
	var corn: int = (me["fields"] as Array).size() * 2 / 3 * 30
	var sum: int = 0
	for e: Dictionary in effects:
		var more: int = int(e["args"]["after"]) - int(e["args"]["before"])
		match e["key"]:
			"EFFECT_HARVEST":
				sum += _worth(view, "rye", corn * more / 100)
			"EFFECT_MILK":
				sum += _worth(view, "milk", _adults(view) * 30 * more / 100)
			"EFFECT_ILL":
				sum -= _adults(view) * more * 3
			"EFFECT_SPOIL":
				# Etwa ein halber Vorrat liegt drei Jahreszeiten lang.
				var stored: int = (me["meadows"] as Array).size() * int(data["rules"]["field"]["hay_per_meadow"]) if e["args"]["good"] == "GOOD_HAY" else corn / 2
				sum -= _worth(view, str(e["args"]["good"]).trim_prefix("GOOD_").to_lower(), stored * more * 3 / 200)
	return sum


## Geflickt wird ab dem Zustand, den der Charakter nicht mehr mit ansehen kann, und nur mit übrigen Tagen.
func _plans_repair(view: Dictionary) -> Array:
	var money: int = int(view["me"]["money"]) - _dues(view)
	var days: int = view["me"]["days"]
	var ids: Array = []
	for b: Dictionary in view["carpenter"]["buildings"]:
		var fix: Dictionary = b["repair"]
		if not fix.is_empty() and not b["site"] and int(b["condition"]) >= int(character["repair_from"]) and int(fix["price"]) <= money and int(fix["days"]) <= days:
			ids.append(b["id"])
			money -= int(fix["price"])
			days -= int(fix["days"])
	return [] if ids.is_empty() else [_plan("repair", [_move(view, "repair", {"buildings": ids})])]


## Ein Auftrag gilt auch fürs Ansehen: Pünktlich bringt etwas, Platzen kostet.
func _honour(view: Dictionary, kept: bool) -> int:
	return int(view["office"]["reputation_done" if kept else "reputation_failed"]) * int(data["rules"]["score"]["reputation_value"])


func _plans_office(view: Dictionary) -> Array:
	var plans: Array = []
	for c: Dictionary in view["office"]["held"]:
		var plan: Dictionary = _deliver_plan(view, c, [])
		if not plan.is_empty():
			# Am letzten Tag zählt auch, was ein geplatzter Auftrag an Ansehen kostet.
			plan["gain"] += _honour(view, false) if int(c["due_in"]) == 0 else 0
			plans.append(plan)
		var part: Dictionary = _part_plan(view, c)
		if not part.is_empty():
			plans.append(part)
	# Was das Hof-Talent mehr erlaubt, nutzt er auch.
	var most: int = int(character["contracts"]) + int(view["office"]["held_max"]) - int(data["rules"]["contracts"]["held_max"])
	if not _bad_day(view) and (view["office"]["held"] as Array).size() < most:
		for c: Dictionary in view["office"]["notices"]:
			if c["reason"] != "" or not ((character["contract_goods"] as Array).is_empty() or (character["contract_goods"] as Array).has(c["good"])):
				continue
			var take: Dictionary = _move(view, "take_contract", {"contract": c["id"]})
			for plan: Dictionary in [_deliver_plan(view, c, [take]), _bet_plan(view, c, take), _hunt_plan(view, c, take)]:
				if not plan.is_empty():
					plans.append(plan)
	return [] if plans.is_empty() else [_plan("office_done", [])] + plans


## Alles auf einmal liefern. Was fehlt, wird dazugekauft. {} = geht gerade nicht.
func _deliver_plan(view: Dictionary, c: Dictionary, before: Array) -> Dictionary:
	var me: Dictionary = view["me"]
	var id: String = "deliver" if before.is_empty() else "take_deliver"
	var gain: int = int(c["price"]) + _honour(view, true)
	if c["good"] == "cattle":
		var worst: Dictionary = {}
		for cow: Dictionary in me["cows"]:
			if (c["cows"] as Array).has(cow["id"]) and (worst.is_empty() or int(cow["value"]) < int(worst["value"])):
				worst = cow
		return {} if worst.is_empty() else _plan(id, before + [_move(view, "deliver", {"contract": c["id"], "qty": 1, "cow": worst["id"]})], gain - int(worst["value"]), 0, false, -1)
	var good: String = c["good"]
	var qty: int = c.get("open", c["qty"])
	# Was schon für andere Aufträge versprochen ist, zählt nicht mit, dieser hier schon.
	var spare: int = clampi(_spare(view, good) + (qty if before.is_empty() else 0), 0, me["stock"][good])
	var lack: int = maxi(0, qty - spare)
	var moves: Array = before.duplicate()
	if lack > 0:
		var cost: int = _buy_quote(view, good, lack, view["market"][good]["level"])["total"]
		if cost > int(me["money"]) - _dues(view):
			return {}
		gain -= cost
		moves.append(_move(view, "buy_good", {"good": good, "qty": lack}))
	gain -= _worth(view, good, qty - lack)
	moves.append(_move(view, "deliver", {"contract": c["id"], "qty": qty, "cow": 0}))
	return _plan(id, moves, gain, 0, false)


## Einen Teil vorab bringen, dann verdirbt er nicht im eigenen Speicher. Platzt der Auftrag, ist er weg,
## deshalb nur, wenn der Rest bis zur Frist wohl zusammenkommt: aus der eigenen Ernte oder mit Geld in der Hinterhand.
func _part_plan(view: Dictionary, c: Dictionary) -> Dictionary:
	if c["good"] == "cattle" or int(c["due_in"]) == 0:
		return {}
	var good: String = c["good"]
	var have: int = clampi(_free(view, good), 0, view["me"]["stock"][good])
	var rest: int = int(c["open"]) - have
	if have < 1 or rest < 1:
		return {}
	var sure: bool = _coming(view, good) >= rest * 5 / 4
	if not sure:
		sure = int(_buy_quote(view, good, rest, view["market"][good]["level"])["total"]) * 13 / 10 <= _budget(view)
	return _plan("deliver_part", [_move(view, "deliver", {"contract": c["id"], "qty": have, "cow": 0})], _worth(view, good, have) / 10 + 1, 0, false) if sure else {}


## Was diesen Sommer noch in den Speicher kommt, nach dem Zehnten.
func _coming(view: Dictionary, good: String) -> int:
	if view["season"] != SUMMER:
		return 0
	var sum: int = 0
	for field: Dictionary in view["me"]["fields"]:
		if field["harvested"] and data["crops"][field["crop"]]["good"] == good:
			var crop: Dictionary = data["crops"][field["crop"]]
			sum += int(crop["seed"]) * int(crop["yield_tenths"][view["harvest_grade"]]) * (int(field["soil"]) + int(data["rules"]["field"]["soil_offset"])) / 1000 * 9 / 10
	return sum


## Annehmen, ohne die Ware zu haben: Bis zur Frist soll der Preis fallen.
func _bet_plan(view: Dictionary, c: Dictionary, take: Dictionary) -> Dictionary:
	if not character["contract_bet"] or c["good"] == "cattle" or int(c["due_in"]) == 0:
		return {}
	var g: Dictionary = data["goods"][c["good"]]
	var grade: int = maxi(1, view["harvest_grade"])
	var later: int = int(c["qty"]) * int(g["base"]) * int(g["season"][(int(view["season"]) + 1) % 4]) * int(g["harvest"][grade]) / (10000 * int(g["lot"])) * 106 / 100
	return _plan("bet", [take], int(c["price"]) + _honour(view, true) - later, int(c["price"]) / 5, false)


## Gesucht wird eine Kuh, und auf dem Viehmarkt steht eine, die nach allem Anschein passt.
func _hunt_plan(view: Dictionary, c: Dictionary, take: Dictionary) -> Dictionary:
	if c["good"] != "cattle" or int(c["due_in"]) == 0 or not character["trade_cows"] or (character["omens"]["colors"] as Array).has(c["color"]):
		return {}
	var best: Dictionary = {}
	for offer: Dictionary in view["offers"]:
		var age: Dictionary = offer["spans"]["age"]
		if offer["adult"] and not offer["blocked"] and offer["color"] == c["color"] and not age["said"] and int(age["to"]) / 4 <= int(c["max_years"]) and (best.is_empty() or int(offer["ask"]) < int(best["ask"])):
			best = offer
	if best.is_empty() or int(best["ask"]) > int(view["me"]["money"]) - _dues(view):
		return {}
	return _plan("hunt_cow", [take, _move(view, "buy_cows", {"cows": [best["id"]]})], int(c["price"]) + _honour(view, true) - int(best["ask"]), 40, false)


## Eigener Zettel: Wem im Winter Hafer für die Saat fehlt, der bietet etwas mehr, als der Markt zahlt, und zahlt weniger, als er nimmt.
func _plans_post(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	if int(character["posts"]) == 0 or view["season"] != WINTER or view["office"]["post"]["reason"] != "" or int(view["office"]["post"]["due_max"]["oats"]) < 1:
		return []
	var free: int = (me["fields"] as Array).filter(func(f: Dictionary) -> bool: return f["crop"] == "").size()
	var lack: int = maxi(0, free - (me["fields"] as Array).size() / 3) * int(data["crops"]["oats"]["seed"]) - int(me["stock"]["oats"])
	var price: int = Market.worth(data, "oats", lack, view["market"]["oats"]["level"]) * int(character["posts"]) / 100
	if lack <= 0 or price < 1 or price > _budget(view):
		return []
	return [_plan("post", [_move(view, "post_contract", {"good": "oats", "qty": lack, "price": price, "due_in": 1})])]


## Was der Vogt zu hören bekommt. Ob einer schummelt, ist Charaktersache; die Chance nennt die Sicht.
func _plans_bailiff(view: Dictionary) -> Array:
	var b: Dictionary = view["bailiff"]
	if b.is_empty() or b["answer"] != "":
		return []
	var honest: Array = []
	var tricks: Array = []
	for c: Dictionary in b["choices"]:
		var plan: Dictionary = _plan("bailiff", [_move(view, "bailiff", {"answer": c["id"]})], -(int(c["good"]) * int(c["percent"]) + int(c["bad"]) * (100 - int(c["percent"]))) / 100)
		if c["safe"]:
			honest.append(plan)
		elif int(c["percent"]) >= int(character["cheat_from"]) and (c["id"] != "hide_cow" or not (view["me"]["cows"] as Array).is_empty()):
			tricks.append(plan)
	return tricks if not tricks.is_empty() and Rng.chance(_rng, character["cheat"]) else honest


func _plans_end(view: Dictionary) -> Array:
	return [_plan("end", [_move(view, "end_turn")])]
