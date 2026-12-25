extends RefCounted
## Viehmarkt und die anderen Höfe: was man übern Zaun sieht.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")


static func places(_ui: Object, v: Dictionary) -> Array:
	var out: Array = [{"id": "market", "name": Texts.say("UI_PLACE_MARKET"), "line": Texts.say("UI_LINE_MARKET", {"n": v["offers"].size()}), "quick": 0, "options": [
		Places.option("buy", "ui_stall", Texts.say("UI_BUY_COW"), {"trade": 0}, {"hint": Texts.say("UI_TRADE_HEAD", {"percent": int(v["market"]["cattle"]["level"]) / 100})}),
		Places.option("sell", "ui_zins", Texts.say("UI_SELL_COW"), {"trade": 1}, {"hint": Texts.say("UI_SELL_COW_HINT")})]}]
	var slot: int = 0
	for i: int in (v["farms"] as Array).size():
		if i == int(v["farm"]):
			continue
		var farm: Dictionary = v["farms"][i]
		var p: Dictionary = {"id": "farm:%d" % slot, "name": farm["name"], "line": Texts.say("UI_NEAR_GONE")}
		if farm["alive"]:
			p.merge({"line": Texts.say("UI_ATTITUDE_%d" % (int(farm["attitude"]) + 1)), "look": "herd:%d" % i, "options": [Places.option("look", "ui_nachbarn", Texts.say("UI_HERD"), {"list": "herd:%d" % i}, {"hint": Texts.say("UI_HERD_HINT")})]}, true)
		out.append(p)
		slot += 1
	return out


static func tiles(_ui: Object, v: Dictionary, list: String) -> Dictionary:
	var farm: Dictionary = v["farms"][int(list.get_slice(":", 1))]
	var about: Array = [Texts.say("UI_NEAR_LINE", {"plots": int(farm["fields"]) + int(farm["meadows"]), "cows": farm["cows"], "hands": farm["hands"], "reputation": farm["reputation"]}) + ".", Texts.say("UI_ATTITUDE_%d" % (int(farm["attitude"]) + 1))]
	if int(farm["grudge"]) < 0:
		about.append(Texts.say("UI_GRUDGE"))
	about.append(Texts.say("UI_NEAR_TEXT") if not (farm["herd"] as Array).is_empty() else Texts.say("UI_HERD_NONE"))
	var all: Array = [Places.tile("farm", Texts.say("UI_FARM"), "farm", {"farm": farm, "details": about})]
	for i: int in (farm["herd"] as Array).size():
		var cow: Dictionary = farm["herd"][i]
		all.append(Places.tile("cow%d" % i, cow["name"], "plain", {"art": Art.cow(cow), "rows": [["", Texts.say("UI_KILO", {"n": cow["weight"]})]],
			"details": [Words.cow_title(cow), Texts.say("UI_WEIGHT", {"n": cow["weight"]})] + ([] if cow["adult"] else [Texts.say("UI_CALF")])}))
	return {"title": farm["name"], "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": all}
