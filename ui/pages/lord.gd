extends RefCounted
## Gutshof: Zins, Frondienst, Land und Gunst. Zu Martini wartet hier der Vogt.

const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")
const Words := preload("res://ui/words.gd")
const Map := preload("res://ui/map.gd")
const Land := preload("res://core/land.gd")

const TILE := Vector2(60, 84)


static func places(ui: Object, v: Dictionary) -> Array:
	var me: Dictionary = v["me"]
	var open: bool = me["corvee"] == "open"
	var waits: bool = ui.bailiff_waits()
	var days: int = ui.data["rules"]["lord"]["corvee_days"][v["season"]]
	var work: Dictionary = {"type": "corvee", "mode": "work"}
	var options: Array = [Places.option("corvee", "ui_fron", Texts.say("UI_CORVEE_GO"), {"moves": [work]}, {"days": days, "reason": ui.reason_for(work), "hint": Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})}),
		Places.option("lord", "ui_lehnsherr", Texts.say("UI_LORD"), {"list": "lord"}, {"hint": Texts.say("UI_LORD_HEAD", {"favor": me["favor"]})})]
	if waits:
		options.append(Places.option("bailiff", "ui_vogt", Texts.say("UI_BAILIFF_GO"), {"bailiff": true}, {"hint": Texts.say("UI_LORD_WAITS")}))
	var pennants: Dictionary = {}
	var quick: int = 1
	var line: String = Texts.say("UI_LORD_HEAD", {"favor": me["favor"]})
	if waits:
		pennants["bailiff"] = -1
		quick = options.size() - 1
		line = Texts.say("UI_LINE_BAILIFF")
	if open:
		pennants["corvee"] = -1
		line = Texts.say("UI_LINE_CORVEE", {"days": days})
		if options[0]["reason"] == "":
			quick = 0
	return [{"id": "lord", "name": Texts.say("UI_PLACE_LORD"), "line": line, "options": options, "quick": quick, "look": "", "pennants": pennants}]


static func tiles(ui: Object, v: Dictionary, list: String) -> Dictionary:
	if list == "land_offers":
		return {"title": Texts.say("UI_LAND_NEAR"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 0, "back": ["lord", "near"], "tiles": v["land"]["offers"].map(_offer.bind(ui, v)),
			"size": TILE, "wide": 268.0, "banner": "ui_titel_amtsstube", "note": ""}
	var me: Dictionary = v["me"]
	var lord: Dictionary = ui.data["rules"]["lord"]
	var days: int = lord["corvee_days"][v["season"]]
	var corvee: String = Texts.say("UI_CORVEE_" + str(me["corvee"]).to_upper(), {"days": days})

	var work: Dictionary = {"type": "corvee", "mode": "work"}
	var pay: Dictionary = {"type": "corvee", "mode": "pay"}
	var waits: bool = ui.bailiff_waits()
	var sum: int = me["rent"]
	var when: String = "UI_IN_AUTUMN"
	var said: String = Texts.say("UI_LORD_RENT", {"money": sum}) if (v["bailiff"] as Dictionary).is_empty() else Texts.say("UI_LORD_WAITS")
	if not (v["bailiff"] as Dictionary).is_empty() and not waits:
		var bill: Dictionary = v["bailiff"]["bill"]
		var rest: int = bill["open"]
		sum = bill["total"] if rest == 0 else rest
		when = "UI_TILE_PAID" if rest == 0 else "UI_TILE_OPEN"
		said = Texts.say("UI_LORD_DONE", {"money": sum}) if rest == 0 else Texts.say("UI_LORD_PART", {"paid": bill["paid"], "open": rest})
	var rent: Dictionary = Places.tile("rent", Texts.say("UI_TILE_RENT"), "lord", {"picture": "ui_bild_zins", "badge": waits,
		"rows": [["ui_k_muenze", Texts.money(sum, "SHORT")], ["", Texts.say(when)]],
		"details": [said]})
	if waits:
		rent["act"] = Places.option("bailiff", "", Texts.say("UI_BAILIFF_GO"), {"bailiff": true})

	var fron: Dictionary = Places.tile("corvee", Texts.say("UI_TILE_CORVEE"), "lord", {"picture": "ui_bild_fron", "badge": me["corvee"] == "open",
		"rows": [["ui_k_tag", Texts.say("UI_TILE_DAY" if days == 1 else "UI_TILE_DAYS", {"n": days})], ["ui_k_muenze", Texts.money(me["corvee_fee"], "SHORT")]] if days > 0 else [["", Texts.say("UI_NOTHING_DUE")]],
		"details": [corvee] + ([Texts.say("UI_CORVEE_GO_HINT", {"days": days, "favor": lord["favor_corvee"]}), Texts.say("UI_CORVEE_BUY_HINT", {"money": me["corvee_fee"]})] if days > 0 else [])})
	fron["reason"] = ui.reason_for(work)
	if days > 0:
		fron["act"] = Places.option("work", "", Texts.say("UI_CORVEE_GO"), {"moves": [work]}, {"days": days})
		fron["second"] = Places.option("pay", "", Texts.say("UI_CORVEE_BUY"), {"moves": [pay]}, {"reason": ui.reason_for(pay)})

	var favor: Dictionary = Places.tile("favor", Texts.say("UI_FAVOR"), "lord", {"picture": "ui_bild_gunst", "rows": [["", Texts.say("UI_OF_100", {"n": me["favor"]})]], "bar": int(me["favor"]) / 100.0,
		"details": [Texts.say("UI_FAVOR_HINT")]})

	return {"title": Texts.say("UI_LORD"), "shed": [], "noun": Texts.say("UI_CHOOSE"), "all": {}, "start": 1 if me["corvee"] == "open" else 0, "tiles": [rent, fron, _land(ui, v, "field"), _land(ui, v, "meadow"), _near(v), favor],
		"size": TILE, "wide": 268.0, "banner": "ui_titel_amtsstube"}


## Eine Sorte Land: was sie kostet, wie viel noch da ist, und was sie ohne Gunst kosten würde.
static func _land(ui: Object, v: Dictionary, kind: String) -> Dictionary:
	var offer: Dictionary = v["land"][kind]
	var move: Dictionary = {"type": "buy_land", "kind": kind}
	var name: String = Texts.say("UI_LAND_" + kind.to_upper())
	var price: String = Texts.money(offer["price"], "SHORT")
	var rows: Array = [["", Texts.say("UI_LAND_NONE")]]
	var details: Array = [Texts.say("UI_LAND_GONE")]
	if int(offer["free"]) > 0:
		rows = [["ui_k_muenze", price], ["", Texts.say("UI_LAND_FREE", {"n": offer["free"]})]]
		details = [Texts.say("UI_LAND_HINT", {"money": ui.data["rules"]["lord"]["rent_per_plot"]}), Texts.say("UI_LAND_SCARCE")]
		if int(v["season"]) != 3:
			rows.append(["", Texts.say("UI_IN_WINTER")])
		elif int(offer["price"]) < int(offer["full_price"]):
			rows.append(["", Texts.say("UI_LAND_INSTEAD", {"money_text": Texts.money(offer["full_price"], "SHORT")})])
	var out: Dictionary = Places.tile(kind, name, "lord", {"picture": "ui_bild_land" if kind == "field" else "ui_kachel_wiese_zettel", "rows": rows, "details": details, "reason": ui.reason_for(move)})
	out["act"] = Places.option("buy", "", Texts.say("UI_BUY"), {"moves": [move]}, {"cost": offer["price"]})
	out["act"]["ask"] = {"top": Texts.say("UI_ASK_BUY", {"what": name}), "big": price, "bottom": Texts.say("UI_ASK_BUY_END")}
	return out


## Was die anderen Höfe anbieten. Zu sehen ist es das ganze Jahr.
static func _near(v: Dictionary) -> Dictionary:
	var n: int = (v["land"]["offers"] as Array).size()
	var out: Dictionary = Places.tile("near", Texts.say("UI_LAND_NEAR_SHORT"), "lord", {"picture": "ui_kachel_wiese_zettel", "over": "ui_nachbarn", "rows": [["", Texts.say("UI_LAND_OFFERS_ONE" if n == 1 else "UI_LAND_OFFERS", {"n": n})]],
		"details": [Texts.say("UI_LAND_NEAR_HINT")], "reason": "" if n > 0 else Texts.say("UI_LAND_NEAR_NONE")})
	if int(v["season"]) != 3:
		out["rows"].append(["", Texts.say("UI_IN_WINTER")])
	out["act"] = Places.option("near", "", Texts.say("UI_LOOK_EACH"), {"list": "land_offers"})
	return out


## Ein Stück vom Nachbarn: was drauf ist, was er haben will, und was der Lehnsherr heute dafür nähme.
static func _offer(o: Dictionary, ui: Object, v: Dictionary) -> Dictionary:
	var field: bool = o["kind"] == "field"
	var ask: int = o["price"]
	var take: Dictionary = {"type": "take_land", "plot": o["plot"]}
	var lord: String = Words.lord_price(v, o["kind"], "price")
	var why: String = "" if o["reason"] == "" else Texts.reason(o["reason"])
	# Zu teuer heißt nicht, dass ein Gebot nicht geht.
	var shut: String = why if o["reason"] != "no_money" else ""
	var most: int = mini(int(v["me"]["money"]), ask - 1) / 12 * 12
	# Weniger wird nicht vorgeschlagen: Darunter kann der Nachbar beleidigt sein.
	var least: int = (Land.safe_bid(ui.data, ask) + 11) / 12 * 12
	var bid: Dictionary = Places.option("bid", "ui_gebot", Texts.say("UI_BID"), {"bid": true}, {"reason": shut if shut != "" else Texts.reason("already_bid") if o["bid_done"] else Texts.say("UI_LAND_BID_SHORT", {"money_text": Texts.money(least, "SHORT")}) if most < least else ""})
	bid["count"] = {"least": 12, "most": maxi(12, most), "start": clampi(ask * 4 / 5 / 12 * 12, mini(least, maxi(12, most)), maxi(12, most)), "step": 12, "unit": "", "money": true, "said": true, "no_most": true, "label": Texts.say("UI_BID"),
		"move": func(n: int) -> Dictionary: return {"type": "bid_land", "plot": o["plot"], "amount": n},
		"cost": func(n: int) -> int: return n,
		"preview": func(n: int) -> Array: return [Texts.money(n, "SHORT"), Texts.say("UI_LAND_WANTS", {"name": v["farms"][o["owner"]]["name"], "money_text": Texts.money(ask, "SHORT")})]}
	var details: Array = [Texts.say("UI_SELLER", {"name": v["farms"][o["owner"]]["name"]})]
	if field:
		details.append(Texts.say("UI_FIELD_SOIL", {"soil": o["soil"]}) + (", " + Texts.say("UI_FIELD_MANURED") if o["manured"] else "") + "." + (" " + Texts.say("UI_LAND_WITH", {"crop": "CROP_" + str(o["crop"]).to_upper()}) if o["crop"] != "" else ""))
	details.append(lord)
	details.append(Texts.say("UI_LAND_HINT", {"money": ui.data["rules"]["lord"]["rent_per_plot"]}))
	return Places.tile(str(o["plot"]), Texts.say("UI_LAND_" + str(o["kind"]).to_upper()), "plain", {
		"art": Map.field_art({"crop": o["crop"], "harvested": false}, v["season"]) if field else Map.meadow_art({"mowed": false}, v["season"]),
		"rows": [["ui_k_muenze", Texts.money(ask, "SHORT")], ["", v["farms"][o["owner"]]["name"]]] + ([["ui_haken" if o["manured"] else "", Texts.say("UI_SOIL", {"soil": o["soil"]})],
			["", Texts.say("UI_FIELD_CROP", {"crop": "CROP_" + str(o["crop"]).to_upper()}) if o["crop"] != "" else Texts.say("UI_FIELD_EMPTY")]] if field else []),
		"details": details, "reason": shut, "note": lord if int(v["season"]) == 3 else Texts.say("UI_LAND_WINTER"), "second": bid,
		"act": {"label": Texts.say("UI_DO_PICK"), "reason": "", "days": 0, "pick": [
			Places.option("buy", "ui_zins", Texts.say("UI_BUY"), {"moves": [take]}, {"reason": why, "cost": ask, "price": Texts.money(ask, "SHORT"), "hint": lord}), bid]}})
