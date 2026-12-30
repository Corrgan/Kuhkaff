extends "res://tests/case.gd"
## Bilder, Karte und Texte: Alles, was genannt wird, ist da, lesbar und passt zu den Angaben. Und nichts liegt nutzlos herum.

const Art := preload("res://ui/art.gd")
const Family := preload("res://core/family.gd")
const Main := preload("res://ui/main.gd")
const Texts := preload("res://io/texts.gd")
const Places := preload("res://ui/places.gd")
const Pen := preload("res://ui/pen.gd")

const PO: String = "res://locale/de.po"


func _json(path: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string(path))


func _whole(value: Variant, from: int, to: int) -> bool:
	return (typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT) and float(value) == floorf(value) and value >= from and value <= to


func test_pictures_match_their_table() -> void:
	var used: Dictionary = {}
	var table: Dictionary = Art.table()
	var listed: int = 0
	for path: String in Art.TABLES:
		listed += (_json(path) as Dictionary).size()
	ok(listed == table.size(), "Ein Name steht in zwei Tabellen")
	var hung: Array = []
	for e: Dictionary in table.values():
		for part: Dictionary in e.get("parts", []):
			ok(table.has(part["art"]) and (part["at"] as Array).size() == 2, "Unbekanntes Teil: %s" % [part])
			hung.append(part["art"])
	for name: String in table:
		var e: Dictionary = table[name]
		if e.has("seasons"):
			var looks: Array = e["seasons"]
			ok(looks.size() == 4 and looks.any(func(n: Variant) -> bool: return n != null), name + ": Jahreszeiten")
			ok(looks.all(func(n: Variant) -> bool: return n == null or table.has(n) and table[n].has("files")), "%s: unbekanntes Bild in %s" % [name, looks])
			continue
		var size: Array = e["size"]
		var files: Array = e["files"].duplicate()
		ok(not files.is_empty(), name + ": kein Bild")
		ok(_whole(e["scale"], 1, 8), name + ": Vergrößerung")
		# Teile haben denselben Fußpunkt wie ihr Haus, der liegt meist neben dem Teil.
		ok(hung.has(name) or _whole(e["anchor"][0], 0, size[0]) and _whole(e["anchor"][1], 0, size[1]), "%s: Anker %s außerhalb von %s" % [name, e["anchor"], size])
		if e.has("shadow"):
			used[e["shadow"]] = true
			ok(_read(e["shadow"]) != null and (e["shadow_offset"] as Array).size() == 2, "%s: Schatten %s fehlt oder ist kaputt" % [name, e["shadow"]])
		ok(not e.has("masks") or (e["masks"] as Array).size() == files.size() and e.has("swap"), name + ": Masken")
		for file: String in files + e.get("masks", []):
			used[file] = true
			var img: Image = _read(file)
			if img == null:
				ok(false, "%s: Bild %s fehlt oder ist kaputt" % [name, file])
				continue
			var want := Vector2i(int(size[0]), int(size[1]))
			if e.has("columns"):
				want *= Vector2i(int(e["columns"]), ceili(float(e["count"]) / float(e["columns"])))
			ok(img.get_size() == want, "%s: %s ist %s, angegeben ist %s" % [name, file, img.get_size(), want])
			ok(not img.is_invisible(), "%s: %s ist leer" % [name, file])
		for move: String in e.get("moves", {}):
			var m: Dictionary = e["moves"][move]
			ok(float(m["fps"]) >= 1 and float(m["fps"]) <= 60 and not (m["frames"] as Array).is_empty(), "%s: Bewegung %s" % [name, move])
			ok((m["frames"] as Array).all(func(n: Variant) -> bool: return _whole(n, 0, files.size() - 1)), "%s: Bewegung %s nennt Bilder, die es nicht gibt" % [name, move])
		if e.has("border"):
			ok(_whole(e["border"], 1, 8) and int(size[0]) > 2 * int(e["border"]) and int(size[1]) > 2 * int(e["border"]), name + ": Rand")
		if e.has("glyphs"):
			var widths: Array = e["widths"]
			ok(str(e["glyphs"]).length() == widths.size() and widths.all(func(w: Variant) -> bool: return _whole(w, 1, 32)) and _whole(e["gap"], 0, 8), name + ": Zeichen und Breiten")
			ok(widths.reduce(func(sum: int, w: float) -> int: return sum + int(w), 0) == int(size[0]), name + ": Breiten ergeben nicht das Bild")
		if e.has("columns"):
			ok(_whole(e["count"], 1, 1000) and _whole(e["columns"], 1, 64) and _whole(e["fps"], 1, 60) and (e["at"] as Array).size() == 2, name + ": Angaben zum Bilderbogen")
		for s: Dictionary in e.get("says", []):
			ok(s["text"] == "ANSWER" or Texts.has_key(s["text"]), "%s: Sprechtext %s fehlt" % [name, s["text"]])
			ok(_whole(s["from"], 0, s["to"]) and _whole(s["to"], s["from"], int(e["count"]) - 1), "%s: Bilder für %s" % [name, s["text"]])
		for what: String in e.get("pays", {}):
			ok(what in ["cost", "rent", "fine"] and _whole(e["pays"][what], 0, int(e["count"]) - 1) and (e["pays_at"] as Array).size() == 2 and (e["pays_between"] as Array).size() == 2, "%s: Betrag %s" % [name, what])
		if e.has("rise"):
			ok(_whole(e["rise"], 1, 100) and (e["moves"] as Dictionary).has("rise"), name + ": Aufstieg")
		if e.has("plaid"):
			var cloth: Dictionary = e["plaid"]
			ok(_whole(cloth["field"], 1, 16) and (cloth["light"] as Array).size() == 3 and (cloth["shade"] as Array).size() == 3, name + ": Karo")
			var lines: Dictionary = cloth["lines"]
			ok(_whole(lines["gap"], 0, 320) and _whole(lines["width"], 1, 16) and (lines["at"] as Array).size() == 2, name + ": Überkaro")
			for color: String in [cloth["mark_light"], cloth["mark_shade"], lines["light"], lines["shade"]] + cloth["light"] + cloth["shade"]:
				ok(Color.html_is_valid(color), "%s: Farbe %s" % [name, color])
		for color: String in (e.get("swap", {}) as Dictionary).keys() + (e.get("swap", {}) as Dictionary).values() + ([e["shirt"]] if e.has("shirt") else []):
			ok(Color.html_is_valid(color), "%s: Farbe %s" % [name, color])
	for file: String in _files(Art.FOLDER):
		if file.ends_with(".png"):
			ok(used.has(file.trim_prefix(Art.FOLDER + "/")), "Bild ohne Eintrag: " + file)


## Bild aus den rohen Bytes, ohne Fehlermeldung von Godot bei falscher Kennung. null = fehlt oder kaputt.
func _read(file: String) -> Image:
	var path: String = Art.FOLDER.path_join(file)
	if not FileAccess.file_exists(path):
		return null
	var bytes: PackedByteArray = FileAccess.get_file_as_bytes(path)
	if bytes.size() < 57 or bytes.slice(0, 8).hex_encode() != "89504e470d0a1a0a" or bytes.slice(-12).hex_encode() != "0000000049454e44ae426082":
		return null
	var img := Image.new()
	return img if img.load_png_from_buffer(bytes) == OK else null


func test_map_fits() -> void:
	var table: Dictionary = Art.table()
	var m: Dictionary = _json("res://assets/map.json")
	var area := Rect2(Vector2(-64, -64), Vector2(m["size"][0], m["size"][1]) + Vector2(128, 128))
	for season: int in 4:
		var ground: String = Art.look(m["ground"], season)
		ok(ground != "" and table[ground]["size"] == m["size"], "Boden so groß wie die Karte, Jahreszeit %d" % season)
	for name: String in ["feld_brache", "feld_stoppel", "feld_gesaet", "feld_roggen", "feld_roggen_reif", "feld_hafer_reif", "wiese", "wiese_gemaeht"]:
		ok(table.has(name), "Land ohne Bild: " + name)
	for id: String in m["weather"]:
		ok(epoch()["weather_by_id"].has(id) and table.has(m["weather"][id]), "Wetter auf der Karte: " + id)
	for t: Dictionary in m["things"]:
		ok(table.has(t["art"]), "Karte nennt unbekanntes Bild: %s" % [t["art"]])
		ok(area.has_point(Art.vec(t["at"])), "%s liegt außerhalb: %s" % [t["art"], t["at"]])
	for part: String in ["fields", "meadows", "cows"]:
		for at: Array in m[part]:
			ok(area.has_point(Art.vec(at)), "%s außerhalb: %s" % [part, at])
	same(Art.SHIRTS, epoch()["rules"]["game"]["farms_max"], "für jeden Hof ein eigenes Hemd")
	for shirt: int in Art.SHIRTS:
		for figure: int in Family.FIGURE_IS_FEMALE.size():
			for check: int in range(1, 9):
				ok(table.has(Art.body_name(figure, shirt, check)), "Gestalt %d im Hemd %d, Karostufe %d" % [figure, shirt, check])
	var next: int = Family.FIGURE_IS_FEMALE.size()
	ok(not table.has(Art.body_name(next, 0, 1)), "Bilder für eine Gestalt %d, die der Kern nicht kennt" % next)
	same((m["cow_poses"] as Array).size(), (m["cows"] as Array).size(), "je Weideplatz eine Haltung")
	for breed: Dictionary in epoch()["breeds"].values():
		for color: String in breed["colors"]:
			for pose: String in m["cow_poses"] + ["steht-rechtsunten"]:
				for adult: bool in [true, false]:
					var art: String = Art.cow({"breed": breed["id"], "color": color, "adult": adult}, pose)
					ok(table.has(art), "Bild für " + art)


## Die Karten der anderen Orte: Boden in Kartengröße, nur bekannte Bilder, nichts außerhalb.
func test_other_maps_fit() -> void:
	var table: Dictionary = Art.table()
	var files: Array = Array(DirAccess.get_files_at("res://assets")).filter(func(f: String) -> bool: return f.begins_with("map_") and f.ends_with(".json"))
	for place: Dictionary in Places.LOCATIONS.values():
		ok(place["map"] == "res://assets/map.json" or files.has(str(place["map"]).get_file()), "Karte fehlt: %s" % place["map"])
	for file: String in files:
		ok(Places.LOCATIONS.values().any(func(p: Dictionary) -> bool: return str(p["map"]).get_file() == file), "Karte ohne Ort: " + file)
		var m: Dictionary = _json("res://assets/" + file)
		var area := Rect2(Vector2(-64, -64), Vector2(m["size"][0], m["size"][1]) + Vector2(128, 128))
		for season: int in 4:
			var ground: String = Art.look(m["ground"], season)
			ok(ground != "" and table[ground]["size"] == m["size"], "%s: Boden so groß wie die Karte, Jahreszeit %d" % [file, season])
		for id: String in m.get("weather", {}):
			ok(epoch()["weather_by_id"].has(id) and table.has(m["weather"][id]), "%s: Wetter %s" % [file, id])
		for t: Dictionary in m["things"]:
			ok(table.has(t["art"]), "%s nennt unbekanntes Bild: %s" % [file, t["art"]])
			ok(area.has_point(Art.vec(t["at"])), "%s: %s liegt außerhalb: %s" % [file, t["art"], t["at"]])
		for at: Array in m.get("herd", []):
			ok(area.has_point(Art.vec(at)), "%s: Kuhplatz außerhalb: %s" % [file, at])
		same((m.get("herd_poses", []) as Array).size(), (m.get("herd", []) as Array).size(), file + ": je Kuhplatz eine Haltung")
		for breed: Dictionary in epoch()["breeds"].values():
			for color: String in breed["colors"]:
				for pose: String in m.get("herd_poses", []):
					for adult: bool in [true, false]:
						ok(table.has(Art.cow({"breed": breed["id"], "color": color, "adult": adult}, pose)), "%s: Kuh %s %s %s" % [file, breed["id"], color, pose])


## Angebote, eigene Kühe und Nachbars Vieh kommen aus verschiedenen Stellen der Sicht. Aus jeder muss ein Bild werden.
func test_every_cow_in_view_has_a_picture() -> void:
	var table: Dictionary = Art.table()
	var game: Game = new_game(7, 4)
	var view: Dictionary = game.view(0)
	var cows: Array = view["offers"] + view["me"]["cows"]
	for farm: Dictionary in view["farms"]:
		cows += farm.get("herd", [])
	ok(not (view["offers"] as Array).is_empty(), "Kein Angebot zum Prüfen")
	for cow: Dictionary in cows:
		ok(cow.has("adult") and table.has(Art.cow(cow)), "Kuh ohne Bild: %s" % [cow])


## Ohne diese Beizettel würde Godot die Bilder umwandeln, und im fertigen Paket fehlten die rohen Dateien.
func test_assets_go_into_the_package_unchanged() -> void:
	for file: String in _files("res://assets"):
		if file.get_extension() in ["png", "ttf"]:
			var note := ConfigFile.new()
			ok(note.load(file + ".import") == OK and note.get_value("remap", "importer", "") == "keep", "Beizettel fehlt: " + file)


func _files(folder: String) -> Array:
	var out: Array = []
	for file: String in DirAccess.get_files_at(folder):
		out.append(folder.path_join(file))
	for sub: String in DirAccess.get_directories_at(folder):
		out.append_array(_files(folder.path_join(sub)))
	return out


func _scripts(folder: String) -> Array:
	return _files(folder).filter(func(file: String) -> bool: return file.ends_with(".gd"))


## Jeder Text, den die Bedienung nennt, steht in de.po, und jeder Bedienungstext wird gebraucht.
func test_texts_of_the_interface() -> void:
	var have: Dictionary = {}
	var find := RegEx.create_from_string("(?m)^msgid \"(.+)\"\\nmsgstr \"(.*)\"$")
	for hit: RegExMatch in find.search_all(FileAccess.get_file_as_string(PO)):
		ok(not have.has(hit.get_string(1)), "doppelt: " + hit.get_string(1))
		ok(hit.get_string(2).strip_edges() != "", "leer: " + hit.get_string(1))
		have[hit.get_string(1)] = hit.get_string(2)
	var used: Dictionary = {}
	var starts: Array = []
	find = RegEx.create_from_string("\"((?:UI|HELP)_[A-Z0-9_]+)(%s|%d)?")
	for path: String in _scripts("res://ui"):
		for hit: RegExMatch in find.search_all(FileAccess.get_file_as_string(path)):
			var key: String = hit.get_string(1)
			if key.ends_with("_"):
				starts.append(key)
				ok(have.keys().any(func(k: String) -> bool: return k.begins_with(key)), "kein Text beginnt mit " + key)
			else:
				used[key] = true
				ok(have.has(key), "Text fehlt: %s (%s)" % [key, path.get_file()])
	# Sprechtexte stehen nicht im Programm, sondern beim Bilderbogen.
	var table: Dictionary = Art.table()
	for name: String in table:
		for s: Dictionary in table[name].get("says", []):
			used[s["text"]] = true
	for term: String in Main.TERMS:
		for part: String in ["HEAD", "TEXT"]:
			used["HELP_%s_%s" % [term, part]] = true
			ok(have.has("HELP_%s_%s" % [term, part]), "Hilfe fehlt: " + term)
	starts.erase("HELP_")
	# Die Einzahl nennt kein Programm: Texts.say nimmt sie, wenn im Grundeintrag dieser Platzhalter 1 ist.
	var single := RegEx.create_from_string("^(.+?)_ONE(?:_([A-Z_]+))?$")
	for key: String in have:
		if key.begins_with("UI_") or key.begins_with("HELP_"):
			var one: RegExMatch = single.search(key)
			var base: String = one.get_string(1) if one != null and not used.has(key) else key
			ok(used.has(base) or starts.any(func(s: String) -> bool: return base.begins_with(s)), "Text ohne Verwendung: " + key)
			if base != key:
				var name: String = one.get_string(2).to_lower() if one.get_string(2) != "" else "n"
				ok(str(have.get(base, "")).contains("{%s}" % name), "Einzahl ohne Platzhalter {%s} im Grundeintrag: %s" % [name, key])


## Unten links stehen höchstens zwei Zeilen in ganzer Breite (1920 x 1080: 480 Punkte). Was länger wäre, würde abgeschnitten.
func test_messages_fit_in_two_lines() -> void:
	Texts.setup()
	var find := RegEx.create_from_string("(?m)^msgid \"(.+)\"\\nmsgstr \"(.*)\"$")
	var slot := RegEx.create_from_string("\\{[a-z_]+\\}")
	var checked: int = 0
	for hit: RegExMatch in find.search_all(FileAccess.get_file_as_string(PO)):
		var key: String = hit.get_string(1)
		if key.begins_with("UI_") or key.begins_with("HELP_") or key.begins_with("BAILIFF_") or key.begins_with("REPLAY_"):
			continue
		checked += 1
		var line: String = slot.sub(Texts.say(key), "Kiek-in-de-Köök", true)
		var rows: int = Pen.wrap(line, 453).size()
		ok(rows <= 2, "%s braucht %d Zeilen" % [key, rows])
	ok(checked > 100, "Meldungen gefunden: %d" % checked)


func test_sayings() -> void:
	var list: Array = _json("res://data/sprueche.json")
	ok(list.size() > 10, "zu wenige Sprüche")
	for s: Dictionary in list:
		ok(str(s["text"]).strip_edges() != "" and not (s["epoche"] as Array).is_empty(), "Spruch unvollständig: %s" % s)
