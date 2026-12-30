extends RefCounted
## Nebenbei (Regel 17): kleine Einkünfte ohne Arbeit. Drei Plätze (mit dem Hof-Talent einer mehr), sieben Sachen (sidelines.json), jede je Hof nur einmal.
## Ein Hof führt in sidelines je Sache die Runde, in der er sie gekauft hat, und in side_places, was auf welchem Platz steht
## ("" = frei). Der Platz bleibt, auch wenn ein anderer geräumt wird.
## Eintrag: price, income und grain je Jahreszeit (grain = Scheffel weniger für die Küche), by_weather = Ertrag je Wetter,
## fox_percent = so oft holt der Fuchs den Ertrag einer Runde, bonus_with/bonus = Zuschlag, wenn auch jenes auf dem Hof steht,
## after_rounds = so lange trägt es nichts, needs_retired = erst, wenn Mudder auf dem Altenteil ist,
## upkeep = Kosten je Runde, days_off = Arbeitstage weniger je Runde, birth_percent = Zuschlag auf rules.json family.birth_percent.

const Rng := preload("res://core/rng.gd")
const Talents := preload("res://core/talents.gd")

## Kostet nur und bringt nichts. Hat deshalb eigene Sätze.
const HORSE: String = "horse"


static func slots(data: Dictionary, farm: Dictionary) -> int:
	return int(data["rules"]["sidelines"]["slots"]) + Talents.effect(data, farm, "side_slots")


static func check_buy(data: Dictionary, farm: Dictionary, id: String) -> String:
	if not data["sidelines"].has(id):
		return "no_such_sideline"
	var s: Dictionary = data["sidelines"][id]
	if farm["sidelines"].has(id):
		return "already_owned"
	if farm["sidelines"].size() >= slots(data, farm):
		return "no_free_slot"
	if s["needs_retired"] and not farm["retired"]:
		return "mudder_busy"
	return "" if int(farm["money"]) >= int(s["price"]) else "no_money"


static func buy(data: Dictionary, state: Dictionary, farm: Dictionary, id: String) -> Array:
	var cost: int = data["sidelines"][id]["price"]
	farm["money"] -= cost
	farm["sidelines"][id] = state["round"]
	farm["side_places"][farm["side_places"].find("")] = id
	if id == HORSE:
		return [{"key": "SIDELINE_BOUGHT_HORSE", "args": {"money": cost, "days": data["sidelines"][id]["days_off"]}}]
	return [{"key": "SIDELINE_BOUGHT", "args": {"thing": "SIDELINE_" + id.to_upper(), "money": cost}}]


static func check_clear(farm: Dictionary, id: String) -> String:
	return "" if farm["sidelines"].has(id) else "not_owned"


## Räumen gibt kein Geld zurück.
static func clear(farm: Dictionary, id: String) -> Array:
	farm["sidelines"].erase(id)
	farm["side_places"][farm["side_places"].find(id)] = ""
	return [{"key": "SIDELINE_CLEARED_HORSE" if id == HORSE else "SIDELINE_CLEARED", "args": {"thing": "SIDELINE_" + id.to_upper()}}]


static func is_ripe(data: Dictionary, state: Dictionary, farm: Dictionary, id: String) -> bool:
	return int(state["round"]) - int(farm["sidelines"][id]) >= int(data["sidelines"][id]["after_rounds"])


## Scheffel, die diese Jahreszeit nicht aus dem Speicher kommen müssen.
static func grain(data: Dictionary, farm: Dictionary, season: int) -> int:
	var out: int = 0
	for id: String in data["sidelines"]:
		if farm["sidelines"].has(id):
			out += int(data["sidelines"][id]["grain"][season])
	return out


## Summe eines Werts über alles, was auf dem Hof steht: upkeep, days_off oder birth_percent.
static func sum(data: Dictionary, farm: Dictionary, key: String) -> int:
	var out: int = 0
	for id: String in farm["sidelines"]:
		out += int(data["sidelines"][id][key])
	return out


## Ertrag zum Rundenwechsel, ohne den Fuchs.
static func yield_of(data: Dictionary, farm: Dictionary, id: String, season: int, weather: String) -> int:
	var s: Dictionary = data["sidelines"][id]
	var out: int = int(s["income"][season]) + int(s["by_weather"].get(weather, 0))
	if out > 0 and s["bonus_with"] != "" and farm["sidelines"].has(s["bonus_with"]):
		out += int(s["bonus"])
	return out * percent(data, farm) / 100


## Was vom üblichen Geld aus dem Nebenbei kommt, mit dem Hof-Talent mehr als 100.
static func percent(data: Dictionary, farm: Dictionary) -> int:
	return 100 + Talents.effect(data, farm, "side_percent")


## Liefert die Meldungen für den Hof. Über die Liste aus den Daten, damit nach dem Laden gleich gewürfelt wird.
static func close(data: Dictionary, state: Dictionary, farm: Dictionary, season: int) -> Array:
	var out: Array = []
	for id: String in data["sidelines"]:
		if not farm["sidelines"].has(id):
			continue
		var fox: int = data["sidelines"][id]["fox_percent"]
		if fox > 0 and Rng.chance(state["rng"], fox):
			out.append({"key": "CLOSE_FOX", "args": {"sideline": id}})
			continue
		var money: int = yield_of(data, farm, id, season, state["weather"]) if is_ripe(data, state, farm, id) else 0
		if money > 0:
			farm["money"] += money
			# sideline sagt der Bedienung, an welchem Gebäude die Münze aufsteigt.
			out.append({"key": "CLOSE_SIDELINE", "args": {"thing": "SIDELINE_" + id.to_upper(), "money": money, "sideline": id}})
	return out


## Unterhalt, zuletzt beim Abschluss: Er nimmt nur, was dann noch da ist, und bringt so niemanden in die Pleite.
static func pay_upkeep(data: Dictionary, farm: Dictionary) -> Array:
	var want: int = sum(data, farm, "upkeep")
	if want == 0:
		return []
	var paid: int = mini(want, farm["money"])
	farm["money"] -= paid
	return [{"key": "CLOSE_UPKEEP" if paid == want else "CLOSE_UPKEEP_NONE" if paid == 0 else "CLOSE_UPKEEP_SHORT", "args": {"money": paid}}]


## Platz 1 bis slots, 0 = steht nicht auf dem Hof.
static func place(farm: Dictionary, id: String) -> int:
	return farm["side_places"].find(id) + 1


## Was alle am Hof sehen, in der Reihenfolge der Daten.
static func public(data: Dictionary, farm: Dictionary) -> Array:
	return data["sidelines"].keys().filter(func(id: String) -> bool: return farm["sidelines"].has(id)).map(
		func(id: String) -> Dictionary: return {"id": id, "place": place(farm, id)})


## Alles für die Anzeige.
static func view(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var offers: Array = []
	var more: int = percent(data, farm)
	for id: String in data["sidelines"]:
		var s: Dictionary = data["sidelines"][id]
		var owned: bool = farm["sidelines"].has(id)
		var weather: Array = s["by_weather"].values()
		offers.append({"id": id, "price": s["price"], "owned": owned, "place": place(farm, id), "reason": check_buy(data, farm, id), "clear_reason": check_clear(farm, id),
			"income": s["income"].map(func(n: int) -> int: return n * more / 100), "grain": s["grain"].duplicate(), "weather_low": 0 if weather.is_empty() else int(weather.min()) * more / 100, "weather_high": 0 if weather.is_empty() else int(weather.max()) * more / 100,
			"fox_percent": s["fox_percent"], "bonus": int(s["bonus"]) * more / 100, "bonus_with": s["bonus_with"], "after_rounds": s["after_rounds"], "upkeep": s["upkeep"], "days_off": s["days_off"],
			"ripe_in": maxi(0, int(farm["sidelines"][id]) + int(s["after_rounds"]) - int(state["round"])) if owned else s["after_rounds"]})
	return {"slots": slots(data, farm), "free": slots(data, farm) - farm["sidelines"].size(), "offers": offers}
