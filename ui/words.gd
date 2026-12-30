extends RefCounted
## Baut Anzeigetexte aus Sicht und Epochendaten. Rechnet nur mit dem, was der Hof wissen darf.

const Closing := preload("res://core/closing.gd")
const Reserve := preload("res://core/reserve.gd")
const Texts := preload("res://io/texts.gd")
const Cows := preload("res://core/cows.gd")
const Market := preload("res://core/market.gd")

const QUARTERS: Array[String] = ["", "¼", "½", "¾"]


static func years(seasons: int) -> String:
	var whole: String = str(seasons / 4) if seasons >= 4 or seasons % 4 == 0 else ""
	return whole + QUARTERS[seasons % 4]


static func good(id: String) -> String:
	return Texts.say("GOOD_" + id.to_upper())


static func unit(id: String, n: int = 0) -> String:
	var key: String = "UNIT_" + id.to_upper()
	return Texts.say(key + "_ONE" if n == 1 and Texts.has_key(key + "_ONE") else key)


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


## Vor- und Nachteil einer Eigenart, aus Talents.nature_view.
static func nature(n: Dictionary) -> Array:
	return ["+ " + event(n["up"]), "− " + event(n["down"])]


static func rumour(r: Dictionary) -> String:
	return Texts.say("RUMOUR_UP" if r["up"] else "RUMOUR_DOWN", {"good": good(r["good"])})


static func signed_money(amount: int) -> String:
	return ("+" if amount > 0 else "") + Texts.money(amount)


## Was beim Abschluss sicher vom Geld abgeht: [[Schlüssel, Pfennig]]. Vom Zins erst, wenn dem Vogt geantwortet ist, und
## nur, was er dabei nicht gleich mitgenommen hat.
static func due(data: Dictionary, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var out: Array = []
	var bailiff: Dictionary = v["bailiff"]
	if not bailiff.is_empty() and bailiff["answer"] != "" and int(bailiff["bill"]["open"]) > 0:
		out.append(["UI_DUE_RENT" if int(bailiff["bill"]["paid"]) == 0 else "UI_DUE_RENT_REST", int(bailiff["bill"]["open"])])
	if int(me["hands"]) > 0:
		out.append(["UI_DUE_WAGES", int(me["hands"]) * int(me["hand_wage"])])
	if me["corvee"] == "open":
		out.append(["UI_DUE_CORVEE", int(me["corvee_fee"]) * int(data["rules"]["lord"]["corvee_skip_percent"]) / 100])
	return out


static func due_sum(data: Dictionary, v: Dictionary) -> int:
	return due(data, v).reduce(func(sum: int, part: Array) -> int: return sum + int(part[1]), 0)


## Was in der Leiste steht: nach der Antwort an den Vogt immer, sonst erst, wenn das Geld nicht reicht.
static func due_shown(data: Dictionary, v: Dictionary) -> int:
	var sum: int = due_sum(data, v)
	var answered: bool = not (v["bailiff"] as Dictionary).is_empty() and v["bailiff"]["answer"] != ""
	return sum if answered or sum > int(v["me"]["money"]) else 0


## Die kleine Zeile unter dem Geld: was fällig ist, sonst was im Herbst kommt. "" = nichts.
static func due_tag(data: Dictionary, v: Dictionary) -> String:
	var due_: int = due_shown(data, v)
	if due_ > 0:
		return Texts.say("UI_DUE_TAG", {"money_text": Texts.money(due_, "SHORT")})
	var rent: int = rent_ahead(v)
	return "" if rent <= 0 else Texts.say("UI_RENT_TAG", {"money_text": Texts.money(rent, "SHORT")})


## Wie viel fehlt. 0 = es reicht.
static func short(data: Dictionary, v: Dictionary) -> int:
	return maxi(0, due_sum(data, v) - int(v["me"]["money"]))


## Der Zins, der noch vom Geld abgeht. Nach der Antwort nur noch der Rest, im Winter nichts.
static func rent_ahead(v: Dictionary) -> int:
	if int(v["season"]) == 3:
		return 0
	var bailiff: Dictionary = v["bailiff"]
	if not bailiff.is_empty() and bailiff["answer"] != "":
		return int(bailiff["bill"]["open"])
	return int(v["me"]["rent"])


## Die Geldposten eines Abschlusses: [[Schlüssel, Pfennig, ist ein Stand]]. Leer, wenn kein Zins, Notverkauf oder Helfer dabei war.
## Was keine Meldung mit Betrag hat, steht als Rest da, damit die Rechnung immer aufgeht.
static func money_bill(report: Dictionary, farm: String) -> Array:
	var sums: Dictionary = {"income": 0, "rent": 0, "early": 0, "wages": 0, "other": 0, "horse": 0, "emergency": 0}
	var helped: bool = false
	var seized: bool = false
	var lost: bool = false
	var side: int = 0
	var skipped: bool = false
	var fed: bool = false
	for e: Dictionary in report["lines"]:
		var args: Dictionary = e["args"]
		var money: int = int(args.get("money", 0))
		match str(e["key"]):
			"CLOSE_RENT", "CLOSE_RENT_LESS", "CLOSE_RENT_UNPAID", "CLOSE_RENT_CAUGHT":
				sums["rent"] -= money
				# Was der Vogt schon vor dem Abschluss hatte, fehlt in „Vorher“ bereits.
				sums["early"] += int(args.get("early", 0))
			"CLOSE_WAGES":
				sums["wages"] -= money
			"CLOSE_CORVEE_SKIPPED", "CLOSE_FOOD_BOUGHT":
				sums["other"] -= money
				skipped = skipped or e["key"] == "CLOSE_CORVEE_SKIPPED"
				fed = fed or e["key"] == "CLOSE_FOOD_BOUGHT"
			# Geld für verkaufte Kühe und verkauftes Land kam schon vor dem Abschluss und steckt in „Vorher“.
			"CLOSE_BULL_CALF":
				sums["income"] += money
			"CLOSE_EMERGENCY_SALE", "CLOSE_FORCED_SALE", "CLOSE_LAND_FORCED":
				sums["emergency"] += money
			"CLOSE_FAMILY_HELP":
				helped = helped or args.get("farm", "") == farm
			"CLOSE_SEIZED":
				seized = seized or args.get("farm", "") == farm
			"CLOSE_UPKEEP", "CLOSE_UPKEEP_SHORT":
				sums["horse"] -= money
			"CLOSE_SIDELINE":
				side += money
			"CLOSE_FARM_LOST":
				lost = lost or args.get("farm", "") == farm
	# Beim Untergang bleibt sonst nur die gestrichene Schuld im Rest, dann darf er so heißen.
	if lost:
		sums["income"] += side
	if sums["rent"] == 0 and sums["emergency"] == 0 and not helped and not seized and not lost:
		return []
	var before: int = report["before"]["money"]
	var after: int = report["after"]["money"]
	var rest: int = after - before
	for key: String in sums:
		rest -= int(sums[key])
	var out: Array = [["UI_BILL_BEFORE", before, true]]
	for part: Array in [["UI_BILL_INCOME", sums["income"]], ["UI_BILL_RENT", sums["rent"]], ["UI_BILL_PAID", sums["early"]], ["UI_BILL_WAGES", sums["wages"]], ["UI_BILL_CORVEE" if not fed else "UI_BILL_OTHER" if skipped else "UI_BILL_FOOD", sums["other"]], ["SIDELINE_HORSE", sums["horse"]], ["UI_BILL_EMERGENCY", sums["emergency"]],
			["UI_BILL_FAMILY" if helped else "UI_BILL_SEIZED" if seized else "UI_BILL_WRITTEN_OFF" if lost and rest > 0 else "UI_BILL_REST", rest]]:
		if int(part[1]) != 0:
			out.append([part[0], part[1], false])
	out.append(["UI_BILL_AFTER", after, true])
	return out


## Was der Lehnsherr heute für so ein Stück verlangt, zum Vergleichen. which: „price“ mit eigener Gunst, „full_price“ ohne.
static func lord_price(v: Dictionary, kind: String, which: String) -> String:
	var offer: Dictionary = v["land"][kind]
	return Texts.say("UI_LAND_LORD_NONE") if int(offer["free"]) == 0 else Texts.say("UI_LAND_LORD", {"money_text": Texts.money(offer[which], "SHORT")})


## Wie viel von dieser Ware liegen bleiben soll: [[Wofür, Menge]]. Korn rechnet der Regelkern (core/reserve.gd), Heu
## core/fodder.gd. Im Frühling braucht es kein Winterheu, bis dahin wird wieder gemäht.
static func reserved(data: Dictionary, v: Dictionary, id: String) -> Array:
	var out: Array = []
	if id == "hay":
		if int(v["season"]) != Closing.SPRING:
			out.append(["UI_KEEP_WINTER", int(fodder_now(v)["need"]["hay"])])
	elif (v["me"]["reserve"] as Dictionary).has(id):
		var kept: Dictionary = v["me"]["reserve"][id]
		out = [["UI_KEEP_SEED", int(kept["seed"])], ["UI_KEEP_FOOD", int(kept["food"])], ["UI_KEEP_FODDER", int(kept["fodder"])]]
	return out.filter(func(p: Array) -> bool: return int(p[1]) > 0)


static func kept(data: Dictionary, v: Dictionary, id: String) -> int:
	return reserved(data, v, id).reduce(func(sum: int, p: Array) -> int: return sum + int(p[1]), 0)


## „40 für die Saat, 36 zum Essen“
static func kept_said(data: Dictionary, v: Dictionary, id: String) -> String:
	return ", ".join(reserved(data, v, id).map(func(p: Array) -> String: return Texts.say(p[0], {"n": p[1]})))


## Die geltende Verteilung fürs Winterfutter, wie Fodder.offer sie rechnet.
static func fodder_now(v: Dictionary) -> Dictionary:
	return v["me"]["fodder"]


## Was eine Verteilung verfüttert: [[Ware, Menge]].
static func fodder_goods(offer: Dictionary) -> Array:
	return ["hay", "oats", "rye"].filter(func(id: String) -> bool: return int(offer["share"][id]) > 0).map(func(id: String) -> Array: return [id, int(offer["need"][id])])


## „24 Bund Heu, 8 Scheffel Hafer und 4 Scheffel Roggen“
static func amounts(parts: Array) -> String:
	return listed(parts.map(func(p: Array) -> String: return "%d %s %s" % [p[1], unit(p[0], p[1]), good(p[0])]))


static func listed(all: Array) -> String:
	return str(all[0]) if all.size() == 1 else "%s %s %s" % [", ".join(all.slice(0, -1)), Texts.say("UI_AND"), all[-1]] if not all.is_empty() else ""


static func fodder_have(v: Dictionary, offer: Dictionary) -> String:
	return listed(fodder_goods(offer).map(func(p: Array) -> String: return str(int(v["me"]["stock"][p[0]]))))


## Was für diese Verteilung nachzukaufen ist, damit auch Saat und Küche reichen: [[Ware, Menge]]. Leer = es reicht.
static func fodder_missing(v: Dictionary, offer: Dictionary) -> Array:
	var missing: Dictionary = Reserve.missing(v["me"], v["season"], offer) if int(v["season"]) >= Closing.AUTUMN else {}
	return ["hay", "oats", "rye"].filter(func(id: String) -> bool: return missing.has(id)).map(func(id: String) -> Array: return [id, missing[id]])


## Was den Leuten bei diesem Abschluss zu essen fehlt, gerechnet wie core/closing.gd: Erst verdirbt etwas, im Sommer kommt die
## Ernte dazu, dann wird gegessen. {good: günstigste Sorte, n: so viel jetzt kaufen, money: Preis beim Abschluss}, {} = es
## reicht. planned = als wäre schon gesät und geerntet, was heute noch geht, denn das steht als eigener Punkt daneben.
## Ein Saatrest, der für kein Feld mehr reicht, zählt bei planned nicht als Essen, wenn sich das fehlende Korn kaufen lässt:
## Mit dem Kauf wird er wieder Saat. Ohne Kauf oder Säen wird er gegessen. rest_is_seed = auch ohne Geld für den Kauf.
static func meal(data: Dictionary, v: Dictionary, planned: bool, rest_is_seed: bool = false) -> Dictionary:
	var me: Dictionary = v["me"]
	var can: Callable = func(kind: String) -> bool: return planned and int(me["days"]) >= int(me["work"][kind]["next"])
	var stock: Dictionary = me["stock"].duplicate()
	var goods: Array = data["rules"]["food"]["goods"]
	var sow: Dictionary = sowing(data, v)
	if not sow.is_empty() and int(sow["empty"]) > 0:
		if can.call("sow"):
			stock[sow["good"]] -= int(sow["fits"]) * int(sow["each"])
			if int(sow["fits"]) < int(sow["empty"]) and (rest_is_seed or affordable(data, v, sow["good"]) >= int(sow["one"])):
				stock[sow["good"]] = 0
		# Die andere Sorte, sonst zählt der Kauf gleich wieder als Saat.
		goods = goods.filter(func(id: String) -> bool: return id != sow["good"])
	var need: int = me["food_need"]
	for f: Dictionary in me["fields"] if int(v["season"]) == Closing.SUMMER else []:
		if f["crop"] != "" and (f["harvested"] or can.call("harvest")):
			var got: int = yields(data, f["crop"], f["soil"])[v["harvest_grade"]]
			need -= got - got / int(data["rules"]["lord"]["tithe_divisor"])
	var lack: Callable = func(good: String, more: int) -> int:
		return need - data["rules"]["food"]["goods"].reduce(func(sum: int, id: String) -> int:
			var n: int = int(stock[id]) + (more if id == good else 0)
			return sum + n - n * int(me["spoil_permille"][id]) / 1000, 0)
	var short: int = lack.call("", 0)
	if short <= 0:
		return {}
	var out: Dictionary = {}
	for good: String in goods:
		var n: int = short
		while lack.call(good, n) > 0 and int(me["spoil_permille"][good]) < 1000:
			n += 1
		var cost: int = quote(data, v, good, n, true)["total"]
		if out.is_empty() or cost < int(out["cost"]):
			out = {"good": good, "n": n, "cost": cost}
	out["money"] = Market.quote(data, {"market": v["market"], "farms": v["farms"]}, "rye", short, true, data["rules"]["food"]["emergency_percent"])["total"]
	return out


## Wie viel Korn dieser Sorte „Das steht an“ für Vieh oder Küche nennt.
static func grain_wanted(data: Dictionary, v: Dictionary, id: String) -> int:
	for part: Array in fodder_missing(v, fodder_now(v)):
		if part[0] == id and id != "hay":
			return part[1]
	var food: Dictionary = meal(data, v, true)
	return int(food["n"]) if food.get("good", "") == id else 0


## Wie viele Felder mit dieser Saat noch zu bestellen sind und für wie viele das Korn reicht; „one“ fehlt fürs nächste
## Feld. {} = gerade keine Saatzeit.
static func sowing(data: Dictionary, v: Dictionary) -> Dictionary:
	for id: String in data["crops"]:
		var crop: Dictionary = data["crops"][id]
		if int(crop["sow_season"]) != int(v["season"]):
			continue
		var empty: int = (v["me"]["sow_now"] as Array).size()
		var each: int = v["me"]["seed"][id]
		var have: int = v["me"]["stock"][crop["good"]]
		return {"good": crop["good"], "each": each, "empty": empty, "fits": mini(empty, have / each), "lack": maxi(0, empty * each - have), "one": maxi(0, each * (mini(empty, have / each) + 1) - have)}
	return {}
