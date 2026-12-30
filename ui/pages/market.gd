extends RefCounted
## Viehmarkt in der Stadt: was zu haben ist, mit Kaufen, Bieten und genauer Ansehen. Verkaufen wie im Stall.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")
const Cows := preload("res://ui/pages/cows.gd")

const OFFER_TILE := Vector2(60, 86)


static func places(ui: Object, v: Dictionary) -> Array:
	var none: String = "" if not (v["offers"] as Array).is_empty() else Texts.say("UI_MARKET_EMPTY")
	var own: String = "" if (v["me"]["cows"] as Array).any(func(c: Dictionary) -> bool: return c["revealed"]) else Texts.reason("cow_too_new")
	var place: Dictionary = {"id": "market", "name": Texts.say("UI_PLACE_MARKET"), "line": Texts.say("UI_LINE_MARKET", {"n": v["offers"].size()}), "quick": 0, "options": [
		Places.option("buy", "ui_stall", Texts.say("UI_BUY_COW"), {"list": "offers"}, {"reason": none, "hint": Texts.say("UI_TRADE_HEAD", {"percent": int(v["market"]["cattle"]["level"]) / 100})}),
		Places.option("sell", "ui_zins", Texts.say("UI_SELL_COW"), {"list": "sell"}, {"reason": own, "hint": Texts.say("UI_SELL_COW_HINT")})]}
	var sure: Dictionary = Places.master(ui, v, "handshake", {})
	if not sure.is_empty():
		place["options"].append(sure)
	return [place]


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	if list == "sell":
		return Cows.tiles(ui, v, "sell")
	var all: Array = v["offers"].map(_offer.bind(ui, v))
	var start: int = 0
	for i: int in all.size():
		if all[i]["reason"] == "":
			start = i
			break
	var cow: Dictionary = v["offers"][0] if not (v["offers"] as Array).is_empty() else {}
	var out: Dictionary = {"title": Texts.say("UI_PLACE_MARKET"), "shed": [], "noun": Texts.say("UI_COLUMN_NAME"), "all": {}, "start": start, "tiles": all, "size": OFFER_TILE, "wide": 216.0, "banner": banner(cow)}
	if (v["offers"] as Array).any(func(o: Dictionary) -> bool: return (o["spans"] as Dictionary).values().any(func(s: Dictionary) -> bool: return s["said"])):
		out["note"] = Texts.say("UI_SAID_NOTE")
	return out


static func banner(cow: Dictionary) -> String:
	return "" if cow.is_empty() else "ui_titel_markt_%s_%s" % [cow["breed"], str(cow["color"]).trim_prefix("COLOR_").to_lower()]


static func _offer(o: Dictionary, ui: Object, v: Dictionary) -> Dictionary:
	var id: int = o["id"]
	var money: int = v["me"]["money"]
	var buy: Dictionary = {"type": "buy_cows", "cows": [id]}
	var look: Dictionary = {"type": "look", "cow": id}
	var why: String = ui.reason_for(buy)
	var bid_why: String = Texts.reason("seller_done") if o["blocked"] else Texts.reason("already_bid") if o["bid_done"] else Texts.reason("no_money") if money < 12 else ""
	var bid: Dictionary = Places.option("bid", "ui_gebot", Texts.say("UI_BID"), {"bid": true}, {"reason": bid_why})
	var ask: int = o["ask"]
	# Gezählt wird in Pfennig, geboten nur in ganzen Groschen.
	var most: int = maxi(12, mini(money, ask) / 12 * 12)
	bid["count"] = {"least": 12, "most": most, "start": clampi(ask * 4 / 5 / 12 * 12, 12, most), "step": 12, "unit": "", "in_tile": true,
		"move": func(n: int) -> Dictionary: return {"type": "bid_cow", "cow": id, "amount": n},
		"cost": func(n: int) -> int: return n,
		"preview": func(n: int) -> Array: return [Texts.money(n, "SHORT"), Texts.say("UI_WANTS", {"money_text": Texts.money(ask, "SHORT")})]}
	var pick: Array = [
		Places.option("buy", "ui_zins", Texts.say("UI_BUY"), {"moves": [buy]}, {"reason": why, "cost": ask, "feed": Cows.feeds(ui, v, 1), "price": Texts.money(ask, "SHORT"), "hint": Texts.say("UI_TRADE_HEAD", {"percent": int(v["market"]["cattle"]["level"]) / 100})}),
		bid,
		Places.option("look", "ui_auge", Texts.say("UI_LOOK_CLOSE"), {"moves": [look]}, {"reason": ui.reason_for(look), "days": ui.data["rules"]["work"]["look"], "hint": Texts.say("UI_LOOK_HINT")})]
	var through: Dictionary = Places.master(ui, v, "cow_whisperer", {"cow": id}, Texts.say("UI_WHISPER"))
	if not through.is_empty():
		pick.append(through)
	var details: Array = [Words.cow_title(o) + ". " + Texts.say("UI_WEIGHT", {"n": o["weight"]}), Texts.say("UI_SELLER", {"name": Words.seller(v, o)}), Words.spans(o["spans"])]
	if not (o["told"] as Array).is_empty():
		details.append(Texts.say("UI_COW_QUIRKS", {"list": Words.quirks(o["told"])}))
	if not (o["found"] as Array).is_empty():
		details.append(Texts.say("UI_FOUND", {"list": Words.quirks(o["found"])}))
	if not o["adult"]:
		details.append(Texts.say("UI_CALF"))
	return Places.tile(str(id), o["name"], "offer", {"offer": o, "cow": o, "details": details, "reason": why if why != "" and why != Texts.reason("no_money") else "",
		"dear": ask > money, "shirt": v["farms"][o["owner"]] if int(o["owner"]) >= 0 else {},
		"banner": banner(o), "act": {"label": Texts.say("UI_DO_PICK"), "reason": "", "days": 0, "pick": pick}, "second": bid})
