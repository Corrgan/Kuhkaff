extends "res://tests/case.gd"
## Hut, Haare, Bart und Haarfarbe: Ohne Wahl sieht jede Figur aus wie früher, mit Wahl überall gleich, und nur, was zusammenpasst, wird angenommen.

const Art := preload("res://ui/art.gd")
const Family := preload("res://core/family.gd")
const Looks := preload("res://core/looks.gd")
const People := preload("res://ui/pages/people.gd")
const Main := preload("res://ui/main.gd")
const Pen := preload("res://ui/pen.gd")
const Texts := preload("res://io/texts.gd")
## Prüfwerte der Bilder aus der Zeit, als Hut, Haar und Bart noch fest im Bild steckten: je Gestalt, Hemd und Karo alle Einzelbilder
## samt Schatten, dazu die Porträts der Frauen. Das Porträt des Bauern war eine eigene Zeichnung, jetzt ist es die Figur von der Karte.
const BEFORE: String = "res://tests/faelle/figuren_vor_der_wahl.json"
const FILZ: Dictionary = {"hat": "filzhut", "hair": "zopf", "beard": "schnauzer", "hair_color": "rot"}


func _look(hat: String, hair: String, beard: String, color: String) -> Dictionary:
	return {"hat": hat, "hair": hair, "beard": beard, "hair_color": color}


## Jede Zusammenstellung, die zu einer Gestalt passt, in einer Haarfarbe.
func _all_looks(figure: int, color: String = "") -> Array:
	var out: Array = []
	for hat: String in Looks.choices(figure, "hat"):
		for hair: String in Looks.choices(figure, "hair"):
			for beard: String in Looks.choices(figure, "beard"):
				out.append(_look(hat, hair, beard, color))
	return out


## Prüfwert über alle Einzelbilder und den Schatten: jeder deckende Punkt mit Farbe und Lage zum Fußpunkt.
func _print_of(name: String) -> String:
	var e: Dictionary = Art.entry(name)
	var all: Array = []
	for i: int in (e["layers"] as Array).size():
		all.append([Art.frame(name, i).get_image(), -Art.vec(e["anchor"])])
	if e.has("shadow"):
		all.append([Art.shadow(name).get_image(), Art.vec(e["shadow_offset"]) - Art.vec(e["anchor"])])
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	for pair: Array in all:
		var img: Image = pair[0]
		var clean := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
		clean.blit_rect_mask(img, img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
		var used: Rect2i = clean.get_used_rect()
		h.update(str(Vector2i(pair[1]) + used.position, used.size).to_utf8_buffer())
		h.update(clean.get_region(used).get_data())
	return h.finish().hex_encode().left(16)


func test_without_a_choice_every_pixel_is_as_before() -> void:
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(BEFORE))
	same(before.size(), 6 * 8 * 3 + 4 * 8, "Prüfwerte")
	for shirt: int in Art.SHIRTS:
		for figure: int in 6:
			for check: int in [1, 3, 5]:
				var name: String = Art.body_name(figure, shirt, check)
				for look: Dictionary in [{}, Looks.USUAL[figure]]:
					same(_print_of(Art.farmer(figure, shirt, check, look)), before[name], name)
			if Family.FIGURE_IS_FEMALE[figure]:
				same(_print_of(Art.portrait(figure, shirt)), before["ui_portraet_%d_%d" % [figure, shirt]], "Porträt der Gestalt %d im Hemd %d" % [figure, shirt])


## Alles, was man wählen kann, hat ein Bild, und kein Bild liegt nutzlos herum.
func test_every_choice_has_pictures() -> void:
	var used: Dictionary = {}
	same(Looks.USUAL.size(), Family.FIGURE_IS_FEMALE.size(), "jede Gestalt hat ein eigenes Aussehen")
	for figure: int in Looks.USUAL.size():
		ok(Looks.fits(figure, Looks.USUAL[figure]), "Gestalt %d passt zu sich selbst" % figure)
		for part: String in Looks.PARTS:
			var all: Array = Looks.choices(figure, part)
			ok(all.has(Looks.USUAL[figure][part]), "Gestalt %d: %s" % [figure, part])
			same(all.size(), {"hat": 4, "hair": 4, "beard": 1 if Family.FIGURE_IS_FEMALE[figure] else 3, "hair_color": 7}[part], "Gestalt %d, Auswahl %s" % [figure, part])
		for color: String in Looks.HAIR_COLORS:
			for look: Dictionary in _all_looks(figure, color):
				for frame: Array in Art.entry(Art.farmer(figure, 0, 1, look))["layers"]:
					for layer: Array in frame:
						used[layer[0]] = true
	for name: String in Art.table():
		if name.begins_with("kopf_"):
			ok(used.has(name), "Auflage, die keiner trägt: " + name)
	for name: String in used:
		ok(Art.table().has(name), "kein Eintrag: " + name)


## Kein Hut und kein Zopf ist am Bildrand abgeschnitten, und keiner läuft kahl herum.
func test_nothing_is_cut_off() -> void:
	for figure: int in Looks.USUAL.size():
		for look: Dictionary in _all_looks(figure):
			var name: String = Art.farmer(figure, 0, 1, look)
			var e: Dictionary = Art.entry(name)
			var room := Rect2i(Vector2i.ZERO, Vector2i(Art.vec(e["size"])))
			for n: int in 4:
				var names: Array = e["layers"][n].map(func(l: Array) -> String: return str(l[0]).trim_suffix("_gruss").get_slice("-", 0))
				var want: Array = [Art.body_name(figure, 0, 1).get_slice("-", 0)] + ["kopf_" + look["beard"], "kopf_" + look["hair"], "kopf_" + look["hat"]].filter(func(s: String) -> bool: return s != "kopf_")
				same(names, want + (["arm_0"] if figure in [0, 6] else []), "%s: Ebenen von unten nach oben" % name)
				for layer: Array in e["layers"][n]:
					ok(room.encloses(Rect2i(layer[2], Vector2i(Art.vec(Art.entry(layer[0])["size"])))), "%s, Bild %d: %s ragt hinaus" % [name, n, layer[0]])


## Nur wer grüßt, lüftet den Hut, und ohne Hut sitzen die Haare wie immer.
func test_greeting_lifts_the_hat() -> void:
	for figure: int in Looks.USUAL.size():
		var greets: bool = figure in [0, 6]
		for look: Dictionary in _all_looks(figure):
			var layers: Array = Art.entry(Art.farmer(figure, 0, 1, look))["layers"]
			for n: int in 4:
				var low: bool = layers[n].any(func(l: Array) -> bool: return str(l[0]).ends_with("_gruss"))
				same(low, greets and n == 2 and look["hat"] != "", "Gestalt %d, Bild %d, %s" % [figure, n, look])


func test_beard_follows_the_hair() -> void:
	var worn: Callable = func(figure: int, look: Dictionary) -> Array: return Art.entry(Art.farmer(figure, 0, 1, look))["layers"][0].map(func(l: Array) -> String: return l[0]).slice(1, 3)
	same(worn.call(2, _look("", "haarkranz", "vollbart", "")), ["kopf_vollbart-weiss", "kopf_haarkranz-braun"], "der Bauer, wie er gezeichnet ist")
	same(worn.call(2, _look("", "zopf", "schnauzer", "rot")), ["kopf_schnauzer-rot", "kopf_zopf-rot"], "gefärbt")
	same(worn.call(7, _look("", "kurz", "vollbart", "")), ["kopf_vollbart-braun", "kopf_kurz-braun"], "der Jungbauer hat noch keinen weißen Bart")
	same(worn.call(3, _look("", "dutt", "", ""))[0], "kopf_dutt-grau", "Oma ist grau")
	same(worn.call(3, _look("", "dutt", "", "schwarz"))[0], "kopf_dutt-schwarz", "oder schwarz")


## Karte, Porträt, Hofkarte und Wand zeigen Punkt für Punkt dieselbe Figur.
func test_same_figure_everywhere() -> void:
	for figure: int in Looks.USUAL.size():
		for look: Dictionary in _all_looks(figure, "blond"):
			var who: String = Art.farmer(figure, 3, 1, look)
			var body: Image = Art.frame(who).get_image()
			for name: String in [Art.portrait(figure, 3, look), Art.face(figure, 3, 1, look), Art.wall(figure, 3, 1, look)]:
				var e: Dictionary = Art.entry(name)
				var img: Image = Art.frame(name).get_image()
				var zoom: int = e.get("zoom", 1)
				var at: Vector2i = e["layers"][0][-1][2]
				var wrong: int = 0
				var seen: int = 0
				for y: int in img.get_height():
					for x: int in img.get_width():
						var from := Vector2i(floori(float(x) / zoom), floori(float(y) / zoom)) - at
						if Rect2i(Vector2i.ZERO, body.get_size()).has_point(from) and body.get_pixelv(from).a > 0:
							seen += 1
							wrong += int(img.get_pixel(x, y) != body.get_pixelv(from))
				same(wrong, 0, "%s weicht ab" % name)
				ok(seen > 150 and seen < img.get_width() * img.get_height(), "%s zeigt die Figur: %d Punkte" % [name, seen])
				same(img.get_size(), Vector2i(Art.vec(e["size"])), name + ": Größe")


# --- Wahl und Wechsel -------------------------------------------------------------------------------

func test_changing_the_figure_replaces_what_does_not_fit() -> void:
	for from: int in Looks.USUAL.size():
		for to: int in Looks.USUAL.size():
			same(Looks.moved(from, to, Looks.USUAL[from]), Looks.USUAL[to], "ohne Wahl kommt jede Gestalt, wie sie ist: %d nach %d" % [from, to])
			for look: Dictionary in _all_looks(from, "rot"):
				var now: Dictionary = Looks.moved(from, to, look)
				ok(Looks.fits(to, now), "%d nach %d: %s wird %s" % [from, to, look, now])
				same(now["hair_color"], "rot", "die Haarfarbe bleibt")
	same(Looks.moved(0, 7, FILZ), FILZ, "von Mann zu Mann bleibt alles")
	same(Looks.moved(0, 1, FILZ), _look("haube", "schlicht", "", "rot"), "von Mann zu Frau")
	same(Looks.moved(1, 3, _look("", "zoepfe", "", "")), _look("", "zoepfe", "", ""), "ohne Hut bleibt ohne Hut")
	same(Looks.moved(1, 6, _look("", "zoepfe", "", "")), _look("", "kurz", "", ""), "auch von Frau zu Mann")


func _farms(second: Dictionary) -> Dictionary:
	var farms: Array = []
	for i: int in 4:
		farms.append({"name": "Hof %d" % i, "control": "human", "shirt": i}.merged(second if i == 1 else {}))
	return {"seed": 1, "farms": farms}


## Was nicht zur zweiten Gestalt (Bauer oder Bäuerin) passt oder gar kein Aussehen ist.
func _wrong() -> Array:
	return [[0, FILZ.merged({"hat": "haube"}, true), "Haube für den Bauern"], [1, _look("strohhut", "schlicht", "", ""), "Strohhut für die Bäuerin"], [1, _look("", "schlicht", "vollbart", ""), "Bäuerin mit Bart"],
		[1, _look("", "wuschelkopf", "", ""), "fremde Frisur"], [0, _look("", "kurz", "", ""), "die Frisur vom Jungbauern"], [0, _look("", "", "", ""), "kahl"], [0, FILZ.merged({"hat": "zylinder"}, true), "unbekannter Hut"],
		[0, FILZ.merged({"hair_color": "gruen"}, true), "unbekannte Farbe"], [0, FILZ.merged({"hat": 1}, true), "Zahl"], [0, FILZ.merged({"hat": null}, true), "nichts"], [0, {}, "leer"], [0, {"hat": "filzhut"}, "unvollständig"],
		[0, FILZ.merged({"nose": "rot"}), "zu viel"], [0, "filzhut", "Text"], [0, null, "null"]]


func test_config_refuses_what_does_not_fit() -> void:
	var data: Dictionary = epoch()
	for row: Array in _wrong():
		same(Game.create(data, _farms({"figure": row[0], "look": row[1]}))["reason"], "config_farm", row[2])
	same(Game.create(data, _farms({"look": Looks.USUAL[1]}))["reason"], "config_farm", "Aussehen ohne Gestalt")
	var made: Dictionary = Game.create(data, _farms({"figure": 0, "look": FILZ}))
	same(made["reason"], "", "was passt, geht")
	same(made["game"].state["farms"][1]["look"], FILZ, "und steht im Stand")
	same(made["game"].state["farms"][3]["look"], Looks.USUAL[3], "die anderen, wie sie gezeichnet sind")
	same(made["game"].view(0)["farms"][1]["look"], FILZ, "alle sehen es")
	made = Game.create(data, _farms({"figure": 7}))
	same(made["game"].state["farms"][1]["look"], Looks.USUAL[7], "Gestalt ohne Aussehen")


func test_saves_refuse_what_does_not_fit() -> void:
	var data: Dictionary = epoch()
	for row: Array in _wrong():
		var game: Game = Game.create(data, _farms({"figure": row[0]}))["game"]
		same(Game.from_json(data, game.to_json())["reason"], "", "vorher lädt er")
		game.state["farms"][1]["look"] = row[1]
		same(Game.from_json(data, Canon.to_text(game.state))["reason"], "save_broken", row[2])
	var other: Game = Game.create(data, _farms({"figure": 0, "look": FILZ}))["game"]
	same(Game.from_json(data, other.to_json())["game"].state["farms"][1]["look"], FILZ, "gespeichert und geladen")
	for value: Variant in [1, "ja", null]:
		var state: Dictionary = other.state.duplicate(true)
		state["farms"][1]["head"]["chosen"] = value
		same(Game.from_json(data, Canon.to_text(state))["reason"], "save_broken", "chosen ist %s" % [value])


func test_every_choice_has_a_name_that_fits() -> void:
	Texts.setup()
	for figure: int in Looks.USUAL.size():
		for part: String in Looks.PARTS:
			for id: String in Looks.choices(figure, part):
				var key: String = "UI_LOOK_" + (id if id != "" else "no_" + part).to_upper()
				ok(Texts.has_key(key) and Pen.width(Texts.say(key)) <= Main.LOOK_WIDE, "%s: „%s“ ist %.1f breit" % [key, Texts.say(key), Pen.width(Texts.say(key))])


# --- Familienfenster --------------------------------------------------------------------------------

func test_family_window_shows_the_chosen_figure() -> void:
	var game: Game = Game.create(epoch(), _farms({"figure": 0, "look": FILZ}))["game"]
	var face: Callable = func(farm: int) -> String: return People._adults(game.view(farm))[0]["face"]
	same(face.call(1), Art.wall(0, 1, game.view(1)["farms"][1]["shirt_check"], FILZ), "die gewählte Figur")
	for i: int in [0, 2, 3]:
		same(face.call(i), "ui_wand_tochter" if game.state["farms"][i]["head"]["female"] else "ui_wand_du", "ohne Wahl wie bisher, Hof %d" % i)
	same(People._adults(game.view(1))[1]["face"], "ui_wand_mudder", "Mudder bleibt Mudder")
	# Nach dem Erbfall führt ein anderer Kopf den Hof. Auf der Karte bleibt die Figur stehen.
	var farm: Dictionary = game.state["farms"][1]
	for girl: bool in [true, false]:
		farm["head"]["chosen"] = true
		farm["kids"] = [{"id": 900, "name": "Wiebke" if girl else "Hinnerk", "female": girl, "born": -80, "gift": "smith", "learned": "", "trade": "", "until": 0, "asked": -1}]
		farm["heir_due"] = true
		Family.inherit(game.data, game.state, 1, 900, 0)
		same([face.call(1), farm["figure"], farm["look"]], ["ui_wand_tochter" if girl else "ui_wand_sohn", 0, FILZ], "Erbe")
	farm["head"]["chosen"] = true
	Family.relative(game.data, game.state, 1, 0)
	ok(face.call(1) in ["ui_wand_tochter", "ui_wand_du"], "entfernte Verwandtschaft")
