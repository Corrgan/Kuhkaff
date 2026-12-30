extends RefCounted
## Prüft beim Laden, ob ein Spielstand die erwartete Form hat. Schützt vor Abstürzen, nicht vor Schummeln.

## Felder mit wechselndem Inhalt: Hier zählt nur der Typ.
const FREE: Array[String] = ["report", "ranking", "rumour", "quirks", "sale", "info", "bids", "blocked", "land_bids", "land_blocked", "lies", "bust_rounds", "order", "sales", "offers", "farms", "cows", "fields", "meadows", "traits", "hof", "tools", "contracts", "used", "partner", "kids", "suitors", "sidelines", "side_places"]
const OFFER: Array[String] = ["trader", "cow", "spans", "told", "ask", "floor", "seen"]
const SALE: Array[String] = ["price", "floor", "told", "seen"]
const LAND_SALE: Dictionary = {"price": 0, "floor": 0}
const Family := preload("res://core/family.gd")
const Looks := preload("res://core/looks.gd")
const Fodder := preload("res://core/fodder.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Talents := preload("res://core/talents.gd")

const KID: Dictionary = {"id": 0, "name": "", "female": true, "born": 0, "gift": "", "learned": "", "trade": "", "until": 0, "asked": 0}
const SUITOR: Dictionary = {"id": 0, "name": "", "female": true, "kind": "", "look": 0}
const PARTNER: Dictionary = {"name": "", "female": true, "kind": "", "look": 0}
const PHASES: Array[String] = ["play", "over"]
## Daran hängt die Rechnung bei jeder Kuh, auch bei denen im Angebot.
const COW: Array[String] = ["id", "kind", "name", "color", "breed", "age", "weight", "milk", "health", "temper", "quirks"]
const CONTRACT: Dictionary = {"id": 0, "owner": 0, "taker": 0, "good": "", "qty": 0, "delivered": 0, "price": 0, "due": 0, "color": "", "max_years": 0, "counts": true}


## fresh ist ein frisch angelegter Spielstand mit denselben Daten.
static func fits(data: Dictionary, fresh: Dictionary, loaded: Dictionary) -> bool:
	if not _same(fresh, loaded) or not _world_fits(data, loaded):
		return false
	var farms: Array = loaded["farms"]
	var model: Dictionary = fresh["farms"][0]
	for farm: Variant in farms:
		if not _same(model, farm) or farm["days"] < 0 or (farm["memory"] as Array).size() != farms.size():
			return false
		if farm["figure"] < 0 or farm["figure"] >= Family.FIGURE_IS_FEMALE.size() or not Looks.fits(farm["figure"], farm["look"]):
			return false
		if not Talents.is_nature(data, farm["nature"]):
			return false
		# Zwischen zwei Zügen ist nie ein Konto im Minus: Züge prüfen das Geld, die Pleite räumt beim Abschluss auf.
		if farm["money"] < 0 or farm["manure"] < 0 or (farm["stock"] as Dictionary).values().any(func(n: int) -> bool: return n < 0):
			return false
		if not _all_int(farm["memory"]) or farm["bailiff"] != "" and not data["answers"].has(farm["bailiff"]):
			return false
		if not Fodder.fits(farm["fodder"]):
			return false
		if farm["bill_rent"] < -1 or farm["bill_paid"] < 0 or farm["land_year"] < 0:
			return false
		if farm["xp"] < 0 or farm["xp_rest"] < 0 or farm["bonus_points"] < 0 or farm["relearned"] < 0 or farm["owed"].values().any(func(n: int) -> bool: return n < 0):
			return false
		if not (farm["used"] as Array).all(func(id: Variant) -> bool: return typeof(id) == TYPE_STRING):
			return false
		for own: Variant in farm["traits"]:
			if typeof(own) != TYPE_DICTIONARY or typeof(own.get("id")) != TYPE_STRING or typeof(own.get("level")) != TYPE_INT:
				return false
		if not _hof_fits(data, farm):
			return false
		var slots: int = Sidelines.slots(data, farm)
		if (farm["sidelines"] as Dictionary).size() > slots:
			return false
		for id: Variant in farm["sidelines"]:
			if not data["sidelines"].has(id) or typeof(farm["sidelines"][id]) != TYPE_INT:
				return false
		# Jede Sache steht auf genau einem Platz.
		var places: Array = farm["side_places"]
		if places.size() != slots or places.filter(func(id: Variant) -> bool: return typeof(id) != TYPE_STRING or id != "").size() != (farm["sidelines"] as Dictionary).size() or not farm["sidelines"].keys().all(func(id: String) -> bool: return places.has(id)):
			return false
		if not _family_fits(data, farm) or not _town_fits(data, farm):
			return false
		for part: String in ["fields", "meadows", "cows"]:
			for item: Variant in farm[part]:
				if not _same(model[part][0], item):
					return false
				if part == "fields" and (item["crop"] != "" and not data["crops"].has(item["crop"]) or not (item["plan"] in ["", "rest"] or data["crops"].has(item["plan"]))):
					return false
				if part != "cows" and not item["sale"].is_empty() and not _same(LAND_SALE, item["sale"]):
					return false
				if part == "cows" and not item["revealed"] and not (item["info"].get("told") is Array and item["info"].get("found") is Array):
					return false
				if part == "cows" and not _cow_fits(data, model["cows"][0], item):
					return false
				if part == "cows" and not item["sale"].is_empty() and not (item["sale"].has_all(SALE) and (item["sale"]["seen"] as Array).size() == farms.size()):
					return false
	for i: Variant in loaded["order"]:
		if typeof(i) != TYPE_INT or i < 0 or i >= farms.size():
			return false
	if loaded["phase"] == "play" and (loaded["turn"] < 0 or loaded["turn"] >= (loaded["order"] as Array).size()):
		return false
	if (loaded["rng"] as Array).size() != 4 or loaded["round"] < 0:
		return false
	for trader: Variant in loaded["traders"]:
		if not _same(fresh["traders"][0], trader) or (trader["memory"] as Array).size() != farms.size() or not _all_int(trader["memory"]) or not data["traders"].has(trader["type"]):
			return false
	for offer: Variant in loaded["offers"]:
		if typeof(offer) != TYPE_DICTIONARY or not (offer as Dictionary).has_all(OFFER) or not (offer["spans"] is Dictionary and offer["told"] is Array and offer["seen"] is Array and offer["seen"].all(func(x: Variant) -> bool: return x is Dictionary)) or (offer["seen"] as Array).size() != farms.size():
			return false
		if typeof(offer["trader"]) != TYPE_INT or offer["trader"] < 0 or offer["trader"] >= (loaded["traders"] as Array).size() or not _cow_fits(data, model["cows"][0], offer["cow"]):
			return false
	for c: Variant in loaded["contracts"]:
		if not _same(CONTRACT, c) or not data["goods"].has(c["good"]) or c["owner"] < -1 or c["owner"] >= farms.size() or c["taker"] < -1 or c["taker"] >= farms.size() or c["delivered"] < 0 or c["delivered"] > c["qty"]:
			return false
	return true


## Der Baum des Hofs: nur Bekanntes, jedes einmal und nie über das Höchste. An ihm hängt, wie viele Plätze der Hof hat.
static func _hof_fits(data: Dictionary, farm: Dictionary) -> bool:
	var seen: Array = []
	for own: Variant in farm["hof"]:
		if typeof(own) != TYPE_DICTIONARY or typeof(own.get("id")) != TYPE_STRING or typeof(own.get("level")) != TYPE_INT:
			return false
		if not data["hof"].has(own["id"]) or seen.has(own["id"]) or own["level"] < 1 or own["level"] > Talents.hof_max(data, own["id"]):
			return false
		seen.append(own["id"])
	return farm["hof_xp"] >= 0


static func _family_fits(data: Dictionary, farm: Dictionary) -> bool:
	if not farm["lead"] in ["", Family.HOME] + Family.TRADES or farm["head"]["health"] < 0 or farm["head"]["health"] > 2:
		return false
	for kid: Variant in farm["kids"]:
		if not _same(KID, kid) or not Family.TRADES.has(kid["gift"]) or not kid["learned"] in [""] + Family.TRADES or not kid["trade"] in [""] + Family.TRADES:
			return false
	for s: Variant in farm["suitors"]:
		if not _same(SUITOR, s) or not data["suitors"].has(s["kind"]):
			return false
	if not farm["partner"].is_empty() and (not _same(PARTNER, farm["partner"]) or not data["suitors"].has(farm["partner"]["kind"])):
		return false
	return not farm["heir_due"] or not (farm["kids"] as Array).is_empty()


## Was für alle gilt. Unbekannte Namen würden beim Rechnen abstürzen, zu viele Runden nie enden.
static func _world_fits(data: Dictionary, loaded: Dictionary) -> bool:
	var limits: Dictionary = data["rules"]["game"]
	if not PHASES.has(loaded["phase"]) or not data["weather_by_id"].has(loaded["weather"]) or loaded["harvest_grade"] < 0 or loaded["harvest_grade"] > 2:
		return false
	if loaded["rounds"] < int(limits["rounds_min"]) or loaded["rounds"] > int(limits["rounds_max"]) or loaded["round"] >= loaded["rounds"]:
		return false
	if not (loaded["rng"] as Array).all(func(x: Variant) -> bool: return typeof(x) == TYPE_INT):
		return false
	if (loaded["land"] as Dictionary).values().any(func(pool: Dictionary) -> bool: return pool.values().any(func(n: int) -> bool: return n < 0)):
		return false
	var rumour: Dictionary = loaded["rumour"]
	return rumour.is_empty() or (typeof(rumour.get("good")) == TYPE_STRING and data["goods"].has(rumour["good"]) and typeof(rumour.get("up")) == TYPE_BOOL)


static func _cow_fits(data: Dictionary, model: Dictionary, cow: Variant) -> bool:
	if typeof(cow) != TYPE_DICTIONARY:
		return false
	for key: String in COW:
		if not cow.has(key) or typeof(cow[key]) != typeof(model[key]):
			return false
	return data["species"].has(cow["kind"]) and data["breeds"].has(cow["breed"]) and (cow["quirks"] as Array).all(func(id: Variant) -> bool: return typeof(id) == TYPE_STRING and data["quirks"].has(id))


## Ausrüstung und Gebäude eines Hofs: nur Bekanntes, und Stufen und Zustände, die es gibt.
static func _town_fits(data: Dictionary, farm: Dictionary) -> bool:
	for id: Variant in farm["tools"]:
		if typeof(id) != TYPE_STRING or not data["tools"].has(id):
			return false
	for id: String in data["buildings"]:
		var b: Dictionary = farm["buildings"][id]
		if b["level"] < 1 or b["level"] > (data["buildings"][id]["levels"] as Array).size() + 1 or b["condition"] < 0 or b["condition"] >= (data["condition_list"] as Array).size():
			return false
		if farm["site"] == id and b["level"] > (data["buildings"][id]["levels"] as Array).size():
			return false
	return farm["site"] == "" or data["buildings"].has(farm["site"])


static func _same(model: Variant, value: Variant) -> bool:
	if typeof(model) != typeof(value):
		return false
	if typeof(model) != TYPE_DICTIONARY:
		return true
	if (model as Dictionary).size() != (value as Dictionary).size():
		return false
	for key: String in model:
		if not value.has(key):
			return false
		if FREE.has(key):
			if typeof(model[key]) != typeof(value[key]):
				return false
		elif not _same(model[key], value[key]):
			return false
	return true


static func _all_int(list: Array) -> bool:
	return list.all(func(x: Variant) -> bool: return typeof(x) == TYPE_INT)
