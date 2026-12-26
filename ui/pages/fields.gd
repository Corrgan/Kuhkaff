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
		Places.option("each", "ui_mist", Texts.say("UI_MANURE_EACH"), {"list": "manure"}, {"hint": Texts.say("UI_LINE_MANURE", {"n": v["me"]["manure"]})})]}
	# Reicht die Saat nicht, steht statt „Mist fahren“ (das geht auch am Misthaufen) der Weg zum Korn hier.
	if short:
		out["options"][2] = _seed_way(ui, v, sow)
	var all: Dictionary = Places.master(ui, v, "all_hands", {}, Texts.say("UI_ALL_HANDS"))
	if not all.is_empty():
		out["options"].append(all)
	return out


static func seed_line(ui: Object, v: Dictionary, sow: Dictionary) -> String:
	if Words.affordable(ui.data, v, sow["good"]) < int(sow["one"]):
		return Texts.say("UI_SEED_BROKE")
	return Texts.say("UI_LINE_SEED", {"fits": sow["fits"], "n": sow["empty"]})


## Korn zukaufen, und wenn dafür das Geld fehlt, erst Milch oder eine Kuh zu Geld machen.
static func _seed_way(ui: Object, v: Dictionary, sow: Dictionary) -> Dictionary:
	var good: String = sow["good"]
	if Words.affordable(ui.data, v, good) >= int(sow["one"]):
		return Places.option("seed_buy", "ui_sack", Texts.say("UI_BUY_SEED", {"good": Words.good(good)}), {"list": "goods_buy", "tile": good, "count": true, "amount": sow["lack"]},
			{"hint": Texts.say("UI_LINE_SEED", {"fits": sow["fits"], "n": sow["empty"]})})
	if int(v["me"]["stock"]["milk"]) > 0:
		return load("res://ui/pages/cows.gd").milk_option(int(v["me"]["stock"]["milk"]))
	return Places.option("seed_cow", "ui_zins", Texts.say("UI_SELL_COW"), {"list": "sell"}, {"hint": Texts.say("UI_SEED_BROKE"),
		"reason": "" if not (v["me"]["cows"] as Array).is_empty() else Texts.reason("no_money")})


static func _meadows(ui: Object, v: Dictionary) -> Dictionary:
	var meadows: Array = v["me"]["meadows"]
	var tall: int = tall_meadows(v).size()
	var mow: Dictionary = _mow_all(ui, v)
	return {"id": "meadows", "name": Texts.say("UI_PLACE_MEADOWS"), "look": "meadows", "pennants": {"grass": tall} if tall > 0 else {}, "quick": 0 if mow["reason"] == "" else -1,
		"line": Texts.say(("UI_LINE_TALL" if int(v["me"]["days"]) >= int(v["me"]["work"]["mow"]["next"]) else "UI_LINE_TALL_NO_DAYS") if tall > 0 else "UI_LINE_MEADOWS", {"n": tall if tall > 0 else meadows.size()}),
		"options": [mow, Places.option("look", "ui_wiese", Texts.say("UI_LOOK_EACH"), {"list": "meadows"}, {"hint": Texts.say("UI_FIELDS_SEASON_%d" % int(v["season"]))})]}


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
	var out: Dictionary = Places.bulk(ui, "work_all", "ui_sichel" if kind == "harvest" else "ui_acker", label, moves, _cost(v, kind, moves.size()), Texts.say("UI_BULK_HINT"))
	if rests and moves.is_empty():
		out["reason"] = Texts.say("UI_FALLOW_REST" if waiting(v).is_empty() else "UI_WAIT_SPRING")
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
	return _meadow_tiles(ui, v) if list == "meadows" else _field_tiles(ui, v, list == "manure")


static func _field_tiles(ui: Object, v: Dictionary, manure: bool) -> Dictionary:
	var out: Dictionary = {"title": Texts.say("UI_PLACE_FIELDS"), "shed": [], "noun": Texts.say("UI_FIELD"), "start": 0, "tiles": [],
		"all": (_manure_all(ui, v) if manure else _work_all(ui, v)).merged({"label": Texts.say("UI_ALL")}, true)}
	for i: int in (v["me"]["fields"] as Array).size():
		var field: Dictionary = v["me"]["fields"][i]
		var move: Dictionary = {"type": "manure", "field": i} if manure else _work(ui, v, i)
		out["tiles"].append(Places.tile(str(i), Texts.say("UI_FIELD_NAME", {"n": i + 1}), "plain", {"art": Map.field_art(field, v["season"]), "reason": ui.reason_for(move),
			"badge": not manure and int(v["season"]) == 1 and field["crop"] != "" and not field["harvested"],
			"rows": [["", _tile_state(ui, v, i)], ["ui_haken" if field["manured"] else "", Texts.say("UI_SOIL", {"soil": field["soil"]})]],
			"details": [Texts.say("UI_FIELD_TITLE", {"n": i + 1, "state": _state(field)}) + ". " + Texts.say("UI_FIELD_SOIL", {"soil": field["soil"]}) + (", " + Texts.say("UI_FIELD_MANURED") if field["manured"] else "") + ".",
				Texts.say("UI_LATER_HINT" if waiting(v).has(i) else "UI_FALLOW_HINT") if move["type"] == "sow" and field["crop"] == "" and crop_of_season(ui.data, v["season"]) != "" and not (v["me"]["sow_now"] as Array).has(i) else _field_hint(ui.data, v, field, move)],
			"act": Places.option("do", "", Texts.say("UI_MANURE") if manure else _work_label(ui, v, false), {"moves": [move]}, {"days": v["me"]["work"][move["type"]]["next"]})}))
	var sow: Dictionary = {} if manure else Words.sowing(ui.data, v)
	if not sow.is_empty() and sow["empty"] > sow["fits"]:
		out["note"] = seed_line(ui, v, sow)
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
			"badge": int(v["season"]) == 1 and not mowed, "rows": [["", Texts.say("UI_MEADOW_DONE" if mowed else "UI_MEADOW_OPEN")]], "details": [Texts.say("UI_MOW_HINT", {"days": v["me"]["work"]["mow"]["days"], "n": hay})],
			"act": Places.option("do", "", Texts.say("UI_MOW"), {"moves": [move]}, {"days": v["me"]["work"]["mow"]["next"]})}))
	return out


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
