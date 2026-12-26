extends RefCounted
## Kachelfenster eines Orts: Maße, Rollen, Streifen, Pfeile, Rückfrage, Menge und Erklärung. Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Tiles := preload("res://ui/tiles.gd")
const Texts := preload("res://io/texts.gd")

const FOOT: int = preload("res://ui/yard_rim.gd").FOOT

var yard: Control


func _init(owner_yard: Control) -> void:
	yard = owner_yard


## Höhe des Balkens unter dem Titelbild und der Zeile darunter, in der die Kacheln beginnen.
const PICTURE_HIGH: int = 34
const HELD_HIGH: int = 44


func tile_size() -> Vector2:
	return yard.window.get("size", Tiles.SIZE)


func step() -> int:
	return int(tile_size().x) + int(yard.window.get("gap", 4))


func width() -> int:
	return int(yard.window.get("wide", 200 if yard.window["tiles"].size() <= 3 else 216))


## So viele Kacheln stehen in der Reihe, die rollt.
func slots() -> int:
	return yard.window.get("slots", yard.window["tiles"].size())


func _pictured() -> bool:
	return yard.window.has("banner") and yard.window["banner"] != "" or not (yard.window["shed"] as Array).is_empty()


func _bidding() -> bool:
	return yard.mode == "count" and yard.count_now().get("in_tile", false)


## Steht das Fenster rechts? Nur wenn das Gebäude so nah am linken Kartenrand liegt, dass es sonst dahinter verschwände.
func right_side() -> bool:
	var r: Rect2 = yard.map.place_of(yard.at)
	return r.get_center().x - (2 + width()) * yard._per_point() - minf(r.size.x / 2, 50) < 0


func frame() -> Rect2:
	var wide: int = width()
	var high: float = (50 if _pictured() else 22) + tile_size().y + 6
	if yard.window.has("note"):
		high += 12
	if yard.window.has("slots"):
		high += HELD_HIGH
	if _bidding():
		high += 10
	var y: float = 66.0 if high <= 122 else 58.0
	y = minf(y, yard.room().y - FOOT - 2 - high)
	return Rect2(yard.room().x - 2 - wide if right_side() else 2.0, y, wide, high)


## Breite, die die Bilder an der Wand links von der Reihe brauchen.
func _hung_wide() -> int:
	var hung: Array = yard.window.get("hung", [])
	return 0 if hung.is_empty() else 45 * hung.size() + 4


func row() -> Rect2:
	var box: Rect2 = frame()
	return Rect2(box.position.x + 6 + _hung_wide(), box.position.y + (50 if _pictured() else 22), box.size.x - 12 - _hung_wide(), tile_size().y + (10 if _bidding() else 0))


## Legt den Streifen mit den Kacheln dorthin, wo das Fenster ist. Er schneidet ab, was darüber hinausrollt.
func arrange() -> void:
	yard._strip.visible = not yard.game.away() and yard.mode in ["tiles", "ask", "count", "pick"]
	if not yard._strip.visible:
		return
	var box: Rect2 = row()
	var gap: int = step() - int(tile_size().x)
	var most: int = slots() * step() - gap - int(box.size.x)
	var shown: int = mini(yard.tile, slots() - 1)
	var peek: int = clampi((int(box.size.x) - int(tile_size().x)) / 2 - gap, 0, 20)
	if most <= 0:
		# Weniger Kacheln als Platz: in die Mitte.
		yard._roll = most / 2
	else:
		yard._roll = clampi(clampi(yard._roll, (shown + 1) * step() + peek - int(box.size.x), shown * step() - peek), 0, most)
	var left: int = 0 if yard._roll > 0 else 3
	var right: int = 0 if yard._roll < most else 3
	yard._strip.position = (box.position - Vector2(left, 3)) * yard.unit()
	yard._strip.size = (box.size + Vector2(left + right, 6)) * yard.unit()
	yard._strip.set_meta("from", box.position - Vector2(yard._roll, 0) - (box.position - Vector2(left, 3)))


func whole(i: int) -> bool:
	return i >= slots() or i * step() >= yard._roll and i * step() + tile_size().x <= yard._roll + row().size.x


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
	elif _pictured():
		_banner(x + 4, y + 4, box.size.x - 8)
		beam = y + 33
	yard._pen.patch("ui_brett_hell", x + 3, beam, box.size.x - 6, 7)
	var name: String = yard._short(yard._name(yard.window["title"]))
	var half: int = (int(Pen.title_width(name)) + 14) / 2
	yard._pen.patch("ui_brett", x + floorf(box.size.x / 2) - half, beam - 2, 2 * half, 15)
	yard._pen.title(x + floorf(box.size.x / 2), beam + 2, name, Pen.LINEN, 0, Pen.INK)
	if yard.window.has("pages"):
		_tabs(x, beam, box.size.x)
	for i: int in slots():
		var r := Rect2(row().position + Vector2(i * step() - yard._roll, 0), tile_size()).intersection(row())
		if r.size.x > 0 and yard.mode in ["tiles", "pick"]:
			yard.zones["tile:%d" % i] = r
	if _bidding():
		var at: Vector2 = row().position + Vector2(yard.tile * step() - yard._roll, tile_size().y - 4)
		yard.zones["do:left"] = Rect2(at + Vector2(3, 0), Vector2(14, 12))
		yard.zones["do:right"] = Rect2(at + Vector2(tile_size().x - 17, 0), Vector2(14, 12))
	if yard.window.has("hung"):
		_hung(x + 6, row().position.y)
	if yard.window.has("slots"):
		_held(x, row().end.y + 4, box.size.x)
	if yard.window.has("note"):
		yard._pen.text(x + box.size.x / 2, box.end.y - 11, yard.window["note"], Pen.SAND, 0, Pen.INK)


## Die Erwachsenen: gerahmtes Bild, Name, zwei Worte. Nur Anzeige.
func _hung(x: float, y: float) -> void:
	var all: Array = yard.window["hung"]
	for i: int in all.size():
		var at: float = x + 45 * i
		yard._pen.patch("ui_brett_hell", at, y, 43, 56)
		yard._pen.fill(at + 2, y + 2, 39, 52, Pen.INK)
		yard._pen.art(all[i]["face"], at + 3, y + 3)
		yard._pen.text(at + 22, y + 59, Pen.fit(yard._name(all[i]["name"]), 44), Pen.STRAW, 0, Pen.INK)
		for j: int in all[i]["lines"].size():
			yard._pen.text(at + 21.5, y + 70 + 9 * j, all[i]["lines"][j], Pen.SAND, 0, Pen.INK)
	yard._pen.fill(x + 45 * all.size(), y, 1, tile_size().y, Pen.INK)


func _banner(x: float, y: float, wide: float) -> void:
	yard._pen.edge(x - 2, y - 2, wide + 4, PICTURE_HIGH + 4, Color("#a87144"))
	yard._pen.edge(x - 1, y - 1, wide + 2, PICTURE_HIGH + 2, Pen.INK)
	var picture: String = yard.window["banner"]
	if yard.mode != "yard" and yard.tile < yard.window["tiles"].size() and yard.window["tiles"][yard.tile].has("banner"):
		picture = yard.window["tiles"][yard.tile]["banner"]
	var texture: Texture2D = Art.frame(picture)
	var part: float = minf(wide, texture.get_width())
	yard._pen.cut(texture, Rect2(0, 0, part, PICTURE_HIGH), x + floorf((wide - part) / 2), y)


## Die beiden Seiten eines Fensters auf dem Balken, außen die Taste, mit der man wechselt.
func _tabs(x: float, beam: float, wide: float) -> void:
	var pages: Array = yard.window["pages"]
	for side: int in 2:
		var id: String = "page_prev" if side == 0 else "page_next"
		var label: float = ceilf(Pen.width(pages[side])) + 10
		var key: float = yard._rim.cap_wide(id)
		var at: float = x + 4 if side == 0 else x + wide - 4 - key
		var tab: float = at + key + 2 if side == 0 else at - 2 - label
		yard._rim.cap(yard._pen, at, beam - 1, id)
		var on: bool = int(yard.window["page"]) == side
		yard._pen.patch("ui_leinen" if on else "ui_brett_dunkel", tab, beam - 2, label, 14)
		yard._pen.text(tab + label / 2, beam + 2.5, pages[side], Pen.INK if on else Pen.SAND, 0)
		if yard.mode == "tiles":
			yard.zones["do:" + id] = Rect2(minf(at, tab), beam - 3, key + label + 2, 16)


## Die angenommenen Aufträge unter der Reihe.
func _held(x: float, y: float, wide: float) -> void:
	yard._pen.fill(x + 4, y, wide - 8, HELD_HIGH - 4, Pen.DARK)
	yard._pen.text(x + 8, y + 3, Texts.say("UI_HELD"), Pen.SAND, -1, Pen.INK)
	var count: int = yard.window["tiles"].size() - slots()
	var each: float = floorf((wide - 16 - 4 * (count - 1)) / count)
	for i: int in count:
		var r := Rect2(x + 8 + i * (each + 4), y + 13, each, 24)
		var index: int = slots() + i
		Tiles.held(yard._pen, r, yard.window["tiles"][index])
		if index == yard.tile and yard.mode != "count":
			yard._pen.patch("ui_wahl", r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6)
		yard.zones["tile:%d" % index] = r


func draw_strip() -> void:
	if not yard.mode in ["tiles", "ask", "count", "pick"]:
		return
	var pen: Pen = yard._brush(yard._strip)
	var from: Vector2 = yard._strip.get_meta("from")
	var size: Vector2 = tile_size()
	for i: int in slots():
		var t: Dictionary = yard.window["tiles"][i]
		var bid: Array = []
		if i == yard.tile and _bidding():
			var c: Dictionary = yard.count_now()
			bid = c["preview"].call(yard.amount)
		Tiles.draw(pen, from.x + i * step(), from.y, t, i == yard.tile, yard._short(yard._name(t["name"])), yard._view["season"], size, bid)
	if _bidding():
		var left: float = from.x + yard.tile * step()
		pen.patch("ui_wahl", left - 3, from.y - 3, size.x + 6, size.y + 16)
	# Sonst liegt die große Kachel darüber, und vom Rahmen guckte nur ein Strich heraus.
	elif yard.mode in ["tiles", "pick"] and yard.tile < slots():
		pen.patch("ui_wahl", from.x + yard.tile * step() - 3, from.y - 3, size.x + 6, size.y + 6)


## Pfeile an den Rändern, an denen es weitergeht.
func draw_edges(pen: Pen) -> void:
	var box: Rect2 = row()
	var tall: float = tile_size().y
	var y: float = box.position.y + floorf(tall / 2) - 4
	if yard._roll > 0:
		pen.fill(box.position.x - 1, box.position.y - 1, 1, tall + 2, Pen.INK)
		yard._over.draw_texture_rect(Art.frame("ui_pfeil"), Rect2(box.position.x + 1, y, -6, 9), false)
	if yard._roll < slots() * step() - int(yard.window.get("gap", 4)) - int(box.size.x):
		pen.fill(box.end.x, box.position.y - 1, 1, tall + 2, Pen.INK)
		pen.art("ui_pfeil", box.end.x - 7, y)


## Große Kachel über der gewählten. Liefert ihre linke obere Ecke.
func _card(pen: Pen, wide: int, high: int) -> Vector2:
	var box: Rect2 = row()
	var x: float = clampf(box.position.x + yard.tile * step() - yard._roll - (wide - tile_size().x) / 2, 3, yard.room().x - 3 - wide)
	if yard.tile >= slots():
		x = clampf(box.position.x + (box.size.x - wide) / 2, 3, yard.room().x - 3 - wide)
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
