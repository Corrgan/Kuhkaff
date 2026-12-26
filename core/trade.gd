extends RefCounted
## Kuhhandel (Regel 6): kaufen, ein Gegengebot, ansehen, an den Markt verkaufen, für andere Höfe anbieten.
## Händler und Höfe laufen über dieselbe Form, siehe listings(). floor ist der geheime niedrigste Preis:
## Er steht nur im Zustand und in der Sicht dessen, der ihn festgelegt hat, nie in einer Meldung.

const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")
const Talents := preload("res://core/talents.gd")


static func rules(data: Dictionary) -> Dictionary:
	return data["rules"]["cow_trade"]


static func own_cow(farm: Dictionary, id: int) -> Dictionary:
	for cow: Dictionary in farm["cows"]:
		if int(cow["id"]) == id:
			return cow
	return {}


# --- Angebote ---------------------------------------------------------------------------------------

## Alles, was dieser Hof gerade kaufen könnte: erst der Viehmarkt, dann die anderen Höfe.
## owner ist der verkaufende Hof oder -1, trader der Händler oder -1. seen gehört nur diesem Käufer.
static func listings(data: Dictionary, state: Dictionary, farm_id: int) -> Array:
	var out: Array = []
	for o: Dictionary in state["offers"]:
		var percent: int = 100 - goodwill(data, state, farm_id, o["trader"])
		var ask: int = maxi(12, int(o["ask"]) * percent / 100)
		out.append({"cow": o["cow"], "trader": o["trader"], "owner": -1, "ask": ask, "floor": clampi(int(o["floor"]) * percent / 100, 6, ask),
			"spans": o["spans"], "told": o["told"], "seen": o["seen"][farm_id]})
	for i: int in (state["farms"] as Array).size():
		if i == farm_id:
			continue
		for cow: Dictionary in state["farms"][i]["cows"]:
			var sale: Dictionary = cow["sale"]
			if not sale.is_empty():
				out.append({"cow": cow, "trader": -1, "owner": i, "ask": sale["price"], "floor": sale["floor"],
					"spans": spans(data, cow, []), "told": sale["told"], "seen": sale["seen"][farm_id]})
	return out


static func listing(data: Dictionary, state: Dictionary, farm_id: int, id: int) -> Dictionary:
	for l: Dictionary in listings(data, state, farm_id):
		if int(l["cow"]["id"]) == id:
			return l
	return {}


## Wer beliebt ist, hört gleich einen freundlicheren Preis.
static func goodwill(data: Dictionary, state: Dictionary, farm_id: int, trader: int) -> int:
	return (int(state["farms"][farm_id]["reputation"]) - 50) / int(rules(data)["reputation_per_percent"]) \
		+ int(state["traders"][trader]["memory"][farm_id]) / int(rules(data)["memory_per_percent"]) + Talents.effect(data, state["farms"][farm_id], "goodwill")


## Was jeder ohne genaues Hinsehen sieht. Feste Stufen statt Zufall, sonst ließe sich eine schöne Spanne herbeiwürfeln.
## said = Angaben, die nur der Verkäufer behauptet.
static func spans(data: Dictionary, shown: Dictionary, said: Array) -> Dictionary:
	var out: Dictionary = {}
	for aspect: String in Cows.SHOWN:
		var width: int = rules(data)["span"][aspect]
		var lo: int = int(shown[aspect]) / width * width
		out[aspect] = {"from": lo, "to": mini(100, lo + width) if aspect == "health" else lo + width, "said": said.has(aspect)}
	return out


## Bester Kenntnisstand des Käufers. Eigenes Hinsehen schlägt jede Behauptung.
static func known(l: Dictionary) -> Dictionary:
	var out: Dictionary = (l["spans"] as Dictionary).duplicate(true)
	for aspect: String in Cows.ASPECTS:
		if not l["seen"].has(aspect):
			continue
		var lo: int = l["seen"][aspect][0]
		var hi: int = l["seen"][aspect][1]
		if out.has(aspect) and not out[aspect]["said"]:
			lo = maxi(lo, out[aspect]["from"])
			hi = mini(hi, out[aspect]["to"])
		out[aspect] = {"from": lo, "to": hi, "said": false}
	return out


static func day_price(data: Dictionary, cow: Dictionary, level: int) -> int:
	return maxi(6, Cows.value(data, cow, level) * int(rules(data)["sell_percent"]) / 100)


## Preise, wenn diese Kühe nacheinander an den Markt gehen. Jede drückt den Preis für die nächste.
## Von state braucht es nur den Preisstand und die Zahl der Höfe, deshalb rechnet auch die Bedienung damit.
static func day_prices(data: Dictionary, state: Dictionary, cows: Array) -> Array:
	var scratch: Dictionary = {"market": {"cattle": {"level": state["market"]["cattle"]["level"]}}, "farms": state["farms"]}
	var out: Array = []
	for cow: Dictionary in cows:
		out.append(day_price(data, cow, scratch["market"]["cattle"]["level"]))
		Market.push_cattle(data, scratch, -1)
	return out


# --- Prüfen (leerer Text = erlaubt) -----------------------------------------------------------------

static func check(data: Dictionary, state: Dictionary, move: Dictionary) -> String:
	var farm: Dictionary = state["farms"][move["farm"]]
	match move["type"]:
		"buy_cows":
			return _check_buy(data, state, move, farm)
		"sell_cows":
			return _check_sell(move, farm)
		"list_cow":
			return _check_list(data, move, farm)
		"unlist_cow":
			var cow: Dictionary = own_cow(farm, move["cow"])
			if cow.is_empty():
				return "no_such_cow"
			return "not_listed" if (cow["sale"] as Dictionary).is_empty() else ""
	var l: Dictionary = listing(data, state, move["farm"], move["cow"])
	if l.is_empty():
		return "no_such_cow"
	if move["type"] == "look":
		return "" if int(farm["days"]) >= int(data["rules"]["work"]["look"]) else "no_days"
	if (farm["blocked"] as Array).has(move["cow"]):
		return "seller_done"
	if (farm["bids"] as Array).has(move["cow"]):
		return "already_bid"
	if int(move["amount"]) < 1:
		return "bad_quantity"
	if int(move["amount"]) >= int(l["ask"]):
		return "bid_above_price"
	return "" if int(farm["money"]) >= int(move["amount"]) else "no_money"


## Lauter verschiedene Einträge vom richtigen Typ.
static func _is_list(list: Array, type: int) -> bool:
	for i: int in list.size():
		if typeof(list[i]) != type or list.find(list[i]) != i:
			return false
	return true


static func _check_buy(data: Dictionary, state: Dictionary, move: Dictionary, farm: Dictionary) -> String:
	if not _is_list(move["cows"], TYPE_INT) or (move["cows"] as Array).is_empty():
		return "move_shape"
	var sum: int = 0
	for id: int in move["cows"]:
		var l: Dictionary = listing(data, state, move["farm"], id)
		if l.is_empty():
			return "no_such_cow"
		if (farm["blocked"] as Array).has(id):
			return "seller_done"
		sum += int(l["ask"])
	return "" if int(farm["money"]) >= sum else "no_money"


static func _check_sell(move: Dictionary, farm: Dictionary) -> String:
	if not _is_list(move["cows"], TYPE_INT) or (move["cows"] as Array).is_empty():
		return "move_shape"
	for id: int in move["cows"]:
		var reason: String = _check_own(farm, id)
		if reason != "":
			return reason
	return ""


static func _check_own(farm: Dictionary, id: int) -> String:
	var cow: Dictionary = own_cow(farm, id)
	if cow.is_empty():
		return "no_such_cow"
	return "" if cow["revealed"] else "cow_too_new"


static func _check_list(data: Dictionary, move: Dictionary, farm: Dictionary) -> String:
	var reason: String = _check_own(farm, move["cow"])
	if reason != "":
		return reason
	if int(move["floor"]) < 1 or int(move["price"]) < 1 or int(move["price"]) > int(rules(data)["price_max"]):
		return "bad_quantity"
	if int(move["floor"]) > int(move["price"]):
		return "floor_above_price"
	var quirks: Array = own_cow(farm, move["cow"])["quirks"]
	if not _is_list(move["told"], TYPE_STRING) or not (move["told"] as Array).all(func(id: String) -> bool: return quirks.has(id)):
		return "no_such_quirk"
	return ""


# --- Ausführen (nur nach Prüfung) -------------------------------------------------------------------

static func _event(key: String, args: Dictionary) -> Dictionary:
	return {"key": key, "args": args}


static func execute(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var farm: Dictionary = state["farms"][move["farm"]]
	match move["type"]:
		"buy_cows":
			# Erst alle Preise, dann kaufen: Jeder Kauf stimmt den Händler freundlicher, die angezeigte Summe soll aber gelten.
			var picked: Array = (move["cows"] as Array).map(func(id: int) -> Dictionary: return listing(data, state, move["farm"], id))
			return picked.map(func(p: Dictionary) -> Dictionary: return _event("COW_BOUGHT", _hand_over(data, state, move["farm"], p, p["ask"])))
		"sell_cows":
			return _sell(data, state, farm, move["cows"])
		"list_cow":
			var cow: Dictionary = own_cow(farm, move["cow"])
			cow["sale"] = {"price": move["price"], "floor": move["floor"], "told": (move["told"] as Array).duplicate(), "seen": cow["sale"].get("seen", empty_seen(state))}
			return [_event("COW_LISTED", {"cow": cow["name"], "money": move["price"]})]
		"unlist_cow":
			var cow: Dictionary = own_cow(farm, move["cow"])
			cow["sale"] = {}
			return [_event("COW_UNLISTED", {"cow": cow["name"]})]
	var l: Dictionary = listing(data, state, move["farm"], move["cow"])
	return _look(data, state, farm, l) if move["type"] == "look" else _bid(data, state, move, farm, l)


static func empty_seen(state: Dictionary) -> Array:
	return (state["farms"] as Array).map(func(_f: Dictionary) -> Dictionary: return {})


static func _sell(data: Dictionary, state: Dictionary, farm: Dictionary, ids: Array) -> Array:
	var cows: Array = ids.map(func(id: int) -> Dictionary: return own_cow(farm, id))
	var prices: Array = day_prices(data, state, cows)
	var out: Array = []
	for i: int in cows.size():
		farm["cows"].erase(cows[i])
		farm["money"] += int(prices[i])
		farm["stats"]["sold"] += 1
		farm["stats"]["earned"] += int(prices[i])
		Talents.cow_sold(data, farm, cows[i], prices[i])
		Market.push_cattle(data, state, -1)
		out.append(_event("COW_SOLD", {"cow": cows[i]["name"], "money": prices[i]}))
	return out


static func _look(data: Dictionary, state: Dictionary, farm: Dictionary, l: Dictionary) -> Array:
	farm["days"] -= int(data["rules"]["work"]["look"])
	farm["stats"]["looks"] += 1
	var before: int = (l["seen"].get("quirks", []) as Array).size()
	for aspect: String in Cows.ASPECTS:
		Cows.look(data, state, l["cow"], l["seen"], aspect, Talents.effect(data, farm, "look_percent"), Talents.effect(data, farm, "find_percent"))
	var out: Array = [_event("LOOK_DONE", {"cow": l["cow"]["name"]})]
	for id: String in (l["seen"].get("quirks", []) as Array).slice(before):
		out.append(_event("LOOK_QUIRK", {"cow": l["cow"]["name"], "quirk": "QUIRK_" + id.to_upper()}))
	return out


## Ein Gegengebot je Kuh und Runde. Die Antwort hängt nur vom niedrigsten Preis ab, nicht vom Zufall.
static func _bid(data: Dictionary, state: Dictionary, move: Dictionary, farm: Dictionary, l: Dictionary) -> Array:
	farm["bids"].append(move["cow"])
	var args: Dictionary = {"cow": l["cow"]["name"], "seller": seller_name(state, l), "money": l["ask"]}
	# „Handschlag“ gilt für das nächste Gebot: angenommen, solange es nicht unverschämt ist.
	var armed: bool = farm["armed"]
	farm["armed"] = false
	if int(move["amount"]) >= int(l["floor"]) or (armed and int(move["amount"]) * 100 >= int(l["floor"]) * int(rules(data)["insult_percent"])):
		return [_event("BID_YES", _hand_over(data, state, move["farm"], l, move["amount"]))]
	if int(move["amount"]) * 100 >= int(l["floor"]) * int(rules(data)["insult_percent"]):
		return [_event("BID_NO", args)]
	farm["blocked"].append(move["cow"])
	_seller_remembers(state, l, move["farm"], -int(rules(data)["insult_memory"]))
	return [_event("BID_INSULT", args)]


static func seller_name(state: Dictionary, l: Dictionary) -> String:
	return state["traders"][l["trader"]]["name"] if int(l["owner"]) < 0 else state["farms"][l["owner"]]["name"]


static func _seller_remembers(state: Dictionary, l: Dictionary, buyer: int, change: int) -> void:
	remember(state["traders"][l["trader"]] if int(l["owner"]) < 0 else state["farms"][l["owner"]], buyer, change)


## who ist ein Händler oder ein Hof; beide führen dasselbe Gedächtnis je Hof.
static func remember(who: Dictionary, farm_id: int, change: int) -> void:
	who["memory"][farm_id] = clampi(int(who["memory"][farm_id]) + change, -100, 100)


static func _hand_over(data: Dictionary, state: Dictionary, buyer_id: int, l: Dictionary, price: int) -> Dictionary:
	var buyer: Dictionary = state["farms"][buyer_id]
	var cow: Dictionary = l["cow"]
	var info: Dictionary = {"spans": known(l), "told": (l["told"] as Array).duplicate(), "found": (l["seen"].get("quirks", []) as Array).duplicate()}
	_seller_remembers(state, l, buyer_id, rules(data)["deal_memory"])
	buyer["money"] -= price
	if int(l["owner"]) < 0:
		state["offers"] = (state["offers"] as Array).filter(func(o: Dictionary) -> bool: return int(o["cow"]["id"]) != int(cow["id"]))
		Cows.own(cow, false)
		buyer["stats"]["bought"] += 1
		buyer["stats"]["spent"] += price
		cow["cost"] = price
		Market.push_cattle(data, state, 1)
	else:
		var seller: Dictionary = state["farms"][l["owner"]]
		for id: String in cow["quirks"]:
			# Was der Käufer selbst entdeckt hat, wurde ihm nicht untergejubelt.
			if data["quirks"][id]["defect"] and not (info["told"] as Array).has(id) and not (info["found"] as Array).has(id):
				seller["lies"].append({"farm": buyer_id, "cow": cow["name"], "quirk": id})
		seller["cows"].erase(cow)
		seller["money"] += price
		Talents.cow_sold(data, seller, cow, price)
		cow["cost"] = maxi(int(cow["cost"]), price)
		remember(buyer, l["owner"], rules(data)["deal_memory"])
		for pair: Array in [[seller, "near_sold", "near_earned"], [buyer, "near_bought", "near_spent"]]:
			pair[0]["stats"][pair[1]] += 1
			pair[0]["stats"][pair[2]] += price
		cow["revealed"] = false
		cow["sale"] = {}
		state["sales"].append({"to": l["owner"], "key": "CLOSE_COW_SOLD", "args": {"cow": cow["name"], "other": buyer["name"], "money": price}})
	cow["info"] = info
	buyer["cows"].append(cow)
	return {"cow": cow["name"], "seller": seller_name(state, l), "money": price}


## „Kuhflüsterer“: alle Werte genau, alle Macken, und der niedrigste Preis für diese Runde.
static func whisper(l: Dictionary) -> void:
	var cow: Dictionary = l["cow"]
	for aspect: String in Cows.ASPECTS:
		l["seen"][aspect] = [cow[aspect], cow[aspect]]
	l["seen"]["quirks"] = (cow["quirks"] as Array).duplicate()
	l["seen"]["floor"] = true


# --- Sicht ------------------------------------------------------------------------------------------

static func feeling(memory: int) -> int:
	return -1 if memory < -15 else 1 if memory > 8 else 0


## Die Angebote, wie dieser Hof sie kennen darf. Jedes Feld einzeln: floor bleibt draußen.
static func view(data: Dictionary, state: Dictionary, farm_id: int) -> Array:
	var farm: Dictionary = state["farms"][farm_id]
	var out: Array = []
	for l: Dictionary in listings(data, state, farm_id):
		var cow: Dictionary = l["cow"]
		out.append({"id": cow["id"], "trader": l["trader"], "owner": l["owner"], "name": cow["name"], "color": cow["color"], "breed": cow["breed"],
			"weight": Cows.seen_weight(cow), "adult": Cows.is_adult(data, cow), "ask": l["ask"], "spans": known(l), "told": (l["told"] as Array).duplicate(),
			"found": (l["seen"].get("quirks", []) as Array).duplicate(), "looked": Cows.ASPECTS.any(func(a: String) -> bool: return l["seen"].has(a)),
			"bid_done": (farm["bids"] as Array).has(cow["id"]), "blocked": (farm["blocked"] as Array).has(cow["id"])})
		if l["seen"].has("floor"):
			out[-1]["floor"] = l["floor"]
	return out


## Was jeder übern Zaun sieht.
static func herd(data: Dictionary, farm: Dictionary) -> Array:
	return (farm["cows"] as Array).map(func(cow: Dictionary) -> Dictionary:
		return {"id": cow["id"], "name": cow["name"], "color": cow["color"], "breed": cow["breed"], "weight": Cows.seen_weight(cow), "adult": Cows.is_adult(data, cow)})
