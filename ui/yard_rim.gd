extends RefCounted
## Rand der Bedienung: Leiste, Porträt, Wimpel, Feierabend, Tastenbilder, Hinweiszeile und Meldung. Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")
const Texts := preload("res://io/texts.gd")

## Höhe des Bereichs, den Leiste und Hinweiszeile verdecken.
const TOP: int = 19
const FOOT: int = 16
## So lange muss Feierabend gehalten werden. Wer kürzer als TAP_MSEC drückt, will ins Menü.
## Schmaler als das lohnt sich eine Meldung neben den Hinweisen nicht.
const NOTE_NARROW: float = 90.0
const HOLD_MSEC: int = 1000
## Tasten je Befehl: [Bild am Controller, Aufschrift auf der Tastatur]
const CAPS: Dictionary = {"a": ["ui_taste_a", "UI_KEY_ENTER"], "b": ["ui_taste_b", "UI_KEY_ESCAPE"], "x": ["ui_taste_x", "X"], "info": ["ui_taste_y", "I"], "ways": ["ui_taste_kreuz", "UI_KEY_ARROWS"],
	"page_prev": ["ui_taste_lb", "Q"], "page_next": ["ui_taste_rb", "E"], "prev": ["ui_taste_lt", "UI_KEY_TAB_BACK"], "next": ["ui_taste_rt", "UI_KEY_TAB"], "esc": ["ui_taste_menue", "UI_KEY_ESCAPE"], "hold": ["ui_taste_menue", "F"]}

var yard: Control


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func draw_bar(more: bool) -> void:
	var w: float = yard.room().x
	var h: int = 28 if more else TOP
	yard._pen.patch("ui_brett", -1, -1, w + 2, h + 1)
	yard._pen.fill(0, h - 2, w, 1, Pen.DARK)
	yard._pen.fill(0, h - 1, w, 1, Pen.INK)
	yard._solid.append(Rect2(0, 0, w, h))
	var me: Dictionary = yard._view["me"]
	var changed: Dictionary = yard.game.changes()
	yard._pen.art("muenze", 40, 3)
	_number(54, Texts.money(me["money"], "SHORT"), 47, Pen.WHITE)
	if more and int(changed.get("money", 0)) != 0:
		yard._pen.text(54, 18.5, ("+" if changed["money"] > 0 else "") + Texts.money(changed["money"], "SHORT"), Pen.GOOD if changed["money"] > 0 else Pen.WARN, -1, Pen.INK)
	var x: int = 106
	var stock: Dictionary = me["stock"]
	for f: Array in [["tage", me["days"], "days"], ["roggen", stock["rye"], "rye"], ["hafer", stock["oats"], "oats"], ["heu", stock["hay"], "hay"], ["milch", stock["milk"], "milk"], ["mist", me["manure"], "manure"],
			["ansehen", me["reputation"], "reputation"], ["gunst", me["favor"], "favor"]]:
		yard._pen.centered("ui_" + f[0], x + 8, 9)
		_number(x + 18, str(f[1]), 19, Pen.WARN if int(f[1]) == 0 else Pen.WHITE)
		var by: int = changed.get(f[2], 0)
		if more and by != 0:
			yard._pen.text(x + 18, 18.5, "%+d" % by, Pen.GOOD if by > 0 else Pen.WARN, -1, Pen.INK)
		x += 38
	yard._pen.art("ui_jahresrad", w - 68, 1)
	var dot: Array = [[3, 3], [11, 3], [11, 11], [3, 11]][yard._view["season"]]
	yard._pen.fill(w - 69 + dot[0], dot[1], 3, 3, Pen.INK)
	yard._pen.fill(w - 68 + dot[0], 1 + dot[1], 1, 1, Pen.WHITE)
	yard._pen.text(w - 49, 6.5, Texts.say("UI_YEAR", {"n": int(yard._view["year"]) + 1}), Pen.LINEN, -1, Pen.INK)
	if more:
		yard._pen.text(w - 49, 18.5, Texts.say("UI_ROUND", {"n": int(yard._view["round"]) + 1, "all": yard._view["rounds"]}), Pen.SAND, -1, Pen.INK)


## Große Ziffern, solange der Platz reicht, sonst die kleine Schrift.
func _number(x: float, line: String, wide: float, color: Color) -> void:
	if Pen.title_width(line) <= wide:
		yard._pen.title(x, 5, line, color, -1, Pen.INK)
	else:
		yard._pen.text(x, 7, line, color, -1, Pen.INK)


func draw_head(lower: int) -> void:
	var own: Dictionary = yard._view["farms"][yard._view["farm"]]
	var y: int = 18 + lower
	yard._pen.patch("ui_brett", 33, y, 108, 15)
	yard._pen.cloth(38, y + 3, 8, own["shirt"], own["shirt_check"])
	var name: String = yard._short(yard._name(yard._view["me"]["name"]))
	if Pen.title_width(name) <= 86:
		yard._pen.title(50, y + 4, name, Pen.LINEN, -1, Pen.INK)
	else:
		yard._pen.text(50, y + 5.5, Pen.fit(name, 86), Pen.LINEN, -1, Pen.INK)
	yard._pen.art("ui_portraet_rahmen", 1, 0)
	yard._pen.fill(4, 3, 28, 31, Pen.INK)
	yard._pen.art("ui_portraet_%d" % posmod(own["shirt"], 8), 5, 4)
	_level(yard._view["me"]["talents"])
	yard._solid.append(Rect2(0, 0, 36, 42))
	yard._solid.append(Rect2(33, y, 108, 15))


## Am Porträt: Stufe unten rechts, darunter der schmale XP-Balken. Freier Punkt = goldener Rahmen.
func _level(t: Dictionary) -> void:
	var pen: Pen = yard._pen
	if int(t["points"]) > 0:
		pen.edge(3, 2, 30, 33, Pen.STRAW)
		pen.edge(2, 1, 32, 35, Color("#fce596"))
	pen.fill(1, 36, 34, 6, Pen.INK)
	pen.fill(2, 37, 32, 4, Pen.DARK)
	pen.fill(2, 37, roundf(32 * clampf(float(t["xp_into"]) / maxf(1, t["xp_next"]), 0, 1)), 4, Color("#cc9843"))
	var n: int = t["level"]
	var wide: int = maxi(11, int(Pen.title_width(str(n))) + 5)
	pen.fill(35 - wide, 24, wide, 13, Pen.INK)
	pen.fill(36 - wide, 25, wide - 2, 11, Pen.STRAW)
	pen.title(35 - wide + wide / 2 + 1, 27, str(n), Pen.INK, 0)


func draw_pennants(lower: int) -> void:
	var x: int = 150
	var lit: Array = yard._flash[0] if Time.get_ticks_msec() < int(yard._flash[1]) else []
	for kind: String in Places.PENNANTS:
		var n: int = 0
		for p: Dictionary in yard.everywhere:
			n = p["pennants"].get(kind, n)
		if n == 0:
			continue
		var y: int = 18 + lower
		var parts: Array = Places.PENNANTS[kind]
		yard._pen.art(parts[0], x - 2, y, Color(1.45, 1.45, 1.3) if lit.has(kind) else Color.WHITE)
		if yard.info:
			yard._pen.centered(parts[2], x + 10, y + 9)
			if n > 0:
				yard._pen.text(x + 10, y + 14.5, str(n), Pen.WHITE, 0, Color.TRANSPARENT, Pen.INK)
		else:
			yard._pen.centered(parts[1], x + 10, y + 12)
		if lit.has(kind):
			yard._pen.edge(x - 1, y + 3, 22, 24, Pen.WHITE, 1)
		yard._solid.append(Rect2(x - 2, y, 24, 26))
		x += 22


func draw_end(lower: int) -> void:
	var x: float = yard.room().x - 110
	var y: int = 18 + lower
	yard._pen.patch("ui_knopf_messing", x, y, 109, 24)
	if yard.held_since >= 0:
		var part: float = clampf(float(Time.get_ticks_msec() - yard.held_since) / HOLD_MSEC, 0, 1)
		yard._pen.fill(x + 2, y + 2, roundf(105 * part), 20, Color("#fce596"))
		yard._pen.fill(x + 2, y + 20, 105, 2, Pen.BROWN)
		yard._pen.fill(x + 2, y + 20, roundf(105 * part), 2, Pen.RED)
	yard._pen.art("ui_glocke", x + 4, y + 3)
	yard._pen.title(x + 24, y + 4, Texts.say("UI_END"), Pen.INK)
	yard._pen.text(x + 24, y + 14, Texts.say("UI_END_HOLD"), Pen.BROWN)
	cap(yard._pen, x + (91 if yard.pad else 92), y + 5, "hold")
	yard.zones["end"] = Rect2(x, y, 109, 24)


## Eine Taste. Liefert die Breite.
func cap(pen: Pen, x: float, y: float, id: String) -> float:
	if yard.pad:
		var art: String = CAPS[id][0]
		pen.art(art, x, y + (1 if int(Art.entry(art)["size"][1]) == 11 else 0))
		return int(Art.entry(art)["size"][0])
	var line: String = _cap_line(id)
	var wide: float = maxf(13, ceilf(Pen.width(line)) + 7)
	pen.patch("ui_taste_leer", x, y, wide, 13)
	pen.text(x + wide / 2, y + 3.5, line, Pen.INK, 0)
	return wide


func _cap_line(id: String) -> String:
	return Texts.say(CAPS[id][1]) if str(CAPS[id][1]).begins_with("UI_") else CAPS[id][1]


func cap_wide(id: String) -> float:
	return int(Art.entry(CAPS[id][0])["size"][0]) if yard.pad else maxf(13, ceilf(Pen.width(_cap_line(id))) + 7)


## Zeichnet die Hinweiszeile unten rechts und liefert ihre linke Kante.
func draw_hints() -> float:
	var all: Array = yard.hints()
	var wide: float = -1
	for h: Array in all:
		for key: String in h[0]:
			wide += cap_wide(key) + 1
		wide += 3 + ceilf(Pen.width(h[1])) + 9 + (15 + ceilf(Pen.width(str(h[2]))) if h[2] > 0 else 0.0)
	var y: float = yard.room().y - FOOT
	var x: float = yard.room().x - 2 - wide
	_foot_box(x, y, wide)
	var left: float = x
	x += 4
	for h: Array in all:
		var from: float = x
		for key: String in h[0]:
			var w: float = cap(yard._pen, x, y + 1, key)
			if (h[0] as Array).size() > 1:
				yard.zones["do:" + key] = Rect2(x, y, w, 15)
			x += w + 1
		x += 3
		x += ceilf(yard._pen.text(x, y + 5, h[1], Pen.WHITE)) + 9
		if h[2] > 0:
			yard._pen.art("ui_k_tag", x - 6, y + 2)
			x += 15 + ceilf(yard._pen.text(x + 7, y + 5, str(h[2]), Pen.WHITE))
		if (h[0] as Array).size() == 1 and h[0][0] != "ways":
			yard.zones["do:" + h[0][0]] = Rect2(from - 3, y, x - from - 3, 15)
	if yard.mode == "yard" and not yard.info:
		left = _draw_place_switch(left, y)
	return left


func _foot_box(x: float, y: float, wide: float) -> void:
	yard._pen.fill(x, y, wide, 15, Pen.INK)
	yard._pen.fill(x + 1, y + 1, wide - 2, 13, Pen.DARK)
	yard._pen.fill(x + 1, y + 1, wide - 2, 1, Pen.BROWN)
	yard._solid.append(Rect2(x, y, wide, 15))


## Links neben der Hinweiszeile: wo man ist und mit welchen Tasten man weiterkommt.
func _draw_place_switch(right: float, y: float) -> float:
	var name: String = Texts.say("UI_LOC_" + yard.location.to_upper())
	var key: float = cap_wide("page_prev")
	var text: float = 0
	for id: String in Places.ORDER:
		text = maxf(text, ceilf(Pen.width(Texts.say("UI_LOC_" + id.to_upper()))))
	var wide: float = 2 * key + text + 16
	var x: float = right - 3 - wide
	_foot_box(x, y, wide)
	cap(yard._pen, x + 3, y + 1, "page_prev")
	yard._pen.text(x + wide / 2, y + 5, name, Pen.WHITE, 0)
	cap(yard._pen, x + wide - 3 - key, y + 1, "page_next")
	yard.zones["do:page_prev"] = Rect2(x, y, wide / 2, 15)
	yard.zones["do:page_next"] = Rect2(x + wide / 2, y, wide / 2, 15)
	return x


## Unten links: warum etwas nicht geht, sonst die letzte Meldung, sonst das Wetter.
func draw_note(limit: float) -> void:
	var line: String = ""
	var icon: String = "ui_warnung"
	if yard.game.awake and Time.get_ticks_msec() < int(yard._note[1]):
		line = yard._note[0]
	elif not yard.game.awake:
		line = Texts.say("UI_BUSY")
		icon = "ui_k_tag"
	elif yard._answer != "":
		line = yard._answer
		icon = "ui_k_krug"
	elif yard.mode in ["menu", "pick"]:
		line = yard.option()["reason"]
	elif yard.mode == "tiles":
		line = yard.tile_now()["reason"]
	var pressing: bool = line != ""
	if line == "":
		if yard.mode != "yard":
			return
		var last: Array = yard.game.last_event()
		line = last[1]
		icon = last[0]
	line = yard._name(line)
	# Keine Meldung wird abgeschnitten: neben den Hinweisen höchstens zwei Zeilen, sonst darüber in ganzer Breite.
	var y: float = yard.room().y - FOOT
	var free: float = limit - 4 - 21 - 2
	var rows: Array[String] = Pen.wrap(line, free) if free >= NOTE_NARROW else ([] as Array[String])
	if rows.is_empty() or rows.size() > 2:
		y -= 17
		rows = Pen.wrap(line, yard.room().x - 27)
	var wide: float = 0
	for row: String in rows:
		wide = maxf(wide, ceilf(Pen.width(row)))
	var high: float = 15 + 9 * (rows.size() - 1)
	y -= high - 15
	yard._pen.fill(2, y, 21 + wide, high, Pen.INK)
	yard._pen.fill(3, y + 1, 19 + wide, high - 2, Pen.DARK)
	yard._pen.fill(3, y + 1, 19 + wide, 1, Pen.BROWN)
	yard._solid.append(Rect2(2, y, 21 + wide, high))
	yard._pen.centered(icon, 10, y + 7)
	for i: int in rows.size():
		yard._pen.text(19, y + 5 + 9 * i, rows[i], Pen.LINEN)
