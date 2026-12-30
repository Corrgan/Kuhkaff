extends RefCounted
## Bedient das echte Spiel nur über nachgemachte Eingaben eines Geräts: „mouse“, „keys“ oder „pad“.
## Gelesen wird nur, was wo steht und was gerade gewählt ist. Nichts wird direkt aufgerufen.

const Settings := preload("res://io/settings.gd")
const Hands := preload("res://ui/hands.gd")
const Page := preload("res://ui/page.gd")

const Core := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const Human := preload("res://control/human.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Match := preload("res://ui/match.gd")

const SIDES: Dictionary = {SIDE_LEFT: [KEY_LEFT, JOY_BUTTON_DPAD_LEFT], SIDE_TOP: [KEY_UP, JOY_BUTTON_DPAD_UP], SIDE_RIGHT: [KEY_RIGHT, JOY_BUTTON_DPAD_RIGHT], SIDE_BOTTOM: [KEY_DOWN, JOY_BUTTON_DPAD_DOWN]}
const TRIGGER_AXES: Dictionary = {"next": JOY_AXIS_TRIGGER_RIGHT, "prev": JOY_AXIS_TRIGGER_LEFT}
## Wo ein Zug zu machen ist: [Platz, Punkt der Auswahl, Fenster]
const WHERE: Dictionary = {"sow": ["fields", "look", "fields"], "harvest": ["fields", "look", "fields"], "manure": ["manure", "each", "manure"], "mow": ["meadows", "look", "meadows"], "care": ["cows", "look", "care"],
	"buy_good": ["goods", "buy", "goods_buy"], "sell_good": ["goods", "sell", "goods_sell"], "hire_hand": ["people", "hire", "hire"], "hire_laborer": ["people", "hire", "hire"], "buy_land": ["lord", "lord", "lord"],
	"build": ["workshop", "build", "build"], "repair": ["workshop", "repair", "repair"], "buy_tool": ["smith", "tools", "tools"],
	"take_contract": ["office", "board", "board"], "deliver": ["office", "board", "board"]}

var tree: SceneTree
var main: Control
var device: String
## Jeder Druck zählt einmal: Knopf, Taste, Klick, Raste am Mausrad, Trigger.
var presses: int = 0
var trouble: String = ""
var _end_at: Vector2


func _init(scene_tree: SceneTree, root: Control, kind: String) -> void:
	tree = scene_tree
	main = root
	device = kind


func frames(n: int = 1) -> void:
	for i: int in n:
		await tree.process_frame


## Wartet auf das Startbild. Nach einem abgebrochenen Lauf fragt das Spiel dort zuerst nach dem Absturz.
func arrive() -> void:
	await frames(5)
	if main.sheet_name == "crash":
		await press("crash_no")


## Vom Startbild in die Partie. Jeder Mensch nimmt seine Figur, wie sie ist.
func start() -> void:
	await press("go")
	while main.sheet_name == "person" and trouble == "":
		await press("person_go")


# --- Ausgangslagen ----------------------------------------------------------------------------------

## Beginnt mitten in einer Partie: Bis dahin spielt eine Regel-KI den eigenen Hof.
func begin(start: int, round_: int, count: int, humans: int = 1) -> void:
	var farms: Array = []
	for i: int in count:
		farms.append({"name": main.data["names"]["farms"][i], "control": "human" if i < humans else "rule", "character": "" if i < humans else main.data["character_list"][i % 4], "shirt": i})
	var session: Session = Session.for_game(Core.create(main.data, {"seed": start, "farms": farms})["game"])
	for i: int in humans:
		session.controllers[i] = RuleAi.new(main.data, main.data["characters"]["kuhnaerrin"])
	while session.game.state["round"] < round_:
		session.step()
	for i: int in humans:
		session.controllers[i] = Human.new()
	# Die Läufe drücken gezielt. Das Blatt, das von selbst aufgeht, prüft ui_round._board.
	Settings.list_auto = false
	Settings.mudder = false
	main._begin(Match.start(main.data, session))
	if humans == 1:
		await until_free()


## Bis dieser Mensch dran ist. Abschlussblätter werden weggedrückt.
func until_free() -> void:
	for i: int in 3000:
		if trouble != "":
			return
		if main.sheet_name == "report":
			await press("next")
		elif main.sheet_name == "" and main.game.play.actor() == main.game.viewer and main.game.awake and not main.game._dirty:
			break
		await tree.process_frame
	await settle()


## Überspringt den Film des Vogts. Auf langsamen Rechnern kann er schon zu Ende sein.
func skip_film() -> void:
	await frames(2)
	if find("bailiff_skip") != null:
		await press("bailiff_skip")


func find(id: String) -> Button:
	for b: Button in main.every_button():
		if is_instance_valid(b) and b.get_meta("id", "") == id and b.is_visible_in_tree():
			return b
	return null


func fail(what: String) -> bool:
	if trouble == "":
		trouble = what
	return false


# --- Knöpfe in Blättern, Handelsfenster und beim Vogt -----------------------------------------------

## Wartet, bis der Knopf da ist, und drückt ihn mit dem gewählten Gerät.
func press(id: String) -> bool:
	if trouble != "":
		return false
	for i: int in 240:
		if find(id) != null and not (main.game != null and main.game._dirty):
			break
		await frames()
	var b: Button = find(id)
	if b == null:
		return fail("Knopf fehlt: %s (da: %s)" % [id, main.every_button().map(func(x: Button) -> String: return x.get_meta("id", "?"))])
	if device == "mouse":
		await _click(b, id)
	else:
		await _walk(id)
	await frames(2)
	return trouble == ""


func _send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _mouse(at: Vector2, button: int = 0, down: bool = false) -> void:
	var where: Vector2 = at * tree.root.content_scale_factor
	if button == 0:
		var m := InputEventMouseMotion.new()
		m.position = where
		m.global_position = where
		_send(m)
		return
	var c := InputEventMouseButton.new()
	c.position = where
	c.global_position = where
	c.button_index = button
	c.pressed = down
	_send(c)


func _click_at(at: Vector2, button: int = MOUSE_BUTTON_LEFT) -> void:
	presses += 1
	_mouse(at)
	_mouse(at, button, true)
	await frames()
	_mouse(at, button, false)
	await frames()


func _scroll_of(b: Control) -> ScrollContainer:
	var p: Node = b.get_parent()
	while p != null and not p is ScrollContainer:
		p = p.get_parent()
	return p


func _click(b: Button, id: String) -> void:
	var box: ScrollContainer = _scroll_of(b)
	for i: int in 400:
		if box == null:
			break
		var area: Rect2 = box.get_global_rect()
		var mid: float = b.get_global_rect().get_center().y
		var wheel: int = MOUSE_BUTTON_WHEEL_UP if mid < area.position.y + 6 else MOUSE_BUTTON_WHEEL_DOWN if mid > area.end.y - 6 else 0
		if wheel == 0:
			break
		_mouse(area.get_center())
		_mouse(area.get_center(), wheel, true)
		_mouse(area.get_center(), wheel, false)
		await frames()
		b = find(id)
	await _click_at(b.get_global_rect().get_center())


func key(code: Key, down: bool, shift: bool = false) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.physical_keycode = code
	k.shift_pressed = shift
	k.pressed = down
	_send(k)


func pad(button: JoyButton, down: bool) -> void:
	var j := InputEventJoypadButton.new()
	j.button_index = button
	j.pressed = down
	j.pressure = 1.0 if down else 0.0
	_send(j)


func axis(which: JoyAxis, value: float) -> void:
	var m := InputEventJoypadMotion.new()
	m.axis = which
	m.axis_value = value
	_send(m)


func _tap(code: int, button: int) -> void:
	presses += 1
	for down: bool in [true, false]:
		if device == "keys":
			key(code, down)
		else:
			pad(button, down)
		await frames()


## Kürzester Weg zum Knopf über die Pfeilrichtungen, Schritt für Schritt neu gesucht.
func _walk(id: String) -> void:
	for i: int in 300:
		var target: Button = find(id)
		if target == null:
			fail("Knopf verschwunden: " + id)
			return
		if target.has_focus():
			await _tap(KEY_ENTER, JOY_BUTTON_A)
			return
		var from: Control = tree.root.gui_get_focus_owner()
		if from == null:
			await _tap(KEY_DOWN, JOY_BUTTON_DPAD_DOWN)
			continue
		var side: int = _next_side(from, target)
		if side < 0:
			fail("Mit Pfeilen nicht erreichbar: %s von %s aus" % [id, from.get_meta("id", from.name)])
			return
		await _tap(SIDES[side][0], SIDES[side][1])
	fail("Zu viele Schritte bis " + id)


func _next_side(from: Control, target: Control) -> int:
	var first: Dictionary = {from: -1}
	var queue: Array = [from]
	while not queue.is_empty():
		var at: Control = queue.pop_front()
		for side: int in SIDES:
			var next: Control = at.find_valid_focus_neighbor(side)
			if next == null or first.has(next):
				continue
			first[next] = side if at == from else first[at]
			if next == target:
				return first[next]
			queue.append(next)
	return -1


# --- Der Hof ----------------------------------------------------------------------------------------

func _yard() -> Control:
	return main.game.yard


## Wartet, bis der Hof bereit ist und steht.
func settle() -> void:
	for i: int in 600:
		if not main.game._dirty and main.game.map._goal == Vector2.INF:
			break
		await frames()
	await frames(2)


## Ein Befehl des Hofs mit der Taste, die ihn auf diesem Gerät auslöst. Mit der Maus über die Hinweiszeile.
func command(c: String) -> void:
	if trouble != "":
		return
	if device == "mouse":
		await settle()
		# Nur was man im Fenster selbst sieht, nie die Tastenleiste unten.
		var zone: String = _mouse_zone(c)
		if not _yard().zones.has(zone):
			fail("Mit der Maus nicht zu erreichen: %s in %s (da: %s)" % [c, _yard().mode, _yard().zones.keys()])
		else:
			await _click_at(_spot(_yard().zones[zone]))
	elif device == "keys":
		presses += 1
		var code: Key = KEY_TAB if c in Hands.TRIGGERS else Hands.KEYS.find_key("esc" if c == "b" else c)
		for down: bool in [true, false]:
			key(code, down, c == "prev")
			await frames()
	elif TRIGGER_AXES.has(c):
		presses += 1
		for value: float in [0.4, 1.0, 0.0]:
			axis(TRIGGER_AXES[c], value)
			await frames()
	else:
		presses += 1
		for down: bool in [true, false]:
			pad(Hands.PAD.find_key("hold" if c == "esc" else c), down)
			await frames()
	await frames(2)


func _mouse_zone(c: String) -> String:
	# Ohne eigenen „Zurück“-Knopf bleibt das Kreuz.
	if c == "b" and not _yard().zones.has("btn:b"):
		return "btn:b:close"
	if c != "a" or _yard().zones.has("btn:a"):
		return "btn:" + c
	match _yard().mode:
		"tiles":
			return "tile:%d" % _yard().tile
		"menu", "pick":
			return "option:%d" % _yard().choice
		"talents":
			return "talent:%d" % _yard().talents.pick
		"master":
			return "master:%d" % _yard().talents.master
		"deal":
			return "row:%d" % _yard().deal.pick
	return "do:a"


func _spot(r: Rect2) -> Vector2:
	return r.get_center() * _yard().unit()


## Zurück in die Hofansicht.
func leave() -> void:
	if main.game.trade.visible:
		await press("trade_close")
	for i: int in 6:
		if _yard().mode == "yard" or trouble != "":
			return
		await command("b")
	fail("Kommt nicht zurück auf den Hof")


## Geht mit dem Steuerkreuz zu einem Gebäude, auf kürzestem Weg. Mit der Maus wird es angeklickt, dann ist die Auswahl gleich offen.
func go_to(id: String) -> void:
	await leave()
	await travel(id)
	if device == "mouse":
		await settle()
		await _click_place(id)
		return
	for i: int in 40:
		if _yard().at == id or trouble != "":
			return
		var way: String = first_way(id)
		if way == "":
			fail("Mit dem Steuerkreuz nicht erreichbar: %s von %s aus" % [id, _yard().at])
			return
		await command(way)
	fail("Zu viele Schritte bis " + id)


## Wechselt mit LB und RB an den Ort, an dem es den Platz gibt.
func travel(id: String) -> void:
	for p: Dictionary in _yard().everywhere:
		if p["id"] != id:
			continue
		for i: int in 8:
			if _yard().location == p["location"] or trouble != "":
				return
			await command("page_next")
			await settle()
		fail("Kommt nicht nach " + str(p["location"]))


## Erster Schritt auf dem kürzesten Weg. "" = es gibt keinen.
func first_way(target: String) -> String:
	var first: Dictionary = {_yard().at: ""}
	var queue: Array = [_yard().at]
	while not queue.is_empty():
		var at: String = queue.pop_front()
		for way: String in Hands.WAYS:
			var next: String = _yard().neighbor(at, way)
			if next == "" or first.has(next):
				continue
			first[next] = way if at == _yard().at else first[at]
			if next == target:
				return first[next]
			queue.append(next)
	return ""


func _click_place(id: String) -> void:
	var map: Control = main.game.map
	for i: int in 30:
		var r: Rect2 = map.place_of(id)
		var from: Vector2 = map.to_screen(r.position)
		var to: Vector2 = map.to_screen(r.end)
		for y: int in range(3, 38):
			for x: int in range(1, 20):
				var at := Vector2(lerpf(from.x, to.x, x / 20.0), lerpf(from.y, to.y, y / 40.0))
				if Rect2(Vector2.ZERO, main.size).grow(-4).has_point(at) and not _yard()._has_point(at) and _yard().signed(at / _yard().unit()) == "" and [Vector2.ZERO, Vector2(1, 1), Vector2(-1, -1)].all(func(d: Vector2) -> bool: return map.role_at(at + d) == id):
					await _click_at(at)
					if _yard().at != id or _yard().mode != "menu" and not _yard().place()["options"].is_empty():
						fail("Klick auf %s öffnet %s/%s" % [id, _yard().at, _yard().mode])
					return
		# Nicht im Bild: Karte ziehen, an einer Stelle ohne Bedienteile.
		var by: Vector2 = (main.size / 2 - (from + to) / 2).limit_length(300)
		var grip: Vector2 = main.size / 2 - by / 2
		_mouse(grip)
		_mouse(grip, MOUSE_BUTTON_LEFT, true)
		for step: int in 4:
			var m := InputEventMouseMotion.new()
			m.position = (grip + by * (step + 1) / 4) * tree.root.content_scale_factor
			m.global_position = m.position
			m.relative = by / 4 * tree.root.content_scale_factor
			m.button_mask = MOUSE_BUTTON_MASK_LEFT
			_send(m)
			await frames()
		_mouse(grip + by, MOUSE_BUTTON_LEFT, false)
		await frames(3)
	fail("Mit der Maus nicht zu finden: " + id)


## Öffnet die Auswahl am Gebäude und nimmt einen Punkt daraus.
func option(place: String, id: String) -> void:
	if _yard().at != place or _yard().mode != "menu":
		await go_to(place)
	if trouble == "" and _yard().mode == "yard":
		await command("a")
	await settle()
	await pick_option(id)


## Nimmt aus der offenen Auswahl (am Gebäude oder an der Kachel) einen Punkt.
func pick_option(id: String) -> void:
	var ids: Array = _yard().options().map(func(o: Dictionary) -> String: return o["id"])
	if not ids.has(id):
		fail("Kein Punkt %s bei %s, nur %s" % [id, _yard().at, ids])
		return
	if device == "mouse":
		await _click_at(_spot(_yard().zones["option:%d" % ids.find(id)]))
	else:
		while _yard().choice != ids.find(id) and trouble == "":
			var down: int = posmod(ids.find(id) - _yard().choice, ids.size())
			await command("down" if down <= ids.size() / 2 else "up")
		await command("a")
	await settle()


## Stellt die Auswahl im Kachelfenster auf eine Kachel. Drückt noch nichts.
func to_tile(id: String) -> void:
	var ids: Array = _yard().window["tiles"].map(func(t: Dictionary) -> String: return t["id"])
	if not ids.has(id):
		fail("Keine Kachel %s, nur %s" % [id, ids])
	# Kontor: oben die Aushänge, darunter die angenommenen Aufträge.
	if device != "mouse" and _other_row(ids.find(id)):
		await command("up" if ids.find(id) < _yard().window["slots"] else "down")
	for i: int in 60:
		if trouble != "" or _yard().tile == ids.find(id):
			return
		var more: bool = _yard().tile < ids.find(id)
		if device == "mouse":
			presses += 1
			var at: Vector2 = _spot(_yard()._tiles.frame())
			_mouse(at, MOUSE_BUTTON_WHEEL_DOWN if more else MOUSE_BUTTON_WHEEL_UP, true)
			_mouse(at, MOUSE_BUTTON_WHEEL_DOWN if more else MOUSE_BUTTON_WHEEL_UP, false)
			await frames(2)
		else:
			await command("right" if more else "left")
	fail("Zu viele Schritte bis zur Kachel " + id)


func tile(id: String) -> void:
	var at: int = _yard().window["tiles"].map(func(t: Dictionary) -> String: return t["id"]).find(id)
	# Mit der Maus klickt man eine Kachel der anderen Reihe gleich an.
	if device == "mouse" and at >= 0 and _other_row(at):
		await _click_at(_spot(_yard().zones["tile:%d" % at]))
		await settle()
		return
	await to_tile(id)
	await command("a")
	await settle()


func _other_row(want: int) -> bool:
	var slots: int = _yard().window.get("slots", _yard().window["tiles"].size())
	return (want < slots) != (_yard().tile < slots)


## Stellt die Menge ein: große Schritte, dann einzelne.
func set_amount(want: int) -> void:
	var most: int = _yard().count_now()["most"]
	var step: int = _yard().count_now().get("step", 0)
	if (step <= 1 or want == most) and most - want < absi(_yard().amount - want) / 10 and not _yard().count_now().has("no_most"):
		await command("x")
	for i: int in 300:
		var by: int = want - _yard().amount
		if trouble != "" or by == 0:
			return
		if step > 0:
			# Krumm vorgeschlagen: erst ganz herunter, von dort gehen ganze Fuder.
			if by % step != 0:
				await command("prev")
			# Ein großer Schritt über die Grenze hinaus bliebe auf dem krummen Rest stehen.
			elif absi(by) > step * 5 and (by < 0 or _yard().amount + step * 10 <= most):
				await command("next" if by > 0 else "prev")
			else:
				await command("right" if by > 0 else "left")
		elif absi(by) > 5:
			await command("next" if by > 0 else "prev")
		else:
			await command("right" if by > 0 else "left")
	fail("Menge %d nicht einstellbar, höchstens %d" % [want, most])


## Hält Feierabend, bis er gilt. share < 1 lässt vorher los.
func hold_end(share: float = 1.2) -> void:
	if trouble != "":
		return
	await settle()
	presses += 1
	_hold(true)
	var until: int = Time.get_ticks_msec() + int(_yard().HOLD_MSEC * share)
	while Time.get_ticks_msec() < until and (share < 1 or _yard().held_since >= 0):
		await frames()
	_hold(false)
	await frames(2)
	# Zu wenig Geld: erst kommt die Warnung.
	if share >= 1 and main.sheet_name == "short":
		await press("end_anyway")


func _hold(down: bool) -> void:
	match device:
		"mouse":
			# Beim Loslassen kann der Knopf schon weg sein, dann spielen die anderen.
			if down:
				_end_at = _spot(_yard().zones["end"])
			_mouse(_end_at)
			_mouse(_end_at, MOUSE_BUTTON_LEFT, down)
		"keys":
			key(KEY_F, down)
		"pad":
			pad(JOY_BUTTON_START, down)


## Pausenmenü, vom Hof oder aus dem Handelsfenster.
func menu() -> void:
	if not main.game.away():
		await command("esc")
	elif device == "pad":
		await _tap(0, JOY_BUTTON_START)
	else:
		await leave()
		await command("esc")
	await frames(3)
	if main.sheet_name != "menu":
		fail("Das Menü geht nicht auf")


# --- Vom Zug zu den Tasten --------------------------------------------------------------------------

## Stellt einen Geldbetrag über die Schrittknöpfe ein.
func dial(what: String, want: int) -> void:
	for i: int in 500:
		if trouble != "":
			return
		var now: int = main.game.trade.page().amounts.get(what, 0)
		if now == want:
			return
		var best: int = 0
		for by: int in Page.MONEY_STEPS:
			if signi(by) == signi(want - now) and absi(by) <= absi(want - now) and absi(by) > absi(best) and find("%s:%+d" % [what, by]) != null:
				best = by
		if best == 0:
			fail("Zahl nicht einstellbar: %s von %d auf %d" % [what, now, want])
			return
		await press("%s:%+d" % [what, best])
	fail("Zu viele Schritte bei " + what)


## Nennt oder verschweigt Macken, bis das Formular stimmt.
func _tell(cow: Dictionary, told: Array) -> void:
	for q: String in cow["quirks"]:
		var b: Button = find("tell:" + q)
		if b != null and (b.theme_type_variation == &"Chosen") != told.has(q):
			await press("tell:" + q)


func _own(id: int) -> Dictionary:
	return main.game._view["me"]["cows"].filter(func(c: Dictionary) -> bool: return int(c["id"]) == id)[0]


## Eine Kuh über ihre Zeile, mehrere über die Kästchen davor.
func _pick(side: int, cows: Array) -> void:
	# Mehrere verkaufen, anbieten und zurückziehen geht im Handelsfenster, von der Kuh im Stall aus.
	if not main.game.trade.visible:
		await _window("cows", "sell", "sell")
		await to_tile(str(cows[0]))
		await command("x")
	if cows.size() == 1:
		await press(("cow:%d" if side == 0 else "own:%d") % cows[0])
		return
	for id: int in cows:
		await press("tick%d:%d" % [side, id])


## Offenes Fenster dieses Platzes, sonst der ganze Weg dorthin.
func _window(place: String, by: String, list: String) -> void:
	if main.game.trade.visible or not (_yard().mode == "tiles" and _yard().at == place and _yard().list == list):
		await option(place, by)


## Ein Angebot auf dem Viehmarkt: Kachel wählen, dann aus der Auswahl daneben.
func offer(cow: int, what: String) -> void:
	await _window("market", "buy", "offers")
	await tile(str(cow))
	await pick_option(what)


## Im Haupthaus: Baum wählen, Feld wählen, lernen. Ein Meisterstück liegt hinter der Truhe.
func learn(id: String) -> void:
	var talent: Dictionary = main.data["talents"][id]
	var tree_: int = ["field", "cow", "talk"].find(talent["tree"])
	var master: bool = int(talent["row"]) == 4
	var at: int = 6 if master else (int(talent["row"]) - 1) * 2 + int(talent["col"])
	if _yard().mode != "talents":
		await option("people", "talents")
	for i: int in 3:
		if _yard().talents.tree == tree_ or trouble != "":
			break
		await command("page_next")
	await settle()
	if device == "mouse":
		await _click_at(_spot(_yard().zones["talent:%d" % at]))
		await settle()
		if master:
			await _click_at(_spot(_yard().zones["master:%d" % int(talent["col"])]))
	else:
		# Erst nach oben links, von dort sind alle Felder gleich zu erreichen.
		for way: String in ["up", "up", "up", "left"]:
			await command(way)
		for i: int in (3 if master else int(talent["row"]) - 1):
			await command("down")
		if not master and int(talent["col"]) == 1:
			await command("right")
		if _yard().talents.pick != at:
			fail("Feld %d im Baum nicht erreicht, bei %d" % [at, _yard().talents.pick])
		await command("a")
		if master:
			await command("right" if int(talent["col"]) == 1 else "left")
			await command("a")
	await settle()


## Dasselbe auf der Seite des Hofs: vier Spalten, drei Reihen, kein Meisterstück.
func learn_hof(id: String) -> void:
	if _yard().mode != "talents":
		await option("people", "talents")
	for i: int in 3:
		if _yard().talents._now()["id"] == "hof" or trouble != "":
			break
		await command("page_next")
	await settle()
	var at: int = (_yard().talents._now()["talents"] as Array).find_custom(func(t: Dictionary) -> bool: return t["id"] == id)
	if _yard().talents._now()["id"] != "hof" or at < 0:
		fail("Hof-Talent %s nicht zu finden" % id)
		return
	if device == "mouse":
		await _click_at(_spot(_yard().zones["talent:%d" % at]))
	else:
		for way: String in ["up", "up", "left", "left", "left"]:
			await command(way)
		for i: int in at / 4:
			await command("down")
		for i: int in at % 4:
			await command("right")
		if _yard().talents.pick != at:
			fail("Feld %d auf der Hof-Seite nicht erreicht, bei %d" % [at, _yard().talents.pick])
		await command("a")
	await settle()


func use_master(id: String, cow: int) -> void:
	match id:
		"all_hands":
			await option("fields", id)
		"handshake":
			await option("market", id)
		_:
			await offer(cow, id)


## Geräumt wird an der Sache selbst: Platz wählen, „Platz räumen“, bestätigen.
func _clear(id: String) -> void:
	for offer: Dictionary in main.game._view["me"]["sidelines"]["offers"]:
		if offer["id"] == id:
			await option("side%d" % (int(offer["place"]) - 1), "clear")
	await tile("clear")


## Was ein gelerntes Kind von sich aus tun soll: Kind wählen, Kachel, Punkt.
func _chore(learned: String, list: String, id: String, what: String) -> void:
	if _yard().mode != "tiles" or _yard().list != list:
		await _window("people", "family", "family")
		var kids: Array = main.game._view["me"]["family"]["children"].filter(func(k: Dictionary) -> bool: return k["learned"] == learned)
		if kids.is_empty():
			fail("Kein Kind mit Lehre " + learned)
			return
		await tile(str(kids[0]["id"]))
	await tile(id)
	await pick_option(what)


## Die Oberfläche bietet nur wenige Preise an. Gesucht wird der Punkt, der genau den gewünschten setzt.
func _wish_step(m: Dictionary) -> String:
	if int(m["price"]) == 0:
		return "never"
	var today: int = main.game._view["market"][m["good"]]["price"]
	for step: int in [0, 20, 40]:
		if (today * (100 + step) + 99) / 100 == int(m["price"]):
			return "plus%d" % step
	return "?"


## Winterfutter: erst alles Heu, dann die beiden Getreide hochdrehen, dann übernehmen.
func feed(oats: int, rye: int) -> void:
	if _yard().mode != "feed":
		await option("hay", "fodder")
	await spread("hay", 100)
	await spread("oats", oats)
	await spread("rye", rye)
	await command("a")
	if _yard().mode == "feed" and _yard().trough.asking:
		await command("a")
	await settle()


## Dreht an einem Regler, bis er auf so viel Prozent steht.
func spread(good: String, percent: int) -> void:
	var to: int = _yard().trough.ROWS.find(good)
	for i: int in 24:
		var by: int = percent - int(_yard().trough.offer()["share"][good])
		if trouble != "" or by == 0:
			return
		if device != "mouse" and _yard().trough.pick != to:
			await command("down")
		elif device == "mouse":
			await _click_at(_spot(_yard().zones["btn:%s:%d" % ["more" if by > 0 else "less", to]]))
		else:
			await command("right" if by > 0 else "left")
	fail("%s lässt sich nicht auf %d %% drehen" % [good, percent])


## Eine Zeile im Blatt für Antrag oder Lehre wählen und drücken.
func row(id: String) -> void:
	var ids: Array = _yard().deal.spec()["rows"].map(func(r: Dictionary) -> String: return r["id"])
	if not ids.has(id):
		fail("Keine Zeile %s, nur %s" % [id, ids])
		return
	if device == "mouse":
		await _click_at(_spot(_yard().zones["row:%d" % ids.find(id)]))
	else:
		for i: int in ids.size():
			if _yard().deal.pick == ids.find(id) or trouble != "":
				break
			await command("down")
		await command("a")
	await settle()


## Antrag im Krug: erst dazunehmen, dann fragen.
func propose(m: Dictionary) -> void:
	await _window("tavern", "suitors", "suitors")
	await tile(str(m["suitor"]))
	for extra: String in ["present", "dance", "brag"]:
		if m[extra]:
			await row(extra)
	await row("ask")


func apprentice(m: Dictionary) -> void:
	await _window("people", "family", "family")
	await tile(str(m["child"]))
	if m["bribe"]:
		await command("x")
	await row(m["trade"])


func perform(m: Dictionary) -> bool:
	var type: String = m["type"]
	if WHERE.has(type):
		await _window(WHERE[type][0], WHERE[type][1], WHERE[type][2])
	match type:
		"learn":
			await learn(m["talent"])
		"learn_hof":
			await learn_hof(m["talent"])
		"use_master":
			await use_master(m["talent"], int(m["cow"]))
		"sow", "harvest", "manure":
			await tile(str(m["field"]))
		"mow":
			await tile(str(m["meadow"]))
		"care":
			await tile(str(m["cow"]))
		"corvee":
			if m["mode"] == "work":
				await option("lord", "corvee")
			else:
				await _window("lord", "lord", "lord")
				await to_tile("corvee")
				await command("x")
		"buy_land":
			await tile(m["kind"])
			await command("a")
		"list_land", "unlist_land":
			var kind: String = "field" if main.game._view["me"]["fields"].any(func(p: Dictionary) -> bool: return p["id"] == m["plot"]) else "meadow"
			await _window(kind + "s", "sale", kind + "_sale")
			if type == "unlist_land":
				await to_tile(str(m["plot"]))
				await command("x")
			else:
				await tile(str(m["plot"]))
				for part: String in ["price", "floor"]:
					await set_amount(m[part])
					await command("a")
				await settle()
		"take_land", "bid_land":
			if _yard().mode != "tiles" or _yard().list != "land_offers":
				await _window("lord", "lord", "lord")
				await tile("near")
			await tile(str(m["plot"]))
			await pick_option("buy" if type == "take_land" else "bid")
			if type == "bid_land":
				await set_amount(m["amount"])
				await command("a")
		"feed":
			await feed(m["oats"], m["rye"])
		"hire_hand", "hire_laborer":
			await tile(type)
		"buy_good", "sell_good":
			await tile(m["good"])
			# Wer mehr verkauft als übrig ist, muss die Reserve erst freigeben.
			if _yard().count_now().has("free") and int(m["qty"]) > int(_yard().count_now()["most"]):
				await command("page_next")
			await set_amount(m["qty"])
			await command("a")
		"buy_cows":
			for id: int in m["cows"]:
				await offer(id, "buy")
		"look":
			await offer(m["cow"], "look")
		"bid_cow":
			await offer(m["cow"], "bid")
			await set_amount(m["amount"])
			await command("a")
		"build":
			await tile(str(m["building"]))
		"repair":
			if m["buildings"].size() == 1:
				await tile(str(m["buildings"][0]))
			else:
				await command("x")
		"buy_tool":
			await tile(str(m["tool"]))
		"propose":
			await propose(m)
		"apprentice":
			await apprentice(m)
		"relearn":
			await _window("tavern", "relearn", "relearn")
			await tile("relearn")
		"plan_field":
			await _chore("smith", "plan", "field%d" % m["field"], m["crop"] if m["crop"] != "" else "auto")
		"set_wish":
			await _chore("office", "wish", m["good"], _wish_step(m))
		"buy_sideline":
			await _window("people", "sidelines", "sidelines")
			await tile(m["sideline"])
		"clear_sideline":
			await _clear(m["sideline"])
		"choose_heir":
			await press("heir:%d" % m["child"])
			await press("heir_yes")
		"post_contract":
			await option("office", "own")
			await tile(m["good"])
			await set_amount(m["qty"])
			await command("a")
			await set_amount(m["price"])
			await command("a")
			await settle()
		"take_contract":
			await tile("c%d" % m["contract"])
		"deliver":
			await tile("c%d" % m["contract"])
			if _yard().mode == "count":
				await set_amount(m["qty"])
				await command("a")
			elif _yard().mode == "pick":
				await pick_option("cow%d" % m["cow"])
		"sell_cows":
			if m["cows"].size() == 1:
				await _window("cows", "sell", "sell")
				await tile(str(m["cows"][0]))
				await command("a")
			else:
				await _pick(1, m["cows"])
				await press("to_market")
		"list_cow":
			await _pick(1, [m["cow"]])
			await press("list")
			await dial("price", m["price"])
			await dial("floor", m["floor"])
			await _tell(_own(m["cow"]), m["told"])
			await press("list_go")
		"unlist_cow":
			await _pick(1, [m["cow"]])
			await press("unlist")
		"bailiff":
			# Selbst zum Vogt: Über den Feierabend ginge die Runde danach gleich zu Ende.
			await option("lord", "bailiff")
			await skip_film()
			await press("answer:" + m["answer"])
			await skip_film()
			await press("bailiff_close")
		"end_turn":
			await leave()
			await hold_end()
	return trouble == ""
