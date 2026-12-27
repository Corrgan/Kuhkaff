extends RefCounted
## Kuhstall und Heuschober.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Look := preload("res://ui/look.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")
const Goods := preload("res://ui/pages/goods.gd")
const Fodder := preload("res://core/fodder.gd")


static func picture(cow: Dictionary) -> Texture2D:
	return Art.frame(Art.cow(cow))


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
	if int(cow["well_fed"]) > 0:
		known.append([Texts.say("UI_COW_WELL_FED", {"n": cow["well_fed"]}), Look.GREEN])
	if not (cow["sale"] as Dictionary).is_empty():
		known.append([Texts.say("UI_COW_LISTED", {"money": cow["sale"]["price"], "floor": Texts.money(cow["sale"]["floor"])}), Look.GREEN])
	return known


static func hungry(cows: Array) -> Array:
	return cows.filter(func(c: Dictionary) -> bool: return c["adult"] and not c["cared"])


## So viel Heu muss jetzt für den Winter da sein, wenn es beim gewählten Futter bleibt. Gerechnet hat es der Kern.
static func winter_hay(v: Dictionary) -> int:
	return Words.fodder_now(v)["need"]["hay"]


static func places(ui: Object, v: Dictionary) -> Array:
	return [_shed(ui, v), _barn(ui, v)]


static func _shed(ui: Object, v: Dictionary) -> Dictionary:
	var me: Dictionary = v["me"]
	var cows: Array = me["cows"]
	var open: Array = hungry(cows)
	var milk: int = me["stock"]["milk"]
	var out: Dictionary = {"id": "cows", "name": Texts.say("UI_PLACE_COWS"), "wares": [["ui_milch", milk]], "options": [], "pennants": {}, "quick": -1, "voice": ["kuh_1", "kuh_2", "kuh_3"]}
	if not cows.is_empty():
		var none: String = "" if cows.any(func(c: Dictionary) -> bool: return c["revealed"]) else Texts.reason("cow_too_new")
		out["options"] = [_care_all(ui, open),
			Places.option("look", "ui_gesund", Texts.say("UI_LOOK_EACH"), {"list": "care"}, {"hint": fodder_said(v)}),
			Places.option("sell", "ui_zins", Texts.say("UI_SELL"), {"list": "sell"}, {"reason": none, "hint": Texts.say("UI_TRADE_SELL_HINT")})]
		out["look"] = "care"
	out["options"].append(milk_option(milk))
	if milk > 0:
		out["pennants"]["milk"] = milk
		out["quick"] = out["options"].size() - 1
	if not open.is_empty():
		out["pennants"]["hungry"] = open.size()
		if out["options"][0]["reason"] == "":
			out["quick"] = 0
	if not open.is_empty():
		out["line"] = Texts.say("UI_LINE_HUNGRY_ONE" if open.size() == 1 else "UI_LINE_HUNGRY", {"n": open.size()})
	elif milk > 0:
		out["line"] = Texts.say("UI_LINE_MILK", {"n": milk})
	else:
		out["line"] = Texts.say("UI_LINE_CARED" if not cows.is_empty() else "UI_LINE_NO_COW")
	return out


## Steht immer da, sonst sucht man ihn: ohne Milch gesperrt mit Grund.
static func milk_option(milk: int) -> Dictionary:
	return Places.option("milk", "ui_milch", Texts.say("UI_SELL_MILK"), {"list": "goods_sell", "tile": "milk", "count": true}, {"hint": Texts.say("UI_USE_MILK"), "reason": "" if milk > 0 else Texts.say("UI_NO_MILK")})


## „Winterfutter reicht für x von y Kühen“, wenn so viele dazukommen und es beim gewählten Futter bleibt. Korn für Saat
## und Küche zählt nicht mit.
static func feeds(ui: Object, v: Dictionary, more: int) -> String:
	var cows: int = (v["me"]["cows"] as Array).size()
	var now: Dictionary = Words.fodder_now(v)
	var parts: Array = [[int(now["need"]["hay"]), int(v["me"]["stock"]["hay"])]]
	for good: String in Fodder.GRAINS:
		var kept: Dictionary = v["me"]["reserve"][good]
		parts.append([int(now["need"][good]), maxi(0, int(v["me"]["stock"][good]) - int(kept["seed"]) - int(kept["food"]))])
	if cows == 0:
		parts = [[int(ui.data["rules"]["cow"]["hay_adult"]), int(v["me"]["stock"]["hay"])]]
	var n: int = cows + more
	for part: Array in parts:
		if part[0] > 0:
			n = mini(n, part[1] / maxi(1, ceili(part[0] / float(maxi(1, cows)))))
	return Texts.say("UI_HAY_FEEDS", {"n": n, "all": cows + more})


## „Für den Winter brauchen sie etwa 48 Bund Heu und 16 Scheffel Hafer.“ und was davon da ist.
static func fodder_said(v: Dictionary) -> String:
	var now: Dictionary = Words.fodder_now(v)
	return Texts.say("UI_COWS_FODDER", {"what": Words.amounts(Words.fodder_goods(now)), "have": Words.fodder_have(v, now)})


static func _barn(ui: Object, v: Dictionary) -> Dictionary:
	var have: int = v["me"]["stock"]["hay"]
	var need: int = winter_hay(v)
	var hint: String = fodder_said(v)
	return {"id": "hay", "name": Texts.say("UI_PLACE_HAY"), "line": Texts.say("UI_LINE_HAY", {"n": have, "need": need}), "voice": ["tor"], "wares": [["ui_heu", have]], "options": [
		Places.option("fodder", "ui_heu", Texts.say("UI_FODDER"), {"trough": true}, {"hint": hint}),
		Places.option("hay_buy", "ui_heu", Texts.say("UI_BUY_HAY"), {"list": "goods_buy", "tile": "hay", "count": true, "amount": _hay_wanted(ui, v, need - have)}, {"reason": Goods.why_not(ui, v, "hay", true), "hint": hint}),
		Places.option("hay_sell", "ui_zins", Texts.say("UI_SELL_HAY"), {"list": "goods_sell", "tile": "hay", "count": true}, {"reason": Goods.why_not(ui, v, "hay", false), "hint": hint})]}


## So viel Heu schlägt die Mengenwahl vor: was für den Winter fehlt, zu Martini aber nur vom Geld neben dem Zins.
static func _hay_wanted(ui: Object, v: Dictionary, lack: int) -> int:
	if int(v["season"]) < 2 or lack <= 0:
		return 0
	var left: Dictionary = v.duplicate()
	left["me"] = (v["me"] as Dictionary).duplicate()
	left["me"]["money"] = maxi(0, int(v["me"]["money"]) - Words.rent_ahead(v))
	return maxi(1, mini(lack, Words.affordable(ui.data, left, "hay")))


static func _care_all(ui: Object, open: Array) -> Dictionary:
	return Places.bulk(ui, "care_all", "ui_stall", Texts.say("UI_ALL_CARE"), open.map(func(c: Dictionary) -> Dictionary: return {"type": "care", "cow": c["id"]}),
		open.reduce(func(sum: int, c: Dictionary) -> int: return sum + int(c["care_days"]), 0), Texts.say("UI_BULK_HINT"))


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	if list.begins_with("goods"):
		return Goods.tiles(ui, v, list)
	var cows: Array = v["me"]["cows"]
	var out: Dictionary = {"title": Texts.say("UI_PLACE_COWS" if list == "care" else "UI_SELL"), "shed": cows.slice(0, 3), "noun": Texts.say("UI_COLUMN_NAME"), "all": {}, "start": 0,
		"tiles": cows.map(_care_tile.bind(ui) if list == "care" else _sell_tile.bind(ui))}
	if list == "care":
		out["all"] = _care_all(ui, hungry(cows)).merged({"label": Texts.say("UI_ALL")}, true)
		return out
	# Vorgewählt ist, wer am schlechtesten dran ist.
	var worst: int = 1000
	for i: int in cows.size():
		if cows[i]["revealed"] and int(cows[i]["health"]) < worst:
			worst = int(cows[i]["health"])
			out["start"] = i
	return out


static func _tile(ui: Object, cow: Dictionary, face: String) -> Dictionary:
	return Places.tile(str(int(cow["id"])), cow["name"], face, {"cow": cow, "details": [Words.cow_title(cow)] + lines(cow).map(func(l: Variant) -> String: return l[0] if typeof(l) == TYPE_ARRAY else l) + ([] if cow["adult"] else [Texts.say("UI_CALF")])})


static func _care_tile(cow: Dictionary, ui: Object) -> Dictionary:
	var out: Dictionary = _tile(ui, cow, "cow")
	if cow["adult"]:
		var move: Dictionary = {"type": "care", "cow": cow["id"]}
		out["badge"] = not cow["cared"]
		out["reason"] = ui.reason_for(move)
		out["act"] = Places.option("care", "", Texts.say("UI_CARE_ONE", {"cow": cow["name"]}), {"moves": [move]}, {"days": cow["care_days"]})
		out["details"].append(Texts.say("UI_CARE_HINT", {"days": cow["care_days"]}))
	return out


static func _sell_tile(cow: Dictionary, ui: Object) -> Dictionary:
	var out: Dictionary = _tile(ui, cow, "price")
	var move: Dictionary = {"type": "sell_cows", "cows": [cow["id"]]}
	out["reason"] = ui.reason_for(move)
	out["act"] = Places.option("sell", "", Texts.say("UI_SELL"), {"moves": [move]})
	if cow["revealed"]:
		out["act"]["ask"] = {"top": Texts.say("UI_ASK_SELL", {"cow": cow["name"]}), "big": Texts.money(cow["day_price"], "SHORT"), "bottom": Texts.say("UI_ASK_SELL_END")}
		out["second"] = Places.option("offer", "", Texts.say("UI_OFFER"), {"trade": true, "cow": cow["id"]})
	return out
