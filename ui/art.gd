extends RefCounted
## Bilder und Schriften über Namen. Was zu einem Namen gehört, steht nur in assets/graphics.json:
##   files          Einzelbilder        size    Größe eines Bilds      anchor  Fußpunkt im Bild
##   scale          ganzzahlige Vergrößerung. Das Spiel zeichnet im Raster 32 × 16, dafür steht hier 1
##   moves          Bewegungen: {name: {frames: [Bildnummern], fps}}; ohne Eintrag steht das erste Bild still
##   shadow, shadow_offset   Schattenmaske   swap  Farbtausch {alt: neu}   shirt  Hemdfarbe für Listen
## Gelesen werden die rohen Dateien, damit ein ausgetauschtes PNG ohne Editor sofort gilt.

const FOLDER: String = "res://assets/art"
const TABLE: String = "res://assets/graphics.json"

static var _table: Dictionary = {}
static var _textures: Dictionary = {}
static var _fonts: Dictionary = {}


static func table() -> Dictionary:
	if _table.is_empty():
		_table = JSON.parse_string(FileAccess.get_file_as_string(TABLE))
	return _table


static func entry(name: String) -> Dictionary:
	if not table().has(name):
		push_error("Kein Eintrag in graphics.json: " + name)
		return table()["feld_brache"]
	return table()[name]


static func vec(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


static func image(file: String) -> Image:
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(FOLDER.path_join(file))) != OK:
		push_error("Bild fehlt: " + file)
		img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color.MAGENTA)
	img.convert(Image.FORMAT_RGBA8)
	return img


static func frame(name: String, number: int = 0) -> Texture2D:
	var e: Dictionary = entry(name)
	return _texture(e["files"][number], e.get("swap", {}))


static func shadow(name: String) -> Texture2D:
	return _texture(entry(name)["shadow"], {})


static func _texture(file: String, swap: Dictionary) -> Texture2D:
	var key: String = "%s/%d" % [file, swap.hash()]
	if not _textures.has(key):
		var img: Image = image(file)
		if not swap.is_empty():
			var colors: Dictionary = {}
			for from: String in swap:
				colors[Color(from).to_rgba32()] = Color(swap[from])
			for y: int in img.get_height():
				for x: int in img.get_width():
					var to: Variant = colors.get(img.get_pixel(x, y).to_rgba32())
					if to != null:
						img.set_pixel(x, y, to)
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


## Welches Einzelbild einer Bewegung zu einer Zeit in Millisekunden dran ist.
static func frame_at(name: String, move: String, msec: int) -> int:
	var m: Dictionary = (entry(name).get("moves", {}) as Dictionary).get(move, {})
	if m.is_empty():
		return 0
	var frames: Array = m["frames"]
	return int(frames[(msec * int(m["fps"]) / 1000) % frames.size()])


static func farmer(shirt: int) -> String:
	return "hof_%d" % posmod(shirt, 8)


## Stoffprobe für Listen: Farbe und Karogröße auf einen Blick. level 1 = riesige Karos, 8 = winzige.
static func swatch(shirt: int, level: int) -> Texture2D:
	var key: String = "stoff/%d/%d" % [shirt, level]
	if not _textures.has(key):
		var color := Color(entry(farmer(shirt))["shirt"])
		var light := Color("#fff7de")
		var size: int = [13, 10, 8, 6, 5, 4, 3, 2, 1][clampi(level, 0, 8)]
		var img := Image.create(30, 30, false, Image.FORMAT_RGBA8)
		for y: int in 30:
			for x: int in 30:
				var a: bool = (x / size) % 2 == 0
				var b: bool = (y / size) % 2 == 0
				var woven: Color = color if a and b else light if not a and not b else color.lerp(light, 0.45)
				img.set_pixel(x, y, Color("#2b1c30") if x == 0 or y == 0 or x == 29 or y == 29 else woven)
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


static func font(kind: String) -> FontFile:
	if not _fonts.has(kind):
		var f := FontFile.new()
		f.data = FileAccess.get_file_as_bytes("res://assets/fonts/%s.ttf" % {"text": "DejaVuSansCondensed", "bold": "DejaVuSansCondensed-Bold", "title": "DejaVuSerifCondensed-Bold"}[kind])
		_fonts[kind] = f
	return _fonts[kind]
