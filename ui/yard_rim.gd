extends RefCounted
## Rand der Bedienung: Leiste, Porträt, Wimpel, Feierabend, Tastenbilder, Hinweiszeile und Meldung. Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Places := preload("res://ui/places.gd")
const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")

## Höhe des Bereichs, den Leiste und Hinweiszeile verdecken.
const TOP: int = 19
const FOOT: int = 16
## So viel tiefer hängen Namensschild, Wimpel und Feierabend bei Info: gerade unter den Namen der Vorräte.
const MORE: int = 14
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
	var h: int = 27 + MORE if more else TOP
	yard._pen.patch("ui_brett", -1, -1, w + 2, h + 1)
	yard._pen.fill(0, h - 2, w, 1, Pen.DARK)
	yard._pen.fill(0, h - 1, w, 1, Pen.INK)
	yard._solid.append(Rect2(0, 0, w, h))
	var me: Dictionary = yard._view["me"]
	var changed: Dictionary = yard.game.changes()
	yard._pen.art("muenze", 40, 3)
	var tag: String = Words.due_tag(yard.game.data, yard._view)
	if tag != "":
		var over: int = maxi(Words.due_shown(yard.game.data, yard._view), Words.rent_ahead(yard._view))
		yard._pen.text(54, 3, Texts.money(me["money"], "SHORT"), Pen.WHITE, -1, Pen.INK)
		yard._pen.text(54, 11.5, tag, Pen.WARN if over > int(me["money"]) else Pen.SAND, -1, Pen.INK)
	else:
		_number(54, Texts.money(me["money"], "SHORT"), 47, Pen.WHITE)
	var about: String = Texts.say("UI_TIP_MONEY")
	for part: Array in Words.due(yard.game.data, yard._view):
		about += "\n" + Texts.say(part[0], {"money_text": Texts.money(part[1], "SHORT")})
	if Words.rent_ahead(yard._view) > 0 and (yard._view["bailiff"] as Dictionary).get("answer", "") == "":
		about += "\n" + Texts.say("UI_DUE_AUTUMN", {"money_text": Texts.money(Words.rent_ahead(yard._view), "SHORT")})
	yard.tip(Rect2(38, 0, 66, TOP), about + _since(changed.get("money", 0), true))
	if more:
		yard._pen.text(54, 25, Texts.say("UI_BAR_MONEY"), Pen.LINEN, -1, Pen.INK)
	if more and int(changed.get("money", 0)) != 0:
		yard._pen.text(54, 18.5, ("+" if changed["money"] > 0 else "") + Texts.money(changed["money"], "SHORT"), Pen.GOOD if changed["money"] > 0 else Pen.WARN, -1, Pen.INK)
	var x: int = 106
	var stock: Dictionary = me["stock"]
	for f: Array in [["tage", me["days"], "days"], ["roggen", stock["rye"], "rye"], ["hafer", stock["oats"], "oats"], ["heu", stock["hay"], "hay"], ["milch", stock["milk"], "milk"], ["mist", me["manure"], "manure"],
			["ansehen", me["reputation"], "reputation"], ["gunst", me["favor"], "favor"]]:
		yard._pen.centered("ui_" + f[0], x + 8, 9)
		_number(x + 18, str(f[1]), 19, Pen.WARN if int(f[1]) == 0 else Pen.WHITE)
		var by: int = changed.get(f[2], 0)
		yard.tip(Rect2(x, 0, 38, TOP), Texts.say("UI_TIP_" + str(f[2]).to_upper()) + _since(by, false))
		if more:
			yard._pen.text(x, 25, Texts.say("UI_BAR_" + str(f[2]).to_upper()), Pen.LINEN, -1, Pen.INK)
		if more and by != 0:
			yard._pen.text(x + 18, 18.5, "%+d" % by, Pen.GOOD if by > 0 else Pen.WARN, -1, Pen.INK)
		x += 38
	yard._pen.art("ui_jahresrad", w - 68, 1)
	var dot: Array = [[3, 3], [11, 3], [11, 11], [3, 11]][yard._view["season"]]
	yard._pen.fill(w - 69 + dot[0], dot[1], 3, 3, Pen.INK)
	yard._pen.fill(w - 68 + dot[0], 1 + dot[1], 1, 1, Pen.WHITE)
	yard._pen.text(w - 49, 6.5, Texts.say("UI_YEAR", {"n": int(yard._view["year"]) + 1}), Pen.LINEN, -1, Pen.INK)
	var round_: Dictionary = {"n": int(yard._view["round"]) + 1, "all": yard._view["rounds"]}
	if more:
		yard._pen.text(w - 49, 18.5, Texts.say("UI_ROUND", round_), Pen.SAND, -1, Pen.INK)
	var year := Rect2(w - 72, 0, 70, TOP)
	yard.zone("btn:news", year)
	yard.tip(year, Texts.say("UI_TIP_YEAR", {"season": "SEASON_%d" % int(yard._view["season"]), "year": int(yard._view["year"]) + 1}) + " " + Texts.say("UI_ROUND", round_) + ". " + Texts.say("UI_TIP_NEWS"))


func _since(by: int, money: bool) -> String:
	return "" if by == 0 else "\n" + Texts.say("UI_TIP_SINCE", {"by": ("+" if by > 0 else "") + (Texts.money(by, "SHORT") if money else str(by))})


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
	yard._pen.art(Art.portrait(own["figure"], own["shirt"], own["look"]), 5, 4)
	_level(yard._view["me"]["talents"])
	var t: Dictionary = yard._view["me"]["talents"]
	yard.zone("btn:talents", Rect2(0, 0, 36, 42))
	var tip: String = Texts.say("UI_TIP_HEAD", {"n": t["level"], "have": t["xp_into"], "need": t["xp_next"], "points": t["points"]})
	var hof: int = yard._view["me"].get("hof", {}).get("points", 0)
	if hof > 0:
		_hof_points(hof)
		tip += "\n" + Texts.say("UI_HOF_POINTS_ONE" if hof == 1 else "UI_HOF_POINTS", {"n": hof})
	var nature: Dictionary = yard._view["me"]["nature"]
	if not nature.is_empty():
		tip += "\n" + "\n".join([Texts.say("UI_TIP_NATURE", {"name": "TRAIT_" + str(nature["id"]).to_upper()})] + Words.nature(nature))
	yard.tip(Rect2(0, 0, 36, 42), tip)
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


## Am Porträt oben links: freie Punkte des Hofs, grün wie das Band „bleibt am Hof“ im Fenster.
func _hof_points(n: int) -> void:
	var wide: int = maxi(11, int(Pen.title_width(str(n))) + 5)
	yard._pen.fill(1, 0, wide, 13, Pen.INK)
	yard._pen.fill(2, 1, wide - 2, 11, preload("res://ui/yard_talents.gd").GREEN)
	yard._pen.title(1 + wide / 2 + 1, 3, str(n), Pen.WHITE, 0)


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
		yard.zone("pennant:" + kind, Rect2(x - 2, y, 22, 26))
		yard.tip(Rect2(x - 2, y, 22, 26), Texts.say("UI_TIP_PENNANT_" + kind.to_upper(), {"n": maxi(n, 0)}) + " " + Texts.say("UI_TIP_GO"))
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
	yard.zone("end", Rect2(x, y, 109, 24))
	# Bei „Noch offen“ hängt die Liste direkt darunter, das Schild läge darauf.
	if yard.mode != "work":
		yard.tip(yard.zones["end"], Texts.say("UI_TIP_END"))
	if yard.mode == "yard":
		var menu := Rect2(yard.room().x - 41, y + 27, 40, 14)
		button(yard._pen, menu, Texts.say("UI_MENU"), "esc")
		yard._solid.append(menu)


## Ein Knopf mit Aufschrift im Fenster selbst, für die Maus. kind: "knopf" oder "knopf_messing" (das Wichtigste). reason != "" = grau.
## id ist der Befehl (a, b, x, page_prev …).
func button(pen: Pen, r: Rect2, label: String, id: String, reason: String = "", kind: String = "knopf", hint: String = "") -> void:
	var off: bool = reason != ""
	var bright: bool = kind == "knopf_messing" and not off
	pen.patch("ui_knopf_aus" if off else "ui_" + kind, r.position.x, r.position.y, r.size.x, r.size.y)
	pen.text(r.position.x + r.size.x / 2, r.position.y + floorf((r.size.y - 5) / 2), Pen.fit(label, r.size.x - 4), Pen.SAND if off else Pen.INK if bright else Pen.WHITE, 0, Color.TRANSPARENT if bright else Pen.INK)
	yard.zone("btn:" + id, r)
	if off:
		yard.off_zones["btn:" + id] = true
	var said: Array = [hint, reason].filter(func(s: String) -> bool: return s.strip_edges() != "")
	if not said.is_empty():
		yard.tip(r, " ".join(said))


## Das Kreuz oben rechts an jedem Fenster.
func close_button(pen: Pen, box_end: float, y: float) -> void:
	var r := Rect2(box_end - 15, y + 2, 13, 13)
	pen.patch("ui_knopf", r.position.x, r.position.y, r.size.x, r.size.y)
	for i: int in 5:
		pen.fill(r.position.x + 4 + i, r.position.y + 4 + i, 1, 1, Pen.WHITE)
		pen.fill(r.position.x + 8 - i, r.position.y + 4 + i, 1, 1, Pen.WHITE)
	yard.zone("btn:b:close", r)
	yard.tip(r, Texts.say("UI_TIP_CLOSE"))


## Was unter den Zeilen steht: wie viel noch offen ist, wenn nicht alles passt, dann der Blick voraus.
func work_notes() -> Array:
	var out: Array = yard.game.ahead()
	if yard.list_more() > 0:
		out.push_front(Texts.say("UI_WORK_MORE", {"n": yard.list_more()}))
	return out


## Die offene Arbeit unter dem Feierabend-Knopf.
func draw_work() -> void:
	var work: Array = yard.list_rows()
	var ahead: Array = work_notes()
	var said: Array = work.map(func(w: Dictionary) -> String: return Texts.say("UI_DONE_ROW", {"what": w["text"]}) if w.get("done", false) else w["text"])
	var wide: float = 110
	for line: String in said:
		wide = maxf(wide, ceilf(Pen.width(line)) + 24)
	for line: String in ahead:
		wide = maxf(wide, ceilf(Pen.width(line)) + 16)
	var x: float = yard.room().x - 2 - wide
	var y: float = 46
	var high: float = 18 * work.size() + 36 + (ahead.size() * Pen.LINE + 4 if not ahead.is_empty() else 0.0)
	yard._pen.patch("ui_brett_dunkel", x, y, wide, high)
	yard._solid.append(Rect2(x, y, wide, high))
	yard._pen.text(x + 8, y + 5, Texts.say("UI_WORK_HEAD"), Pen.SAND, -1, Pen.INK)
	for i: int in work.size():
		var r := Rect2(x + 4, y + 14 + 18 * i, wide - 8, 16)
		var done: bool = work[i].get("done", false)
		button(yard._pen, r, said[i], "work%d" % i, " " if done else "", "knopf_messing" if i == yard.choice and not done else "knopf")
		yard.zones.erase("btn:work%d" % i)
		yard.zone("work:%d" % i, r)
	for i: int in ahead.size():
		yard._pen.text(x + 8, y + 17 + 18 * work.size() + i * Pen.LINE, ahead[i], Pen.STRAW, -1, Pen.INK)
	button(yard._pen, Rect2(x + wide - 54, y + high - 19, 50, 15), Texts.say("UI_BACK"), "b")


## Das Schild neben dem Zeiger, immer ganz im Bild.
func draw_tip(pen: Pen, at: Vector2, line: String) -> void:
	var rows: Array[String] = []
	for part: String in line.split("\n", false):
		rows.append_array(Pen.wrap(part, 150))
	var wide: float = 0
	for row: String in rows:
		wide = maxf(wide, ceilf(Pen.width(row)))
	wide += 10
	var high: float = rows.size() * Pen.LINE + 6
	var x: float = clampf(at.x + 7, 1, yard.room().x - 1 - wide)
	var y: float = at.y + 10
	if y + high > yard.room().y - 1:
		y = maxf(1, at.y - high - 3)
	pen.fill(x - 1, y - 1, wide + 2, high + 2, Pen.INK)
	pen.fill(x, y, wide, high, Pen.LINEN)
	for i: int in rows.size():
		pen.text(x + 5, y + 4 + i * Pen.LINE, rows[i], Pen.INK)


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
				yard.zone("do:" + key, Rect2(x, y, w, 15))
			x += w + 1
		x += 3
		x += ceilf(yard._pen.text(x, y + 5, h[1], Pen.WHITE)) + 9
		yard.tip(Rect2(from - 3, y, x - from - 3, 15), Texts.say("UI_TIP_KEY", {"what": h[1]}))
		if h[2] > 0:
			yard._pen.art("ui_k_tag", x - 6, y + 2)
			x += 15 + ceilf(yard._pen.text(x + 7, y + 5, str(h[2]), Pen.WHITE))
		if (h[0] as Array).size() == 1 and h[0][0] != "ways":
			yard.zone("do:" + h[0][0], Rect2(from - 3, y, x - from - 3, 15))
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
	yard.zone("btn:page_prev", Rect2(x, y, wide / 2, 15))
	yard.zone("btn:page_next", Rect2(x + wide / 2, y, wide / 2, 15))
	yard.tip(Rect2(x, y, wide, 15), Texts.say("UI_TIP_PLACE"))
	return x


## Ziehen gerade die Nachbarn? Nach dem Endstand ist niemand mehr dran.
func busy() -> bool:
	return not yard.game.awake and not yard.game.play.is_over()


## Unten links: warum etwas nicht geht, sonst die letzte Meldung, sonst das Wetter.
func draw_note(limit: float) -> void:
	var line: String = ""
	var icon: String = "ui_warnung"
	if yard.game.awake and Time.get_ticks_msec() < int(yard._note[1]):
		line = yard._note[0]
	elif busy():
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
