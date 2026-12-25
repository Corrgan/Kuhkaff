extends RefCounted
## Haupthaus: Leute, Lohn und alles mit dem Lehnsherrn.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")


static func places(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var open: bool = me["corvee"] == "open"
	var waits: bool = ui.bailiff_waits()
	var days: int = ui.data["rules"]["lord"]["corvee_days"][v["season"]]
	var work: Dictionary = {"type": "corvee", "mode": "work"}
	var options: Array = [Places.option("corvee", "ui_fron", Texts.say("UI_CORVEE_GO"), {"moves": [work]}, {"days": days, "reason": ui.reason_for(work), "hint": Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})}),
		Places.option("hire", "ui_knecht", Texts.say("UI_HIRE"), {"list": "hire"}, {"hint": Texts.say("UI_HIRE_TEXT", {"n": me["laborers"], "next": me["hands_next"]})}),
		Places.option("lord", "ui_lehnsherr", Texts.say("UI_LORD"), {"list": "lord"}, {"hint": Texts.say("UI_LORD_HEAD", {"favor": me["favor"]})})]
	if waits:
		options.append(Places.option("bailiff", "ui_vogt", Texts.say("UI_BAILIFF_GO"), {"bailiff": true}, {"hint": Texts.say("UI_LORD_WAITS")}))
	var pennants: Dictionary = {}
	var quick: int = -1
	var line: String = Texts.say("UI_LINE_PEOPLE", {"n": me["people"], "hands": me["hands"]})
	if waits:
		pennants["bailiff"] = -1
		quick = options.size() - 1
		line = Texts.say("UI_LINE_BAILIFF")
	if open:
		pennants["corvee"] = -1
		line = Texts.say("UI_LINE_CORVEE", {"days": days})
		if options[0]["reason"] == "":
			quick = 0
	return [{"id": "people", "name": Texts.say("UI_PLACE_PEOPLE"), "line": line, "options": options, "quick": quick, "look": "hire", "pennants": pennants}]


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	return {"title": Texts.say("UI_HIRE" if list == "hire" else "UI_LORD"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": _hire(ui, v) if list == "hire" else _lord(ui, v)}


static func _deed(ui: Object, id: String, name: String, symbol: String, rows: Array, details: Array, label: String, move: Dictionary, days: int = 0) -> Dictionary:
	return Places.tile(id, name, "plain", {"symbol": symbol, "rows": rows, "details": details, "reason": ui.reason_for(move), "act": Places.option(id, "", label, {"moves": [move]}, {"days": days})})


static func _hire(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var rules: Dictionary = ui.data["rules"]
	var state: String = Texts.say("UI_HIRE_TEXT", {"n": me["laborers"], "next": me["hands_next"]})
	var eat: int = (int(me["people"]) + int(me["hands"])) * int(rules["food"]["per_person"])
	return [
		_deed(ui, "hire_laborer", Texts.say("UI_LABORER"), "ui_leute", [["ui_k_muenze", Texts.money(v["day_price"], "SHORT")], ["ui_k_tag", "+%d" % int(rules["work"]["laborer_days"])]],
			[Texts.say("UI_LABORER_HINT", {"money": v["day_price"], "days": rules["work"]["laborer_days"]}), state], Texts.say("UI_FETCH"), {"type": "hire_laborer"}),
		_deed(ui, "hire_hand", Texts.say("UI_HAND"), "ui_knecht", [["ui_k_muenze", Texts.money(me["hand_wage"], "SHORT")], ["", Texts.say("UI_PER_ROUND")]],
			[Texts.say("UI_HAND_HINT", {"money": me["hand_wage"], "days": rules["work"]["hand_days"], "n": rules["food"]["per_person"]}), state], Texts.say("UI_ENGAGE"), {"type": "hire_hand"}),
		Places.tile("home", Texts.say("UI_HOME"), "plain", {"symbol": "ui_hof", "rows": [["", Texts.say("UI_HOME_PEOPLE", {"n": me["people"]})], ["", Texts.say("UI_HOME_HANDS", {"n": me["hands"]})]],
			"details": [Texts.say("UI_PEOPLE_EAT", {"n": eat})] + ([Texts.say("UI_PEOPLE_WAGE", {"money": int(me["hands"]) * int(me["hand_wage"])})] if int(me["hands"]) > 0 else [])})]


static func _lord(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var lord: Dictionary = ui.data["rules"]["lord"]
	var days: int = lord["corvee_days"][v["season"]]
	var corvee: String = Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})
	var none: Array = [["", Texts.say("UI_NOTHING_DUE")]]
	var out: Array = [
		_deed(ui, "corvee_work", Texts.say("UI_CORVEE_HEAD"), "ui_fron", [["ui_k_tag", str(days)]] if days > 0 else none,
			[corvee] + ([Texts.say("UI_CORVEE_GO_HINT", {"days": days, "favor": lord["favor_corvee"]})] if days > 0 else []), Texts.say("UI_CORVEE_GO"), {"type": "corvee", "mode": "work"}, days),
		_deed(ui, "corvee_pay", Texts.say("UI_CORVEE_BUY"), "ui_zins", [["ui_k_muenze", Texts.money(me["corvee_fee"], "SHORT")]] if days > 0 else none,
			[corvee] + ([Texts.say("UI_CORVEE_BUY_HINT", {"money": me["corvee_fee"]})] if days > 0 else []), Texts.say("UI_CORVEE_BUY"), {"type": "corvee", "mode": "pay"})]
	for kind: String in ["field", "meadow"]:
		out.append(_deed(ui, "land_" + kind, Texts.say("LAND_" + kind.to_upper()), "ui_acker" if kind == "field" else "ui_land", [["ui_k_muenze", Texts.money(lord["land_price"], "SHORT")], ["", Texts.say("UI_FAVOR_COST", {"n": lord["favor_land"]})]],
			[Texts.say("UI_LAND_HINT", {"money": lord["land_price"], "favor": lord["favor_land"]}), Texts.say("UI_LORD_LAND" if me["land_bid"] == "" else "UI_LORD_ASKED")], Texts.say("UI_LAND_ASK"), {"type": "ask_land", "kind": kind}))
	out.append(Places.tile("rent", Texts.say("UI_RENT"), "plain", {"symbol": "ui_vogt", "rows": [["ui_k_muenze", Texts.money(me["rent"], "SHORT")], ["", Texts.say("UI_IN_AUTUMN")]],
		"details": [Texts.say("UI_LORD_HEAD", {"favor": me["favor"]}) + ". " + (Texts.say("UI_LORD_RENT", {"money": me["rent"]}) if (v["bailiff"] as Dictionary).is_empty() else Texts.say("UI_LORD_WAITS") if ui.bailiff_waits() else Texts.say("UI_LORD_DONE", {"money": v["bailiff"]["bill"]["total"]}))]}))
	return out
