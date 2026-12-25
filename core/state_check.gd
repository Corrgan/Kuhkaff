extends RefCounted
## Prüft beim Laden, ob ein Spielstand die erwartete Form hat. Schützt vor Abstürzen, nicht vor Schummeln.

## Felder mit wechselndem Inhalt: Hier zählt nur der Typ.
const FREE: Array[String] = ["report", "ranking", "rumour", "quirks", "sale", "info", "bids", "blocked", "lies", "bust_rounds", "order", "sales", "offers", "farms", "cows", "fields", "meadows", "traits", "tools", "contracts"]
const OFFER: Array[String] = ["trader", "cow", "spans", "told", "ask", "floor", "seen"]
const SALE: Array[String] = ["price", "floor", "told", "seen"]
const CONTRACT: Dictionary = {"id": 0, "owner": 0, "taker": 0, "good": "", "qty": 0, "delivered": 0, "price": 0, "due": 0, "color": "", "max_years": 0, "counts": true}


## fresh ist ein frisch angelegter Spielstand mit denselben Daten.
static func fits(data: Dictionary, fresh: Dictionary, loaded: Dictionary) -> bool:
	if not _same(fresh, loaded):
		return false
	var farms: Array = loaded["farms"]
	var model: Dictionary = fresh["farms"][0]
	for farm: Variant in farms:
		if not _same(model, farm) or farm["days"] < 0 or (farm["memory"] as Array).size() != farms.size():
			return false
		for own: Variant in farm["traits"]:
			if typeof(own) != TYPE_DICTIONARY or typeof(own.get("id")) != TYPE_STRING or typeof(own.get("level")) != TYPE_INT:
				return false
		if not _town_fits(data, farm):
			return false
		for part: String in ["fields", "meadows", "cows"]:
			for item: Variant in farm[part]:
				if not _same(model[part][0], item):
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
		if not _same(fresh["traders"][0], trader) or (trader["memory"] as Array).size() != farms.size():
			return false
	for offer: Variant in loaded["offers"]:
		if typeof(offer) != TYPE_DICTIONARY or not (offer as Dictionary).has_all(OFFER) or (offer["seen"] as Array).size() != farms.size():
			return false
	for c: Variant in loaded["contracts"]:
		if not _same(CONTRACT, c) or not data["goods"].has(c["good"]) or c["owner"] < -1 or c["owner"] >= farms.size() or c["taker"] < -1 or c["taker"] >= farms.size() or c["delivered"] < 0 or c["delivered"] > c["qty"]:
			return false
	return true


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
