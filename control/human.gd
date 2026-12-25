extends "res://control/controller.gd"
## Mensch: Die Bedienung legt Züge mit submit ab, die Sitzung holt sie ab.

var _queue: Array = []


func submit(move: Dictionary) -> void:
	_queue.append(move)


func next_moves(_view: Dictionary) -> Array:
	var moves: Array = _queue
	_queue = []
	return moves
