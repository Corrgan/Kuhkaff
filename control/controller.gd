extends RefCounted
## Schnittstelle für jede Steuerung eines Hofs: Mensch, Regeln, später Sprachmodell oder Netz.


## Bekommt nur die Sicht des Hofs. Liefert Züge oder ein leeres Array = „noch nicht so weit, frag wieder“.
## So darf eine Steuerung auch im Hintergrund nachdenken, ohne das Spiel anzuhalten.
func next_moves(_view: Dictionary) -> Array:
	return []


## Der Kern hat einen Zug abgelehnt; der Rest der Liste verfällt.
func rejected(_move: Dictionary, _reason: String) -> void:
	pass


## Was sich eine Steuerung über den Spielstand hinaus merkt.
func to_data() -> Dictionary:
	return {}


func from_data(_data: Dictionary) -> void:
	pass
