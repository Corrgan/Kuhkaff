extends RefCounted
## Was ein einzelner Hof wissen kann. Nur diese Sicht geht an Bedienung, Computerspieler und Netz.
## Jedes Feld wird einzeln ausgewählt; nie Teile des Zustands ungefiltert durchreichen.

const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Closing := preload("res://core/closing.gd")
const Haggle := preload("res://core/haggle.gd")
const Neighbours := preload("res://core/neighbours.gd")


static func build(data: Dictionary, state: Dictionary, farm_id: int) -> Dictionary:
	var farm: Dictionary = state["farms"][farm_id]
	var order: Array = state["order"]
	return {
		"farm": farm_id,
		"phase": state["phase"],
		"round": state["round"],
		"rounds": state["rounds"],
		"season": Closing.season(state),
		"year": int(state["round"]) / 4,
		"goal": state["goal"].duplicate(true),
		"public_code": state["public_code"],
		"order": order.duplicate(),
		"current": -1 if state["phase"] != "play" else order[state["turn"]] if (state["deal"] as Dictionary).is_empty() else state["deal"]["turn"],
		"weather": state["weather"],
		"harvest_grade": state["harvest_grade"] if Closing.season(state) != Closing.SPRING else -1,
		"rumour": state["rumour"].duplicate(),
		"report": report_for(state["report"], farm_id),
		"market": _market(data, state, farm),
		"day_price": Closing.day_price(data, state),
		"me": _me(data, state, farm),
		"farms": _public_farms(data, state, farm_id),
		"traders": _traders(state, farm_id),
		"offers": _offers(data, state, farm_id),
		"negotiation": _negotiation(state, farm_id),
		"deal": Neighbours.view(data, state, farm_id),
		"ranking": state["ranking"].duplicate(true),
	}


static func report_for(report: Array, farm_id: int) -> Array:
	var out: Array = []
	for e: Dictionary in report:
		if int(e["to"]) == -1 or int(e["to"]) == farm_id:
			out.append({"key": e["key"], "args": e["args"].duplicate()})
	return out


static func _market(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for good: String in data["goods"]:
		var level: int = state["market"][good]["level"]
		out[good] = {"level": level, "price": int(data["goods"][good]["base"]) * level / Market.FULL,
			"sell_percent": Market.percent(data, false, farm["market_day"]), "buy_percent": Market.percent(data, true, farm["market_day"])}
	return out


static func _me(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["name", "alive", "money", "people", "hands", "hands_next", "days", "manure", "reputation", "favor", "bust", "corvee", "market_day", "looks_free", "land_bid", "laborers", "deals"]:
		out[key] = farm[key]
	out["stock"] = farm["stock"].duplicate()
	out["fields"] = farm["fields"].duplicate(true)
	out["meadows"] = farm["meadows"].duplicate(true)
	out["hand_wage"] = Closing.hand_wage(data, farm)
	out["rent"] = Closing.rent(data, farm)
	out["corvee_fee"] = Closing.corvee_fee(data, state)
	out["cows"] = []
	for cow: Dictionary in farm["cows"]:
		out["cows"].append(own_cow(data, state, cow))
	return out


static func own_cow(data: Dictionary, state: Dictionary, cow: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"id": cow["id"], "name": cow["name"], "color": cow["color"], "breed": cow["breed"], "weight": Cows.seen_weight(cow),
		"adult": Cows.is_adult(data, cow), "cared": cow["cared"], "care_days": Cows.care_days(data, cow), "revealed": cow["revealed"],
	}
	if cow["revealed"]:
		for aspect: String in Cows.ASPECTS:
			out[aspect] = cow[aspect]
		out["quirks"] = cow["quirks"].duplicate()
		out["value"] = Cows.value(data, cow, state["market"]["cattle"]["level"])
	else:
		out["claims"] = cow["claims"].duplicate(true)
		out["seen"] = cow["seen"].duplicate(true)
	return out


static func _public_farms(data: Dictionary, state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for i: int in (state["farms"] as Array).size():
		var farm: Dictionary = state["farms"][i]
		out.append({"name": farm["name"], "alive": farm["alive"], "control": farm["control"], "fields": (farm["fields"] as Array).size(),
			"meadows": (farm["meadows"] as Array).size(), "cows": (farm["cows"] as Array).size(), "hands": farm["hands"],
			"reputation": farm["reputation"], "bust": farm["bust"], "shirt": farm["shirt"], "shirt_check": Closing.shirt_check(data, farm),
			# attitude: was der Hof von mir hält; grudge: was ich von ihm in Erinnerung habe.
			"herd": Neighbours.herd(data, farm), "has_time": Neighbours.has_time(data, farm), "has_room": Neighbours.has_room(data, farm),
			"attitude": Neighbours.feeling(farm["memory"][farm_id]), "grudge": Neighbours.feeling(state["farms"][farm_id]["memory"][i])})
	return out


static func _traders(state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for t: Dictionary in state["traders"]:
		var place: String = t["place"]
		if place.begins_with("yard:") and place != "yard:%d" % farm_id:
			place = "away"
		var memory: int = t["memory"][farm_id]
		out.append({"name": t["name"], "type": t["type"], "place": place, "buys": place != "away" and int(t["wants"]) > 0, "attitude": Neighbours.feeling(memory)})
	return out


static func _offers(data: Dictionary, state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	var farm: Dictionary = state["farms"][farm_id]
	for o: Dictionary in state["offers"]:
		if int(o["place"]) != -1 and int(o["place"]) != farm_id:
			continue
		var cow: Dictionary = o["cow"]
		out.append({
			"id": o["id"], "trader": o["trader"], "yard": int(o["place"]) != -1, "name": cow["name"], "color": cow["color"], "breed": cow["breed"],
			"weight": Cows.seen_weight(cow), "claims": o["claims"].duplicate(true), "seen": o["seen"][farm_id].duplicate(true),
			"ask": asking_price(data, state, farm_id, o), "blocked": (farm["blocked"] as Array).has("cow:%d" % int(o["id"])),
		})
	return out


## Wer beliebt ist, hört gleich einen freundlicheren Preis.
static func asking_price(data: Dictionary, state: Dictionary, farm_id: int, offer: Dictionary) -> int:
	return maxi(12, int(offer["ask"]) * (100 - goodwill(data, state, farm_id, int(offer["trader"]))) / 100)


static func goodwill(data: Dictionary, state: Dictionary, farm_id: int, trader: int) -> int:
	var h: Dictionary = data["rules"]["haggle"]
	return (int(state["farms"][farm_id]["reputation"]) - 50) / int(h["reputation_per_percent"]) \
		+ int(state["traders"][trader]["memory"][farm_id]) / int(h["memory_per_percent"])


static func _negotiation(state: Dictionary, farm_id: int) -> Dictionary:
	var n: Dictionary = state["negotiation"]
	if n.is_empty() or int(n["farm"]) != farm_id:
		return {}
	return {"mode": n["mode"], "trader": n["trader"], "cow": n["cow"], "price": n["price"], "last_bid": n["last_bid"], "named": n["named"].duplicate(),
		"silences": n["silences"], "called_back": n["called_back"], "status": n["status"], "mood": Haggle.mood(n)}
