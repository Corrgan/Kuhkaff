extends SceneTree
## Bildschirmfotos aller Bereiche. Braucht ein Bild, also echten Bildschirm oder Xvfb.
## Aufruf: godot --path . --resolution 1280x720 --script res://tools/shots.gd -- --out out/bilder/1280

const Args := preload("res://tools/args.gd")
const Driver := preload("res://tests/ui_driver.gd")
const Core := preload("res://core/game.gd")
const Session := preload("res://control/session.gd")
const Human := preload("res://control/human.gd")
const RuleAi := preload("res://control/rule_ai.gd")
const Match := preload("res://ui/match.gd")
const Saves := preload("res://io/saves.gd")
const Journal := preload("res://io/journal.gd")
const Report := preload("res://io/report.gd")
const Settings := preload("res://io/settings.gd")
const Main := preload("res://ui/main.tscn")

var main: Control
var hand: Driver
var folder: String
var taken: int = 0


func _initialize() -> void:
	_go()


func _go() -> void:
	var args: Dictionary = Args.parse({"out": "out/bilder", "seed": 7})
	if args.is_empty():
		quit(2)
		return
	folder = args["out"]
	DirAccess.make_dir_recursive_absolute(folder)
	Saves.folder = folder.path_join("spielstaende")
	Journal.folder = Saves.folder.path_join("protokolle")
	Report.folder = Saves.folder.path_join("berichte")
	Settings.path = Saves.folder.path_join("einstellungen.json")
	seed(3)
	main = Main.instantiate()
	root.add_child(main)
	hand = Driver.new(self, main, "mouse")
	await hand.frames(5)
	main.setup["seed"] = args["seed"]
	main._dirty = true
	await shot("start")
	await hand.press("count:8")
	await shot("start-acht-hoefe")
	await hand.press("help")
	await hand.press("term:TITHE")
	await shot("hilfe")
	await hand.press("back")
	await hand.press("go")
	await hand.frames(5)
	await _until_free()
	await shot("hof-anfang")

	await _begin(17, 1, 8)
	await shot("acker-sommer")
	await hand.press("end_turn")
	await shot("beenden-warnung")
	await hand.press("end_turn")
	await _until("report")
	await shot("abschluss-sommer")
	await hand.press("next")
	await _until_free()
	for tab: String in ["fields", "cows", "goods", "people", "market", "near"]:
		await hand.to_tab(tab)
		await shot("reiter-" + tab)
	await hand.to_tab("goods")
	await hand.press("sell:rye" if _view()["me"]["stock"]["rye"] > 0 else "buy:rye")
	await hand.press("qty:+1")
	await shot("ware-handeln")
	await hand.to_tab("market")
	var offers: Array = _view()["offers"]
	await hand.press("sort0:milk")
	await hand.press("cow:%d" % offers[0]["id"])
	await hand.press("look")
	await shot("handel-genau-angesehen")
	await hand.press("tick0:%d" % offers[1]["id"])
	await hand.press("tick0:%d" % offers[2]["id"])
	await shot("handel-mehrere")
	await hand.press("cow:%d" % offers[0]["id"])
	await hand.press("bid")
	await shot("handel-gegengebot")
	await hand.press("bid_go")
	await shot("handel-antwort")
	var own: Array = _view()["me"]["cows"].filter(func(c: Dictionary) -> bool: return c["revealed"])
	if not own.is_empty():
		await hand.press("own:%d" % own[0]["id"])
		await hand.press("list")
		await shot("handel-anbieten")
		await hand.press("list_go")
		await shot("handel-angeboten")
	await hand.to_tab("near")
	await hand.press("herd:1")
	await shot("nachbar-herde")
	await hand.press("back")
	main.game.chatter()
	await shot("sprechblase")
	main.game.map.set_zoom(2)
	await shot("zoom-2")
	main.game.map.set_zoom(4)
	await shot("zoom-4")
	main.game.map.set_zoom(8)
	await shot("zoom-8")
	main.game.map.set_zoom(4)
	await hand.press("menu")
	await shot("menue")
	await hand.press("save")
	await hand.press("slot:1")
	await shot("speichern")

	await _bailiff()

	await _begin(18, 2, 4, 2)
	await _until("handover")
	await shot("geraet-weitergeben")

	await _begin(19, 39, 8)
	await shot("winter-letzte-runde")
	await hand.press("end_turn")
	if main.game._sure:
		await hand.press("end_turn")
	await _until("report")
	await shot("abschluss-ende")
	await hand.press("next")
	await shot("endstand")
	await hand.press("again")
	await _reports()
	print("%d Bilder in %s %s" % [taken, folder, hand.trouble])
	quit(0 if hand.trouble == "" else 1)


## Einstellungen, Debug-Einblendung und Fehlerbericht.
func _reports() -> void:
	await hand.press("settings")
	await hand.press("debug")
	await shot("einstellungen")
	await hand.press("back")
	await hand.press("go")
	await _until_free()
	await hand.to_tab("cows")
	main.overlay.visible = true
	hand._mouse(hand.find("care:1").get_global_rect().get_center())
	await create_timer(0.5).timeout
	await shot("debug-einblendung")
	main.report_bug()
	await _until("bug")
	await shot("fehlerbericht")
	await hand.press("bug_go")
	await shot("fehlerbericht-fertig")
	await hand.press("bug_close")
	main._open("crash", preload("res://io/texts.gd").say("UI_CRASH_HEAD"), Vector2(560, 260))
	await shot("nach-absturz")


## Der Vogt: Auftritt, Auswahl mit Aufschlüsselung und alle drei Ausgänge, jeweils wenn der Betrag aufsteigt.
func _bailiff() -> void:
	for want: String in ["ehrlich", "geschafft", "erwischt"]:
		await _begin(21, 2, 4)
		var rules: Dictionary = main.data["rules"]["bailiff"]
		var kept: Array = [rules["min"], rules["max"]]
		if want == "ehrlich":
			main.game.visit_bailiff()
			await hand.frames(40)
			await shot("vogt-auftritt")
		else:
			main.game.visit_bailiff()
		await hand.press("bailiff_skip")
		if want == "ehrlich":
			main.game.bailiff.buttons[1].grab_focus()
			await shot("vogt-auswahl")
			main.game.bailiff.toggle_why()
			await shot("vogt-aufschluesselung")
		else:
			# Nur fürs Bild: Der Ausgang steht fest.
			rules["min"] = 100 if want == "geschafft" else 0
			rules["max"] = rules["min"]
		await hand.press("answer:honest" if want == "ehrlich" else "answer:ham")
		var due: int = main.game.bailiff._due.size()
		while main.game.bailiff.phase == "outcome":
			if main.game.bailiff._due.size() < due:
				due = main.game.bailiff._due.size()
				await create_timer(0.55).timeout
				await shot("vogt-%s-betrag" % want)
			await process_frame
		await shot("vogt-%s-ende" % want)
		await hand.press("bailiff_close")
		rules["min"] = kept[0]
		rules["max"] = kept[1]


## Beginnt mitten in einer Partie: Bis dahin spielt eine Regel-KI den eigenen Hof.
func _begin(start: int, round_: int, count: int, humans: int = 1) -> void:
	var farms: Array = []
	for i: int in count:
		farms.append({"name": main.data["names"]["farms"][i], "control": "human" if i < humans else "rule", "character": "" if i < humans else main.data["character_list"][i % 4], "shirt": i})
	var session: Session = Session.for_game(Core.create(main.data, {"seed": start, "farms": farms})["game"])
	for i: int in humans:
		session.controllers[i] = RuleAi.new(main.data, main.data["characters"]["kuhnaerrin"])
	while session.game.state["round"] < round_:
		session.step()
	for i: int in humans:
		session.controllers[i] = Human.new()
	main._begin(Match.start(main.data, session))
	if humans == 1:
		await _until_free()


func _view() -> Dictionary:
	return main.game.play.view(0)


func _until(sheet: String) -> void:
	for i: int in 2000:
		if main.sheet_name == sheet:
			break
		await process_frame
	await hand.frames(3)


func _until_free() -> void:
	for i: int in 2000:
		if main.sheet_name == "report":
			await hand.press("next")
		elif main.sheet_name == "" and main.game.play.actor() == main.game.viewer and main.game.awake and not main.game._dirty:
			break
		await process_frame
	await hand.frames(3)


func shot(name: String) -> void:
	await hand.frames(4)
	await RenderingServer.frame_post_draw
	taken += 1
	root.get_texture().get_image().save_png("%s/%02d-%s.png" % [folder, taken, name])
	_check(name)


## Meldet abgeschnittene Texte und Knöpfe, die über ihren Rahmen ragen.
func _check(name: String) -> void:
	var screen := Rect2(Vector2.ZERO, main.size)
	for node: Node in main.find_children("*", "Control", true, false):
		var c := node as Control
		if not c.is_visible_in_tree() or not (c is Label or c is Button or c is PanelContainer):
			continue
		var r: Rect2 = c.get_global_rect()
		var box: Node = c.get_parent()
		while box != null and not box is ScrollContainer:
			box = box.get_parent()
		var frame: Rect2 = box.get_global_rect() if box != null else screen
		if r.position.x < frame.position.x - 1 or r.end.x > frame.end.x + 1 or (box == null and (r.position.y < -1 or r.end.y > frame.end.y + 1)):
			print("RAGT RAUS  ", name, ": ", c.get("text") if not c is PanelContainer else c.name, " ", r, " in ", frame)
