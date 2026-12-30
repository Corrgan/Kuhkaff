extends RefCounted
## Die Zimmerei (Regel 13): Gebäude ausbauen und flicken.
## Ein Gebäude ist {level, condition, wear}: Stufe ab 1, Zustand als Nummer in condition_list (0 = gut),
## wear = Runden bis zur nächsten Stufe abwärts. wear bleibt geheim, der Zustand ist öffentlich.

const Rng := preload("res://core/rng.gd")
const Family := preload("res://core/family.gd")
const Talents := preload("res://core/talents.gd")

const AUTUMN: int = 2


static func new_buildings(data: Dictionary, state: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in data["buildings"]:
		out[id] = {"level": 1, "condition": 0, "wear": _new_wear(data, state, 0)}
	return out


static func _new_wear(data: Dictionary, state: Dictionary, longer: int) -> int:
	var span: Array = data["rules"]["buildings"]["wear_rounds"]
	return Rng.between(state["rng"], span[0], span[1]) + longer


## Was ein Gebäude auf dieser Stufe bewirkt. Es zählt die höchste erreichte Stufe, die etwas dazu sagt; 100 = wie immer.
static func _level_percent(data: Dictionary, id: String, level: int, on: String) -> int:
	var out: int = 100
	for i: int in level - 1:
		for e: Dictionary in data["buildings"][id]["levels"][i]["effects"]:
			if e["on"] == on:
				out = e["value"]
	return out


## Prozent des Üblichen für „milk“, „ill“ und „harvest“, aus allen Gebäuden.
static func percent(data: Dictionary, farm: Dictionary, on: String) -> int:
	var out: int = 100
	for id: String in data["buildings"]:
		out = out * _level_percent(data, id, farm["buildings"][id]["level"], on) / 100
	return out


static func _condition(data: Dictionary, b: Dictionary) -> Dictionary:
	return data["condition_list"][b["condition"]]


## Milch insgesamt: Ausbau mal Zustand. Der Zustand zählt bei den Gebäuden, deren Ausbau mit Milch zu tun hat.
static func milk_percent(data: Dictionary, farm: Dictionary) -> int:
	var out: int = percent(data, farm, "milk")
	for id: String in data["buildings"]:
		if _is_for(data, id, "milk"):
			out = out * int(_condition(data, farm["buildings"][id])["milk_percent"]) / 100
	return out


static func _is_for(data: Dictionary, id: String, on: String) -> bool:
	for l: Dictionary in data["buildings"][id]["levels"]:
		for e: Dictionary in l["effects"]:
			if e["on"] == on:
				return true
	return false


## Schwund je Runde in Promille des Vorrats.
static func spoil_permille(data: Dictionary, farm: Dictionary, good: String) -> int:
	var out: int = int(data["goods"][good]["spoil_percent"]) * 10
	for id: String in data["buildings"]:
		if (data["buildings"][id]["goods"] as Array).has(good):
			var b: Dictionary = farm["buildings"][id]
			out = (out + int(_condition(data, b)["spoil_permille"])) * _level_percent(data, id, b["level"], "spoil") / 100
	return mini(1000, out)


## Die kleinste Menge, von der nach dem Verderb noch need übrig ist. Gerundet wie beim Abschluss (closing.gd, _spoil).
static func before_spoil(need: int, permille: int) -> int:
	if need <= 0 or permille >= 1000:
		return maxi(0, need)
	return (need - 1) * 1000 / (1000 - permille) + 1


# --- Bauen und Flicken ----------------------------------------------------------------------------

## Der nächste Ausbau {price, days, effects} oder {}, wenn nichts mehr geht.
static func next_level(data: Dictionary, farm: Dictionary, id: String) -> Dictionary:
	var levels: Array = data["buildings"][id]["levels"]
	var at: int = int(farm["buildings"][id]["level"]) - 1
	return levels[at] if at < levels.size() else {}


static func price(data: Dictionary, farm: Dictionary, id: String) -> int:
	return Family.price(data, farm, "carpenter", next_level(data, farm, id)["price"])


static func check_build(data: Dictionary, farm: Dictionary, id: String) -> String:
	if not data["buildings"].has(id):
		return "no_such_building"
	if farm["site"] != "":
		return "already_building"
	var next: Dictionary = next_level(data, farm, id)
	if next.is_empty():
		return "top_level"
	if int(farm["money"]) < price(data, farm, id):
		return "no_money"
	return "" if int(farm["days"]) >= int(next["days"]) else "no_days"


static func build(data: Dictionary, farm: Dictionary, id: String) -> Array:
	var next: Dictionary = next_level(data, farm, id)
	var cost: int = price(data, farm, id)
	farm["money"] -= cost
	farm["days"] -= int(next["days"])
	farm["site"] = id
	return [{"key": "BUILD_STARTED", "args": {"building": "BUILDING_" + id.to_upper(), "n": int(farm["buildings"][id]["level"]) + 1, "money": cost}}]


static func _repair_sum(data: Dictionary, farm: Dictionary, ids: Array) -> Dictionary:
	var out: Dictionary = {"price": 0, "days": 0}
	for id: String in ids:
		var c: Dictionary = _condition(data, farm["buildings"][id])
		out["price"] += int(c["price"])
		out["days"] += int(c["days"])
	return out


## Flickt alle genannten Gebäude oder keins.
static func check_repair(data: Dictionary, farm: Dictionary, ids: Array) -> String:
	for i: int in ids.size():
		if typeof(ids[i]) != TYPE_STRING or ids.find(ids[i]) != i:
			return "move_shape"
		if not data["buildings"].has(ids[i]):
			return "no_such_building"
		if int(farm["buildings"][ids[i]]["condition"]) == 0:
			return "nothing_to_repair"
		if farm["site"] == ids[i]:
			return "under_scaffold"
	if ids.is_empty():
		return "nothing_to_repair"
	var sum: Dictionary = _repair_sum(data, farm, ids)
	if int(farm["money"]) < int(sum["price"]):
		return "no_money"
	return "" if int(farm["days"]) >= int(sum["days"]) else "no_days"


static func repair(data: Dictionary, state: Dictionary, farm: Dictionary, ids: Array) -> Array:
	var sum: Dictionary = _repair_sum(data, farm, ids)
	farm["money"] -= int(sum["price"])
	farm["days"] -= int(sum["days"])
	var out: Array = []
	for id: String in ids:
		farm["buildings"][id]["condition"] = 0
		farm["buildings"][id]["wear"] = _new_wear(data, state, Talents.effect(data, farm, "wear_rounds"))
		out.append({"key": "REPAIRED", "args": {"building": "BUILDING_" + id.to_upper()}})
	return out


# --- Rundenabschluss ------------------------------------------------------------------------------

## Erst zählt der Zustand dieser Runde, dann nagt die Zeit, zuletzt wird der Bau fertig.
## Liefert die Meldungen für den Hof.
static func close(data: Dictionary, state: Dictionary, farm: Dictionary, season: int) -> Array:
	var rules: Dictionary = data["rules"]["buildings"]
	var out: Array = []
	var storm: bool = season == AUTUMN and (rules["storm_weather"] as Array).has(state["weather"])
	for id: String in data["buildings"]:
		var b: Dictionary = farm["buildings"][id]
		var name: String = "BUILDING_" + id.to_upper()
		var shame: int = _condition(data, b)["reputation"]
		if shame != 0:
			farm["reputation"] = clampi(int(farm["reputation"]) + shame, 0, 100)
			out.append({"key": "CLOSE_SHABBY", "args": {"building": name, "n": -shame}})
		if farm["site"] == id:
			_finish(data, state, farm, id, out)
			continue
		b["wear"] -= 1
		if int(b["wear"]) <= 0:
			b["wear"] = _new_wear(data, state, Talents.effect(data, farm, "wear_rounds"))
			_sink(data, b, name, "CLOSE_WORN", out)
		if storm and Rng.chance(state["rng"], rules["storm_percent"]):
			_sink(data, b, name, "CLOSE_STORM", out)
	return out


## Was neu gebaut ist, ist auch heil.
static func _finish(data: Dictionary, state: Dictionary, farm: Dictionary, id: String, out: Array) -> void:
	var done: Dictionary = next_level(data, farm, id)
	farm["site"] = ""
	farm["buildings"][id] = {"level": int(farm["buildings"][id]["level"]) + 1, "condition": 0, "wear": _new_wear(data, state, Talents.effect(data, farm, "wear_rounds"))}
	out.append({"key": "CLOSE_BUILT", "args": {"building": "BUILDING_" + id.to_upper(), "n": farm["buildings"][id]["level"]}})
	for e: Dictionary in done["effects"]:
		if e["on"] == "reputation":
			farm["reputation"] = clampi(int(farm["reputation"]) + int(e["value"]), 0, 100)


static func _sink(data: Dictionary, b: Dictionary, name: String, key: String, out: Array) -> void:
	if int(b["condition"]) >= (data["condition_list"] as Array).size() - 1:
		return
	b["condition"] += 1
	out.append({"key": key, "args": {"building": name, "condition": "CONDITION_" + str(_condition(data, b)["id"]).to_upper()}})


# --- Sicht ----------------------------------------------------------------------------------------

static func _effect(key: String, before: int, after: int, extra: Dictionary = {}) -> Dictionary:
	var args: Dictionary = {"before": before, "after": after}
	args.merge(extra)
	return {"key": key, "args": args}


## Rechnet mit einer Kopie der Gebäude, was sich ändert, wenn dieses hier anders dastünde.
static func _compare(data: Dictionary, farm: Dictionary, id: String, change: Dictionary) -> Array:
	var twin: Dictionary = {"buildings": (farm["buildings"] as Dictionary).duplicate()}
	twin["buildings"][id] = twin["buildings"][id].merged(change, true)
	var out: Array = []
	for good: String in data["buildings"][id]["goods"]:
		out.append(_effect("EFFECT_SPOIL", spoil_permille(data, farm, good) / 10, spoil_permille(data, twin, good) / 10, {"good": "GOOD_" + good.to_upper()}))
	if _is_for(data, id, "harvest"):
		out.append(_effect("EFFECT_HARVEST", percent(data, farm, "harvest"), percent(data, twin, "harvest")))
	if _is_for(data, id, "milk"):
		out.append(_effect("EFFECT_MILK", milk_percent(data, farm), milk_percent(data, twin)))
	if _is_for(data, id, "ill"):
		var ill: int = data["species"]["cow"]["ill_percent"]
		out.append(_effect("EFFECT_ILL", ill * percent(data, farm, "ill") / 100, ill * percent(data, twin, "ill") / 100))
	out.append(_effect("EFFECT_SHABBY", _condition(data, farm["buildings"][id])["reputation"], _condition(data, twin["buildings"][id])["reputation"]))
	return out.filter(func(e: Dictionary) -> bool: return e["args"]["before"] != e["args"]["after"])


## Alles für die Anzeige in der Zimmerei: je Gebäude Zustand, nächster Ausbau und Flicken, dazu „alles flicken“.
static func view(data: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Array = []
	var broken: Array = []
	for id: String in data["buildings"]:
		var b: Dictionary = farm["buildings"][id]
		var c: Dictionary = _condition(data, b)
		var entry: Dictionary = {"id": id, "level": b["level"], "condition": b["condition"], "condition_id": c["id"], "site": farm["site"] == id, "build": {}, "repair": {}}
		var next: Dictionary = next_level(data, farm, id)
		if not next.is_empty():
			var effects: Array = _compare(data, farm, id, {"level": int(b["level"]) + 1, "condition": 0})
			for e: Dictionary in next["effects"]:
				if e["on"] == "reputation":
					effects.append(_effect("EFFECT_REPUTATION", farm["reputation"], clampi(int(farm["reputation"]) + int(e["value"]), 0, 100)))
			entry["build"] = {"level": int(b["level"]) + 1, "price": price(data, farm, id), "days": next["days"], "reason": check_build(data, farm, id), "effects": effects}
		if int(b["condition"]) > 0:
			entry["repair"] = {"price": c["price"], "days": c["days"], "reason": check_repair(data, farm, [id]), "effects": _compare(data, farm, id, {"condition": 0})}
			if farm["site"] != id:
				broken.append(id)
		out.append(entry)
	var all: Dictionary = _repair_sum(data, farm, broken)
	all.merge({"buildings": broken, "reason": check_repair(data, farm, broken)})
	return {"buildings": out, "site": farm["site"], "repair_all": all}


## Was jeder übern Zaun sieht.
static func public(data: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for id: String in data["buildings"]:
		var b: Dictionary = farm["buildings"][id]
		out[id] = {"level": b["level"], "condition": b["condition"], "site": farm["site"] == id}
	return out
