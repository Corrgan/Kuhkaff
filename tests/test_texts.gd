extends "res://tests/case.gd"
## Einzahl: Wo eine 1 eingesetzt wird, passen Hauptwort und Verb dazu, und die Abrechnung nennt nur, was angefallen ist.

const Texts := preload("res://io/texts.gd")
const Words := preload("res://ui/words.gd")


func test_one() -> void:
	Texts.setup()
	same(Texts.say("UI_LOST_SEED", {"n": 1, "good": "GOOD_RYE"}), "Zum Säen fehlt 1 Scheffel Roggen. Den musst du kaufen.", "ein Scheffel")
	same(Texts.say("UI_LOST_SEED", {"n": 2, "good": "GOOD_RYE"}), "Zum Säen fehlen 2 Scheffel Roggen. Die musst du kaufen.", "zwei Scheffel")
	same(Texts.say("GOOD_SOLD", {"n": 1, "unit": "UNIT_MILK", "good": "GOOD_MILK", "money": 24}), "Verkauft: 1 Kanne Milch für 2 ₲.", "eine Kanne")
	same([Words.unit("milk", 1), Words.unit("milk", 2), Words.unit("rye", 1)], ["Kanne", "Kannen", "Scheffel"], "Einheit neben der Zahl")
	same(Texts.say("UI_HOME_HANDS", {"n": 1}), "1 Knecht", "ein Knecht")
	same(Texts.say("UI_LINE_PEOPLE", {"n": 2, "hands": 1}), "2 Leute, 1 Knecht", "die zweite Zahl")
	same(Texts.say("UI_SEED_RYE", {"fields": 1, "n": 10}), "Saat im Herbst: 1 Feld braucht 10 Scheffel. Und zum Essen, zur Not fürs Vieh.", "ein Feld")
	same(Texts.say("UI_HAY_FEEDS", {"n": 1, "all": 5}), "Winterfutter reicht für 1 von 5 Kühen.", "die Mehrzahl richtet sich nach dem Ganzen")
	same(Texts.say("UI_SPAN_AGE", {"span": "1*"}), "1* Jahr", "ein Jahr laut Verkäufer")
	same(Texts.say("UI_DUE_MISSING", {"money_text": Texts.money(12, "SHORT")}), "Es fehlt 1 ₲.", "ein Groschen")
	same(Texts.say("UI_DUE_MISSING", {"money_text": Texts.money(132, "SHORT")}), "Es fehlen 11 ₲.", "elf Groschen")


## Die Einzahl hängt am fertigen Betrag: Wer das Zeichen für Groschen ändert, muss es auch in Texts.say ändern.
func test_one_groschen_is_singular_everywhere() -> void:
	Texts.setup()
	for row: Array in [["NOTICE_UP", "money", "liegt", "liegen"], ["UI_DUE_MISSING", "money_text", "fehlt", "fehlen"], ["UI_WARN_RENT", "money_text", "fehlt", "fehlen"],
			["UI_SHORT_HAVE", "money_text", "fehlt", "fehlen"], ["UI_OPEN_SHORT", "money_text", "fehlt", "fehlen"], ["UI_AHEAD_RENT_SHORT", "lack", "fehlt", "fehlen"], ["UI_AHEAD_REST_SHORT", "lack", "fehlt", "fehlen"]]:
		for pfennig: int in [1, 12, 13, 24]:
			var line: String = Texts.say(row[0], {row[1]: pfennig if row[1] == "money" else Texts.money(pfennig, "SHORT")})
			var one: bool = pfennig in [1, 12]
			ok(line.contains(Texts.money(pfennig)) and line.contains(row[2]) == one and line.contains(row[3]) != one, "%s mit %d Pf: %s" % [row[0], pfennig, line])


func test_bill_names_only_what_happened() -> void:
	for row: Array in [[["CLOSE_FOOD_BOUGHT"], "UI_BILL_FOOD"], [["CLOSE_CORVEE_SKIPPED"], "UI_BILL_CORVEE"], [["CLOSE_CORVEE_SKIPPED", "CLOSE_FOOD_BOUGHT"], "UI_BILL_OTHER"]]:
		var lines: Array = [{"key": "CLOSE_RENT", "args": {"money": 100}}]
		for key: String in row[0]:
			lines.append({"key": key, "args": {"money": 10}})
		var rows: Array = Words.money_bill({"before": {"money": 500}, "after": {"money": 400 - 10 * row[0].size()}, "lines": lines}, "")
		same(rows.map(func(r: Array) -> String: return r[0]), ["UI_BILL_BEFORE", "UI_BILL_RENT", row[1], "UI_BILL_AFTER"], str(row[0]))


## Fest im Programm genannte Texte gibt es wirklich. Sonst steht der Schlüssel im Spiel (Testversion 7: „REASON_BID_DONE“).
func test_named_texts_exist() -> void:
	Texts.setup()
	var named := RegEx.create_from_string("Texts\\.(say|reason)\\(\"([A-Za-z_0-9]+)\"\\s*[,)]")
	var seen: int = 0
	for path: String in _scripts("res://ui") + _scripts("res://control") + _scripts("res://io"):
		for hit: RegExMatch in named.search_all(FileAccess.get_file_as_string(path)):
			var key: String = hit.get_string(2) if hit.get_string(1) == "say" else "REASON_" + hit.get_string(2).to_upper()
			seen += 1
			ok(Texts.has_key(key), "%s: Text %s fehlt" % [path, key])
	ok(seen > 100, "die Suche findet die Texte (%d)" % seen)


func _scripts(folder: String) -> Array:
	var out: Array = Array(DirAccess.get_files_at(folder)).filter(func(f: String) -> bool: return f.ends_with(".gd")).map(func(f: String) -> String: return folder + "/" + f)
	for sub: String in DirAccess.get_directories_at(folder):
		out.append_array(_scripts(folder + "/" + sub))
	return out
