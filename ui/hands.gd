extends RefCounted
## Macht aus rohen Eingaben von Controller und Tastatur einzelne Befehle für den Hof.
## Trigger und Stick lösen beim Überschreiten der oberen Schwelle einmal aus und erst nach dem Loslassen (untere Schwelle) wieder.

const ON: float = 0.6
const OFF: float = 0.3
## Wartezeit bis zum Wiederholen beim Halten und Takt danach, in Millisekunden.
const DELAY: int = 420
const PACE: int = 130

const PAD: Dictionary = {JOY_BUTTON_DPAD_LEFT: "left", JOY_BUTTON_DPAD_RIGHT: "right", JOY_BUTTON_DPAD_UP: "up", JOY_BUTTON_DPAD_DOWN: "down", JOY_BUTTON_A: "a", JOY_BUTTON_B: "b",
	JOY_BUTTON_X: "x", JOY_BUTTON_Y: "info", JOY_BUTTON_START: "hold", JOY_BUTTON_RIGHT_SHOULDER: "page_next", JOY_BUTTON_LEFT_SHOULDER: "page_prev", JOY_BUTTON_RIGHT_STICK: "zoom"}
const KEYS: Dictionary = {KEY_LEFT: "left", KEY_RIGHT: "right", KEY_UP: "up", KEY_DOWN: "down", KEY_ENTER: "a", KEY_KP_ENTER: "a", KEY_SPACE: "a", KEY_ESCAPE: "esc",
	KEY_X: "x", KEY_I: "info", KEY_F: "hold", KEY_E: "page_next", KEY_Q: "page_prev"}
const WAYS: Array[String] = ["left", "right", "up", "down"]
const TRIGGERS: Array[String] = ["next", "prev"]

## Wiederholen die Trigger beim Halten? Nur bei Mengen.
var triggers_repeat: bool = false
## Was gedrückt ist: {Befehl: Zeitpunkt der nächsten Wiederholung}
var _down: Dictionary = {}
var _axes: Dictionary = {}
var _stick: Vector2
var _stick_way: String = ""


## Liefert die Befehle dieser Eingabe. „info“ und „hold“ kommen beim Loslassen noch einmal mit „_off“.
func read(event: InputEvent, now: int) -> Array[String]:
	var none: Array[String] = []
	if event is InputEventJoypadButton:
		return _press(PAD.get(event.button_index, ""), event.pressed, now)
	if event is InputEventKey:
		if event.echo:
			return none
		if event.keycode == KEY_TAB or event.keycode == KEY_BACKTAB:
			if not event.pressed:
				return _press("next", false, now) + _press("prev", false, now)
			return _press("prev" if event.shift_pressed or event.keycode == KEY_BACKTAB else "next", true, now)
		return _press(KEYS.get(event.keycode, ""), event.pressed, now)
	if event is InputEventJoypadMotion:
		match event.axis:
			JOY_AXIS_TRIGGER_RIGHT:
				return trigger("next", event.axis_value, now)
			JOY_AXIS_TRIGGER_LEFT:
				return trigger("prev", event.axis_value, now)
			JOY_AXIS_LEFT_X:
				_stick.x = event.axis_value
				return _tilt(now)
			JOY_AXIS_LEFT_Y:
				_stick.y = event.axis_value
				return _tilt(now)
	return none


func trigger(command: String, value: float, now: int) -> Array[String]:
	var none: Array[String] = []
	if value > ON and not _axes.get(command, false):
		_axes[command] = true
		return _press(command, true, now)
	if value < OFF and _axes.get(command, false):
		_axes[command] = false
		return _press(command, false, now)
	return none


func _tilt(now: int) -> Array[String]:
	var out: Array[String] = []
	var way: String = ("right" if _stick.x > 0 else "left") if absf(_stick.x) >= absf(_stick.y) else ("down" if _stick.y > 0 else "up")
	var far: float = maxf(absf(_stick.x), absf(_stick.y))
	if _stick_way != "" and (far < OFF or (way != _stick_way and far > ON)):
		out.append_array(_press(_stick_way, false, now))
		_stick_way = ""
	if _stick_way == "" and far > ON:
		_stick_way = way
		out.append_array(_press(way, true, now))
	return out


func _press(command: String, down: bool, now: int) -> Array[String]:
	var out: Array[String] = []
	if command == "":
		return out
	if down:
		_down[command] = now + DELAY
		out.append(command)
	elif _down.erase(command) and command in ["info", "hold"]:
		out.append(command + "_off")
	return out


## Wiederholungen beim Halten.
func tick(now: int) -> Array[String]:
	var out: Array[String] = []
	for command: String in _down:
		if (command in WAYS or (triggers_repeat and command in TRIGGERS)) and now >= int(_down[command]):
			_down[command] = now + PACE
			out.append(command)
	return out


## Vergisst alles Gedrückte, etwa wenn ein Blatt aufgeht. Ein noch gehaltener Trigger muss danach erst losgelassen werden.
func release() -> void:
	_down.clear()
	_stick_way = ""
