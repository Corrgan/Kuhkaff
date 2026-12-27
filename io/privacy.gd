extends RefCounted
## Nimmt alles aus Texten, was verrät, wer da spielt: Hofnamen, Benutzer, Rechner, Pfade, Adressen.
## Im Zweifel verschwindet lieber ein harmloses Wort zu viel.

const PLAYER: String = "Spieler %d"

static var _names: Array = []
static var _paths: Array = []
static var _words: Array = []


## Hofnamen der laufenden Partie in Reihenfolge der Höfe.
static func set_names(names: Array) -> void:
	_names = names.duplicate()


static func players(count: int) -> Array:
	return range(count).map(func(i: int) -> String: return PLAYER % (i + 1))


static func clean(text: String) -> String:
	if _paths.is_empty():
		_look_around()
	for pair: Array in _paths:
		text = text.replacen(pair[0], pair[1])
	text = _sub(text, "(?i)(/home/|/users/|[a-z]:[/\\\\]+users[/\\\\]+)[^/\\\\\\s\"']+", "~")
	for i: int in _names.size():
		text = _swap(text, str(_names[i]).strip_edges(), PLAYER % (i + 1))
	for pair: Array in _words:
		text = _swap(text, pair[0], pair[1])
	text = _sub(text, "\\b\\d{1,3}(\\.\\d{1,3}){3}\\b", "<Adresse>")
	return _sub(text, "(?i)\\b([0-9a-f]{1,4}:){3,7}[0-9a-f]{0,4}\\b", "<Adresse>")


## Lange Namen überall, kurze nur als eigenes Wort. Sonst fräße ein Hof namens „E“ das halbe Protokoll.
static func _swap(text: String, what: String, with: String) -> String:
	if what.length() >= 4:
		return text.replacen(what, with)
	if what == "":
		return text
	var code: String = ""
	for ch: String in what:
		code += "\\x{%x}" % ch.unicode_at(0)
	return _sub(text, "(?i)(?<![\\p{L}\\p{N}_])%s(?![\\p{L}\\p{N}_])" % code, with)


static func _sub(text: String, pattern: String, with: String) -> String:
	return RegEx.create_from_string(pattern).sub(text, with, true)


static func _look_around() -> void:
	_paths = []
	_words = []
	_path(OS.get_user_data_dir(), "user:/")
	_path(ProjectSettings.globalize_path("res://").trim_suffix("/"), "res:/")
	_path(OS.get_executable_path().get_base_dir(), "<Spiel>")
	for key: String in ["HOME", "USERPROFILE"]:
		_path(OS.get_environment(key), "~")
		_word(OS.get_environment(key).replace("\\", "/").get_file(), "<Benutzer>")
	for key: String in ["USER", "USERNAME", "LOGNAME"]:
		_word(OS.get_environment(key), "<Benutzer>")
	for key: String in ["HOSTNAME", "COMPUTERNAME"]:
		_word(OS.get_environment(key), "<Rechner>")
	if FileAccess.file_exists("/etc/hostname"):
		_word(FileAccess.get_file_as_string("/etc/hostname"), "<Rechner>")


static func _path(path: String, with: String) -> void:
	if path.length() > 1:
		_paths.append([path, with])
		if path.contains("/"):
			_paths.append([path.replace("/", "\\"), with])


static func _word(word: String, with: String) -> void:
	if word.strip_edges() != "":
		_words.append([word.strip_edges(), with])
