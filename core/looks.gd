extends RefCounted
## Hut, Haare, Bart und Haarfarbe der Hofleute. Nur zum Ansehen: Keine Regel und kein Computerhof fragt danach.
## look: {hat, hair, beard, hair_color}, die Kennungen heißen wie die Bilder (kopf_<Kennung> in assets/graphics_lehnszeit.json).
## hat und beard "" = ohne. hair ist nie leer, die Gestalten sind darunter kahl. hair_color "" = wie die Gestalt gezeichnet ist,
## beim Bauern also braunes Haar und weißer Bart. Sonst hat der Bart die Farbe des Haars.

const Family := preload("res://core/family.gd")

const PARTS: Array[String] = ["hat", "hair", "beard", "hair_color"]
const HAIR_COLORS: Array[String] = ["", "braun", "blond", "rot", "schwarz", "grau", "weiss"]
const _BAUER: Dictionary = {"hat": "strohhut", "hair": "haarkranz", "beard": "vollbart", "hair_color": ""}
const _JUNGBAUER: Dictionary = {"hat": "strohhut", "hair": "kurz", "beard": "", "hair_color": ""}
const _BAEUERIN: Dictionary = {"hat": "haube", "hair": "schlicht", "beard": "", "hair_color": ""}
const _OMA: Dictionary = {"hat": "kopftuch", "hair": "schlicht", "beard": "", "hair_color": ""}
## Wie jede Gestalt aussieht, wenn keiner etwas aussucht. Die Nummern stehen bei FIGURE_IS_FEMALE in family.gd.
const USUAL: Array[Dictionary] = [_BAUER, _BAEUERIN, _BAUER, _OMA, _BAEUERIN, _OMA, _JUNGBAUER, _JUNGBAUER]


## Was zu einer Gestalt passt. Bei den Haaren steht die eigene Frisur vorn.
static func choices(figure: int, part: String) -> Array:
	var female: bool = Family.FIGURE_IS_FEMALE[figure]
	match part:
		"hat":
			return ["", "haube", "kopftuch", "sonnenhut"] if female else ["", "strohhut", "filzhut", "zipfelmuetze"]
		"hair":
			return [USUAL[figure]["hair"]] + (["dutt", "zoepfe", "locken"] if female else ["scheitel", "wuschelkopf", "zopf"])
		"beard":
			return [""] if female else ["", "vollbart", "schnauzer"]
	return HAIR_COLORS


static func fits(figure: int, look: Variant) -> bool:
	return typeof(look) == TYPE_DICTIONARY and (look as Dictionary).size() == PARTS.size() \
		and PARTS.all(func(part: String) -> bool: return choices(figure, part).has(look.get(part)))


## Das Aussehen nach einem Wechsel der Gestalt. Was keiner angefasst hat oder was nicht passt, wird das Eigene der neuen Gestalt.
static func moved(from: int, to: int, look: Dictionary) -> Dictionary:
	var out: Dictionary = USUAL[to].duplicate()
	for part: String in PARTS:
		if look[part] != USUAL[from][part] and choices(to, part).has(look[part]):
			out[part] = look[part]
	return out
