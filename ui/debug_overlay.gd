extends PanelContainer
## Einblendung für die Fehlersuche (F3 im Debug-Modus): Bildrate, Runde, Startwert, Prüfwert, was unter dem Zeiger liegt, letztes Gerät.
## Verborgene Werte stehen nur in Partien, die mit Debug-Modus begonnen wurden.

const Look := preload("res://ui/look.gd")
const Texts := preload("res://io/texts.gd")
const Replay := preload("res://control/replay.gd")

const EVERY_MSEC: int = 200

var _main: Control
var _text: Label
var _next: int = 0
var _hashed: int = -1
var _hash: String = ""


func _init(main: Control) -> void:
	_main = main
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", Look.box(Color(Look.INK, 0.85), Look.INK, 1, 8))
	position = Vector2(8, 104)
	_text = Look.label("", Look.SMALL, Look.PAPER_LIGHT)
	_text.custom_minimum_size.x = 380
	add_child(_text)


func _process(_delta: float) -> void:
	if not visible or Time.get_ticks_msec() < _next:
		return
	_next = Time.get_ticks_msec() + EVERY_MSEC
	_text.text = "\n".join(lines())
	reset_size()


func lines() -> Array:
	var out: Array = [Texts.say("UI_DEBUG_FPS", {"n": int(Engine.get_frames_per_second())}), Texts.say("UI_DEBUG_DEVICE", {"device": _main.device})]
	var over: Control = get_viewport().gui_get_hovered_control()
	while over != null and not over.has_meta("id"):
		over = over.get_parent() as Control
	var id: String = over.get_meta("id") if over != null else ""
	if id != "":
		out.append(Texts.say("UI_DEBUG_BUTTON", {"id": id}))
	if _main.game == null or _main.game.map == null:
		return out
	var session: RefCounted = _main.game.play.session
	if session.log.size() != _hashed:
		_hashed = session.log.size()
		_hash = Replay.hash_without_names(session.game.state)
	out.append(Texts.say("UI_DEBUG_ROUND", {"n": int(session.game.state["round"]) + 1, "moves": session.log.size(), "seed": str(session.origin.get("seed", "?"))}))
	out.append(Texts.say("UI_DEBUG_HASH", {"hash": _hash.left(16)}))
	var spot: Dictionary = _main.game.map.under_pointer()
	out.append(Texts.say("UI_DEBUG_TILE", {"x": spot["tile"].x, "y": spot["tile"].y, "art": spot["art"] if spot["art"] != "" else "–"}))
	var hidden: Dictionary = session.game.hidden()
	if hidden.is_empty():
		return out
	out.append(Texts.say("UI_DEBUG_GAME"))
	if id.contains(":") and hidden.has(int(id.get_slice(":", 1))) and id.get_slice(":", 0) in ["cow", "own", "tick0", "tick1", "care"]:
		var c: Dictionary = hidden[int(id.get_slice(":", 1))]
		out.append(Texts.say("UI_DEBUG_COW", {"name": c["name"], "milk": c["milk"], "health": c["health"], "age": c["age"], "temper": c["temper"], "quirks": ", ".join(c["quirks"]) if not c["quirks"].is_empty() else "–"}))
		out.append(Texts.say("UI_DEBUG_PRICE", {"value": Texts.money(c["value"]), "floor": Texts.money(c["floor"]) if int(c["floor"]) > 0 else "–"}))
	return out
