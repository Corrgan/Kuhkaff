extends RefCounted
## Krug in der Stadt: die Anzeigen (Partnersuche) und das Umlernen.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")
const Words := preload("res://ui/words.gd")

const CARD := Vector2(62, 108)
const FACES: Dictionary = {true: ["elske", "levke", "wobke"], false: ["fiete", "onno", "hauke"]}
## Zusätze zum Antrag: [Kennung, Symbol, Wort].
const EXTRAS: Array = [["present", "ui_zeichen_strauss", "UI_PRESENT"], ["dance", "ui_zeichen_geige", "UI_DANCE"], ["brag", "ui_zeichen_hof", "UI_BRAG"]]


## Wie jemand aus den Anzeigen aussieht. Gilt auch nach der Hochzeit.
static func face(person: Dictionary) -> String:
	return FACES[bool(person["female"])][int(person["look"]) % 3]


static func places(_ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var family: Dictionary = me["family"]
	var relearn: Dictionary = me["talents"]["relearn"]
	var married: bool = not (family["partner"] as Dictionary).is_empty()
	var why: String = Texts.reason("already_married") if married else Texts.say("UI_NO_SUITORS") if (family["suitors"] as Array).is_empty() else ""
	var line: String = Texts.say("UI_LINE_TAKEN", {"name": family["partner"]["name"]}) if married else Texts.say("UI_LINE_SUITORS", {"n": family["suitors"].size()})
	return [{"id": "tavern", "name": Texts.say("UI_PLACE_TAVERN"), "line": line, "quick": 0 if why == "" and not family["asked"] else -1, "options": [
		Places.option("suitors", "ui_m_herz", Texts.say("UI_ADS"), {"list": "suitors"}, {"reason": why, "hint": Texts.say("UI_ADS_HINT")}),
		Places.option("relearn", "ui_freipunkt", Texts.say("UI_RELEARN"), {"list": "relearn"}, {"reason": "" if relearn["reason"] == "" else Texts.reason(relearn["reason"]),
			"price": Texts.money(relearn["price"], "SHORT"), "hint": Texts.say("UI_RELEARN_HINT")})]}]


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	var family: Dictionary = v["me"]["family"]
	var out: Dictionary = {"title": Texts.say("UI_PLACE_TAVERN"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "banner": "ui_titel_krug", "wide": 212.0}
	if list == "relearn":
		var move: Dictionary = {"type": "relearn"}
		var price: int = v["me"]["talents"]["relearn"]["price"]
		out["tiles"] = [Places.tile("relearn", Texts.say("UI_RELEARN"), "plain", {"symbol": "ui_freipunkt", "rows": [["ui_k_muenze", Texts.money(price, "SHORT")]],
			"details": [Texts.say("UI_RELEARN_HINT")], "reason": ui.reason_for(move), "act": Places.option("relearn", "", Texts.say("UI_DO_RELEARN"), {"moves": [move]})})]
		return out
	out["size"] = CARD
	out["tiles"] = family["suitors"].map(func(s: Dictionary) -> Dictionary:
		var id: int = s["id"]
		return Places.tile(str(id), s["name"], "suitor", {"art": "ui_mensch_" + face(s), "gives": _dowry(s["dowry"]), "percent": s["choices"][0]["percent"],
			"details": [_brings(s)], "reason": Texts.reason("already_asked") if family["asked"] else "",
			"act": {"label": Texts.say("UI_DO_PICK"), "reason": "", "days": 0, "deal": ["tavern", id]}}))
	return out


## Was dieser Partner mitbringt, als Satz. Ist beim Lehnsherrn kein Acker frei, gibt es dafür Geld.
static func _brings(s: Dictionary) -> String:
	return Texts.say("SUITOR_ACRE_PAID" if s["kind"] == "acre" and int(s["dowry"]["fields"]) == 0 else "SUITOR_" + str(s["kind"]).to_upper())


## Was jemand mitbringt, in höchstens zwei Zeilen: erst Land und Vieh, dann das Geld.
static func _dowry(d: Dictionary) -> Array:
	var things: Array = []
	for part: Array in [["fields", "UI_ACRES", "UI_ACRES_ONE"], ["cows", "UI_COWS", "UI_COWS_ONE"], ["calves", "UI_CALVES", "UI_CALVES_ONE"]]:
		if int(d[part[0]]) > 0:
			things.append(Texts.say(part[2] if int(d[part[0]]) == 1 else part[1], {"n": d[part[0]]}))
	var out: Array = [] if things.is_empty() else [", ".join(things)]
	if int(d["money"]) > 0:
		out.append(Texts.money(d["money"], "SHORT"))
	return out if not out.is_empty() else [Texts.say("UI_HARDWORKING")]


## Das Blatt zum Antrag. on = was dazukommen soll. {} = die Person ist nicht mehr zu haben.
static func deal(ui: Object, v: Dictionary, id: int, _pick: int, on: Dictionary) -> Dictionary:
	var family: Dictionary = v["me"]["family"]
	var rules: Dictionary = ui.data["rules"]["family"]
	var found: Array = family["suitors"].filter(func(s: Dictionary) -> bool: return int(s["id"]) == id)
	if found.is_empty() or family["asked"]:
		return {}
	var s: Dictionary = found[0]
	var mask: int = 0
	for i: int in EXTRAS.size():
		mask |= (1 << i) if on.get(EXTRAS[i][0], false) else 0
	var choice: Dictionary = s["choices"][mask]
	# Der Grundwert ist hier die Mitgift: Je mehr jemand mitbringt, desto schwerer.
	var facts: Array = choice["parts"].map(func(part: Dictionary) -> Array:
		return [Texts.say("UI_DOWRY_CHANCE"), "%d %%" % int(part["value"])] if part["source"] == "base" else [Words.influence(part), "%+d" % int(part["value"])])
	var move: Dictionary = {"type": "propose", "suitor": id, "present": on.get("present", false), "dance": on.get("dance", false), "brag": on.get("brag", false)}
	var rows: Array = [{"id": "ask", "icon": "ui_zeichen_ring", "title": Texts.say("UI_PROPOSE"), "sub": Texts.say("UI_PROPOSE_COST", {"n": rules["rejected_reputation"]}), "right": "",
		"reason": ui.reason_for(move), "move": move}]
	var costs: Array = [[Texts.money(rules["present_price"], "SHORT"), rules["present_value"]], [Texts.say("DAYS_MANY", {"n": rules["dance_days"]}), rules["dance_value"]], ["", rules["brag_value"]]]
	for i: int in EXTRAS.size():
		var set_: bool = mask & (1 << i) != 0
		rows.append({"id": EXTRAS[i][0], "icon": EXTRAS[i][1], "title": Texts.say(EXTRAS[i][2]), "sub": "+%d %%" % int(costs[i][1]), "right": costs[i][0],
			"reason": "" if set_ or s["choices"][mask | (1 << i)]["reason"] == "" else Texts.reason(s["choices"][mask | (1 << i)]["reason"]), "toggle": EXTRAS[i][0]})
	var warning: Array = [Texts.say("UI_BRAG_RISK", {"n": rules["brag_found_percent"] / 10}), Texts.say("UI_BRAG_LOSS", {"n": rules["brag_reputation"]})]
	return {"face": "ui_gross_" + face(s), "name": s["name"], "sub": ", ".join(_dowry(s["dowry"])), "facts": facts, "chance": choice["percent"], "rows": rows,
		"warning": warning, "extra": {}, "go": Texts.say("UI_DO_ASK_HAND"), "details": [_brings(s)]}
