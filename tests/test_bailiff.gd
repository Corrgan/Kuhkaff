extends "res://tests/case.gd"
## Der Vogt zu Martini: Chancen, Einflüsse, Rechnung und was andere davon erfahren.

const Bailiff := preload("res://core/bailiff.gd")
const Chance := preload("res://core/chance.gd")
const BailiffWindow := preload("res://ui/bailiff_window.gd")
const Amount := preload("res://ui/amount.gd")
const Art := preload("res://ui/art.gd")

## Beispiele nur für diese Tests, das Spiel hat noch keine Fähigkeiten.
const SAMPLES: Array = [
	{"id": "silver_tongue", "kind": "talent", "effects": [{"on": "bailiff", "answers": [], "value": 12}]},
	{"id": "red_ears", "kind": "talent", "effects": [{"on": "bailiff", "answers": [], "value": -15}]},
	{"id": "smokehouse", "kind": "perk", "effects": [{"on": "bailiff", "answers": ["ham"], "value": 9}]},
	{"id": "haggling", "kind": "skill", "effects": [{"on": "bailiff", "answers": ["bad_year"], "value": 4}, {"on": "trade", "answers": [], "value": 50}]},
]


func _autumn(start_seed: int = 1, data: Dictionary = epoch()) -> Game:
	var game: Game = new_game(start_seed, 4, "human", data)
	to_season(game, Closing.AUTUMN)
	return game


func _with_samples() -> Dictionary:
	var data: Dictionary = epoch()
	for t: Dictionary in SAMPLES:
		data["traits"][t["id"]] = t
	return data


func _say(game: Game, answer: String) -> Dictionary:
	return {"farm": game.current_farm(), "type": "bailiff", "answer": answer}


func _choice(game: Game, answer: String) -> Dictionary:
	return game.view(game.current_farm())["bailiff"]["choices"].filter(func(c: Dictionary) -> bool: return c["id"] == answer)[0]


func test_one_answer_per_autumn() -> void:
	var game: Game = new_game()
	refuse(game, _say(game, "honest"), "wrong_season")
	same(game.view(0)["bailiff"], {}, "Vor dem Herbst ist kein Vogt da")
	to_season(game, Closing.AUTUMN)
	refuse(game, _say(game, "run_away"), "no_such_answer")
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	var cows: Array = farm["cows"]
	farm["cows"] = []
	refuse(game, _say(game, "hide_cow"), "no_cow_to_hide")
	farm["cows"] = cows
	same(game.legal_moves(game.current_farm()).filter(func(m: Dictionary) -> bool: return m["type"] == "bailiff").size(), 4, "vier Antworten")
	accept(game, _say(game, "ham"))
	refuse(game, _say(game, "honest"), "already_done")


## Gewürfelt wird mit genau der angezeigten Zahl, und zwar erst nach der Antwort.
func test_shown_chance_is_the_rolled_one() -> void:
	var data: Dictionary = epoch()
	var wins: Dictionary = {}
	var hoped: Dictionary = {}
	for start: int in 60:
		var game: Game = _autumn(start + 1, data)
		for i: int in game.state["farms"].size():
			for id: String in data["answers"]:
				if id == "honest":
					continue
				var twin: Game = copy_of(game)
				var percent: int = _choice(twin, id)["percent"]
				var rng: Array = twin.state["rng"].duplicate()
				for k: int in data["answers"].keys().find(id):
					Rng.next(rng)
				var luck: bool = Rng.chance(rng, percent)
				accept(twin, _say(twin, id))
				var caught: bool = twin.state["farms"][twin.current_farm()]["caught"]
				same(caught, not luck, "Ergebnis folgt der angezeigten Chance")
				wins[id] = int(wins.get(id, 0)) + (0 if caught else 1)
				hoped[id] = int(hoped.get(id, 0)) + percent
			end_turns(game, 1)
	for id: String in wins:
		ok(absi(int(wins[id]) * 100 - int(hoped[id])) < 240 * 12, "%s: %d von 240 geschafft, erwartet %d" % [id, wins[id], int(hoped[id]) / 100])


## Wer neu lädt und anders antwortet, bekommt einen anderen Wurf.
func test_answers_do_not_share_their_luck() -> void:
	var data: Dictionary = epoch()
	for id: String in data["answers"]:
		data["answers"][id]["base"] = 50
	data["rules"]["bailiff"]["influences"] = []
	var differ: int = 0
	for start: int in 80:
		var game: Game = _autumn(start + 1, data)
		var got: Array = []
		for id: String in ["bad_year", "hide_cow"]:
			var twin: Game = copy_of(game)
			accept(twin, _say(twin, id))
			got.append(twin.state["farms"][twin.current_farm()]["caught"])
		differ += 1 if got[0] != got[1] else 0
	ok(differ > 20 and differ < 60, "Zwei Antworten gehen unabhängig aus: %d von 80 verschieden" % differ)


func _pay_day(answer: String, caught: bool) -> Array:
	var game: Game = _autumn()
	var i: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][i]
	farm["corvee"] = "work"
	farm["money"] = 5000
	farm["favor"] = 50
	farm["stock"]["rye"] = 50
	game.data["rules"]["bailiff"]["min"] = 0 if caught else 100
	game.data["rules"]["bailiff"]["max"] = 0 if caught else 100
	for c: Dictionary in farm["cows"]:
		c["quirks"] = []
	if answer != "":
		accept(game, _say(game, answer))
	same(farm["money"], 5000 - int(farm["bill_paid"]), "Gleich gezahlt ist, was die Antwort kostet")
	Closing.close_round(game.data, game.state)
	return [5000 - int(farm["money"]), int(farm["favor"]) - 50, game.state["report"], i, game.data]


func test_bill() -> void:
	var data: Dictionary = epoch()
	var lord: Dictionary = data["rules"]["lord"]
	var rent: int = 8 * int(lord["rent_per_plot"])
	for silent: String in ["", "honest"]:
		var got: Array = _pay_day(silent, true)
		same(got[0], rent, "Ehrlich oder stumm: voller Zins")
		same(got[1], int(lord["favor_paid"]), "Ehrlichkeit hebt die Gunst")
	for id: String in ["bad_year", "hide_cow", "ham"]:
		var a: Dictionary = data["answers"][id]
		var cut: int = rent * int(a["cut_percent"]) / 100
		var won: Array = _pay_day(id, false)
		same(won[0], rent - cut + int(a["cost"]), id + " geschafft")
		same(won[1], 0, "Wer durchkommt, gewinnt keine Gunst")
		ok(not won[2].any(func(e: Dictionary) -> bool: return e["key"] == "NEWS_BAILIFF_CAUGHT"), "Geschafft bleibt geheim")
		ok(won[2].all(func(e: Dictionary) -> bool: return e["key"] != "CLOSE_RENT_LESS" or e["to"] == won[3]), "Den Nachlass erfährt nur der Hof selbst")
		var lost: Array = _pay_day(id, true)
		same(lost[0], rent + cut * int(a["fine_percent"]) / 100 + int(a["cost"]), id + " erwischt: Nachzahlung plus Strafe")
		same(lost[1], -int(data["rules"]["bailiff"]["favor_caught"]), "Gunst sinkt")
		ok(lost[2].any(func(e: Dictionary) -> bool: return e["key"] == "NEWS_BAILIFF_CAUGHT" and e["to"] == -1), "Das Dorf redet über Erwischte")


## Wer die Strafe nicht zahlen kann, landet in der gewöhnlichen Pleite-Regel.
func test_caught_without_money() -> void:
	var game: Game = _autumn()
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	farm["corvee"] = "work"
	farm["money"] = 0
	for good: String in farm["stock"]:
		farm["stock"][good] = 0
	game.data["rules"]["bailiff"]["max"] = 0
	game.data["rules"]["bailiff"]["min"] = 0
	accept(game, _say(game, "bad_year"))
	Closing.close_round(game.data, game.state)
	same(farm["bust"], 1, "Pleite gezählt")
	same(farm["money"], game.data["rules"]["bankruptcy"]["family_money"], "Verwandtschaft hilft")


func test_distrust_and_repetition_fade() -> void:
	var game: Game = _autumn()
	var i: int = game.current_farm()
	var farm: Dictionary = game.state["farms"][i]
	var before: int = _choice(game, "bad_year")["percent"]
	var ham: int = _choice(game, "ham")["percent"]
	game.data["rules"]["bailiff"]["min"] = 0
	game.data["rules"]["bailiff"]["max"] = 0
	accept(game, _say(game, "bad_year"))
	game.data["rules"]["bailiff"]["max"] = 100
	ok(int(farm["distrust"]) > 0 and int(farm["tricks"]["bad_year"]) > 0, "Der Vogt merkt sich beides")
	var last: int = -1
	for year: int in 4:
		Bailiff.new_year(game.data, farm)
		var now: int = Bailiff.chance(game.data, game.state, farm, "bad_year")["percent"]
		ok(now > last or now == before, "Jahr %d: Chance erholt sich, %d nach %d" % [year + 1, now, last])
		if year == 0:
			ok(now < before, "Nächstes Jahr glaubt er weniger: %d statt %d" % [now, before])
			ok(int(Bailiff.chance(game.data, game.state, farm, "ham")["percent"]) < ham, "Misstrauen gilt für jede Antwort")
		last = now
	same(last, before, "Nach vier Jahren ist alles vergessen")


func test_believable_harvest() -> void:
	var game: Game = _autumn()
	var by_grade: Array = []
	for grade: int in 3:
		game.state["harvest_grade"] = grade
		by_grade.append([_choice(game, "bad_year")["percent"], _choice(game, "ham")["percent"]])
	ok(by_grade[0][0] > by_grade[1][0] and by_grade[1][0] > by_grade[2][0], "Schlechtes Jahr glaubt er nach schlechter Ernte eher: %s" % [by_grade])
	same(by_grade[0][1], by_grade[2][1], "Dem Schinken ist die Ernte egal")
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	farm["reputation"] = 20
	var low: int = _choice(game, "ham")["percent"]
	farm["reputation"] = 80
	ok(_choice(game, "ham")["percent"] > low, "Gutes Ansehen hilft")


func test_traits_change_the_chance() -> void:
	var data: Dictionary = _with_samples()
	var game: Game = _autumn(1, data)
	var farm: Dictionary = game.state["farms"][game.current_farm()]
	same(farm["traits"], [], "Am Anfang hat kein Hof Fähigkeiten")
	farm["reputation"] = 50
	game.state["harvest_grade"] = 1
	var base: int = _choice(game, "ham")["percent"]
	var cases: Array = [
		[[["silver_tongue", 1]], "ham", 12, "Talent hebt"], [[["red_ears", 1]], "ham", -15, "Schwäche senkt"],
		[[["silver_tongue", 1], ["smokehouse", 1]], "ham", 21, "mehrere addieren sich"], [[["silver_tongue", 1], ["red_ears", 1]], "ham", -3, "Gutes und Schlechtes rechnen gegeneinander"],
		[[["smokehouse", 1]], "bad_year", 0, "gilt nur für die genannte Antwort"], [[["haggling", 3]], "bad_year", 12, "zählt je Stufe"], [[["haggling", 3]], "ham", 0, "Handelswerte zählen hier nicht"],
	]
	for c: Array in cases:
		farm["traits"] = []
		var plain: int = _choice(game, c[1])["percent"]
		farm["traits"] = c[0].map(func(t: Array) -> Dictionary: return {"id": t[0], "level": t[1]})
		var got: Dictionary = _choice(game, c[1])
		same(int(got["percent"]) - plain, c[2], c[3])
		same(got["parts"].reduce(func(sum: int, p: Dictionary) -> int: return sum + int(p["value"]), 0), got["percent"], "Die Aufschlüsselung geht auf")
	var limits: Dictionary = data["rules"]["bailiff"]
	farm["traits"] = [{"id": "silver_tongue", "level": 20}]
	same(_choice(game, "ham")["percent"], limits["max"], "Obergrenze")
	farm["traits"] = [{"id": "red_ears", "level": 20}]
	same(_choice(game, "ham")["percent"], limits["min"], "Untergrenze")
	same(_choice(game, "ham")["parts"][-1]["source"], "limit", "Die Grenze steht in der Aufschlüsselung")
	farm["traits"] = [{"id": "silver_tongue", "level": 1}]
	same(_choice(game, "ham")["parts"].map(func(p: Dictionary) -> String: return p["source"]), ["base", "talent"], "Herkunft")
	ok(base > int(limits["min"]) and base < int(limits["max"]), "Grundlage liegt zwischen den Grenzen")
	var twin: Game = copy_of(game)
	accept(game, _say(game, "ham"))
	accept(twin, _say(twin, "ham"))
	same(game.state_hash(), twin.state_hash(), "Gleicher Stand, gleicher Zug, gleiches Ergebnis")
	var back: Dictionary = Game.from_json(data, game.to_json())
	ok(back["ok"], "Fähigkeiten überstehen Speichern und Laden")
	game.state["farms"][0]["traits"] = [{"id": 7}]
	ok(not Game.from_json(data, game.to_json())["ok"], "Kaputte Fähigkeiten werden abgelehnt")


## Die Rechnung hängt an keinem Vogt: Grundwert, Teile, Grenzen.
func test_chance_is_general() -> void:
	var f: Array = [{"source": "situation", "when": "rain", "per": 1, "value": -7, "answers": []}, {"source": "reputation", "when": "", "per": 10, "value": 3, "answers": ["a"]}]
	same(Chance.parts(f, {"reputation": 25, "situation:rain": 1}, "a"), [{"source": "situation", "id": "rain", "value": -7}, {"source": "reputation", "id": "", "value": 7}], "Teile")
	same(Chance.parts(f, {"reputation": 25}, "b"), [], "Nichts trifft zu")
	same(Chance.total(50, [], 5, 95)["percent"], 50, "nur der Grundwert")


func test_neighbours_learn_nothing() -> void:
	var game: Game = _autumn()
	var i: int = game.current_farm()
	var other: int = (i + 1) % 4
	var clean: Game = copy_of(game)
	game.data["rules"]["bailiff"]["max"] = 0
	game.data["rules"]["bailiff"]["min"] = 0
	accept(game, _say(game, "hide_cow"))
	game.state["farms"][i]["traits"] = [{"id": "x", "level": 1}]
	# Rein lesend: Für den Nachbarn sieht das Dorf aus wie vorher.
	same(Canon.to_text(game.view(other)["farms"]), Canon.to_text(clean.view(other)["farms"]), "Dorf aus Sicht des Nachbarn")
	for word: String in ["distrust", "caught\":true", "tricks", "traits"]:
		ok(not Canon.to_text(game.view(other)).contains(word), "Nachbar sieht " + word)
	ok(not Canon.to_text(game.view(i)).contains("tricks"), "Auch dem Hof selbst nur das Nötige")


func test_schema() -> void:
	var raw: Dictionary = {}
	for part: String in Loader.PARTS:
		raw[part] = Canon.parse(FileAccess.get_file_as_string("res://data/lehnszeit/%s.json" % part))["value"]
	raw["traits"] = SAMPLES.duplicate(true)
	same(Schema.check(raw), [], "Beispiel-Fähigkeiten passen zum Bauplan")
	raw["traits"][0]["kind"] = "curse"
	same(Schema.check(raw).size(), 1, "unbekannte Art")
	raw["traits"][0]["kind"] = "talent"
	raw["traits"][2]["effects"][0]["answers"] = ["bribe"]
	same(Schema.check(raw).size(), 1, "unbekannte Antwort")
	raw["traits"] = []
	raw["rules"]["bailiff"]["influences"][0]["source"] = "moon"
	same(Schema.check(raw).size(), 1, "unbekannte Herkunft")


## Was im Fenster aufsteigt, ist zusammen genau das, was mit der Antwort aus der Kasse geht.
func test_shown_amounts_match_the_till() -> void:
	var seen: Dictionary = {}
	for plots: int in [0, 1, 7, 13, 400]:
		for id: String in epoch()["answers"]:
			for caught: bool in [false, true]:
				var label: String = "%d Stück Land, %s, erwischt %s" % [plots, id, caught]
				var game: Game = _autumn()
				var i: int = game.current_farm()
				var farm: Dictionary = game.state["farms"][i]
				_resize(farm, plots)
				game.data["rules"]["bailiff"]["min"] = 0 if caught else 100
				game.data["rules"]["bailiff"]["max"] = 0 if caught else 100
				farm["money"] = 100000
				accept(game, _say(game, id))
				var texts: Array = []
				var kinds: Array = []
				for p: Dictionary in BailiffWindow.payments(game.view(i)["bailiff"]["bill"]):
					var amount := Amount.new(p["money"], Color.WHITE, Vector2.ZERO, 4)
					texts.append(amount.find_children("*", "Label", true, false)[0].text)
					amount.free()
					kinds.append(p["what"])
				farm["hands"] = 0
				var paid: int = 100000 - int(farm["money"])
				Closing._pay(game.data, game.state, i, farm, Closing.AUTUMN)
				same(100000 - int(farm["money"]), paid, "%s: beim Abschluss nichts mehr" % label)
				same(texts.reduce(func(sum: int, t: String) -> int: return sum - _read(t), 0), paid, "%s: %s" % [label, texts])
				same(kinds.has("fine"), caught and id != "honest" and plots > 0, "Strafe steht für sich, %s: %s" % [label, kinds])
				same(texts == ["-0"], paid == 0, "„-0“ nur, wenn nichts fällig ist, %s: %s" % [label, texts])
				seen[paid] = true
	ok(seen.size() > 20, "Die Beträge hängen von Hof und Antwort ab: %d verschiedene" % seen.size())
	same(BailiffWindow.payments({"total": 0, "rent": 0, "cut": 0, "fine": 0, "cost": 0, "paid": 0, "open": 0}), [{"what": "rent", "money": 0}], "nichts abgezogen")
	same([Amount.text_of(0), Amount.text_of(-600), Amount.text_of(600), Amount.text_of(-12)], ["-0", "-50", "+50", "-1"], "Schreibweise")



## Auch lange Beträge bleiben zwischen Bildrand und Laterne.
func test_long_amounts_fit_the_stage() -> void:
	var film: Dictionary = Art.entry("vogt_erwischt")
	var between: Vector2 = Art.vec(film["pays_between"])
	for money: int in [0, -60, -600, -15000, -(9999 * 12 + 11), -12345 * 12, -(99999 * 12 + 11)]:
		var amount := Amount.new(money, Color.WHITE, Art.vec(film["pays_at"]), 4, between)
		var coin: Sprite2D = amount.find_children("*", "Sprite2D", true, false)[0]
		var right: float = amount.position.x + coin.position.x + Art.vec(Art.entry(Amount.COIN)["size"]).x
		ok(amount.position.x >= between.x and right <= between.y, "%s reicht von %d bis %d" % [Amount.text_of(money), amount.position.x, right])
		amount.free()



## Hof mit so viel Land, zwei Drittel davon Acker.
func _resize(farm: Dictionary, plots: int) -> void:
	var field: Dictionary = farm["fields"][0]
	var meadow: Dictionary = farm["meadows"][0]
	farm["fields"] = range(plots * 2 / 3).map(func(_i: int) -> Dictionary: return field.duplicate(true))
	farm["meadows"] = range(plots - plots * 2 / 3).map(func(_i: int) -> Dictionary: return meadow.duplicate(true))


## Liest den angezeigten Text zurück in Pfennig.
func _read(text: String) -> int:
	var numbers := RegEx.create_from_string("\\d+").search_all(text)
	var p: int = 0
	if numbers.size() == 2:
		p = int(numbers[0].get_string()) * 12 + int(numbers[1].get_string())
	else:
		p = int(numbers[0].get_string()) * (1 if text.ends_with("Pf") else 12)
	return -p if text.begins_with("-") else p
