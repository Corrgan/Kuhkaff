extends RefCounted
## Acker und Wiesen.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Art := preload("res://ui/art.gd")


static func build(ui: Control, page: Control, v: Dictionary) -> void:
	var me: Dictionary = v["me"]
	var data: Dictionary = ui.data
	var rules: Dictionary = data["rules"]
	page.head(Texts.say("UI_FIELDS_HEAD"))
	page.text(Texts.say("UI_FIELDS_SEASON_%d" % int(v["season"])))
	var crop: String = _crop_of_season(data, v["season"])
	var bulk: Container = page.flow()
	if crop != "":
		ui.bulk_button(bulk, "all:sow", Texts.say("UI_ALL_SOW", {"crop": "CROP_" + crop.to_upper()}),
			range(me["fields"].size()).map(func(i: int) -> Dictionary: return {"type": "sow", "field": i, "crop": crop}))
	if int(v["season"]) == 1:
		ui.bulk_button(bulk, "all:harvest", Texts.say("UI_ALL_HARVEST"), range(me["fields"].size()).map(func(i: int) -> Dictionary: return {"type": "harvest", "field": i}))
		ui.bulk_button(bulk, "all:mow", Texts.say("UI_ALL_MOW"), range(me["meadows"].size()).map(func(i: int) -> Dictionary: return {"type": "mow", "meadow": i}))
	for i: int in (me["fields"] as Array).size():
		var field: Dictionary = me["fields"][i]
		var lines: Array = [Texts.say("UI_FIELD_SOIL", {"soil": field["soil"]}) + (" · " + Texts.say("UI_FIELD_MANURED") if field["manured"] else "")]
		var f: Container = page.card(null, Texts.say("UI_FIELD_TITLE", {"n": i + 1, "state": _state(field)}), lines)
		if int(v["season"]) == 1:
			var got: String = ""
			if field["crop"] != "":
				got = str(Words.yields(data, field["crop"], field["soil"])[v["harvest_grade"]])
			ui.move_button(f, "harvest:%d" % i, Texts.say("UI_HARVEST"), Texts.say("UI_HARVEST_HINT", {"days": rules["work"]["harvest"], "n": got, "good": "CROP_" + str(field["crop"]).to_upper()}) if got != "" else "",
				{"type": "harvest", "field": i})
		else:
			var kind: String = crop if crop != "" else "oats"
			var c: Dictionary = data["crops"][kind]
			var y: Array = Words.yields(data, kind, field["soil"])
			ui.move_button(f, "sow:%d" % i, Texts.say("UI_SOW", {"crop": "CROP_" + kind.to_upper()}) if crop != "" else Texts.say("UI_SOW_NONE"),
				Texts.say("UI_SOW_HINT", {"days": rules["work"]["sow"], "seed": c["seed"], "good": "GOOD_" + str(c["good"]).to_upper(), "low": y[0], "mid": y[1], "high": y[2]}),
				{"type": "sow", "field": i, "crop": kind})
		ui.move_button(f, "manure:%d" % i, Texts.say("UI_MANURE"),
			Texts.say("UI_MANURE_HINT", {"days": rules["work"]["manure"], "n": rules["field"]["manure_per_field"], "have": me["manure"], "gain": rules["field"]["manure_gain"], "soil": field["soil"]}),
			{"type": "manure", "field": i})
	for i: int in (me["meadows"] as Array).size():
		var f: Container = page.card(null, Texts.say("UI_MEADOW_TITLE", {"n": i + 1}), [Texts.say("UI_MEADOW_DONE" if me["meadows"][i]["mowed"] else "UI_MEADOW_OPEN")])
		ui.move_button(f, "mow:%d" % i, Texts.say("UI_MOW"),
			Texts.say("UI_MOW_HINT", {"days": rules["work"]["mow"], "n": int(rules["field"]["hay_per_meadow"]) * int(data["weather_by_id"][v["weather"]].get("hay_percent", 100)) / 100}), {"type": "mow", "meadow": i})


static func _crop_of_season(data: Dictionary, season: int) -> String:
	for id: String in data["crops"]:
		if int(data["crops"][id]["sow_season"]) == season:
			return id
	return ""


static func _state(field: Dictionary) -> String:
	if field["crop"] == "":
		return Texts.say("UI_FIELD_EMPTY")
	return Texts.say("UI_FIELD_HARVESTED" if field["harvested"] else "UI_FIELD_CROP", {"crop": "CROP_" + str(field["crop"]).to_upper()})
