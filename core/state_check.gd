extends RefCounted
## Prüft beim Laden, ob ein Spielstand die erwartete Form hat. Schützt vor Abstürzen, nicht vor Schummeln.

## Felder mit wechselndem Inhalt: Hier zählt nur der Typ.
const FREE: Array[String] = ["report", "ranking", "rumour", "quirks", "claims", "seen", "blocked", "lies", "bust_rounds", "order", "negotiation", "deal", "offers", "farms", "cows", "fields", "meadows"]
const NEGOTIATION: Array[String] = ["mode", "farm", "trader", "cow", "price", "limit", "patience", "last_bid", "named", "silences", "called_back", "status", "concealed"]
const DEAL: Array[String] = ["opener", "seller", "buyer", "turn", "cow", "quick", "status", "price", "bid", "told", "seen", "looks", "named", "patience"]
const OFFER: Array[String] = ["id", "trader", "place", "cow", "claims", "ask", "limit", "seen"]


## fresh ist ein frisch angelegter Spielstand mit denselben Daten.
static func fits(fresh: Dictionary, loaded: Dictionary) -> bool:
	if not _same(fresh, loaded):
		return false
	var farms: Array = loaded["farms"]
	var model: Dictionary = fresh["farms"][0]
	for farm: Variant in farms:
		if not _same(model, farm) or farm["days"] < 0 or (farm["memory"] as Array).size() != farms.size():
			return false
		for part: String in ["fields", "meadows", "cows"]:
			for item: Variant in farm[part]:
				if not _same(model[part][0], item):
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
	var n: Dictionary = loaded["negotiation"]
	return (n.is_empty() or n.has_all(NEGOTIATION)) and _deal_fits(loaded["deal"], farms)


static func _deal_fits(d: Dictionary, farms: Array) -> bool:
	if d.is_empty():
		return true
	if not d.has_all(DEAL):
		return false
	for role: String in ["opener", "seller", "buyer", "turn"]:
		if typeof(d[role]) != TYPE_INT or d[role] < 0 or d[role] >= farms.size():
			return false
	return farms[d["seller"]]["cows"].any(func(c: Dictionary) -> bool: return c["id"] == d["cow"])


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
