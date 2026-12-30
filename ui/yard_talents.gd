extends RefCounted
## Talentfenster im Haupthaus: je Seite ein Baum, sechs Talente in drei Reihen, darunter die Truhe mit den zwei Meisterstücken.
## Dahinter die Seite des Hofs mit zwölf Talenten und eigenen Punkten: Die Bäume gehen mit dem Bauern, der Hof behält seine.
## Zustand (Baum, Auswahl) hält diese Datei, den Betrieb („talents“, „master“) hält yard.gd.

const Sound := preload("res://ui/sound.gd")
const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Texts := preload("res://io/texts.gd")

const WINDOW := Rect2(2, 46, 156, 205)
const MASTERS := Rect2(157, 88, 206, 163)
## Mitte der beiden Spalten, spiegelgleich zur Truhe.
const COLUMNS: Array[int] = [46, 114]
const ROWS: Array[int] = [82, 122, 162]
## Der Hof hat vier Spalten und keine Truhe, dafür steht unten sein Punktzähler.
const HOF_COLUMNS: Array[int] = [24, 61, 98, 135]
const HOF_ROWS: Array[int] = [88, 130, 172]
const FIELD: int = 32
const CHEST: int = 6
const TREE_ICONS: Dictionary = {"field": "ui_k_roggen", "cow": "ui_k_kuh", "talk": "ui_schnack", "hof": "ui_k_hof"}
const GOLD := Color("#cc9843")
const GREEN := Color("#327345")
const SHADE := Color(0.475, 0.286, 0.227, 0.3)

var yard: Control
## Zuletzt angesehener Baum (Feld, Kuh, Schnack, Hof), Feld darin (6 = Truhe) und gewähltes Meisterstück.
var tree: int = 1
var pick: int = 0
var master: int = 0


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func open() -> void:
	yard.mode = "talents"
	pick = 0
	if tree >= _pages():
		tree = 1
	# Sind nur beim Hof Punkte frei, geht gleich seine Seite auf, sonst eine des Bauern.
	if int(_view()["points"]) == 0 and int(_hof().get("points", 0)) > 0:
		tree = _pages() - 1
	elif _at_hof() and int(_view()["points"]) > 0:
		tree = 1
	var all: Array = _now()["talents"]
	for i: int in all.size():
		if _key(all[i]) == "":
			pick = i
			break


func _view() -> Dictionary:
	return yard._view["me"]["talents"]


## Leer, solange die Sicht keinen Hof-Baum kennt. Dann gibt es die Seite nicht.
func _hof() -> Dictionary:
	return yard._view["me"].get("hof", {})


func _pages() -> int:
	return _view()["trees"].size() + (0 if _hof().is_empty() else 1)


func _at_hof() -> bool:
	return tree >= _view()["trees"].size()


## Reiterzeichen. Fehlt das eigene Bild des Hofs, steht dort das Haus.
func _icon(id: String) -> String:
	return TREE_ICONS[id] if Art.table().has(TREE_ICONS[id]) else "ui_hof"


func _id(page: int) -> String:
	return "hof" if page >= _view()["trees"].size() else _view()["trees"][page]["id"]


func _now() -> Dictionary:
	if not _at_hof():
		return _view()["trees"][tree]
	var all: Array = _hof()["talents"].duplicate()
	all.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return [int(a["row"]), int(a["col"])] < [int(b["row"]), int(b["col"])])
	return {"id": "hof", "talents": all}


func _wide() -> int:
	return HOF_COLUMNS.size() if _at_hof() else COLUMNS.size()


func _on_chest() -> bool:
	return pick == CHEST and not _at_hof()


## Linke obere Ecke eines Felds.
func _corner(i: int) -> Vector2:
	return Vector2((HOF_COLUMNS if _at_hof() else COLUMNS)[i % _wide()] - FIELD / 2, (HOF_ROWS if _at_hof() else ROWS)[i / _wide()])


func _move(entry: Dictionary) -> Dictionary:
	return {"type": "learn_hof" if _at_hof() else "learn", "talent": entry["id"]}


func _key(entry: Dictionary) -> String:
	return yard.game.key_for(_move(entry))


func _reason(entry: Dictionary) -> String:
	var key: String = _key(entry)
	# Hofpunkte kommen nicht mit der Stufe des Bauern.
	return "" if key == "" else Texts.say("UI_HOF_NO_POINTS") if key == "no_points" and _at_hof() else Texts.reason(key)


func _chosen() -> int:
	var all: Array = _now()["masters"]
	for i: int in all.size():
		if int(all[i]["level"]) > 0:
			return i
	return -1


func _full() -> bool:
	return int(_now()["points"]) >= int(_now()["full"])


func turn(by: int) -> void:
	var before: int = _wide()
	tree = posmod(tree + by, _pages())
	yard.mode = "talents"
	# Zwischen Bauer und Hof bleibt die Reihe, die Truhe zählt zur letzten.
	if _wide() != before:
		pick = mini(pick / before, HOF_ROWS.size() - 1) * _wide() + mini(pick % before, _wide() - 1)


func move(way: String) -> void:
	if yard.mode == "master":
		if way in ["left", "right"]:
			master = 1 if way == "right" else 0
		return
	if _at_hof():
		var to: Vector2i = Vector2i(pick % _wide(), pick / _wide()) + {"left": Vector2i.LEFT, "right": Vector2i.RIGHT, "up": Vector2i.UP, "down": Vector2i.DOWN}.get(way, Vector2i.ZERO)
		pick = clampi(to.y, 0, HOF_ROWS.size() - 1) * _wide() + clampi(to.x, 0, _wide() - 1)
		return
	match way:
		"left", "right":
			if pick < CHEST:
				pick = pick - pick % 2 + (1 if way == "right" else 0)
		"down":
			pick = mini(pick + 2, CHEST) if pick < CHEST else CHEST
		"up":
			pick = 4 if pick == CHEST else pick - 2 if pick >= 2 else pick


func confirm() -> void:
	if yard.mode == "master":
		_learn(_now()["masters"][master])
	elif not _on_chest():
		_learn(_now()["talents"][pick])
	elif _full() or _chosen() >= 0:
		yard.mode = "master"
		master = maxi(0, _chosen())
	else:
		yard.refuse(Texts.reason("tree_not_full"))


func _learn(entry: Dictionary) -> void:
	var why: String = _reason(entry)
	if why != "":
		yard.refuse(why)
		return
	yard.game.act(_move(entry))


func hints() -> Array:
	var entry: Dictionary = _now()["masters"][master] if yard.mode == "master" else _now()["talents"][pick] if not _on_chest() else {}
	var out: Array = [[["ways"], Texts.say("UI_DO_CHOOSE"), 0]]
	if not entry.is_empty() and _reason(entry) == "":
		out.append([["a"], Texts.say("UI_DO_TAKE" if yard.mode == "master" else "UI_DO_LEARN"), 0])
	elif entry.is_empty() and (_full() or _chosen() >= 0):
		out.append([["a"], Texts.say("UI_DO_OPEN"), 0])
	if yard.mode == "talents":
		out.append([["page_prev", "page_next"], Texts.say("UI_DO_TREE"), 0])
	out.append([["b"], Texts.say("UI_BACK"), 0])
	return out


# --- Zeichnen ---------------------------------------------------------------------------------------

func draw() -> void:
	var pen: Pen = yard._pen
	yard._solid.append(WINDOW)
	pen.patch("ui_brett_truhe", WINDOW.position.x, WINDOW.position.y, WINDOW.size.x, WINDOW.size.y)
	pen.patch("ui_brett_hell", WINDOW.position.x + 3, WINDOW.position.y + 23, WINDOW.size.x - 6, 5)
	_tabs(pen)
	_band(pen)
	var talents: Array = _now()["talents"]
	var open_: Array = []
	for i: int in talents.size():
		var t: Dictionary = talents[i]
		open_.append(int(t["level"]) > 0 or _key(t) in ["", "no_points"])
	# Am Hof hängt kein Talent am anderen, also keine Stricke.
	for i: int in 0 if _at_hof() else talents.size():
		var x: int = COLUMNS[i % 2]
		var r: int = i / 2
		if r < 2:
			_rope(pen, [Vector2(x, ROWS[r] + FIELD), Vector2(x, ROWS[r + 1])], open_[i + 2])
		else:
			var end: float = WINDOW.position.x + 78 + (23 if i % 2 == 1 else -23)
			_rope(pen, [Vector2(x, ROWS[r] + FIELD), Vector2(x, 224), Vector2(end, 224)], _full())
	for i: int in talents.size():
		_field(pen, i, talents[i], open_[i])
	if _at_hof():
		_count(pen)
	else:
		_chest(pen)
	var free: int = _view()["points"]
	if free > 0 and not _at_hof():
		var x: float = WINDOW.position.x + 78
		pen.art("ui_freipunkt", x - 10, 86)
		pen.title(x + 7, 88, str(free), Pen.STRAW, 0, Pen.INK)
		pen.text(x, 100, Texts.say("UI_FREE_POINTS"), Pen.SAND, 0)
	if yard.mode == "master":
		_masters(pen)
	else:
		_sign(pen)
	# Auf dem Schild statt im Fenster läge das Kreuz auf den Reitern.
	var back := Rect2(WINDOW.end.x + 6, MASTERS.end.y + 2 if yard.mode == "master" else WINDOW.end.y - 15, 46, 15)
	yard._rim.button(pen, back, Texts.say("UI_BACK"), "b")
	yard._solid.append(back)


## Wem die Punkte gehören: Die Bäume gehen mit dem Bauern, der Hof behält seine.
func _band(pen: Pen) -> void:
	var line: String = Texts.say("UI_TREE_STAYS" if _at_hof() else "UI_TREE_GOES")
	var wide: float = ceilf(Pen.width(line)) + 12
	var x: float = WINDOW.position.x + 78 - floorf(wide / 2)
	pen.fill(x, 67, wide, 11, Pen.INK)
	pen.fill(x + 1, 68, wide - 2, 9, GREEN if _at_hof() else Pen.RED)
	pen.text(WINDOW.position.x + 78, 70, line, Pen.WHITE, 0)


## Die Punkte des Hofs, nie mit denen des Bauern vermischt, und wie weit es zum nächsten ist.
func _count(pen: Pen) -> void:
	var hof: Dictionary = _hof()
	var line: String = Texts.say("UI_HOF_POINTS_ONE" if int(hof["points"]) == 1 else "UI_HOF_POINTS", {"n": hof["points"]})
	var x: float = WINDOW.position.x + 78 - floorf((Pen.title_width(line) + 15) / 2)
	pen.art("ui_freipunkt", x, 218)
	pen.title(x + 15, 220, line, Pen.STRAW if int(hof["points"]) > 0 else Pen.SAND, -1, Pen.INK)
	var next: String = Texts.say("UI_HOF_ALL") if int(hof["xp_next"]) == 0 else Texts.say("UI_HOF_NEXT", {"have": hof["xp"], "need": hof["xp_next"]})
	pen.text(WINDOW.position.x + 78, 235, next, Pen.SAND, 0)


## Der offene Baum in der Mitte, links und rechts klein die Nachbarn mit ihrer Taste. Es geht rundum.
func _tabs(pen: Pen) -> void:
	var x: float = WINDOW.position.x
	var y: float = WINDOW.position.y
	var key: float = yard._rim.cap_wide("page_prev")
	var ends: Array[float] = []
	for side: int in 2:
		var id: String = _id(posmod(tree + (1 if side == 1 else -1), _pages()))
		var name: String = Texts.say("TREE_" + id.to_upper())
		var wide: float = ceilf(Pen.width(name))
		var cap_x: float = x + 4 if side == 0 else x + WINDOW.size.x - 4 - key
		var text_x: float = cap_x + key + 13 if side == 0 else cap_x - 2 - wide
		var icon_x: float = text_x - 7
		yard._rim.cap(pen, cap_x, y + 5, "page_prev" if side == 0 else "page_next")
		pen.centered(_icon(id), icon_x, y + 11)
		pen.text(text_x, y + 9, name, Pen.SAND)
		ends.append(text_x + wide if side == 0 else icon_x - 6)
		if yard.mode == "talents":
			yard.zone("btn:page_prev" if side == 0 else "btn:page_next", Rect2(x + side * WINDOW.size.x / 2 + 2, y + 3, key + wide + 14, 18))
	var own: String = _id(tree)
	var title: String = Texts.say("TREE_" + own.to_upper())
	var width: float = Pen.title_width(title) + 14
	# Ein langes Wort bekommt kein Symbol, sonst läge das Schild auf den Nachbarn.
	var room: float = ends[1] - ends[0] - 2
	var pictured: bool = width + 6 <= room
	if not pictured:
		width = Pen.title_width(title)
	var box: float = minf(maxf(width + 6, 38), room)
	var mid: float = floorf((ends[0] + ends[1]) / 2)
	pen.patch("ui_leinen", mid - box / 2, y + 2, box, 19)
	if pictured:
		pen.centered(_icon(own), mid - width / 2 + 5, y + 11)
	pen.title(mid - width / 2 + (13 if pictured else 0), y + 7, title, Pen.INK)


## Erreicht = geflochtener Strick, sonst eine leere Kerbe.
func _rope(pen: Pen, points: Array, on: bool) -> void:
	for pass_: int in 2:
		for n: int in points.size() - 1:
			var from: Vector2 = points[n]
			var to: Vector2 = points[n + 1]
			var box := Rect2(Vector2(minf(from.x, to.x), minf(from.y, to.y)), (to - from).abs())
			if pass_ == 0:
				var grow: int = 2 if on else 1
				pen.fill(box.position.x - grow, box.position.y - grow, box.size.x + 2 * grow + 1, box.size.y + 2 * grow + 1, Pen.INK)
				continue
			var length: int = int(maxf(box.size.x, box.size.y))
			for i: int in length + 1:
				var p: Vector2 = from + (to - from).normalized() * i
				if on:
					pen.fill(p.x - 1, p.y - 1, 3, 3, Pen.STRAW if i % 4 < 2 else GOLD)
				elif i % 4 < 2:
					pen.fill(p.x, p.y, 1, 1, Pen.BROWN)


func _field(pen: Pen, i: int, t: Dictionary, unlocked: bool) -> void:
	var x: float = _corner(i).x
	var y: float = _corner(i).y
	var level: int = t["level"]
	var kind: String = "voll" if level >= int(t["max"]) else "offen" if unlocked else "zu"
	var grow: int = 2 if kind == "voll" else 0
	if i == pick and yard.mode == "talents":
		pen.patch("ui_wahl", x - grow - 3, y - grow - 3, FIELD + 2 * grow + 6, FIELD + 2 * grow + 6)
	pen.art("ui_talentfeld_" + kind, x - grow, y - grow)
	var picture: String = ("ui_talentzu_" if kind == "zu" else "ui_talent_") + str(t["id"])
	if Art.table().has(picture):
		pen.art(picture, x + 4, y + 4)
	else:
		pen.centered("ui_hof", x + FIELD / 2, y + FIELD / 2, SHADE if kind == "zu" else Color.WHITE)
	if kind == "zu":
		pen.art("ui_schloss", x - 3, y - 3)
	elif kind == "voll":
		pen.fill(x - 5, y - 5, 13, 11, Pen.INK)
		pen.fill(x - 4, y - 4, 11, 9, Pen.WHITE)
		pen.centered("ui_haken", x + 1, y + 1)
	# Am Hof stehen die Felder dichter, da ragt das Schildchen kaum hinaus.
	var cx: float = x + FIELD - (16 if _at_hof() else 13)
	var cy: float = y + FIELD - 7
	pen.fill(cx, cy, 18, 11, Pen.INK)
	pen.fill(cx + 1, cy + 1, 16, 9, Pen.DARK if kind == "zu" else Pen.STRAW if kind == "voll" else Pen.WHITE)
	pen.text(cx + 9.5, cy + 3, "%d/%d" % [level, t["max"]], Pen.SAND if kind == "zu" else Pen.INK, 0)
	if yard.mode == "talents":
		var box := Rect2(x - 2, y - 2, FIELD + (4 if _at_hof() else 7), FIELD + 6)
		yard.zone("talent:%d" % i, box)
		var why: String = _reason(t)
		yard.tip(box, Texts.say("TRAIT_" + str(t["id"]).to_upper()) + "\n" + (why if why != "" else Texts.say("UI_TIP_LEARN")))


func _chest(pen: Pen) -> void:
	var x: float = WINDOW.position.x + 56
	var y: float = 203
	var open_: bool = _full() or _chosen() >= 0
	if pick == CHEST and yard.mode == "talents":
		pen.patch("ui_wahl", x - 5, y - 5, 54, 54)
	if open_:
		pen.art("ui_meistertruhe_offen", x - 2, y - 2)
	else:
		pen.art("ui_meistertruhe_zu", x, y)
	if yard.mode == "talents":
		yard.zone("talent:%d" % CHEST, Rect2(x - 2, y - 2, 48, 48))


## Holzschild neben der gewählten Reihe: Name, ein Satz, Stufe und warum es gerade nicht geht.
func _sign(pen: Pen) -> void:
	var name: String = Texts.say("UI_MASTER")
	var lines: Array[String] = []
	var foot: Array[String] = []
	var y: float = 196
	if not _on_chest():
		var t: Dictionary = _now()["talents"][pick]
		name = Texts.say("TRAIT_" + str(t["id"]).to_upper())
		lines = Pen.wrap(Texts.say(t["hint"]["key"], t["hint"]["args"]), 108)
		foot.append(Texts.say("UI_TALENT_LEVEL", {"n": t["level"], "max": t["max"]}))
		var why: String = _reason(t)
		if why != "" and int(t["level"]) < int(t["max"]):
			foot.append_array(Pen.wrap(why, 108))
		y = _corner(pick).y - 3
	else:
		lines = Pen.wrap(Texts.say("UI_MASTER_HINT"), 108)
		if not (_full() or _chosen() >= 0):
			foot = Pen.wrap(Texts.reason("tree_not_full"), 108)
	var wide: float = Pen.title_width(name)
	for l: String in lines + foot:
		wide = maxf(wide, ceilf(Pen.width(l)))
	wide += 16
	var high: float = 22 + Pen.LINE * (lines.size() + foot.size()) + (3 if not foot.is_empty() else 0)
	var x: float = WINDOW.end.x + 6
	pen.patch("ui_leinen", x, y, wide, high)
	var tip: float = clampf(224.0 if _on_chest() else _corner(pick).y + 16, y + 8, y + high - 8)
	for j: int in 6:
		pen.fill(x - j, tip - 5 + j, 1, 11 - 2 * j, Pen.LINEN)
		pen.fill(x - j, tip - 6 + j, 1, 1, Pen.INK)
		pen.fill(x - j, tip + 6 - j, 1, 1, Pen.INK)
	yard._solid.append(Rect2(x, y, wide, high))
	pen.title(x + 8, y + 5, name, Pen.INK)
	for i: int in lines.size():
		pen.text(x + 8, y + 18 + Pen.LINE * i, lines[i], Pen.BROWN)
	for i: int in foot.size():
		pen.text(x + 8, y + 21 + Pen.LINE * (lines.size() + i), foot[i], Pen.INK)


func _masters(pen: Pen) -> void:
	var box: Rect2 = MASTERS
	yard._solid.append(box)
	pen.patch("ui_brett_truhe", box.position.x, box.position.y, box.size.x, box.size.y)
	var head: String = Texts.say("UI_MASTER")
	var half: float = floorf(Pen.title_width(head) / 2) + 8
	var mid: float = box.position.x + box.size.x / 2
	pen.patch("ui_brett", mid - half, box.position.y + 4, 2 * half, 15)
	pen.title(mid, box.position.y + 8, head, Pen.LINEN, 0, Pen.INK)
	for i: int in 2:
		var m: Dictionary = _now()["masters"][i]
		var card := Rect2(box.position.x + 8 + i * 98, box.position.y + 27, 92, 128)
		if i == master:
			pen.patch("ui_wahl", card.position.x - 3, card.position.y - 3, card.size.x + 6, card.size.y + 6)
		pen.patch("ui_leinen", card.position.x, card.position.y, card.size.x, card.size.y)
		if i != master:
			# Die andere Karte liegt wie in der Vorlage im Schatten.
			pen.fill(card.position.x + 1, card.position.y + 1, card.size.x - 2, card.size.y - 2, SHADE)
		var picture: String = "ui_meister_" + str(m["id"])
		var high: float = Art.entry(picture)["size"][1]
		pen.fill(card.position.x + 3, card.position.y + 3, 86, high + 2, Pen.INK)
		pen.art(picture, card.position.x + 4, card.position.y + 4)
		var y: float = card.position.y + high + 9
		var names: Array[String] = _two_lines(Texts.say("TRAIT_" + str(m["id"]).to_upper()), 86)
		for j: int in names.size():
			pen.title(card.position.x + 46, y + 11 * j, names[j], Pen.INK, 0)
		y += 11 * names.size() + 3
		var kind: String = Texts.say("UI_MASTER_ACTIVE" if m["active"] else "UI_MASTER_PASSIVE")
		var tag: float = ceilf(Pen.width(kind)) + 12
		pen.fill(card.position.x + 46 - tag / 2, y, tag, 11, Pen.INK)
		pen.fill(card.position.x + 47 - tag / 2, y + 1, tag - 2, 9, Pen.RED if m["active"] else GREEN)
		pen.text(card.position.x + 46, y + 3, kind, Pen.WHITE, 0)
		y += 15
		for line: String in Pen.wrap(Texts.say(m["hint"]["key"], m["hint"]["args"]), 84):
			pen.text(card.position.x + 46, y, line, Pen.BROWN, 0)
			y += 8
		if int(m["level"]) > 0:
			pen.fill(card.position.x - 2, card.position.y - 2, 13, 11, Pen.INK)
			pen.fill(card.position.x - 1, card.position.y - 1, 11, 9, Pen.WHITE)
			pen.centered("ui_haken", card.position.x + 4, card.position.y + 4)
		yard.zone("master:%d" % i, card)


static func _two_lines(name: String, wide: float) -> Array[String]:
	if Pen.title_width(name) <= wide or not name.contains(" "):
		return [name]
	var words: PackedStringArray = name.split(" ")
	var first: String = words[0]
	var n: int = 1
	while n < words.size() - 1 and Pen.title_width(first + " " + words[n]) <= wide:
		first += " " + words[n]
		n += 1
	return [first, " ".join(words.slice(n))]
