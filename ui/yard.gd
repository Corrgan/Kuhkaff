extends Control
## Bedienung eines Orts: Leiste, Wimpel, Schild am gewählten Gebäude, Auswahl, Kachelfenster, Rückfrage und Menge.
## Am Rand steht nur Anzeige, bedient wird nur der Ort selbst. Was es wo gibt, sagt places.gd; hier wird gewählt und gezeichnet.
## Alles in Kartenpunkten: Ein Punkt misst scale_now() Bildschirmpixel (2, 4 oder 8), die kleine Schrift halb so viel.

const Sound := preload("res://ui/sound.gd")
const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Amount := preload("res://ui/amount.gd")
const Look := preload("res://ui/look.gd")
const Map := preload("res://ui/map.gd")
const Hands := preload("res://ui/hands.gd")
const Places := preload("res://ui/places.gd")
const Rumble := preload("res://ui/rumble.gd")
const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")
const Privacy := preload("res://io/privacy.gd")
const Truhe := preload("res://ui/yard_window.gd")
const Rim := preload("res://ui/yard_rim.gd")
const Mudder := preload("res://ui/mudder.gd")
const Settings := preload("res://io/settings.gd")
const AtPlace := preload("res://ui/yard_place.gd")
const Talents := preload("res://ui/yard_talents.gd")
const Deal := preload("res://ui/yard_deal.gd")
const Trough := preload("res://ui/yard_trough.gd")
const Tags := preload("res://ui/yard_tags.gd")

const NATIVE := Vector2(480, 270)
const SCALES: Array[int] = [8, 4, 2]
## Kartenpunkte, die ohne Zutun mindestens zu sehen sind. Weiter weg als die Bedienung, damit mehr vom Hof aufs Bild passt.
const SEEN := Vector2i(640, 360)
## So lange muss Feierabend gehalten werden. Wer kürzer als TAP_MSEC drückt, will ins Menü.
const HOLD_MSEC: int = Rim.HOLD_MSEC
const TAP_MSEC: int = 300
const NOTE_MSEC: int = 5000
const TIP_MSEC: int = 300
## So weit muss die Maus nach einem Klick weiter, bevor wieder ein Schild kommt.
const CLICK_QUIET: float = 8.0
const REPEAT_FIRST: int = 350
const REPEAT_EVERY: int = 60
const FLASH_MSEC: int = 900
const BUBBLE_MSEC: int = 8000
const TOP: int = Rim.TOP
const SMALL_STEP: int = 1
const BIG_STEP: int = 10
const WAYS: Dictionary = {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}

var game: Control
var map: Map
var hands := Hands.new()
var _tiles := Truhe.new(self)
var _rim := Rim.new(self)
var _house := AtPlace.new(self)
var talents := Talents.new(self)
var deal := Deal.new(self)
var trough := Trough.new(self)
var tags := Tags.new(self)
var location: String = "yard"
var places: Array[Dictionary] = []
## Plätze aller Orte, für Wimpel und LT und RT.
var everywhere: Array[Dictionary] = []
## Wird gerade ein Gebot eingestellt? Dann gehört die Menge zum Bieten, nicht zum Hauptpunkt der Kachel.
var bidding: bool = false
## Der zweite Schritt einer Mengenwahl, etwa der Preis nach der Menge. {} = der erste.
var _stage: Dictionary = {}
## Gewählter Platz und worin man gerade steckt: „yard“, „menu“, „tiles“, „ask“, „pick“, „count“, „talents“, „master“, „deal“, „feed“.
var at: String = ""
var mode: String = "yard"
var choice: int = 0
var list: String = ""
var window: Dictionary = {}
var tile: int = 0
var amount: int = 1
var info: bool = false
## Wurde zuletzt der Controller benutzt? Danach richten sich die Tastenbilder.
var pad: bool = false
## Namen durch Ersatznamen tauschen, für das Bildschirmfoto im Fehlerbericht.
var plain: bool = false
## Was gerade wo zu klicken ist, in Punkten: {Kennung: Rect2}
var zones: Dictionary = {}
## Kennungen, die je zwei verschiedene Flächen bekamen, die erste war dann nicht mehr zu treffen. Für den Test.
var clashes: Dictionary = {}
## Die gesperrt gezeichneten Knöpfe.
var off_zones: Dictionary = {}
## Was übereinander liegen kann, in der Reihenfolge des Zeichnens, und wo das Schild steht.
var drawn: Array[String] = []
var sign_at := Rect2()
## Was beim Überfahren mit der Maus erklärt wird: [[Rect2, Text]], in Punkten.
var tips: Array = []
var _hover_at := Vector2.INF
var _hover_since: int = 0
var _tip_shown: String = ""
## Die Reserve ist für diesen einen Verkauf freigegeben.
var released: bool = false
## Die Liste dieser Jahreszeit: Runde, in der sie aufgenommen wurde, und was damals anstand.
const LIST_MOST: int = 5
var listed: int = -1
var _season: Array = []
## Sie ist von selbst aufgegangen und wurde noch nicht angefasst.
var opened_itself: bool = false
var _mudder := Mudder.new(self)
## So viel soll die nächste Mengenwahl vorschlagen. 0 = wie üblich.
var _wanted: int = 0
var _clicked_at := Vector2.INF
## Beginn des Haltens, -1 = nicht gehalten.
var held_since: int = -1
var _solid: Array[Rect2] = []
var _view: Dictionary = {}
var _direct: bool = false
var _roll: int = 0
var _note: Array = ["", 0]
## Was auf den letzten Handel geantwortet wurde. Steht bis zur nächsten Eingabe, auch über offenen Fenstern.
var _answer: String = ""
var _flash: Array = [[], 0]
var _bubble: Array = ["", "", 0]
var _mouse_hold: bool = false
## „Info“ wird mit der Maus gehalten wie mit der Taste: Loslassen schließt.
var _mouse_info: bool = false
## Gedrückt gehaltener Zählknopf: [Befehl, nächste Wiederholung]
var _repeat: Array = []
var _warned: bool = false
var _last_look: Array = []
var _last_device: int = -2
var _stale: bool = true
var _strip: Control
var _over: Control
var _pen: Pen


func _init(owner_game: Control, place_map: Map) -> void:
	game = owner_game
	map = place_map
	set_anchors_preset(Control.PRESET_FULL_RECT)
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	at = Places.LOCATIONS[location]["start"]


func _ready() -> void:
	_wire()
	_strip = _layer(true)
	_strip.draw.connect(_tiles.draw_strip)
	_over = _layer(false)
	_over.draw.connect(_draw_over)
	resized.connect(_on_resized)


func _wire() -> void:
	map.zoom = map_scale()
	if not map.picked.is_connected(_on_picked):
		map.picked.connect(_on_picked)
		map.pointed.connect(_on_pointed)


## Abgesteckt sind alle freien Plätze, wählbar ist der erste: Dorthin legt der Kern den Kauf. Die übrigen führen auf ihn.
func _alias_free() -> void:
	map.alias = {}
	var free: Array = map.roles.filter(func(id: String) -> bool: return id.begins_with("side") and int(place(id)["quick"]) >= 0)
	if free.is_empty():
		return
	for i: int in map.plan.get("sidelines", []).size():
		if not map.roles.has("side%d" % i):
			map.alias["side%d" % i] = free[0]


## Was nebenbei etwas gebracht hat: je Gebäude steigt eine Münze auf. coins = [[sideline, Pfennig], …].
func show_coins(coins: Array) -> void:
	for coin: Array in coins:
		for offer: Dictionary in _view["me"]["sidelines"]["offers"]:
			if offer["id"] == coin[0] and offer["owned"]:
				var r: Rect2 = map.place_of("side%d" % (int(offer["place"]) - 1))
				map.lift(Amount.new(coin[1], Look.PAPER_LIGHT, r.get_center(), map.zoom))


## Geht an einen anderen Ort, ohne Auswahl und Fenster mitzunehmen.
func visit(to: String) -> void:
	location = to
	map = game.map_for(to)
	_wire()
	mode = "yard"
	choice = 0
	at = Places.LOCATIONS[to]["start"]
	_here()
	map.jump(_aim())
	touch()


func _here() -> void:
	places.assign(everywhere.filter(func(p: Dictionary) -> bool: return p["location"] == location))
	map.roles = places.map(func(p: Dictionary) -> String: return p["id"])
	_alias_free()
	map.show_view(_view)
	if place().is_empty():
		at = places[0]["id"]
		mode = "yard"
	map.mark(at)


func _layer(clip: bool) -> Control:
	var c := Control.new()
	c.clip_contents = clip
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.set_anchors_preset(Control.PRESET_FULL_RECT if not clip else Control.PRESET_TOP_LEFT)
	add_child(c)
	return c


# --- Raster -----------------------------------------------------------------------------------------

## Bildschirmpixel je Kartenpunkt: so groß wie möglich, sodass der ganze Entwurf ins Fenster passt.
func scale_now() -> int:
	var screen: Vector2i = get_window().size
	for s: int in SCALES:
		if NATIVE.x * s <= screen.x and NATIVE.y * s <= screen.y:
			return s
	return SCALES[-1]


## Zoom der Karte ohne Zutun: ganzzahlig, höchstens so nah wie die Bedienung.
func map_scale() -> int:
	var screen: Vector2i = get_window().size
	var seen: Vector2i = Vector2i(Art.vec(map.plan["seen"])) if map.plan.has("seen") else SEEN
	var fits: int = mini(screen.x / seen.x, screen.y / seen.y)
	var out: int = int(map.plan["zoom"][0])
	for z: float in map.plan["zoom"]:
		if int(z) <= mini(fits, scale_now()):
			out = int(z)
	return maxi(out, map.min_zoom())


## Ein Punkt in Einheiten der Bedienung.
func unit() -> float:
	return scale_now() / get_window().content_scale_factor


## Größe des Bilds in Punkten.
func room() -> Vector2:
	return (size / unit()).floor()


func _on_resized() -> void:
	map.zoom = map_scale()
	map.jump(_aim())
	touch()


func touch() -> void:
	_stale = true


# --- Ablauf -----------------------------------------------------------------------------------------

func show_view(v: Dictionary) -> void:
	_view = v
	everywhere = []
	for name: String in Places.ORDER:
		everywhere.append_array(Places.build(game, v, name))
	_here()
	if mode == "menu" and place()["options"].is_empty():
		mode = "yard"
	if mode == "pick":
		mode = "tiles"
	if mode in ["tiles", "ask", "count", "deal"]:
		_load(false)
	if mode == "deal" and deal.spec().is_empty():
		mode = "tiles"
	choice = clampi(choice, 0, maxi(0, place()["options"].size() - 1))
	touch()


## Ein Blatt geht auf oder jemand anders ist dran: Nichts gilt mehr als gedrückt.
func pause() -> void:
	info = false
	let_go()
	hands.release()
	touch()


## Neuer Mensch am Gerät: Auswahl von vorn.
func fresh() -> void:
	pause()
	_note = ["", 0]
	_answer = ""
	if not everywhere.is_empty():
		visit("yard")
	else:
		mode = "yard"
		map.jump(_aim())


func place(id: String = at) -> Dictionary:
	for p: Dictionary in places:
		if p["id"] == id:
			return p
	return {}


func option() -> Dictionary:
	var all: Array = options()
	return all[choice] if mode in ["menu", "pick"] and choice < all.size() else {}


## Die Punkte, unter denen gerade gewählt wird: am Gebäude oder an der Kachel.
func options() -> Array:
	if mode == "pick":
		return window["tiles"][tile]["act"]["pick"]
	return place()["options"] if not place().is_empty() else []


func tile_now() -> Dictionary:
	return window["tiles"][tile] if mode in ["tiles", "ask", "count", "pick", "deal"] else {}


## Die Menge, die gerade eingestellt wird.
func count_now() -> Dictionary:
	if mode == "count" and not _stage.is_empty():
		return _stage
	var c: Dictionary = tile_now()["second" if bidding else "act"]["count"]
	if released and c.has("free"):
		c = c.merged({"most": c["free"], "least": mini(maxi(1, c.get("step", 1)), c["free"])}, true)
	return c


func choose(id: String, move_view: bool = true) -> void:
	if place(id).is_empty():
		for p: Dictionary in everywhere:
			if p["id"] == id:
				visit(p["location"])
				break
		if place(id).is_empty():
			return
	at = id
	map.mark(id)
	if move_view:
		map.glide(_aim())
	touch()


func tip(r: Rect2, line: String) -> void:
	tips.append([r, line])


## Was unter diesem Punkt zu erklären ist. "" = nichts.
func tip_at(p: Vector2) -> String:
	for i: int in range(tips.size() - 1, -1, -1):
		if (tips[i][0] as Rect2).has_point(p):
			return tips[i][1]
	if mode == "yard" and not _has_point(p * unit()):
		var role: String = signed(p) if signed(p) != "" else map.role_at(p * unit())
		# Am gewählten Gebäude hängt das Schild schon, ein zweites würde es nur verdecken.
		if role != "" and role != at and not place(role).is_empty():
			return _short(place(role)["name"]) + "\n" + place(role)["line"]
	return ""


## Das Schild, das jetzt dort hängen darf. Nach einem Klick bleibt es weg, bis die Maus ein Stück weiter ist:
## Was der Klick gerade geöffnet hat, soll man lesen können.
func tip_after_click(p: Vector2) -> String:
	return "" if p.distance_to(_clicked_at) <= CLICK_QUIET else tip_at(p)


## Ein Satz vor dem Kauf, wenn danach der Zins fehlt. Gesperrt wird nichts.
func warning(cost: int) -> String:
	var rent: int = Words.rent_ahead(_view)
	var gap: int = rent - (int(_view["me"]["money"]) - cost)
	return Texts.say("UI_WARN_RENT", {"money_text": Texts.money(mini(gap, rent), "SHORT")}) if cost > 0 and rent > 0 and gap > 0 else ""


## Eine Absage: derselbe Satz, dazu der Ton dafür.
func refuse(line: String) -> void:
	Sound.menu("menue_geht_nicht")
	say(line)


func say(line: String) -> void:
	_note = [line, Time.get_ticks_msec() + NOTE_MSEC]
	touch()


func answer(line: String) -> void:
	_answer = line
	touch()


## Sprechblase über dem Kopf eines Hofs. slot: „home“ oder „farm:n“.
func chat(slot: String, line: String) -> void:
	_bubble = [slot, line, Time.get_ticks_msec() + BUBBLE_MSEC]
	touch()


func hush() -> void:
	_bubble[2] = 0
	touch()


## Plätze, an denen noch etwas zu tun ist, in der Reihenfolge der Wimpel oben. Jeder nur einmal.
func open_places() -> Array[String]:
	var out: Array[String] = []
	for kind: String in Places.PENNANTS:
		for p: Dictionary in everywhere:
			if p["pennants"].has(kind) and not out.has(p["id"]):
				out.append(p["id"])
	return out


## Welcher Platz in dieser Richtung liegt. "" = keiner.
func neighbor(from: String, way: String) -> String:
	var dir: Vector2 = WAYS[way]
	var start: Vector2 = map.place_of(from).get_center()
	var best: String = ""
	var least: float = INF
	# Erst was ungefähr geradeaus liegt, sonst alles auf dieser Seite. So kommt man überallhin.
	for slack: float in [1.2, 6.0]:
		for p: Dictionary in places:
			var by: Vector2 = map.place_of(p["id"]).get_center() - start
			var along: float = by.dot(dir)
			var across: float = absf(by.dot(dir.orthogonal()))
			if p["id"] != from and along > 4 and across <= along * slack and along + 2 * across < least:
				least = along + 2 * across
				best = p["id"]
		if best != "":
			break
	return best


# --- Befehle ----------------------------------------------------------------------------------------

func command(c: String) -> void:
	if not c.ends_with("_off"):
		_answer = ""
	hush()
	touch()
	if held_since >= 0 and c != "hold_off":
		return
	_sound_command(c)
	match c:
		"left", "right", "up", "down":
			_move(c)
		"a":
			_confirm()
		"b":
			_step_back()
		"esc":
			if mode == "yard":
				game.wants.emit("menu")
			else:
				_step_back()
		"x":
			_quick()
		"info":
			info = true
		"info_off":
			info = false
		"next", "prev":
			_jump(1 if c == "next" else -1)
		"page_next", "page_prev" when mode == "count" and count_now().has("kept"):
			released = not released
			_add(0)
		"page_next", "page_prev":
			_turn_page(1 if c == "page_next" else -1)
		"zoom":
			map.next_zoom()
			map.jump(_aim())
		"mudder_off":
			Settings.mudder = false
			Settings.write()
		"hold":
			held_since = Time.get_ticks_msec()
			_warned = false
		"hold_off":
			var short: bool = held_since >= 0 and Time.get_ticks_msec() - held_since < TAP_MSEC
			let_go()
			if short and pad:
				game.wants.emit("menu")
			elif short:
				_show_work()


## Menütöne. Was der Zug selbst hören lässt, geht vor.
func _sound_command(c: String) -> void:
	match c:
		"left", "right", "up", "down", "next", "prev", "page_next", "page_prev":
			Sound.menu("menue_waehlen")
		"a" when mode == "yard" and not place().get("options", []).is_empty():
			var voice: Array = place().get("voice", [])
			# Am Gebäude: sein Laut, sonst die Tür.
			Sound.menu(Sound.next(voice) if not voice.is_empty() else "tuer_holz")
		"a", "x":
			Sound.menu("menue_bestaetigen")
		"b", "esc" when mode != "yard":
			Sound.menu("menue_zurueck")


func let_go() -> void:
	if held_since >= 0:
		Rumble.stop()
	held_since = -1
	_mouse_hold = false
	touch()


func _move(way: String) -> void:
	match mode:
		"talents", "master":
			talents.move(way)
		"deal":
			deal.move(way)
		"feed":
			trough.move(way)
		"work":
			if way in ["up", "down"]:
				choice = posmod(choice + (1 if way == "down" else -1), list_rows().size())
		"yard":
			var next: String = neighbor(at, way)
			if next != "":
				choose(next)
		"menu", "pick":
			if way in ["up", "down"]:
				choice = posmod(choice + (1 if way == "down" else -1), options().size())
		"tiles":
			var slots: int = window.get("slots", window["tiles"].size())
			var from: int = 0 if tile < slots else slots
			var to: int = slots if tile < slots else window["tiles"].size()
			if way in ["left", "right"]:
				tile = clampi(tile + (1 if way == "right" else -1), from, to - 1)
			elif slots > 0 and slots < window["tiles"].size() and (way == "down") == (tile < slots):
				tile = slots + mini(tile, window["tiles"].size() - slots - 1) if way == "down" else mini(tile - slots, slots - 1)
		"count":
			var step: int = count_now().get("step", 0)
			if way in ["left", "right"]:
				_add((SMALL_STEP if step == 0 else step) * (1 if way == "right" else -1))


func _add(by: int) -> void:
	var c: Dictionary = count_now()
	amount = clampi(amount + by, c["least"], c["most"])


func _confirm() -> void:
	match mode:
		"talents", "master":
			talents.confirm()
		"deal":
			deal.confirm()
		"feed":
			trough.confirm()
		"work":
			_to_work(choice)
		"yard":
			if place()["options"].is_empty():
				say(place()["line"])
				return
			mode = "menu"
			choice = 0
		"menu":
			_do(option())
		"tiles":
			var t: Dictionary = tile_now()
			if t["reason"] != "":
				refuse(t["reason"])
			elif t["act"].has("pick"):
				_pick()
			elif t["act"].has("deal"):
				deal.open(t["act"]["deal"][0], t["act"]["deal"][1])
			elif t["act"].has("ask"):
				mode = "ask"
			elif t["act"].has("count"):
				_start_count(false)
			elif not t["act"].is_empty():
				_do(t["act"])
		"ask":
			mode = "tiles"
			_do(tile_now()["act"])
		"pick":
			var o: Dictionary = option()
			if o["reason"] != "":
				refuse(o["reason"])
				return
			mode = "tiles"
			_do(o)
		"count":
			var c: Dictionary = count_now()
			if amount <= 0:
				refuse(c["kept"])
				return
			if c.has("next"):
				_stage = c["next"].call(amount)
				amount = _stage["start"]
				touch()
				return
			var move: Dictionary = c["move"].call(amount)
			mode = "tiles"
			if _direct:
				_enter_yard()
			game.act(move)


func _pick() -> void:
	mode = "pick"
	var all: Array = options()
	choice = 0
	for i: int in all.size():
		if all[i]["reason"] == "":
			choice = i
			break


func _start_count(for_bid: bool) -> void:
	bidding = for_bid
	_stage = {}
	mode = "count"
	released = false
	amount = count_now()["start"]
	if _wanted > 0:
		amount = clampi(_wanted, count_now()["least"], count_now()["most"])
		_wanted = 0


func _step_back() -> void:
	match mode:
		"talents":
			mode = "menu"
			map.glide(_aim())
		"master":
			mode = "talents"
		"deal":
			mode = "tiles"
		"feed":
			if not trough.back():
				mode = "menu"
				map.glide(_aim())
		"menu", "work":
			mode = "yard"
		"tiles":
			_close_window()
		"ask", "pick":
			mode = "tiles"
		"count" when not _stage.is_empty():
			_stage = {}
			amount = count_now()["start"]
		"count":
			mode = "tiles"
			if _direct:
				_close_window()


func _enter_yard() -> void:
	mode = "yard"
	map.glide(_aim())


## Vom Fenster zurück in die Auswahl am Gebäude, dorthin, wo man hergekommen ist.
func _close_window() -> void:
	# Ging dieses Fenster aus einer Kachel auf, geht es erst dorthin zurück.
	if window.has("back"):
		list = window["back"][0]
		_open_window(window["back"][1])
		return
	mode = "menu"
	for i: int in place()["options"].size():
		if (place()["options"][i]["action"].get("list", "") == list or list in window.get("lists", [])) and place()["options"][i]["action"].get("list", "") == list and (not _direct or place()["options"][i]["action"].get("tile", "") == tile_id()):
			choice = i
	map.glide(_aim())


func tile_id() -> String:
	return window["tiles"][tile]["id"] if tile < (window.get("tiles", []) as Array).size() else ""


## X: sofort das Wichtigste.
func _quick() -> void:
	match mode:
		"deal":
			deal.quick()
		"yard":
			if int(place()["quick"]) >= 0:
				_do(place()["options"][place()["quick"]])
		"tiles":
			_do(_second())
		"count" when not count_now().has("no_most"):
			amount = count_now()["most"]


## Was X im Kachelfenster tut: etwas mit dieser Kachel oder alles auf einmal.
func _second() -> Dictionary:
	var own: Dictionary = tile_now().get("second", {})
	return own if not own.is_empty() else window["all"]


func _do(o: Dictionary) -> void:
	if o.is_empty():
		return
	if o["reason"] != "":
		refuse(o["reason"])
		return
	var action: Dictionary = o["action"]
	if action.has("moves"):
		if mode == "menu":
			mode = "yard"
		game.act_all(action["moves"])
	elif action.has("trade"):
		game.open_trade(action.get("cow", -1))
	elif action.has("bailiff"):
		mode = "yard"
		game.visit_bailiff()
	elif action.has("talents"):
		talents.open()
		map.glide(_aim())
	elif action.has("trough"):
		trough.open()
		map.glide(_aim())
	elif action.has("bid"):
		_start_count(true)
	elif action.has("list"):
		list = action["list"]
		_direct = action.get("count", false)
		_wanted = action.get("amount", 0)
		_open_window(action.get("tile", ""))


func _open_window(id: String = "") -> void:
	mode = "tiles"
	_roll = 0
	_load(true)
	for i: int in window["tiles"].size():
		if window["tiles"][i]["id"] == id:
			tile = i
	if _direct:
		_start_count(false)
	map.glide(_aim())


## Holt die Kacheln neu. Die Auswahl bleibt auf derselben Kachel, solange es sie gibt.
func _load(first: bool) -> void:
	var was: String = tile_id()
	window = place()["page"].tiles(game, _view, list)
	if window["tiles"].is_empty():
		_enter_yard()
		return
	tile = window["start"] if first else clampi(tile, 0, window["tiles"].size() - 1)
	for i: int in window["tiles"].size():
		if not first and window["tiles"][i]["id"] == was:
			tile = i
	if not first and mode in ["ask", "count", "pick"] and tile_id() != was:
		mode = "tiles"
	if mode == "count":
		_add(0)


func _jump(by: int) -> void:
	if mode == "count":
		_add(by * BIG_STEP * maxi(1, count_now().get("step", 0)))
		return
	if mode != "yard":
		return
	var open: Array[String] = open_places()
	if open.is_empty():
		say(Texts.say("UI_ALL_DONE"))
		return
	var here: int = open.find(at)
	choose(open[posmod(here + by, open.size()) if here >= 0 else 0 if by > 0 else -1])
	_flash = [place()["pennants"].keys(), Time.get_ticks_msec() + FLASH_MSEC]


## Im Fenster mit Seiten die nächste Seite, sonst zum nächsten Gebäude, das auch so ein Fenster hat. Draußen zum nächsten Ort.
func _turn_page(by: int) -> void:
	if mode == "talents":
		talents.turn(by)
		return
	if mode in ["yard", "menu"]:
		visit(Places.ORDER[posmod(Places.ORDER.find(location) + by, Places.ORDER.size())])
		return
	if mode != "tiles":
		return
	if window.has("lists"):
		list = window["lists"][posmod(int(window["page"]) + by, window["lists"].size())]
		_open_window()
		return
	var all: Array = places.filter(func(p: Dictionary) -> bool: return p["look"] != "").map(func(p: Dictionary) -> String: return p["id"])
	if all.size() < 2:
		return
	at = all[posmod(all.find(at) + by, all.size())]
	list = place()["look"]
	_direct = false
	map.mark(at)
	_open_window()


# --- Eingaben ---------------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not _listens():
		if event is InputEventJoypadMotion:
			# Mitlesen, sonst gälte ein inzwischen losgelassener Trigger noch als gedrückt.
			hands.read(event, 0)
			hands.release()
		return
	_note_device(event)
	hands.triggers_repeat = mode == "count"
	var got: Array[String] = hands.read(event, Time.get_ticks_msec())
	for c: String in got:
		command(c)
	if not got.is_empty():
		get_viewport().set_input_as_handled()


func _listens() -> bool:
	return game.awake and not game.away() and not game.locked()


func _note_device(event: InputEvent) -> void:
	var was: bool = pad
	if event is InputEventJoypadButton or event is InputEventJoypadMotion and absf(event.axis_value) > Hands.ON:
		pad = true
	elif event is InputEventKey or event is InputEventMouseButton or event is InputEventMouseMotion and event.relative.length() > 6:
		pad = false
	if was != pad:
		touch()


## Jede Fläche hat ihre eigene Kennung. „btn:b:close“ löst wie „btn:b“ den Befehl b aus.
func zone(id: String, r: Rect2) -> void:
	if zones.has(id) and zones[id] != r:
		clashes[id] = true
	zones[id] = r


func _zone(point: Vector2) -> String:
	# Was zuletzt gezeichnet wurde, liegt oben.
	var ids: Array = zones.keys()
	ids.reverse()
	for id: String in ids:
		if (zones[id] as Rect2).has_point(point):
			return id
	return ""


## Neben den Bedienteilen gehört die Maus der Karte.
func _has_point(point: Vector2) -> bool:
	var p: Vector2 = point / unit()
	return _zone(p) != "" or _solid.any(func(r: Rect2) -> bool: return r.has_point(p))


func _gui_input(event: InputEvent) -> void:
	if not _listens():
		return
	_note_device(event)
	if event is InputEventMouseMotion:
		if (event.position / unit()).distance_to(_clicked_at) > CLICK_QUIET:
			_clicked_at = Vector2.INF
		var over: String = _zone(event.position / unit())
		if over.begins_with("row:") and mode == "deal":
			deal.pick = int(over.get_slice(":", 1))
			touch()
		elif over.begins_with("row:") and mode == "feed":
			trough.pick = int(over.get_slice(":", 1))
			touch()
		elif over.begins_with("talent:") and mode == "talents":
			talents.pick = int(over.get_slice(":", 1))
			touch()
		elif over.begins_with("master:") and mode == "master":
			talents.master = int(over.get_slice(":", 1))
			touch()
		elif over.begins_with("option:") and mode in ["menu", "pick"]:
			choice = int(over.get_slice(":", 1))
			touch()
		elif over.begins_with("tile:") and mode == "tiles" and _tiles.whole(int(over.get_slice(":", 1))):
			tile = int(over.get_slice(":", 1))
			touch()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_repeat = []
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _mouse_info:
			_mouse_info = false
			command("info_off")
		elif event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _mouse_hold:
			command("hold_off")
		elif event.pressed:
			_press(event.button_index, _zone(event.position / unit()), (event.position / unit()).round())


func _press(button: int, id: String, at: Vector2) -> void:
	_answer = ""
	match button:
		MOUSE_BUTTON_RIGHT:
			command("b")
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if mode in ["talents", "master"]:
				command("page_prev" if button == MOUSE_BUTTON_WHEEL_UP else "page_next")
			if mode in ["tiles", "count", "feed"]:
				var more: bool = button == MOUSE_BUTTON_WHEEL_UP if mode != "tiles" else button == MOUSE_BUTTON_WHEEL_DOWN
				command("right" if more else "left")
		MOUSE_BUTTON_LEFT:
			_clicked_at = at
			if id == "end":
				_mouse_hold = true
				command("hold")
			elif mode == "feed" and id.begins_with("row:"):
				trough.pick = int(id.get_slice(":", 1))
				touch()
			elif id.begins_with("btn:less:") or id.begins_with("btn:more:"):
				trough.pick = int(id.get_slice(":", 2))
				command("right" if id.begins_with("btn:more:") else "left")
			elif id.begins_with("row:"):
				deal.pick = int(id.get_slice(":", 1))
				command("a")
			elif id.begins_with("talent:"):
				talents.pick = int(id.get_slice(":", 1))
				command("a")
			elif id.begins_with("master:"):
				talents.master = int(id.get_slice(":", 1))
				command("a")
			elif id.begins_with("option:"):
				choice = int(id.get_slice(":", 1))
				command("a")
			elif id.begins_with("tile:"):
				var hit: int = int(id.get_slice(":", 1))
				if mode == "count":
					_count_at(hit)
					return
				if mode == "pick":
					mode = "tiles"
				if hit == tile or _tiles.whole(hit):
					tile = hit
					# Danach kann ein anderes Fenster offen sein, mit eigener Auswahl.
					command("a")
				elif mode == "tiles":
					tile = hit
				touch()
			elif id.begins_with("edge:"):
				var next: int = _tiles.beyond(int(id.get_slice(":", 1)))
				if next >= 0 and mode == "count":
					_count_at(next)
				elif next >= 0:
					tile = next
					touch()
			elif id == "mudder":
				_go_to(_mudder.now["place"])
			elif id == "btn:news":
				game.wants.emit("news")
			elif id == "btn:talents":
				_to_talents()
			elif id.begins_with("work:"):
				_to_work(int(id.get_slice(":", 1)))
			elif id.begins_with("pennant:"):
				_to_pennant(id.get_slice(":", 1))
			elif id.begins_with("do:") or id.begins_with("btn:"):
				var c: String = id.get_slice(":", 1)
				if mode == "count" and c in ["left", "right", "prev", "next"]:
					_repeat = [c, Time.get_ticks_msec() + REPEAT_FIRST]
				_mouse_info = c == "info"
				command(c)


## Klick auf eine andere Kachel, während gezählt wird: dort weiterzählen, neue Menge, die Reserve wieder zu. Gibt es
## dort nichts zu zählen, bleibt das Fenster mit ihr gewählt stehen.
func _count_at(i: int) -> void:
	if i == tile:
		return
	hush()
	tile = i
	_direct = false
	var act: Dictionary = tile_now().get("second" if bidding else "act", {})
	if tile_now()["reason"] == "" and act.get("reason", "") == "" and act.has("count"):
		_start_count(bidding)
	else:
		mode = "tiles"
	touch()


## Kurz getippt statt gehalten: was noch offen ist, jede Zeile führt hin.
func _show_work() -> void:
	_note_season()
	if list_rows().is_empty():
		say(Texts.say("UI_ALL_DONE"))
		return
	mode = "work"
	choice = 0
	opened_itself = false


## „Das steht an“ geht zu Beginn jeder Jahreszeit einmal von selbst auf.
func offer_list() -> void:
	if mode != "yard" or listed == game.round_now():
		return
	_note_season()
	if _season.is_empty():
		return
	mode = "work"
	choice = 0
	opened_itself = true
	touch()


func _note_season() -> void:
	if listed != game.round_now():
		listed = game.round_now()
		_season = game.open_work().slice(0, LIST_MOST)


## Höchstens fünf Punkte: was zu Beginn anstand, erledigt ist abgehakt, Neues rückt nach. Offenes geht vor, Erledigtes füllt nur freie Zeilen.
func list_rows() -> Array:
	var now: Array = game.open_work()
	var ids: Array = now.map(func(w: Dictionary) -> String: return w["id"])
	var open: Array = []
	var done: Array = []
	var sow: Dictionary = Words.sowing(game.data, game.view_now())
	var unsown: bool = not sow.is_empty() and int(sow["empty"]) > 0
	for w: Dictionary in _season:
		# Ohne Saatkorn fällt das Säen aus der Liste, gesät ist damit nichts.
		if w["id"] == "sow" and unsown:
			continue
		# Essen kann aus der Liste verschwinden, ohne dass es reicht: Das Winterfutter nennt das Korn mit, oder ein
		# Saatrest deckt es nur, solange das Feld leer bleibt.
		if not ids.has(w["id"]) and (w["id"] != "food" or Words.meal(game.data, game.view_now(), true, true).is_empty()):
			done.append(w.merged({"done": true}, true))
	for w: Dictionary in now:
		open.append(w)
	return (open + done).slice(0, LIST_MOST)


## So viele offene Punkte passen nicht mehr auf das Blatt.
func list_more() -> int:
	return maxi(0, game.open_work().size() - LIST_MOST)


func _to_work(i: int) -> void:
	var work: Array = list_rows()
	if i >= work.size():
		return
	to_work(work[i])


## Hin zu diesem Punkt aus game.open_work().
func to_work(w: Dictionary) -> void:
	# Fehlendes Korn führt gleich in den Kauf, nicht erst an den Acker oder zum Heuschober.
	if w["id"] == "seed" and game.can_buy_seed():
		game.buy_seed()
		return
	var way: Dictionary = game.grain_way(w) if not w.get("done", false) else {}
	if way.is_empty():
		_go_to(w["place"])
		return
	_go_to("cows" if way["action"]["list"] == "sell" else "goods")
	_do(way)


## Hin, auch auf eine andere Karte, und die Auswahl öffnen.
func _go_to(id: String) -> void:
	mode = "yard"
	choose(id)
	command("a")


## Hin und dort gleich diesen Punkt der Auswahl nehmen.
func use(id: String, option_id: String) -> void:
	_go_to(id)
	for i: int in options().size():
		if options()[i]["id"] == option_id:
			choice = i
			command("a")
			return


## Klick auf einen Wimpel: hin und die Auswahl öffnen. Bei mehreren Zielen das nächste.
func _to_pennant(kind: String) -> void:
	var all: Array = []
	for p: Dictionary in everywhere:
		if p["pennants"].has(kind):
			all.append(p["id"])
	if all.is_empty():
		return
	var here: int = all.find(at) if mode != "yard" else -1
	mode = "yard"
	choose(all[(here + 1) % all.size()])
	command("a")


## Klick aufs Porträt: die Talente.
func _to_talents() -> void:
	for p: Dictionary in everywhere:
		for i: int in (p["options"] as Array).size():
			if p["options"][i]["action"].has("talents"):
				mode = "yard"
				choose(p["id"])
				command("a")
				choice = i
				command("a")
				return


func _on_picked(role: String) -> void:
	if not _listens():
		return
	pad = false
	if mode in ["ask", "count", "pick"] or mode == "feed" and trough.asking:
		return
	if mode in ["talents", "master", "deal"]:
		return
	if mode == "work":
		mode = "yard"
	if signed(_mouse_point()) != "":
		role = signed(_mouse_point())
	if role == "" or role == at and mode != "yard":
		command("b")
		return
	mode = "yard"
	choose(role, false)
	command("a")


func _on_pointed(role: String) -> void:
	if _listens() and mode == "yard" and held_since < 0 and signed(_mouse_point()) == "":
		pad = false
		choose(role, false)


## Wessen Schild liegt an diesem Punkt? "" = keines. Die Schilder sind keine Bedienteile: Maus und Ziehen gehen
## an die Karte darunter, hier wird nur gesagt, wem ein Klick dort gilt. Das große zählt nur, solange es an seinem
## Gebäude hängt: Ist das aus dem Bild, klebt es am Rand und darf dort nichts verstellen.
func signed(point: Vector2) -> String:
	if _has_point(point * unit()):
		return ""
	for id: String in tags.at:
		if (tags.at[id] as Rect2).has_point(point):
			return id
	return at if mode == "yard" and sign_at.has_point(point) else ""


## Liegt unter dem Mauszeiger ein Namensschild?
func on_sign() -> bool:
	return signed(_mouse_point()) != ""


func _mouse_point() -> Vector2:
	return get_local_mouse_position() / unit()


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if Rumble.device != _last_device:
		_last_device = Rumble.device
		pad = _last_device >= 0
		touch()
	if _listens():
		for c: String in hands.tick(now):
			command(c)
	if not _repeat.is_empty():
		if mode != "count" or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			_repeat = []
		elif now >= int(_repeat[1]):
			_repeat[1] = now + REPEAT_EVERY
			command(_repeat[0])
	if held_since >= 0:
		touch()
		var part: float = float(now - held_since) / HOLD_MSEC
		if part >= 1:
			let_go()
			Rumble.play("done")
			_enter_yard()
			game.end_day()
		elif now - held_since >= TAP_MSEC:
			Rumble.hold(part)
			# Erst jetzt ist es kein kurzer Druck fürs Menü mehr.
			if not _warned:
				_warned = true
				var work: Array = game.open_work()
				if not work.is_empty():
					say(Texts.say("UI_END_OPEN", {"list": ", ".join(work.map(func(w: Dictionary) -> String: return w["text"]))}))
	for until: int in [_note[1], _flash[1], _bubble[2]]:
		if until > 0 and now - until in range(0, 100):
			touch()
	_watch_mouse(now)
	if _listens() and mode in ["yard", "menu", "tiles"]:
		tags.hint(now)
	if _listens() and _mudder.look():
		touch()
	var look: Array = [map._world.position, map._world.scale, size]
	if _stale or look != _last_look:
		_last_look = look
		_stale = false
		_tiles.arrange()
		for c: CanvasItem in [self, _strip, _over]:
			c.queue_redraw()


## Schild am Zeiger nach kurzem Verweilen. Nur solange die Maus das zuletzt benutzte Gerät ist.
func _watch_mouse(now: int) -> void:
	var p: Vector2 = (get_local_mouse_position() / unit()).round()
	if p != _hover_at:
		_hover_at = p
		_hover_since = now
	var line: String = ""
	if not pad and _listens() and now - _hover_since >= TIP_MSEC and Rect2(Vector2.ZERO, room()).has_point(p):
		line = tip_after_click(p)
	if line != _tip_shown:
		_tip_shown = line
		touch()
	# Der Umriss folgt dem Zeiger sofort, auch wenn schon eine Auswahl offen ist.
	var over: String = ""
	if not pad and _listens() and mode in ["yard", "menu"]:
		over = signed(p)
		if over == "" and not _has_point(p * unit()):
			over = map.role_at(p * unit())
	map.hover(over if not place(over).is_empty() else "")
	var id: String = _zone(p) if _listens() else ""
	var hand: CursorShape = Control.CURSOR_POINTING_HAND if id != "" and not off_zones.has(id) or over != "" else Control.CURSOR_ARROW
	# Über Häusern und Schildern liegt die Maus auf der Karte, nicht auf der Bedienung.
	for c: Control in [self, map]:
		c.mouse_default_cursor_shape = hand


# --- Blick ------------------------------------------------------------------------------------------

## Lage eines Platzes im Bild, in Punkten.
func _on_screen(r: Rect2) -> Rect2:
	var u: float = unit()
	var from: Vector2 = map.to_screen(r.position) / u
	return Rect2(from.round(), (r.size * map.zoom / scale_now()).round())


## Kartenpunkte je Punkt der Bedienung. 1, solange niemand den Zoom ändert.
func _per_point() -> float:
	return float(scale_now()) / map.zoom


## Bildmitte auf der Karte: im eigenen Hof immer dieselbe, sonst beim Gebäude. Neben einem offenen Fenster bleibt es zu sehen.
func _aim() -> Vector2:
	var q: float = _per_point()
	var seen: Vector2 = room() * q
	var r: Rect2 = map.place_of(at)
	var from: Vector2 = Art.vec(map.plan["home"]) - seen / 2
	if not Rect2(from + Vector2(0, TOP * q), seen - Vector2(0, (TOP + Rim.FOOT) * q)).encloses(r):
		from = r.get_center() - seen / 2
	from = from.clamp(Vector2.ZERO, (Art.vec(map.plan["size"]) - seen).max(Vector2.ZERO))
	if mode in ["talents", "master"]:
		# Neben Fenster und Schild bleibt das Haupthaus zu sehen.
		var taken: float = 300 * q
		from.x = minf(from.x, r.position.x - taken)
	elif mode in ["tiles", "ask", "count", "pick", "deal", "feed"]:
		var wide: float = (_tiles.width() + 2) * q
		var free: float = seen.x - wide
		if r.size.x > free:
			from.x = r.get_center().x - free / 2 - (0.0 if _tiles.right_side() else wide)
		elif _tiles.right_side():
			from.x = maxf(from.x, r.end.x - free)
		else:
			from.x = minf(from.x, r.position.x - wide + 2)
	return from + seen / 2


# --- Zeichnen ---------------------------------------------------------------------------------------

func _name(line: String) -> String:
	return Privacy.clean(line) if plain else line


func _short(name: String) -> String:
	return name.substr(4) if name.begins_with("Hof ") and name.length() > 4 else name


func _brush(on: CanvasItem) -> Pen:
	on.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * unit())
	return Pen.new(on)


func _draw() -> void:
	zones.clear()
	off_zones.clear()
	tips.clear()
	_solid.clear()
	drawn.clear()
	tags.at.clear()
	_house.wares.clear()
	sign_at = Rect2()
	if _view.is_empty():
		return
	_pen = _brush(self)
	var lower: int = Rim.MORE if info else 0
	if not game.awake or game.away():
		_rim.draw_bar(false)
		if not game.away():
			_rim.draw_head(0)
			_rim.draw_note(room().x)
		return
	if info and mode in ["yard", "menu"]:
		_house.draw_wares()
	# Bei offenem Fenster reicht der Umriss, das Schild läge nur im Weg.
	if mode == "yard" and not _mudder.now.is_empty():
		_mudder.mark(_pen, true)
	if mode in ["yard", "menu"]:
		_house.draw_sign()
	_rim.draw_bar(info)
	_rim.draw_head(lower)
	_rim.draw_pennants(lower)
	_rim.draw_end(lower)
	if mode == "yard" and not _mudder.now.is_empty():
		_mudder.draw(_pen)
	if mode == "work":
		_rim.draw_work()
	elif mode == "menu":
		_house.draw_menu()
	elif mode in ["tiles", "ask", "count", "pick"]:
		_tiles.draw_window()
	elif mode in ["talents", "master"]:
		talents.draw()
	elif mode == "deal":
		deal.draw()
	elif mode == "feed":
		trough.draw()
	_rim.draw_note(_rim.draw_hints())
	drawn.append("bars")
	if mode == "yard" and not _mudder.now.is_empty():
		_mudder.mark(_pen, false)
	# Zuletzt: Die Schilder weichen allem aus, was schon liegt.
	if mode in ["yard", "menu", "work"]:
		tags.draw()


## Höchstens vier Tasten, und nur solche, die gerade etwas tun: [[Tasten], Wort, Tage]
func hints() -> Array:
	if info:
		return [[["info"], Texts.say("UI_DO_RELEASE"), 0]]
	var out: Array = []
	match mode:
		"talents", "master":
			out = talents.hints()
		"deal":
			out = deal.hints()
		"feed":
			out = trough.hints()
		"yard":
			if not place()["options"].is_empty():
				out.append([["a"], Texts.say("UI_DO_OPEN"), 0])
				if int(place()["quick"]) >= 0:
					var o: Dictionary = place()["options"][place()["quick"]]
					if o["reason"] == "":
						out.append([["x"], o["label"], o["days"]])
			out.append([["info"], Texts.say("UI_DO_INFO"), 0])
			if not pad:
				out.append([["esc"], Texts.say("UI_MENU"), 0])
			elif not open_places().is_empty():
				out.append([["prev", "next"], Texts.say("UI_DO_OPEN_WORK"), 0])
		"menu":
			if place()["options"].size() > 1:
				out.append([["ways"], Texts.say("UI_DO_CHOOSE"), 0])
			if option()["reason"] == "":
				out.append([["a"], Texts.say("UI_DO_IT"), 0])
			out.append([["b"], Texts.say("UI_BACK"), 0])
			out.append([["info"], Texts.say("UI_DO_INFO"), 0])
		"tiles":
			var t: Dictionary = tile_now()
			if window["tiles"].size() > 1:
				out.append([["ways"], window["noun"], 0])
			if t["reason"] == "" and not t["act"].is_empty():
				out.append([["a"], t["act"]["label"], t["act"]["days"]])
			var more: Dictionary = _second()
			if not more.is_empty() and more["reason"] == "":
				out.append([["x"], more["label"], more["days"]])
			out.append([["b"], Texts.say("UI_BACK"), 0])
			if out.size() < 4:
				out.append([["info"], Texts.say("UI_DO_INFO"), 0])
		"ask":
			out = [[["a"], Texts.say("UI_YES"), 0], [["b"], Texts.say("UI_NO"), 0]]
		"work":
			out = [[["ways"], Texts.say("UI_DO_CHOOSE"), 0], [["a"], Texts.say("UI_DO_GO"), 0], [["b"], Texts.say("UI_BACK"), 0]]
		"pick":
			out = [[["ways"], Texts.say("UI_DO_CHOOSE"), 0]]
			if option()["reason"] == "":
				out.append([["a"], Texts.say("UI_DO_IT"), option()["days"]])
			out.append([["b"], Texts.say("UI_BACK"), 0])
			out.append([["info"], Texts.say("UI_DO_INFO"), 0])
		"count" when count_now().get("in_tile", false):
			out = [[["ways"], Texts.say("UI_AMOUNT"), 0], [["prev", "next"], Texts.say("UI_TEN_GR"), 0], [["a"], Texts.say("UI_BID"), 0], [["b"], Texts.say("UI_CANCEL"), 0]]
		"count":
			out = [[["prev", "next"], Texts.say("UI_DO_TEN", {"n": BIG_STEP * _tiles.unit_step()}), 0], [["x"], Texts.say("UI_DO_MOST"), 0], [["a"], count_now().get("label", tile_now()["act"]["label"]), 0], [["b"], Texts.say("UI_BACK"), 0]]
			if count_now().has("no_most"):
				out.remove_at(1)
			if count_now().has("kept"):
				out.insert(2, [["page_next"], Texts.say("UI_KEEP_AGAIN" if released else "UI_KEEP_RELEASE"), 0])
	return out


# --- Was über allem liegt ---------------------------------------------------------------------------

func _draw_over() -> void:
	if _view.is_empty() or not game.awake or game.away():
		return
	var pen: Pen = _brush(_over)
	if mode in ["tiles", "ask", "count", "pick"]:
		_tiles.draw_edges(pen)
	if mode == "ask":
		_tiles.draw_ask(pen)
	elif mode == "pick":
		_house.draw_pick(pen)
	elif mode == "feed":
		trough.draw_ask(pen)
	# Talente und „Das steht an“ haben keine Kachel, zu der es etwas zu sagen gäbe.
	if info and (mode == "menu" or not tile_now().is_empty()):
		_tiles.draw_details(pen)
	if Time.get_ticks_msec() < int(_bubble[2]):
		_house.draw_bubble(pen)
	if _tip_shown != "":
		_rim.draw_tip(pen, _hover_at, _name(_tip_shown))


