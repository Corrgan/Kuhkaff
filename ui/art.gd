extends RefCounted
## Bilder und Schriften über Namen. Was zu einem Namen gehört, steht nur in assets/graphics.json (von Hand),
## assets/graphics_lehnszeit.json (schreibt tools/import_art.py) assets/graphics_oberflaeche.json (tools/import_ui.py) und assets/graphics_orte.json (tools/import_orte.py):
##   files          Einzelbilder        size    Größe eines Bilds      anchor  Fußpunkt im Bild, beim Mauszeiger der Klickpunkt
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
##   head, natural, greet, arm   bei Hofleuten: Lage des Kopfs je Einzelbild, eigene Farbe von Haar und Bart, in welchem Einzelbild
##                  der Hut gelüftet wird und welcher Arm dann davor liegt
##   at, greet      bei dem, was auf den Kopf kommt: Lage ab dem Kopf und welches Bild beim Gruß gilt
## Gelesen werden die rohen Dateien, damit ein ausgetauschtes PNG ohne Editor sofort gilt.

## So viele Hemdfarben gibt es, wie Höfe mitspielen können.
const SHIRTS: int = 8
const FOLDER: String = "res://assets/art"
const TABLES: Array[String] = ["res://assets/graphics.json", "res://assets/graphics_lehnszeit.json", "res://assets/graphics_oberflaeche.json", "res://assets/graphics_orte.json"]
const Plaid := preload("res://ui/plaid.gdshader")
const Looks := preload("res://core/looks.gd")
## So weit ragen Hut und Haare höchstens seitlich über das Bild der Gestalt hinaus.
const AIR: int = 2
## Himmel hinter den Gesichtern an der Wand (ui_wand_*).
const WALL: String = "#c0e1ea"

static var _table: Dictionary = {}
static var _textures: Dictionary = {}
static var _fonts: Dictionary = {}
## Aus mehreren Bildern übereinander: die Hofleute und ihre Porträts. Der Eintrag hat statt files je Einzelbild layers: [[Name, Einzelbild, Lage]],
## von unten nach oben, dazu back = Farbe dahinter und zoom. Er entsteht, wenn ihn zum ersten Mal einer braucht.
static var _made: Dictionary = {}


static func table() -> Dictionary:
	if _table.is_empty():
		for file: String in TABLES:
			_table.merge(JSON.parse_string(FileAccess.get_file_as_string(file)))
	return _table


static func entry(name: String) -> Dictionary:
	if _made.has(name):
		return _made[name]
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
	if e.has("layers"):
		var key: String = "%s/%d" % [name, number]
		if not _textures.has(key):
			_textures[key] = ImageTexture.create_from_image(_picture(name, number))
		return _textures[key]
	return _texture(e["files"][number], e.get("swap", {}), e["masks"][number] if e.has("masks") else "")


static func shadow(name: String) -> Texture2D:
	return _texture(entry(name)["shadow"], {})


static func _texture(file: String, swap: Dictionary, mask: String = "") -> Texture2D:
	var key: String = "%s/%d" % [file, swap.hash()]
	if not _textures.has(key):
		_textures[key] = ImageTexture.create_from_image(_painted(file, swap, mask))
	return _textures[key]


static func _painted(file: String, swap: Dictionary, mask: String) -> Image:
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
	return img


## Legt übereinander, was der Eintrag nennt.
static func _picture(name: String, number: int) -> Image:
	var e: Dictionary = entry(name)
	if not e.has("layers"):
		return _painted(e["files"][number], e.get("swap", {}), e["masks"][number] if e.has("masks") else "")
	var out := Image.create(int(e["size"][0]), int(e["size"][1]), false, Image.FORMAT_RGBA8)
	if e.has("back"):
		out.fill(Color(e["back"]))
	var zoom: int = e.get("zoom", 1)
	for layer: Array in e["layers"][number]:
		var part: Image = _picture(layer[0], layer[1])
		if zoom > 1:
			part.resize(part.get_width() * zoom, part.get_height() * zoom, Image.INTERPOLATE_NEAREST)
		out.blit_rect_mask(part, part, Rect2i(Vector2i.ZERO, part.get_size()), layer[2] * zoom)
	return out


## Welches Einzelbild einer Bewegung zu einer Zeit in Millisekunden dran ist.
static func frame_at(name: String, move: String, msec: int) -> int:
	var m: Dictionary = (entry(name).get("moves", {}) as Dictionary).get(move, {})
	if m.is_empty():
		return 0
	var frames: Array = m["frames"]
	return int(frames[int(msec * float(m["fps"]) / 1000.0) % frames.size()])


## Wer für einen Hof auf der Karte steht: Gestalt, Hemdfarbe und Aussehen (core/looks.gd, {} = wie gezeichnet). check ist die Karostufe
## 1 bis 8 aus der Sicht, gezeichnet sind drei Karogrößen.
static func farmer(figure: int, shirt: int, check: int, look: Dictionary = {}) -> String:
	if look.is_empty():
		look = Looks.USUAL[figure]
	var body: String = body_name(figure, shirt, check)
	var name: String = "/".join([body, look["hat"], look["hair"], look["beard"], look["hair_color"]])
	if not _made.has(name):
		_made[name] = _dressed(body, look)
	return name


## Die Gestalt in der Tabelle: kahl, ohne Hut und Bart.
static func body_name(figure: int, shirt: int, check: int) -> String:
	return "hof_%d_%d-%s" % [figure, posmod(shirt, SHIRTS), "arm" if check <= 2 else "mittel" if check <= 4 else "reich"]


static func _dressed(body: String, look: Dictionary) -> Dictionary:
	var e: Dictionary = entry(body)
	var own: bool = look["hair_color"] == ""
	var worn: Array = []
	if look["beard"] != "":
		worn.append("kopf_%s-%s" % [look["beard"], e["natural"][1] if own else look["hair_color"]])
	worn.append("kopf_%s-%s" % [look["hair"], e["natural"][0] if own else look["hair_color"]])
	if look["hat"] != "":
		worn.append("kopf_" + str(look["hat"]))
	var layers: Array = []
	for n: int in (e["files"] as Array).size():
		var all: Array = [[body, n, Vector2i(AIR, 0)]]
		for thing: String in worn:
			# Ohne Hut gibt es nichts zu lüften, dann sitzen auch die Haare wie immer.
			var now: String = entry(thing).get("greet", thing) if look["hat"] != "" and int(e.get("greet", -1)) == n else thing
			all.append([now, 0, Vector2i(vec(e["head"][n]) + vec(entry(now)["at"])) + Vector2i(AIR, 0)])
		if e.has("arm"):
			all.append([e["arm"], 0, Vector2i(vec(entry(e["arm"])["at"])) + Vector2i(AIR, 0)])
		layers.append(all)
	return {"layers": layers, "size": [e["size"][0] + 2 * AIR, e["size"][1]], "anchor": [e["anchor"][0] + AIR, e["anchor"][1]], "scale": e["scale"], "moves": e["moves"],
		"shadow": e["shadow"], "shadow_offset": [e["shadow_offset"][0] + AIR, e["shadow_offset"][1]], "shirt": e["shirt"]}


static func cow(animal: Dictionary, pose: String = "steht-rechtsunten") -> String:
	var color: String = str(animal["color"]).trim_prefix("COLOR_").to_lower()
	return "kuh_%s_%s-%s" % [animal["breed"], color, pose] if animal["adult"] else "kalb_%s-steht-%s" % [color, pose.get_slice("-", 1)]


## Das Porträt oben links: die Figur von der Karte vor Himmel und Wiese.
static func portrait(figure: int, shirt: int, look: Dictionary = {}) -> String:
	var who: String = farmer(figure, shirt, 1, look)
	var name: String = "portraet/" + who
	if not _made.has(name):
		# Mittig steht die Gestalt, wie sie gezeichnet ist. So rutscht sie nicht mit jedem Hut.
		var drawn: Rect2i = _picture(farmer(figure, shirt, 1), 0).get_used_rect()
		var ground: Array = entry("ui_portraet_grund")["size"]
		_made[name] = {"layers": [[["ui_portraet_grund", 0, Vector2i.ZERO], [who, 0, Vector2i((int(ground[0]) - drawn.size.x) / 2, 3) - drawn.position]]],
			"size": ground, "anchor": [0, 0], "scale": 1}
	return name


## Das Bild an der Wand im Familienfenster, so groß wie die gezeichneten Gesichter daneben (ui_wand_*).
static func wall(figure: int, shirt: int, check: int, look: Dictionary) -> String:
	return _bust("wand", farmer(figure, shirt, check, look), Vector2i(37, 50), Vector2i(0, 1), 2, WALL)


## Kopf und Schultern in der Hofkarte auf dem Startbild, dahinter die Farbe des Hemds.
static func face(figure: int, shirt: int, check: int, look: Dictionary) -> String:
	var who: String = farmer(figure, shirt, check, look)
	return _bust("gesicht", who, Vector2i(20, 19), Vector2i(0, 1), 1, entry(who)["shirt"])


## at ist die Lage des Kopfs im Bild.
static func _bust(kind: String, who: String, size: Vector2i, at: Vector2i, zoom: int, back: String) -> String:
	var name: String = kind + "/" + who
	if not _made.has(name):
		var head: Vector2i = Vector2i(vec(entry(who.get_slice("/", 0))["head"][0])) + Vector2i(AIR, 0)
		_made[name] = {"layers": [[[who, 0, at - head]]], "size": [size.x, size.y], "anchor": [0, 0], "scale": 1, "back": back, "zoom": zoom}
	return name


## Stoffprobe für Listen: Farbe und Karogröße auf einen Blick. level 1 = riesige Karos, 8 = winzige.
static func swatch(shirt: int, level: int, side: int = 30) -> Texture2D:
	var key: String = "stoff/%d/%d/%d" % [shirt, level, side]
	if not _textures.has(key):
		var color := Color(entry(farmer(0, shirt, level))["shirt"])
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
