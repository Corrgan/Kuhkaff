extends RefCounted
## Was vom Lager nicht übrig ist: Essen, Saat und Winterfutter. Der Kontorist und die Anzeige rechnen beide hiermit. Nur lesend,
## am Zustand ändert das nichts.

const Family := preload("res://core/family.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Talents := preload("res://core/talents.gd")
const Carpenter := preload("res://core/carpenter.gd")
const Fodder := preload("res://core/fodder.gd")
## Welche Abschlüsse je Jahreszeit noch aus dem alten Lager essen, bis die nächste Ernte da ist.
## Jahreszeiten wie in closing.gd. Nicht von dort geladen: closing.gd braucht den Kern, der hierher führt.
const SUMMER: int = 1
const AUTUMN: int = 2
const UNTIL_HARVEST: Array = [[0], [1, 2, 3, 0], [2, 3, 0], [3, 0]]


## Essen für diese Jahreszeiten, der Schwund eingerechnet.
static func food(data: Dictionary, state: Dictionary, farm: Dictionary, seasons: Array) -> int:
	var need: int = Family.food_need(data, state, farm)
	var sum: int = 0
	for s: int in seasons:
		sum += maxi(0, need - Sidelines.grain(data, farm, s))
	return Carpenter.before_spoil(sum, Carpenter.spoil_permille(data, farm, "rye"))


## Was die Dreifelderwirtschaft in Runde round_ auf diesem Feld vorsieht, "" nie: der eigene Plan, sonst je Erntejahr ein
## Drittel Roggen (im Herbst davor), ein Drittel Hafer (im Frühling) und ein Drittel Brache ("rest"). Gedreht wird
## paarweise: Feld 1 und 2 sind zu Beginn mit Roggen bestellt, 3 und 4 bekommen Hafer, 5 und 6 ruhen.
static func rotation(farm: Dictionary, i: int, round_: int) -> String:
	var plan: String = farm["fields"][i]["plan"]
	var harvest_year: int = round_ / 4 + (1 if round_ % 4 == AUTUMN else 0)
	return plan if plan != "" else ["rye", "oats", "rest"][(harvest_year + i / 2) % 3]


## Die leeren Felder, auf die jetzt nach Plan diese Sorte gehört.
static func fields_to_sow(farm: Dictionary, round_: int, crop_id: String) -> Array:
	return range((farm["fields"] as Array).size()).filter(func(i: int) -> bool: return farm["fields"][i]["crop"] == "" and rotation(farm, i, round_) == crop_id)


## Saat für diese Sorte, die noch vor der nächsten Ernte in die Erde muss. Jedes Feld zählt nur für die eine Sorte,
## die dann darauf gehört; Brache zählt nicht.
static func sowing_need(data: Dictionary, state: Dictionary, farm: Dictionary, crop_id: String) -> int:
	var crop: Dictionary = data["crops"][crop_id]
	var round_: int = int(state["round"])
	var now: int = round_ % 4
	var when: int = int(crop["sow_season"])
	# Was erst nach der nächsten Ernte gesät wird, kommt aus dieser.
	if not UNTIL_HARVEST[now].has(when):
		return 0
	var fields: int = 0
	if now == when:
		fields = fields_to_sow(farm, round_, crop_id).size()
	else:
		var then: int = round_ + posmod(when - now, 4)
		for i: int in (farm["fields"] as Array).size():
			var field: Dictionary = farm["fields"][i]
			var winters: bool = now != SUMMER and field["crop"] == "rye" and not field["harvested"]
			if not (winters and when == 0) and rotation(farm, i, then) == crop_id:
				fields += 1
	# Bis zur Aussaat verdirbt an jedem Abschluss ein wenig: das hält die Reserve mit zurück.
	var out: int = fields * Talents.seed_need(data, farm, crop)
	for i: int in posmod(when - now, 4):
		out = Carpenter.before_spoil(out, Carpenter.spoil_permille(data, farm, crop_id))
	return out


## Was die gewählte Fütterung von dieser Ware braucht, der Schwund bis zum Winter eingerechnet.
static func fodder(data: Dictionary, state: Dictionary, farm: Dictionary, good: String) -> int:
	var parts: Dictionary = Fodder.wanted(data, farm["fodder"], Fodder.farm_need(data, state, farm))
	return Fodder.store(parts["hay"] if good == "hay" else parts["want"][good], Carpenter.spoil_permille(data, farm, good), int(state["round"]) % 4)


## {Ware: {"food": n, "seed": n, "fodder": n}} für Roggen und Hafer. Gegessen wird zuerst Roggen; was er nicht deckt, hält Hafer zurück.
static func view(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var all: int = food(data, state, farm, UNTIL_HARVEST[int(state["round"]) % 4])
	var rye: int = sowing_need(data, state, farm, "rye")
	var rye_fodder: int = fodder(data, state, farm, "rye")
	var from_rye: int = mini(all, maxi(0, int(farm["stock"]["rye"]) - rye - rye_fodder))
	return {"rye": {"food": all, "seed": rye, "fodder": rye_fodder},
		"oats": {"food": all - from_rye, "seed": sowing_need(data, state, farm, "oats"), "fodder": fodder(data, state, farm, "oats")}}


## Was neben dem Vieh von Roggen und Hafer liegen bleiben muss, wenn so verfüttert wird, wie offer (Fodder.offer) sagt:
## {Sorte: {"seed", "food", "free"}}. Gegessen wird zuerst Roggen, bis zum Füttern auch dann, wenn das Vieh ihn bekommen soll.
## Was er nach Saat und Vieh nicht hergibt, muss der Hafer decken, zusammen also nie doppelt. Reicht beides nicht, steht der
## Rest beim Hafer, und wenn nur Roggen verfüttert wird, dort. free = Vorrat ohne die Reserve. reserve ist die Sicht von oben.
static func beside(stock: Dictionary, reserve: Dictionary, offer: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	var need: Dictionary = offer["need"]
	var left: int = _all_food(reserve, offer)
	for good: String in ["rye", "oats"]:
		var there: int = maxi(0, int(stock[good]) - int(reserve[good]["seed"]))
		var eaten: int = clampi(maxi(there - int(need[good]), int(offer["eaten"]) if good == "rye" else 0), 0, mini(there, left))
		out[good] = {"seed": int(reserve[good]["seed"]), "food": eaten}
		left -= eaten
	out["rye" if int(need["rye"]) > 0 and int(need["oats"]) == 0 else "oats"]["food"] += left
	for good: String in out:
		out[good]["free"] = maxi(0, int(stock[good]) - int(out[good]["seed"]) - int(out[good]["food"]))
	return out


static func _all_food(reserve: Dictionary, offer: Dictionary) -> int:
	return maxi(int(reserve["rye"]["food"]), int(offer["eaten"]))


## Was dazukommen muss, damit Vieh, Saat und Küche bis zur nächsten Ernte genug haben: {Ware: Menge}. {} = es reicht, keine
## Sorte ist knapper als beside sagt. Wird kein Korn verfüttert, geht es nur ums Heu. me ist die Sicht des Hofs auf sich.
static func missing(me: Dictionary, season: int, offer: Dictionary) -> Dictionary:
	var stock: Dictionary = me["stock"]
	var reserve: Dictionary = me["reserve"]
	var need: Dictionary = offer["need"]
	var out: Dictionary = {"hay": int(offer["lack"]["hay"])}
	var parts: Dictionary = beside(stock, reserve, offer)
	if ["rye", "oats"].any(func(good: String) -> bool: return int(need[good]) > int(parts[good]["free"])):
		var rye: int = int(reserve["rye"]["seed"]) + int(need["rye"])
		out["rye"] = maxi(0, rye + int(offer["eaten"]) - int(stock["rye"]))
		var left: int = maxi(0, _all_food(reserve, offer) - (int(stock["rye"]) + int(out["rye"]) - rye))
		out["oats"] = maxi(0, int(reserve["oats"]["seed"]) + int(need["oats"]) + left - int(stock["oats"]))
		# Einzeln gerechnet verdirbt je Posten ein wenig zu wenig. Darum einmal durchspielen und aufrunden, bis es reicht.
		for i: int in 200:
			var short: String = _runs_out(me, season, offer["want"], int(stock["rye"]) + int(out["rye"]), int(stock["oats"]) + int(out["oats"]))
			if short == "":
				break
			out[short] += 1
	for good: String in out.keys():
		if int(out[good]) == 0:
			out.erase(good)
	return out


## Welche Sorte mit diesem Lager vor der Ernte nicht reicht, "" = keine: Roggen kommt im Herbst in die Erde, an jedem Abschluss
## verdirbt etwas, dann essen die Leute, im Winter danach das Vieh, im Frühling wird Hafer gesät.
static func _runs_out(me: Dictionary, season: int, want: Dictionary, rye: int, oats: int) -> String:
	var spoil: Dictionary = me["spoil_permille"]
	var sown: int = me["reserve"]["oats"]["seed"]
	rye -= int(me["reserve"]["rye"]["seed"])
	for s: int in range(season, 5):
		if s == 4:
			oats -= sown
		rye -= rye * int(spoil["rye"]) / 1000
		oats -= oats * int(spoil["oats"]) / 1000
		sown -= sown * int(spoil["oats"]) / 1000
		var food: int = me["food_by_season"][s % 4]
		var eaten: int = clampi(rye, 0, food)
		rye -= eaten
		oats -= food - eaten
		if s == AUTUMN + 1:
			rye -= int(want["rye"])
			oats -= int(want["oats"])
		if rye < 0:
			return "rye"
		if oats < 0:
			return "oats"
	return ""
