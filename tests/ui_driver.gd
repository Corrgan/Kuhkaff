extends RefCounted
## Bedient das echte Spiel nur über nachgemachte Eingaben eines Geräts: „mouse“, „keys“ oder „pad“.
## Gelesen wird nur, welche Knöpfe wo stehen. Nichts wird direkt aufgerufen.

const SIDES: Dictionary = {SIDE_LEFT: [KEY_LEFT, JOY_BUTTON_DPAD_LEFT], SIDE_TOP: [KEY_UP, JOY_BUTTON_DPAD_UP], SIDE_RIGHT: [KEY_RIGHT, JOY_BUTTON_DPAD_RIGHT], SIDE_BOTTOM: [KEY_DOWN, JOY_BUTTON_DPAD_DOWN]}
const TAB_OF: Dictionary = {"sow": "fields", "harvest": "fields", "manure": "fields", "mow": "fields", "care": "cows", "buy_good": "goods", "sell_good": "goods",
	"corvee": "people", "hire_hand": "people", "hire_laborer": "people", "ask_land": "people", "buy_cows": "market", "bid_cow": "market", "look": "market",
	"sell_cows": "market", "list_cow": "market", "unlist_cow": "market"}

var tree: SceneTree
var main: Control
var device: String
var presses: int = 0
var trouble: String = ""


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
	presses += 1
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
	var at: Vector2 = b.get_global_rect().get_center()
	_mouse(at)
	_mouse(at, MOUSE_BUTTON_LEFT, true)
	await frames()
	_mouse(at, MOUSE_BUTTON_LEFT, false)


func _tap(key: int, pad: int) -> void:
	for down: bool in [true, false]:
		if device == "keys":
			var k := InputEventKey.new()
			k.keycode = key
			k.physical_keycode = key
			k.pressed = down
			_send(k)
		else:
			var j := InputEventJoypadButton.new()
			j.button_index = pad
			j.pressed = down
			j.pressure = 1.0 if down else 0.0
			_send(j)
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


# --- Vom Zug zu den Knöpfen -------------------------------------------------------------------------

func to_tab(name: String) -> void:
	if main.game.tab == name and main.game.sub.is_empty():
		return
	if device == "pad":
		for i: int in 6:
			if main.game.tab != name:
				await _tap(0, JOY_BUTTON_RIGHT_SHOULDER)
				await frames(2)
		if main.game.tab == name and main.game.sub.is_empty():
			return
	if main.game.trade.visible:
		await press("trade_close")
	if main.game.tab != name or not main.game.sub.is_empty():
		await press("tab:" + name)


## Stellt eine Zahl über die Schrittknöpfe ein.
func dial(key: String, want: int, steps: Array) -> void:
	for i: int in 500:
		if trouble != "":
			return
		var now: int = main.game.number(key)
		if now == want:
			return
		var best: int = 0
		for by: int in steps:
			if signi(by) == signi(want - now) and absi(by) <= absi(want - now) and absi(by) > absi(best) and find("%s:%+d" % [key, by]) != null:
				best = by
		if best == 0:
			fail("Zahl nicht einstellbar: %s von %d auf %d" % [key, now, want])
			return
		await press("%s:%+d" % [key, best])
	fail("Zu viele Schritte bei " + key)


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
	if cows.size() == 1:
		await press(("cow:%d" if side == 0 else "own:%d") % cows[0])
		return
	for id: int in cows:
		await press("tick%d:%d" % [side, id])


## Wer die Runde beenden will, steht im Herbst vor dem Vogt.
func _to_bailiff() -> void:
	for i: int in 2:
		if not main.game.bailiff.visible:
			await press("end_turn")


func perform(m: Dictionary) -> bool:
	var page: Control = main.game.page
	await to_tab(TAB_OF[m["type"]] if TAB_OF.has(m["type"]) else main.game.tab if main.game.tab != "market" else "fields")
	match m["type"]:
		"sow", "harvest", "manure":
			await press("%s:%d" % [m["type"], m["field"]])
		"mow":
			await press("mow:%d" % m["meadow"])
		"care":
			await press("care:%d" % m["cow"])
		"corvee":
			await press("corvee:" + m["mode"])
		"ask_land":
			await press("land:" + m["kind"])
		"hire_hand", "hire_laborer":
			await press(m["type"])
		"buy_good", "sell_good":
			await press(("buy:" if m["type"] == "buy_good" else "sell:") + m["good"])
			await dial("qty", m["qty"], page.COUNT_STEPS)
			await press("confirm")
		"buy_cows":
			await _pick(0, m["cows"])
			await press("buy")
		"look":
			await _pick(0, [m["cow"]])
			await press("look")
		"bid_cow":
			await _pick(0, [m["cow"]])
			await press("bid")
			await dial("bid", m["amount"], page.MONEY_STEPS)
			await press("bid_go")
		"sell_cows":
			await _pick(1, m["cows"])
			await press("to_market")
		"list_cow":
			await _pick(1, [m["cow"]])
			await press("list")
			await dial("price", m["price"], page.MONEY_STEPS)
			await dial("floor", m["floor"], page.MONEY_STEPS)
			await _tell(_own(m["cow"]), m["told"])
			await press("list_go")
		"unlist_cow":
			await _pick(1, [m["cow"]])
			await press("unlist")
		"bailiff":
			await _to_bailiff()
			await skip_film()
			await press("answer:" + m["answer"])
			await skip_film()
			await press("bailiff_close")
		"end_turn":
			await press("end_turn")
			if main.game._sure:
				await press("end_turn")
	return trouble == ""
