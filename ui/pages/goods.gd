extends RefCounted
## Speicher und Warenhandel.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")


static func build(ui: Control, page: Control, v: Dictionary) -> void:
	page.head(Texts.say("UI_GOODS_HEAD"))
	page.text(Texts.say("UI_GOODS_MARKET" if v["me"]["market_day"] else "UI_GOODS_QUICK", {"sell": v["market"]["rye"]["sell_percent"], "buy": v["market"]["rye"]["buy_percent"]}))
	if not (v["rumour"] as Dictionary).is_empty():
		page.text(Words.rumour(v["rumour"]))
	for id: String in ui.data["goods_list"]:
		var m: Dictionary = v["market"][id]
		if not (v["me"]["stock"] as Dictionary).has(id):
			page.card(null, Words.good(id), [Texts.say("UI_LEVEL", {"percent": int(m["level"]) / 100})])
			continue
		var have: int = v["me"]["stock"][id]
		var f: Container = page.card(null, Texts.say("UI_STOCK", {"good": Words.good(id), "n": have, "unit": Words.unit(id)}),
			[Texts.say("UI_PRICE", {"money": m["price"], "percent": int(m["level"]) / 100}), Texts.say("UI_USE_" + id.to_upper())])
		page.button(f, "sell:" + id, Texts.say("UI_SELL"), Texts.say("UI_SELL_HINT"), "" if have > 0 else Texts.reason("no_stock"), ui.open.bind(["trade", id, false]))
		page.button(f, "buy:" + id, Texts.say("UI_BUY"), Texts.say("UI_BUY_HINT"), "" if Words.affordable(ui.data, v, id) > 0 else Texts.reason("no_money"), ui.open.bind(["trade", id, true]))


static func trade(ui: Control, page: Control, v: Dictionary, id: String, buying: bool) -> void:
	var have: int = v["me"]["stock"][id]
	var most: int = Words.affordable(ui.data, v, id) if buying else mini(have, ui.data["rules"]["trade"]["max_qty"])
	page.head(Texts.say("UI_BUY_HEAD" if buying else "UI_SELL_GOOD_HEAD", {"good": Words.good(id)}))
	page.text(Texts.say("UI_TRADE_HAVE", {"n": have, "unit": Words.unit(id), "money": v["me"]["money"]}))
	if most < 1:
		page.text(Texts.reason("no_money" if buying else "no_stock"))
		return
	var qty: int = page.stepper("qty", 1, most, 1, false, "")
	page.button(page.flow(), "qty:max", Texts.say("UI_QTY_MAX", {"n": most}), Texts.say("UI_QTY_MAX_HINT"), "", page.set_amount.bind("qty", most))
	var q: Dictionary = Words.quote(ui.data, v, id, qty, buying)
	page.text(Texts.say("UI_TRADE_AFTER", {"from": int(v["market"][id]["level"]) / 100, "to": int(q["level"]) / 100}))
	ui.move_button(page.flow(), "confirm", Texts.say("UI_BUY_GO" if buying else "UI_SELL_GO", {"n": qty, "unit": Words.unit(id), "money": q["total"]}), Texts.say("UI_TRADE_HINT"),
		{"type": "buy_good" if buying else "sell_good", "good": id, "qty": qty}, "Main")
