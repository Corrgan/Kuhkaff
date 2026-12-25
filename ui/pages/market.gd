extends RefCounted
## Viehmarkt: ansehen und zum geforderten Preis kaufen.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Look := preload("res://ui/look.gd")
const Cows := preload("res://core/cows.gd")
const CowPage := preload("res://ui/pages/cows.gd")


static func build(ui: Control, page: Control, v: Dictionary) -> void:
	var me: Dictionary = v["me"]
	page.head(Texts.say("UI_MARKET_HEAD"))
	var rules: Dictionary = ui.data["rules"]
	var f: Container = page.flow()
	if not me["market_day"]:
		ui.move_button(f, "market_day", Texts.say("UI_MARKET_GO", {"days": rules["work"]["market_day"]}),
			Texts.say("UI_MARKET_GO_HINT", {"days": rules["work"]["market_day"], "n": rules["look"]["free_market"], "sell": rules["trade"]["sell_market"], "quick": rules["trade"]["sell_quick"]}), {"type": "market_day"}, "Main")
	page.text(Texts.say("UI_MARKET_LOOKS", {"n": me["looks_free"], "days": rules["work"]["look_extra"]}))
	page.text(Texts.say("UI_LEVEL", {"percent": int(v["market"]["cattle"]["level"]) / 100}))
	if (v["offers"] as Array).is_empty():
		page.text(Texts.say("UI_MARKET_EMPTY"))
	for o: Dictionary in v["offers"]:
		var trader: Dictionary = v["traders"][o["trader"]]
		f = page.card(CowPage.picture(o), Words.cow_title(o), offer_lines(ui, v, o) + [Texts.say("UI_OFFER_AT", {"trader": trader["name"], "place": "UI_PLACE_YARD" if o["yard"] else "UI_PLACE_MARKET", "money": o["ask"]})])
		look_buttons(ui, page, f, o["id"], o["seen"], me)
		if ui.HAGGLING:
			ui.move_button(f, "haggle:%d" % int(o["id"]), Texts.say("UI_HAGGLE"), Texts.say("UI_HAGGLE_HINT") + "\n" + Texts.say("TRADER_" + str(trader["type"]).to_upper()), {"type": "haggle_buy", "cow": o["id"]}, "Main")
		var blocked: String = ui.reason_for({"type": "haggle_buy", "cow": o["id"]})
		if blocked == "" and int(me["money"]) < int(o["ask"]):
			blocked = Texts.reason("no_money")
		page.button(f, "take:%d" % int(o["id"]), Texts.say("UI_TAKE", {"money": o["ask"]}), Texts.say("UI_TAKE_HINT"), blocked, ui.take_offer.bind(o["id"]))


static func offer_lines(ui: Control, v: Dictionary, o: Dictionary) -> Array:
	var out: Array = [Texts.say("UI_CLAIMS", {"list": Words.values(o["claims"])})]
	if not (o["claims"]["quirks"] as Array).is_empty():
		out.append(Texts.say("UI_ADMITS", {"list": Words.quirks(o["claims"]["quirks"])}))
	if not (o["seen"] as Dictionary).is_empty():
		out.append([Words.seen(o["seen"]), Look.GREEN])
	out.append(Texts.say("UI_GUESS", {"money": Words.guess(ui.data, v, o, o["claims"], o["seen"])}))
	return out


static func look_buttons(ui: Control, page: Control, f: Container, id: int, seen: Dictionary, me: Dictionary) -> void:
	for aspect: String in Cows.ASPECTS:
		var up: String = aspect.to_upper()
		ui.move_button(f, "look:%d:%s" % [id, aspect], Texts.say("ASPECT_" + up) + (" ✓" if seen.has(aspect) else ""),
			Texts.say("UI_LOOK_HINT_" + up) + " " + (Texts.say("UI_LOOK_FREE", {"n": me["looks_free"]}) if int(me["looks_free"]) > 0 else Texts.say("UI_LOOK_DAY", {"n": ui.data["rules"]["work"]["look_extra"]})),
			{"type": "look", "cow": id, "aspect": aspect})
