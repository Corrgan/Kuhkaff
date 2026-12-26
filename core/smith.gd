extends RefCounted
## Der Schmied (Regel 13): Ausrüstung. Ein Stück kauft man einmal, es gilt für den ganzen Hof und hält die ganze Epoche.

const Family := preload("res://core/family.gd")

## Arbeiten, bei denen Ausrüstung hilft. Ohne sie gelten die Tage aus rules.work.
const WORKS: Array[String] = ["sow", "harvest", "mow", "manure"]


static func no_work_left() -> Dictionary:
	var out: Dictionary = {}
	for name: String in WORKS:
		out[name] = 0
	return out


static func price(data: Dictionary, farm: Dictionary, id: String) -> int:
	return Family.price(data, farm, "smith", data["tools"][id]["price"])


## {days, batch}: Ein Arbeitsgang kostet days und reicht für batch Felder oder Wiesen.
static func work(data: Dictionary, tools: Array, name: String) -> Dictionary:
	var out: Dictionary = {"days": data["rules"]["work"][name], "batch": 1}
	for id: String in tools:
		var t: Dictionary = data["tools"][id]
		if t["work"] == name:
			out["days"] = mini(out["days"], t["days"])
			out["batch"] = maxi(out["batch"], t["batch"])
	return out


## Tage für das nächste Feld oder die nächste Wiese. 0, wenn der letzte Arbeitsgang dafür noch reicht.
static func days(data: Dictionary, farm: Dictionary, name: String) -> int:
	return 0 if int(farm["work_left"][name]) > 0 or (name == "harvest" and farm["free_harvest"]) else int(work(data, farm["tools"], name)["days"])


static func spend(data: Dictionary, farm: Dictionary, name: String) -> void:
	if name == "harvest" and farm["free_harvest"]:
		return
	if int(farm["work_left"][name]) > 0:
		farm["work_left"][name] -= 1
		return
	var w: Dictionary = work(data, farm["tools"], name)
	farm["days"] -= int(w["days"])
	farm["work_left"][name] = int(w["batch"]) - 1


static func check(data: Dictionary, farm: Dictionary, id: String) -> String:
	if not data["tools"].has(id):
		return "no_such_tool"
	if (farm["tools"] as Array).has(id):
		return "already_owned"
	return "" if int(farm["money"]) >= price(data, farm, id) else "no_money"


static func execute(data: Dictionary, farm: Dictionary, id: String) -> Array:
	var cost: int = price(data, farm, id)
	farm["money"] -= cost
	farm["tools"].append(id)
	return [{"key": "TOOL_BOUGHT", "args": {"tool": "TOOL_" + id.to_upper(), "money": cost}}]


## Alles für die Anzeige beim Schmied. Bei gekauften Stücken steht in before, wie es ohne sie wäre.
static func view(data: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Array = []
	for id: String in data["tools"]:
		var t: Dictionary = data["tools"][id]
		var others: Array = (farm["tools"] as Array).filter(func(own: String) -> bool: return own != id)
		var before: Dictionary = work(data, others, t["work"])
		var after: Dictionary = work(data, others + [id], t["work"])
		var effects: Array = []
		for part: String in ["days", "batch"]:
			if before[part] != after[part]:
				effects.append({"key": "EFFECT_%s_%s" % [part.to_upper(), str(t["work"]).to_upper()], "args": {"before": before[part], "after": after[part]}})
		out.append({"id": id, "price": price(data, farm, id), "owned": (farm["tools"] as Array).has(id), "reason": check(data, farm, id), "effects": effects})
	return {"tools": out}


## Für die eigene Sicht: je Arbeit die Tage je Arbeitsgang, wie weit er reicht und was das nächste Stück kostet.
static func work_view(data: Dictionary, farm: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for name: String in WORKS:
		out[name] = work(data, farm["tools"], name)
		out[name]["next"] = days(data, farm, name)
	return out
