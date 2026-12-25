extends "res://tests/case.gd"


## Vergleichswerte aus einer getrennt geschriebenen Fassung in Python, siehe docs/zufall.md.
func test_known_values() -> void:
	var known: Dictionary = {
		1: [2012149540, 1872316204, 1707632675, 1779833415, 2026416846],
		42: [1264412219, 1947509147, 3919439299, 1251167922, 656401615],
		-1: [3339006752, 3678934910, 3081961671, 2370706465, 17438958],
		123456789012345: [775307637, 940123563, 1627027731, 349040495, 268021412],
	}
	for start: int in known:
		var r: Array = Rng.seeded(start)
		for want: int in known[start]:
			same(Rng.next(r), want, "Startwert %d" % start)


func test_known_rolls() -> void:
	var r: Array = Rng.seeded(42)
	for i: int in 5:
		Rng.next(r)
	r = Rng.seeded(42)
	for want: int in [19, 47, 99, 22, 15, 53, 3, 44, 11, 26, 66, 66]:
		same(Rng.roll(r, 100), want, "Wurf bis 100")


func test_even_spread() -> void:
	var r: Array = Rng.seeded(7)
	var hits: Array = [0, 0, 0, 0, 0, 0]
	for i: int in 60000:
		hits[Rng.between(r, 1, 6) - 1] += 1
	for i: int in 6:
		ok(absi(hits[i] - 10000) < 400, "Augenzahl %d kam %d mal" % [i + 1, hits[i]])
