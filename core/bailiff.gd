extends RefCounted
## Der Vogt (Regel 8): Jeden Herbst zu Martini hält er die Hand auf, und jeder Hof gibt genau eine Antwort.
## Gewürfelt wird erst nach der Antwort, mit genau der Chance, die in der Sicht steht. Mit der Antwort steht die Rechnung
## fest und geht gleich vom Geld ab, soweit es reicht; den Rest holt er beim Abschluss. Wer nichts sagt, zahlt dort ehrlich.

const Rng := preload("res://core/rng.gd")
const Chance := preload("res://core/chance.gd")
const Talents := preload("res://core/talents.gd")
const Family := preload("res://core/family.gd")

const AUTUMN: int = 2
const HONEST: String = "honest"


static func answer(data: Dictionary, id: String) -> Dictionary:
	return data["answers"].get(id, {})


## Eine Antwort ohne Nachlass ist keine Schummelei und geht immer gut.
static func is_safe(a: Dictionary) -> bool:
	return int(a["cut_percent"]) == 0


static func rent(data: Dictionary, farm: Dictionary) -> int:
	return ((farm["fields"] as Array).size() + (farm["meadows"] as Array).size()) * int(data["rules"]["lord"]["rent_per_plot"])


static func chance(data: Dictionary, state: Dictionary, farm: Dictionary, id: String) -> Dictionary:
	var a: Dictionary = answer(data, id)
	if is_safe(a):
		return {"percent": 100, "parts": []}
	var rules: Dictionary = data["rules"]["bailiff"]
	var measured: Dictionary = {"reputation": int(farm["reputation"]) - 50, "distrust": farm["distrust"], "repeat": farm["tricks"][id], "situation:harvest_%d" % int(state["harvest_grade"]): 1}
	return Chance.total(a["base"], Chance.parts(rules["influences"], measured, id) + Chance.trait_parts(data, farm, "bailiff", id) + Family.bailiff_parts(data, farm), rules["min"], rules["max"])


## Die Rechnung: {total, rent, cut, fine, cost}. total = rent + fine + cost, cut ist der Nachlass.
## Nach der Antwort zählt der Grundzins von damals (bill_rent), später gekauftes oder verlorenes Land ändert nichts.
static func bill(data: Dictionary, farm: Dictionary, id: String, caught: bool) -> Dictionary:
	var a: Dictionary = answer(data, id)
	var due: int = farm["bill_rent"] if int(farm["bill_rent"]) >= 0 else rent(data, farm)
	var cut: int = due * int(a["cut_percent"]) / 100
	var fine: int = cut * int(a["fine_percent"]) / 100 if caught else 0
	var given: int = 0 if caught else cut
	return {"total": due - given + fine + int(a["cost"]), "rent": due - given, "cut": given, "fine": fine, "cost": a["cost"]}


static func check(data: Dictionary, state: Dictionary, move: Dictionary, season: int) -> String:
	var farm: Dictionary = state["farms"][move["farm"]]
	var a: Dictionary = answer(data, move["answer"])
	if a.is_empty():
		return "no_such_answer"
	if season != AUTUMN:
		return "wrong_season"
	if farm["bailiff"] != "":
		return "already_done"
	return "no_cow_to_hide" if a["needs_cow"] and (farm["cows"] as Array).is_empty() else ""


static func execute(data: Dictionary, state: Dictionary, move: Dictionary) -> Array:
	var farm: Dictionary = state["farms"][move["farm"]]
	var id: String = move["answer"]
	var a: Dictionary = answer(data, id)
	farm["bailiff"] = id
	farm["stats"]["tricks"] += 0 if is_safe(a) else 1
	farm["bill_rent"] = rent(data, farm)
	if is_safe(a):
		return [_pay_now(data, farm, "BAILIFF_HONEST", {})]
	var percent: int = chance(data, state, farm, id)["percent"]
	# Jede Antwort nimmt eine andere Zahl aus der Reihe. Wer neu lädt, lernt aus der einen nichts über die anderen.
	for i: int in (data["answers"] as Dictionary).keys().find(id):
		Rng.next(state["rng"])
	farm["caught"] = not Rng.chance(state["rng"], percent)
	farm["tricks"][id] += 2
	if farm["caught"]:
		farm["stats"]["caught"] += 1
		farm["distrust"] = mini(100, int(farm["distrust"]) + int(a["distrust"]))
	else:
		Talents.bailiff_fooled(data, farm)
	return [_pay_now(data, farm, "BAILIFF_CAUGHT" if farm["caught"] else "BAILIFF_FOOLED", {"answer": "ANSWER_" + id.to_upper()})]


## Er nimmt gleich mit, was da ist. Die Meldung nennt die Rechnung; reicht das Geld nicht, auch den Rest.
static func _pay_now(data: Dictionary, farm: Dictionary, key: String, args: Dictionary) -> Dictionary:
	var total: int = bill(data, farm, farm["bailiff"], farm["caught"])["total"]
	farm["bill_paid"] = mini(int(farm["money"]), total)
	farm["money"] -= int(farm["bill_paid"])
	args["money"] = total
	if int(farm["bill_paid"]) == total:
		return {"key": key, "args": args}
	args["paid"] = farm["bill_paid"]
	args["open"] = total - int(farm["bill_paid"])
	return {"key": key + "_PART", "args": args}


## Neues Jahr: Der Vogt vergisst langsam, und eine alte Masche wird wieder neu.
static func new_year(data: Dictionary, farm: Dictionary) -> void:
	farm["bailiff"] = ""
	farm["caught"] = false
	farm["bill_rent"] = -1
	farm["bill_paid"] = 0
	farm["distrust"] = maxi(0, int(farm["distrust"]) - int(data["rules"]["bailiff"]["distrust_fades"]))
	for id: String in farm["tricks"]:
		farm["tricks"][id] = maxi(0, int(farm["tricks"][id]) - 1)


## Nur für den eigenen Hof: Chancen mit Aufschlüsselung und was die Antwort kostet, wenn es klappt oder nicht.
## Nach der Antwort die Rechnung, dazu paid = schon gezahlt und open = noch beim Abschluss fällig.
static func view(data: Dictionary, state: Dictionary, farm_id: int, season: int) -> Dictionary:
	var farm: Dictionary = state["farms"][farm_id]
	if season != AUTUMN:
		return {}
	var out: Dictionary = {"answer": farm["bailiff"], "caught": farm["caught"], "choices": []}
	if farm["bailiff"] != "":
		var sum: Dictionary = bill(data, farm, farm["bailiff"], farm["caught"])
		sum["paid"] = farm["bill_paid"]
		sum["open"] = int(sum["total"]) - int(farm["bill_paid"])
		out["bill"] = sum
		return out
	for id: String in data["answers"]:
		var c: Dictionary = chance(data, state, farm, id)
		out["choices"].append({"id": id, "safe": is_safe(answer(data, id)), "percent": c["percent"], "parts": c["parts"],
			"good": bill(data, farm, id, false)["total"], "bad": bill(data, farm, id, true)["total"]})
	return out
