extends RefCounted
## Zeichnet die Kacheln der Fenster (siehe places.gd) und das Titelbild des Stalls.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Words := preload("res://ui/words.gd")
const Texts := preload("res://io/texts.gd")

const SIZE := Vector2(60, 66)


## name ist schon gekürzt und für Bildschirmfotos im Bericht ersetzt.
static func draw(pen: Pen, x: float, y: float, t: Dictionary, on: bool, name: String, season: int) -> void:
	pen.patch("ui_leinen" if on else "ui_leinen_matt", x, y, SIZE.x, SIZE.y)
	pen.text(x + 30, y + 3.5, Pen.fit(name, 56), Pen.INK, 0)
	match t["face"]:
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
			pen.cloth(x + 18, y + 13, 24, f["shirt"], f["shirt_check"])
			for i: int in 4:
				var part: Array = [["ui_k_brache", int(f["fields"]) + int(f["meadows"])], ["ui_k_kuh", f["cows"]], ["ui_k_leute", f["hands"]], ["ui_k_zins", f["reputation"]]][i]
				pen.art(part[0], x + 4 + 28 * (i % 2), y + 41 + 12 * (i / 2))
				pen.text(x + 17 + 28 * (i % 2), y + 44 + 12 * (i / 2), str(part[1]), Pen.INK)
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
				pen.text(x + 30 + wide / 2, yy, line, Pen.INK, 1)
	if t["badge"]:
		pen.art("ui_warnung", x + 4, y + 12)
	if t["reason"] != "" and t["face"] != "cow":
		pen.fill(x + 1, y + 1, SIZE.x - 2, SIZE.y - 2, Color(Pen.SAND, 0.45))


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
