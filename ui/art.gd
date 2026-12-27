extends RefCounted
## Bilder und Schriften über Namen. Was zu einem Namen gehört, steht nur in assets/graphics.json (von Hand),
## assets/graphics_lehnszeit.json (schreibt tools/import_art.py) assets/graphics_oberflaeche.json (tools/import_ui.py) und assets/graphics_orte.json (tools/import_orte.py):
##   files          Einzelbilder        size    Größe eines Bilds      anchor  Fußpunkt im Bild
##   scale          ganzzahlige Vergrößerung. Das Spiel zeichnet im Raster 32 × 16, dafür steht hier 1
##   moves          Bewegungen: {name: {frames: [Bildnummern], fps}}; ohne Eintrag steht das erste Bild still
##   parts          bewegte Teile, die am Bild hängen: [{art: Name, at: Lage zum Fußpunkt}]
##   seasons        statt allem anderen: ein Name je Jahreszeit, null = dann nicht da (siehe look)
##   columns, count, at, fps, says   Bilderbogen für Filme: Bilder nebeneinander je Zeile, Anzahl, Platz in der Szene, Takt, Sprechtexte
##   pays           bei welchem Bild des Films welcher Posten den Besitzer wechselt; pays_at Startpunkt der Beträge,
##                  pays_between linke und rechte Grenze
##   rise           wie viele Bildpixel ein Betrag mit dieser Münze aufsteigt, Dauer und Glanz stehen in moves.rise
##   plaid          Karo, das am Bildschirm stehen bleibt: Feldgröße in Bildpixeln, Merkfarben im Bild, Stofffarben;
##                  lines ist das Überkaro: Abstand, Dicke, Lage, Farben. Je Figur einstellbar
##   shadow, shadow_offset   Schattenmaske   swap  Farbtausch {alt: neu}   shirt  Hemdfarbe für Listen
##   border         Rahmen aus neun Teilen: so breit ist der Rand, die Mitte wird gekachelt
##   glyphs, widths, gap   Bitmap-Schrift: Zeichen der Reihe nach, ihre Breiten und der Abstand dazwischen
##   masks          je Einzelbild eine Maske: Getauscht wird nur, wo sie deckt (Hemdstoff)
## Gelesen werden die rohen Dateien, damit ein ausgetauschtes PNG ohne Editor sofort gilt.

const FOLDER: String = "res://assets/art"
const TABLES: Array[String] = ["res://assets/graphics.json", "res://assets/graphics_lehnszeit.json", "res://assets/graphics_oberflaeche.json", "res://assets/graphics_orte.json"]
const Plaid := preload("res://ui/plaid.gdshader")

static var _table: Dictionary = {}
static var _textures: Dictionary = {}
static var _fonts: Dictionary = {}


static func table() -> Dictionary:
	if _table.is_empty():
		for file: String in TABLES:
			_table.merge(JSON.parse_string(FileAccess.get_file_as_string(file)))
	return _table


static func entry(name: String) -> Dictionary:
	if not table().has(name):
		push_error("Kein Eintrag für das Bild: " + name)
		return table()["hauklotz"]
	return table()[name]


## Unter welchem Namen etwas in dieser Jahreszeit aussieht, wie es aussieht. "" = ist dann nicht da.
static func look(name: String, season: int) -> String:
	var e: Dictionary = entry(name)
	if not e.has("seasons"):
		return name
	var found: Variant = e["seasons"][season]
	return "" if found == null else found


static func vec(pair: Array) -> Vector2:
	return Vector2(pair[0], pair[1])


static func image(file: String) -> Image:
	# Nicht jedes Bild liegt im Repo: Was fehlt, bleibt unsichtbar.
	if not FileAccess.file_exists(FOLDER.path_join(file)):
		return Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var img := Image.new()
	if img.load_png_from_buffer(FileAccess.get_file_as_bytes(FOLDER.path_join(file))) != OK:
		push_error("Bild fehlt: " + file)
		img = Image.create(16, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color.MAGENTA)
	img.convert(Image.FORMAT_RGBA8)
	return img


static func frame(name: String, number: int = 0) -> Texture2D:
	var e: Dictionary = entry(name)
	return _texture(e["files"][number], e.get("swap", {}), e["masks"][number] if e.has("masks") else "")


static func shadow(name: String) -> Texture2D:
	return _texture(entry(name)["shadow"], {})


static func _texture(file: String, swap: Dictionary, mask: String = "") -> Texture2D:
	var key: String = "%s/%d" % [file, swap.hash()]
	if not _textures.has(key):
		var img: Image = image(file)
		if not swap.is_empty():
			var cloth: Image = null if mask == "" else image(mask)
			var colors: Dictionary = {}
			for from: String in swap:
				colors[Color(from).to_rgba32()] = Color(swap[from])
			for y: int in img.get_height():
				for x: int in img.get_width():
					var to: Variant = colors.get(img.get_pixel(x, y).to_rgba32())
					if to != null and (cloth == null or cloth.get_pixel(x, y).a > 0.5):
						img.set_pixel(x, y, to)
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


## Welches Einzelbild einer Bewegung zu einer Zeit in Millisekunden dran ist.
static func frame_at(name: String, move: String, msec: int) -> int:
	var m: Dictionary = (entry(name).get("moves", {}) as Dictionary).get(move, {})
	if m.is_empty():
		return 0
	var frames: Array = m["frames"]
	return int(frames[int(msec * float(m["fps"]) / 1000.0) % frames.size()])


## Wer für einen Hof auf der Karte steht. check ist die Karostufe 1 bis 8 aus der Sicht, gezeichnet sind drei Karogrößen.
static func farmer(shirt: int, check: int) -> String:
	return "hof_%d-%s" % [posmod(shirt, 8), "arm" if check <= 2 else "mittel" if check <= 4 else "reich"]


static func cow(animal: Dictionary, pose: String = "steht-rechtsunten") -> String:
	var color: String = str(animal["color"]).trim_prefix("COLOR_").to_lower()
	return "kuh_%s_%s-%s" % [animal["breed"], color, pose] if animal["adult"] else "kalb_%s-steht-%s" % [color, pose.get_slice("-", 1)]


## Stoffprobe für Listen: Farbe und Karogröße auf einen Blick. level 1 = riesige Karos, 8 = winzige.
static func swatch(shirt: int, level: int, side: int = 30) -> Texture2D:
	var key: String = "stoff/%d/%d/%d" % [shirt, level, side]
	if not _textures.has(key):
		var color := Color(entry(farmer(shirt, level))["shirt"])
		var light := Color("#fff7de")
		var size: int = maxi(1, int([13, 10, 8, 6, 5, 4, 3, 2, 1][clampi(level, 0, 8)]) * side / 30)
		var img := Image.create(side, side, false, Image.FORMAT_RGBA8)
		for y: int in side:
			for x: int in side:
				var a: bool = (x / size) % 2 == 0
				var b: bool = (y / size) % 2 == 0
				var woven: Color = color if a and b else light if not a and not b else color.lerp(light, 0.45)
				img.set_pixel(x, y, Color("#2b1c30") if x == 0 or y == 0 or x == side - 1 or y == side - 1 else woven)
		_textures[key] = ImageTexture.create_from_image(img)
	return _textures[key]


## Stoff für eine Figur mit Eintrag „plaid“. shift setzt der Aufrufer, wenn sich das Bild am Bildschirm bewegt.
static func plaid(name: String) -> ShaderMaterial:
	var cloth: Dictionary = entry(name)["plaid"]
	var m := ShaderMaterial.new()
	m.shader = Plaid
	m.set_shader_parameter("field", int(cloth["field"]))
	m.set_shader_parameter("mark_light", _rgb(cloth["mark_light"]))
	m.set_shader_parameter("mark_shade", _rgb(cloth["mark_shade"]))
	m.set_shader_parameter("light", PackedVector3Array((cloth["light"] as Array).map(_rgb)))
	m.set_shader_parameter("shade", PackedVector3Array((cloth["shade"] as Array).map(_rgb)))
	var lines: Dictionary = cloth["lines"]
	m.set_shader_parameter("line_gap", int(lines["gap"]))
	m.set_shader_parameter("line_width", int(lines["width"]))
	m.set_shader_parameter("line_at", Vector2i(vec(lines["at"])))
	m.set_shader_parameter("line_light", _rgb(lines["light"]))
	m.set_shader_parameter("line_shade", _rgb(lines["shade"]))
	return m


static func _rgb(html: String) -> Vector3:
	var c := Color(html)
	return Vector3(c.r, c.g, c.b)


static func font(kind: String) -> FontFile:
	if not _fonts.has(kind):
		var f := FontFile.new()
		f.data = FileAccess.get_file_as_bytes("res://assets/fonts/%s.ttf" % {"text": "DejaVuSansCondensed", "bold": "DejaVuSansCondensed-Bold", "title": "DejaVuSerifCondensed-Bold"}[kind])
		_fonts[kind] = f
	return _fonts[kind]
