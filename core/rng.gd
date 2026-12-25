extends RefCounted
## Zufallsgenerator sfc32 (Chris Doty-Humphrey, gemeinfrei), beschrieben in docs/zufall.md.
## Der Zustand ist ein Array aus vier 32-Bit-Zahlen und liegt im Spielstand.
## Godots eigener Generator ist tabu: Sein Verfahren darf sich zwischen Versionen ändern.

const MASK: int = 0xFFFFFFFF
const RANGE: int = 0x100000000


static func seeded(value: int) -> Array:
	var r: Array = [0, value & MASK, (value >> 32) & MASK, 1]
	for i: int in 12:
		next(r)
	return r


static func next(r: Array) -> int:
	var a: int = r[0]
	var b: int = r[1]
	var c: int = r[2]
	var d: int = r[3]
	var t: int = (a + b + d) & MASK
	r[3] = (d + 1) & MASK
	r[0] = b ^ (b >> 9)
	r[1] = (c + (c << 3)) & MASK
	r[2] = ((((c << 21) | (c >> 11)) & MASK) + t) & MASK
	return t


## Gleichverteilt 0 .. n-1; verwirft den schiefen Rest, damit nichts bevorzugt wird.
static func roll(r: Array, n: int) -> int:
	if n <= 1:
		return 0
	var limit: int = RANGE - RANGE % n
	var v: int = next(r)
	while v >= limit:
		v = next(r)
	return v % n


static func between(r: Array, lo: int, hi: int) -> int:
	return lo + roll(r, hi - lo + 1)


static func chance(r: Array, percent: int) -> bool:
	return roll(r, 100) < percent


static func pick(r: Array, items: Array) -> Variant:
	return items[roll(r, items.size())]


## Zieht einen Eintrag nach seinem Feld „weight“.
static func pick_weighted(r: Array, items: Array) -> Dictionary:
	var total: int = 0
	for item: Dictionary in items:
		total += int(item["weight"])
	var v: int = roll(r, total)
	for item: Dictionary in items:
		v -= int(item["weight"])
		if v < 0:
			return item
	return items[-1]


static func shuffle(r: Array, items: Array) -> void:
	for i: int in range(items.size() - 1, 0, -1):
		var j: int = roll(r, i + 1)
		var tmp: Variant = items[i]
		items[i] = items[j]
		items[j] = tmp
