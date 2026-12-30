extends "res://tests/case.gd"
## Der Mauszeiger wächst ganzzahlig mit dem Fenster und bleibt klein genug für jedes Betriebssystem.

const Art := preload("res://ui/art.gd")
const Pointer := preload("res://ui/pointer.gd")


func test_size_follows_the_window() -> void:
	for want: Array in [[Vector2i(1024, 576), 32], [Vector2i(1280, 720), 32], [Vector2i(1920, 1080), 64], [Vector2i(2560, 1440), 64], [Vector2i(3840, 2118), 64], [Vector2i(3840, 2160), 128], [Vector2i(7680, 4320), 128]]:
		Pointer.zoom = 0
		Pointer.fit(want[0])
		for number: int in 2:
			var img: Image = Pointer.picture(number, Pointer.zoom)
			same(img.get_size(), Vector2i(want[1], want[1]), "Zeiger %d bei %s" % [number, want[0]])
			ok(img.get_width() <= 128, "über 128 Punkte rät Godot ab")


## Klickpunkt und Zinkenspitze liegen in beiden Bildern gleich, sonst springt der Zeiger über einem Knopf.
func test_tip_stays_when_the_hay_comes() -> void:
	var at := Vector2i(Art.vec(Art.entry("zeiger")["anchor"]))
	var bare: Image = Pointer.picture(0, 1)
	var hay: Image = Pointer.picture(1, 1)
	same(at, Vector2i(1, 1), "Klickpunkt")
	for y: int in 3:
		for x: int in 3:
			same(hay.get_pixel(x, y), bare.get_pixel(x, y), "Punkt %d, %d" % [x, y])
	ok(bare.get_pixelv(at).a == 1.0, "der Klickpunkt ist gezeichnet")
	ok(bare.get_data() != hay.get_data(), "zwei verschiedene Bilder")
	same(Pointer.picture(0, 4).get_pixel(7, 7), bare.get_pixelv(at), "vergrößert ohne Weichzeichnen")


## Gesperrte Knöpfe nennen einen Grund und bekommen kein Heu, alles andere als ein Knopf auch nicht.
func test_only_open_buttons_get_hay() -> void:
	for want: Array in [[Button.new(), "", Control.CURSOR_POINTING_HAND], [Button.new(), "Zu wenig Geld", Control.CURSOR_ARROW], [Label.new(), "", Control.CURSOR_ARROW]]:
		var c: Control = want[0]
		c.set_meta("reason", want[1])
		Pointer.mark(c)
		same(int(c.mouse_default_cursor_shape), int(want[2]), "%s, Grund „%s“" % [c.get_class(), want[1]])
		c.free()
