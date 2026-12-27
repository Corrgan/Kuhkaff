extends RefCounted
## Was vom Lager nicht übrig ist: Essen und Saat. Der Kontorist und die Anzeige rechnen beide hiermit. Nur lesend,
## am Zustand ändert das nichts.

const Family := preload("res://core/family.gd")
const Sidelines := preload("res://core/sidelines.gd")
const Talents := preload("res://core/talents.gd")
const Carpenter := preload("res://core/carpenter.gd")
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


## {Ware: {"food": n, "seed": n}} für Roggen und Hafer. Gegessen wird zuerst Roggen; was er nicht deckt, hält Hafer zurück.
static func view(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var all: int = food(data, state, farm, UNTIL_HARVEST[int(state["round"]) % 4])
	var rye: int = sowing_need(data, state, farm, "rye")
	var from_rye: int = mini(all, maxi(0, int(farm["stock"]["rye"]) - rye))
	return {"rye": {"food": all, "seed": rye}, "oats": {"food": all - from_rye, "seed": sowing_need(data, state, farm, "oats")}}
