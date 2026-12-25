extends RefCounted
## Die einzige Stelle für Vibration. Nur am zuletzt benutzten Controller, nie bei Maus und Tastatur.

## Je Anlass Stöße: [schwacher Motor, starker Motor, Dauer in Sekunden, Pause danach in Millisekunden].
const PATTERNS: Dictionary = {
	"deal": [[0.3, 0.9, 0.16, 0]],
	"refused": [[0.25, 0.0, 0.09, 0]],
	"knock": [[0.1, 0.7, 0.07, 190], [0.1, 0.7, 0.07, 190], [0.1, 0.8, 0.09, 0]],
	"done": [[0.5, 1.0, 0.14, 0]],
	"try": [[0.3, 0.6, 0.15, 0]],
}
## Beim Halten von Feierabend: so oft wird die Stärke nachgezogen.
const HOLD_STEPS: int = 8

static var enabled: bool = true
## Nummer des Controllers, -1 = zuletzt war es Maus oder Tastatur.
static var device: int = -1
## Austauschbar für Tests: braucht start_joy_vibration und stop_joy_vibration.
static var motor: Object = Input
static var _queue: Array = []
static var _next: int = 0
static var _step: int = 0
static var _running: int = -1


## Läuft noch ein anderes Muster, kommt dieses danach: Erst rastet der Feierabend ein, dann klopft der Vogt.
static func play(name: String, now: int = Time.get_ticks_msec()) -> void:
	if not enabled or device < 0:
		return
	if now >= _next:
		stop()
		_next = now
	_queue.append_array(PATTERNS[name])
	tick(now)


static func tick(now: int = Time.get_ticks_msec()) -> void:
	if _queue.is_empty() or now < _next:
		return
	var hit: Array = _queue.pop_front()
	_start(hit[0], hit[1], hit[2])
	_next = now + int(hit[2] * 1000) + int(hit[3])


## Steigt mit part (0 bis 1) leicht an. Aufhören mit stop().
static func hold(part: float) -> void:
	var step: int = 1 + int(part * HOLD_STEPS)
	if not enabled or device < 0 or step == _step:
		return
	_step = step
	_start(0.08 + 0.3 * part, 0.0, 0.4)


static func stop() -> void:
	_queue = []
	_next = 0
	_step = 0
	if _running >= 0:
		motor.stop_joy_vibration(_running)
	_running = -1


static func _start(weak: float, strong: float, seconds: float) -> void:
	_running = device
	motor.start_joy_vibration(device, weak, strong, seconds)


## Merkt sich, womit zuletzt gespielt wurde.
static func note(event: InputEvent) -> void:
	var used: int = device
	if event is InputEventJoypadButton and event.pressed or event is InputEventJoypadMotion and absf(event.axis_value) > 0.6:
		used = event.device
	elif event is InputEventKey and event.pressed or event is InputEventMouseButton and event.pressed:
		used = -1
	if used != device:
		stop()
		device = used
