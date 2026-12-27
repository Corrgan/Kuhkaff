extends RefCounted
## Zimmerei: ausbauen (eine Seite) und flicken (die andere). LB und RB wechseln.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")

const BUILD_TILE := Vector2(174, 124)
const REPAIR_TILE := Vector2(60, 88)


static func places(ui: Object, v: Dictionary) -> Array:
	var c: Dictionary = v["carpenter"]
	var broken: Array = c["repair_all"]["buildings"]
	var options: Array = []
	if not broken.is_empty():
		options.append(_repair_all(ui, c))
	options.append(Places.option("build", "ui_hof", Texts.say("UI_BUILD"), {"list": "build"}, {"hint": Texts.say("UI_BUILD_HINT")}))
	options.append(Places.option("repair", "ui_hof", Texts.say("UI_REPAIR"), {"list": "repair"}, {"hint": Texts.say("UI_REPAIR_HINT")}))
	var line: String = Texts.say("UI_LINE_WHOLE")
	if c["site"] != "":
		line = Texts.say("UI_LINE_SITE", {"building": "BUILDING_" + str(c["site"]).to_upper()})
	elif not broken.is_empty():
		line = Texts.say("UI_LINE_BROKEN", {"n": broken.size()})
	return [{"id": "workshop", "name": Texts.say("UI_PLACE_CARPENTER"), "voice": ["holz"], "line": line, "quick": 0, "options": options, "look": ""}]


static func _repair_all(ui: Object, c: Dictionary) -> Dictionary:
	var all: Dictionary = c["repair_all"]
	return Places.option("repair_all", "ui_hof", Texts.say("UI_REPAIR_ALL"), {"moves": [{"type": "repair", "buildings": all["buildings"]}]},
		{"days": all["days"], "money": all["price"], "reason": ui.reason_for({"type": "repair", "buildings": all["buildings"]}), "hint": Texts.say("UI_REPAIR_SUM", {"money": all["price"], "days": all["days"]})})


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	var c: Dictionary = v["carpenter"]
	var building: bool = list == "build"
	var out: Dictionary = {"title": Texts.say("UI_PLACE_CARPENTER"), "shed": [], "noun": Texts.say("UI_BUILDING"), "all": {}, "start": 0, "tiles": [],
		"size": BUILD_TILE if building else REPAIR_TILE, "wide": 222.0 if building else 280.0, "banner": "ui_titel_zimmerei",
		"pages": [Texts.say("UI_BUILD"), Texts.say("UI_REPAIR")], "lists": ["build", "repair"], "page": 0 if building else 1}
	if not building and not (c["repair_all"]["buildings"] as Array).is_empty():
		out["all"] = _repair_all(ui, c).merged({"label": Texts.say("UI_REPAIR_ALL_SHORT", {"money_text": Texts.money(c["repair_all"]["price"], "SHORT")})}, true)
	var picked: bool = false
	for b: Dictionary in c["buildings"]:
		var name: String = Texts.say("BUILDING_" + str(b["id"]).to_upper())
		var t: Dictionary = _build(ui, b, name) if building else _repair(ui, b, name)
		if not picked and not t["act"].is_empty() and t["reason"] == "":
			picked = true
			out["start"] = out["tiles"].size()
		out["tiles"].append(t)
	return out


static func _effect_lines(effects: Array) -> Array:
	return effects.map(func(e: Dictionary) -> String: return Texts.say(e["key"], e["args"]))


static func _build(ui: Object, b: Dictionary, name: String) -> Dictionary:
	var next: Dictionary = b["build"]
	var icons: Array = []
	for e: Dictionary in ui.data["buildings"][b["id"]]["levels"][int(b["level"]) - 1]["effects"] if not next.is_empty() else []:
		match e["on"]:
			"milk":
				icons.append(["ui_milch", "+%d %%" % (int(e["value"]) - 100)])
			"ill":
				icons.append(["ui_gesund", "+"])
			"harvest":
				icons.append(["ui_roggen", "+%d %%" % (int(e["value"]) - 100)])
			"spoil":
				icons.append(["ui_heu" if ui.data["buildings"][b["id"]]["goods"].has("hay") else "ui_roggen", ""])
			"reputation":
				icons.append(["ui_ansehen", "+%d" % int(e["value"])])
	var t: Dictionary = Places.tile(str(b["id"]), name, "build", {"building": b["id"], "level": b["level"], "site": b["site"], "icons": icons, "next": next,
		"details": [Texts.say("UI_LEVEL_NOW", {"n": b["level"]})] + ([Texts.say("UI_BUILT_OUT")] if next.is_empty() else _effect_lines(next["effects"])) + ([Texts.say("UI_SCAFFOLD")] if b["site"] else [])})
	if not next.is_empty():
		var move: Dictionary = {"type": "build", "building": b["id"]}
		t["reason"] = ui.reason_for(move)
		t["act"] = Places.option("build", "", Texts.say("UI_BUILD"), {"moves": [move]}, {"days": next["days"], "cost": next["price"]})
	return t


static func _repair(ui: Object, b: Dictionary, name: String) -> Dictionary:
	var repair: Dictionary = b["repair"]
	var t: Dictionary = Places.tile(str(b["id"]), name, "repair", {"building": b["id"], "condition": b["condition"], "state": Texts.say("CONDITION_" + str(b["condition_id"]).to_upper()), "cost": repair,
		"details": _effect_lines(repair["effects"]) if not repair.is_empty() else [Texts.say("UI_LINE_WHOLE")]})
	if not repair.is_empty():
		var move: Dictionary = {"type": "repair", "buildings": [b["id"]]}
		t["reason"] = ui.reason_for(move)
		t["act"] = Places.option("repair", "", Texts.say("UI_PATCH"), {"moves": [move]}, {"days": repair["days"], "cost": repair["price"]})
	return t
