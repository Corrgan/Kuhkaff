extends RefCounted
## Kontor: drei Aushänge, darunter die angenommenen Aufträge.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")

const TILE := Vector2(62, 96)


static func places(ui: Object, v: Dictionary) -> Array:
	var o: Dictionary = v["office"]
	var options: Array = [Places.option("board", "ui_kontor", Texts.say("UI_BOARD"), {"list": "board"}, {"hint": Texts.say("UI_BOARD_HINT", {"n": o["held_max"]})})]
	var moves: Array = _deliveries(ui, v)
	var quick: int = 0
	if (o["held"] as Array).any(func(c: Dictionary) -> bool: return c["good"] != "cattle"):
		var left: Dictionary = (v["me"]["stock"] as Dictionary).duplicate()
		for move: Dictionary in moves:
			for c: Dictionary in o["held"]:
				if c["id"] == move["contract"]:
					left[c["good"]] -= int(move["qty"])
		var into: bool = left.keys().any(func(id: String) -> bool: return left[id] < mini(int(v["me"]["stock"][id]), Words.kept(ui.data, v, id)))
		options.append(Places.bulk(ui, "deliver_all", "ui_sack", Texts.say("UI_DELIVER"), moves, 0, Texts.say("UI_DELIVER_INTO" if into else "UI_DELIVER_HINT")))
		if moves.is_empty():
			options[1]["reason"] = Texts.reason("no_stock")
		else:
			quick = 1
	if multiplayer(v):
		options.append(_own_option(ui, v))
	var line: String = Texts.say("UI_LINE_OFFICE_ONE" if o["notices"].size() == 1 else "UI_LINE_OFFICE", {"n": o["notices"].size(), "held": o["held"].size()})
	return [{"id": "office", "name": Texts.say("UI_PLACE_OFFICE"), "line": line, "quick": quick, "look": "", "options": options, "pennants": {}}]


## Alle Waren, die jetzt gleich hin können. Jeder Auftrag bekommt, was die früheren übrig lassen. Kühe gehen nie mit:
## Die liefert man an ihrem Zettel, mit Namen.
static func _deliveries(ui: Object, v: Dictionary) -> Array:
	var moves: Array = []
	var left: Dictionary = (v["me"]["stock"] as Dictionary).duplicate()
	for c: Dictionary in v["office"]["held"]:
		if c["good"] == "cattle":
			continue
		var qty: int = mini(int(c["qty_max"]), int(left[c["good"]]))
		if qty <= 0:
			continue
		var move: Dictionary = _deliver(c, qty, 0)
		if ui.key_for(move) == "":
			moves.append(move)
			left[c["good"]] -= qty
	return moves


static func _deliver(c: Dictionary, qty: int, cow: int) -> Dictionary:
	return {"type": "deliver", "contract": c["id"], "qty": qty, "cow": cow}


## Eigene Zettel gibt es nur, wenn an einem Gerät mehrere Menschen spielen.
static func multiplayer(v: Dictionary) -> bool:
	return (v["farms"] as Array).filter(func(f: Dictionary) -> bool: return f["control"] == "human" and f["alive"]).size() > 1


## Aushängen oder, wenn schon einer hängt, wieder abnehmen.
static func _own_option(ui: Object, v: Dictionary) -> Dictionary:
	var own: Dictionary = v["office"]["own"]
	if own.is_empty():
		return Places.option("own", "ui_kontor", Texts.say("UI_OWN"), {"list": "own"}, {"hint": Texts.say("UI_OWN_HINT")})
	var move: Dictionary = {"type": "withdraw_contract"}
	return Places.option("withdraw", "ui_kontor", Texts.say("UI_OWN_DOWN"), {"moves": [move]},
		{"reason": ui.reason_for(move), "hint": Texts.say("UI_OWN_DOWN_HINT", {"what": _what(own), "n": own["qty"], "unit": Words.unit(own["good"], own["qty"]), "money": int(own["price"])})})


## Erst die Ware, dann die Menge, dann der Preis. Die Frist steht fest: so lange wie erlaubt, höchstens zwei Jahreszeiten.
static func _own_tiles(ui: Object, v: Dictionary) -> Dictionary:
	var tiles: Array = []
	var money: int = int(v["me"]["money"]) / 12 * 12
	var allowed: Dictionary = v["office"]["post"]["due_max"]
	for id: String in allowed:
		var each: int = v["market"][id]["price"]
		var due: int = clampi(int(allowed[id]), 0, 2)
		var when: String = Texts.say("UI_DUE_NOW_%d" % int(v["season"])) if due == 0 else Texts.say("UI_DUE_%d" % ((int(v["season"]) + due) % 4))
		var why: String = ui.reason_for({"type": "post_contract", "good": id, "qty": 1, "price": 12, "due_in": due})
		var per: String = Texts.say("UI_PER_" + id.to_upper())
		var today: String = Texts.say("UI_OWN_PRICE", {"money": each, "per": per, "when": when})
		var tile: Dictionary = Places.tile(id, Words.good(id), "want", {"good": id, "each": each, "per": per, "when": when, "reason": why, "details": [today, Texts.say("UI_OWN_HINT")]})
		tile["act"] = Places.option("post", "", Texts.say("UI_OWN_POST"), {})
		var price: Callable = func(n: int) -> Dictionary:
			# Vorgeschlagen ist ein Fünftel über heute, auf ganze Groschen.
			return {"least": 12, "most": maxi(12, money), "start": clampi((n * each * 6 / (5 * int(v["market"][id]["lot"])) + 11) / 12 * 12, 12, maxi(12, money)), "step": 12, "money": true, "unit": "", "label": Texts.say("UI_OWN_POST"),
				# Wofür der Preis gilt, steht in der Mengenwahl. „Alles“ gibt es nicht: Es wäre das ganze Geld.
				"said": true, "no_most": true,
				"move": func(p: int) -> Dictionary: return {"type": "post_contract", "good": id, "qty": n, "price": p, "due_in": due},
				"preview": func(p: int) -> Array: return [Texts.money(p, "SHORT"), Texts.say("UI_OWN_FOR", {"n": n, "unit": Words.unit(id, n), "what": Words.good(id), "when": when})]}
		var lot: int = v["market"][id]["lot"]
		tile["act"]["count"] = {"least": lot, "most": int(ui.data["rules"]["trade"]["max_qty"]) / lot * lot, "start": 10 if lot == 1 else lot, "step": lot, "unit": Words.unit(id), "label": Texts.say("UI_OWN_NEXT"), "next": price, "said": true, "no_most": true,
			"preview": func(n: int) -> Array: return ["%d %s" % [n, Words.unit(id, n)], today]}
		tiles.append(tile)
	return {"title": Texts.say("UI_OWN"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": tiles, "size": TILE, "gap": 5, "wide": 212.0, "banner": "ui_titel_kontor"}


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	if list == "own":
		return _own_tiles(ui, v)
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
	if notices.is_empty():
		out["blank"] = Texts.say("UI_BOARD_EMPTY")
	if not _deliveries(ui, v).is_empty():
		out["all"] = Places.bulk(ui, "deliver_all", "ui_sack", Texts.say("UI_DELIVER_ALL"), _deliveries(ui, v), 0, "")
	elif multiplayer(v) and o["own"].is_empty():
		out["all"] = Places.option("own", "", Texts.say("UI_OWN_UP"), {"list": "own"})
	return out


static func _what(c: Dictionary) -> String:
	return Texts.say("UI_COW_WANTED") if c["good"] == "cattle" else Words.good(c["good"])


static func _due(v: Dictionary, c: Dictionary) -> String:
	return Texts.say("UI_DUE_NOW_%d" % int(v["season"])) if int(c["due_in"]) == 0 else Texts.say("UI_DUE_%d" % ((int(v["season"]) + int(c["due_in"])) % 4))


static func _notice(c: Dictionary, ui: Object, v: Dictionary) -> Dictionary:
	var move: Dictionary = {"type": "take_contract", "contract": c["id"]}
	var out: Dictionary = Places.tile("c%d" % int(c["id"]), _what(c), "note", {"contract": c, "due": _due(v, c), "reason": ui.reason_for(move), "details": _about(c, v)})
	if c["good"] == "cattle":
		out["cow"] = _sample(ui, c["color"])
	out["act"] = Places.option("take", "", Texts.say("UI_TAKE"), {"moves": [move]})
	return out


## Eine Kuh in der gesuchten Farbe, von der ersten Rasse, die sie trägt.
static func _sample(ui: Object, color: String) -> Dictionary:
	for breed: Dictionary in ui.data["breeds"].values():
		if (breed["colors"] as Array).has(color):
			return {"breed": breed["id"], "color": color, "adult": true}
	return {}


static func _about(c: Dictionary, v: Dictionary) -> Array:
	var out: Array = [Texts.say(c["text"]["key"], c["text"]["args"]), Texts.say("UI_TODAY", {"money": c["day_value"]})]
	if int(c["owner"]) >= 0:
		out.append(Texts.say("UI_SELLER", {"name": v["farms"][c["owner"]]["name"]}))
	if not c["counts"]:
		out.append(Texts.say("UI_NO_HONOR"))
	return out


static func _held(c: Dictionary, ui: Object, v: Dictionary) -> Dictionary:
	var out: Dictionary = Places.tile("c%d" % int(c["id"]), _what(c), "held", {"contract": c, "due": Texts.say("SEASON_%d" % ((int(v["season"]) + int(c["due_in"])) % 4)), "details": _about(c, v) + [Texts.say("UI_OPEN_REST", {"n": c["open"]})]})
	var cows: Array = c["cows"]
	var most: int = c["qty_max"]
	if most <= 0:
		out["reason"] = Texts.reason("no_stock") if c["good"] != "cattle" else Texts.reason("no_such_cow")
		return out
	if c["good"] == "cattle":
		var names: Dictionary = {}
		for cow: Dictionary in v["me"]["cows"]:
			names[int(cow["id"])] = cow["name"]
		if cows.size() == 1:
			out["act"] = Places.option("deliver", "", Texts.say("UI_DELIVER_COW", {"name": names[int(cows[0])]}), {"moves": [_deliver(c, 1, cows[0])]})
		else:
			out["act"] = {"label": Texts.say("UI_DELIVER"), "reason": "", "days": 0, "pick": cows.map(func(id: int) -> Dictionary:
				return Places.option("cow%d" % id, "ui_stall", names[id], {"moves": [_deliver(c, 1, id)]}))}
		return out
	# Aufträge gehen auch an die Reserve. Gesperrt wird hier nichts, es steht nur dabei.
	var keep: int = Words.kept(ui.data, v, c["good"])
	if keep > 0 and int(v["me"]["stock"][c["good"]]) - most < keep:
		out["details"].insert(1, Texts.say("UI_DELIVER_RESERVE", {"what": Words.kept_said(ui.data, v, c["good"])}))
	out["act"] = Places.option("deliver", "", Texts.say("UI_DELIVER"), {})
	out["act"]["count"] = {"least": 1, "most": most, "start": most, "unit": Words.unit(c["good"]),
		"move": func(n: int) -> Dictionary: return _deliver(c, n, 0),
		"preview": func(n: int) -> Array: return [Words.good(c["good"]), Texts.say("UI_STILL_OPEN", {"n": int(c["open"]) - n})]}
	return out
