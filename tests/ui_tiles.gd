extends SceneTree
## Misst jede Kachel aller Fenster mit den längsten Werten: Schrift und Zeichen bleiben in der Kachel und decken sich
## nicht gegenseitig oder das Bild ab.
## Aufruf: godot --headless --path . --script res://tests/ui_tiles.gd

const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Main := preload("res://ui/main.tscn")
const Places := preload("res://ui/places.gd")
const Tiles := preload("res://ui/tiles.gd")
const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Run := preload("res://tests/run.gd")

## Größter Betrag, der in einer Partie vorkommen kann: 999 Gr 11.
const MONEY: int = 11999
const MANY: int = 999
## Das darf über einem Bild liegen: Ausrufezeichen, Haken, Karo des Verkäufers, das Haus auf der Wiese der Nachbarn.
const BADGES: Array[String] = ["ui_warnung", "ui_haken", "cloth", "ui_nachbarn"]

var problems: Array[String] = []
var checks: int = 0
var faces: Dictionary = {}
var _queue: Array = []
var _canvas := Control.new()
var _name: String = ""
var _was_held: bool = false


func _initialize() -> void:
	_go()


func _go() -> void:
	var watch := Run.ErrorWatch.new()
	OS.add_logger(watch)
	Saves.folder = "user://test_%d" % OS.get_process_id()
	Journal.folder = Saves.folder.path_join("protokolle")
	Report.folder = Saves.folder.path_join("berichte")
	Settings.path = Saves.folder.path_join("einstellungen.json")
	var main: Control = Main.instantiate()
	root.add_child(main)
	root.add_child(_canvas)
	_canvas.draw.connect(_draw)
	for i: int in 5:
		await process_frame
	for farms: int in [4, 8]:
		main.setup["count"] = farms
		main.start_new()
		for i: int in 30:
			await process_frame
		await _measure(main)
	print("Arten: ", faces)
	for p: String in problems.slice(0, 40):
		print("    ", p)
	for e: String in watch.errors.slice(0, 5):
		print(e)
	var good: bool = problems.is_empty() and watch.errors.is_empty() and checks > 0
	print("%s, %d Kacheln, %d Befunde" % ["BESTANDEN" if good else "FEHLGESCHLAGEN", checks, problems.size()])
	OS.remove_logger(watch)
	quit(0 if good else 1)


## Drei Zettel und zwei angenommene Aufträge, damit das Kontor nie leer gemessen wird.
func _fill_office(game: Object) -> void:
	var state: Dictionary = game.play.session.game.state
	state["contracts"] = []
	for c: Array in [["milk", 30, -1], ["cattle", 1, -1], ["hay", 96, -1], ["oats", 20, 0], ["cattle", 1, 0]]:
		state["contracts"].append({"id": state["next_id"], "owner": -1, "taker": c[2], "good": c[0], "qty": c[1], "delivered": 0, "price": MONEY, "due": int(state["round"]) + 1,
			"color": "COLOR_BLACK_PIED" if c[0] == "cattle" else "", "max_years": 12 if c[0] == "cattle" else 0, "counts": true})
		state["next_id"] += 1
	# Land von und für Nachbarn: mit Saat, ohne Saat und eine Wiese, dazu die eigenen Schilder.
	for i: int in [0, 1]:
		var farm: Dictionary = state["farms"][i]
		for plot: Dictionary in [farm["fields"][0], farm["fields"][2], farm["meadows"][0]]:
			plot["sale"] = {"price": MONEY, "floor": MONEY}
	state["farms"][1]["fields"][0].merge({"crop": "rye", "manured": true}, true)
	# Zwei Menschen am Gerät, damit auch das Fenster für den eigenen Zettel gemessen wird.
	state["farms"][1]["control"] = "human"


func _measure(main: Control) -> void:
	var game: Object = main.game
	_fill_office(game)
	var names: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/lehnszeit/names.json"))["cows"]
	Pen.watch = false
	for name: String in names:
		if Pen.width(name) > Pen.width(_name):
			_name = name
	for season: int in 4:
		var v: Dictionary = _extreme(game.play.view(0))
		v["season"] = season
		var lists: Dictionary = {}
		for location: String in Places.ORDER:
			for p: Dictionary in Places.build(game, v, location):
				for o: Dictionary in p["options"]:
					if o["action"].has("list"):
						lists[o["action"]["list"]] = p["page"]
				if location == "manor":
					lists["land_offers"] = p["page"]
				if p["look"] != "":
					lists[p["look"]] = p["page"]
		for list: String in lists:
			var window: Dictionary = lists[list].tiles(game, v, list)
			# Das Titelbild füllt den Innenraum, sonst stehen daneben dunkle Balken.
			var banner: String = window.get("banner", "")
			if banner != "" and int(Art.entry(banner)["size"][0]) < int(window["wide"]) - 8:
				problems.append("%s: Titelbild %s ist %d breit, das Fenster innen %d" % [list, banner, Art.entry(banner)["size"][0], int(window["wide"]) - 8])
			var all: Array = window.get("tiles", [])
			var slots: int = window.get("slots", all.size())
			for i: int in all.size():
				var t: Dictionary = all[i]
				var size: Vector2 = window.get("size", Tiles.SIZE)
				if i >= slots:
					size = Vector2(floorf((window["wide"] - 16 - 4 * (all.size() - slots - 1)) / (all.size() - slots)), 24)
				var bids: Array = [[]]
				for o: Dictionary in t["act"].get("pick", []):
					if o.has("count") and o["count"].get("in_tile", false):
						bids.append(o["count"]["preview"].call(MONEY / 12 * 12))
				for bid: Array in bids:
					_queue = [t, i >= slots, size, season, bid, "%s %s Jahreszeit %d" % [list, t["id"], season]]
					_canvas.queue_redraw()
					await process_frame
					await process_frame
					if not _queue.is_empty():
						problems.append("nicht gezeichnet: " + str(_queue[5]))


func _draw() -> void:
	if _queue.is_empty():
		return
	var t: Dictionary = _queue[0]
	_was_held = _queue[1]
	var size: Vector2 = _queue[2]
	var bid: Array = _queue[4]
	var what: String = _queue[5]
	_queue = []
	var held: bool = _was_held
	var pen := Pen.new(_canvas)
	Pen.seen = []
	Pen.watch = true
	if held:
		Tiles.held(pen, Rect2(Vector2.ZERO, size), t)
	else:
		Tiles.draw(pen, 0, 0, t, true, Pen.fit(t["name"], size.x - 4) if t["face"] != "build" else t["name"], 0, size, bid)
	Pen.watch = false
	checks += 1
	var face: String = "held" if held else t["face"]
	faces[face] = int(faces.get(face, 0)) + 1
	var box := Rect2(1, 1, size.x - 2, size.y - 2 + (10 if not bid.is_empty() else 0))
	var front: Array = Pen.seen.filter(func(s: Array) -> bool: return s[0] != "picture" and s[2].size.x > 0)
	var pictures: Array = Pen.seen.filter(func(s: Array) -> bool: return s[0] == "picture")
	for i: int in front.size():
		var a: Array = front[i]
		if str(a[1]).ends_with("…") and face != "offer" and str(a[1]).left(-1) != "" and not _name.begins_with(str(a[1]).left(-1)):
			problems.append("%s: abgeschnitten „%s“" % [what, a[1]])
		if not box.encloses(a[2]):
			problems.append("%s: „%s“ ragt hinaus %s aus %s" % [what, a[1], a[2], box])
		for b: Array in front.slice(i + 1):
			if a[2].intersects(b[2]):
				problems.append("%s: „%s“ und „%s“ decken sich" % [what, a[1], b[1]])
		if not BADGES.has(a[1]):
			for p: Array in pictures:
				if a[2].intersects(p[2]):
					problems.append("%s: „%s“ liegt auf dem Bild %s" % [what, a[1], p[1]])
					break


## Dieselbe Sicht, aber mit den größten Zahlen und dem längsten Namen.
func _extreme(v: Variant, key: String = "") -> Variant:
	if v is Dictionary:
		var out: Dictionary = {}
		for k: Variant in v:
			# Der Schwund steht je Ware da, ist aber keine Menge.
			out[k] = v[k] if k is String and k == "spoil_permille" else _extreme(v[k], str(k))
		return out
	if v is Array:
		return v.map(func(e: Variant) -> Variant: return _extreme(e, key))
	if v is int:
		if key in ["money", "ask", "price", "rent", "corvee_fee", "day_value", "day_price", "total", "each"]:
			return MONEY
		if key in ["qty", "open", "qty_max", "manure", "rye", "oats", "hay"]:
			return MANY
		if key in ["reputation", "favor", "health"]:
			return 100
	if v is String and key == "name" and Pen.width(v) < Pen.width(_name) and v != "":
		return _name
	return v
