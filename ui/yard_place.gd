extends RefCounted
## Am Gebäude: Schild, Vorräte, Auswahl und Sprechblase. Zustand hält yard.gd.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")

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
	yard._pen.patch("ui_leinen", x, y, wide, 26)
	if tip > x + 8 and tip < x + wide - 8:
		yard._pen.art("ui_spitze_oben", tip - 5, y - 5)
	yard._pen.title(x + 7, y + 4, name, Pen.INK)
	yard._pen.text(x + 7, y + 16, line, Pen.BROWN)
	if yard.mode == "yard":
		yard.zones["do:a"] = Rect2(x, y, wide, 26)
	else:
		yard._solid.append(Rect2(x, y, wide, 26))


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
	var all: Array = yard.place()["options"]
	var wide: float = 150
	for o: Dictionary in all:
		wide = maxf(wide, Pen.title_width(o["label"]) + (76 if o["days"] > 0 else 46))
	var high: int = 24 * all.size() + 5
	var r: Rect2 = yard._on_screen(yard.map.place_of(yard.at))
	var x: float = r.end.x + 2
	if x + wide > yard.room().x - 2:
		x = r.position.x - wide - 4 if r.position.x - wide - 4 >= 2 else yard.room().x - 2 - wide
	var y: float = clampf(r.position.y + 30, 46, yard.room().y - FOOT - 2 - high)
	yard._pen.patch("ui_brett_dunkel", x, y, wide, high)
	yard._solid.append(Rect2(x, y, wide, high))
	for i: int in all.size():
		var o: Dictionary = all[i]
		var yy: float = y + 3 + 24 * i
		var on: bool = i == yard.choice
		var off: bool = o["reason"] != ""
		yard._pen.patch("ui_knopf_an" if on else "ui_knopf_aus" if off else "ui_knopf", x + 3, yy, wide - 6, 22)
		yard._pen.centered(o["icon"], x + 14, yy + 10, Color(1, 1, 1, 0.45) if off else Color.WHITE)
		var color: Color = Color("#9b7b6b") if off and on else Pen.INK if on else Pen.SAND if off else Pen.WHITE
		var shadow: Color = Color.TRANSPARENT if on else Pen.INK
		yard._pen.title(x + 27, yy + 7, o["label"], color, -1, shadow)
		if o["days"] > 0:
			yard._pen.title(x + wide - 8, yy + 7, str(o["days"]), color, 1, shadow)
			yard._pen.art("ui_k_tag", x + wide - 21 - Pen.title_width(str(o["days"])), yy + 5)
		yard.zones["option:%d" % i] = Rect2(x + 3, yy, wide - 6, 22)
	yard._pen.patch("ui_wahl", x, y + 24 * yard.choice, wide, 28)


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
