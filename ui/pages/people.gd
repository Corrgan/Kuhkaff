extends RefCounted
## Haupthaus: Leute und Lohn.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")


static func places(_ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var free: int = me["talents"]["points"]
	return [{"id": "people", "name": Texts.say("UI_PLACE_PEOPLE"), "line": Texts.say("UI_LINE_PEOPLE", {"n": me["people"], "hands": me["hands"]}), "quick": 1 if free > 0 else 0, "look": "hire", "options": [
		Places.option("hire", "ui_knecht", Texts.say("UI_HIRE"), {"list": "hire"}, {"hint": Texts.say("UI_HIRE_TEXT", {"n": me["laborers"], "next": me["hands_next"]})}),
		Places.option("talents", "ui_freipunkt", Texts.say("UI_TALENTS"), {"talents": true}, {"price": Texts.say("UI_POINTS_FREE", {"n": free}) if free > 0 else "", "hint": Texts.say("UI_TALENTS_HINT", {"level": me["talents"]["level"], "into": me["talents"]["xp_into"], "next": me["talents"]["xp_next"]})})]}]


static func tiles(ui: Object, v: Dictionary, _list: String) -> Dictionary:
	return {"title": Texts.say("UI_HIRE"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": _hire(ui, v)}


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
