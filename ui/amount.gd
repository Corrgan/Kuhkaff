extends Node2D
## Ein Betrag mit Münze, der von einem Startpunkt aufsteigt und vergeht: „-50“ oder „+50“.
## Weg, Dauer und Glanz stehen beim Bild der Münze. Alle Maße in Bildpixeln des Elternknotens, vergrößert wird nur dort.

const Art := preload("res://ui/art.gd")
const Look := preload("res://ui/look.gd")
const Texts := preload("res://io/texts.gd")
const Fade := preload("res://ui/amount.gdshader")

const COIN: String = "muenze"
const FADES: int = 3

## In Pfennig, Ausgaben negativ.
var money: int
var _from: Vector2
var _start: int
var _coin := Sprite2D.new()
var _cloths: Array[ShaderMaterial] = []


## at: Mitte und Zeile, über der es losgeht. zoom: Vergrößerung des Elternknotens, damit die Schrift scharf bleibt.
## between: linke und rechte Grenze, wo etwas im Weg hängt.
func _init(amount: int, color: Color, at: Vector2, zoom: int, between: Vector2 = Vector2(-INF, INF)) -> void:
	money = amount
	_start = Time.get_ticks_msec()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var size: Vector2 = Art.vec(Art.entry(COIN)["size"])
	var l: Label = Look.label(text_of(amount), 12 * zoom, color, "bold")
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_color_override("font_outline_color", Look.INK)
	l.add_theme_constant_override("outline_size", 2 * zoom)
	l.scale = Vector2.ONE / zoom
	# Selbst gemessen, denn außerhalb des Baums kennt das Schild seine Größe noch nicht.
	var need: Vector2 = Art.font("bold").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12 * zoom).ceil()
	l.size = need
	l.position.y = roundf((size.y - need.y / zoom) / 2)
	l.material = _cloth(zoom)
	add_child(l)
	var text_wide: float = ceilf(need.x / zoom) + 2
	_coin.centered = false
	_coin.position.x = text_wide
	_coin.material = _cloth(1)
	add_child(_coin)
	var wide: float = text_wide + size.x
	_from = Vector2(maxf(minf(at.x - roundf(wide / 2), between.y - wide), between.x), at.y - size.y - 1)
	_process(0)


func _cloth(unit: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = Fade
	m.set_shader_parameter("unit", float(unit))
	_cloths.append(m)
	return m


## Kurz und genau: ganze Groschen als bloße Zahl, sonst mit Pfennigen. Auch „-0“ kommt vor.
static func text_of(amount: int) -> String:
	var p: int = absi(amount)
	return ("+" if amount > 0 else "-") + (str(p / 12) if p % 12 == 0 else Texts.say("UI_AMOUNT_BOTH" if p > 12 else "UI_AMOUNT_PFENNIG", {"g": p / 12, "p": p % 12}))


func _process(_delta: float) -> void:
	var e: Dictionary = Art.entry(COIN)
	var frames: Array = e["moves"]["rise"]["frames"]
	var k: int = (Time.get_ticks_msec() - _start) * int(e["moves"]["rise"]["fps"]) / 1000
	if k >= frames.size():
		queue_free()
		return
	# Zuerst zügig, oben langsam, immer um ganze Bildpixel.
	var rest: float = 1.0 - float(k) / (frames.size() - 1)
	position = _from - Vector2(0, roundf(int(e["rise"]) * (1.0 - rest * rest)))
	_coin.texture = Art.frame(COIN, int(frames[k]))
	for m: ShaderMaterial in _cloths:
		m.set_shader_parameter("fade", maxi(0, k - (frames.size() - 1 - FADES)))
