extends RefCounted
## Gutshof: Zins, Frondienst, Land und Gunst. Zu Martini wartet hier der Vogt.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")

const TILE := Vector2(60, 84)


static func places(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var open: bool = me["corvee"] == "open"
	var waits: bool = ui.bailiff_waits()
	var days: int = ui.data["rules"]["lord"]["corvee_days"][v["season"]]
	var work: Dictionary = {"type": "corvee", "mode": "work"}
	var options: Array = [Places.option("corvee", "ui_fron", Texts.say("UI_CORVEE_GO"), {"moves": [work]}, {"days": days, "reason": ui.reason_for(work), "hint": Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})}),
		Places.option("lord", "ui_lehnsherr", Texts.say("UI_LORD"), {"list": "lord"}, {"hint": Texts.say("UI_LORD_HEAD", {"favor": me["favor"]})})]
	if waits:
		options.append(Places.option("bailiff", "ui_vogt", Texts.say("UI_BAILIFF_GO"), {"bailiff": true}, {"hint": Texts.say("UI_LORD_WAITS")}))
	var pennants: Dictionary = {}
	var quick: int = 1
	var line: String = Texts.say("UI_LORD_HEAD", {"favor": me["favor"]})
	if waits:
		pennants["bailiff"] = -1
		quick = options.size() - 1
		line = Texts.say("UI_LINE_BAILIFF")
	if open:
		pennants["corvee"] = -1
		line = Texts.say("UI_LINE_CORVEE", {"days": days})
		if options[0]["reason"] == "":
			quick = 0
	return [{"id": "lord", "name": Texts.say("UI_PLACE_LORD"), "line": line, "options": options, "quick": quick, "look": "", "pennants": pennants}]


static func tiles(ui: Object, v: Dictionary, _list: String) -> Dictionary:
	var me: Dictionary = v["me"]
	var lord: Dictionary = ui.data["rules"]["lord"]
	var days: int = lord["corvee_days"][v["season"]]
	var corvee: String = Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})

	var work: Dictionary = {"type": "corvee", "mode": "work"}
	var pay: Dictionary = {"type": "corvee", "mode": "pay"}
	var waits: bool = ui.bailiff_waits()
	var rent: Dictionary = Places.tile("rent", Texts.say("UI_TILE_RENT"), "lord", {"picture": "ui_bild_zins", "badge": waits,
		"rows": [["ui_k_muenze", Texts.money(me["rent"], "SHORT")], ["", Texts.say("UI_IN_AUTUMN")]],
		"details": [Texts.say("UI_LORD_RENT", {"money": me["rent"]}) if (v["bailiff"] as Dictionary).is_empty() else Texts.say("UI_LORD_WAITS") if waits else Texts.say("UI_LORD_DONE", {"money": v["bailiff"]["bill"]["total"]})]})
	if waits:
		rent["act"] = Places.option("bailiff", "", Texts.say("UI_BAILIFF_GO"), {"bailiff": true})

	var fron: Dictionary = Places.tile("corvee", Texts.say("UI_TILE_CORVEE"), "lord", {"picture": "ui_bild_fron", "badge": me["corvee"] == "open",
		"rows": [["ui_k_tag", Texts.say("UI_TILE_DAY" if days == 1 else "UI_TILE_DAYS", {"n": days})], ["ui_k_muenze", Texts.money(me["corvee_fee"], "SHORT")]] if days > 0 else [["", Texts.say("UI_NOTHING_DUE")]],
		"details": [corvee] + ([Texts.say("UI_CORVEE_GO_HINT", {"days": days, "favor": lord["favor_corvee"]}), Texts.say("UI_CORVEE_BUY_HINT", {"money": me["corvee_fee"]})] if days > 0 else [])})
	fron["reason"] = ui.reason_for(work)
	if days > 0:
		fron["act"] = Places.option("work", "", Texts.say("UI_CORVEE_GO"), {"moves": [work]}, {"days": days})
		fron["second"] = Places.option("pay", "", Texts.say("UI_CORVEE_BUY"), {"moves": [pay]}, {"reason": ui.reason_for(pay)})

	var field: Dictionary = {"type": "ask_land", "kind": "field"}
	var meadow: Dictionary = {"type": "ask_land", "kind": "meadow"}
	var land: Dictionary = Places.tile("land", Texts.say("UI_LAND"), "lord", {"picture": "ui_bild_land",
		"rows": [["ui_k_muenze", Texts.money(lord["land_price"], "SHORT")], ["ui_siegel", str(lord["favor_land"])], ["", Texts.say("UI_IN_WINTER")]],
		"details": [Texts.say("UI_LAND_HINT", {"money": lord["land_price"], "favor": lord["favor_land"]}), Texts.say("UI_LORD_LAND" if me["land_bid"] == "" else "UI_LORD_ASKED")],
		"reason": ui.reason_for(field)})
	land["act"] = Places.option("field", "", Texts.say("UI_ASK_FIELD"), {"moves": [field]}, {"cost": lord["land_price"]})
	land["second"] = Places.option("meadow", "", Texts.say("UI_ASK_MEADOW"), {"moves": [meadow]}, {"reason": ui.reason_for(meadow)})

	var favor: Dictionary = Places.tile("favor", Texts.say("UI_FAVOR"), "lord", {"picture": "ui_bild_gunst", "rows": [["", Texts.say("UI_OF_100", {"n": me["favor"]})]], "bar": int(me["favor"]) / 100.0,
		"details": [Texts.say("UI_FAVOR_HINT")]})

	return {"title": Texts.say("UI_LORD"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 1 if me["corvee"] == "open" else 0, "tiles": [rent, fron, land, favor],
		"size": TILE, "wide": 268.0, "banner": "ui_titel_amtsstube"}
