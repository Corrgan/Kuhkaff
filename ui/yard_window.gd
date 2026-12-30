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


## Die Höhe ohne die Knöpfe darunter.
func _base_high() -> float:
	var high: float = (50 if _pictured() else 22) + tile_size().y + 6
	if yard.window.has("note"):
		high += 12
	if yard.window.has("slots"):
		high += HELD_HIGH
	return high


## Alle Handlungen an den Kacheln dieses Fensters.
func _acts() -> Array:
	var out: Array = []
	for t: Dictionary in yard.window["tiles"]:
		out.append(t["act"])
		out.append(t.get("second", {}))
	return out


func _has_cost() -> bool:
	return _acts().any(func(a: Dictionary) -> bool: return a.has("cost") or a.get("count", {}).has("cost") or a.get("pick", []).any(func(o: Dictionary) -> bool: return o.has("cost")))


## Platz für die Knöpfe unter den Kacheln: „alle“ oder was X tut, dazu die Warnung vor dem Kauf.
func _buttons_high() -> float:
	var any: bool = not (yard.window["all"] as Dictionary).is_empty() or yard.window["tiles"].any(func(t: Dictionary) -> bool: return not (t.get("second", {}) as Dictionary).is_empty())
	return (17.0 if any else 0.0) + (10.0 if _has_cost() else 0.0)


## Platz für die Mengenwahl. Unter angenommenen Aufträgen nimmt sie deren Platz.
func _strip_high() -> float:
	if yard.window.has("slots") or not _acts().any(func(a: Dictionary) -> bool: return a.has("count")):
		return 0.0
	# Mit Reserve: so hoch wie die längste Begründung im Fenster.
	var kept: float = 0.0
	for a: Dictionary in _acts():
		if a.get("count", {}).has("kept"):
			kept = maxf(kept, _kept_high(a["count"]["kept"]))
			kept = maxf(kept, _kept_high(Texts.say("UI_KEPT_FREE")))
	if kept > 0:
		return kept - 2.0
	var short: float = 0.0
	for a: Dictionary in _acts():
		short = maxf(short, _short_high(a.get("count", {})))
	return (44.0 if _has_cost() else 34.0) + (10.0 if _acts().any(func(a: Dictionary) -> bool: return a.get("count", {}).get("in_tile", false)) else 0.0) + short


func frame() -> Rect2:
	var wide: int = width()
	var high: float = _base_high()
	# Oben bleibt das Fenster stehen, egal ob gerade gezählt wird.
	var most: float = high + maxf(_buttons_high(), _strip_high())
	var y: float = 66.0 if most <= 122 else 58.0
	y = minf(y, yard.room().y - FOOT - 2 - most)
	var counting: bool = yard.mode == "count" and not yard.window.has("slots")
	# Ohne Reserve an dieser Ware braucht es nur die üblichen Zeilen.
	high += (_count_high() - 2.0 if yard.count_now().has("kept") or yard.count_now().has("said") or yard.count_now().has("short") else minf(_strip_high(), 44.0)) if counting else _buttons_high()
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
		if r.size.x > 0 and yard.mode in ["tiles", "pick", "count"]:
			yard.zone("tile:%d" % i, r)
			_tip(r, yard.window["tiles"][i])
	# Die Pfeile liegen über den angeschnittenen Kacheln.
	if yard.mode in ["tiles", "count"]:
		for way: int in [-1, 1]:
			if _more(way):
				yard.zone("edge:%d" % way, Rect2(row().position.x - 6 if way < 0 else row().end.x - 9, row().position.y, 15, tile_size().y))
	if yard.window.has("taken"):
		_taken(x + box.size.x - 92, beam - 2)
	if yard.window.has("hung"):
		_hung(x + 6, row().position.y)
	if yard.window.has("slots"):
		_held(x, row().end.y + 4, box.size.x)
	# Beim Bieten ragt der Betrag aus der Kachel über die Fußnote.
	# Mitten auf die leere Tafel, wo man die Zettel sucht.
	if yard.window.has("blank"):
		yard._pen.text(x + box.size.x / 2, row().get_center().y - 3, yard.window["blank"], Pen.SAND, 0, Pen.INK)
	if yard.window.has("note") and not _bidding():
		# Sagt die gewählte Kachel selbst etwas, steht das dort.
		var note: String = yard.window["note"]
		if yard.tile < yard.window["tiles"].size():
			note = yard.window["tiles"][yard.tile].get("note", note)
		yard._pen.text(x + box.size.x / 2, y + _base_high() - 11, note, Pen.SAND, 0, Pen.INK)
	if yard.mode == "count":
		_count(box)
	elif yard.mode == "tiles":
		_buttons(box)
	if yard.mode in ["tiles", "count", "ask"]:
		yard._rim.close_button(yard._pen, box.end.x, y)


## Was beim Überfahren einer Kachel dasteht.
func _tip(r: Rect2, t: Dictionary) -> void:
	var lines: Array = (t["details"] as Array).slice(0, 2)
	if t["reason"] != "":
		lines.append(t["reason"])
	elif t["act"].has("label") and yard.mode == "tiles":
		lines.append(Texts.say("UI_TIP_CLICK", {"what": t["act"]["label"]}))
	if not lines.is_empty():
		yard.tip(r, "\n".join(lines))


## Die Knöpfe unter den Kacheln. Was X mit einer Kachel tut, steht unter dieser Kachel: Mit der Maus geht man gerade hinunter.
func _buttons(box: Rect2) -> void:
	var y: float = box.position.y + _base_high() - 3
	var act: Dictionary = yard.tile_now()["act"]
	var warn: String = yard.warning(int(act["cost"])) if act.has("cost") and yard.tile_now()["reason"] == "" else ""
	var more: Dictionary = yard._second()
	if not more.is_empty():
		var own: bool = not (yard.tile_now().get("second", {}) as Dictionary).is_empty()
		var label: String = str(more["label"]) + (": " + Texts.say("UI_TILE_DAY" if int(more["days"]) == 1 else "UI_TILE_DAYS", {"n": more["days"]}) if int(more.get("days", 0)) > 0 else "")
		var wide: float = minf(ceilf(Pen.width(label)) + 14, box.size.x - 8)
		var mid: float = row().position.x + yard.tile * step() - yard._roll + tile_size().x / 2 if own and yard.tile < slots() else box.position.x + box.size.x / 2
		var at: float = clampf(mid - wide / 2, box.position.x + 4, box.end.x - 4 - wide)
		yard._rim.button(yard._pen, Rect2(at, y, wide, 15), label, "x", more["reason"], "knopf", more.get("hint", ""))
		y += 17
	if warn != "":
		yard._pen.text(box.position.x + box.size.x / 2, box.end.y - 9, warn, Pen.WARN, 0, Pen.INK)


## Menge: Knöpfe zum Zählen (gedrückt halten zählt weiter), Preis, Bestätigen und Zurück. Die Kacheln bleiben stehen.
func _count(box: Rect2) -> void:
	var pen: Pen = yard._pen
	var c: Dictionary = yard.count_now()
	var said: Array = c["preview"].call(yard.amount)
	var label: String = c.get("label", (yard.tile_now()["second"] if yard.bidding else yard.tile_now()["act"])["label"])
	var x: float = box.position.x + 4
	var y: float = box.end.y - _count_high() - 3
	pen.fill(x, y, box.size.x - 8, _count_high(), Pen.DARK)
	# Was liegen bleibt und wofür, mit dem Knopf, der es für diesen Verkauf freigibt.
	if c.has("kept"):
		var line: String = Texts.say("UI_KEPT_FREE") if yard.released else c["kept"]
		var rows: Array[String] = Pen.wrap(line, box.size.x - 16)
		for i: int in rows.size():
			pen.text(x + 4, y + 36 + i * Pen.LINE, rows[i], Pen.WARN if yard.released else Pen.SAND, -1, Pen.INK)
		var free: String = Texts.say("UI_KEEP_AGAIN" if yard.released else "UI_KEEP_RELEASE")
		var free_wide: float = ceilf(Pen.width(free)) + 14
		yard._rim.button(pen, Rect2(box.end.x - 4 - 3 - free_wide, y + 37 + rows.size() * Pen.LINE, free_wide, 15), free, "page_next")
	var more: bool = yard.amount < int(c["most"])
	var less: bool = yard.amount > int(c["least"])
	var at: float = x + 3
	var one: int = unit_step()
	for part: Array in [["prev", str(-10 * one), less], ["left", str(-one), less], ["", "", true], ["right", "+%d" % one, more], ["next", "+%d" % (10 * one), more], ["x", Texts.say("UI_DO_MOST"), more]]:
		if part[0] == "x" and c.has("no_most"):
			continue
		if part[0] == "":
			pen.title(at + 17, y + 6, Texts.money(yard.amount, "SHORT") if c.get("in_tile", false) or c.get("money", false) else str(yard.amount), Pen.WHITE, 0, Pen.INK)
			at += 36
			continue
		var wide: float = maxf(20, ceilf(Pen.width(part[1])) + 8)
		yard._rim.button(pen, Rect2(at, y + 2, wide, 15), part[1], part[0], "" if part[2] else " ")
		at += wide + 2
	var buy: String = "%s: %s" % [label, said[0]] if yard.amount > 0 else label
	var wide_buy: float = clampf(ceilf(Pen.width(buy)) + 14, 70, box.size.x - 70)
	yard._rim.button(pen, Rect2(x + 3, y + 19, wide_buy, 15), buy, "a", "" if yard.amount > 0 else c.get("kept", " "), "knopf_messing", said[1])
	yard._rim.button(pen, Rect2(box.end.x - 4 - 3 - 44, y + 19, 44, 15), Texts.say("UI_BACK"), "b")
	if c.has("said"):
		pen.text(box.position.x + box.size.x / 2, y + 37, said[1], Pen.SAND, 0, Pen.INK)
	var under: float = y + 37
	if c.has("short"):
		for line: String in Pen.wrap(c["short"], width() - 16):
			pen.text(box.position.x + box.size.x / 2, under, line, Pen.SAND, 0, Pen.INK)
			under += Pen.LINE
	if c.has("cost"):
		var warn: String = yard.warning(int(c["cost"].call(yard.amount)))
		if warn != "":
			pen.text(box.position.x + box.size.x / 2, under, warn, Pen.WARN, 0, Pen.INK)


## Was „eins“ in der Mengenwahl heißt: Geld zählt in Groschen, Heu in Fudern zu zwölf Bund.
func unit_step() -> int:
	return 1 if yard.count_now().get("money", false) or yard.count_now().get("in_tile", false) else maxi(1, yard.count_now().get("step", 1))


func _count_high() -> float:
	var c: Dictionary = yard.count_now()
	if c.has("kept"):
		return _kept_high(Texts.say("UI_KEPT_FREE") if yard.released else c["kept"])
	return (46.0 if c.has("cost") or c.has("said") else 36.0) + _short_high(c)


func _short_high(c: Dictionary) -> float:
	return float(Pen.wrap(c["short"], width() - 16).size() * Pen.LINE) if c.has("short") else 0.0


func _kept_high(line: String) -> float:
	return 55.0 + Pen.wrap(line, width() - 16).size() * Pen.LINE


## Wie viele Plätze belegt sind, rechts neben dem Titel.
func _taken(x: float, y: float) -> void:
	var taken: int = yard.window["taken"][0]
	var all: int = yard.window["taken"][1]
	yard._pen.fill(x, y, 88, 14, Pen.INK)
	yard._pen.fill(x + 1, y + 1, 86, 12, Pen.DARK)
	# Vier Kästchen teilen sich die Ränder, sonst reichte der Rahmen nicht für den Text.
	var step_: int = 9 if all < 4 else 7
	for i: int in all:
		yard._pen.fill(x + 4 + step_ * i, y + 3, 8, 8, Pen.INK)
		yard._pen.fill(x + 5 + step_ * i, y + 4, 6, 6, Pen.STRAW if i < taken else Pen.BROWN)
	yard._pen.text(x + 6 + step_ * all, y + 4.5, Texts.say("UI_SIDE_TAKEN", {"n": taken, "max": all}), Pen.SAND)


## Die Erwachsenen: gerahmtes Bild, Name, zwei Worte. Nur Anzeige.
func _hung(x: float, y: float) -> void:
	var all: Array = yard.window["hung"]
	for i: int in all.size():
		var at: float = x + 45 * i
		yard._pen.patch("ui_brett_hell", at, y, 43, 56)
		yard._pen.fill(at + 2, y + 2, 39, 52, Pen.INK)
		yard._pen.art(all[i]["face"], at + 3, y + 3)
		if all[i].get("heart", false):
			yard._pen.art("ui_m_herz", at + 32, y + 5)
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
			yard.zone("btn:" + id, Rect2(minf(at, tab), beam - 3, key + label + 2, 16))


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
		# Ein freies Fach tut nichts, darum liegt dort auch kein Rahmen.
		if index == yard.tile and yard.mode != "count" and yard.window["tiles"][index].has("contract"):
			yard._pen.patch("ui_wahl", r.position.x - 3, r.position.y - 3, r.size.x + 6, r.size.y + 6)
		yard.zone("tile:%d" % index, r)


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


## Geht es in dieser Richtung weiter?
func _more(way: int) -> bool:
	return yard._roll > 0 if way < 0 else yard._roll < slots() * step() - int(yard.window.get("gap", 4)) - int(row().size.x)


## Die nächste nicht ganz sichtbare Kachel in dieser Richtung, -1 wenn keine.
func beyond(way: int) -> int:
	for k: int in slots():
		var i: int = k if way > 0 else slots() - 1 - k
		if not whole(i) and (i * step() >= yard._roll) == (way > 0):
			return i
	return -1


## Pfeile an den Rändern, an denen es weitergeht.
func draw_edges(pen: Pen) -> void:
	var box: Rect2 = row()
	var tall: float = tile_size().y
	var y: float = box.position.y + floorf(tall / 2) - 4
	if _more(-1):
		pen.fill(box.position.x - 1, box.position.y - 1, 1, tall + 2, Pen.INK)
		yard._over.draw_texture_rect(Art.frame("ui_pfeil"), Rect2(box.position.x + 1, y, -6, 9), false)
	if _more(1):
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
	if yard.tile_now().has("cow"):
		Tiles.animal(pen, p.x + 4, p.y + 4, "ui_kachel_wiese_gross", Art.cow(yard.tile_now()["cow"]), yard._view["season"])
	else:
		pen.fill(p.x + 11, p.y + 8, 54, 31, Pen.INK)
		pen.centered(yard.tile_now()["picture"], p.x + 38, p.y + 23)
	pen.text(p.x + 38, p.y + 46, Pen.fit(ask["top"], 70), Pen.INK, 0)
	pen.title(p.x + 39, p.y + 54, ask["big"], Pen.INK, 0)
	pen.text(p.x + 38, p.y + 66, ask["bottom"], Pen.INK, 0)
	yard._rim.button(pen, Rect2(p.x + 4, p.y + 77, 33, 15), Texts.say("UI_YES"), "a", "", "knopf_messing")
	yard._rim.button(pen, Rect2(p.x + 39, p.y + 77, 33, 15), Texts.say("UI_NO"), "b")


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
