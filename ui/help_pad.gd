extends Control
## Bild des Controllers für die Hilfe. Jede Taste sitzt dort, wo sie auch in der Hand liegt; was sie tut, steht im Text darunter.

const Pen := preload("res://ui/pen.gd")

const SIZE := Vector2i(124, 76)
## [Mitte x, Mitte y, Radius] der runden Teile des Gehäuses, dazwischen ein Rechteck.
const ROUND: Array = [[32, 42, 21], [92, 42, 21], [22, 60, 14], [102, 60, 14]]
const MIDDLE := Rect2i(32, 22, 60, 34)
const KEYS: Array = [["ui_taste_lt", 24, 0], ["ui_taste_rt", 85, 0], ["ui_taste_lb", 24, 11], ["ui_taste_rb", 85, 11], ["ui_taste_y", 88, 23], ["ui_taste_x", 76, 35], ["ui_taste_b", 100, 35], ["ui_taste_a", 88, 47],
	["ui_taste_kreuz", 42, 46], ["ui_taste_menue", 62, 27]]
const STICKS: Array = [[27, 38], [73, 56]]

static var _body: ImageTexture


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	custom_minimum_size = Vector2(SIZE) * _unit()


## Gerade Zahl Bildschirmpixel je Punkt, wie auf dem Hof.
func _unit() -> float:
	var factor: float = get_window().content_scale_factor
	return maxf(2, floorf(factor * 1.5 + 0.01) * 2) / factor


static func _inside(x: int, y: int) -> bool:
	return MIDDLE.has_point(Vector2i(x, y)) or ROUND.any(func(c: Array) -> bool: return (x - c[0]) * (x - c[0]) + (y - c[1]) * (y - c[1]) < c[2] * c[2])


static func _picture() -> ImageTexture:
	if _body == null:
		var img := Image.create(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
		for y: int in SIZE.y:
			for x: int in SIZE.x:
				if _inside(x, y):
					var edge: bool = not (_inside(x - 1, y) and _inside(x + 1, y) and _inside(x, y - 1) and _inside(x, y + 1))
					img.set_pixel(x, y, Pen.INK if edge else Color("#a87144") if not _inside(x, y - 2) else Pen.DARK if not _inside(x, y + 3) else Pen.BROWN)
		_body = ImageTexture.create_from_image(img)
	return _body


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0, Vector2.ONE * _unit())
	var pen := Pen.new(self)
	draw_texture(_picture(), Vector2.ZERO)
	for s: Array in STICKS:
		for ring: Array in [[7, Pen.INK], [6, Pen.SLATE], [4, Pen.INK], [3, Color("#6b6b86")]]:
			for y: int in range(-ring[0], ring[0] + 1):
				var half: int = int(sqrt(ring[0] * ring[0] - y * y + 0.5))
				pen.fill(s[0] - half, s[1] + y, 2 * half + 1, 1, ring[1])
	for k: Array in KEYS:
		pen.art(k[0], k[1], k[2])
