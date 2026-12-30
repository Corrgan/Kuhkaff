extends RefCounted
## Speicher und Warenhandel. Die Kachelfenster nutzen auch Heuschober und Kuhstall.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Places := preload("res://ui/places.gd")
const ICONS: Dictionary = {"rye": "ui_roggen", "oats": "ui_hafer", "hay": "ui_heu", "milk": "ui_milch", "cattle": "ui_stall"}


static func places(ui: Object, v: Dictionary) -> Array:
	var stock: Dictionary = v["me"]["stock"]
	var hint: String = Texts.say("UI_GOODS_TEXT", {"sell": v["market"]["rye"]["sell_percent"], "buy": v["market"]["rye"]["buy_percent"]})
	if not (v["rumour"] as Dictionary).is_empty():
		hint = Words.rumour(v["rumour"]) + " " + hint
	var none: Callable = func(buying: bool) -> String:
		var why: Array = stock.keys().map(func(id: String) -> String: return why_not(ui, v, id, buying))
		return "" if why.has("") else why[0]
	var milk: Dictionary = load("res://ui/pages/cows.gd").milk_option(int(stock["milk"]))
	return [{"id": "goods", "name": Texts.say("UI_PLACE_GOODS"), "look": "goods_sell", "voice": ["truhe"], "wares": [["ui_roggen", stock["rye"]], ["ui_milch", stock["milk"]]],
		"line": Texts.say("UI_LINE_GOODS", {"rye": stock["rye"], "oats": stock["oats"], "milk": stock["milk"]}), "options": [
			Places.option("sell", "ui_zins", Texts.say("UI_SELL"), {"list": "goods_sell"}, {"reason": none.call(false), "hint": hint}),
			Places.option("buy", "ui_sack", Texts.say("UI_BUY"), {"list": "goods_buy"}, {"reason": none.call(true), "hint": hint}), milk]}]


static func why_not(ui: Object, v: Dictionary, id: String, buying: bool) -> String:
	if buying:
		return "" if Words.affordable(ui.data, v, id) > 0 else Texts.reason("no_money")
	return "" if int(v["me"]["stock"][id]) > 0 else Texts.say("UI_NOTHING_THERE")


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	var buying: bool = list == "goods_buy"
	var out: Dictionary = {"title": Texts.say("UI_BUY" if buying else "UI_SELL"), "shed": [], "noun": Texts.say("UI_GOOD"), "all": {}, "start": 0, "tiles": []}
	var picked: bool = false
	for id: String in ui.data["goods_list"]:
		var percent: int = int(v["market"][id]["level"]) / 100
		if not (v["me"]["stock"] as Dictionary).has(id):
			out["tiles"].append(Places.tile(id, Words.good(id), "plain", {"symbol": ICONS[id], "rows": [["", Texts.say("UI_LEVEL_SHORT")], ["", "%d %%" % percent]], "details": [Texts.say("UI_LEVEL", {"percent": percent})]}))
			continue
		var have: int = v["me"]["stock"][id]
		var why: String = why_not(ui, v, id, buying)
		if why == "" and not picked:
			picked = true
			out["start"] = out["tiles"].size()
		# Verkaufen geht nur, was übrig ist. Die Reserve gibt erst der eigene Knopf in der Mengenwahl frei.
		var keep: int = 0 if buying else Words.kept(ui.data, v, id)
		var most: int = Words.affordable(ui.data, v, id) if buying else clampi(have - keep, 0, ui.data["rules"]["trade"]["max_qty"])
		var use: String = seed_said(ui.data, v, id) if v["me"]["reserve"].has(id) else Texts.say("UI_USE_" + id.to_upper())
		var details: Array = [Texts.say("UI_STOCK", {"good": Words.good(id), "n": have, "unit": Words.unit(id, have)}) + ". " + Texts.say("UI_PRICE_HAY" if id == "hay" else "UI_PRICE", {"money": v["market"][id]["price"], "percent": percent, "lot": v["market"][id]["lot"]}) + ".", use, Texts.say("UI_TRADE_HINT")]
		if not buying and keep > 0:
			details.insert(2, Texts.say("UI_KEPT", {"what": Words.kept_said(ui.data, v, id)}))
		var tile: Dictionary = Places.tile(id, Words.good(id), "plain", {"symbol": ICONS[id], "reason": why, "details": details,
			"rows": [["", "%d %s" % [have, Words.unit(id, have)]], ["ui_k_muenze", Texts.money(v["market"][id]["price"], "SHORT")]]})
		tile["act"] = Places.option("trade", "", Texts.say("UI_BUY" if buying else "UI_SELL"), {})
		# Heu zählt in Fudern, das ist auch die Menge am Preis. Den krummen Rest nimmt „Alles“.
		var step: int = v["market"][id]["lot"]
		# Milch wird sauer, da ist alles der übliche Fall.
		var least: int = mini(step, most) if not buying else mini(step, maxi(1, most))
		tile["act"]["count"] = {"least": least, "most": maxi(most, least), "start": maxi(most, least) if id == "milk" and not buying else least, "step": step, "unit": Words.unit(id),
			"move": func(n: int) -> Dictionary: return {"type": "buy_good" if buying else "sell_good", "good": id, "qty": n},
			"cost": func(n: int) -> int: return int(Words.quote(ui.data, v, id, n, buying)["total"]) if buying else 0,
			"preview": func(n: int) -> Array:
				var q: Dictionary = Words.quote(ui.data, v, id, n, buying)
				return [Texts.money(q["total"], "SHORT"), Texts.say("UI_LEVEL_AFTER", {"to": int(q["level"]) / 100})]}
		# Reicht das Geld nicht für die ganze fehlende Saat, sagt die Mengenwahl, warum bei weniger Schluss ist.
		var sow: Dictionary = Words.sowing(ui.data, v) if buying else {}
		if sow.get("good", "") == id and most < int(sow["lack"]):
			tile["act"]["count"]["short"] = Texts.say("UI_SEED_SHORT", {"n": most, "lack": sow["lack"]})
		elif buying and most < Words.grain_wanted(ui.data, v, id):
			tile["act"]["count"]["short"] = Texts.say("UI_GRAIN_SHORT", {"n": most, "lack": Words.grain_wanted(ui.data, v, id)})
		if keep > 0:
			tile["act"]["count"]["kept"] = Texts.say("UI_KEPT", {"what": Words.kept_said(ui.data, v, id)})
			tile["act"]["count"]["free"] = mini(have, ui.data["rules"]["trade"]["max_qty"])
		out["tiles"].append(tile)
	return out


## Was die Sorte ist: Saat für welche Jahreszeit, und wie viel die eigenen Felder dafür brauchen.
static func seed_said(data: Dictionary, v: Dictionary, id: String) -> String:
	for crop_id: String in data["crops"]:
		var crop: Dictionary = data["crops"][crop_id]
		if crop["good"] == id:
			var fields: int = (v["me"]["fields"] as Array).size()
			return Texts.say("UI_SEED_%s" % id.to_upper(), {"fields": fields, "n": fields * int(v["me"]["seed"][crop_id])})
	return Texts.say("UI_USE_" + id.to_upper())
