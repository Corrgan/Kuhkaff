extends RefCounted
## Baut Anzeigetexte aus Sicht und Epochendaten. Rechnet nur mit dem, was der Hof wissen darf.

const Texts := preload("res://io/texts.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")

const QUARTERS: Array[String] = ["", "¼", "½", "¾"]


static func years(seasons: int) -> String:
	var whole: String = str(seasons / 4) if seasons >= 4 or seasons % 4 == 0 else ""
	return whole + QUARTERS[seasons % 4]


static func good(id: String) -> String:
	return Texts.say("GOOD_" + id.to_upper())


static func unit(id: String) -> String:
	return Texts.say("UNIT_" + id.to_upper())


static func cow_title(cow: Dictionary) -> String:
	return Texts.say("UI_COW_TITLE", {"cow": cow["name"], "color": cow["color"], "breed": "BREED_" + str(cow["breed"]).to_upper()})


static func quirks(ids: Array) -> String:
	return ", ".join(ids.map(func(id: String) -> String: return Texts.say("QUIRK_" + id.to_upper())))


static func values(d: Dictionary) -> String:
	return Texts.say("UI_COW_VALUES", {"years": years(d["age"]), "milk": d["milk"], "health": d["health"], "temper": d["temper"]})


## Eigene Blicke als Zeile, leer ohne Blick.
static func seen(spans: Dictionary) -> String:
	var parts: Array = []
	for aspect: String in Cows.ASPECTS:
		if spans.has(aspect):
			var from: String = years(spans[aspect][0]) if aspect == "age" else str(spans[aspect][0])
			var to: String = years(spans[aspect][1]) if aspect == "age" else str(spans[aspect][1])
			parts.append(Texts.say("UI_SEEN_" + aspect.to_upper(), {"from": from, "to": to}))
	if spans.has("quirks"):
		parts.append(quirks(spans["quirks"]))
	return "" if parts.is_empty() else Texts.say("UI_SEEN", {"list": ", ".join(parts)})


## Was das Tier wert wäre, wenn Angaben und eigene Blicke stimmen. Eigene Blicke zählen mehr als Worte.
static func guess(data: Dictionary, v: Dictionary, cow: Dictionary, claims: Dictionary, spans: Dictionary) -> int:
	var breed: Dictionary = data["breeds"][cow["breed"]]
	var model: Dictionary = {"age": 24, "weight": cow["weight"], "quirks": (claims.get("quirks", []) as Array).duplicate()}
	for aspect: String in ["milk", "health", "temper"]:
		model[aspect] = (int(breed[aspect][0]) + int(breed[aspect][1])) / 2
	for aspect: String in Cows.ASPECTS:
		if spans.has(aspect):
			model[aspect] = (int(spans[aspect][0]) + int(spans[aspect][1])) / 2
		elif claims.has(aspect):
			model[aspect] = claims[aspect]
	for id: String in spans.get("quirks", []):
		if not (model["quirks"] as Array).has(id):
			model["quirks"].append(id)
	return Cows.value(data, model, v["market"]["cattle"]["level"])


## Genaue Vorschau auf Kauf oder Verkauf. Der Kern rechnet mit derselben Formel.
static func quote(data: Dictionary, v: Dictionary, id: String, qty: int, buying: bool) -> Dictionary:
	return Market.quote(data, {"market": v["market"], "farms": v["farms"]}, id, qty, buying, v["market"][id]["buy_percent" if buying else "sell_percent"])


static func affordable(data: Dictionary, v: Dictionary, id: String) -> int:
	var lo: int = 0
	var hi: int = data["rules"]["trade"]["max_qty"]
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if int(quote(data, v, id, mid, true)["total"]) <= int(v["me"]["money"]):
			lo = mid
		else:
			hi = mid - 1
	return lo


## Ertrag eines Felds in Scheffel bei schlechter, mittlerer und guter Ernte, vor dem Zehnten.
static func yields(data: Dictionary, crop: String, soil: int) -> Array:
	var c: Dictionary = data["crops"][crop]
	return (c["yield_tenths"] as Array).map(func(f: int) -> int: return int(c["seed"]) * f * (soil + int(data["rules"]["field"]["soil_offset"])) / 1000)


static func event(e: Dictionary) -> String:
	if e["key"] == "LOOK_AGE":
		return Texts.say("UI_LOOK_AGE", {"cow": e["args"]["cow"], "from": years(e["args"]["from"]), "to": years(e["args"]["to"])})
	return Texts.say(e["key"], e["args"])


static func rumour(r: Dictionary) -> String:
	return Texts.say("RUMOUR_UP" if r["up"] else "RUMOUR_DOWN", {"good": good(r["good"])})


static func signed_money(amount: int) -> String:
	return ("+" if amount > 0 else "") + Texts.money(amount)
