extends RefCounted
## Kuhhandel von Hof zu Hof. Beide Seiten entscheiden selbst, deshalb gibt es hier keine geheime Schmerzgrenze.
## state.deal ist die laufende Verhandlung, leer = keine. Solange sie läuft, ist deal.turn am Zug.
##
## Was der Käufer erfährt, kommt nur aus zwei Quellen: told (Worte des Verkäufers) und seen (eigene Blicke).
## Ob eine Behauptung stimmt, darf keine Antwort des Kerns verraten – auch kein abgelehnter Zug und keine Meldung.

const Cows := preload("res://core/cows.gd")
const Closing := preload("res://core/closing.gd")
const Haggle := preload("res://core/haggle.gd")

const ASKED: String = "asked"
const OPEN: String = "open"
const OPENERS: Array[String] = ["offer_cow", "ask_cow"]
const REPLIES: Array[String] = ["answer_ask", "look", "bid", "complain", "silence", "walk", "shake"]


static func rules(data: Dictionary) -> Dictionary:
	return data["rules"]["neighbours"]


static func own_cow(farm: Dictionary, id: int) -> Dictionary:
	for cow: Dictionary in farm["cows"]:
		if int(cow["id"]) == id:
			return cow
	return {}


static func has_room(data: Dictionary, farm: Dictionary) -> bool:
	return (farm["cows"] as Array).size() < int(rules(data)["stall_places"])


## Wie oft ein Hof je Runde angesprochen werden darf, ist begrenzt. Sonst redet er bei acht Höfen nur noch.
static func has_time(data: Dictionary, farm: Dictionary) -> bool:
	return farm["alive"] and int(farm["visited"]) < int(rules(data)["visits_per_round"])


# --- Prüfen (leerer Text = erlaubt) -----------------------------------------------------------------

static func check_open(data: Dictionary, state: Dictionary, move: Dictionary) -> String:
	var me: Dictionary = state["farms"][move["farm"]]
	var other: int = move["to"]
	if other < 0 or other >= (state["farms"] as Array).size() or other == int(move["farm"]) or not state["farms"][other]["alive"]:
		return "no_such_farm"
	var them: Dictionary = state["farms"][other]
	var selling: bool = move["type"] == "offer_cow"
	var cow: Dictionary = own_cow(me if selling else them, move["cow"])
	if cow.is_empty():
		return "no_such_cow"
	if not Cows.is_adult(data, cow):
		return "cow_too_young"
	if not cow["revealed"]:
		return "cow_too_new"
	if (me["blocked"] as Array).has(_key(move["cow"], other)):
		return "neighbour_done"
	if int(me["deals"]) >= int(rules(data)["deals_per_turn"]):
		return "deals_used"
	if not has_time(data, them):
		return "neighbour_busy"
	if not has_room(data, them if selling else me):
		return "no_stall"
	var price: int = move["price"]
	if price < 0 or price > int(data["rules"]["haggle"]["demand_max"]) or (price == 0 and (selling or move["quick"])):
		return "bad_quantity"
	if not selling and price > int(me["money"]):
		return "no_money"
	if selling:
		if move["quick"] and not (move["disclose"] as Array).is_empty():
			return "quick_deal"
		if not _told_fits(cow, move["disclose"]):
			return "no_such_quirk"
	return "" if int(me["days"]) >= int(rules(data)["visit_days"]) else "no_days"


## Nur der Verkäufer bekommt diese Ablehnung zu sehen, und er kennt sein Tier.
static func _told_fits(cow: Dictionary, told: Array) -> bool:
	for i: int in told.size():
		if typeof(told[i]) != TYPE_STRING or not (cow["quirks"] as Array).has(told[i]) or told.find(told[i]) != i:
			return false
	return true


static func check_reply(data: Dictionary, state: Dictionary, move: Dictionary) -> String:
	var d: Dictionary = state["deal"]
	var type: String = move["type"]
	if not REPLIES.has(type):
		return "negotiation_open"
	if type == "walk":
		return ""
	var me: Dictionary = state["farms"][move["farm"]]
	var buying: bool = int(move["farm"]) == int(d["buyer"])
	if d["status"] == ASKED:
		if type != "answer_ask":
			return "must_answer"
		if int(move["price"]) < 1 or int(move["price"]) > int(data["rules"]["haggle"]["demand_max"]):
			return "bad_quantity"
		if int(move["price"]) < int(d["bid"]):
			return "bid_below_offer"
		return "" if _told_fits(own_cow(me, d["cow"]), move["disclose"]) else "no_such_quirk"
	if type == "answer_ask":
		return "already_done"
	if type == "shake":
		if not buying:
			return "" if int(d["bid"]) > 0 else "no_bid_yet"
		return "" if int(me["money"]) >= int(d["price"]) else "no_money"
	if d["quick"]:
		return "quick_deal"
	match type:
		"look":
			if not buying or int(move["cow"]) != int(d["cow"]):
				return "no_such_cow"
			if not Cows.ASPECTS.has(move["aspect"]):
				return "no_such_aspect"
			return "" if int(d["looks"]) > 0 else "no_looks"
		"bid":
			if int(move["amount"]) < 1 or int(move["amount"]) > int(data["rules"]["haggle"]["demand_max"]):
				return "bad_quantity"
			if buying and int(move["amount"]) > int(me["money"]):
				return "no_money"
			return Haggle.check_bid({"mode": "buy" if buying else "sell", "last_bid": d["bid"] if buying else d["price"], "price": d["price"] if buying else d["bid"]}, move["amount"])
		"complain":
			if not buying:
				return "only_buyer"
			if not Cows.ASPECTS.has(move["what"]) and not data["quirks"].has(move["what"]):
				return "no_such_aspect"
			return "already_done" if (d["named"] as Array).has(move["what"]) else ""
	return ""


# --- Ausführen (nur nach Prüfung) -------------------------------------------------------------------

static func _key(cow: int, farm: int) -> String:
	return "deal:%d:%d" % [cow, farm]


static func _event(key: String, args: Dictionary) -> Dictionary:
	return {"key": key, "args": args}


static func open(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var me: int = move["farm"]
	var other: int = move["to"]
	var selling: bool = move["type"] == "offer_cow"
	var cow: Dictionary = own_cow(state["farms"][me if selling else other], move["cow"])
	state["farms"][me]["days"] -= int(rules(data)["visit_days"])
	state["farms"][me]["deals"] += 1
	state["farms"][other]["visited"] += 1
	state["deal"] = {
		"opener": me, "seller": me if selling else other, "buyer": other if selling else me, "turn": other, "cow": move["cow"], "quick": move["quick"],
		"status": OPEN if selling or move["quick"] else ASKED,
		"price": move["price"] if selling else 0, "bid": 0 if selling else move["price"],
		"told": (move["disclose"] as Array).duplicate() if selling else [], "seen": {}, "looks": 0 if move["quick"] else int(rules(data)["looks"]),
		"named": [], "patience": rules(data)["patience"],
	}
	var key: String = "NEAR_OFFER" if selling else "NEAR_ASK" if int(move["price"]) == 0 else "NEAR_ASK_PRICE"
	if move["quick"]:
		key = "NEAR_QUICK_OFFER" if selling else "NEAR_QUICK_ASK"
	return [_event(key, {"farm": state["farms"][me]["name"], "other": state["farms"][other]["name"], "cow": cow["name"], "money": move["price"]})]


static func reply(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var d: Dictionary = state["deal"]
	var me: int = move["farm"]
	var buying: bool = me == int(d["buyer"])
	var args: Dictionary = {"farm": state["farms"][me]["name"], "cow": own_cow(state["farms"][d["seller"]], d["cow"])["name"]}
	match move["type"]:
		"walk":
			var key: String = "NEAR_DECLINED" if d["status"] == ASKED or (me != int(d["opener"]) and d["quick"]) else "NEAR_WALKED"
			_close(state, d)
			return [_event(key, args)]
		"shake":
			return _shake(data, state, d, int(d["price"]) if buying else int(d["bid"]))
		"answer_ask":
			d["status"] = OPEN
			d["price"] = move["price"]
			d["told"] = (move["disclose"] as Array).duplicate()
			_pass(d)
			if int(d["price"]) == int(d["bid"]):
				return _shake(data, state, d, d["price"])
			args["money"] = move["price"]
			return [_event("NEAR_ANSWER", args)]
		"look":
			d["looks"] -= 1
			Cows.look(data, state, own_cow(state["farms"][d["seller"]], d["cow"]), d["seen"], move["aspect"])
			var span: Array = d["seen"][move["aspect"]]
			return [_event("LOOK_" + str(move["aspect"]).to_upper(), {"cow": args["cow"], "from": span[0], "to": span[1]})]
		"bid":
			d["bid" if buying else "price"] = move["amount"]
			if int(d["bid"]) == int(d["price"]):
				return _shake(data, state, d, d["price"])
			args["money"] = move["amount"]
			return _tire(state, d, 1, _event("NEAR_BID" if buying else "NEAR_DEMAND", args), true)
		"silence":
			return _tire(state, d, 1, _event("NEAR_HM", args), true)
	return _complain(data, state, d, move["what"], args)


## Meckern zählt, wenn der Käufer es selbst gesehen hat. Am wahren Tier geprüft, wäre jedes Meckern eine Auskunft.
static func _complain(data: Dictionary, state: Dictionary, d: Dictionary, what: String, args: Dictionary) -> Array:
	d["named"].append(what)
	args["what"] = "FAULT_" + what.to_upper() if Cows.ASPECTS.has(what) else "QUIRK_" + what.to_upper()
	if not proven(data, d["seen"], d["told"], what):
		return _tire(state, d, rules(data)["wrong_cost"], _event("NEAR_WRONG", args), false)
	d["price"] = maxi(maxi(int(d["bid"]), 1), int(d["price"]) * (100 - int(rules(data)["complain_percent"])) / 100)
	args["money"] = d["price"]
	return [_event("NEAR_RIGHT", args)]


static func proven(data: Dictionary, seen: Dictionary, told: Array, what: String) -> bool:
	if not Cows.ASPECTS.has(what):
		return data["quirks"][what]["defect"] and not told.has(what) and (seen.get("quirks", []) as Array).has(what)
	if not seen.has(what):
		return false
	var middle: int = (int(seen[what][0]) + int(seen[what][1])) / 2
	var weak: int = rules(data)["weak"][what]
	return middle >= weak if what == "age" else middle <= weak


static func _pass(d: Dictionary) -> void:
	d["turn"] = d["seller"] if int(d["turn"]) == int(d["buyer"]) else d["buyer"]


static func _tire(state: Dictionary, d: Dictionary, cost: int, event: Dictionary, hand_over: bool) -> Array:
	d["patience"] = int(d["patience"]) - cost
	if hand_over:
		_pass(d)
	if int(d["patience"]) > 0:
		return [event]
	_close(state, d)
	return [event, _event("NEAR_ENOUGH", {"cow": event["args"]["cow"]})]


static func _close(state: Dictionary, d: Dictionary) -> void:
	var other: int = int(d["buyer"]) if int(d["opener"]) == int(d["seller"]) else int(d["seller"])
	state["farms"][d["opener"]]["blocked"].append(_key(d["cow"], other))
	state["deal"] = {}


static func _shake(data: Dictionary, state: Dictionary, d: Dictionary, price: int) -> Array:
	var seller: Dictionary = state["farms"][d["seller"]]
	var buyer: Dictionary = state["farms"][d["buyer"]]
	var cow: Dictionary = own_cow(seller, d["cow"])
	if not d["quick"]:
		for id: String in cow["quirks"]:
			# Was der Käufer selbst entdeckt hat, wurde ihm nicht untergejubelt.
			if data["quirks"][id]["defect"] and not (d["told"] as Array).has(id) and not (d["seen"].get("quirks", []) as Array).has(id):
				seller["lies"].append({"trader": -1, "farm": d["buyer"], "cow": cow["name"], "quirk": id})
	seller["cows"].erase(cow)
	seller["money"] += price
	buyer["money"] -= price
	# Beim Umzug ist das Tier versorgt. Der neue Hof war in dieser Runde vielleicht schon dran.
	cow["cared"] = true
	cow["revealed"] = false
	cow["seen"] = d["seen"]
	cow["claims"] = {"quirks": d["told"]}
	buyer["cows"].append(cow)
	remember(seller, d["buyer"], data["rules"]["haggle"]["deal_memory"])
	remember(buyer, d["seller"], data["rules"]["haggle"]["deal_memory"])
	for pair: Array in [[seller, "near_sold", "near_earned"], [buyer, "near_bought", "near_spent"]]:
		pair[0]["stats"][pair[1]] += 1
		pair[0]["stats"][pair[2]] += price
	state["deal"] = {}
	return [_event("NEAR_SOLD", {"farm": seller["name"], "other": buyer["name"], "cow": cow["name"], "money": price})]


static func remember(farm: Dictionary, other: int, change: int) -> void:
	farm["memory"][other] = clampi(int(farm["memory"][other]) + change, -100, 100)


# --- Sicht ------------------------------------------------------------------------------------------

static func feeling(memory: int) -> int:
	return -1 if memory < -15 else 1 if memory > 8 else 0


## Was jeder übern Zaun sieht.
static func herd(data: Dictionary, farm: Dictionary) -> Array:
	var out: Array = []
	for cow: Dictionary in farm["cows"]:
		out.append({"id": cow["id"], "name": cow["name"], "color": cow["color"], "breed": cow["breed"], "weight": Cows.seen_weight(cow),
			"adult": Cows.is_adult(data, cow), "new": not cow["revealed"]})
	return out


## Nur die beiden Beteiligten sehen die Verhandlung, und nur der Käufer, was seine Blicke ergeben haben.
static func view(data: Dictionary, state: Dictionary, farm_id: int) -> Dictionary:
	var d: Dictionary = state["deal"]
	if d.is_empty() or (farm_id != int(d["buyer"]) and farm_id != int(d["seller"])):
		return {}
	var out: Dictionary = {}
	for key: String in ["opener", "seller", "buyer", "turn", "cow", "quick", "status", "price", "bid", "looks"]:
		out[key] = d[key]
	out["named"] = d["named"].duplicate()
	out["told"] = d["told"].duplicate()
	out["mood"] = Haggle.mood(d)
	out["looked"] = Cows.ASPECTS.filter(func(a: String) -> bool: return d["seen"].has(a))
	var cow: Dictionary = own_cow(state["farms"][d["seller"]], d["cow"])
	out["animal"] = {"id": cow["id"], "name": cow["name"], "color": cow["color"], "breed": cow["breed"], "weight": Cows.seen_weight(cow)}
	if farm_id == int(d["buyer"]):
		out["seen"] = d["seen"].duplicate(true)
	return out
