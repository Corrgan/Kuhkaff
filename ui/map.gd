extends Control
## Karte eines Orts hinter der Bedienung. Verschieben: ziehen, WASD, rechter Stick. Zoom nur ganzzahlig (map.json: zoom), damit kein Pixel krumm wird.
## Was wo steht, kommt aus assets/map.json, wie es aussieht, aus den Tabellen in assets/ (siehe art.gd).

const Art := preload("res://ui/art.gd")

const PAN_SPEED: float = 700.0
## Umriss am gewählten Gebäude: erst die äußere, dann die innere Linie.
const OUTLINE: Array[String] = ["#eac25a", "#fff7de"]

## Geklickt oder überfahren, mit der Rolle aus map.json. "" = nichts Auswählbares.
signal picked(role: String)
signal pointed(role: String)

var zoom: int = 4
var center: Vector2
var plan: Dictionary
var _world: Node2D
var _shadows: CanvasGroup
var _things: Node2D
var _fields: Node2D
var _own: Array[Node] = []
## Boden und alles, was immer da steht. Wechselt nur mit der Jahreszeit.
var _stock: Array[Node] = []
var _season: int = -1
var _sky: Sprite2D
var _weather: String = ""
var _moving: Array = []
## Stoffe, deren Karo am Bildschirm feststeht.
var _plaids: Array[ShaderMaterial] = []
var _spots: Array = []
## Rollen, die gerade auswählbar sind.
var roles: Array = []
## Stellen, die für eine andere gelten: {"side2": "side1"}. Klick und Überfahren wirken dort wie drüben.
var alias: Dictionary = {}
var _hover: String = ""
var _marked: String = ""
var _outline: Array[Node] = []
static var _lines: Dictionary = {}
var _dragged: float = 0.0
var _pad_pan: Vector2
var _goal: Vector2 = Vector2.INF


func _init(file: String = "res://assets/map.json") -> void:
	plan = JSON.parse_string(FileAccess.get_file_as_string(file))
	zoom = int(plan["start_zoom"])
	center = Art.vec(plan["home"])
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var back := ColorRect.new()
	back.color = Color(plan["background"])
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_world = Node2D.new()
	_world.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_world)
	_fields = Node2D.new()
	_world.add_child(_fields)
	# Alle Schatten in einer Gruppe, sonst würden sie doppelt dunkel, wo sie sich treffen.
	_shadows = CanvasGroup.new()
	_shadows.self_modulate = Color(1, 1, 1, 0.3)
	_world.add_child(_shadows)
	_things = Node2D.new()
	_things.y_sort_enabled = true
	_world.add_child(_things)
	_sky = Sprite2D.new()
	_sky.centered = false
	_sky.region_enabled = true
	_sky.region_rect = Rect2(Vector2.ZERO, Art.vec(plan["size"]))
	_sky.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_sky.visible = false
	_world.add_child(_sky)
	_dress(0)


func _sprite(art: String, at: Vector2) -> Sprite2D:
	var e: Dictionary = Art.entry(art)
	var s := Sprite2D.new()
	s.texture = Art.frame(art)
	s.centered = false
	s.offset = -Art.vec(e["anchor"])
	s.scale = Vector2.ONE * int(e["scale"])
	s.position = at
	return s


## Stellt Boden, Häuser, Bäume und Tiere für eine Jahreszeit hin.
func _dress(season: int) -> void:
	if season == _season:
		return
	_season = season
	_clear(_stock)
	var ground: Sprite2D = _sprite(Art.look(plan["ground"], season), Vector2.ZERO)
	_world.add_child(ground)
	_world.move_child(ground, 0)
	_stock.append(ground)
	_stock.append_array(_hang_parts(ground, Art.look(plan["ground"], season)))
	for t: Dictionary in plan["things"]:
		if not t.has("in") or (t["in"] as Array).has(float(season)):
			_stock.append_array(_place(t["art"], Art.vec(t["at"]), t.get("role", "")))


func _set_weather(id: String) -> void:
	if id == _weather:
		return
	_weather = id
	_moving = _moving.filter(func(m: Array) -> bool: return m[0] != _sky)
	_sky.visible = (plan["weather"] as Dictionary).has(id)
	if _sky.visible:
		_sky.texture = Art.frame(plan["weather"][id])
		_animate(_sky, plan["weather"][id])


func _clear(nodes: Array[Node]) -> void:
	_moving = _moving.filter(func(m: Array) -> bool: return not nodes.has(m[0]))
	_spots = _spots.filter(func(s: Dictionary) -> bool: return not nodes.has(s["node"]))
	_plaids = _plaids.filter(func(m: ShaderMaterial) -> bool: return not nodes.any(func(n: Node) -> bool: return n is Sprite2D and n.material == m))
	for n: Node in nodes:
		n.queue_free()
	nodes.clear()
	_hover = ""


func _place(name: String, at: Vector2, role: String = "") -> Array[Node]:
	var art: String = Art.look(name, _season)
	if art == "":
		return []
	var e: Dictionary = Art.entry(art)
	var s: Sprite2D = _sprite(art, at)
	_things.add_child(s)
	s.set_meta("art", art)
	var made: Array[Node] = [s]
	if e.has("shadow"):
		var dark := Sprite2D.new()
		dark.texture = Art.shadow(art)
		dark.centered = false
		dark.offset = Art.vec(e["shadow_offset"]) - Art.vec(e["anchor"])
		dark.scale = s.scale
		dark.position = at
		_shadows.add_child(dark)
		made.append(dark)
	if e.has("plaid"):
		s.material = Art.plaid(art)
		s.material.set_meta("at", at)
		_plaids.append(s.material)
	_animate(s, art)
	made.append_array(_hang_parts(s, art))
	if role != "":
		_spots.append({"node": s, "role": role})
	return made


## Bewegte Teile hängen am Bild und liegen über ihm.
func _hang_parts(s: Sprite2D, art: String) -> Array[Node]:
	var made: Array[Node] = []
	for part: Dictionary in Art.entry(art).get("parts", []):
		var p: Sprite2D = _sprite(part["art"], Art.vec(part["at"]))
		s.add_child(p)
		_animate(p, part["art"])
		made.append(p)
	return made


func _animate(s: Sprite2D, art: String) -> void:
	if Art.entry(art).has("moves"):
		_moving.append([s, art, randi() % 4000])


## Zeigt eigenes Land und Vieh und die Leute der Nachbarhöfe.
func show_view(v: Dictionary) -> void:
	_clear(_own)
	_dress(v["season"])
	_set_weather(v["weather"])
	var me: Dictionary = v["me"]
	# Die Kühe vom Viehmarkt stehen da, wo der Ort Platz für sie nennt.
	var herd: Array = plan.get("herd", [])
	var here: Array = (v["offers"] as Array).filter(func(o: Dictionary) -> bool: return int(o["owner"]) < 0)
	for i: int in mini(here.size(), herd.size()):
		_own.append_array(_place(Art.cow(here[i], plan["herd_poses"][i]), Art.vec(herd[i]), "market"))
	if not plan.has("cows"):
		mark(_marked)
		return
	for i: int in mini(me["fields"].size(), plan["fields"].size()):
		_ground(field_art(me["fields"][i], v["season"]), Art.vec(plan["fields"][i]), "fields")
	for i: int in mini(me["meadows"].size(), plan["meadows"].size()):
		_ground(meadow_art(me["meadows"][i], v["season"]), Art.vec(plan["meadows"][i]), "meadows")
	for i: int in mini(me["cows"].size(), plan["cows"].size()):
		_own.append_array(_place(Art.cow(me["cows"][i], plan["cow_poses"][i]), Art.vec(plan["cows"][i]), "cows"))
	_show_sidelines(v)
	var slot: int = 0
	for i: int in (v["farms"] as Array).size():
		var farm: Dictionary = v["farms"][i]
		var key: String = "home"
		if i != int(v["farm"]):
			key = "farm:%d" % slot
			slot += 1
		if farm["alive"]:
			_own.append_array(_place(Art.farmer(farm["shirt"], farm["shirt_check"]), Art.vec(plan["figures"][key]), "people" if key == "home" else key))
	mark(_marked)


## Die drei Plätze fürs Nebenbei: abgesteckt, solange sie frei sind.
func _show_sidelines(v: Dictionary) -> void:
	var places: Array = plan.get("sidelines", [])
	for i: int in places.size():
		var art: String = "ui_side_frei"
		for offer: Dictionary in v["me"]["sidelines"]["offers"]:
			if int(offer["place"]) == i + 1:
				art = "ui_side_" + picture_of(str(offer["id"]))
				# Früchte hängen erst an den ausgewachsenen Bäumen, und das im Herbst.
				if offer["id"] == "orchard" and int(offer["ripe_in"]) == 0 and int(v["season"]) == 2:
					art += "_reif"
		_own.append_array(_place(art, Art.vec(places[i]), "side%d" % i))


## Wie eine Sache des Nebenbei bei den Bildern heißt.
static func picture_of(id: String) -> String:
	return {"henhouse": "huehnerstall", "garden": "gemuesegarten", "beehives": "bienenkoerbe", "geese": "gaense", "orchard": "obstwiese", "spinning": "spinnrad"}[id]


func _ground(name: String, at: Vector2, role: String) -> void:
	var art: String = Art.look(name, _season)
	var s: Sprite2D = _sprite(art, at)
	s.set_meta("art", art)
	_fields.add_child(s)
	_own.append(s)
	_spots.append({"node": s, "role": role})


static func meadow_art(meadow: Dictionary, season: int) -> String:
	return "wiese_gemaeht" if meadow["mowed"] or season >= 2 else "wiese"


static func field_art(field: Dictionary, season: int) -> String:
	if field["crop"] == "":
		return "feld_brache"
	if field["harvested"]:
		return "feld_stoppel"
	var crop: String = "feld_hafer" if field["crop"] == "oats" else "feld_roggen"
	if season == 1:
		return crop + "_reif"
	return "feld_gesaet" if field["crop"] == "oats" or season == 2 else crop


# --- Auswahl ----------------------------------------------------------------------------------------

## Etwas, das in Kartenpunkten über allem steht, etwa eine aufsteigende Münze.
func lift(node: Node2D) -> void:
	_world.add_child(node)


## Häuser und Land einer Rolle, ohne Vieh und Leute: Die laufen nur mit, damit man sie anklicken kann.
func _marks(role: String) -> Array:
	return _spots.filter(func(s: Dictionary) -> bool: return s["role"] == role and (s["node"].get_parent() == _fields or _stock.has(s["node"]) or str(s["role"]).begins_with("side"))).map(func(s: Dictionary) -> Sprite2D: return s["node"])


static func _box(s: Sprite2D) -> Rect2:
	return Rect2(s.position + s.offset * s.scale, s.texture.get_size() * s.scale)


## Platz eines Gebäudes auf der Karte in Kartenpunkten. Bei mehreren zählt das erste, bei Land alles zusammen.
func place_of(role: String) -> Rect2:
	var nodes: Array = _marks(role)
	if nodes.is_empty():
		return Rect2()
	var out: Rect2 = _box(nodes[0])
	if nodes[0].get_parent() == _fields:
		for s: Sprite2D in nodes:
			out = out.merge(_box(s))
	return out


## Zieht eine helle Linie um das Gewählte. Sie liegt hinter dem Bild, was davor steht, verdeckt sie also.
func mark(role: String) -> void:
	_marked = role
	for n: Node in _outline:
		if is_instance_valid(n):
			n.queue_free()
	_outline.clear()
	var nodes: Array = _marks(role)
	if nodes.is_empty():
		return
	var line := Sprite2D.new()
	line.centered = false
	_outline.append(line)
	if nodes[0].get_parent() == _fields:
		var all: Rect2 = place_of(role)
		var mask := Image.create(int(all.size.x) + 4, int(all.size.y) + 4, false, Image.FORMAT_RGBA8)
		for s: Sprite2D in nodes:
			var img: Image = s.texture.get_image()
			mask.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(_box(s).position - all.position) + Vector2i(2, 2))
		line.texture = _line_around(mask)
		line.position = all.position - Vector2(2, 2)
		_fields.add_child(line)
		_fields.move_child(line, 0)
		return
	var house: Sprite2D = nodes[0]
	var art: String = house.get_meta("art")
	if not _lines.has(art):
		var img: Image = house.texture.get_image()
		var mask := Image.create(img.get_width() + 4, img.get_height() + 4, false, Image.FORMAT_RGBA8)
		mask.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(2, 2))
		_lines[art] = _line_around(mask)
	line.texture = _lines[art]
	line.offset = house.offset - Vector2(2, 2)
	line.show_behind_parent = true
	house.add_child(line)


static func _line_around(mask: Image) -> ImageTexture:
	var size_: Vector2i = mask.get_size()
	var out := Image.create(size_.x, size_.y, false, Image.FORMAT_RGBA8)
	for ring: int in [2, 1]:
		var color := Image.create(size_.x, size_.y, false, Image.FORMAT_RGBA8)
		color.fill(Color(OUTLINE[2 - ring]))
		for y: int in range(-ring, ring + 1):
			for x: int in range(-ring, ring + 1):
				if absi(x) + absi(y) <= ring:
					out.blit_rect_mask(color, mask, Rect2i(Vector2i.ZERO, size_), Vector2i(x, y))
	return ImageTexture.create_from_image(out)


# --- Ausschnitt -------------------------------------------------------------------------------------

func _factor() -> float:
	return get_window().content_scale_factor


func _middle() -> Vector2:
	return size / 2


## Der kleinste Zoom, bei dem die Karte das Fenster noch ganz füllt. Weiter weg wäre rundherum nichts.
func min_zoom() -> int:
	var screen: Vector2 = get_window().size
	var whole: Vector2 = Art.vec(plan["size"])
	for z: float in plan["zoom"]:
		if whole.x * z >= screen.x and whole.y * z >= screen.y:
			return int(z)
	return int(plan["zoom"][-1])


## Die Stufen, die in diesem Fenster gehen.
func levels_now() -> Array:
	var least: int = min_zoom()
	return plan["zoom"].map(func(z: float) -> int: return int(z)).filter(func(z: int) -> bool: return z >= least)


func set_zoom(level: int, around: Vector2 = Vector2.INF) -> void:
	var levels: Array = levels_now()
	if not levels.has(level):
		return
	if around != Vector2.INF:
		var point: Vector2 = to_map(around)
		center = point + (center - point) * zoom / level
	zoom = level
	_clamp()


func step_zoom(direction: int, around: Vector2 = Vector2.INF) -> void:
	var levels: Array = levels_now()
	set_zoom(levels[clampi(maxi(0, levels.find(zoom)) + signi(direction), 0, levels.size() - 1)], around)


func next_zoom() -> void:
	var levels: Array = levels_now()
	set_zoom(levels[(levels.find(zoom) + 1) % levels.size()])


## Gleitet mit der Bildmitte zu einem Punkt der Karte.
func glide(to: Vector2) -> void:
	_goal = to


## Sofort dorthin, ohne Fahrt.
func jump(to: Vector2) -> void:
	_goal = Vector2.INF
	center = to
	_clamp()


func pan(by: Vector2) -> void:
	_goal = Vector2.INF
	center += by * _factor() / zoom
	_clamp()


## Das Bild bleibt auf der Karte, solange die Karte groß genug ist.
func _clamp() -> void:
	zoom = maxi(zoom, min_zoom())
	var free: Vector2 = size * _factor() / zoom
	var whole: Vector2 = Art.vec(plan["size"])
	for axis: int in 2:
		var half: float = free[axis] / 2
		center[axis] = whole[axis] / 2 if half * 2 >= whole[axis] else clampf(center[axis], half, whole[axis] - half)


func to_screen(at: Vector2) -> Vector2:
	return _world.position + at * _world.scale


func to_map(at: Vector2) -> Vector2:
	return (at - _world.position) / _world.scale


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	var way: Vector2 = _pad_pan
	if get_viewport().gui_get_focus_owner() is not LineEdit and mouse_behavior_recursive != Control.MOUSE_BEHAVIOR_DISABLED:
		way += Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)), float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if way != Vector2.ZERO:
		pan(way * PAN_SPEED * delta)
	if _goal != Vector2.INF:
		var from: Vector2 = center
		center = _goal
		_clamp()
		# Endet genau am Ziel, egal wie schnell der Rechner Bilder zeigt.
		if from.distance_to(center) < 0.5:
			_goal = Vector2.INF
		else:
			center = from.lerp(center, minf(1.0, delta * 9.0))
	_clamp()
	var f: float = _factor()
	_world.scale = Vector2.ONE * zoom / f
	_world.position = ((_middle() - center * _world.scale) * f).round() / f
	# In ganzen Kartenpixeln, sonst wären die Linien je nach Zoom verschieden dick.
	for cloth: ShaderMaterial in _plaids:
		cloth.set_shader_parameter("shift", plaid_shift(cloth.get_meta("at")))
	var now: int = Time.get_ticks_msec()
	for m: Array in _moving:
		m[0].texture = Art.frame(m[1], Art.frame_at(m[1], "idle", now + int(m[2])))


func plaid_shift(at: Vector2) -> Vector2i:
	return Vector2i(((_world.position * _factor() / zoom) + at).floor())


# --- Eingaben ---------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
			step_zoom(1, event.position)
		elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			step_zoom(-1, event.position)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_dragged = 0.0
			elif _dragged < 6.0:
				_point_at(event.position)
				picked.emit(_hover)
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_dragged += event.relative.length()
			pan(-event.relative)
		_point_at(event.position)


func _unhandled_input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_PLUS, KEY_KP_ADD, KEY_EQUAL]:
			step_zoom(1)
		elif event.keycode in [KEY_MINUS, KEY_KP_SUBTRACT]:
			step_zoom(-1)
	elif event is InputEventJoypadMotion:
		var value: float = event.axis_value if absf(event.axis_value) > 0.25 else 0.0
		match event.axis:
			JOY_AXIS_RIGHT_X:
				_pad_pan.x = value
			JOY_AXIS_RIGHT_Y:
				_pad_pan.y = value


## Welche auswählbare Rolle an dieser Stelle zu sehen ist. "" = keine.
func role_at(at: Vector2) -> String:
	var best: Dictionary = {}
	for s: Dictionary in _spots:
		# Bei wenigen Höfen steht manches Haus leer.
		if not roles.has(s["role"]) and not alias.has(s["role"]):
			continue
		var node: Sprite2D = s["node"]
		if node.is_pixel_opaque(node.to_local(get_global_transform() * at)):
			# Stehendes liegt über Feldern, weiter vorn über weiter hinten.
			if best.is_empty() or best["node"].get_parent() == _fields or (node.get_parent() != _fields and node.position.y > best["node"].position.y):
				best = s
	return "" if best.is_empty() else alias.get(best["role"], best["role"])


func _point_at(at: Vector2) -> void:
	var role: String = role_at(at)
	if role != _hover:
		_hover = role
		if role != "":
			pointed.emit(role)


## Für die Fehlersuche: Kachel und Baustein unter dem Zeiger.
func under_pointer() -> Dictionary:
	var at: Vector2 = to_map(get_local_mouse_position())
	var art: String = ""
	for s: Node in _fields.get_children() + _things.get_children():
		var sprite := s as Sprite2D
		if sprite != null and sprite.is_pixel_opaque(sprite.to_local(get_global_mouse_position())):
			art = sprite.get_meta("art", "")
	return {"tile": Vector2i(floori(at.x / 32 + at.y / 16), floori(at.y / 16 - at.x / 32)), "art": art}


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_hover = ""
	elif what == NOTIFICATION_RESIZED and _world != null:
		_clamp()
