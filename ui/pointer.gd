extends RefCounted
## Der Mauszeiger: eine Mistgabel, über Anklickbarem mit Heu. Godot vergrößert ihn nicht mit dem Spiel, deshalb setzt ihn
## main.gd bei jeder Fenstergröße neu. Der Textstrich in Eingabefeldern bleibt der des Systems.

const Art := preload("res://ui/art.gd")
const Sheet := preload("res://ui/sheet.gd")

## Welches Bild zu welcher Form gehört. Der normale kommt zuletzt: Unter Wayland zeigt Godot sofort, was zuletzt gesetzt wurde.
const SHAPES: Dictionary = {Input.CURSOR_POINTING_HAND: 1, Input.CURSOR_ARROW: 0}

## Bildschirmpixel je Punkt, mit denen der Zeiger gerade gesetzt ist.
static var zoom: int = 0


static func fit(window: Vector2i) -> void:
	if zoom == Sheet.zoom_for(window):
		return
	zoom = Sheet.zoom_for(window)
	for shape: Input.CursorShape in SHAPES:
		Input.set_custom_mouse_cursor(picture(SHAPES[shape], zoom), shape, Art.vec(Art.entry("zeiger")["anchor"]) * zoom)


static func picture(number: int, factor: int) -> Image:
	var img: Image = Art.image(Art.entry("zeiger")["files"][number])
	img.resize(img.get_width() * factor, img.get_height() * factor, Image.INTERPOLATE_NEAREST)
	return img


## Jeder Knopf, der ins Spiel kommt, zeigt die Gabel mit Heu. Gesperrte haben einen Grund (reason) und bleiben ohne.
static func mark(node: Node) -> void:
	if node is Button and str(node.get_meta("reason", "")) == "":
		node.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
