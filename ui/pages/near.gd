extends RefCounted
## Die anderen Höfe: was man übern Zaun sieht.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")
const CowPage := preload("res://ui/pages/cows.gd")


static func build(ui: Control, page: Control, v: Dictionary) -> void:
	page.head(Texts.say("UI_NEAR_HEAD"))
	page.text(Texts.say("UI_NEAR_TEXT", {"n": ui.data["rules"]["neighbours"]["deals_per_turn"], "used": v["me"]["deals"]}) if ui.HAGGLING else Texts.say("UI_NEAR_LATER"))
	for i: int in (v["farms"] as Array).size():
		var farm: Dictionary = v["farms"][i]
		if i == int(v["farm"]):
			continue
		if not farm["alive"]:
			page.card(null, farm["name"], [Texts.say("UI_NEAR_GONE")])
			continue
		var f: Container = page.card(Art.swatch(farm["shirt"], farm["shirt_check"]), farm["name"], [
			Texts.say("UI_NEAR_LINE", {"plots": int(farm["fields"]) + int(farm["meadows"]), "cows": farm["cows"], "hands": farm["hands"], "reputation": farm["reputation"]}),
			Texts.say("UI_ATTITUDE_%d" % (int(farm["attitude"]) + 1)), [Texts.say("UI_GRUDGE"), Look.RED] if int(farm["grudge"]) < 0 else ""])
		page.button(f, "herd:%d" % i, Texts.say("UI_HERD"), Texts.say("UI_HERD_HINT"), "" if not (farm["herd"] as Array).is_empty() else Texts.say("UI_HERD_NONE"), ui.open.bind(["herd", i]))
		if ui.HAGGLING:
			page.button(f, "pick:%d" % i, Texts.say("UI_PICK"), Texts.say("UI_PICK_HINT"), "" if not (v["me"]["cows"] as Array).is_empty() else Texts.say("UI_PICK_NONE"), ui.open.bind(["pick", i]))


static func herd(ui: Control, page: Control, v: Dictionary, other: int) -> void:
	var farm: Dictionary = v["farms"][other]
	page.head(Texts.say("UI_HERD_HEAD", {"farm": farm["name"]}))
	page.text(Texts.say("UI_HERD_TEXT" if ui.HAGGLING else "UI_HERD_HINT"))
	for cow: Dictionary in farm["herd"]:
		var f: Container = page.card(CowPage.picture(cow), Words.cow_title(cow), [Texts.say("UI_WEIGHT", {"n": cow["weight"]}), "" if cow["adult"] else Texts.say("UI_CALF")])
		if ui.HAGGLING:
			page.button(f, "ask:%d" % int(cow["id"]), Texts.say("UI_ASK"), Texts.say("UI_ASK_HINT"), ui.reason_for({"type": "ask_cow", "cow": cow["id"], "to": other, "price": 0, "quick": false}), ui.open.bind(["ask", cow["id"], other]))
