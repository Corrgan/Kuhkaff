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


## Spanne als Text; ein Stern heißt: nur laut Verkäufer.
static func span(aspect: String, s: Dictionary) -> String:
	var from: String = years(s["from"]) if aspect == "age" else str(s["from"])
	var to: String = years(s["to"]) if aspect == "age" else str(s["to"])
	return (from if from == to else from + "–" + to) + ("*" if s["said"] else "")


static func spans(all: Dictionary) -> String:
	return ", ".join(Cows.ASPECTS.filter(func(a: String) -> bool: return all.has(a)).map(func(a: String) -> String: return Texts.say("UI_SPAN_" + a.to_upper(), {"span": span(a, all[a])})))


static func both(told: Array, found: Array) -> Array:
	return told + found.filter(func(id: String) -> bool: return not told.has(id))


static func seller(v: Dictionary, offer: Dictionary) -> String:
	return v["traders"][offer["trader"]]["name"] if int(offer["owner"]) < 0 else v["farms"][offer["owner"]]["name"]


## Was das Tier wert wäre, wenn die Angaben stimmen: Mitte jeder Spanne.
static func guess(data: Dictionary, v: Dictionary, offer: Dictionary) -> int:
	var temper: Array = data["breeds"][offer["breed"]]["temper"]
	var model: Dictionary = {"weight": offer["weight"], "temper": (int(temper[0]) + int(temper[1])) / 2, "quirks": both(offer["told"], offer["found"])}
	for aspect: String in offer["spans"]:
		model[aspect] = (int(offer["spans"][aspect]["from"]) + int(offer["spans"][aspect]["to"])) / 2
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
	return Texts.say(e["key"], e["args"])


## Ein Posten einer Chance, etwa „Ansehen“.
static func influence(p: Dictionary) -> String:
	var source: String = str(p["source"]).to_upper()
	if source in ["SKILL", "TALENT", "PERK"]:
		return Texts.say("INFLUENCE_TRAIT", {"kind": "TRAIT_KIND_" + source, "name": "TRAIT_" + str(p["id"]).to_upper()})
	return Texts.say("INFLUENCE_" + source + ("" if p["id"] == "" else "_" + str(p["id"]).to_upper()))


static func rumour(r: Dictionary) -> String:
	return Texts.say("RUMOUR_UP" if r["up"] else "RUMOUR_DOWN", {"good": good(r["good"])})


static func signed_money(amount: int) -> String:
	return ("+" if amount > 0 else "") + Texts.money(amount)
