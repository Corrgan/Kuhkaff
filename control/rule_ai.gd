extends "res://control/controller.gd"
## Computerspieler nach festen Regeln. plaene() rechnet gültige Möglichkeiten aus, waehle() entscheidet nach Charakter.
## Er sieht nur die Sicht seines Hofs. Ein späteres Sprachmodell braucht nur waehle() zu ersetzen.
##
## Ein Plan: {id, moves, gain, risk, cows, omen, next}
## gain und risk in Pfennig, next = nach diesem Plan zum nächsten Arbeitsschritt weitergehen.

const Rng := preload("res://core/rng.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")

const SPRING: int = 0
const SUMMER: int = 1
const AUTUMN: int = 2
const WINTER: int = 3
const STAGES: Array[String] = ["corvee", "care", "summer", "sow", "goods", "sell_cows", "buy_cows", "care", "hay", "hands", "land", "manure", "bailiff", "end"]

var data: Dictionary
var character: Dictionary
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
		need += (me["fields"] as Array).size() / 3 * _work("sow") + (2 * _work("look") if character["looks"] else 0)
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
		var known: Dictionary = {"age": 99 if cow["adult"] else 0, "quirks": cow["quirks"] if cow["revealed"] else cow["info"]["found"]}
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
		plans.append(_plan("cull", [_move(view, "sell_cows", {"cows": [worst["id"]]})], int(worst["day_price"]) - int(worst["value"]) - 60, 0, false, -1))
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
