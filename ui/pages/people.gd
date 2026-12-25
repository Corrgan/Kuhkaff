extends RefCounted
## Leute, Lohn und Lehnsherr.

const Texts := preload("res://io/texts.gd")


static func build(ui: Control, page: Control, v: Dictionary) -> void:
	var me: Dictionary = v["me"]
	var rules: Dictionary = ui.data["rules"]
	page.head(Texts.say("UI_PEOPLE_HEAD"))
	var eat: int = (int(me["people"]) + int(me["hands"])) * int(rules["food"]["per_person"])
	page.card(null, Texts.say("UI_PEOPLE", {"n": me["people"], "hands": me["hands"]}), [Texts.say("UI_PEOPLE_EAT", {"n": eat}),
		Texts.say("UI_PEOPLE_WAGE", {"money": int(me["hands"]) * int(me["hand_wage"])}) if int(me["hands"]) > 0 else ""])
	var lord: Dictionary = rules["lord"]
	var season: int = v["season"]
	var days: int = lord["corvee_days"][season]
	var f: Container = page.card(null, Texts.say("UI_CORVEE_HEAD"), [Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})])
	ui.move_button(f, "corvee:work", Texts.say("UI_CORVEE_GO"), Texts.say("UI_CORVEE_GO_HINT", {"days": days, "favor": lord["favor_corvee"]}), {"type": "corvee", "mode": "work"})
	ui.move_button(f, "corvee:pay", Texts.say("UI_CORVEE_BUY"), Texts.say("UI_CORVEE_BUY_HINT", {"money": me["corvee_fee"]}), {"type": "corvee", "mode": "pay"})
	f = page.card(null, Texts.say("UI_HIRE_HEAD"), [Texts.say("UI_HIRE_TEXT", {"n": me["laborers"], "next": me["hands_next"]})])
	ui.move_button(f, "hire_laborer", Texts.say("UI_LABORER"), Texts.say("UI_LABORER_HINT", {"money": v["day_price"], "days": rules["work"]["laborer_days"]}), {"type": "hire_laborer"})
	ui.move_button(f, "hire_hand", Texts.say("UI_HAND"), Texts.say("UI_HAND_HINT", {"money": me["hand_wage"], "days": rules["work"]["hand_days"], "n": rules["food"]["per_person"]}), {"type": "hire_hand"})
	f = page.card(null, Texts.say("UI_LORD_HEAD", {"favor": me["favor"]}), [Texts.say("UI_LORD_RENT", {"money": me["rent"]}) if v["bailiff"].is_empty() else Texts.say("UI_LORD_WAITS") if ui.bailiff_waits() else Texts.say("UI_LORD_DONE", {"money": v["bailiff"]["bill"]["total"]}), Texts.say("UI_LORD_LAND" if me["land_bid"] == "" else "UI_LORD_ASKED")])
	if ui.bailiff_waits():
		page.button(f, "bailiff", Texts.say("UI_BAILIFF_GO"), Texts.say("UI_BAILIFF_GO_HINT"), "", ui.visit_bailiff)
	for kind: String in ["field", "meadow"]:
		ui.move_button(f, "land:" + kind, Texts.say("UI_LAND_ASK", {"kind": "LAND_" + kind.to_upper()}), Texts.say("UI_LAND_HINT", {"money": lord["land_price"], "favor": lord["favor_land"]}), {"type": "ask_land", "kind": kind})
