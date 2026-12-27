extends RefCounted
## Am Gebäude: Schild, Vorräte, Auswahl und Sprechblase. Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Texts := preload("res://io/texts.gd")

const FOOT: int = preload("res://ui/yard_rim.gd").FOOT
## Wo die Vorräte bei gehaltenem Info stehen, gemessen vom Bildrand des Gebäudes.
const WARES_AT: Dictionary = {"cows": Vector2(62, 62), "hay": Vector2(44, 80), "goods": Vector2(46, 90), "manure": Vector2(50, 10)}

var yard: Control


func _init(owner_yard: Control) -> void:
	yard = owner_yard


func draw_sign() -> void:
	var p: Dictionary = yard.place()
	var r: Rect2 = yard._on_screen(yard.map.place_of(yard.at))
	var name: String = yard._short(yard._name(p["name"]))
	var line: String = p["line"]
	var wide: float = ceilf(maxf(Pen.title_width(name), Pen.width(line))) + 14
	var tip: float = floorf(r.position.x + r.size.x / 2) + 1
	var x: float = clampf(tip - 44 if wide > 60 else tip - floorf(wide / 2), 2, yard.room().x - 2 - wide)
	var y: float = clampf(r.end.y - 9, 48, yard.room().y - FOOT - 28)
	yard.drawn.append("sign")
	yard.sign_at = Rect2(x, y, wide, 26)
	yard._pen.patch("ui_leinen", x, y, wide, 26)
	if tip > x + 8 and tip < x + wide - 8:
		yard._pen.art("ui_spitze_oben", tip - 5, y - 5)
	yard._pen.title(x + 7, y + 4, name, Pen.INK)
	yard._pen.text(x + 7, y + 16, line, Pen.BROWN)
	# In der Hofansicht nimmt das Schild selbst keinen Klick: der geht an die Karte darunter, und dort lässt sie
	# sich auch greifen und ziehen.
	if yard.mode != "yard":
		yard._solid.append(yard.sign_at)


func draw_wares() -> void:
	for p: Dictionary in yard.places:
		var r: Rect2 = yard.map.place_of(p["id"])
		for ware: Array in p["wares"]:
			var spot: Vector2 = yard._on_screen(Rect2(r.position + WARES_AT.get(p["id"], r.size / 2), Vector2.ZERO)).position
			yard._pen.patch("ui_leinen", spot.x - 10, spot.y - 21, 20, 20)
			yard._pen.art("ui_spitze_unten", spot.x - 3, spot.y - 2)
			yard._pen.centered(ware[0], spot.x, spot.y - 11)
			yard._pen.text(spot.x + 12, spot.y - 9, str(ware[1]), Pen.WHITE, -1, Color.TRANSPARENT, Pen.INK)


func draw_menu() -> void:
	var r: Rect2 = yard._on_screen(yard.map.place_of(yard.at))
	var size: Vector2 = _size(yard.options())
	var x: float = r.end.x + 2
	if x + size.x > yard.room().x - 2:
		x = r.position.x - size.x - 4 if r.position.x - size.x - 4 >= 2 else yard.room().x - 2 - size.x
	_list(yard._pen, x, clampf(r.position.y + 30, 46, yard.room().y - FOOT - 2 - size.y))


## Die Auswahl zu einer Kachel: rechts neben dem Fenster, wenn dort Platz ist, sonst links davon.
func draw_pick(pen: Pen) -> void:
	var box: Rect2 = yard._tiles.frame()
	var size: Vector2 = _size(yard.options())
	var x: float = box.end.x + 4
	if x + size.x > yard.room().x - 2:
		x = box.position.x - size.x - 4
	if x < 2:
		x = yard.room().x - 2 - size.x
	_list(pen, x, clampf(yard._tiles.row().position.y - 20, 46, yard.room().y - FOOT - 2 - size.y))


const LIST_ROWS: int = 8


func _right(o: Dictionary) -> String:
	return o["price"] if o.get("price", "") != "" else str(o["days"]) if o["days"] > 0 else ""


func _size(all: Array) -> Vector2:
	var wide: float = 150
	for o: Dictionary in all:
		var right: String = _right(o)
		wide = maxf(wide, Pen.title_width(o["label"]) + 46 + (0.0 if right == "" else Pen.title_width(right) + (26 if o["days"] > 0 else 10)))
	return Vector2(wide, 24 * mini(all.size(), LIST_ROWS) + 5 + (10 if all.size() > LIST_ROWS else 0))


func _list(pen: Pen, x: float, y: float) -> void:
	var all: Array = yard.options()
	var size: Vector2 = _size(all)
	var wide: float = size.x
	pen.patch("ui_brett_dunkel", x, y, wide, size.y)
	yard._solid.append(Rect2(x, y, wide, size.y))
	var first: int = clampi(yard.choice - LIST_ROWS / 2, 0, maxi(0, all.size() - LIST_ROWS))
	if all.size() > LIST_ROWS:
		pen.text(x + wide / 2, y + size.y - 9, "%d/%d" % [yard.choice + 1, all.size()], Pen.SAND, 0)
	for i: int in range(first, mini(all.size(), first + LIST_ROWS)):
		var o: Dictionary = all[i]
		var yy: float = y + 3 + 24 * (i - first)
		var on: bool = i == yard.choice
		var off: bool = o["reason"] != ""
		pen.patch("ui_knopf_an" if on else "ui_knopf_aus" if off else "ui_knopf", x + 3, yy, wide - 6, 22)
		pen.centered(o["icon"], x + 14, yy + 10, Color(1, 1, 1, 0.45) if off else Color.WHITE)
		var color: Color = Color("#9b7b6b") if off and on else Pen.INK if on else Pen.SAND if off else Pen.WHITE
		var shadow: Color = Color.TRANSPARENT if on else Pen.INK
		pen.title(x + 27, yy + 7, o["label"], color, -1, shadow)
		var right: String = _right(o)
		if right != "":
			pen.title(x + wide - 8, yy + 7, right, color, 1, shadow)
			if o["days"] > 0:
				pen.art("ui_k_tag", x + wide - 21 - Pen.title_width(right), yy + 5)
		yard.zone("option:%d" % i, Rect2(x + 3, yy, wide - 6, 22))
		var said: Array = [o["hint"], o["reason"]].filter(func(s: String) -> bool: return s != "")
		if not said.is_empty():
			yard.tip(Rect2(x + 3, yy, wide - 6, 22), " ".join(said))
	pen.patch("ui_wahl", x, y + 24 * yard.choice, wide, 28)
	var back := Rect2(x + wide - 46, y - 15, 46, 14)
	if back.position.y < 20:
		back.position.y = y + size.y + 2
	yard._rim.button(pen, back, Texts.say("UI_BACK"), "b")
	yard._solid.append(back)
	_warnings(pen, x, y + size.y + 2, wide)


## Vor dem Kauf unter der Auswahl: was danach beim Zins fehlt und wie weit das Heu reicht.
func _warnings(pen: Pen, x: float, y: float, wide: float) -> void:
	var lines: Array[String] = []
	for o: Dictionary in yard.options():
		if o["reason"] != "":
			continue
		for line: String in [o.get("feed", ""), yard.warning(int(o.get("cost", 0)))]:
			if line != "":
				lines.append_array(Pen.wrap(line, wide - 8))
	if lines.is_empty():
		return
	y = minf(y, yard.room().y - FOOT - 2 - (lines.size() * Pen.LINE + 6))
	pen.patch("ui_leinen", x, y, wide, lines.size() * Pen.LINE + 6)
	for i: int in lines.size():
		pen.text(x + 5, y + 4 + i * Pen.LINE, lines[i], Pen.DEEP_RED)


func draw_bubble(pen: Pen) -> void:
	var head: Vector2 = yard._on_screen(Rect2(Art.vec(yard.map.plan["figures"][yard._bubble[0]]) - Vector2(0, 36), Vector2.ZERO)).position
	var name: String = yard._name(yard._view["me"]["name"] if yard._bubble[0] == "home" else yard.place(yard._bubble[0])["name"])
	var lines: Array[String] = Pen.wrap(yard._bubble[1], 150)
	var wide: float = Pen.width(name)
	for l: String in lines:
		wide = maxf(wide, Pen.width(l))
	wide = ceilf(wide) + 12
	var high: int = (lines.size() + 1) * Pen.LINE + 6
	var x: float = clampf(head.x - floorf(wide / 2), 2, yard.room().x - 2 - wide)
	var y: float = clampf(head.y - high - 4, 48, yard.room().y - FOOT - 4 - high)
	pen.patch("ui_leinen", x, y, wide, high)
	if head.x > x + 5 and head.x < x + wide - 5 and y == head.y - high - 4:
		pen.art("ui_spitze_unten", head.x - 3, y + high - 1)
	pen.text(x + 6, y + 4, name, Pen.BROWN)
	for i: int in lines.size():
		pen.text(x + 6, y + 4 + (i + 1) * Pen.LINE, lines[i], Pen.INK)
