extends "res://control/controller.gd"
## Computerspieler nach festen Regeln. plaene() rechnet gültige Möglichkeiten aus, waehle() entscheidet nach Charakter.
## Er sieht nur die Sicht seines Hofs. Ein späteres Sprachmodell braucht nur waehle() zu ersetzen.
##
## Ein Plan: {id, moves, gain, risk, cows, omen, next}
## gain und risk in Pfennig, next = nach diesem Plan zum nächsten Arbeitsschritt weitergehen.

const Rng := preload("res://core/rng.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Neighbours := preload("res://core/neighbours.gd")

const SPRING: int = 0
const SUMMER: int = 1
const AUTUMN: int = 2
const WINTER: int = 3
const STAGES: Array[String] = ["corvee", "care", "summer", "sow", "visit", "goods", "sell_cows", "buy_cows", "neighbours", "care", "hay", "hands", "land", "manure", "end"]

var data: Dictionary
var character: Dictionary
var _round: int = -1
var _stage: int = 0
var _bought: int = 0
var _tried: Array = []
var _chatty: bool = false
var _fed_up: bool = false
var _rng: Array = []


func _init(epoch: Dictionary, who: Dictionary) -> void:
	data = epoch
	character = who


func next_moves(view: Dictionary) -> Array:
	if int(view["round"]) != _round:
		_round = view["round"]
		_stage = 0
		_bought = 0
		_tried = []
		_rng = Rng.seeded(int(view["public_code"]) * 1000 + int(view["round"]) * 10 + int(view["farm"]))
		_chatty = Rng.chance(_rng, character["near_percent"])
	if (view["deal"] as Dictionary).is_empty():
		_fed_up = false
	while true:
		var plans: Array = plaene(view)
		var plan: Dictionary = plans[waehle(view, plans)]
		if plan["next"]:
			_stage += 1
		if plan["id"] == "shake_buy":
			_bought += 1
		if plan["id"].begins_with("offer_") or plan["id"] == "near_offer" or plan["id"] == "near_ask":
			_tried.append(plan["moves"][0]["cow"])
		if not (plan["moves"] as Array).is_empty():
			return plan["moves"]
	return []


func to_data() -> Dictionary:
	return {"round": _round, "stage": _stage, "bought": _bought, "tried": _tried.duplicate(), "chatty": _chatty, "fed_up": _fed_up, "rng": _rng.duplicate()}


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
	_bought = saved["bought"]
	_tried = saved["tried"]
	_chatty = saved["chatty"]
	_fed_up = saved["fed_up"]
	_rng = saved["rng"]


func rejected(_move: Dictionary, _reason: String) -> void:
	_fed_up = true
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
	if not (view["deal"] as Dictionary).is_empty():
		return _plans_deal(view)
	if not (view["negotiation"] as Dictionary).is_empty():
		return _plans_haggle(view)
	while _stage < STAGES.size() - 1:
		var plans: Array = call("_plans_" + STAGES[_stage], view)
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


func _price(view: Dictionary, good: String) -> int:
	return maxi(1, view["market"][good]["price"])


## Genauer Kaufpreis samt neuem Preisstand. Schätzen reicht nicht: Schon der eigene Kauf davor hebt den Preis.
func _buy_quote(view: Dictionary, good: String, qty: int, level: int) -> Dictionary:
	return Market.quote(data, {"market": {good: {"level": level}}, "farms": view["farms"]}, good, qty, true, view["market"][good]["buy_percent"])


func _eaters(me: Dictionary) -> int:
	return int(me["people"]) + maxi(int(me["hands"]), int(me["hands_next"]))


## Was bis Martini sicher noch abgeht, damit niemand Kühe vom Zins kauft.
func _dues(view: Dictionary) -> int:
	var me: Dictionary = view["me"]
	var sum: int = int(me["hands"]) * int(me["hand_wage"])
	if view["season"] == AUTUMN:
		sum += int(me["rent"])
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
		need += (me["meadows"] as Array).size() * _work("mow")
		for field: Dictionary in me["fields"]:
			need += _work("harvest") if field["crop"] != "" else 0
	elif view["season"] == AUTUMN:
		need += (me["fields"] as Array).size() / 3 * _work("sow") + (_work("market_day") if character["trade_cows"] else 0)
	return need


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
			jobs.append([amount * 9 / 10 * _price(view, crop["good"]), _move(view, "harvest", {"field": i})])
	for i: int in (me["meadows"] as Array).size():
		if not me["meadows"][i]["mowed"]:
			var needed: bool = i * 2 < (me["cows"] as Array).size()
			jobs.append([int(data["rules"]["field"]["hay_per_meadow"]) * _price(view, "hay") + (300 if needed else 0), _move(view, "mow", {"meadow": i})])
	if jobs.is_empty():
		return []
	jobs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0] if a[0] != b[0] else str(a[1]) < str(b[1]))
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
		var cost: int = _work(job[1]["type"])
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
		plan["gain"] = (plan["moves"] as Array).size() * 12 * _price(view, data["crops"][crop_id]["good"])
		# Ob man Felder ruhen lässt, ist Glaubenssache, keine Rechnung einer einzelnen Runde.
		if (variant[0] == "sow_rest") == rests:
			plan["gain"] += 4000
		plans.append(plan)
	return plans


func _sow_plan(view: Dictionary, crop_id: String, free: Array, count: int) -> Dictionary:
	var me: Dictionary = view["me"]
	var crop: Dictionary = data["crops"][crop_id]
	var seed_: int = crop["seed"]
	var stock: int = me["stock"][crop["good"]]
	var money: int = int(me["money"]) - _dues(view)
	var days: int = me["days"]
	var level: int = view["market"][crop["good"]]["level"]
	var moves: Array = []
	for k: int in mini(count, free.size()):
		if days < _work("sow"):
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
		days -= _work("sow")
		moves.append(_move(view, "sow", {"field": free[k][1], "crop": crop_id}))
	return _plan("sow", moves)


func _plans_visit(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var days_left: int = int(me["days"]) - _work("market_day")
	if me["market_day"] or days_left < 0:
		return []
	var goods_value: int = 0
	for good: String in me["stock"]:
		goods_value += maxi(0, _spare(view, good)) * _price(view, good)
	var gain: int = goods_value * 12 / 100
	var omen: bool = false
	var has_market: bool = view["traders"].any(func(t: Dictionary) -> bool: return t["place"] == "market")
	if character["trade_cows"] and has_market and days_left >= 1:
		gain += 120
		omen = _bad_day(view)
	return [_plan("stay", []), _plan("market", [_move(view, "market_day")], gain, 0, true, 1 if has_market else 0, omen)]


func _bad_day(view: Dictionary) -> bool:
	var omens: Dictionary = character["omens"]
	var mod: int = omens["rounds_mod"]
	return (omens["weather"] as Array).has(view["weather"]) or (mod > 0 and (int(view["round"]) + 1) % mod == 0)


## Was übrig ist, wenn Essen, Saat und Winterfutter zurückgelegt sind.
func _spare(view: Dictionary, good: String) -> int:
	var me: Dictionary = view["me"]
	var stock: Dictionary = me["stock"]
	var season: int = view["season"]
	var food: int = _eaters(me) * int(data["rules"]["food"]["per_person"]) * int([1, 0, 3, 2][season]) * 108 / 100
	var seed_oats: int = 0
	if season == AUTUMN or season == WINTER:
		for field: Dictionary in me["fields"]:
			seed_oats += 11 if field["crop"] == "" else 0
		if character["rest_fields"]:
			seed_oats = maxi(0, seed_oats - (me["fields"] as Array).size() / 3 * 11)
	match good:
		"rye":
			return int(stock["rye"]) - food
		"oats":
			return int(stock["oats"]) - seed_oats - maxi(0, food - int(stock["rye"]))
		"hay":
			return int(stock["hay"]) - _hay_need(view) if season == WINTER else 0
	return stock[good]


func _hay_need(view: Dictionary) -> int:
	var percent: int = data["weather_by_id"][view["weather"]]["feed_percent"] if view["season"] == WINTER else 105
	var sum: int = 0
	for cow: Dictionary in view["me"]["cows"]:
		var known: Dictionary = {"age": 99 if cow["adult"] else 0, "quirks": cow["quirks"] if cow["revealed"] else cow["seen"].get("quirks", [])}
		sum += Cows.hay_need(data, known, percent)
	return sum


func _plans_goods(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var now: Array = []
	var later: Array = []
	var gain_hold: int = 0
	var value_held: int = 0
	var must: int = maxi(0, _dues(view) + 60 - int(me["money"]))
	for good: String in ["milk", "hay", "oats", "rye"]:
		var n: int = _spare(view, good)
		if n <= 0:
			continue
		now.append(_move(view, "sell_good", {"good": good, "qty": n}))
		var price: int = _price(view, good)
		var keeps: bool = (good == "rye" or good == "oats") and (view["season"] == AUTUMN or view["season"] == WINTER) and int(view["rounds"]) - int(view["round"]) > 3
		if not keeps:
			later.append(now[-1])
			must -= n * price * 85 / 100
			continue
		var forced: int = clampi(must * 100 / 80 / price + 1, 0, n) if must > 0 else 0
		if forced > 0:
			later.append(_move(view, "sell_good", {"good": good, "qty": forced}))
			must -= forced * price * 80 / 100
		var spring: int = int(data["goods"][good]["base"]) * int(data["goods"][good]["season"][SPRING]) / 100 * 92 / 100
		gain_hold += (n - forced) * (spring - price)
		value_held += (n - forced) * price
	if now.is_empty():
		return []
	return [_plan("sell_all", now), _plan("hold_grain", later, gain_hold * int(character["hold_grain"]) / 50, value_held * 12 / 100)]


# --- Vieh -----------------------------------------------------------------------------------------

func _cow_room(view: Dictionary) -> int:
	var fodder: int = (view["me"]["meadows"] as Array).size() * int(data["rules"]["field"]["hay_per_meadow"]) / int(data["rules"]["cow"]["hay_adult"])
	return mini(int(character["herd"]), fodder + (3 if int(character["cow_love"]) >= 50 else 2))


func _adults(view: Dictionary) -> int:
	return view["me"]["cows"].filter(func(c: Dictionary) -> bool: return c["adult"]).size()


func _plans_sell_cows(view: Dictionary) -> Array:
	if not character["trade_cows"] or int(view["rounds"]) - int(view["round"]) <= 2:
		return []
	var plans: Array = [_plan("sell_no_cow", [])]
	var spare: int = _adults(view) - _cow_room(view)
	var trader: int = _best_trader(view)
	if trader < 0:
		return []
	for cow: Dictionary in view["me"]["cows"]:
		if not cow["revealed"] or _tried.has(cow["id"]):
			continue
		var gain: int = _wish_to_sell(view, cow, spare)
		if gain > 0:
			var told: Array = [] if _dares_to_lie(view) else (cow["quirks"] as Array).duplicate()
			plans.append(_plan("offer_cow", [_move(view, "haggle_sell", {"cow": cow["id"], "trader": trader, "disclose": told})], gain, 0, false, -1))
	return plans if plans.size() > 1 else []


func _wish_to_sell(view: Dictionary, cow: Dictionary, spare: int) -> int:
	var gain: int = 0
	if int(cow["age"]) >= 38:
		gain += int(cow["value"]) / 3 + 40
	if (cow["quirks"] as Array).any(func(q: String) -> bool: return data["quirks"][q]["defect"]):
		gain += 60
	if spare > 0:
		gain += 150 - int(cow["value"]) / 20
	if character["flip"] and cow["adult"] and _adults(view) > 2:
		gain += 70
	return gain


## Flunkern nur, solange noch genug Ansehen zum Verbrauchen da ist.
func _dares_to_lie(view: Dictionary) -> bool:
	return character["conceal"] and int(view["me"]["reputation"]) >= 38


func _best_trader(view: Dictionary) -> int:
	var best: int = -1
	var best_score: int = -1
	for t: int in (view["traders"] as Array).size():
		var trader: Dictionary = view["traders"][t]
		if not trader["buys"] or (trader["place"] == "market" and not view["me"]["market_day"]):
			continue
		var kind: Dictionary = data["traders"][trader["type"]]
		var score: int = 100 + int(kind["buy"][0]) + int(kind["buy"][1]) + int(trader["attitude"]) * 15 - (int(kind["eye_percent"]) / 4 if character["conceal"] else 0)
		if score > best_score:
			best_score = score
			best = t
	return best


## Schätzt das Tier aus Blicken; wo der Blick fehlt, zählt die Angabe nur so weit, wie der Charakter ihr traut.
func estimate(offer: Dictionary) -> Dictionary:
	var typical: Dictionary = {"age": 30, "milk": 345, "health": 58, "temper": 50}
	var trust: int = character["trust_claims"]
	var known: Dictionary = {"weight": offer["weight"], "quirks": (offer["claims"]["quirks"] as Array).duplicate()}
	for aspect: String in Cows.ASPECTS:
		if offer["seen"].has(aspect):
			known[aspect] = (int(offer["seen"][aspect][0]) + int(offer["seen"][aspect][1])) / 2
		else:
			known[aspect] = (int(offer["claims"][aspect]) * trust + int(typical[aspect]) * (100 - trust)) / 100
	for id: String in offer["seen"].get("quirks", []):
		if not (known["quirks"] as Array).has(id):
			known["quirks"].append(id)
	return known


static func _looked(offer: Dictionary) -> int:
	var n: int = 0
	for aspect: String in Cows.ASPECTS:
		n += 1 if offer["seen"].has(aspect) else 0
	return n


func _estimate_value(view: Dictionary, offer: Dictionary) -> int:
	var doubt: int = (4 - _looked(offer)) * (100 - int(character["trust_claims"])) / 25
	return Cows.value(data, estimate(offer), view["market"]["cattle"]["level"]) * (100 - doubt) / 100


func _plans_buy_cows(view: Dictionary) -> Array:
	if not character["trade_cows"] or int(view["rounds"]) - int(view["round"]) <= 4:
		return []
	var me: Dictionary = view["me"]
	var room: int = _cow_room(view) - _adults(view) + (1 if character["flip"] else 0)
	var budget: int = int(me["money"]) - _dues(view) - int(character["reserve"])
	if room <= 0 or _bought >= int(character["max_buys"]) or int(me["days"]) < 1:
		return []
	var plans: Array = [_plan("buy_no_cow", [])]
	for offer: Dictionary in view["offers"]:
		if offer["blocked"] or _tried.has(offer["id"]) or (not offer["yard"] and not me["market_day"]):
			continue
		var value: int = _estimate_value(view, offer)
		var fair: int = value * (100 - int(character["margin"])) / 100
		var chance: int = fair - int(offer["ask"]) * 50 / 100
		if chance <= 0 or budget < mini(fair, offer["ask"]) * 8 / 10:
			continue
		var omen: bool = (character["omens"]["colors"] as Array).has(offer["color"])
		var looked: int = _looked(offer)
		if looked < mini(4, int(character["looks_per_cow"])) and (int(me["looks_free"]) > 0 or int(me["days"]) >= 3):
			# Wer schon hingesehen hat, sieht lieber zu Ende hin, statt überall nur einmal zu gucken.
			plans.append(_plan("look", [_move(view, "look", {"cow": offer["id"], "aspect": _next_aspect(offer)})], chance + looked * 60, 0, false, 0, omen))
		else:
			plans.append(_plan("offer_buy", [_move(view, "haggle_buy", {"cow": offer["id"]})], chance, value * (4 - looked) * 4 / 100, false, 1, omen))
	return plans


static func _next_aspect(offer: Dictionary) -> String:
	for aspect: String in ["health", "age", "milk", "temper"]:
		if not offer["seen"].has(aspect):
			return aspect
	return "health"


func _plans_hay(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	if view["season"] != WINTER and view["season"] != AUTUMN:
		return []
	var lack: int = _hay_need(view) - int(me["stock"]["hay"])
	if lack <= 0:
		return []
	var level: int = view["market"]["hay"]["level"]
	var cost: int = _buy_quote(view, "hay", lack, level)["total"]
	var spare_money: int = int(me["money"]) - _dues(view)
	var plans: Array = [_plan("hope_for_hay", [], -cost * (12 if view["season"] == AUTUMN else 30) / 10)]
	if spare_money >= cost:
		plans.append(_plan("buy_hay", [_move(view, "buy_good", {"good": "hay", "qty": lack})], -cost, 0, true, 1))
	elif view["season"] == WINTER:
		var some: int = lack - 1
		while some > 0 and int(_buy_quote(view, "hay", some, level)["total"]) > spare_money:
			some -= 1
		if some > 0:
			plans.append(_plan("buy_some_hay", [_move(view, "buy_good", {"good": "hay", "qty": some})], -cost * 2, 0, true, 1))
	# Lieber die schlechteste Kuh verkaufen als alle hungern lassen.
	var worst: Dictionary = {}
	for cow: Dictionary in me["cows"]:
		if cow["revealed"] and (worst.is_empty() or int(cow["value"]) < int(worst["value"])):
			worst = cow
	if not worst.is_empty() and (me["cows"] as Array).size() > 1:
		plans.append(_plan("cull", [_move(view, "quick_sell_cow", {"cow": worst["id"]})], -int(worst["value"]) * 4 / 10 - 60, 0, false, -1))
	return plans


# --- Leute, Land, Mist ----------------------------------------------------------------------------

func _plans_hands(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	if view["season"] != AUTUMN or int(me["hands_next"]) >= int(character["hands"]) or int(view["rounds"]) - int(view["round"]) < 5:
		return []
	if int(me["reputation"]) < int(data["rules"]["labor"]["hand_reputation_min"]):
		return []
	var year_cost: int = 4 * int(me["hand_wage"]) + 12 * _price(view, "rye")
	if int(me["money"]) - _dues(view) < year_cost / 2:
		return []
	var fields: int = (me["fields"] as Array).size() * 2 / 3
	var cows: int = _adults(view)
	var own: int = int(me["people"]) * _work("days_per_person") + int(me["hands_next"]) * _work("hand_days")
	var summer: int = fields * _work("harvest") + (me["meadows"] as Array).size() * _work("mow") + cows + 2
	var autumn: int = cows + fields + 9
	# Freie Tage im übrigen Jahr bringen auch etwas: mehr Blicke, mehr Mist auf dem Feld.
	var gain: int = (maxi(0, summer - own) + maxi(0, autumn - own)) * 20 + 200 - year_cost
	return [_plan("no_hand", []), _plan("hire_hand", [_move(view, "hire_hand")], gain, 60, false)]


func _plans_land(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var price: int = data["rules"]["lord"]["land_price"]
	var years: int = (int(view["rounds"]) - int(view["round"])) / 4
	if view["season"] != WINTER or me["land_bid"] != "" or years < 2 or int(me["money"]) < price + int(character["reserve"]) / 2:
		return []
	var gain: int = years * (170 if character["land"] == "field" else 120) - price
	return [_plan("no_land", []), _plan("ask_land", [_move(view, "ask_land", {"kind": character["land"]})], gain, 80)]


func _plans_manure(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var loads: int = int(me["manure"]) / int(data["rules"]["field"]["manure_per_field"])
	var days: int = me["days"]
	var order: Array = []
	for i: int in (me["fields"] as Array).size():
		if not me["fields"][i]["manured"]:
			order.append([me["fields"][i]["soil"], i])
	order.sort()
	var moves: Array = []
	for entry: Array in order:
		if loads > 0 and days >= _work("manure") and int(entry[0]) < int(data["rules"]["field"]["soil_max"]):
			moves.append(_move(view, "manure", {"field": entry[1]}))
			loads -= 1
			days -= _work("manure")
	return [] if moves.is_empty() else [_plan("manure", moves)]


func _plans_end(view: Dictionary) -> Array:
	return [_plan("end", [_move(view, "end_turn")])]


# --- Feilschen ------------------------------------------------------------------------------------

func _plans_haggle(view: Dictionary) -> Array:
	var n: Dictionary = view["negotiation"]
	return _plans_haggle_buy(view, n) if n["mode"] == "buy" else _plans_haggle_sell(view, n)


func _silence_plan(view: Dictionary, n: Dictionary, surplus: int) -> Dictionary:
	var kind: Dictionary = data["traders"][view["traders"][n["trader"]]["type"]]
	var likely: int = maxi(5, int(kind["silence_percent"]) - int(n["silences"]) * int(data["rules"]["haggle"]["silence_fade"]))
	return _plan("silence", [_move(view, "silence")], surplus + int(n["price"]) * likely / 1000, int(n["price"]) * (3 - int(n["mood"])) / 50, false)


func _plans_haggle_buy(view: Dictionary, n: Dictionary) -> Array:
	var offer: Dictionary = {}
	for o: Dictionary in view["offers"]:
		if o["id"] == n["cow"]:
			offer = o
	var price: int = n["price"]
	var value: int = _estimate_value(view, offer)
	var budget: int = int(view["me"]["money"]) - _dues(view) - int(character["reserve"]) / 2
	var top: int = mini(value * (100 - int(character["margin"])) / 100, budget)
	var surplus: int = maxi(1, value - price) if price <= top else -20
	var plans: Array = [_plan("leave", [_move(view, "walk")], 0, 0, false)]
	if price <= top:
		plans.append(_plan("shake_buy", [_move(view, "shake")], surplus + 1, 0, false))
	if n["status"] != "open":
		return plans
	var mood: int = n["mood"]
	if character["complains"]:
		for what: String in _faults(offer, n):
			plans.append(_plan("complain", [_move(view, "complain", {"what": what})], surplus + 30 + price * 9 / 100, 0, false))
	if int(n["silences"]) < int(character["silences"]) and mood >= 1:
		plans.append(_silence_plan(view, n, surplus + (30 if surplus < 0 else 0)))
	var goal: int = mini(price, top)
	var last: int = n["last_bid"]
	var bid: int = mini(goal, mini(price, value) * int(character["open_percent"]) / 100 if last == 0 else last + maxi(1, (goal - last) * 45 / 100))
	if mood >= 1 and bid > last and bid < price:
		plans.append(_plan("bid", [_move(view, "bid", {"amount": bid})], surplus + (30 if surplus < 0 else 0) + (price - bid) * 30 / 100, price * (3 - mood) / 40, false))
	if character["walks"] and not n["called_back"] and mood <= 1 and price * 10 > top * 8:
		plans.append(_plan("walk_bluff", [_move(view, "walk")], maxi(0, surplus) + price * 5 / 100, maxi(0, surplus) / 2, false))
	return plans


## Nur Mängel, die man wirklich gesehen hat.
func _faults(offer: Dictionary, n: Dictionary) -> Array:
	var out: Array = []
	var fault: Dictionary = data["rules"]["haggle"]["fault"]
	for aspect: String in Cows.ASPECTS:
		if (n["named"] as Array).has(aspect) or not offer["seen"].has(aspect):
			continue
		var claim: int = offer["claims"][aspect]
		var middle: int = (int(offer["seen"][aspect][0]) + int(offer["seen"][aspect][1])) / 2
		if (aspect == "age" and middle - claim >= int(fault["age"])) or (aspect != "age" and claim - middle >= int(fault[aspect])):
			out.append(aspect)
	for id: String in offer["seen"].get("quirks", []):
		if data["quirks"][id]["defect"] and not (n["named"] as Array).has(id) and not (offer["claims"]["quirks"] as Array).has(id):
			out.append(id)
	return out


func _plans_haggle_sell(view: Dictionary, n: Dictionary) -> Array:
	var cow: Dictionary = {}
	for c: Dictionary in view["me"]["cows"]:
		if c["id"] == n["cow"]:
			cow = c
	var price: int = n["price"]
	var value: int = cow["value"]
	var bottom: int = value * (72 if character["flip"] else 76) / 100
	var surplus: int = price - bottom
	var plans: Array = [_plan("leave", [_move(view, "walk")], 0, 0, false)]
	if surplus >= 0:
		plans.append(_plan("shake_sell", [_move(view, "shake")], surplus + 1, 0, false))
	if n["status"] != "open":
		return plans
	surplus = maxi(surplus, 0)
	var mood: int = n["mood"]
	if character["complains"]:
		for aspect: String in Cows.ASPECTS:
			var limit: int = data["rules"]["haggle"]["praise"][aspect]
			var good: bool = int(cow["age"]) <= limit if aspect == "age" else int(cow[aspect]) >= limit
			if good and not (n["named"] as Array).has(aspect):
				plans.append(_plan("praise", [_move(view, "complain", {"what": aspect})], surplus + 30 + price * 9 / 100, 0, false))
	if int(n["silences"]) < int(character["silences"]) and mood >= 1:
		plans.append(_silence_plan(view, n, surplus))
	var last: int = n["last_bid"]
	var demand: int = maxi(price + 1, value * 115 / 100) if last == 0 else last - maxi(1, (last - maxi(price, bottom)) * 40 / 100)
	if mood >= 1 and demand > price:
		plans.append(_plan("demand", [_move(view, "bid", {"amount": demand})], surplus + (demand - price) * 30 / 100, price * (3 - mood) / 40, false))
	return plans


# --- Handel mit den Nachbarn ------------------------------------------------------------------------

func _plans_neighbours(view: Dictionary) -> Array:
	var me: Dictionary = view["me"]
	var rules: Dictionary = data["rules"]["neighbours"]
	if not _chatty or not character["trade_cows"] or int(view["rounds"]) - int(view["round"]) <= 4 or _bad_day(view):
		return []
	if int(me["deals"]) >= int(rules["deals_per_turn"]) or int(me["days"]) < int(rules["visit_days"]):
		return []
	var plans: Array = [_plan("near_none", [])]
	var spare: int = _adults(view) - _cow_room(view)
	var budget: int = int(me["money"]) - _dues(view) - int(character["reserve"])
	if spare < 0 and int(me["cows"].size()) < int(rules["stall_places"]):
		for i: int in (view["farms"] as Array).size():
			var cow: Dictionary = _best_of_herd(view, i)
			if cow.is_empty():
				continue
			var guess: int = _typical_value(view, cow)
			if budget >= guess * 8 / 10:
				plans.append(_plan("near_ask", [_move(view, "ask_cow", {"cow": cow["id"], "to": i, "price": 0, "quick": false})],
					guess * (int(character["near_buy"]) - 85) / 100 + 15 + int(view["farms"][i]["attitude"]) * 15, 0, false, 1))
	var buyer: int = _roomiest(view)
	if buyer >= 0 and _adults(view) > 2:
		for cow: Dictionary in me["cows"]:
			if not cow["revealed"] or not cow["adult"] or _tried.has(cow["id"]):
				continue
			var wish: int = _wish_to_sell(view, cow, spare)
			if wish > 0:
				plans.append(_plan("near_offer", [_move(view, "offer_cow", {"cow": cow["id"], "to": buyer, "price": _first_demand(view, cow), "disclose": _told(view, cow), "quick": false})], wish / 2, 0, false, -1))
	return plans if plans.size() > 1 else []


func _plain(farm: Dictionary) -> int:
	return farm["herd"].filter(func(c: Dictionary) -> bool: return c["adult"]).size()


## Ein Tier, nach dem sich zu fragen lohnt. Wer nur zwei Kühe hat, gibt keine her.
func _best_of_herd(view: Dictionary, i: int) -> Dictionary:
	var farm: Dictionary = view["farms"][i]
	var best: Dictionary = {}
	if i == int(view["farm"]) or not farm["alive"] or not farm["has_time"] or int(farm["grudge"]) < 0 or _plain(farm) <= 2:
		return best
	for cow: Dictionary in farm["herd"]:
		if not cow["adult"] or cow["new"] or _tried.has(cow["id"]) or (character["omens"]["colors"] as Array).has(cow["color"]):
			continue
		if best.is_empty() or _typical_value(view, cow) > _typical_value(view, best):
			best = cow
	return best


## Der Hof, bei dem am ehesten noch Platz im Stall ist.
func _roomiest(view: Dictionary) -> int:
	var best: int = -1
	var best_room: int = -99
	for i: int in (view["farms"] as Array).size():
		var farm: Dictionary = view["farms"][i]
		if i == int(view["farm"]) or not farm["alive"] or not farm["has_time"] or not farm["has_room"] or int(farm["attitude"]) < 0:
			continue
		var room: int = int(farm["meadows"]) * 2 - _plain(farm)
		if room > best_room:
			best_room = room
			best = i
	return best


## Was man über ein fremdes Tier annimmt, solange man nur übern Zaun guckt: Durchschnitt seiner Rasse.
func _guess(animal: Dictionary, seen: Dictionary, told: Array) -> Dictionary:
	var breed: Dictionary = data["breeds"][animal["breed"]]
	var out: Dictionary = {"age": 30, "weight": animal["weight"], "quirks": told.duplicate()}
	for aspect: String in ["milk", "health", "temper"]:
		out[aspect] = (int(breed[aspect][0]) + int(breed[aspect][1])) / 2
	for aspect: String in Cows.ASPECTS:
		if seen.has(aspect):
			out[aspect] = (int(seen[aspect][0]) + int(seen[aspect][1])) / 2
	for id: String in seen.get("quirks", []):
		if not (out["quirks"] as Array).has(id):
			out["quirks"].append(id)
	return out


func _typical_value(view: Dictionary, animal: Dictionary) -> int:
	return Cows.value(data, _guess(animal, {}, []), view["market"]["cattle"]["level"])


func _told(view: Dictionary, cow: Dictionary) -> Array:
	return [] if _dares_to_lie(view) else (cow["quirks"] as Array).duplicate()


## Verlangt wird nach dem, was der Nachbar zu hören bekommt.
func _first_demand(view: Dictionary, cow: Dictionary) -> int:
	var shown: Dictionary = cow.duplicate(true)
	shown["quirks"] = _told(view, cow)
	return maxi(12, Cows.value(data, shown, view["market"]["cattle"]["level"]) * int(character["near_sell"]) / 100 * 125 / 100)


func _plans_deal(view: Dictionary) -> Array:
	var d: Dictionary = view["deal"]
	var other: int = d["buyer"] if d["seller"] == view["farm"] else d["seller"]
	var leave: Dictionary = _plan("near_walk", [_move(view, "walk")], 0, 0, false)
	if _fed_up or not character["trade_cows"] or int(view["farms"][other]["grudge"]) < 0 or _bad_day(view):
		return [leave]
	return [leave] + (_plans_deal_sell(view, d) if d["seller"] == view["farm"] else _plans_deal_buy(view, d))


func _plans_deal_sell(view: Dictionary, d: Dictionary) -> Array:
	var cow: Dictionary = {}
	for c: Dictionary in view["me"]["cows"]:
		if c["id"] == d["cow"]:
			cow = c
	var bottom: int = int(cow["value"]) * int(character["near_sell"]) / 100
	var bid: int = d["bid"]
	if _adults(view) <= 2 and d["opener"] != view["farm"]:
		return []
	if bid >= bottom and (d["quick"] or d["status"] == Neighbours.OPEN):
		return [_plan("near_shake", [_move(view, "shake")], bid - bottom + 60, 0, false)]
	if d["quick"]:
		return []
	if d["status"] == Neighbours.ASKED:
		return [_plan("near_answer", [_move(view, "answer_ask", {"price": maxi(_first_demand(view, cow), maxi(bottom, bid)), "disclose": _told(view, cow)})], 60, 0, false)]
	var floor_: int = maxi(bottom, bid)
	var price: int = d["price"]
	# Pfennigweise nachgeben hält nur auf. Der letzte Schritt geht gleich bis zur Untergrenze.
	if price > floor_:
		return [_plan("near_demand", [_move(view, "bid", {"amount": maxi(floor_, price - maxi(price / 25, (price - floor_) * 45 / 100))})], 60, 0, false)]
	return [_plan("near_silence", [_move(view, "silence")], 40, 0, false)] if int(d["mood"]) >= 3 else []


func _plans_deal_buy(view: Dictionary, d: Dictionary) -> Array:
	var animal: Dictionary = d["animal"]
	if (character["omens"]["colors"] as Array).has(animal["color"]) or _cow_room(view) - _adults(view) + (1 if character["flip"] else 0) <= 0:
		return []
	var seen: Dictionary = d["seen"]
	var price: int = d["price"]
	var level: int = view["market"]["cattle"]["level"]
	var looked: int = (d["looked"] as Array).size()
	var typical: int = _typical_value(view, animal)
	var value: int = Cows.value(data, _guess(animal, seen, d["told"]), level)
	# Aufs Doppelte hinaus lohnt kein Hinsehen. Wer viel für Kühe übrig hat, zahlt nur für gute Tiere mehr.
	var share: int = int(character["near_buy"]) if value >= typical or int(character["near_buy"]) <= 95 else 95
	var budget: int = int(view["me"]["money"]) - _dues(view) - int(character["reserve"]) / 2
	var top: int = mini(value * (share - (3 - mini(looked, 3)) * int(character["risk"]) / 25) / 100, budget)
	if price > maxi(value, typical) * 2 or budget < typical / 2:
		return []
	if d["quick"]:
		return [_plan("near_shake", [_move(view, "shake")], top - price + 60, 0, false)] if price <= top else []
	var plans: Array = []
	if looked < mini(3, int(character["looks_per_cow"])) and int(d["looks"]) > 0:
		return [_plan("near_look", [_move(view, "look", {"cow": d["cow"], "aspect": _next_aspect({"seen": seen})})], 80, 0, false)]
	if character["complains"]:
		for what: String in Cows.ASPECTS + data["quirk_list_ids"]:
			if not (d["named"] as Array).has(what) and Neighbours.proven(data, seen, d["told"], what):
				plans.append(_plan("near_complain", [_move(view, "complain", {"what": what})], 100 + price / 10, 0, false))
	if price <= top:
		plans.append(_plan("near_shake", [_move(view, "shake")], 40 + (60 if int(d["mood"]) == 0 else 0) + (top - price) / 4, 0, false))
	var goal: int = mini(price, top)
	var last: int = d["bid"]
	var bid: int = mini(goal, mini(price, top) * int(character["open_percent"]) / 100 if last == 0 else last + maxi(price / 25, (goal - last) * 50 / 100))
	if bid > last and bid < price and int(d["mood"]) >= 1:
		plans.append(_plan("near_bid", [_move(view, "bid", {"amount": bid})], 45 + (price - bid) / 4, 0, false))
	return plans
