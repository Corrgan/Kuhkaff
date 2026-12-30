extends RefCounted
## Zeichnet die Kacheln der Fenster (siehe places.gd) und das Titelbild des Stalls.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")

const SIZE := Vector2(60, 66)
## Frühling, Sommer, Herbst, Winter wie im Jahresrad.
const SEASON_COLORS: Array[Color] = [Color("#72b23f"), Color("#eac25a"), Color("#c4713d"), Color("#e8f1f6")]


## name ist schon gekürzt und für Bildschirmfotos im Bericht ersetzt.
static func draw(pen: Pen, x: float, y: float, t: Dictionary, on: bool, name: String, season: int, size: Vector2 = SIZE, bid: Array = []) -> void:
	# Nur zum Ansehen: keine Karte, helle Schrift aufs Brett, die Wahl ist ein dünner Rahmen.
	var flat: bool = t.get("flat", false)
	var ink: Color = Pen.LINEN if flat else Pen.INK
	if flat:
		if on:
			for r: Rect2 in [Rect2(x, y, size.x, 1), Rect2(x, y + size.y - 1, size.x, 1), Rect2(x, y, 1, size.y), Rect2(x + size.x - 1, y, 1, size.y)]:
				pen.fill(r.position.x, r.position.y, r.size.x, r.size.y, Pen.WARN)
	else:
		pen.patch("ui_leinen" if on else "ui_leinen_matt", x, y, size.x, size.y + (10 if not bid.is_empty() else 0))
	if t["face"] == "lord" or t["face"] == "build":
		pen.title(x + floorf(size.x / 2), y + (4 if t["face"] == "lord" else 5), name, Pen.INK, 0)
	else:
		pen.text(x + floorf(size.x / 2), y + 3.5, Pen.fit(name, size.x - 4), ink, 0)
	match t["face"]:
		"suitor":
			pen.fill(x + 3, y + 10, 56, 58, Pen.INK)
			pen.art(t["art"], x + 4, y + 11)
			for i: int in t["gives"].size():
				pen.text(x + 31, y + 72 + 9 * i, Pen.fit(t["gives"][i], size.x - 4), Pen.BROWN, 0)
			pen.title(x + 31, y + 93, "%d %%" % int(t["percent"]), Pen.INK, 0)
		"kid":
			pen.fill(x + 4, y + 11, 50, 49, Pen.INK)
			pen.art(t["art"], x + 5, y + 12)
			if t.get("heart", false):
				pen.art("ui_m_herz", x + 44, y + 14)
			for i: int in t["lines"].size():
				pen.text(x + 29, y + 66 + 9 * i, Pen.fit(t["lines"][i], size.x - 2), Pen.INK, 0)
		"side":
			_side(pen, x, y, t)
		"offer":
			_offer(pen, x, y, t, season, bid)
		"lord":
			_lord(pen, x, y, t)
		"tool":
			_tool(pen, x, y, t)
		"want":
			pen.fill(x + 4, y + 11, 54, 30, Pen.INK)
			pen.art("ui_ware_" + str(t["good"]), x + 5, y + 12)
			pen.title(x + 31, y + 48, Texts.money(t["each"], "SHORT"), Pen.INK, 0)
			pen.text(x + 31, y + 60, str(t["per"]), Pen.INK, 0)
			pen.text(x + 31, y + 74, t["when"], Pen.BROWN, 0)
		"note":
			_note(pen, x, y, t, season)
		"build":
			_build(pen, x, y, t, size)
		"repair":
			_repair(pen, x, y, t)
		"cow":
			animal(pen, x + 3, y + 11, "ui_kachel_wiese", Art.cow(t["cow"]), season)
			_cow_values(pen, x, y, t["cow"])
		"price":
			animal(pen, x + 3, y + 11, "ui_kachel_wiese_flach", Art.cow(t["cow"]), season)
			_health(pen, x, y + 44, t["cow"])
			if t["cow"].has("day_price"):
				pen.title(x + 31, y + 54, Texts.money(t["cow"]["day_price"], "SHORT"), Pen.INK, 0)
			else:
				pen.text(x + 30, y + 56, Texts.say("UI_STATE_NEW"), Pen.DEEP_RED, 0)
		"farm":
			var f: Dictionary = t["farm"]
			var values: Array = [["ui_k_brache", int(f["fields"]) + int(f["meadows"]), "UI_NEAR_LAND"], ["ui_k_kuh", f["cows"], "UI_NEAR_COWS"],
				["ui_k_leute", f["hands"], "UI_NEAR_HANDS"], ["ui_k_zins", f["reputation"], "UI_NEAR_REPUTATION"]]
			for i: int in values.size():
				var yy: float = y + 13 + 14 * i
				pen.art(values[i][0], x + 3, yy)
				pen.title(x + 16, yy + 1, str(values[i][1]), ink)
				pen.text(x + 37, yy + 3, Texts.say(values[i][2]), ink)
		_:
			if t.has("symbol"):
				pen.patch("ui_zeile", x + 3, y + 11, 54, 32)
				pen.centered(t["symbol"], x + 30, y + 27)
			else:
				animal(pen, x + 3, y + 11, "ui_kachel_wiese_flach", t["art"], season)
			for i: int in t["rows"].size():
				var row: Array = t["rows"][i]
				var yy: float = y + 46.5 + 9.5 * i
				var line: String = Pen.fit(row[1], 42 if row[0] != "" else 56)
				var wide: float = Pen.width(line) + (13 if row[0] != "" else 0)
				if row[0] != "":
					pen.centered(row[0], x + 30 - wide / 2 + 5, yy + 3)
				pen.text(x + 30 + wide / 2, yy, line, ink, 1)
	if t["badge"]:
		pen.art("ui_warnung", x + 4, y + 12)
	if t["reason"] != "" and t["face"] in ["plain", "price"]:
		pen.fill(x + 1, y + 1, size.x - 2, size.y - 2, Color(Pen.SAND, 0.45))


## Ein Symbol und eine Zahl mittig nebeneinander. title = große Ziffern.
static func _pair(pen: Pen, x: float, y: float, parts: Array, title: bool = false, color: Color = Pen.INK) -> void:
	var wide: float = -6
	for p: Array in parts:
		wide += (Pen.title_width(p[1]) if title else Pen.width(p[1])) + (13 if p[0] != "" else 0) + 6
	var at: float = x - floorf(wide / 2)
	for p: Array in parts:
		if p[0] != "":
			pen.centered(p[0], at + 5, y + (3.0 if not title else 4.0))
			at += 13
		at += ceilf(pen.title(at, y, p[1], color) if title else pen.text(at, y, p[1], color)) + 6


## Eine Sache fürs Nebenbei: Bild, was sie bringt, in welchen Jahreszeiten, was sie kostet.
static func _side(pen: Pen, x: float, y: float, t: Dictionary) -> void:
	var mid: float = x + 28
	pen.fill(x + 3, y + 11, 50, 38, Pen.INK)
	if t.has("costs"):
		# Das Pferd: kein eigenes Kachelbild, und statt Ertrag und Jahreszeiten, was es jede Runde kostet.
		pen.cut(Art.frame("ui_kachel_wiese"), Rect2(3, 0, 48, 36), x + 4, y + 12)
		pen.cut(Art.frame(t["art"]), Rect2(1, 0, 48, 35), x + 4, y + 13)
		for i: int in 2:
			_pair(pen, mid, y + 52 + 10 * i, [t["costs"][i]], false, Pen.DEEP_RED)
	else:
		pen.art(t["art"], x + 4, y + 12)
		var effect: Array = t["effect"]
		var wide: float = 11 + Pen.width(effect[1])
		pen.centered(effect[0], mid - wide / 2 + 4, y + 57)
		pen.text(mid - wide / 2 + 11, y + 54, effect[1], Pen.INK)
		for i: int in 4:
			var bx: float = mid - 20 + 10 * i
			pen.fill(bx, y + 63, 10, 6, Pen.INK)
			pen.fill(bx + 1, y + 64, 8, 4, SEASON_COLORS[i] if t["seasons"][i] else Pen.BROWN)
	pen.fill(x + 5, y + 71, 46, 1, Pen.BROWN)
	if t["owned"]:
		pen.text(mid, y + 76, Texts.say("UI_SIDE_OWNED"), Pen.DEEP_RED, 0)
	elif Pen.title_width(t["price"]) <= 50:
		pen.title(mid, y + 75, t["price"], Pen.BROWN if t["locked"] else Pen.INK, 0)
	else:
		pen.text(mid, y + 76, t["price"], Pen.BROWN if t["locked"] else Pen.INK, 0)


static func _offer(pen: Pen, x: float, y: float, t: Dictionary, season: int, bid: Array) -> void:
	var o: Dictionary = t["offer"]
	animal(pen, x + 3, y + 11, "ui_kachel_wiese_markt", Art.cow(o), season)
	if not (t["shirt"] as Dictionary).is_empty():
		pen.cloth(x + 47, y + 35, 8, t["shirt"]["shirt"], t["shirt"]["shirt_check"])
	var i: int = 0
	for pair: Array in [["ui_m_zahn", "age"], ["ui_m_kanne", "milk"], ["ui_m_herz", "health"]]:
		if o["spans"].has(pair[1]):
			pen.art(pair[0], x + 4, y + 47 + 8 * i)
			pen.text(x + 14, y + 48 + 8 * i, Words.span(pair[1], o["spans"][pair[1]]), Pen.INK)
		i += 1
	if bid.is_empty():
		pen.title(x + 30, y + 74, Texts.money(o["ask"], "SHORT"), Pen.DEEP_RED if t["dear"] else Pen.INK, 0)
		return
	pen.text(x + 30, y + 73, bid[1], Pen.BROWN, 0)
	pen.fill(x + 3, y + 81, 54, 12, Pen.INK)
	pen.fill(x + 4, y + 82, 52, 10, Pen.WHITE)
	# Zwischen den Pfeilen bleiben 38 Punkte. Was breiter ist, steht klein.
	if Pen.title_width(bid[0]) <= 36:
		pen.title(x + 30, y + 83, bid[0], Pen.INK, 0)
	else:
		pen.text(x + 30, y + 83.5, bid[0], Pen.INK, 0)
	pen.mirrored("ui_pfeil", x + 5, y + 82)
	pen.art("ui_pfeil", x + 49, y + 82)


static func _lord(pen: Pen, x: float, y: float, t: Dictionary) -> void:
	pen.fill(x + 3, y + 15, 54, 31, Pen.INK)
	pen.centered(t["picture"], x + 30, y + 30)
	if t.has("over"):
		pen.centered(t["over"], x + 30, y + 30)
	for i: int in t["rows"].size():
		_pair(pen, x + 30, y + 51 + 12 * i, [t["rows"][i]])
	if t.has("bar"):
		pen.bar(x + 8, y + 66, 44, t["bar"])


static func _tool(pen: Pen, x: float, y: float, t: Dictionary) -> void:
	pen.fill(x + 3, y + 11, 54, 34, Pen.INK)
	pen.art(t["picture"], x + 4, y + 12)
	# Die Zeile steht wie im Entwurf: entweder Tage vorher und nachher, oder wie viel ein Tag jetzt schafft.
	var e: Array = t["effect"]
	if int(e[1]) > 1:
		pen.title(x + 6, y + 51, str(e[1]), Pen.INK)
		pen.art(e[0], x + 14, y + 50)
		pen.art("ui_pfeil_dick", x + 27, y + 53)
		pen.title(x + 37, y + 51, "1", Pen.INK)
	else:
		pen.art(e[0], x + 4, y + 50)
		pen.title(x + 17, y + 51, str(int(e[2])), Pen.BROWN)
		pen.art("ui_pfeil_dick", x + 25, y + 53)
		pen.title(x + 35, y + 51, str(int(e[3])), Pen.INK)
	pen.art("ui_k_tag", x + 45, y + 50)
	if t["owned"]:
		pen.centered("ui_haken", x + 30, y + 72)
	else:
		pen.title(x + 30, y + 68, Texts.money(t["price"], "SHORT"), Pen.INK if int(t["price"]) <= int(t["money"]) else Pen.DEEP_RED, 0)


static func _note(pen: Pen, x: float, y: float, t: Dictionary, season: int) -> void:
	var c: Dictionary = t["contract"]
	if c["good"] == "cattle":
		animal(pen, x + 4, y + 11, "ui_kachel_wiese_zettel", Art.cow(t["cow"]), season)
		pen.text(x + 31, y + 44, Texts.say(c["color"]), Pen.INK, 0)
		_pair(pen, x + 31, y + 53, [["ui_m_zahn", Texts.say("UI_UNTIL_YEARS", {"n": c["max_years"]})]])
	else:
		pen.fill(x + 4, y + 11, 54, 30, Pen.INK)
		pen.art("ui_ware_" + str(c["good"]), x + 5, y + 12)
		pen.title(x + 31, y + 44, str(int(c["qty"])), Pen.INK, 0)
		pen.text(x + 31, y + 53, Words.unit(c["good"], int(c["qty"])), Pen.INK, 0)
	pen.text(x + 31, y + 62, t["due"], Pen.BROWN, 0)
	pen.fill(x + 5, y + 70, 52, 1, Pen.SAND)
	pen.title(x + 31, y + 74, Texts.money(c["price"], "SHORT"), Pen.INK, 0)
	pen.text(x + 31, y + 86, Texts.say("UI_TODAY_SHORT", {"money_text": Texts.money(c["day_value"], "SHORT")}), Pen.BROWN, 0)


## Ein Platz für einen angenommenen Auftrag, unter der Reihe.
static func held(pen: Pen, r: Rect2, t: Dictionary) -> void:
	var x: float = r.position.x
	var y: float = r.position.y
	if not t.has("contract"):
		# Gestrichelt: hier ist noch Platz.
		for i: int in range(0, int(r.size.x), 6):
			pen.fill(x + i, y, mini(3, int(r.size.x) - i), 1, Pen.BROWN)
			pen.fill(x + i, y + r.size.y - 1, mini(3, int(r.size.x) - i), 1, Pen.BROWN)
		for i: int in range(0, int(r.size.y), 6):
			pen.fill(x, y + i, 1, mini(3, int(r.size.y) - i), Pen.BROWN)
			pen.fill(x + r.size.x - 1, y + i, 1, mini(3, int(r.size.y) - i), Pen.BROWN)
		pen.text(x + r.size.x / 2, y + 9, t["name"], Pen.SAND, 0)
		return
	var c: Dictionary = t["contract"]
	pen.patch("ui_leinen", x, y, r.size.x, r.size.y)
	pen.centered({"rye": "ui_roggen", "oats": "ui_hafer", "hay": "ui_heu", "milk": "ui_milch", "cattle": "ui_stall"}[c["good"]], x + 11, y + 12)
	pen.text(x + 22, y + 3, Texts.say("UI_OF", {"n": c["delivered"], "all": c["qty"]}), Pen.INK)
	pen.text(x + r.size.x - 4, y + 3, Pen.fit(t["due"], r.size.x - 58), Pen.BROWN, 1)
	pen.bar(x + 22, y + 14, r.size.x - 28, float(c["delivered"]) / maxf(1, c["qty"]))


static func _build(pen: Pen, x: float, y: float, t: Dictionary, size: Vector2) -> void:
	var level: int = t["level"]
	var id: String = t["building"]
	var done: bool = (t["next"] as Dictionary).is_empty()
	if done:
		pen.art("ui_haus_%s_%d" % [id, level], x + floorf((size.x - 75) / 2), y + 17)
		pen.centered("ui_haken", x + size.x / 2, y + size.y - 18)
		return
	pen.art("ui_haus_%s_%d" % [id, level], x + 4, y + 16)
	pen.art("ui_haus_%s_%d" % [id, level + 1], x + size.x - 79, y + 16)
	pen.art("ui_pfeil_bau", x + floorf(size.x / 2) - 5, y + 46)
	var parts: Array = t["icons"].duplicate()
	for p: Array in parts:
		if p[1] == "":
			p[1] = Texts.say("UI_KEEPS")
	_pair(pen, x + size.x / 2, y + 94, parts)
	pen.fill(x + 6, y + 104, size.x - 12, 1, Pen.SAND)
	_pair(pen, x + size.x / 2, y + 110, [["ui_k_muenze", Texts.money(t["next"]["price"], "SHORT")], ["ui_k_tag", str(t["next"]["days"])]], true)
	if t["site"]:
		pen.text(x + size.x / 2, y + 58, Texts.say("UI_SITE"), Pen.DEEP_RED, 0)


static func _repair(pen: Pen, x: float, y: float, t: Dictionary) -> void:
	var z: int = t["condition"]
	pen.art("ui_schaden_%s_%d" % [t["building"], z], x + 3, y + 11)
	var colors: Array = [Color("#8cc63f"), Color("#f0c74f"), Color("#e07a3a"), Pen.DEEP_RED]
	for k: int in 4:
		pen.fill(x + 8 + 11 * k, y + 52, 10, 6, Pen.INK)
		pen.fill(x + 9 + 11 * k, y + 53, 8, 4, colors[z] if k < 4 - z else Pen.SAND)
	pen.text(x + 30, y + 61, t["state"], Pen.INK, 0)
	var cost: Dictionary = t["cost"]
	if cost.is_empty():
		pen.centered("ui_haken", x + 30, y + 76)
		return
	var parts: Array = []
	if int(cost["price"]) > 0:
		parts.append(["ui_k_muenze", str(int(cost["price"]) / 12)])
	parts.append(["ui_k_tag", str(cost["days"])])
	_pair(pen, x + 30, y + 72, parts, true)


## Ein Bild von der Karte vor kleiner Wiese, unten bündig und an den Rändern abgeschnitten.
static func animal(pen: Pen, x: float, y: float, back: String, art: String, season: int) -> void:
	var field: Array = Art.entry(back)["size"]
	pen.art(back, x, y)
	var name: String = Art.look(art, season)
	var texture: Texture2D = Art.frame(name)
	var used: Rect2i = texture.get_image().get_used_rect()
	var wide: int = mini(used.size.x, int(field[0]) - 2)
	var high: int = mini(used.size.y, int(field[1]) - 3)
	pen.cut(texture, Rect2(used.position.x + (used.size.x - wide) / 2, used.position.y, wide, high), x + (int(field[0]) - wide) / 2, y + int(field[1]) - 2 - high)


static func _health(pen: Pen, x: float, y: float, cow: Dictionary) -> void:
	pen.art("ui_m_herz", x + 4, y)
	if not cow["revealed"]:
		pen.text(x + 13, y + 1, Words.span("health", cow["info"]["spans"]["health"]), Pen.INK)
		return
	pen.bar(x + 13, y + 1, 31, int(cow["health"]) / 100.0)
	pen.text(x + 56, y + 1, str(cow["health"]), Pen.DEEP_RED if int(cow["health"]) < 40 else Pen.INK, 1)


static func _cow_values(pen: Pen, x: float, y: float, cow: Dictionary) -> void:
	pen.art("ui_m_zahn", x + 4, y + 49)
	pen.text(x + 13, y + 50, Words.years(cow["age"]) if cow["revealed"] else Words.span("age", cow["info"]["spans"]["age"]), Pen.INK)
	if not cow["adult"]:
		pen.text(x + 56, y + 50, Texts.say("UI_STATE_CALF"), Pen.BROWN, 1)
	elif cow["revealed"]:
		pen.art("ui_m_kanne", x + 34, y + 49)
		pen.text(x + 56, y + 50, str(cow["milk"]), Pen.INK, 1)
	_health(pen, x, y + 57, cow)


## Blick in den Stall: Wand, davor bis zu drei Köpfe, dazwischen Pfosten.
static func shed(pen: Pen, x: float, y: float, wide: float, cows: Array) -> void:
	pen.edge(x - 2, y - 2, wide + 4, 38, Color("#a87144"))
	pen.edge(x - 1, y - 1, wide + 2, 36, Pen.INK)
	var back: Texture2D = Art.frame("ui_stall_hinten")
	pen.cut(back, Rect2(0, 0, minf(wide, 202), 34), x, y)
	if wide > 202:
		pen.cut(back, Rect2(208 - (wide - 202), 0, wide - 202, 34), x + 202, y)
	for i: int in cows.size():
		if cows[i]["adult"]:
			var name: String = "ui_stallkuh_%s_%s" % [cows[i]["breed"], str(cows[i]["color"]).trim_prefix("COLOR_").to_lower()]
			var from: float = [3, 66, 128][i]
			pen.cut(Art.frame(name), Rect2(0, 0, minf([58, 58, wide - 131][i], Art.entry(name)["size"][0]), 34), x + from, y)
	for post: float in [0, 61, 124, wide - 6]:
		pen.art("ui_stall_pfosten", x + post, y)
