extends RefCounted
## Kachelfenster eines Orts: Maße, Rollen, Streifen, Pfeile, Rückfrage, Menge und Erklärung. Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Tiles := preload("res://ui/tiles.gd")
const Texts := preload("res://io/texts.gd")

const TILE := Tiles.SIZE
const STEP: int = 64
const FOOT: int = preload("res://ui/yard_rim.gd").FOOT

var yard: Control


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func width() -> int:
	return 200 if yard.window["tiles"].size() <= 3 else 216


## Steht das Fenster rechts? Nur wenn das Gebäude so nah am linken Kartenrand liegt, dass es sonst dahinter verschwände.
func right_side() -> bool:
	var r: Rect2 = yard.map.place_of(yard.at)
	return r.get_center().x - (2 + width()) * yard._per_point() - minf(r.size.x / 2, 50) < 0


func frame() -> Rect2:
	var wide: int = width()
	var shed: bool = not (yard.window["shed"] as Array).is_empty()
	return Rect2(yard.room().x - 2 - wide if right_side() else 2.0, 66, wide, 122 if shed else 94)


func row() -> Rect2:
	var box: Rect2 = frame()
	return Rect2(box.position.x + 6, box.end.y - 6 - TILE.y, box.size.x - 12, TILE.y)


## Legt den Streifen mit den Kacheln dorthin, wo das Fenster ist. Er schneidet ab, was darüber hinausrollt.
func arrange() -> void:
	yard._strip.visible = not yard.game.away() and yard.mode in ["tiles", "ask", "count"]
	if not yard._strip.visible:
		return
	var box: Rect2 = row()
	var most: int = yard.window["tiles"].size() * STEP - 4 - int(box.size.x)
	if most <= 0:
		# Weniger Kacheln als Platz: in die Mitte.
		yard._roll = most / 2
	else:
		yard._roll = clampi(clampi(yard._roll, (yard.tile + 1) * STEP + 20 - int(box.size.x), yard.tile * STEP - 20), 0, most)
	var left: int = 0 if yard._roll > 0 else 3
	var right: int = 0 if yard._roll < most else 3
	yard._strip.position = (box.position - Vector2(left, 3)) * yard.unit()
	yard._strip.size = (box.size + Vector2(left + right, 6)) * yard.unit()
	yard._strip.set_meta("from", box.position - Vector2(yard._roll, 0) - (box.position - Vector2(left, 3)))


func whole(i: int) -> bool:
	return i * STEP >= yard._roll and i * STEP + TILE.x <= yard._roll + row().size.x


func draw_window() -> void:
	var box: Rect2 = frame()
	var x: float = box.position.x
	var y: float = box.position.y
	yard._solid.append(box)
	yard._pen.patch("ui_brett_truhe", x, y, box.size.x, box.size.y)
	var beam: float = y + 5
	if not (yard.window["shed"] as Array).is_empty():
		Tiles.shed(yard._pen, x + 4, y + 4, box.size.x - 8, yard.window["shed"])
		beam = y + 33
	yard._pen.patch("ui_brett_hell", x + 3, beam, box.size.x - 6, 7)
	var name: String = yard._short(yard._name(yard.window["title"]))
	var half: int = (int(Pen.title_width(name)) + 14) / 2
	yard._pen.patch("ui_brett", x + floorf(box.size.x / 2) - half, beam - 2, 2 * half, 15)
	yard._pen.title(x + floorf(box.size.x / 2), beam + 2, name, Pen.LINEN, 0, Pen.INK)
	for i: int in yard.window["tiles"].size():
		var r := Rect2(row().position + Vector2(i * STEP - yard._roll, 0), TILE).intersection(row())
		if r.size.x > 0 and yard.mode == "tiles":
			yard.zones["tile:%d" % i] = r


func draw_strip() -> void:
	if not yard.mode in ["tiles", "ask", "count"]:
		return
	var pen: Pen = yard._brush(yard._strip)
	var from: Vector2 = yard._strip.get_meta("from")
	for i: int in yard.window["tiles"].size():
		Tiles.draw(pen, from.x + i * STEP, from.y, yard.window["tiles"][i], i == yard.tile, yard._short(yard._name(yard.window["tiles"][i]["name"])), yard._view["season"])
	# Sonst liegt die große Kachel darüber, und vom Rahmen guckte nur ein Strich heraus.
	if yard.mode == "tiles":
		pen.patch("ui_wahl", from.x + yard.tile * STEP - 3, from.y - 3, TILE.x + 6, TILE.y + 6)


## Pfeile an den Rändern, an denen es weitergeht.
func draw_edges(pen: Pen) -> void:
	var box: Rect2 = row()
	var y: float = box.position.y + floorf(TILE.y / 2) - 4
	if yard._roll > 0:
		pen.fill(box.position.x - 1, box.position.y - 1, 1, TILE.y + 2, Pen.INK)
		yard._over.draw_texture_rect(Art.frame("ui_pfeil"), Rect2(box.position.x + 1, y, -6, 9), false)
	if yard._roll < yard.window["tiles"].size() * STEP - 4 - int(box.size.x):
		pen.fill(box.end.x, box.position.y - 1, 1, TILE.y + 2, Pen.INK)
		pen.art("ui_pfeil", box.end.x - 7, y)


## Große Kachel über der gewählten. Liefert ihre linke obere Ecke.
func _card(pen: Pen, wide: int, high: int) -> Vector2:
	var box: Rect2 = row()
	var x: float = clampf(box.position.x + yard.tile * STEP - yard._roll - (wide - 60) / 2, 3, yard.room().x - 3 - wide)
	var y: float = minf(box.position.y + 2, yard.room().y - FOOT - 5 - high)
	pen.patch("ui_leinen", x, y, wide, high)
	pen.patch("ui_wahl", x - 3, y - 3, wide + 6, high + 6)
	return Vector2(x, y)


func draw_ask(pen: Pen) -> void:
	var ask: Dictionary = yard.tile_now()["act"]["ask"]
	var p: Vector2 = _card(pen, 76, 96)
	Tiles.animal(pen, p.x + 4, p.y + 4, "ui_kachel_wiese_gross", Art.cow(yard.tile_now()["cow"]), yard._view["season"])
	pen.text(p.x + 38, p.y + 46, Pen.fit(ask["top"], 70), Pen.INK, 0)
	pen.title(p.x + 39, p.y + 54, ask["big"], Pen.INK, 0)
	pen.text(p.x + 38, p.y + 66, ask["bottom"], Pen.INK, 0)
	var yes: float = yard._rim.cap(pen, p.x + 6, p.y + 77, "a")
	yes += 2 + pen.text(p.x + 8 + yes, p.y + 81, Texts.say("UI_YES").to_lower(), Pen.INK)
	var no: float = yard._rim.cap_wide("b") + 2 + Pen.width(Texts.say("UI_NO").to_lower())
	var x: float = p.x + 70 - no
	pen.text(x + yard._rim.cap(pen, x, p.y + 77, "b") + 2, p.y + 81, Texts.say("UI_NO").to_lower(), Pen.INK)
	yard.zones["do:a"] = Rect2(p.x + 4, p.y + 75, yes + 2, 17)
	yard.zones["do:b"] = Rect2(x - 1, p.y + 75, no + 2, 17)


## Menge: Pfeile für den Einzelschritt, darunter der Preis und was der Handel am Markt anrichtet.
func draw_count(pen: Pen) -> void:
	var c: Dictionary = yard.tile_now()["act"]["count"]
	var said: Array = c["preview"].call(yard.amount)
	var p: Vector2 = _card(pen, 104, 78)
	pen.text(p.x + 52, p.y + 5, "%s: %s" % [yard.tile_now()["name"], yard.tile_now()["act"]["label"].to_lower()], Pen.BROWN, 0)
	pen.patch("ui_zeile", p.x + 24, p.y + 14, 56, 18)
	pen.title(p.x + 52, p.y + 19, str(yard.amount), Pen.WHITE, 0, Pen.INK)
	for side: Array in [["left", p.x + 6, "ui_minus", yard.amount > int(c["least"])], ["right", p.x + 82, "ui_plus", yard.amount < int(c["most"])]]:
		pen.patch("ui_knopf" if side[3] else "ui_knopf_aus", side[1], p.y + 14, 16, 18)
		pen.centered(side[2], side[1] + 8, p.y + 23, Color.WHITE if side[3] else Color(1, 1, 1, 0.35))
		yard.zones["do:" + side[0]] = Rect2(side[1], p.y + 14, 16, 18)
	pen.text(p.x + 52, p.y + 36, Texts.say("UI_COUNT_OF", {"n": c["most"], "unit": c["unit"]}), Pen.BROWN, 0)
	pen.title(p.x + 52, p.y + 48, said[0], Pen.INK, 0)
	pen.text(p.x + 52, p.y + 64, said[1], Pen.BROWN, 0)


## Y gehalten: alles, was es zu diesem Punkt oder dieser Kachel zu sagen gibt.
func draw_details(pen: Pen) -> void:
	var said: Array = [yard.option()["hint"], yard.option()["reason"]] if yard.mode == "menu" else yard.tile_now()["details"] + [yard.tile_now()["reason"]]
	var lines: Array[String] = []
	for part: String in said:
		if part != "":
			lines.append_array(Pen.wrap(yard._name(part), 226))
	if lines.is_empty():
		return
	var high: int = lines.size() * Pen.LINE + 9
	var x: float = 2
	if yard.mode != "menu" and right_side():
		x = yard.room().x - 242
	var y: float = yard.room().y - FOOT - 2 - high
	pen.patch("ui_leinen", x, y, 240, high)
	for i: int in lines.size():
		pen.text(x + 7, y + 6 + i * Pen.LINE, lines[i], Pen.INK)
