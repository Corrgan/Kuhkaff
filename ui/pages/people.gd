extends RefCounted
## Haupthaus: Leute und Lohn.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")
const Words := preload("res://ui/words.gd")
const Tavern := preload("res://ui/pages/tavern.gd")
const Sidelines := preload("res://ui/pages/sidelines.gd")
const Map := preload("res://ui/map.gd")
const Art := preload("res://ui/art.gd")

const KID := Vector2(58, 88)
const TRADE_ORDER: Array[String] = ["smith", "carpenter", "office", "official"]
## Ab welchem Preis verkauft das Kind im Kontor: heutiger Preis mit so viel Aufschlag.
const WISH_STEPS: Array[int] = [0, 20, 40]


static func places(_ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var free: int = me["talents"]["points"]
	return [{"id": "people", "name": Texts.say("UI_PLACE_PEOPLE"), "line": Texts.say("UI_LINE_PEOPLE", {"n": me["people"], "hands": me["hands"]}), "quick": 1 if free > 0 else 0, "look": "hire", "options": [
		Places.option("hire", "ui_knecht", Texts.say("UI_HIRE"), {"list": "hire"}, {"hint": Texts.say("UI_HIRE_TEXT", {"n": me["laborers"], "next": me["hands_next"]})}),
		Places.option("talents", "ui_freipunkt", Texts.say("UI_TALENTS"), {"talents": true}, {"price": Texts.say("UI_POINTS_FREE", {"n": free}) if free > 0 else "", "hint": Texts.say("UI_TALENTS_HINT", {"level": me["talents"]["level"], "into": me["talents"]["xp_into"], "next": me["talents"]["xp_next"]})}),
		Places.option("family", "ui_leute", Texts.say("UI_FAMILY"), {"list": "family"}, {"hint": Texts.say("UI_FAMILY_HINT", {"n": me["family"]["children"].size()})}),
		Sidelines.option(v)]}]


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	match list:
		"family":
			return _family(v)
		"plan":
			return _plan(ui, v)
		"wish":
			return _wish(ui, v)
	if list == "sidelines" or list.begins_with("clear_"):
		return Sidelines.tiles(ui, v, list)
	return {"title": Texts.say("UI_HIRE"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": _hire(ui, v)}


static func _deed(ui: Object, id: String, name: String, symbol: String, rows: Array, details: Array, label: String, move: Dictionary, cost: int = 0) -> Dictionary:
	return Places.tile(id, name, "plain", {"symbol": symbol, "rows": rows, "details": details, "reason": ui.reason_for(move), "act": Places.option(id, "", label, {"moves": [move]}, {"cost": cost})})


static func _hire(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var rules: Dictionary = ui.data["rules"]
	var state: String = Texts.say("UI_HIRE_TEXT", {"n": me["laborers"], "next": me["hands_next"]})
	var eat: int = (int(me["people"]) + int(me["hands"])) * int(rules["food"]["per_person"])
	return [
		_deed(ui, "hire_laborer", Texts.say("UI_LABORER"), "ui_leute", [["ui_k_muenze", Texts.money(v["day_price"], "SHORT")], ["ui_k_tag", "+%d" % int(rules["work"]["laborer_days"])]],
			[Texts.say("UI_LABORER_HINT", {"money": v["day_price"], "days": rules["work"]["laborer_days"]}), state], Texts.say("UI_FETCH"), {"type": "hire_laborer"}, v["day_price"]),
		_deed(ui, "hire_hand", Texts.say("UI_HAND"), "ui_knecht", [["ui_k_muenze", Texts.money(me["hand_wage"], "SHORT")], ["", Texts.say("UI_PER_ROUND")]],
			[Texts.say("UI_HAND_HINT", {"money": me["hand_wage"], "days": rules["work"]["hand_days"], "n": rules["food"]["per_person"]}), state], Texts.say("UI_ENGAGE"), {"type": "hire_hand"}),
		Places.tile("home", Texts.say("UI_HOME"), "plain", {"symbol": "ui_hof", "rows": [["", Texts.say("UI_HOME_PEOPLE", {"n": me["people"]})], ["", Texts.say("UI_HOME_HANDS", {"n": me["hands"]})]],
			"details": [Texts.say("UI_PEOPLE_EAT", {"n": eat})] + ([Texts.say("UI_PEOPLE_WAGE", {"money": int(me["hands"]) * int(me["hand_wage"])})] if int(me["hands"]) > 0 else [])})]


# --- Familie ----------------------------------------------------------------------------------------

## Die Großen hängen als Bilder an der Wand, nur Anzeige. Auswählen kann man die Kinder.
static func _family(v: Dictionary) -> Dictionary:
	var kids: Array = v["me"]["family"]["children"].map(_kid.bind(v))
	# Wer zu Hause ist, freut sich über das Pferd.
	for i: int in kids.size():
		kids[i]["heart"] = Map.has_horse(v) and v["me"]["family"]["children"][i]["trade"] == ""
	if kids.is_empty():
		kids = [Places.tile("none", Texts.say("UI_NO_KIDS"), "plain", {"symbol": "ui_hof", "rows": [], "details": [Texts.say("UI_NO_KIDS_HINT")]})]
	return {"title": Texts.say("UI_FAMILY"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "banner": "ui_titel_familie",
		"tiles": kids, "size": KID, "gap": 3, "wide": 276.0, "hung": _adults(v)}


static func _adults(v: Dictionary) -> Array:
	var family: Dictionary = v["me"]["family"]
	var head: Dictionary = family["head"]
	var own: Dictionary = v["farms"][v["farm"]]
	# Wer sich seine Figur ausgesucht hat, hängt auch hier. Erben und Köpfe aus alten Ständen haben ein gezeichnetes Gesicht.
	var face: String = "ui_wand_tochter" if head["female"] else "ui_wand_du" if family["lead"] == "" else "ui_wand_sohn"
	if head["chosen"]:
		face = Art.wall(own["figure"], own["shirt"], own["shirt_check"], own["look"])
	var out: Array = [{"face": face, "name": head["name"],
		"lines": [Texts.say("UI_ADULT_HEAD_1"), Texts.say("UI_ADULT_HEAD_2")]}]
	var works: Array = [Texts.say("UI_ADULT_WORKS_1"), Texts.say("UI_ADULT_WORKS_2")]
	if not (family["partner"] as Dictionary).is_empty():
		out.append({"face": "ui_wand_" + Tavern.face(family["partner"]), "name": family["partner"]["name"], "lines": works, "heart": Map.has_horse(v)})
	if family["elder"] != "":
		out.append({"face": "ui_wand_mudder", "name": family["elder"], "lines": works})
	else:
		out.append({"face": "ui_wand_mudder", "name": Texts.say("UI_MUDDER"), "lines": [Texts.say("UI_ADULT_RESTS_1"), Texts.say("UI_ADULT_RESTS_2")] if family["retired"] else [Texts.say("UI_ADULT_KNOWS_1"), Texts.say("UI_ADULT_KNOWS_2")]})
	return out


static func _trade(id: String) -> String:
	return Texts.say("TRADE_" + id.to_upper())


static func _kid(k: Dictionary, v: Dictionary) -> Dictionary:
	var lines: Array
	if k["trade"] != "":
		lines = [Texts.say("UI_KID_APPRENTICE", {"trade": _trade(k["trade"])}), Texts.say("UI_KID_LEFT", {"n": k["rounds_left"]})]
	elif k["learned"] != "":
		lines = [Texts.say("UI_KID_LEARNED"), _trade(k["learned"])]
	elif k["adult"]:
		lines = [Texts.say("UI_ADULT_WORKS_1"), Texts.say("UI_ADULT_WORKS_2")]
	else:
		var age: int = k["years"]
		lines = [Texts.say("UI_HEIR_BABY" if age == 0 else "UI_HEIR_YEAR" if age == 1 else "UI_HEIR_YEARS", {"n": age}), ""]
	var picture: String = ("ui_kind_tochter" if k["female"] else "ui_kind_sohn") if k["adult"] else ("ui_kind_maedchen" if k["female"] else "ui_kind_junge")
	var act: Dictionary = {}
	var why: String = ""
	if k["trade"] == "" and k["learned"] == "":
		# Wenn keine Lehrstelle geht und alle aus demselben Grund, steht der an der Kachel.
		var reasons: Array = k["apply"].map(func(a: Dictionary) -> String: return a["reason"])
		if reasons[0] != "" and reasons.all(func(r: String) -> bool: return r == reasons[0]) and reasons[0] != "no_money":
			why = Texts.reason(reasons[0])
		else:
			act = {"label": Texts.say("UI_DO_APPRENTICE"), "reason": "", "days": 0, "deal": ["people", k["id"]]}
	elif k["learned"] == "smith" and not (v["me"]["fields"] as Array).is_empty():
		act = Places.option("plan", "", Texts.say("UI_DO_PLAN"), {"list": "plan"})
	elif k["learned"] == "office":
		act = Places.option("wish", "", Texts.say("UI_DO_WISH"), {"list": "wish"})
	var details: Array = [Texts.say("UI_KID_GIFT_UNKNOWN") if k["gift"] == "" else Texts.say("UI_KID_GIFT", {"trade": _trade(k["gift"])})]
	if k["learned"] != "" and k["trade"] == "":
		details.append(Texts.say("UI_CHORES_" + str(k["learned"]).to_upper()))
	return Places.tile(str(k["id"]), k["name"], "kid", {"art": picture, "lines": lines, "details": details, "reason": why, "act": act})


## Lehrstelle für ein Kind: pick = gewählte Zeile, on.bribe = mit Umschlag. {} = geht nicht mehr.
static func deal(ui: Object, v: Dictionary, id: int, pick: int, on: Dictionary) -> Dictionary:
	var family: Dictionary = v["me"]["family"]
	var rules: Dictionary = ui.data["rules"]["family"]
	var found: Array = family["children"].filter(func(k: Dictionary) -> bool: return int(k["id"]) == id)
	if found.is_empty() or found[0]["trade"] != "" or found[0]["learned"] != "" or (found[0]["apply"] as Array).all(func(a: Dictionary) -> bool: return a["reason"] == "already_asked"):
		return {}
	var k: Dictionary = found[0]
	var bribe: bool = on.get("bribe", false)
	var rows: Array = []
	var chosen: Dictionary = {}
	for i: int in TRADE_ORDER.size():
		var all: Array = k["apply"].filter(func(a: Dictionary) -> bool: return a["trade"] == TRADE_ORDER[i])
		var a: Dictionary = all[0]
		var now: Dictionary = a["bribe"] if bribe else a
		var move: Dictionary = {"type": "apprentice", "child": id, "trade": a["trade"], "bribe": bribe}
		rows.append({"id": a["trade"], "icon": "ui_stelle_" + str(a["trade"]), "title": _trade(a["trade"]), "sub": Texts.say("UI_PERK_%s" % str(a["trade"]).to_upper(), _perk(ui, a["trade"])),
			"right": "%d %%" % int(now["percent"]), "reason": ui.reason_for(move), "move": move})
		if i == pick:
			chosen = now
	var facts: Array = [[Texts.say("UI_FEE"), Texts.money(family["apprentice_price"], "SHORT")], [Texts.say("UI_LASTS"), Texts.say("UI_ROUNDS", {"n": rules["apprentice_rounds"]})]]
	for part: Dictionary in chosen["parts"]:
		facts.append([Words.influence(part), "%+d" % int(part["value"])])
	var extra: Dictionary = {"id": "bribe", "title": Texts.say("UI_BRIBE"), "right": "%s, +%d %%" % [Texts.money(family["bribe_price"], "SHORT"), rules["bribe_value"]], "on": bribe,
		"warning": [Texts.say("UI_BRIBE_RISK", {"n": rules["bribe_found_percent"] / 10, "loss": rules["bribe_reputation"]}), Texts.say("UI_BRIBE_CLOSED", {"n": rules["closed_rounds"] / 4})]}
	return {"face": {true: {true: "ui_kopf_tochter", false: "ui_kopf_sohn"}, false: {true: "ui_kopf_maedchen", false: "ui_kopf_junge"}}[bool(k["adult"])][bool(k["female"])],
		"name": k["name"], "sub": Texts.say("UI_SEEKS"), "facts": facts, "chance": chosen["percent"], "rows": rows, "warning": [], "extra": extra,
		"go": Texts.say("UI_DO_APPLY"), "details": [Texts.say("UI_KID_GIFT", {"trade": _trade(k["gift"])})] if k["gift"] != "" else []}


static func _perk(ui: Object, trade: String) -> Dictionary:
	var rules: Dictionary = ui.data["rules"]["family"]
	return {"percent": rules["lead_sell" if trade == "office" else "lead_discount"], "n": rules["lead_days"], "favor": rules["lead_favor"]}


# --- Was gelernte Kinder von sich aus tun -----------------------------------------------------------

## Schmiedlehre: sagen, was je Feld gesät wird.
static func _plan(ui: Object, v: Dictionary) -> Dictionary:
	var fields: Array = v["me"]["fields"]
	var tiles: Array = []
	for i: int in fields.size():
		var plan: String = fields[i]["plan"]
		var pick: Array = []
		for crop: String in ["rye", "oats", "rest", ""]:
			var move: Dictionary = {"type": "plan_field", "field": i, "crop": crop}
			pick.append(Places.option(crop if crop != "" else "auto", "ui_acker", _crop(crop), {"moves": [move]}, {"reason": Texts.reason("already_done") if crop == plan else ""}))
		tiles.append(Places.tile("field%d" % i, Texts.say("UI_FIELD_N", {"n": i + 1}), "plain", {"symbol": "ui_acker", "rows": [["", _crop(plan)]],
			"details": [Texts.say("UI_CHORES_SMITH")], "act": {"label": Texts.say("UI_DO_PICK"), "reason": "", "days": 0, "pick": pick}}))
	return {"title": Texts.say("UI_DO_PLAN"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": tiles, "banner": "ui_titel_familie", "wide": 216.0}


static func _crop(crop: String) -> String:
	return Texts.say("UI_PLAN_AUTO" if crop == "" else "UI_PLAN_REST" if crop == "rest" else "CROP_" + crop.to_upper())


## Kontorlehre: ab welchem Preis je Ware von selbst verkauft wird.
static func _wish(ui: Object, v: Dictionary) -> Dictionary:
	var tiles: Array = []
	for good: String in v["me"]["wish"]:
		var wish: int = v["me"]["wish"][good]
		var today: int = v["market"][good]["price"]
		var pick: Array = []
		for step: int in WISH_STEPS + [-1]:
			var price: int = 0 if step < 0 else (today * (100 + step) + 99) / 100
			var move: Dictionary = {"type": "set_wish", "good": good, "price": price}
			pick.append(Places.option("never" if step < 0 else "plus%d" % step, "ui_k_muenze", Texts.say("UI_WISH_NEVER") if step < 0 else Texts.say("UI_WISH_FROM", {"money_text": Texts.money(price, "SHORT")}),
				{"moves": [move]}, {"reason": Texts.reason("already_done") if price == wish else ui.reason_for(move)}))
		tiles.append(Places.tile(good, Words.good(good), "plain", {"symbol": "ui_ware_" + good, "rows": [["", Texts.say("UI_WISH_NEVER") if wish == 0 else Texts.money(wish, "SHORT")]],
			"details": [Texts.say("UI_CHORES_OFFICE")], "act": {"label": Texts.say("UI_DO_PICK"), "reason": "", "days": 0, "pick": pick}}))
	return {"title": Texts.say("UI_DO_WISH"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "tiles": tiles, "banner": "ui_titel_kontor", "wide": 216.0}
