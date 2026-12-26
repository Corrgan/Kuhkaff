extends RefCounted
## Kontor: drei Aushänge, darunter die angenommenen Aufträge.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")
const Goods := preload("res://ui/pages/goods.gd")

const TILE := Vector2(62, 96)


static func places(ui: Object, v: Dictionary) -> Array:
	var o: Dictionary = v["office"]
	var options: Array = [Places.option("board", "ui_kontor", Texts.say("UI_BOARD"), {"list": "board"}, {"hint": Texts.say("UI_BOARD_HINT", {"n": o["held_max"]})})]
	var moves: Array = _deliveries(ui, o)
	var quick: int = 0
	if not (o["held"] as Array).is_empty():
		options.append(Places.bulk(ui, "deliver_all", "ui_sack", Texts.say("UI_DELIVER"), moves, 0, Texts.say("UI_DELIVER_HINT")))
		if moves.is_empty():
			options[1]["reason"] = Texts.reason("no_stock")
		else:
			quick = 1
	var line: String = Texts.say("UI_LINE_OFFICE", {"n": o["notices"].size(), "held": o["held"].size()})
	return [{"id": "office", "name": Texts.say("UI_PLACE_OFFICE"), "line": line, "quick": quick, "look": "", "options": options, "pennants": {}}]


## Alles, was von den angenommenen Aufträgen jetzt gleich hin kann.
static func _deliveries(ui: Object, o: Dictionary) -> Array:
	var moves: Array = []
	for c: Dictionary in o["held"]:
		if int(c["qty_max"]) <= 0:
			continue
		var move: Dictionary = _deliver(c, c["qty_max"], (c["cows"] as Array)[0] if c["good"] == "cattle" else 0)
		if ui.key_for(move) == "":
			moves.append(move)
	return moves


static func _deliver(c: Dictionary, qty: int, cow: int) -> Dictionary:
	return {"type": "deliver", "contract": c["id"], "qty": qty, "cow": cow}


static func tiles(ui: Object, v: Dictionary, _list: String) -> Dictionary:
	var o: Dictionary = v["office"]
	var notices: Array = o["notices"].map(_notice.bind(ui, v))
	var slots: int = notices.size()
	var held: Array = o["held"].map(_held.bind(ui, v))
	while held.size() < int(o["held_max"]):
		held.append(Places.tile("free%d" % held.size(), Texts.say("UI_FREE"), "held", {"details": [Texts.say("UI_FREE_HINT")]}))
	var start: int = 0
	for i: int in slots:
		if notices[i]["reason"] == "":
			start = i
			break
	var out: Dictionary = {"title": Texts.say("UI_PLACE_OFFICE"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": start, "tiles": notices + held, "slots": slots,
		"size": TILE, "gap": 5, "wide": 212.0, "banner": "ui_titel_kontor"}
	if not _deliveries(ui, o).is_empty():
		out["all"] = Places.bulk(ui, "deliver_all", "ui_sack", Texts.say("UI_DELIVER_ALL"), _deliveries(ui, o), 0, "")
	return out


static func _what(c: Dictionary) -> String:
	return Texts.say("UI_COW_WANTED") if c["good"] == "cattle" else Words.good(c["good"])


static func _due(v: Dictionary, c: Dictionary) -> String:
	return Texts.say("UI_DUE_NOW_%d" % int(v["season"])) if int(c["due_in"]) == 0 else Texts.say("UI_DUE_%d" % ((int(v["season"]) + int(c["due_in"])) % 4))


static func _notice(c: Dictionary, ui: Object, v: Dictionary) -> Dictionary:
	var move: Dictionary = {"type": "take_contract", "contract": c["id"]}
	var out: Dictionary = Places.tile("c%d" % int(c["id"]), _what(c), "note", {"contract": c, "due": _due(v, c), "reason": ui.reason_for(move), "details": _about(c, v)})
	out["act"] = Places.option("take", "", Texts.say("UI_TAKE"), {"moves": [move]})
	return out


static func _about(c: Dictionary, v: Dictionary) -> Array:
	var out: Array = [Texts.say(c["text"]["key"], c["text"]["args"]), Texts.say("UI_TODAY", {"money": c["day_value"]})]
	if int(c["owner"]) >= 0:
		out.append(Texts.say("UI_SELLER", {"name": v["farms"][c["owner"]]["name"]}))
	if not c["counts"]:
		out.append(Texts.say("UI_NO_HONOR"))
	return out


static func _held(c: Dictionary, ui: Object, v: Dictionary) -> Dictionary:
	var out: Dictionary = Places.tile("c%d" % int(c["id"]), _what(c), "held", {"contract": c, "due": _due(v, c), "details": _about(c, v) + [Texts.say("UI_OPEN_REST", {"n": c["open"]})]})
	var cows: Array = c["cows"]
	var most: int = c["qty_max"]
	if most <= 0:
		out["reason"] = Texts.reason("no_stock") if c["good"] != "cattle" else Texts.reason("no_such_cow")
		return out
	if c["good"] == "cattle":
		if cows.size() == 1:
			out["act"] = Places.option("deliver", "", Texts.say("UI_DELIVER"), {"moves": [_deliver(c, 1, cows[0])]})
		else:
			var names: Dictionary = {}
			for cow: Dictionary in v["me"]["cows"]:
				names[int(cow["id"])] = cow["name"]
			out["act"] = {"label": Texts.say("UI_DELIVER"), "reason": "", "days": 0, "pick": cows.slice(0, 4).map(func(id: int) -> Dictionary:
				return Places.option("cow%d" % id, "ui_stall", names[id], {"moves": [_deliver(c, 1, id)]}))}
		return out
	out["act"] = Places.option("deliver", "", Texts.say("UI_DELIVER"), {})
	out["act"]["count"] = {"least": 1, "most": most, "start": most, "unit": Words.unit(c["good"]),
		"move": func(n: int) -> Dictionary: return _deliver(c, n, 0),
		"preview": func(n: int) -> Array: return [Words.good(c["good"]), Texts.say("UI_STILL_OPEN", {"n": int(c["open"]) - n})]}
	return out
