extends RefCounted
## ZURÜCKGESTELLT: Feilschen als Gespräch, mit Händlern und mit Nachbarn. Es soll kein Spiel im Spiel sein; wie der Kuhhandel
## stattdessen läuft, ist noch offen. Alles dazu steht nur in dieser Datei und hängt am Schalter HAGGLING in ui/game.gd.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Look := preload("res://ui/look.gd")
const Cows := preload("res://core/cows.gd")

static var CowsPage: GDScript = load("res://ui/pages/cows.gd")
static var MarketPage: GDScript = load("res://ui/pages/market.gd")


static func haggle(ui: Control, page: Control, v: Dictionary) -> void:
	var n: Dictionary = v["negotiation"]
	var trader: Dictionary = v["traders"][n["trader"]]
	var buying: bool = n["mode"] == "buy"
	var cow: Dictionary = CowsPage.own(v, n["cow"])
	if buying:
		cow = (v["offers"] as Array).filter(func(o: Dictionary) -> bool: return int(o["id"]) == int(n["cow"]))[0]
	page.head(Texts.say("UI_HAGGLE_BUY_HEAD" if buying else "UI_HAGGLE_SELL_HEAD", {"trader": trader["name"], "cow": cow["name"]}))
	page.text(Texts.say("TRADER_" + str(trader["type"]).to_upper()))
	page.card(CowsPage.picture(cow), Words.cow_title(cow), MarketPage.offer_lines(ui, v, cow) if buying else CowsPage.lines(cow))
	page.text(ui.last_lines(3), Look.INK, Look.TEXT)
	page.text(Texts.say("UI_MOOD", {"mood": "MOOD_%d" % int(n["mood"])}))
	var f: Container = page.flow()
	var agreed: bool = n["status"] == "agreed"
	ui.move_button(f, "shake", Texts.say("UI_SHAKE", {"money": n["price"]}), Texts.say("UI_SHAKE_BUY_HINT" if buying else "UI_SHAKE_SELL_HINT", {"money": n["price"]}), {"type": "shake"}, "Main")
	ui.move_button(f, "silence", Texts.say("UI_SILENCE"), Texts.say("UI_SILENCE_HINT"), {"type": "silence"})
	ui.move_button(f, "walk", Texts.say("UI_WALK"), Texts.say("UI_WALK_HINT"), {"type": "walk"})
	if agreed:
		page.text(Texts.say("UI_AGREED"))
		return
	var money: int = v["me"]["money"]
	var last: int = n["last_bid"]
	var price: int = n["price"]
	var lo: int = last + 1 if buying else price
	var hi: int = mini(price, money) if buying else last - 1 if last > 0 else int(ui.data["rules"]["haggle"]["demand_max"])
	page.text(Texts.say("UI_BID_LAST_BUY" if buying else "UI_BID_LAST_SELL", {"money": last}) if last > 0 else Texts.say("UI_BID_FIRST_BUY" if buying else "UI_BID_FIRST_SELL"))
	if lo <= hi:
		var bid: int = page.stepper("bid", lo, hi, (last + price) / 2 if last > 0 else price * 6 / 10 if buying else price * 8 / 5, true, "")
		ui.move_button(page.flow(), "bid", Texts.say("UI_BID" if buying else "UI_DEMAND", {"money": bid}), Texts.say("UI_BID_HINT"), {"type": "bid", "amount": bid}, "Main")
	else:
		page.text(Texts.say("UI_BID_NONE"))
	if buying:
		f = page.card(null, Texts.say("UI_LOOK_AGAIN"))
		MarketPage.look_buttons(ui, page, f, n["cow"], cow["seen"], v["me"])
	f = page.card(null, Texts.say("UI_COMPLAIN_HEAD" if buying else "UI_PRAISE_HEAD"), [Texts.say("UI_COMPLAIN_TEXT" if buying else "UI_PRAISE_TEXT")])
	complain_buttons(ui, page, f, Cows.ASPECTS + (ui.data["quirk_list_ids"] if buying else []), cow["seen"].get("quirks", []) if buying else [])


## Erst was man gesehen hat, der Rest hinter „Mehr“.
static func complain_buttons(ui: Control, page: Control, f: Container, list: Array, seen: Array) -> void:
	var more: bool = page.amounts.get("more", 0) == 1
	for what: String in list:
		var aspect: bool = Cows.ASPECTS.has(what)
		if aspect or seen.has(what) or more:
			ui.move_button(f, "complain:" + what, Texts.say(("ASPECT_" if aspect else "QUIRK_") + what.to_upper()), Texts.say("UI_COMPLAIN_HINT"), {"type": "complain", "what": what})
	if list.size() > Cows.ASPECTS.size() and not more:
		page.button(f, "more", Texts.say("UI_MORE"), Texts.say("UI_MORE_HINT"), "", page.set_amount.bind("more", 1))


# --- Eigene Tiere anbieten ---------------------------------------------------------------------------

static func sell_extra(ui: Control, page: Control, v: Dictionary, cow: Dictionary) -> void:
	var id: int = cow["id"]
	var told: Array = disclosure(ui, page, cow)
	var traders: Container = page.card(null, Texts.say("UI_SELL_TRADER"), [Texts.say("UI_SELL_TRADER_TEXT")])
	for t: int in (v["traders"] as Array).size():
		var trader: Dictionary = v["traders"][t]
		if trader["place"] != "away":
			ui.move_button(traders, "trader:%d" % t, trader["name"], Texts.say("TRADER_" + str(trader["type"]).to_upper()) + "\n" + Texts.say("UI_ATTITUDE_%d" % (int(trader["attitude"]) + 1)),
				{"type": "haggle_sell", "cow": id, "trader": t, "disclose": told})
	var near: Container = page.card(null, Texts.say("UI_SELL_NEAR"), [Texts.say("UI_SELL_NEAR_TEXT", {"n": ui.data["rules"]["neighbours"]["deals_per_turn"], "used": v["me"]["deals"]})])
	for i: int in (v["farms"] as Array).size():
		var farm: Dictionary = v["farms"][i]
		if i != int(v["farm"]) and farm["alive"]:
			page.button(near, "to:%d" % i, farm["name"], Texts.say("UI_ATTITUDE_%d" % (int(farm["attitude"]) + 1)),
				ui.reason_for({"type": "offer_cow", "cow": id, "to": i, "price": 1, "disclose": [], "quick": false}), ui.open.bind(["offer", id, i]))


## Macken zugeben oder verschweigen. Voreingestellt ist ehrlich; wer flunkern will, muss es selbst tun.
static func disclosure(ui: Control, page: Control, cow: Dictionary) -> Array:
	var told: Array = []
	var bad: Array = (cow["quirks"] as Array).filter(func(q: String) -> bool: return ui.data["quirks"][q]["defect"])
	if bad.is_empty():
		return told
	var f: Container = page.card(null, Texts.say("UI_TELL_HEAD"), [Texts.say("UI_TELL_TEXT")])
	for q: String in bad:
		var key: String = "hide:%d:%s" % [int(cow["id"]), q]
		var hidden: bool = page.amounts.get(key, 0) == 1
		if not hidden:
			told.append(q)
		page.button(f, "tell:" + q, Texts.say("UI_TELL_NO" if hidden else "UI_TELL_YES", {"quirk": "QUIRK_" + q.to_upper()}), Texts.say("UI_TELL_HINT"), "",
			page.set_amount.bind(key, 0 if hidden else 1), "Button" if hidden else "Chosen")
	return told


## Angebot an einen Nachbarn: Preis und Art.
static func offer(ui: Control, page: Control, v: Dictionary, id: int, to: int) -> void:
	var cow: Dictionary = CowsPage.own(v, id)
	page.head(Texts.say("UI_OFFER_HEAD", {"cow": cow["name"], "farm": v["farms"][to]["name"]}))
	page.card(CowsPage.picture(cow), Words.cow_title(cow), CowsPage.lines(cow))
	var quick: bool = quick_switch(page)
	var told: Array = [] if quick else disclosure(ui, page, cow)
	page.text(Texts.say("UI_OFFER_PRICE"))
	var price: int = page.stepper("price", 1, ui.data["rules"]["haggle"]["demand_max"], int(cow["value"]) * 5 / 4, true, "")
	ui.move_button(page.flow(), "confirm", Texts.say("UI_OFFER_GO", {"money": price}), Texts.say("UI_VISIT_HINT", {"days": ui.data["rules"]["neighbours"]["visit_days"]}),
		{"type": "offer_cow", "cow": id, "to": to, "price": price, "disclose": told, "quick": quick}, "Main")


static func quick_switch(page: Control) -> bool:
	var quick: bool = page.amounts.get("quick", 0) == 1
	page.button(page.flow(), "switch", Texts.say("UI_QUICK_ON" if quick else "UI_QUICK_OFF"), Texts.say("UI_QUICK_SWITCH_HINT"), "", page.set_amount.bind("quick", 0 if quick else 1))
	return quick


# --- Handel mit Nachbarn ------------------------------------------------------------------------------

static func pick(ui: Control, page: Control, v: Dictionary, other: int) -> void:
	page.head(Texts.say("UI_PICK_HEAD", {"farm": v["farms"][other]["name"]}))
	for cow: Dictionary in v["me"]["cows"]:
		var f: Container = page.card(CowsPage.picture(cow), Words.cow_title(cow), CowsPage.lines(cow))
		page.button(f, "own:%d" % int(cow["id"]), Texts.say("UI_PICK_THIS"), Texts.say("UI_SELL_COW_HINT"),
			ui.reason_for({"type": "offer_cow", "cow": cow["id"], "to": other, "price": 1, "disclose": [], "quick": false}), ui.open.bind(["offer", cow["id"], other]))


static func ask(ui: Control, page: Control, v: Dictionary, id: int, other: int) -> void:
	var farm: Dictionary = v["farms"][other]
	var found: Array = (farm["herd"] as Array).filter(func(c: Dictionary) -> bool: return int(c["id"]) == id)
	if found.is_empty():
		page.text(Texts.reason("no_such_cow"))
		return
	var cow: Dictionary = found[0]
	page.head(Texts.say("UI_ASK_HEAD", {"cow": cow["name"], "farm": farm["name"]}))
	page.card(CowsPage.picture(cow), Words.cow_title(cow), [Texts.say("UI_WEIGHT", {"n": cow["weight"]}), Texts.say("UI_TYPICAL", {"money": Words.guess(ui.data, v, cow, {}, {})})])
	var quick: bool = quick_switch(page)
	page.text(Texts.say("UI_ASK_QUICK" if quick else "UI_ASK_PRICE"))
	var price: int = page.stepper("price", 1 if quick else 0, v["me"]["money"], 0, true, "" if quick else Texts.say("UI_ASK_ONLY"))
	ui.move_button(page.flow(), "confirm", Texts.say("UI_ASK_GO") if price == 0 else Texts.say("UI_ASK_BID", {"money": price}), Texts.say("UI_VISIT_HINT", {"days": ui.data["rules"]["neighbours"]["visit_days"]}),
		{"type": "ask_cow", "cow": id, "to": other, "price": price, "quick": quick}, "Main")


## Laufender Handel mit einem Nachbarn, aus Sicht der Seite, die gerade dran ist.
static func deal(ui: Control, page: Control, v: Dictionary) -> void:
	var d: Dictionary = v["deal"]
	var buying: bool = int(d["buyer"]) == int(v["farm"])
	var other: String = v["farms"][d["seller"] if buying else d["buyer"]]["name"]
	var animal: Dictionary = d["animal"]
	page.head(Texts.say("UI_DEAL_BUY_HEAD" if buying else "UI_DEAL_SELL_HEAD", {"farm": other, "cow": animal["name"]}))
	var lines: Array = [Texts.say("UI_WEIGHT", {"n": animal["weight"]})]
	if buying:
		lines.append(Texts.say("UI_ADMITS", {"list": Words.quirks(d["told"])}) if not (d["told"] as Array).is_empty() else Texts.say("UI_ADMITS_NONE" if not d["quick"] else "UI_ADMITS_QUICK"))
		if not (d["seen"] as Dictionary).is_empty():
			lines.append([Words.seen(d["seen"]), Look.GREEN])
		lines.append(Texts.say("UI_GUESS", {"money": Words.guess(ui.data, v, animal, {"quirks": d["told"]}, d["seen"])}))
	else:
		lines = CowsPage.lines(CowsPage.own(v, d["cow"]))
		if not (d["looked"] as Array).is_empty():
			lines.append(Texts.say("UI_LOOKED", {"list": ", ".join((d["looked"] as Array).map(func(a: String) -> String: return Texts.say("ASPECT_" + a.to_upper())))}))
	page.card(CowsPage.picture(animal), Words.cow_title(animal), lines)
	page.text(ui.last_lines(3), Look.INK, Look.TEXT)
	if d["status"] == "asked":
		_answer(ui, page, v, d)
		return
	if not d["quick"]:
		page.text(Texts.say("UI_MOOD_NEAR_%d" % int(d["mood"])))
	var f: Container = page.flow()
	var price: int = d["price"] if buying else d["bid"]
	ui.move_button(f, "shake", Texts.say("UI_SHAKE", {"money": price}) if price > 0 else Texts.say("UI_SHAKE_NONE"), Texts.say("UI_SHAKE_BUY_HINT" if buying else "UI_SHAKE_NEAR_HINT", {"money": price}), {"type": "shake"}, "Main")
	if not d["quick"]:
		ui.move_button(f, "silence", Texts.say("UI_SILENCE"), Texts.say("UI_SILENCE_NEAR"), {"type": "silence"})
	ui.move_button(f, "walk", Texts.say("UI_NO"), Texts.say("UI_NO_HINT"), {"type": "walk"})
	if d["quick"]:
		return
	page.text(Texts.say("UI_DEAL_STAND", {"price": Texts.money(d["price"]), "bid": Texts.money(d["bid"]) if int(d["bid"]) > 0 else Texts.say("UI_DEAL_NO_BID")}))
	var lo: int = int(d["bid"]) + 1 if buying else maxi(1, d["bid"])
	var hi: int = mini(d["price"], v["me"]["money"]) if buying else int(d["price"]) - 1
	if lo <= hi:
		var bid: int = page.stepper("bid", lo, hi, (int(d["bid"]) + int(d["price"])) / 2 if int(d["bid"]) > 0 else int(d["price"]) * (7 if buying else 9) / 10, true, "")
		ui.move_button(page.flow(), "bid", Texts.say("UI_BID" if buying else "UI_DEMAND", {"money": bid}), Texts.say("UI_BID_NEAR_HINT"), {"type": "bid", "amount": bid}, "Main")
	if not buying:
		return
	f = page.card(null, Texts.say("UI_LOOK_NEAR", {"n": d["looks"]}))
	for aspect: String in Cows.ASPECTS:
		ui.move_button(f, "look:%d:%s" % [int(d["cow"]), aspect], Texts.say("ASPECT_" + aspect.to_upper()) + (" ✓" if d["seen"].has(aspect) else ""), Texts.say("UI_LOOK_HINT_" + aspect.to_upper()), {"type": "look", "cow": d["cow"], "aspect": aspect})
	f = page.card(null, Texts.say("UI_COMPLAIN_HEAD"), [Texts.say("UI_COMPLAIN_NEAR_TEXT")])
	complain_buttons(ui, page, f, Cows.ASPECTS + ui.data["quirk_list_ids"], d["seen"].get("quirks", []))


static func _answer(ui: Control, page: Control, v: Dictionary, d: Dictionary) -> void:
	var cow: Dictionary = CowsPage.own(v, d["cow"])
	var told: Array = disclosure(ui, page, cow)
	page.text(Texts.say("UI_ANSWER_TEXT"))
	var price: int = page.stepper("answer", maxi(1, d["bid"]), ui.data["rules"]["haggle"]["demand_max"], maxi(int(d["bid"]) * 5 / 4, int(cow["value"]) * 5 / 4), true, "")
	var f: Container = page.flow()
	ui.move_button(f, "answer_go", Texts.say("UI_ANSWER_GO", {"money": price}), Texts.say("UI_ANSWER_HINT"), {"type": "answer_ask", "price": price, "disclose": told}, "Main")
	ui.move_button(f, "walk", Texts.say("UI_NO"), Texts.say("UI_NO_HINT"), {"type": "walk"})
