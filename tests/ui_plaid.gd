extends SceneTree
## Prüft das Karo des Vogts am fertigen Bild: Bei jeder ganzzahligen Vergrößerung sind alle Felder und Linien gleich groß,
## und das Muster bleibt am Bildschirm stehen, während die Figur sich bewegt. Braucht ein Bild, also Bildschirm oder Xvfb.
## Aufruf: xvfb-run godot --path . --resolution 1920x1080 --script res://tests/ui_plaid.gd

const Art := preload("res://ui/art.gd")
const Amount := preload("res://ui/amount.gd")

const PLACES: Array[Vector2i] = [Vector2i(0, 0), Vector2i(3, 0), Vector2i(7, 2)]
## Zusätzliche Lage: links oben aus dem Bild geschobene Karten ergeben negative Zahlen.
const AWAY: Array[Vector2i] = [Vector2i(0, 0), Vector2i(-53, -38)]

var _bad: int = 0


func _initialize() -> void:
	_go()


func _go() -> void:
	# Ein Stück Stoff nur aus den beiden Merkfarben. Jeder Bildpunkt lässt sich so ausrechnen.
	var cloth: Dictionary = Art.entry("vogt_warten")["plaid"]
	var img := Image.create(40, 30, false, Image.FORMAT_RGBA8)
	img.fill(Color(cloth["mark_light"]))
	img.fill_rect(Rect2i(20, 0, 20, 30), Color(cloth["mark_shade"]))
	var texture := ImageTexture.create_from_image(img)
	var holder := Node2D.new()
	holder.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	root.add_child(holder)
	holder.add_child(Amount.new(-600, Color.WHITE, Vector2(200, 100), 1)) # nur damit sein Shader übersetzt wird
	for gap: int in [9, 7]:
		for zoom: int in range(1, 9):
			for place: Vector2i in PLACES:
				# scene: Bühne steht, Figur bewegt sich in ihr. map: die ganze Welt ist verschoben, auch um krumme Bildschirmpunkte.
				for origin: Vector2i in [Vector2i(0, 0), Vector2i(3 * zoom + zoom / 2, 5 * zoom + zoom / 3)]:
					var away: Vector2i = AWAY[place.x % 2]
					var s := Sprite2D.new()
					s.texture = texture
					s.centered = false
					s.position = Vector2(place)
					s.material = Art.plaid("vogt_warten")
					s.material.set_shader_parameter("line_gap", gap)
					var shift := Vector2i((Vector2(origin) / zoom + Vector2(place)).floor()) + away
					s.material.set_shader_parameter("shift", shift)
					holder.scale = Vector2.ONE * zoom
					holder.position = Vector2(origin)
					holder.add_child(s)
					await process_frame
					await RenderingServer.frame_post_draw
					_check(root.get_texture().get_image(), cloth, gap, zoom, origin + place * zoom, shift)
					s.free()
	print("BESTANDEN" if _bad == 0 else "FEHLGESCHLAGEN: %d falsche Bildpunkte" % _bad)
	quit(0 if _bad == 0 else 1)


func _check(got: Image, cloth: Dictionary, gap: int, zoom: int, at: Vector2i, shift: Vector2i) -> void:
	var lines: Dictionary = cloth["lines"]
	var wrong: int = 0
	for y: int in mini(30 * zoom, got.get_height() - at.y):
		for x: int in mini(40 * zoom, got.get_width() - at.x):
			var pixel: Vector2i = Vector2i(x / zoom, y / zoom) + shift
			var side: String = "light" if x / zoom < 20 else "shade"
			var on_line: bool = posmod(pixel.x - int(lines["at"][0]), gap) < int(lines["width"]) or posmod(pixel.y - int(lines["at"][1]), gap) < int(lines["width"])
			var kind: int = posmod(pixel.x / int(cloth["field"]), 2) + posmod(pixel.y / int(cloth["field"]), 2)
			var want := Color(lines[side] if on_line else cloth[side][kind])
			if not got.get_pixel(at.x + x, at.y + y).is_equal_approx(want):
				wrong += 1
	if wrong > 0:
		_bad += wrong
		print("Vergrößerung %d, Abstand %d, Stelle %s, Lage %s: %d falsche Bildpunkte" % [zoom, gap, at, shift, wrong])
