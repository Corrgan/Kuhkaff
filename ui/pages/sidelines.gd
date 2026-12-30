extends RefCounted
## Nebenbei: drei Plätze auf dem Hof und das Fenster mit den sieben Sachen.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")
const Map := preload("res://ui/map.gd")

const TILE := Vector2(56, 86)


## Jede Sache auf dem Hof ist ein Platz, dazu der erste freie.
static func places(_ui: Object, v: Dictionary) -> Array:
	var side: Dictionary = v["me"]["sidelines"]
	var at: Dictionary = {}
	for offer: Dictionary in side["offers"]:
		if offer["owned"]:
			at[int(offer["place"])] = offer
	var out: Array = []
	var free: bool = false
	for i: int in int(side["slots"]):
		if at.has(i + 1):
			var id: String = at[i + 1]["id"]
			out.append({"voice": ["huhn", "huhn_2"] if id == "henhouse" else [], "legs": id == "horse", "id": "side%d" % i, "name": _name(id), "line": _line(at[i + 1], v), "quick": -1, "look": "", "pennants": {},
				"options": [Places.option("clear", "ui_mist", Texts.say("UI_SIDE_CLEAR"), {"list": "clear_" + id}, {"hint": Texts.say("UI_SIDE_CLEAR_HINT")})]})
		elif not free:
			free = true
			out.append({"id": "side%d" % i, "name": Texts.say("UI_SIDE_FREE"), "line": Texts.say("UI_SIDE_COUNT", {"n": int(side["slots"]) - int(side["free"]), "max": side["slots"]}),
				"quick": 0, "look": "", "pennants": {}, "options": [option(v)]})
	return out


## Der Punkt, der das Fenster öffnet. Er steht auch im Haupthaus.
static func option(v: Dictionary) -> Dictionary:
	var side: Dictionary = v["me"]["sidelines"]
	return Places.option("sidelines", "ui_mist", Texts.say("UI_SIDELINES"), {"list": "sidelines"},
		{"hint": Texts.say("UI_SIDE_COUNT", {"n": int(side["slots"]) - int(side["free"]), "max": side["slots"]})})


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	var side: Dictionary = v["me"]["sidelines"]
	if list.begins_with("clear_"):
		return _clear(ui, side, list.trim_prefix("clear_"))
	return {"title": Texts.say("UI_SIDELINES"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "banner": "ui_titel_nebenbei",
		"tiles": side["offers"].map(_thing.bind(ui)), "size": TILE, "gap": 4, "wide": 268.0, "note": "",
		"taken": [int(side["slots"]) - int(side["free"]), int(side["slots"])]}


static func _clear(ui: Object, side: Dictionary, id: String) -> Dictionary:
	var move: Dictionary = {"type": "clear_sideline", "sideline": id}
	var there: Array = side["offers"].filter(func(o: Dictionary) -> bool: return o["id"] == id and o["owned"])
	return {"title": _name(id), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0,
		"tiles": there.map(func(_o: Dictionary) -> Dictionary: return Places.tile("clear", Texts.say("UI_SIDE_CLEAR"), "plain",
			{"symbol": "ui_mist", "rows": [["", Texts.say("UI_SIDE_NO_MONEY_1")], ["", Texts.say("UI_SIDE_NO_MONEY_2")]], "details": [Texts.say("UI_SIDE_CLEAR_HINT")],
			"reason": ui.reason_for(move), "act": Places.option("clear", "", Texts.say("UI_SIDE_CLEAR"), {"moves": [move]})}))}


static func _thing(o: Dictionary, ui: Object) -> Dictionary:
	var id: String = o["id"]
	var move: Dictionary = {"type": "buy_sideline", "sideline": id}
	if id == "horse":
		var costs: String = Texts.say("UI_SIDE_NOTE_HORSE", {"money_text": Texts.money(o["upkeep"], "SHORT"), "days": o["days_off"]})
		return Places.tile(id, _name(id), "side", {"art": Map.HORSE, "costs": [["ui_k_muenze", Texts.money(-int(o["upkeep"]), "SHORT")], ["ui_k_tag", "-%d" % int(o["days_off"])]],
			"price": Texts.money(o["price"], "SHORT"), "owned": o["owned"], "locked": false, "note": costs, "details": [costs], "reason": ui.reason_for(move), "act": Places.option(id, "", Texts.say("UI_BUY"), {"moves": [move]})})
	var locked: bool = o["reason"] == "mudder_busy"
	var grain: int = o["grain"].max()
	var income: int = o["income"].max()
	var effect: Array = ["ui_k_muenze", Texts.money(income, "SHORT")]
	if grain > 0:
		effect = ["ui_k_roggen", Texts.say("UI_SIDE_SAVES", {"n": grain})]
	elif int(o["weather_high"]) > 0:
		effect = ["ui_k_muenze", Texts.say("UI_SIDE_RANGE", {"low": int(o["weather_low"]) / 12, "high": Texts.money(o["weather_high"], "SHORT")})]
	# Welche der vier Jahreszeiten etwas bringen. Nach Wetter zahlt nur der Sommer.
	var seasons: Array = range(4).map(func(s: int) -> bool: return int(o["income"][s]) > 0 or int(o["grain"][s]) > 0 or (s == 1 and int(o["weather_high"]) > 0))
	var note: String = Texts.say("UI_SIDE_NOTE_" + id.to_upper(), {"n": grain, "money": int(o["bonus"]), "years": int(o["after_rounds"]) / 4, "money_text": Texts.money(income, "SHORT")})
	var picture: String = "ui_neben_" + Map.picture_of(id) + ("_zu" if locked else "")
	return Places.tile(id, _name(id), "side", {"art": picture, "effect": effect, "seasons": seasons, "price": Texts.money(o["price"], "SHORT"), "owned": o["owned"], "locked": locked,
		"note": note, "details": [note], "reason": ui.reason_for(move), "act": Places.option(id, "", Texts.say("UI_BUY"), {"moves": [move]})})


static func _name(id: String) -> String:
	return Texts.say("SIDELINE_" + id.to_upper())


## Der Satz am Schild: was die Sache einbringt oder kostet, mit den Zahlen aus der Sicht. Steht der Baumgarten daneben, zählt der Zuschlag der Bienen mit.
static func _line(o: Dictionary, v: Dictionary) -> String:
	var income: String = Texts.money(o["income"].max(), "SHORT")
	if int(o["ripe_in"]) > 0:
		return Texts.say("UI_SIDE_RIPE_IN", {"n": o["ripe_in"], "money_text": income})
	var more: int = int(o["bonus"]) if v["me"]["sidelines"]["offers"].any(func(other: Dictionary) -> bool: return other["id"] == o["bonus_with"] and other["owned"]) else 0
	var args: Dictionary = {"money_text": income, "n": o["grain"].max(), "cost_text": Texts.money(o["upkeep"], "SHORT"), "off": o["days_off"],
		"low": (int(o["weather_low"]) + more) / 12, "high": Texts.money(int(o["weather_high"]) + more, "SHORT")}
	return Texts.say("UI_SIDE_LINE_" + str(o["id"]).to_upper(), args)
