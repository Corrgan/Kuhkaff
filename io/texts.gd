extends RefCounted
## Macht aus {key, args} einen deutschen Satz. Alle Sätze stehen in locale/de.po.


static func setup(extra: Dictionary = {}) -> void:
	TranslationServer.set_locale("de")
	if TranslationServer.translate("GAME_NAME") == &"GAME_NAME":
		TranslationServer.add_translation(load("res://locale/de.po"))
	if not extra.is_empty():
		var t := Translation.new()
		t.locale = "de"
		for key: String in extra:
			t.add_message(key, extra[key])
		TranslationServer.add_translation(t)


static func has_key(key: String) -> bool:
	return String(TranslationServer.translate(key)) != key


## Argumente, die selbst Schlüssel sind (GOOD_RYE), werden mit übersetzt. Ist „n“ gleich 1, gilt der Eintrag KEY_ONE, bei einem
## anderen Wert KEY_ONE_<NAME> („1 Feld“, „fehlt 1 ₲“), ebenso UNIT_…_ONE – jeweils nur, wenn es den Eintrag gibt. „money“, „paid“ und „open“ kommen in Pfennig, „days“ wird zu „1 Arbeitstag“ oder „3 Arbeitstage“.
static func say(key: String, args: Dictionary = {}) -> String:
	var filled: Dictionary = {}
	for name: String in args:
		var value: Variant = args[name]
		if name in ["money", "paid", "open"]:
			filled[name] = money(value)
		elif name == "days":
			filled[name] = say("DAYS_ONE" if int(value) == 1 else "DAYS_MANY", {"n": value})
		elif typeof(value) == TYPE_STRING:
			filled[name] = String(TranslationServer.translate(value))
		else:
			filled[name] = str(value)
	var used: String = key
	for name: String in filled:
		if not str(filled[name]).trim_suffix("*") in ["1", "1 ₲", "1 Pf"]:
			continue
		if name == "n" and has_key(str(args.get("unit", "")) + "_ONE"):
			filled["unit"] = String(TranslationServer.translate(str(args["unit"]) + "_ONE"))
		var one: String = key + ("_ONE" if name == "n" else "_ONE_" + name.to_upper())
		if used == key and has_key(one):
			used = one
	return String(TranslationServer.translate(used)).format(filled)


static func reason(key: String) -> String:
	return say("REASON_" + key.to_upper())


## width „SHORT“ für enge Spalten: „88 ₲ 10“.
static func money(pfennig: int, width: String = "BOTH") -> String:
	var sign_: String = "-" if pfennig < 0 else ""
	var p: int = absi(pfennig)
	if p < 12 and p > 0:
		return sign_ + say("MONEY_PFENNIG", {"p": p})
	if p % 12 == 0:
		return sign_ + say("MONEY_GROSCHEN" if width == "BOTH" else "UI_STEP_GROSCHEN", {"g": p / 12, "n": p / 12})
	return sign_ + say("MONEY_" + width, {"g": p / 12, "p": p % 12})
