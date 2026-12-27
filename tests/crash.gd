extends SceneTree
## Hilfslauf für test_report.gd. Ohne weiteres Wort: hundertmal derselbe Skriptfehler, dann verschwinden, ohne sich abzumelden.
## Mit „wartet“: eine Sitzung beginnen und offen lassen, bis jemand den Lauf beendet.
## Mit „voll“: einen großen Bericht schreiben, während die Platte (per ulimit) voll ist. Der Grund steht in der Ausgabe.

const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")


func _init() -> void:
	if OS.get_cmdline_user_args().size() > 1 and OS.get_cmdline_user_args()[1] == "wartet":
		Journal.folder = OS.get_cmdline_user_args()[0]
		Journal.start("läuft noch")
		return
	if OS.get_cmdline_user_args().size() > 1:
		Report.folder = OS.get_cmdline_user_args()[0]
		var noise: PackedByteArray = Crypto.new().generate_random_bytes(500000)
		print("Grund: ", Report.write({"bild.png": noise})["reason"])
		quit()
		return
	Journal.folder = OS.get_cmdline_user_args()[0]
	Journal.start("Absturzprobe")
	for i: int in 100:
		_stumble({})
	OS.kill(OS.get_process_id())


func _stumble(nothing: Dictionary) -> void:
	print(nothing["gibt es nicht"])
