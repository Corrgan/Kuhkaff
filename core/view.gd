extends RefCounted
## Was ein einzelner Hof wissen kann. Nur diese Sicht geht an Bedienung, Computerspieler und Netz.
## Jedes Feld wird einzeln ausgewählt; nie Teile des Zustands ungefiltert durchreichen.

const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Closing := preload("res://core/closing.gd")
const Trade := preload("res://core/trade.gd")
const Bailiff := preload("res://core/bailiff.gd")
const Smith := preload("res://core/smith.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Office := preload("res://core/office.gd")
const Talents := preload("res://core/talents.gd")
const Reserve := preload("res://core/reserve.gd")
const Family := preload("res://core/family.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Land := preload("res://core/land.gd")
const Fodder := preload("res://core/fodder.gd")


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
		"current": -1 if state["phase"] != "play" else order[state["turn"]],
		"weather": state["weather"],
		"harvest_grade": state["harvest_grade"] if Closing.season(state) != Closing.SPRING else -1,
		"rumour": state["rumour"].duplicate(),
		"report": report_for(state["report"], farm_id),
		"market": _market(data, state, farm),
		"day_price": Closing.day_price(data, state),
		"me": _me(data, state, farm),
		"farms": _public_farms(data, state, farm_id),
		"traders": _traders(state, farm_id),
		"offers": Trade.view(data, state, farm_id),
		"bailiff": Bailiff.view(data, state, farm_id, Closing.season(state)),
		"smith": Smith.view(data, farm),
		"carpenter": Carpenter.view(data, farm),
		"office": Office.view(data, state, farm_id),
		"land": Land.view(data, state, farm_id),
		"ranking": state["ranking"].duplicate(true),
	}


static func report_for(report: Array, farm_id: int) -> Array:
	var out: Array = []
	for e: Dictionary in report:
		if (int(e["to"]) == -1 or int(e["to"]) == farm_id) and int(e.get("not", -1)) != farm_id:
			out.append({"key": e["key"], "args": e["args"].duplicate()})
	return out


static func _market(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for good: String in data["goods"]:
		var level: int = state["market"][good]["level"]
		out[good] = {"level": level, "price": int(data["goods"][good]["base"]) * level / Market.FULL, "lot": data["goods"][good]["lot"],
			"sell_percent": Market.percent(data, false) + Family.sell_bonus(data, farm), "buy_percent": Market.percent(data, true)}
	return out


static func _me(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for key: String in ["name", "alive", "money", "people", "hands", "hands_next", "days", "manure", "reputation", "favor", "bust", "corvee", "laborers"]:
		out[key] = farm[key]
	out["stock"] = farm["stock"].duplicate()
	out["fields"] = farm["fields"].duplicate(true)
	out["meadows"] = farm["meadows"].duplicate(true)
	out["hand_wage"] = Closing.hand_wage(data, farm)
	out["rent"] = Bailiff.rent(data, farm)
	out["corvee_fee"] = Closing.corvee_fee(data, state, farm)
	out["tools"] = farm["tools"].duplicate()
	out["work"] = Smith.work_view(data, farm)
	out["talents"] = Talents.view(data, farm, Closing.season(state))
	out["hof"] = Talents.hof_view(data, farm)
	# Nur hier: Was der Nachbar für einer ist, muss man selbst herausfinden.
	out["nature"] = Talents.nature_view(data, farm["nature"])
	out["mastered"] = farm["mastered"]
	out["seed"] = {}
	for id: String in data["crops"]:
		out["seed"][id] = Talents.seed_need(data, farm, data["crops"][id])
	out["reserve"] = Reserve.view(data, state, farm)
	# Die leeren Felder, die jetzt nach der Dreifelderwirtschaft bestellt werden. Der Rest ruht.
	out["sow_now"] = []
	for crop: String in data["crops"]:
		if int(data["crops"][crop]["sow_season"]) == Closing.season(state):
			out["sow_now"] = Reserve.fields_to_sow(farm, int(state["round"]), crop)
	# Je Feld, was die Drehung für die nächste Frühlingsrunde vorsieht: "oats" wartet bis dahin, "rest" ruht.
	var spring: int = int(state["round"]) + posmod(-int(state["round"]), 4)
	out["next_crop"] = range((farm["fields"] as Array).size()).map(func(i: int) -> String: return Reserve.rotation(farm, i, spring))
	out["hay_percent"] = 100 + Talents.effect(data, farm, "hay_percent")
	out["family"] = Family.view(data, state, farm)
	# Was der Haushalt je Jahreszeit aus dem Lager isst, der Gemüsegarten schon abgezogen.
	var need: int = Family.food_need(data, state, farm)
	out["food_by_season"] = range(4).map(func(s: int) -> int: return maxi(0, need - Sidelines.grain(data, farm, s)))
	out["food_need"] = out["food_by_season"][Closing.season(state)]
	# Was je Abschluss vom Lager verdirbt, in Tausendsteln. Das geht vor Füttern und Essen ab.
	out["spoil_permille"] = {}
	for good: String in farm["stock"]:
		out["spoil_permille"][good] = Carpenter.spoil_permille(data, farm, good)
	out["fodder"] = Fodder.view(data, state, farm, out)
	out["sidelines"] = Sidelines.view(data, state, farm)
	out["wish"] = farm["wish"].duplicate()
	out["cows"] = []
	for cow: Dictionary in farm["cows"]:
		out["cows"].append(own_cow(data, state, cow))
	return out


static func own_cow(data: Dictionary, state: Dictionary, cow: Dictionary) -> Dictionary:
	var out: Dictionary = {
		"id": cow["id"], "kind": cow["kind"], "name": cow["name"], "color": cow["color"], "breed": cow["breed"], "weight": Cows.seen_weight(cow),
		"adult": Cows.is_adult(data, cow), "cared": cow["cared"], "care_days": Cows.care_days(data, cow), "revealed": cow["revealed"],
	}
	if cow["revealed"]:
		for aspect: String in Cows.ASPECTS:
			out[aspect] = cow[aspect]
		out["weight"] = cow["weight"]
		out["quirks"] = cow["quirks"].duplicate()
		out["well_fed"] = cow["well_fed"]
		out["value"] = Cows.value(data, cow, state["market"]["cattle"]["level"])
		out["day_price"] = Trade.day_price(data, cow, state["market"]["cattle"]["level"])
		var sale: Dictionary = cow["sale"]
		out["sale"] = {} if sale.is_empty() else {"price": sale["price"], "floor": sale["floor"], "told": sale["told"].duplicate()}
	else:
		out["info"] = cow["info"].duplicate(true)
	return out


static func _public_farms(data: Dictionary, state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for i: int in (state["farms"] as Array).size():
		var farm: Dictionary = state["farms"][i]
		out.append({"name": farm["name"], "alive": farm["alive"], "control": farm["control"], "fields": (farm["fields"] as Array).size(),
			"meadows": (farm["meadows"] as Array).size(), "cows": (farm["cows"] as Array).size(), "hands": farm["hands"],
			"reputation": farm["reputation"], "level": Talents.level(data, farm["xp"]), "married": not farm["partner"].is_empty(), "children": (farm["kids"] as Array).size(), "bust": farm["bust"], "shirt": farm["shirt"], "figure": farm["figure"], "look": farm["look"].duplicate(), "shirt_check": Closing.shirt_check(data, farm),
			# attitude: was der Hof von mir hält; grudge: was ich von ihm in Erinnerung habe.
			"herd": Trade.herd(data, farm), "sidelines": Sidelines.public(data, farm), "buildings": Carpenter.public(data, farm),
			"attitude": Trade.feeling(farm["memory"][farm_id]), "grudge": Trade.feeling(state["farms"][farm_id]["memory"][i])})
	return out


static func _traders(state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for t: Dictionary in state["traders"]:
		out.append({"name": t["name"], "type": t["type"], "attitude": Trade.feeling(t["memory"][farm_id])})
	return out


## Nur für Debug-Partien, sonst leer: {Kuh: wahre Werte und geheimer Preis}.
static func hidden(data: Dictionary, state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if not state["debug"]:
		return out
	for o: Dictionary in state["offers"]:
		out[o["cow"]["id"]] = _truth(data, state, o["cow"], o["floor"])
	for farm: Dictionary in state["farms"]:
		for cow: Dictionary in farm["cows"]:
			out[cow["id"]] = _truth(data, state, cow, cow["sale"].get("floor", 0))
	return out


static func _truth(data: Dictionary, state: Dictionary, cow: Dictionary, floor_: int) -> Dictionary:
	return {"name": cow["name"], "age": cow["age"], "milk": cow["milk"], "health": cow["health"], "temper": cow["temper"], "quirks": cow["quirks"].duplicate(),
		"value": Cows.value(data, cow, state["market"]["cattle"]["level"]), "floor": floor_}
