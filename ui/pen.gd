extends RefCounted
## Zeichnet Bedienteile im Raster der Karte. Eine Einheit ist ein Punkt der Bilder, die kleine Schrift hat halbe Punkte.
## Der Knoten, auf dem gezeichnet wird, muss so vergrößert sein, dass ein Punkt eine gerade Zahl Bildschirmpixel misst.

const Art := preload("res://ui/art.gd")

const INK := Color("#2b1c30")
const DARK := Color("#4c2f38")
const BROWN := Color("#79493a")
const SAND := Color("#e3be8a")
const LINEN := Color("#f3dcae")
const WHITE := Color("#fff7de")
const STRAW := Color("#eac25a")
const RED := Color("#ad2f3b")
const DEEP_RED := Color("#6d1e38")
const WARN := Color("#e0995d")
const GOOD := Color("#98c74c")
const SLATE := Color("#46465f")

const SMALL: String = "ui_schrift_klein"
const LARGE: String = "ui_schrift_gross"
## Höhe einer Zeile der kleinen Schrift mit Abstand.
const LINE: int = 9

static var _fonts: Dictionary = {}
## Nur für die Messung in den Tests: Ist watch an, steht hier [Art, Name, Fläche] für jedes Bild und jede Zeile.
static var watch: bool = false
static var seen: Array = []

var on: CanvasItem


func _init(item: CanvasItem) -> void:
	on = item


# --- Flächen ----------------------------------------------------------------------------------------

func fill(x: float, y: float, w: float, h: float, color: Color) -> void:
	on.draw_rect(Rect2(x, y, w, h), color)


## Umriss, einen Punkt dick. gap lässt die Ecken frei.
func edge(x: float, y: float, w: float, h: float, color: Color, gap: int = 0) -> void:
	fill(x + gap, y, w - 2 * gap, 1, color)
	fill(x + gap, y + h - 1, w - 2 * gap, 1, color)
	fill(x, y + gap, 1, h - 2 * gap, color)
	fill(x + w - 1, y + gap, 1, h - 2 * gap, color)


func art(name: String, x: float, y: float, tint: Color = Color.WHITE) -> void:
	if watch:
		_note(name, Vector2(x, y))
	on.draw_texture(Art.frame(name), Vector2(x, y), tint)


## Seitenverkehrt, etwa der Pfeil nach links.
func mirrored(name: String, x: float, y: float) -> void:
	var texture: Texture2D = Art.frame(name)
	if watch:
		_note(name, Vector2(x, y))
	on.draw_texture_rect(texture, Rect2(x, y, -texture.get_width(), texture.get_height()), false)


## Bild mittig auf einen Punkt.
func centered(name: String, x: float, y: float, tint: Color = Color.WHITE) -> void:
	var size: Array = Art.entry(name)["size"]
	art(name, x - int(size[0]) / 2, y - int(size[1]) / 2, tint)


## Ausschnitt eines Bilds. from ist die obere linke Ecke im Bild.
func cut(texture: Texture2D, from: Rect2, x: float, y: float) -> void:
	if watch:
		seen.append(["picture", "cut", Rect2(Vector2(x, y), from.size)])
	_blit(texture, from, x, y)


## Merkt sich die sichtbare Fläche eines Bilds, ohne den durchsichtigen Rand.
func _note(name: String, at: Vector2) -> void:
	var used: Rect2i = Art.frame(name).get_image().get_used_rect()
	var big: bool = ["ui_bild_", "ui_haus_", "ui_schaden_", "ui_kachel_"].any(func(start: String) -> bool: return name.begins_with(start))
	seen.append(["picture" if big else "symbol", name, Rect2(at + Vector2(used.position), Vector2(used.size))])


func _blit(texture: Texture2D, from: Rect2, x: float, y: float) -> void:
	on.draw_texture_rect_region(texture, Rect2(Vector2(x, y), from.size), from)


## Rahmen aus neun Teilen. Rand und Mitte werden gekachelt, nie gestreckt.
func patch(name: String, x: float, y: float, w: float, h: float) -> void:
	var e: Dictionary = Art.entry(name)
	var b: int = e["border"]
	var tile := Vector2(int(e["size"][0]) - 2 * b, int(e["size"][1]) - 2 * b)
	var texture: Texture2D = Art.frame(name)
	for row: Array in [[0.0, float(b), 0.0], [float(b), h - 2 * b, float(b)], [h - b, float(b), b + tile.y]]:
		for column: Array in [[0.0, float(b), 0.0], [float(b), w - 2 * b, float(b)], [w - b, float(b), b + tile.x]]:
			var dy: float = 0
			while dy < row[1]:
				var high: float = minf(tile.y, row[1] - dy)
				var dx: float = 0
				while dx < column[1]:
					var wide: float = minf(tile.x, column[1] - dx)
					_blit(texture, Rect2(column[2], row[2], wide, high), x + column[0] + dx, y + row[0] + dy)
					dx += wide
				dy += high


## Hemdstoff eines Hofs. n = Größe der Karos.
func cloth(x: float, y: float, size: int, shirt: int, check: int) -> void:
	var color := Color(Art.entry(Art.farmer(0, shirt, check))["shirt"])
	if watch:
		seen.append(["symbol", "cloth", Rect2(x - 1, y - 1, size + 2, size + 2)])
	var n: int = 4 if check <= 2 else 3 if check <= 4 else 2
	for row: int in ceili(float(size) / n):
		for column: int in ceili(float(size) / n):
			var tint: Color = [WHITE, color.lerp(WHITE, 0.35), color][int(row % 2 == 1) + int(column % 2 == 1)]
			fill(x + column * n, y + row * n, mini(n, size - column * n), mini(n, size - row * n), tint)
	edge(x - 1, y - 1, size + 2, size + 2, INK)


## Füllbalken, 5 hoch: rot, gelb oder grün je nach Anteil.
func bar(x: float, y: float, w: int, part: float) -> void:
	var tones: Array = [Color("#98c74c"), Color("#72ad42"), Color("#4f963f")] if part >= 0.6 else [Color("#fce596"), STRAW, Color("#cc9843")] if part >= 0.4 else [Color("#df5840"), RED, DEEP_RED]
	fill(x, y, w, 5, INK)
	fill(x + 1, y + 1, w - 2, 3, SLATE)
	for i: int in 3:
		fill(x + 1, y + 1 + i, roundi((w - 2) * clampf(part, 0, 1)), 1, tones[i])


# --- Schrift ----------------------------------------------------------------------------------------

## {Zeichen: [Anfang im Bild, Breite]}
static func _font(name: String) -> Dictionary:
	if not _fonts.has(name):
		var e: Dictionary = Art.entry(name)
		var map: Dictionary = {}
		var x: int = 0
		for i: int in (e["widths"] as Array).size():
			map[String(e["glyphs"])[i]] = [x, int(e["widths"][i])]
			x += int(e["widths"][i])
		_fonts[name] = {"map": map, "gap": int(e["gap"]), "high": int(e["size"][1])}
	return _fonts[name]


static func knows(name: String, c: String) -> bool:
	return _font(name)["map"].has(c)


## Fremde Zeichen in selbst getippten Namen werden zum Fragezeichen.
static func _glyph(font: Dictionary, c: String) -> Array:
	return font["map"].get(c, font["map"]["?"])


static func _dots(name: String, line: String) -> int:
	var font: Dictionary = _font(name)
	var sum: int = -int(font["gap"])
	for c: String in line:
		sum += int(_glyph(font, c)[1]) + int(font["gap"])
	return maxi(sum, 0)


static func width(line: String) -> float:
	return _dots(SMALL, line) / 2.0


static func title_width(line: String) -> float:
	return _dots(LARGE, line)


## y ist die Oberkante der Großbuchstaben, sie sind 5 Punkte hoch. align: -1 links, 0 Mitte, 1 rechts von x.
func text(x: float, y: float, line: String, color: Color = LINEN, align: int = -1, shadow: Color = Color.TRANSPARENT, around: Color = Color.TRANSPARENT) -> float:
	var wide: float = width(line)
	var at := Vector2(roundf((x - wide * (align + 1) / 2) * 2) / 2, roundf(y * 2) / 2 - 1.5)
	if watch:
		seen.append(["text", line, Rect2(at.x, at.y + 1.5, wide, 5)])
	if around.a > 0:
		for dx: float in [-0.5, 0.0, 0.5]:
			for dy: float in [-0.5, 0.0, 0.5]:
				_print(SMALL, at + Vector2(dx, dy), line, around, 0.5)
	if shadow.a > 0:
		_print(SMALL, at + Vector2(0, 0.5), line, shadow, 0.5)
	_print(SMALL, at, line, color, 0.5)
	return wide


## Große Schrift, Großbuchstaben 8 Punkte hoch.
func title(x: float, y: float, line: String, color: Color = LINEN, align: int = -1, shadow: Color = Color.TRANSPARENT) -> float:
	var wide: float = title_width(line)
	var at := Vector2(floorf(x - wide * (align + 1) / 2), floorf(y) - 2)
	if watch:
		seen.append(["text", line, Rect2(at.x, at.y + 2, wide, 8)])
	if shadow.a > 0:
		_print(LARGE, at + Vector2(0, 1), line, shadow, 1)
	_print(LARGE, at, line, color, 1)
	return wide


func _print(name: String, at: Vector2, line: String, color: Color, dot: float) -> void:
	var font: Dictionary = _font(name)
	var sheet: Texture2D = Art.frame(name)
	for c: String in line:
		var g: Array = _glyph(font, c)
		on.draw_texture_rect_region(sheet, Rect2(at, Vector2(g[1], font["high"]) * dot), Rect2(g[0], 0, g[1], font["high"]), color)
		at.x += (int(g[1]) + int(font["gap"])) * dot


## Bricht an Leerzeichen um. Ein Wort, das allein nicht passt, wird gekürzt.
static func wrap(line: String, wide: float) -> Array[String]:
	var out: Array[String] = []
	for part: String in line.split("\n"):
		var row: String = ""
		for word: String in part.split(" "):
			var longer: String = word if row == "" else row + " " + word
			if width(longer) <= wide:
				row = longer
				continue
			if row != "":
				out.append(row)
			row = fit(word, wide)
		out.append(row)
	return out


static func fit(line: String, wide: float) -> String:
	if width(line) <= wide:
		return line
	while line != "" and width(line + "…") > wide:
		line = line.left(-1)
	return line + "…"
