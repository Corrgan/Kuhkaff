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


## Saat für diese Sorte, die noch vor der nächsten Ernte in die Erde muss. In der Saatzeit zählen die leeren Felder,
## davor alle, die bis dahin frei sind: Im Frühling ist nur besetzt, wo Winterroggen steht.
static func sowing_need(data: Dictionary, state: Dictionary, farm: Dictionary, crop_id: String) -> int:
	var crop: Dictionary = data["crops"][crop_id]
	var now: int = int(state["round"]) % 4
	var when: int = int(crop["sow_season"])
	# Was erst nach der nächsten Ernte gesät wird, kommt aus dieser.
	if not UNTIL_HARVEST[now].has(when) and not (now == SUMMER and when == AUTUMN):
		return 0
	var fields: int = 0
	for field: Dictionary in farm["fields"]:
		if now == when:
			fields += 1 if field["crop"] == "" else 0
		else:
			var winters: bool = now != SUMMER and field["crop"] == "rye" and not field["harvested"]
			fields += 0 if winters and when == 0 else 1
	return fields * Talents.seed_need(data, farm, crop)


## {Ware: {"food": n, "seed": n}} für Roggen und Hafer. Gegessen wird zuerst Roggen; was er nicht deckt, hält Hafer zurück.
static func view(data: Dictionary, state: Dictionary, farm: Dictionary) -> Dictionary:
	var all: int = food(data, state, farm, UNTIL_HARVEST[int(state["round"]) % 4])
	var rye: int = sowing_need(data, state, farm, "rye")
	var from_rye: int = mini(all, maxi(0, int(farm["stock"]["rye"]) - rye))
	return {"rye": {"food": all, "seed": rye}, "oats": {"food": all - from_rye, "seed": sowing_need(data, state, farm, "oats")}}
