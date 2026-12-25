extends RefCounted
## Eigener Stall und Verkauf eigener Tiere.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")


static func picture(cow: Dictionary) -> Texture2D:
	return Art.frame("kuh_" + str(cow["color"]).trim_prefix("COLOR_").to_lower())


static func lines(cow: Dictionary) -> Array:
	if not cow["revealed"]:
		var out: Array = [[Texts.say("UI_COW_NEW"), Look.RED]]
		var info: Dictionary = cow["info"]
		out.append(Texts.say("UI_COW_KNOWN", {"list": Words.spans(info["spans"])}))
		if not (info["told"] + info["found"]).is_empty():
			out.append(Texts.say("UI_COW_QUIRKS", {"list": Words.quirks(Words.both(info["told"], info["found"]))}))
		return out
	var known: Array = [Words.values(cow), Texts.say("UI_COW_WORTH", {"money": cow["value"], "day": Texts.money(cow["day_price"])})]
	if not (cow["quirks"] as Array).is_empty():
		known.append([Texts.say("UI_COW_QUIRKS", {"list": Words.quirks(cow["quirks"])}), Look.RED])
	if not (cow["sale"] as Dictionary).is_empty():
		known.append([Texts.say("UI_COW_LISTED", {"money": cow["sale"]["price"], "floor": Texts.money(cow["sale"]["floor"])}), Look.GREEN])
	return known


static func build(ui: Control, page: Control, v: Dictionary) -> void:
	var me: Dictionary = v["me"]
	var data: Dictionary = ui.data
	page.head(Texts.say("UI_COWS_HEAD", {"n": me["cows"].size()}))
	var hay: int = 0
	for cow: Dictionary in me["cows"]:
		hay += int(data["rules"]["cow"]["hay_adult" if cow["adult"] else "hay_calf"])
	page.text(Texts.say("UI_COWS_HAY", {"n": hay, "have": me["stock"]["hay"]}))
	ui.bulk_button(page.flow(), "all:care", Texts.say("UI_ALL_CARE"), me["cows"].map(func(c: Dictionary) -> Dictionary: return {"type": "care", "cow": c["id"]}))
	for cow: Dictionary in me["cows"]:
		var f: Container = page.card(picture(cow), Words.cow_title(cow), lines(cow) + ([] if cow["adult"] else [Texts.say("UI_CALF")]))
		if cow["adult"]:
			ui.move_button(f, "care:%d" % int(cow["id"]), Texts.say("UI_CARE_DONE" if cow["cared"] else "UI_CARE"), Texts.say("UI_CARE_HINT", {"days": cow["care_days"]}), {"type": "care", "cow": cow["id"]})
		page.button(f, "sell:%d" % int(cow["id"]), Texts.say("UI_SELL_COW"), Texts.say("UI_SELL_COW_HINT"), "" if cow["revealed"] else Texts.reason("cow_too_new"),
			ui.sell_cow.bind(cow["id"]))
