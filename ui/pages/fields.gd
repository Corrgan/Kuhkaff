extends RefCounted
## Acker, Wiesen und Misthaufen.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Map := preload("res://ui/map.gd")
const Places := preload("res://ui/places.gd")


static func places(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var out: Array = []
	if not (me["fields"] as Array).is_empty():
		out.append(_fields(ui, v))
	if not (me["meadows"] as Array).is_empty():
		out.append(_meadows(ui, v))
	var line: String = Texts.say("UI_LINE_MANURE", {"n": me["manure"]})
	var heap: Dictionary = {"id": "manure", "name": Texts.say("UI_PLACE_MANURE"), "line": line, "wares": [["ui_mist", me["manure"]]]}
	if not (me["fields"] as Array).is_empty():
		var all: Dictionary = _manure_all(ui, v)
		heap.merge({"options": [all, Places.option("each", "ui_acker", Texts.say("UI_MANURE_EACH"), {"list": "manure"}, {"hint": line})], "quick": 0 if all["reason"] == "" else -1, "look": "manure"})
	out.append(heap)
	return out


static func _fields(ui: Object, v: Dictionary) -> Dictionary:
	var fields: Array = v["me"]["fields"]
	var season: int = v["season"]
	var ripe: int = ripe_fields(v).size()
	var empty: int = fields.filter(func(f: Dictionary) -> bool: return f["crop"] == "" or f["harvested"]).size()
	var line: String = Texts.say("UI_LINE_FIELDS", {"n": fields.size()})
	if ripe > 0:
		line = Texts.say("UI_LINE_RIPE", {"n": ripe})
	elif crop_of_season(ui.data, season) != "" and empty > 0:
		var now: int = (v["me"]["sow_now"] as Array).size()
		var later: int = waiting(v).size()
		if now > 0:
			line = Texts.say("UI_LINE_EMPTY", {"n": now})
		elif later == 0:
			line = Texts.say("UI_LINE_FALLOW", {"n": empty})
		else:
			line = Texts.say("UI_LINE_LATER", {"n": later})
			if empty > later:
				line += ", " + Texts.say("UI_LINE_RESTS", {"n": empty - later})
	var sow: Dictionary = Words.sowing(ui.data, v)
	var short: bool = not sow.is_empty() and sow["empty"] > sow["fits"]
	if short:
		line = seed_line(ui, v, sow)
	var first: Dictionary = _work_all(ui, v)
	var out: Dictionary = {"id": "fields", "name": Texts.say("UI_PLACE_FIELDS"), "line": line, "look": "fields", "pennants": {"ripe": ripe} if ripe > 0 else {}, "quick": 0 if first["reason"] == "" else -1, "options": [first,
		Places.option("look", "ui_acker", Texts.say("UI_LOOK_EACH"), {"list": "fields"}, {"hint": Texts.say("UI_FIELDS_SEASON_%d" % season)}),
		Places.option("each", "ui_mist", Texts.say("UI_MANURE_EACH"), {"list": "manure"}, {"hint": Texts.say("UI_LINE_MANURE", {"n": v["me"]["manure"]})}), _sale_option("field_sale")]}
	# Reicht die Saat nicht, steht statt „Mist fahren“ (das geht auch am Misthaufen) der Weg zum Korn hier.
	if short:
		var way: Dictionary = seed_way(ui, v, sow)
		# Lässt sich gar nichts säen und ist Korn zu haben, steht der Kauf ganz oben: X und Enter führen direkt hin.
		if way["id"] == "seed_buy" and int(sow["fits"]) == 0:
			out["options"] = [way, out["options"][1], first, out["options"][3]]
			out["quick"] = 0
		else:
			out["options"][2] = way
	var all: Dictionary = Places.master(ui, v, "all_hands", {}, Texts.say("UI_ALL_HANDS"))
	if not all.is_empty():
		out["options"].append(all)
	return out


static func seed_line(ui: Object, v: Dictionary, sow: Dictionary) -> String:
	if Words.affordable(ui.data, v, sow["good"]) < int(sow["one"]):
		return Texts.say("UI_SEED_BROKE" if seed_way(ui, v, sow)["reason"] == "" else "UI_SEED_NOTHING")
	return Texts.say("UI_LINE_SEED" if int(sow["fits"]) > 0 else "UI_LINE_SEED_NONE", {"good": "GOOD_" + str(sow["good"]).to_upper(), "fits": sow["fits"], "n": sow["empty"]})


## Korn zukaufen, und wenn dafür das Geld fehlt, erst etwas zu Geld machen: Milch, Überschuss, eine Kuh, zuletzt die
## Reserve. „reason“ sagt, wenn es nichts davon gibt.
static func seed_way(ui: Object, v: Dictionary, sow: Dictionary) -> Dictionary:
	var good: String = sow["good"]
	if Words.affordable(ui.data, v, good) >= int(sow["one"]):
		return Places.option("seed_buy", "ui_sack", Texts.say("UI_BUY_SEED", {"good": Words.good(good)}), {"list": "goods_buy", "tile": good, "count": true, "amount": sow["lack"]},
			{"hint": seed_line(ui, v, sow)})
	return sell_way(ui, v, good)


## Was sich zu Geld machen lässt, wenn es für dieses Korn nicht reicht.
static func sell_way(ui: Object, v: Dictionary, good: String) -> Dictionary:
	if int(v["me"]["stock"]["milk"]) > 0:
		return load("res://ui/pages/cows.gd").milk_option(int(v["me"]["stock"]["milk"]))
	var stock: Dictionary = v["me"]["stock"]
	var others: Array = stock.keys().filter(func(id: String) -> bool: return id != good and int(stock[id]) > 0)
	var spare: Array = others.filter(func(id: String) -> bool: return int(stock[id]) > Words.kept(ui.data, v, id))
	var cow: bool = (v["me"]["cows"] as Array).any(func(c: Dictionary) -> bool: return ui.reason_for({"type": "sell_cows", "cows": [c["id"]]}) == "")
	if spare.is_empty() and (cow or others.is_empty()):
		return Places.option("seed_cow", "ui_zins", Texts.say("UI_SELL_COW"), {"list": "sell"}, {"hint": Texts.say("UI_SEED_BROKE"), "reason": "" if cow else Texts.say("UI_SEED_NOTHING")})
	return Places.option("seed_sell", "ui_zins", Texts.say("UI_SELL"), {"list": "goods_sell", "tile": (others if spare.is_empty() else spare)[0]}, {"hint": Texts.say("UI_SEED_BROKE")})


static func _meadows(ui: Object, v: Dictionary) -> Dictionary:
	var meadows: Array = v["me"]["meadows"]
	var tall: int = tall_meadows(v).size()
	var mow: Dictionary = _mow_all(ui, v)
	return {"id": "meadows", "name": Texts.say("UI_PLACE_MEADOWS"), "look": "meadows", "pennants": {"grass": tall} if tall > 0 else {}, "quick": 0 if mow["reason"] == "" else -1,
		"line": Texts.say(("UI_LINE_TALL" if int(v["me"]["days"]) >= int(v["me"]["work"]["mow"]["next"]) else "UI_LINE_TALL_NO_DAYS") if tall > 0 else "UI_LINE_MEADOWS", {"n": tall if tall > 0 else meadows.size()}),
		"options": [mow, Places.option("look", "ui_wiese", Texts.say("UI_LOOK_EACH"), {"list": "meadows"}, {"hint": Texts.say("UI_FIELDS_SEASON_%d" % int(v["season"]))}), _sale_option("meadow_sale")]}


static func _sale_option(list: String) -> Dictionary:
	return Places.option("sale", "ui_zins", Texts.say("UI_LAND_SALE"), {"list": list}, {"hint": Texts.say("UI_LAND_WINTER")})


## Wiesen, die im Sommer noch stehen.
static func tall_meadows(v: Dictionary) -> Array:
	return (v["me"]["meadows"] as Array).filter(func(m: Dictionary) -> bool: return not m["mowed"]) if int(v["season"]) == 1 else []


static func ripe_fields(v: Dictionary) -> Array:
	return (v["me"]["fields"] as Array).filter(func(f: Dictionary) -> bool: return f["crop"] != "" and not f["harvested"]) if int(v["season"]) == 1 else []


static func crop_of_season(data: Dictionary, season: int) -> String:
	for id: String in data["crops"]:
		if int(data["crops"][id]["sow_season"]) == season:
			return id
	return ""


## Was auf dem Acker in dieser Jahreszeit dran ist: ernten oder säen. Im Winter säen, das ist dann gesperrt.
static func _work(ui: Object, v: Dictionary, i: int) -> Dictionary:
	if int(v["season"]) == 1:
		return {"type": "harvest", "field": i}
	var crop: String = crop_of_season(ui.data, v["season"])
	return {"type": "sow", "field": i, "crop": crop if crop != "" else "oats"}


static func _work_label(ui: Object, v: Dictionary, all: bool) -> String:
	if int(v["season"]) == 1:
		return Texts.say("UI_ALL_HARVEST" if all else "UI_HARVEST")
	var crop: String = crop_of_season(ui.data, v["season"])
	return Texts.say("UI_ALL_SOW" if all else "UI_SOW", {"crop": "CROP_" + crop.to_upper()}) if crop != "" else Texts.say("UI_SOW_NONE")


## Lässt weg, was auf diesem Stück Land schon getan ist oder nicht zu tun ist. Was nur an Tagen oder Saat scheitert, bleibt.
static func _open(ui: Object, moves: Array) -> Array:
	return moves.filter(func(m: Dictionary) -> bool: return not ui.key_for(m) in ["already_done", "field_taken", "field_empty"])


## Arbeitstage für so viele Felder oder Wiesen. Mit Werkzeug reicht ein Arbeitsgang für mehrere, und ein angefangener geht noch umsonst weiter.
static func _cost(v: Dictionary, kind: String, n: int) -> int:
	var w: Dictionary = v["me"]["work"][kind]
	if int(w["next"]) == 0:
		n -= 1
	return ceili(maxi(0, n) / float(w["batch"])) * int(w["days"])


## Im Herbst leer und doch keine Brache: die Felder, auf die nach Plan im Frühling Hafer kommt.
static func waiting(v: Dictionary) -> Array:
	if int(v["season"]) != 2:
		return []
	return range((v["me"]["fields"] as Array).size()).filter(func(i: int) -> bool:
		var field: Dictionary = v["me"]["fields"][i]
		return (field["crop"] == "" or field["harvested"]) and v["me"]["next_crop"][i] == "oats")


static func _work_all(ui: Object, v: Dictionary) -> Dictionary:
	var kind: String = "harvest" if int(v["season"]) == 1 else "sow"
	var moves: Array = _open(ui, range(v["me"]["fields"].size()).map(func(i: int) -> Dictionary: return _work(ui, v, i)))
	var label: String = _work_label(ui, v, true)
	var crop: String = crop_of_season(ui.data, v["season"])
	var rests: bool = false
	if kind == "sow" and crop != "":
		# „Überall“ heißt nach der Dreifelderwirtschaft: Die Brache bleibt liegen. Einzeln geht auch sie.
		var all: int = moves.size()
		moves = moves.filter(func(m: Dictionary) -> bool: return (v["me"]["sow_now"] as Array).has(m["field"]))
		rests = moves.size() < all
		if rests:
			label = Texts.say("UI_ALL_SOW_PLAN" if waiting(v).is_empty() else "UI_ALL_SOW_NOW", {"crop": "CROP_" + crop.to_upper()})
	# Reicht die Saat nur für einen Teil, sagt der Knopf, wie viele Felder wirklich gehen, auch nach den Tagen.
	var due: int = moves.size()
	var sow: Dictionary = Words.sowing(ui.data, v)
	var some: int = mini(due, int(sow.get("fits", due)))
	if some < due:
		while some > 0 and _cost(v, kind, some) > int(v["me"]["days"]):
			some -= 1
	if some > 0 and some < due:
		moves = moves.slice(0, some)
		label = Texts.say("UI_SOW_SOME", {"n": some, "all": due})
	var out: Dictionary = Places.bulk(ui, "work_all", "ui_sichel" if kind == "harvest" else "ui_acker", label, moves, _cost(v, kind, moves.size()), Texts.say("UI_BULK_HINT"))
	if rests and moves.is_empty():
		out["reason"] = Texts.say("UI_FALLOW_REST" if waiting(v).is_empty() else "UI_WAIT_SPRING")
	out["some"] = some > 0 and some < due
	return out


static func _mow_all(ui: Object, v: Dictionary) -> Dictionary:
	var moves: Array = _open(ui, range(v["me"]["meadows"].size()).map(func(i: int) -> Dictionary: return {"type": "mow", "meadow": i}))
	return Places.bulk(ui, "mow_all", "ui_fron", Texts.say("UI_ALL_MOW"), moves, _cost(v, "mow", moves.size()), Texts.say("UI_BULK_HINT"))


static func _manure_all(ui: Object, v: Dictionary) -> Dictionary:
	var moves: Array = _open(ui, range(v["me"]["fields"].size()).map(func(i: int) -> Dictionary: return {"type": "manure", "field": i}))
	# So weit der Mist reicht. Was darüber hinausgeht, gehört auch nicht in den Preis.
	moves = moves.slice(0, maxi(1, int(v["me"]["manure"]) / int(ui.data["rules"]["field"]["manure_per_field"])))
	return Places.bulk(ui, "manure_all", "ui_mist", Texts.say("UI_ALL_MANURE"), moves, _cost(v, "manure", moves.size()), Texts.say("UI_BULK_HINT"))


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	if list.begins_with("goods"):
		return load("res://ui/pages/goods.gd").tiles(ui, v, list)
	if list == "sell":
		return load("res://ui/pages/cows.gd").tiles(ui, v, list)
	if list in ["field_sale", "meadow_sale"]:
		return _sale_tiles(ui, v, list.trim_suffix("_sale"))
	return _meadow_tiles(ui, v) if list == "meadows" else _field_tiles(ui, v, list == "manure")


static func _field_tiles(ui: Object, v: Dictionary, manure: bool) -> Dictionary:
	var all: Dictionary = _manure_all(ui, v) if manure else _work_all(ui, v)
	var out: Dictionary = {"title": Texts.say("UI_PLACE_FIELDS"), "shed": [], "noun": Texts.say("UI_FIELD"), "start": 0, "tiles": [],
		"all": all.merged({} if all.get("some", false) else {"label": Texts.say("UI_ALL")}, true)}
	for i: int in (v["me"]["fields"] as Array).size():
		var field: Dictionary = v["me"]["fields"][i]
		var move: Dictionary = {"type": "manure", "field": i} if manure else _work(ui, v, i)
		out["tiles"].append(Places.tile(str(i), Texts.say("UI_FIELD_NAME", {"n": i + 1}), "plain", {"art": Map.field_art(field, v["season"]), "reason": ui.reason_for(move),
			"badge": not manure and int(v["season"]) == 1 and field["crop"] != "" and not field["harvested"],
			"rows": [["", _tile_state(ui, v, i)], ["ui_haken" if field["manured"] else "", Texts.say("UI_SOIL", {"soil": field["soil"]})] if field["sale"].is_empty() else ["", Texts.say("UI_LAND_LISTED")]],
			"details": [Texts.say("UI_FIELD_TITLE", {"n": i + 1, "state": _state(field)}) + ". " + Texts.say("UI_FIELD_SOIL", {"soil": field["soil"]}) + (", " + Texts.say("UI_FIELD_MANURED") if field["manured"] else "") + ".",
				Texts.say("UI_LATER_HINT" if waiting(v).has(i) else "UI_FALLOW_HINT") if move["type"] == "sow" and field["crop"] == "" and crop_of_season(ui.data, v["season"]) != "" and not (v["me"]["sow_now"] as Array).has(i) else _field_hint(ui.data, v, field, move)] + _sale_line(field),
			"act": Places.option("do", "", Texts.say("UI_MANURE") if manure else _work_label(ui, v, false), {"moves": [move]}, {"days": v["me"]["work"][move["type"]]["next"]})}))
	var sow: Dictionary = {} if manure else Words.sowing(ui.data, v)
	if not sow.is_empty() and sow["empty"] > sow["fits"]:
		out["note"] = seed_line(ui, v, sow)
		# Geht gar nichts zu säen, steht unter den Kacheln statt „Alle“ der Kauf.
		var way: Dictionary = seed_way(ui, v, sow)
		if way["id"] == "seed_buy" and int(sow["fits"]) == 0:
			out["all"] = way
	return out


static func _field_hint(data: Dictionary, v: Dictionary, field: Dictionary, move: Dictionary) -> String:
	match move["type"]:
		"manure":
			var rules: Dictionary = data["rules"]["field"]
			return Texts.say("UI_MANURE_HINT", {"days": v["me"]["work"]["manure"]["days"], "n": rules["manure_per_field"], "have": v["me"]["manure"], "gain": rules["manure_gain"], "soil": field["soil"]})
		"harvest":
			if field["crop"] == "" or field["harvested"]:
				return ""
			return Texts.say("UI_HARVEST_HINT", {"days": v["me"]["work"]["harvest"]["days"], "n": Words.yields(data, field["crop"], field["soil"])[v["harvest_grade"]], "good": "CROP_" + str(field["crop"]).to_upper()})
	var c: Dictionary = data["crops"][move["crop"]]
	var y: Array = Words.yields(data, move["crop"], field["soil"])
	return Texts.say("UI_SOW_HINT", {"days": v["me"]["work"]["sow"]["days"], "seed": v["me"]["seed"][move["crop"]], "good": "GOOD_" + str(c["good"]).to_upper(), "low": y[0], "mid": y[1], "high": y[2]})


static func _meadow_tiles(ui: Object, v: Dictionary) -> Dictionary:
	var rules: Dictionary = ui.data["rules"]
	var hay: int = int(rules["field"]["hay_per_meadow"]) * int(ui.data["weather_by_id"][v["weather"]].get("hay_percent", 100)) / 100
	var out: Dictionary = {"title": Texts.say("UI_PLACE_MEADOWS"), "shed": [], "noun": Texts.say("UI_MEADOW"), "start": 0, "tiles": [], "all": _mow_all(ui, v).merged({"label": Texts.say("UI_ALL")}, true)}
	for i: int in (v["me"]["meadows"] as Array).size():
		var mowed: bool = v["me"]["meadows"][i]["mowed"]
		var move: Dictionary = {"type": "mow", "meadow": i}
		out["tiles"].append(Places.tile(str(i), Texts.say("UI_MEADOW_TITLE", {"n": i + 1}), "plain", {"art": Map.meadow_art(v["me"]["meadows"][i], v["season"]), "reason": ui.reason_for(move),
			"badge": int(v["season"]) == 1 and not mowed, "rows": [["", Texts.say("UI_MEADOW_DONE" if mowed else "UI_MEADOW_OPEN")]] + ([] if v["me"]["meadows"][i]["sale"].is_empty() else [["", Texts.say("UI_LAND_LISTED")]]),
			"details": [Texts.say("UI_MOW_HINT", {"days": v["me"]["work"]["mow"]["days"], "n": hay})] + _sale_line(v["me"]["meadows"][i]),
			"act": Places.option("do", "", Texts.say("UI_MOW"), {"moves": [move]}, {"days": v["me"]["work"]["mow"]["next"]})}))
	return out


static func _sale_line(plot: Dictionary) -> Array:
	return [] if plot["sale"].is_empty() else [Texts.say("UI_COW_LISTED", {"money": plot["sale"]["price"], "floor": Texts.money(plot["sale"]["floor"])})]


## Eigenes Land den Nachbarn anbieten: erst der Preis, dann, wie weit man notfalls heruntergeht. Was schon angeboten ist, bekommt
## hier einen neuen Preis oder wird mit X zurückgezogen.
static func _sale_tiles(ui: Object, v: Dictionary, kind: String) -> Dictionary:
	var out: Dictionary = {"title": Texts.say("UI_LAND_SALE"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "start": 0, "tiles": [], "all": {}, "note": Texts.say("UI_LAND_WINTER")}
	var lord: String = Words.lord_price(v, kind, "full_price")
	var least: int = (int(v["land"][kind]["sale_min"]) + 11) / 12 * 12
	var plots: Array = v["me"][kind + "s"]
	for i: int in plots.size():
		var plot: Dictionary = plots[i]
		var id: int = plot["id"]
		var listed: bool = not plot["sale"].is_empty()
		var about: Array = [Texts.say("UI_LAND_ALL_GOES")]
		var tile: Dictionary = Places.tile(str(id), Texts.say("UI_FIELD_NAME" if kind == "field" else "UI_MEADOW_TITLE", {"n": i + 1}), "plain", {"rows": [["", Texts.say("UI_MEADOW_OPEN")]], "reason": ui.reason_for({"type": "list_land", "plot": id, "price": least, "floor": least})})
		if kind == "field":
			tile["art"] = Map.field_art(plot, v["season"])
			tile["rows"] = [["", _state(plot)], ["ui_haken" if plot["manured"] else "", Texts.say("UI_SOIL", {"soil": plot["soil"]})]]
			about.push_front(Texts.say("UI_FIELD_TITLE", {"n": i + 1, "state": _state(plot)}) + ". " + Texts.say("UI_FIELD_SOIL", {"soil": plot["soil"]}) + ".")
		else:
			tile["art"] = Map.meadow_art(plot, v["season"])
		tile["details"] = about + _sale_line(plot) + [lord]
		if listed:
			tile["rows"] = [["ui_k_muenze", Texts.money(plot["sale"]["price"], "SHORT")], ["", Texts.say("UI_LAND_LISTED")]]
			tile["second"] = Places.option("unlist", "", Texts.say("UI_LAND_UNLIST"), {"moves": [{"type": "unlist_land", "plot": id}]})
		tile["act"] = Places.option("list", "", Texts.say("UI_LAND_REPRICE" if listed else "UI_OFFER"), {})
		tile["act"]["count"] = _asking(id, least, int(ui.data["rules"]["cow_trade"]["price_max"]) / 12 * 12, lord, int(plot["sale"].get("price", v["land"][kind]["full_price"])))
		out["tiles"].append(tile)
	return out


## Vorgeschlagen (first) ist, was der Lehnsherr heute ohne Gunst verlangt, oder der bisherige Preis.
static func _asking(id: int, least: int, most: int, lord: String, first: int) -> Dictionary:
	var floor_: Callable = func(price: int) -> Dictionary:
		return {"least": least, "most": price, "start": clampi(price * 9 / 10 / 12 * 12, least, price), "step": 12, "money": true, "unit": "", "label": Texts.say("UI_OFFER"), "said": true, "no_most": true,
			"move": func(n: int) -> Dictionary: return {"type": "list_land", "plot": id, "price": price, "floor": n},
			"preview": func(n: int) -> Array: return [Texts.money(n, "SHORT"), Texts.say("UI_LAND_FLOOR")]}
	return {"least": least, "most": most, "start": clampi(first / 12 * 12, least, most), "step": 12, "money": true, "unit": "", "label": Texts.say("UI_OWN_NEXT"), "next": floor_, "said": true, "no_most": true,
		"preview": func(n: int) -> Array: return [Texts.money(n, "SHORT"), lord]}


## Auf der Kachel: Beim leeren Feld in der Saatzeit, was die Drehung darauf vorsieht, dieselbe Unterscheidung wie im Schild.
static func _tile_state(ui: Object, v: Dictionary, i: int) -> String:
	var field: Dictionary = v["me"]["fields"][i]
	var crop: String = crop_of_season(ui.data, v["season"])
	if field["crop"] != "" or crop == "":
		return _state(field)
	if (v["me"]["sow_now"] as Array).has(i):
		return Texts.say("UI_FIELD_FOR", {"crop": "CROP_" + crop.to_upper()})
	if waiting(v).has(i):
		return Texts.say("UI_FIELD_FOR", {"crop": "CROP_OATS"})
	return Texts.say("UI_FIELD_REST")


static func _state(field: Dictionary) -> String:
	if field["crop"] == "":
		return Texts.say("UI_FIELD_EMPTY")
	return Texts.say("UI_FIELD_HARVESTED" if field["harvested"] else "UI_FIELD_CROP", {"crop": "CROP_" + str(field["crop"]).to_upper()})
