extends Control
## Bedienung eines Orts: Leiste, Wimpel, Schild am gewählten Gebäude, Auswahl, Kachelfenster, Rückfrage und Menge.
## Am Rand steht nur Anzeige, bedient wird nur der Ort selbst. Was es wo gibt, sagt places.gd; hier wird gewählt und gezeichnet.
## Alles in Kartenpunkten: Ein Punkt misst scale_now() Bildschirmpixel (2, 4 oder 8), die kleine Schrift halb so viel.

const Pen := preload("res://ui/pen.gd")
const Art := preload("res://ui/art.gd")
const Map := preload("res://ui/map.gd")
const Tiles := preload("res://ui/tiles.gd")
const Hands := preload("res://ui/hands.gd")
const Places := preload("res://ui/places.gd")
const Rumble := preload("res://ui/rumble.gd")
const Texts := preload("res://io/texts.gd")
const Privacy := preload("res://io/privacy.gd")

const NATIVE := Vector2(480, 270)
const SCALES: Array[int] = [8, 4, 2]
## Kartenpunkte, die ohne Zutun mindestens zu sehen sind. Weiter weg als die Bedienung, damit mehr vom Hof aufs Bild passt.
const SEEN := Vector2i(640, 360)
## So lange muss Feierabend gehalten werden. Wer kürzer als TAP_MSEC drückt, will ins Menü.
const HOLD_MSEC: int = 1000
const TAP_MSEC: int = 300
const NOTE_MSEC: int = 5000
const FLASH_MSEC: int = 900
const BUBBLE_MSEC: int = 8000
## Höhe des Bereichs, den Leiste und Hinweiszeile verdecken.
const TOP: int = 19
const FOOT: int = 16
const TILE := Tiles.SIZE
const STEP: int = 64
const SMALL_STEP: int = 1
const BIG_STEP: int = 10
const WAYS: Dictionary = {"left": Vector2.LEFT, "right": Vector2.RIGHT, "up": Vector2.UP, "down": Vector2.DOWN}
## Wo die Vorräte bei gehaltenem Info stehen, gemessen vom Bildrand des Gebäudes.
const WARES_AT: Dictionary = {"cows": Vector2(62, 62), "hay": Vector2(44, 80), "goods": Vector2(46, 90), "manure": Vector2(50, 10)}
## Tasten je Befehl: [Bild am Controller, Aufschrift auf der Tastatur]
const CAPS: Dictionary = {"a": ["ui_taste_a", "UI_KEY_ENTER"], "b": ["ui_taste_b", "UI_KEY_ESCAPE"], "x": ["ui_taste_x", "X"], "info": ["ui_taste_y", "I"], "ways": ["ui_taste_kreuz", "UI_KEY_ARROWS"],
	"prev": ["ui_taste_lt", "UI_KEY_TAB_BACK"], "next": ["ui_taste_rt", "UI_KEY_TAB"], "esc": ["ui_taste_menue", "UI_KEY_ESCAPE"], "hold": ["ui_taste_menue", "F"]}

var game: Control
var map: Map
var hands := Hands.new()
var location: String = "yard"
var places: Array[Dictionary] = []
## Gewählter Platz und worin man gerade steckt: „yard“, „menu“, „tiles“, „ask“, „count“.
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
## Beginn des Haltens, -1 = nicht gehalten.
var held_since: int = -1
var _solid: Array[Rect2] = []
var _view: Dictionary = {}
var _direct: bool = false
var _roll: int = 0
var _note: Array = ["", 0]
var _flash: Array = [[], 0]
var _bubble: Array = ["", "", 0]
var _mouse_hold: bool = false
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
	map.zoom = map_scale()
	map.picked.connect(_on_picked)
	map.pointed.connect(_on_pointed)
	_strip = _layer(true)
	_strip.draw.connect(_draw_strip)
	_over = _layer(false)
	_over.draw.connect(_draw_over)
	resized.connect(_on_resized)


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
	var fits: int = mini(screen.x / SEEN.x, screen.y / SEEN.y)
	var out: int = int(map.plan["zoom"][0])
	for z: float in map.plan["zoom"]:
		if int(z) <= mini(fits, scale_now()):
			out = int(z)
	return out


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
	places = Places.build(game, v, location)
	map.roles = places.map(func(p: Dictionary) -> String: return p["id"])
	map.show_view(v)
	if place().is_empty():
		at = places[0]["id"]
		mode = "yard"
	if mode == "menu" and place()["options"].is_empty():
		mode = "yard"
	if mode in ["tiles", "ask", "count"]:
		_load(false)
	map.mark(at)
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
	mode = "yard"
	at = Places.LOCATIONS[location]["start"]
	_note = ["", 0]
	map.jump(_aim())


func place(id: String = at) -> Dictionary:
	for p: Dictionary in places:
		if p["id"] == id:
			return p
	return {}


func option() -> Dictionary:
	var all: Array = place()["options"] if not place().is_empty() else []
	return all[choice] if mode == "menu" and choice < all.size() else {}


func tile_now() -> Dictionary:
	return window["tiles"][tile] if mode in ["tiles", "ask", "count"] else {}


func choose(id: String, move_view: bool = true) -> void:
	if place(id).is_empty():
		return
	at = id
	map.mark(id)
	if move_view:
		map.glide(_aim())
	touch()


func say(line: String) -> void:
	_note = [line, Time.get_ticks_msec() + NOTE_MSEC]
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
		for p: Dictionary in places:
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
	hush()
	touch()
	if held_since >= 0 and c != "hold_off":
		return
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
		"page_next", "page_prev":
			_turn_page(1 if c == "page_next" else -1)
		"zoom":
			map.next_zoom()
			map.jump(_aim())
		"hold":
			held_since = Time.get_ticks_msec()
			_warned = false
		"hold_off":
			var short: bool = held_since >= 0 and Time.get_ticks_msec() - held_since < TAP_MSEC
			let_go()
			if short and pad:
				game.wants.emit("menu")


func let_go() -> void:
	if held_since >= 0:
		Rumble.stop()
	held_since = -1
	_mouse_hold = false
	touch()


func _move(way: String) -> void:
	match mode:
		"yard":
			var next: String = neighbor(at, way)
			if next != "":
				choose(next)
		"menu":
			if way in ["up", "down"]:
				choice = posmod(choice + (1 if way == "down" else -1), place()["options"].size())
		"tiles":
			if way in ["left", "right"]:
				tile = clampi(tile + (1 if way == "right" else -1), 0, window["tiles"].size() - 1)
		"count":
			if way in ["left", "right"]:
				_add(SMALL_STEP if way == "right" else -SMALL_STEP)


func _add(by: int) -> void:
	var c: Dictionary = tile_now()["act"]["count"]
	amount = clampi(amount + by, c["least"], c["most"])


func _confirm() -> void:
	match mode:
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
				say(t["reason"])
			elif t["act"].has("ask"):
				mode = "ask"
			elif t["act"].has("count"):
				mode = "count"
				amount = t["act"]["count"]["start"]
			elif not t["act"].is_empty():
				_do(t["act"])
		"ask":
			mode = "tiles"
			_do(tile_now()["act"])
		"count":
			var c: Dictionary = tile_now()["act"]["count"]
			var move: Dictionary = c["move"].call(amount)
			mode = "tiles"
			if _direct:
				_enter_yard()
			game.act(move)


func _step_back() -> void:
	match mode:
		"menu":
			mode = "yard"
		"tiles":
			_close_window()
		"ask":
			mode = "tiles"
		"count":
			mode = "tiles"
			if _direct:
				_close_window()


func _enter_yard() -> void:
	mode = "yard"
	map.glide(_aim())


## Vom Fenster zurück in die Auswahl am Gebäude, dorthin, wo man hergekommen ist.
func _close_window() -> void:
	mode = "menu"
	for i: int in place()["options"].size():
		if place()["options"][i]["action"].get("list", "") == list and (not _direct or place()["options"][i]["action"].get("tile", "") == tile_id()):
			choice = i
	map.glide(_aim())


func tile_id() -> String:
	return window["tiles"][tile]["id"] if tile < (window.get("tiles", []) as Array).size() else ""


## X: sofort das Wichtigste.
func _quick() -> void:
	match mode:
		"yard":
			if int(place()["quick"]) >= 0:
				_do(place()["options"][place()["quick"]])
		"tiles":
			_do(_second())
		"count":
			amount = tile_now()["act"]["count"]["most"]


## Was X im Kachelfenster tut: etwas mit dieser Kachel oder alles auf einmal.
func _second() -> Dictionary:
	var own: Dictionary = tile_now().get("second", {})
	return own if not own.is_empty() else window["all"]


func _do(o: Dictionary) -> void:
	if o.is_empty():
		return
	if o["reason"] != "":
		say(o["reason"])
		return
	var action: Dictionary = o["action"]
	if action.has("moves"):
		if mode == "menu":
			mode = "yard"
		game.act_all(action["moves"])
	elif action.has("trade"):
		game.open_trade(action["trade"], action.get("cow", -1))
	elif action.has("bailiff"):
		mode = "yard"
		game.visit_bailiff()
	elif action.has("list"):
		list = action["list"]
		_direct = action.get("count", false)
		_open_window(action.get("tile", ""))


func _open_window(id: String = "") -> void:
	mode = "tiles"
	_roll = 0
	_load(true)
	for i: int in window["tiles"].size():
		if window["tiles"][i]["id"] == id:
			tile = i
	if _direct:
		mode = "count"
		amount = tile_now()["act"]["count"]["start"]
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
	if not first and mode in ["ask", "count"] and tile_id() != was:
		mode = "tiles"
	if mode == "count":
		_add(0)


func _jump(by: int) -> void:
	if mode == "count":
		_add(by * BIG_STEP)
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


## Zum nächsten Gebäude, das auch so ein Fenster hat, ohne es zu schließen.
func _turn_page(by: int) -> void:
	if mode != "tiles":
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
		var over: String = _zone(event.position / unit())
		if over.begins_with("option:") and mode == "menu":
			choice = int(over.get_slice(":", 1))
			touch()
		elif over.begins_with("tile:") and mode == "tiles" and _whole(int(over.get_slice(":", 1))):
			tile = int(over.get_slice(":", 1))
			touch()
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and not event.pressed and _mouse_hold:
			command("hold_off")
		elif event.pressed:
			_press(event.button_index, _zone(event.position / unit()))


func _press(button: int, id: String) -> void:
	match button:
		MOUSE_BUTTON_RIGHT:
			command("b")
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			if mode in ["tiles", "count"]:
				var more: bool = button == MOUSE_BUTTON_WHEEL_UP if mode == "count" else button == MOUSE_BUTTON_WHEEL_DOWN
				command("right" if more else "left")
		MOUSE_BUTTON_LEFT:
			if id == "end":
				_mouse_hold = true
				command("hold")
			elif id.begins_with("option:"):
				choice = int(id.get_slice(":", 1))
				command("a")
			elif id.begins_with("tile:"):
				var hit: int = int(id.get_slice(":", 1))
				if hit == tile or _whole(hit):
					tile = hit
					command("a")
				tile = hit if mode == "tiles" else tile
				touch()
			elif id.begins_with("do:"):
				command(id.trim_prefix("do:"))


func _on_picked(role: String) -> void:
	if not _listens():
		return
	pad = false
	if mode in ["ask", "count"]:
		return
	if role == "" or role == at and mode != "yard":
		command("b")
		return
	mode = "yard"
	choose(role, false)
	command("a")


func _on_pointed(role: String) -> void:
	if _listens() and mode == "yard" and held_since < 0:
		pad = false
		choose(role, false)


func _process(_delta: float) -> void:
	var now: int = Time.get_ticks_msec()
	if Rumble.device != _last_device:
		_last_device = Rumble.device
		pad = _last_device >= 0
		touch()
	if _listens():
		for c: String in hands.tick(now):
			command(c)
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
					say(Texts.say("UI_END_OPEN", {"list": ", ".join(work)}))
	for until: int in [_note[1], _flash[1], _bubble[2]]:
		if until > 0 and now - until in range(0, 100):
			touch()
	var look: Array = [map._world.position, map._world.scale, size]
	if _stale or look != _last_look:
		_last_look = look
		_stale = false
		_arrange()
		for c: CanvasItem in [self, _strip, _over]:
			c.queue_redraw()


# --- Blick ------------------------------------------------------------------------------------------

## Lage eines Platzes im Bild, in Punkten.
func _on_screen(r: Rect2) -> Rect2:
	var u: float = unit()
	var from: Vector2 = map.to_screen(r.position) / u
	return Rect2(from.round(), (r.size * map.zoom / scale_now()).round())


func _window_wide() -> int:
	return 200 if window["tiles"].size() <= 3 else 216


## Steht das Fenster rechts? Nur wenn das Gebäude so nah am linken Kartenrand liegt, dass es sonst dahinter verschwände.
func _window_right() -> bool:
	var r: Rect2 = map.place_of(at)
	return r.get_center().x - (2 + _window_wide()) * _per_point() - minf(r.size.x / 2, 50) < 0


## Kartenpunkte je Punkt der Bedienung. 1, solange niemand den Zoom ändert.
func _per_point() -> float:
	return float(scale_now()) / map.zoom


## Bildmitte auf der Karte: im eigenen Hof immer dieselbe, sonst beim Gebäude. Neben einem offenen Fenster bleibt es zu sehen.
func _aim() -> Vector2:
	var q: float = _per_point()
	var seen: Vector2 = room() * q
	var r: Rect2 = map.place_of(at)
	var from: Vector2 = Art.vec(map.plan["home"]) - seen / 2
	if not Rect2(from + Vector2(0, TOP * q), seen - Vector2(0, (TOP + FOOT) * q)).encloses(r):
		from = r.get_center() - seen / 2
	from = from.clamp(Vector2.ZERO, (Art.vec(map.plan["size"]) - seen).max(Vector2.ZERO))
	if mode in ["tiles", "ask", "count"]:
		var wide: float = (_window_wide() + 2) * q
		var free: float = seen.x - wide
		if r.size.x > free:
			from.x = r.get_center().x - free / 2 - (0.0 if _window_right() else wide)
		elif _window_right():
			from.x = maxf(from.x, r.end.x - free)
		else:
			from.x = minf(from.x, r.position.x - wide + 2)
	return from + seen / 2


# --- Zeichnen ---------------------------------------------------------------------------------------

func _name(line: String) -> String:
	return Privacy.clean(line) if plain else line


func _short(name: String) -> String:
	return name.substr(4) if name.begins_with("Hof ") and name.length() > 4 else name


func _window_box() -> Rect2:
	var wide: int = _window_wide()
	var shed: bool = not (window["shed"] as Array).is_empty()
	return Rect2(room().x - 2 - wide if _window_right() else 2.0, 66, wide, 122 if shed else 94)


func _tiles_box() -> Rect2:
	var box: Rect2 = _window_box()
	return Rect2(box.position.x + 6, box.end.y - 6 - TILE.y, box.size.x - 12, TILE.y)


## Legt den Streifen mit den Kacheln dorthin, wo das Fenster ist. Er schneidet ab, was darüber hinausrollt.
func _arrange() -> void:
	_strip.visible = not game.away() and mode in ["tiles", "ask", "count"]
	if not _strip.visible:
		return
	var box: Rect2 = _tiles_box()
	var most: int = window["tiles"].size() * STEP - 4 - int(box.size.x)
	if most <= 0:
		# Weniger Kacheln als Platz: in die Mitte.
		_roll = most / 2
	else:
		_roll = clampi(clampi(_roll, (tile + 1) * STEP + 20 - int(box.size.x), tile * STEP - 20), 0, most)
	var left: int = 0 if _roll > 0 else 3
	var right: int = 0 if _roll < most else 3
	_strip.position = (box.position - Vector2(left, 3)) * unit()
	_strip.size = (box.size + Vector2(left + right, 6)) * unit()
	_strip.set_meta("from", box.position - Vector2(_roll, 0) - (box.position - Vector2(left, 3)))


func _whole(i: int) -> bool:
	return i * STEP >= _roll and i * STEP + TILE.x <= _roll + _tiles_box().size.x


func _brush(on: CanvasItem) -> Pen:
	on.draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * unit())
	return Pen.new(on)


func _draw() -> void:
	zones.clear()
	_solid.clear()
	if _view.is_empty():
		return
	_pen = _brush(self)
	var lower: int = 9 if info else 0
	if not game.awake or game.away():
		_draw_bar(false)
		if not game.away():
			_draw_head(0)
			_draw_note(room().x)
		return
	if info and mode in ["yard", "menu"]:
		_draw_wares()
	# Bei offenem Fenster reicht der Umriss, das Schild läge nur im Weg.
	if mode in ["yard", "menu"]:
		_draw_sign()
	_draw_bar(info)
	_draw_head(lower)
	_draw_pennants(lower)
	_draw_end(lower)
	if mode == "menu":
		_draw_menu()
	elif mode in ["tiles", "ask", "count"]:
		_draw_window()
	_draw_note(_draw_hints())


func _draw_bar(more: bool) -> void:
	var w: float = room().x
	var h: int = 28 if more else TOP
	_pen.patch("ui_brett", -1, -1, w + 2, h + 1)
	_pen.fill(0, h - 2, w, 1, Pen.DARK)
	_pen.fill(0, h - 1, w, 1, Pen.INK)
	_solid.append(Rect2(0, 0, w, h))
	var me: Dictionary = _view["me"]
	var changed: Dictionary = game.changes()
	_pen.art("muenze", 40, 3)
	_number(54, Texts.money(me["money"], "SHORT"), 47, Pen.WHITE)
	if more and int(changed.get("money", 0)) != 0:
		_pen.text(54, 18.5, ("+" if changed["money"] > 0 else "") + Texts.money(changed["money"], "SHORT"), Pen.GOOD if changed["money"] > 0 else Pen.WARN, -1, Pen.INK)
	var x: int = 106
	var stock: Dictionary = me["stock"]
	for f: Array in [["tage", me["days"], "days"], ["roggen", stock["rye"], "rye"], ["hafer", stock["oats"], "oats"], ["heu", stock["hay"], "hay"], ["milch", stock["milk"], "milk"], ["mist", me["manure"], "manure"],
			["ansehen", me["reputation"], "reputation"], ["gunst", me["favor"], "favor"]]:
		_pen.centered("ui_" + f[0], x + 8, 9)
		_number(x + 18, str(f[1]), 19, Pen.WARN if int(f[1]) == 0 else Pen.WHITE)
		var by: int = changed.get(f[2], 0)
		if more and by != 0:
			_pen.text(x + 18, 18.5, "%+d" % by, Pen.GOOD if by > 0 else Pen.WARN, -1, Pen.INK)
		x += 38
	_pen.art("ui_jahresrad", w - 68, 1)
	var dot: Array = [[3, 3], [11, 3], [11, 11], [3, 11]][_view["season"]]
	_pen.fill(w - 69 + dot[0], dot[1], 3, 3, Pen.INK)
	_pen.fill(w - 68 + dot[0], 1 + dot[1], 1, 1, Pen.WHITE)
	_pen.text(w - 49, 6.5, Texts.say("UI_YEAR", {"n": int(_view["year"]) + 1}), Pen.LINEN, -1, Pen.INK)
	if more:
		_pen.text(w - 49, 18.5, Texts.say("UI_ROUND", {"n": int(_view["round"]) + 1, "all": _view["rounds"]}), Pen.SAND, -1, Pen.INK)


## Große Ziffern, solange der Platz reicht, sonst die kleine Schrift.
func _number(x: float, line: String, wide: float, color: Color) -> void:
	if Pen.title_width(line) <= wide:
		_pen.title(x, 5, line, color, -1, Pen.INK)
	else:
		_pen.text(x, 7, line, color, -1, Pen.INK)


func _draw_head(lower: int) -> void:
	var own: Dictionary = _view["farms"][_view["farm"]]
	var y: int = 18 + lower
	_pen.patch("ui_brett", 33, y, 108, 15)
	_pen.cloth(38, y + 3, 8, own["shirt"], own["shirt_check"])
	var name: String = _short(_name(_view["me"]["name"]))
	if Pen.title_width(name) <= 86:
		_pen.title(50, y + 4, name, Pen.LINEN, -1, Pen.INK)
	else:
		_pen.text(50, y + 5.5, Pen.fit(name, 86), Pen.LINEN, -1, Pen.INK)
	_pen.art("ui_portraet_rahmen", 1, 0)
	_pen.fill(4, 3, 28, 31, Pen.INK)
	_pen.art("ui_portraet_%d" % posmod(own["shirt"], 8), 5, 4)
	_solid.append(Rect2(0, 0, 36, 38))
	_solid.append(Rect2(33, y, 108, 15))


func _draw_pennants(lower: int) -> void:
	var x: int = 150
	var lit: Array = _flash[0] if Time.get_ticks_msec() < int(_flash[1]) else []
	for kind: String in Places.PENNANTS:
		var n: int = 0
		for p: Dictionary in places:
			n = p["pennants"].get(kind, n)
		if n == 0:
			continue
		var y: int = 18 + lower
		var parts: Array = Places.PENNANTS[kind]
		_pen.art(parts[0], x - 2, y, Color(1.45, 1.45, 1.3) if lit.has(kind) else Color.WHITE)
		if info:
			_pen.centered(parts[2], x + 10, y + 9)
			if n > 0:
				_pen.text(x + 10, y + 14.5, str(n), Pen.WHITE, 0, Color.TRANSPARENT, Pen.INK)
		else:
			_pen.centered(parts[1], x + 10, y + 12)
		if lit.has(kind):
			_pen.edge(x - 1, y + 3, 22, 24, Pen.WHITE, 1)
		_solid.append(Rect2(x - 2, y, 24, 26))
		x += 22


func _draw_end(lower: int) -> void:
	var x: float = room().x - 110
	var y: int = 18 + lower
	_pen.patch("ui_knopf_messing", x, y, 109, 24)
	if held_since >= 0:
		var part: float = clampf(float(Time.get_ticks_msec() - held_since) / HOLD_MSEC, 0, 1)
		_pen.fill(x + 2, y + 2, roundf(105 * part), 20, Color("#fce596"))
		_pen.fill(x + 2, y + 20, 105, 2, Pen.BROWN)
		_pen.fill(x + 2, y + 20, roundf(105 * part), 2, Pen.RED)
	_pen.art("ui_glocke", x + 4, y + 3)
	_pen.title(x + 24, y + 4, Texts.say("UI_END"), Pen.INK)
	_pen.text(x + 24, y + 14, Texts.say("UI_END_HOLD"), Pen.BROWN)
	_cap(_pen, x + (91 if pad else 92), y + 5, "hold")
	zones["end"] = Rect2(x, y, 109, 24)


## Eine Taste. Liefert die Breite.
func _cap(pen: Pen, x: float, y: float, id: String) -> float:
	if pad:
		var art: String = CAPS[id][0]
		pen.art(art, x, y + (1 if int(Art.entry(art)["size"][1]) == 11 else 0))
		return int(Art.entry(art)["size"][0])
	var line: String = _cap_line(id)
	var wide: float = maxf(13, ceilf(Pen.width(line)) + 7)
	pen.patch("ui_taste_leer", x, y, wide, 13)
	pen.text(x + wide / 2, y + 3.5, line, Pen.INK, 0)
	return wide


func _cap_line(id: String) -> String:
	return Texts.say(CAPS[id][1]) if str(CAPS[id][1]).begins_with("UI_") else CAPS[id][1]


func _cap_wide(id: String) -> float:
	return int(Art.entry(CAPS[id][0])["size"][0]) if pad else maxf(13, ceilf(Pen.width(_cap_line(id))) + 7)


## Höchstens vier Tasten, und nur solche, die gerade etwas tun: [[Tasten], Wort, Tage]
func hints() -> Array:
	if info:
		return [[["info"], Texts.say("UI_DO_RELEASE"), 0]]
	var out: Array = []
	match mode:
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
		"count":
			out = [[["prev", "next"], Texts.say("UI_DO_TEN"), 0], [["x"], Texts.say("UI_DO_MOST"), 0], [["a"], tile_now()["act"]["label"], 0], [["b"], Texts.say("UI_BACK"), 0]]
	return out


## Zeichnet die Hinweiszeile unten rechts und liefert ihre linke Kante.
func _draw_hints() -> float:
	var all: Array = hints()
	var wide: float = -1
	for h: Array in all:
		for key: String in h[0]:
			wide += _cap_wide(key) + 1
		wide += 3 + ceilf(Pen.width(h[1])) + 9 + (15 + ceilf(Pen.width(str(h[2]))) if h[2] > 0 else 0.0)
	var y: float = room().y - FOOT
	var x: float = room().x - 2 - wide
	_foot_box(x, y, wide)
	var left: float = x
	x += 4
	for h: Array in all:
		var from: float = x
		for key: String in h[0]:
			var w: float = _cap(_pen, x, y + 1, key)
			if (h[0] as Array).size() > 1:
				zones["do:" + key] = Rect2(x, y, w, 15)
			x += w + 1
		x += 3
		x += ceilf(_pen.text(x, y + 5, h[1], Pen.WHITE)) + 9
		if h[2] > 0:
			_pen.art("ui_k_tag", x - 6, y + 2)
			x += 15 + ceilf(_pen.text(x + 7, y + 5, str(h[2]), Pen.WHITE))
		if (h[0] as Array).size() == 1 and h[0][0] != "ways":
			zones["do:" + h[0][0]] = Rect2(from - 3, y, x - from - 3, 15)
	return left


func _foot_box(x: float, y: float, wide: float) -> void:
	_pen.fill(x, y, wide, 15, Pen.INK)
	_pen.fill(x + 1, y + 1, wide - 2, 13, Pen.DARK)
	_pen.fill(x + 1, y + 1, wide - 2, 1, Pen.BROWN)
	_solid.append(Rect2(x, y, wide, 15))


## Unten links: warum etwas nicht geht, sonst die letzte Meldung, sonst das Wetter.
func _draw_note(limit: float) -> void:
	var line: String = ""
	var icon: String = "ui_warnung"
	if game.awake and Time.get_ticks_msec() < int(_note[1]):
		line = _note[0]
	elif not game.awake:
		line = Texts.say("UI_BUSY")
		icon = "ui_k_tag"
	elif mode == "menu":
		line = option()["reason"]
	elif mode == "tiles":
		line = tile_now()["reason"]
	var pressing: bool = line != ""
	if line == "":
		if mode != "yard":
			return
		var last: Array = game.last_event()
		line = last[1]
		icon = last[0]
	line = _name(line)
	var y: float = room().y - FOOT
	var free: float = limit - 4 - 21 - 2
	if Pen.width(line) > free and (pressing or info or free < 60):
		# Ein Grund muss ganz zu lesen sein, dann eben eine Zeile höher.
		y -= 17
		free = room().x - 27
	line = Pen.fit(line, free)
	_foot_box(2, y, 21 + ceilf(Pen.width(line)))
	_pen.centered(icon, 10, y + 7)
	_pen.text(19, y + 5, line, Pen.LINEN)


func _draw_sign() -> void:
	var p: Dictionary = place()
	var r: Rect2 = _on_screen(map.place_of(at))
	var name: String = _short(_name(p["name"]))
	var line: String = p["line"]
	var wide: float = ceilf(maxf(Pen.title_width(name), Pen.width(line))) + 14
	var tip: float = floorf(r.position.x + r.size.x / 2) + 1
	var x: float = clampf(tip - 44 if wide > 60 else tip - floorf(wide / 2), 2, room().x - 2 - wide)
	var y: float = clampf(r.end.y - 9, 48, room().y - FOOT - 28)
	_pen.patch("ui_leinen", x, y, wide, 26)
	if tip > x + 8 and tip < x + wide - 8:
		_pen.art("ui_spitze_oben", tip - 5, y - 5)
	_pen.title(x + 7, y + 4, name, Pen.INK)
	_pen.text(x + 7, y + 16, line, Pen.BROWN)
	if mode == "yard":
		zones["do:a"] = Rect2(x, y, wide, 26)
	else:
		_solid.append(Rect2(x, y, wide, 26))


func _draw_wares() -> void:
	for p: Dictionary in places:
		var r: Rect2 = map.place_of(p["id"])
		for ware: Array in p["wares"]:
			var spot: Vector2 = _on_screen(Rect2(r.position + WARES_AT.get(p["id"], r.size / 2), Vector2.ZERO)).position
			_pen.patch("ui_leinen", spot.x - 10, spot.y - 21, 20, 20)
			_pen.art("ui_spitze_unten", spot.x - 3, spot.y - 2)
			_pen.centered(ware[0], spot.x, spot.y - 11)
			_pen.text(spot.x + 12, spot.y - 9, str(ware[1]), Pen.WHITE, -1, Color.TRANSPARENT, Pen.INK)


func _draw_menu() -> void:
	var all: Array = place()["options"]
	var wide: float = 150
	for o: Dictionary in all:
		wide = maxf(wide, Pen.title_width(o["label"]) + (76 if o["days"] > 0 else 46))
	var high: int = 24 * all.size() + 5
	var r: Rect2 = _on_screen(map.place_of(at))
	var x: float = r.end.x + 2
	if x + wide > room().x - 2:
		x = r.position.x - wide - 4 if r.position.x - wide - 4 >= 2 else room().x - 2 - wide
	var y: float = clampf(r.position.y + 30, 46, room().y - FOOT - 2 - high)
	_pen.patch("ui_brett_dunkel", x, y, wide, high)
	_solid.append(Rect2(x, y, wide, high))
	for i: int in all.size():
		var o: Dictionary = all[i]
		var yy: float = y + 3 + 24 * i
		var on: bool = i == choice
		var off: bool = o["reason"] != ""
		_pen.patch("ui_knopf_an" if on else "ui_knopf_aus" if off else "ui_knopf", x + 3, yy, wide - 6, 22)
		_pen.centered(o["icon"], x + 14, yy + 10, Color(1, 1, 1, 0.45) if off else Color.WHITE)
		var color: Color = Color("#9b7b6b") if off and on else Pen.INK if on else Pen.SAND if off else Pen.WHITE
		var shadow: Color = Color.TRANSPARENT if on else Pen.INK
		_pen.title(x + 27, yy + 7, o["label"], color, -1, shadow)
		if o["days"] > 0:
			_pen.title(x + wide - 8, yy + 7, str(o["days"]), color, 1, shadow)
			_pen.art("ui_k_tag", x + wide - 21 - Pen.title_width(str(o["days"])), yy + 5)
		zones["option:%d" % i] = Rect2(x + 3, yy, wide - 6, 22)
	_pen.patch("ui_wahl", x, y + 24 * choice, wide, 28)


func _draw_window() -> void:
	var box: Rect2 = _window_box()
	var x: float = box.position.x
	var y: float = box.position.y
	_solid.append(box)
	_pen.patch("ui_brett_truhe", x, y, box.size.x, box.size.y)
	var beam: float = y + 5
	if not (window["shed"] as Array).is_empty():
		Tiles.shed(_pen, x + 4, y + 4, box.size.x - 8, window["shed"])
		beam = y + 33
	_pen.patch("ui_brett_hell", x + 3, beam, box.size.x - 6, 7)
	var name: String = _short(_name(window["title"]))
	var half: int = (int(Pen.title_width(name)) + 14) / 2
	_pen.patch("ui_brett", x + floorf(box.size.x / 2) - half, beam - 2, 2 * half, 15)
	_pen.title(x + floorf(box.size.x / 2), beam + 2, name, Pen.LINEN, 0, Pen.INK)
	for i: int in window["tiles"].size():
		var r := Rect2(_tiles_box().position + Vector2(i * STEP - _roll, 0), TILE).intersection(_tiles_box())
		if r.size.x > 0 and mode == "tiles":
			zones["tile:%d" % i] = r


func _draw_strip() -> void:
	if not mode in ["tiles", "ask", "count"]:
		return
	var pen: Pen = _brush(_strip)
	var from: Vector2 = _strip.get_meta("from")
	for i: int in window["tiles"].size():
		Tiles.draw(pen, from.x + i * STEP, from.y, window["tiles"][i], i == tile, _short(_name(window["tiles"][i]["name"])), _view["season"])
	# Sonst liegt die große Kachel darüber, und vom Rahmen guckte nur ein Strich heraus.
	if mode == "tiles":
		pen.patch("ui_wahl", from.x + tile * STEP - 3, from.y - 3, TILE.x + 6, TILE.y + 6)


# --- Was über allem liegt ---------------------------------------------------------------------------

func _draw_over() -> void:
	if _view.is_empty() or not game.awake or game.away():
		return
	var pen: Pen = _brush(_over)
	if mode in ["tiles", "ask", "count"]:
		_draw_edges(pen)
	if mode == "ask":
		_draw_ask(pen)
	elif mode == "count":
		_draw_count(pen)
	if info and mode != "yard":
		_draw_details(pen)
	if Time.get_ticks_msec() < int(_bubble[2]):
		_draw_bubble(pen)


## Pfeile an den Rändern, an denen es weitergeht.
func _draw_edges(pen: Pen) -> void:
	var box: Rect2 = _tiles_box()
	var y: float = box.position.y + floorf(TILE.y / 2) - 4
	if _roll > 0:
		pen.fill(box.position.x - 1, box.position.y - 1, 1, TILE.y + 2, Pen.INK)
		_over.draw_texture_rect(Art.frame("ui_pfeil"), Rect2(box.position.x + 1, y, -6, 9), false)
	if _roll < window["tiles"].size() * STEP - 4 - int(box.size.x):
		pen.fill(box.end.x, box.position.y - 1, 1, TILE.y + 2, Pen.INK)
		pen.art("ui_pfeil", box.end.x - 7, y)


## Große Kachel über der gewählten. Liefert ihre linke obere Ecke.
func _card(pen: Pen, wide: int, high: int) -> Vector2:
	var box: Rect2 = _tiles_box()
	var x: float = clampf(box.position.x + tile * STEP - _roll - (wide - 60) / 2, 3, room().x - 3 - wide)
	var y: float = minf(box.position.y + 2, room().y - FOOT - 5 - high)
	pen.patch("ui_leinen", x, y, wide, high)
	pen.patch("ui_wahl", x - 3, y - 3, wide + 6, high + 6)
	return Vector2(x, y)


func _draw_ask(pen: Pen) -> void:
	var ask: Dictionary = tile_now()["act"]["ask"]
	var p: Vector2 = _card(pen, 76, 96)
	Tiles.animal(pen, p.x + 4, p.y + 4, "ui_kachel_wiese_gross", Art.cow(tile_now()["cow"]), _view["season"])
	pen.text(p.x + 38, p.y + 46, Pen.fit(ask["top"], 70), Pen.INK, 0)
	pen.title(p.x + 39, p.y + 54, ask["big"], Pen.INK, 0)
	pen.text(p.x + 38, p.y + 66, ask["bottom"], Pen.INK, 0)
	var yes: float = _cap(pen, p.x + 6, p.y + 77, "a")
	yes += 2 + pen.text(p.x + 8 + yes, p.y + 81, Texts.say("UI_YES").to_lower(), Pen.INK)
	var no: float = _cap_wide("b") + 2 + Pen.width(Texts.say("UI_NO").to_lower())
	var x: float = p.x + 70 - no
	pen.text(x + _cap(pen, x, p.y + 77, "b") + 2, p.y + 81, Texts.say("UI_NO").to_lower(), Pen.INK)
	zones["do:a"] = Rect2(p.x + 4, p.y + 75, yes + 2, 17)
	zones["do:b"] = Rect2(x - 1, p.y + 75, no + 2, 17)


## Menge: Pfeile für den Einzelschritt, darunter der Preis und was der Handel am Markt anrichtet.
func _draw_count(pen: Pen) -> void:
	var c: Dictionary = tile_now()["act"]["count"]
	var said: Array = c["preview"].call(amount)
	var p: Vector2 = _card(pen, 104, 78)
	pen.text(p.x + 52, p.y + 5, "%s: %s" % [tile_now()["name"], tile_now()["act"]["label"].to_lower()], Pen.BROWN, 0)
	pen.patch("ui_zeile", p.x + 24, p.y + 14, 56, 18)
	pen.title(p.x + 52, p.y + 19, str(amount), Pen.WHITE, 0, Pen.INK)
	for side: Array in [["left", p.x + 6, "ui_minus", amount > int(c["least"])], ["right", p.x + 82, "ui_plus", amount < int(c["most"])]]:
		pen.patch("ui_knopf" if side[3] else "ui_knopf_aus", side[1], p.y + 14, 16, 18)
		pen.centered(side[2], side[1] + 8, p.y + 23, Color.WHITE if side[3] else Color(1, 1, 1, 0.35))
		zones["do:" + side[0]] = Rect2(side[1], p.y + 14, 16, 18)
	pen.text(p.x + 52, p.y + 36, Texts.say("UI_COUNT_OF", {"n": c["most"], "unit": c["unit"]}), Pen.BROWN, 0)
	pen.title(p.x + 52, p.y + 48, said[0], Pen.INK, 0)
	pen.text(p.x + 52, p.y + 64, said[1], Pen.BROWN, 0)


## Y gehalten: alles, was es zu diesem Punkt oder dieser Kachel zu sagen gibt.
func _draw_details(pen: Pen) -> void:
	var said: Array = [option()["hint"], option()["reason"]] if mode == "menu" else tile_now()["details"] + [tile_now()["reason"]]
	var lines: Array[String] = []
	for part: String in said:
		if part != "":
			lines.append_array(Pen.wrap(_name(part), 226))
	if lines.is_empty():
		return
	var high: int = lines.size() * Pen.LINE + 9
	var x: float = 2
	if mode != "menu" and _window_right():
		x = room().x - 242
	var y: float = room().y - FOOT - 2 - high
	pen.patch("ui_leinen", x, y, 240, high)
	for i: int in lines.size():
		pen.text(x + 7, y + 6 + i * Pen.LINE, lines[i], Pen.INK)


func _draw_bubble(pen: Pen) -> void:
	var head: Vector2 = _on_screen(Rect2(Art.vec(map.plan["figures"][_bubble[0]]) - Vector2(0, 36), Vector2.ZERO)).position
	var name: String = _name(_view["me"]["name"] if _bubble[0] == "home" else place(_bubble[0])["name"])
	var lines: Array[String] = Pen.wrap(_bubble[1], 150)
	var wide: float = Pen.width(name)
	for l: String in lines:
		wide = maxf(wide, Pen.width(l))
	wide = ceilf(wide) + 12
	var high: int = (lines.size() + 1) * Pen.LINE + 6
	var x: float = clampf(head.x - floorf(wide / 2), 2, room().x - 2 - wide)
	var y: float = clampf(head.y - high - 4, 48, room().y - FOOT - 4 - high)
	pen.patch("ui_leinen", x, y, wide, high)
	if head.x > x + 5 and head.x < x + wide - 5 and y == head.y - high - 4:
		pen.art("ui_spitze_unten", head.x - 3, y + high - 1)
	pen.text(x + 6, y + 4, name, Pen.BROWN)
	for i: int in lines.size():
		pen.text(x + 6, y + 4 + (i + 1) * Pen.LINE, lines[i], Pen.INK)
