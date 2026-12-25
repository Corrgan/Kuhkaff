extends RefCounted
## Protokoll der laufenden Sitzung: Runden, Züge, Prüfwerte, Warnungen und Fehler. Läuft immer leise mit und bleibt auf dem Rechner.
## Je Sitzung zwei Dateien: <name>.txt zum Lesen und <name>.zuege zum Nachspielen. Die letzten fünf Sitzungen bleiben.

const Canon := preload("res://core/canon.gd")
const Privacy := preload("res://io/privacy.gd")

const KEEP: int = 5
const MAX_BYTES: int = 1024 * 1024
## Je laufendem Spiel ein Zettel mit der Prozessnummer im Namen. Bleibt er liegen, war das Ende kein schönes.
const RUNNING: String = "laeuft-%d.txt"

static var folder: String = "user://protokolle"
static var detailed: bool = false
## Name der vorigen Sitzung, wenn sie nicht ordentlich zu Ende ging.
static var crashed: String = ""
static var session: String = ""
static var _text: FileAccess
static var _moves: FileAccess
static var _watch: Watch
static var _lock: Mutex = Mutex.new()
static var _written: int = 0
static var _last: String = ""
static var _repeats: int = 0


## Bekommt jede Meldung der Engine, auch aus anderen Fäden.
class Watch extends Logger:
	var _tell: Callable
	var _busy: bool = false

	func _init(tell: Callable) -> void:
		_tell = tell

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, backtraces: Array[ScriptBacktrace]) -> void:
		if _busy:
			return
		_busy = true
		var kind: String = {ERROR_TYPE_WARNING: "WARNUNG", ERROR_TYPE_SCRIPT: "SKRIPTFEHLER", ERROR_TYPE_SHADER: "SHADERFEHLER"}.get(error_type, "FEHLER")
		var lines: Array = ["%s %s (%s:%d in %s)" % [kind, (code + " " + rationale).strip_edges(), file, line, function]]
		for b: ScriptBacktrace in backtraces:
			for i: int in b.get_frame_count():
				lines.append("    %s:%d in %s" % [b.get_frame_file(i), b.get_frame_line(i), b.get_frame_function(i)])
		_tell.call("\n".join(lines))
		_busy = false

	func _log_message(message: String, error: bool) -> void:
		if error and not _busy:
			_busy = true
			_tell.call(message.strip_edges())
			_busy = false


static func start(head: String) -> void:
	stop()
	DirAccess.make_dir_recursive_absolute(folder)
	crashed = _find_crash()
	# Der neue Name kommt immer hinter die alten, auch wenn die Uhr zurückgestellt wurde. Sonst räumte _prune ihn gleich weg.
	session = "sitzung-" + stamp()
	var old: Array = _sessions()
	if not old.is_empty() and session + ".txt" <= old.back():
		session = str(old.back()).get_basename() + "b"
	_text = FileAccess.open(folder.path_join(session + ".txt"), FileAccess.WRITE)
	_written = 0
	_last = ""
	var mark := FileAccess.open(folder.path_join(RUNNING % OS.get_process_id()), FileAccess.WRITE)
	if mark != null:
		mark.store_string(session)
	_prune()
	_watch = Watch.new(problem)
	OS.add_logger(_watch)
	line(head)


## Räumt liegen gebliebene Zettel weg und nennt die letzte Sitzung, die nicht ordentlich zu Ende ging.
static func _find_crash() -> String:
	var found: String = ""
	for file: String in DirAccess.get_files_at(folder):
		if not file.begins_with("laeuft") or _still_plays(int(file.get_basename().get_slice("-", 1))):
			continue
		var lost: String = FileAccess.get_file_as_string(folder.path_join(file))
		DirAccess.remove_absolute(folder.path_join(file))
		if lost > found and FileAccess.file_exists(folder.path_join(lost + ".txt")):
			found = lost
	return found


## Läuft das Spiel mit dieser Prozessnummer noch? Nur unter Linux zu erfahren, sonst gilt es als beendet.
static func _still_plays(pid: int) -> bool:
	if pid <= 0 or pid == OS.get_process_id() or not DirAccess.dir_exists_absolute("/proc/%d" % pid):
		return false
	return DirAccess.open("/proc/%d" % pid).read_link("exe") == DirAccess.open("/proc/self").read_link("exe")


static func stop() -> void:
	if _watch == null:
		return
	OS.remove_logger(_watch)
	_watch = null
	line("Ende")
	_text = null
	_moves = null
	DirAccess.remove_absolute(folder.path_join(RUNNING % OS.get_process_id()))


static func stamp() -> String:
	return Time.get_datetime_string_from_system(false, true).replace(" ", "-").replace(":", "")


static func _sessions() -> Array:
	var names: Array = Array(DirAccess.get_files_at(folder)).filter(func(f: String) -> bool: return f.begins_with("sitzung-") and f.ends_with(".txt"))
	names.sort()
	return names


static func _prune() -> void:
	var names: Array = _sessions()
	for old: String in names.slice(0, maxi(0, names.size() - KEEP)):
		DirAccess.remove_absolute(folder.path_join(old))
		if FileAccess.file_exists(folder.path_join(old.get_basename() + ".zuege")):
			DirAccess.remove_absolute(folder.path_join(old.get_basename() + ".zuege"))


static func line(text: String) -> void:
	_lock.lock()
	if _text != null and _written < MAX_BYTES:
		var full: String = "%s %s" % [Time.get_time_string_from_system(), Privacy.clean(text)]
		_written += full.length() + 1
		_text.store_line(full if _written < MAX_BYTES else "Protokoll voll, ab hier fehlt etwas.")
		_text.flush()
	_lock.unlock()


## Dieselbe Meldung in jedem Bild soll das Protokoll nicht füllen: gezählt wird beim 1., 10., 100. … Mal.
static func problem(text: String) -> void:
	_repeats = _repeats + 1 if text == _last else 1
	_last = text
	if _repeats == 1:
		line(text)
	elif str(_repeats).trim_suffix("0".repeat(str(_repeats).length() - 1)) == "1":
		line("    … zum %d. Mal" % _repeats)


static func detail(text: String) -> void:
	if detailed:
		line(text)


# --- Züge zum Nachspielen: eine JSON-Zeile Kopf, dann je Zug oder Prüfwert eine Zeile ---------------

static func begin_game(head: Dictionary, moves: Array, marks: Array) -> void:
	Privacy.set_names([])
	_moves = FileAccess.open(folder.path_join(session + ".zuege"), FileAccess.WRITE) if session != "" else null
	_add(head)
	var at: int = 0
	for m: Dictionary in marks:
		for move_: Dictionary in moves.slice(at, m["moves"]):
			_add(move_)
		at = m["moves"]
		_add({"mark": m})
	for move_: Dictionary in moves.slice(at):
		_add(move_)


static func add_move(move: Dictionary) -> void:
	_add(move)
	line("Hof %d %s" % [int(move["farm"]) + 1, Canon.to_text(move)])


static func add_mark(mark: Dictionary) -> void:
	_add({"mark": mark})
	line("Runde %d fertig, %d Züge, Prüfwert %s" % [int(mark["round"]) + 1, mark["moves"], mark["hash"]])


static func _add(entry: Dictionary) -> void:
	if _moves != null:
		_moves.store_line(Canon.to_text(entry))
		_moves.flush()


static func text_of(name: String) -> String:
	return Privacy.clean(FileAccess.get_file_as_string(folder.path_join(name + ".txt")))


## Mitschnitt einer früheren Sitzung. Eine abgerissene letzte Zeile wird übergangen. Leer = es lief keine Partie.
static func record_of(name: String) -> Dictionary:
	var out: Dictionary = {}
	if not FileAccess.file_exists(folder.path_join(name + ".zuege")):
		return out
	for text: String in FileAccess.get_file_as_string(folder.path_join(name + ".zuege")).split("\n", false):
		var json := JSON.new()
		if json.parse(text) != OK:
			break
		var entry: Dictionary = Canon.normalize(json.data, [])
		if out.is_empty():
			out = entry.merged({"moves": [], "marks": []})
		elif entry.has("mark"):
			out["marks"].append(entry["mark"])
		else:
			out["moves"].append(entry)
	return out
