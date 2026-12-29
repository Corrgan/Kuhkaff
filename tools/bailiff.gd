extends SceneTree
## Misst, ob sich Schummeln beim Vogt lohnt: viele Höfe, je zehn Herbste, sonst passiert nichts.
## Aufruf: godot --headless --path . --script res://tools/bailiff.gd -- [--lives 2000]
## Gewinn = Groschen je Hof gegenüber einem ehrlichen Hof, Gunst ebenso.

const Args := preload("res://tools/args.gd")
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Rng := preload("res://core/rng.gd")
const Bailiff := preload("res://core/bailiff.gd")

const YEARS: int = 10


func _init() -> void:
	quit(_run())


func _run() -> int:
	var args: Dictionary = Args.parse({"lives": 2000})
	if args.is_empty():
		return 2
	var data: Dictionary = Loader.load_epoch("res://data/lehnszeit")["data"]
	Texts.setup()
	print(Texts.say("BAILIFF_TOOL_HEAD", {"n": args["lives"], "years": YEARS}))
	for reputation: int in [25, 50, 75, 100]:
		for skill: int in [0, 15, 30]:
			data["traits"] = {"probe": {"id": "probe", "kind": "talent", "effects": [{"on": "bailiff", "answers": [], "value": skill}]}}
			var parts: Array = []
			for policy: String in ["bad_year", "hide_cow", "ham", "always", "clever"]:
				var got: Array = _lives(data, policy, reputation, args["lives"])
				parts.append("%s %+6.1f Gr %+5.1f Gunst %3d%% erwischt" % [policy, got[0], got[1], got[2]])
			print("Ansehen %3d Können %2d | %s" % [reputation, skill, " | ".join(parts)])
	return 0


func _lives(data: Dictionary, policy: String, reputation: int, lives: int) -> Array:
	var saved: int = 0
	var favor: int = 0
	var tricks: int = 0
	var caught: int = 0
	for life: int in lives:
		var state: Dictionary = {"rng": Rng.seeded(life + 1), "harvest_grade": 1, "farms": []}
		var farm: Dictionary = {"traits": [{"id": "probe", "level": 1}], "reputation": reputation, "distrust": 0, "tricks": {}, "cows": [1, 2, 3], "fields": range(7), "meadows": range(3), "bailiff": "", "caught": false, "money": 1 << 30, "bill_rent": -1, "bill_paid": 0, "stats": {"tricks": 0, "caught": 0}}
		for id: String in data["answers"]:
			farm["tricks"][id] = 0
		state["farms"].append(farm)
		for year: int in YEARS:
			state["harvest_grade"] = _harvest(data, state["rng"])
			Bailiff.new_year(data, farm)
			var id: String = _choose(data, state, farm, policy)
			Bailiff.execute(data, state, {"farm": 0, "answer": id})
			var bill: Dictionary = Bailiff.bill(data, farm, id, farm["caught"])
			saved += Bailiff.rent(data, farm) - int(bill["total"])
			favor -= int(data["rules"]["lord"]["favor_paid"]) + (int(data["rules"]["bailiff"]["favor_caught"]) if farm["caught"] else 0) if id != "honest" else 0
		tricks += farm["stats"]["tricks"]
		caught += farm["stats"]["caught"]
	return [saved / 12.0 / lives, 1.0 * favor / lives, 100 * caught / maxi(1, tricks)]


static func _harvest(data: Dictionary, r: Array) -> int:
	var growth: int = 0
	for season: int in 2:
		growth += int(Rng.pick_weighted(r, data["weather"].filter(func(w: Dictionary) -> bool: return int(w["season"]) == season))["growth"])
	return 0 if growth < 0 else 1 if growth == 0 else 2


## always: jedes Jahr die Antwort mit dem besten Schnitt. clever: nur, wenn sie besser ist als Ehrlichkeit.
static func _choose(data: Dictionary, state: Dictionary, farm: Dictionary, policy: String) -> String:
	if policy != "always" and policy != "clever":
		return policy
	var best: String = "honest"
	var best_cost: int = Bailiff.rent(data, farm) * 100 if policy == "clever" else 1 << 40
	for id: String in data["answers"]:
		if id == "honest":
			continue
		var p: int = Bailiff.chance(data, state, farm, id)["percent"]
		var cost: int = int(Bailiff.bill(data, farm, id, false)["total"]) * p + int(Bailiff.bill(data, farm, id, true)["total"]) * (100 - p)
		if cost < best_cost:
			best_cost = cost
			best = id
	return best
