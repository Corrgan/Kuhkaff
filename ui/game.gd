extends Control
## Spielbildschirm: die Karte, darauf die Bedienung des Hofs, darüber Handelsfenster und Vogt. Schickt nur Züge und zeigt nur die Sicht des eigenen Hofs.

const Sound := preload("res://ui/sound.gd")
const Settings := preload("res://io/settings.gd")
const Match := preload("res://ui/match.gd")
const Map := preload("res://ui/map.gd")
const Yard := preload("res://ui/yard.gd")
const Places := preload("res://ui/places.gd")
const Hands := preload("res://ui/hands.gd")
const Words := preload("res://ui/words.gd")
const Rumble := preload("res://ui/rumble.gd")
const Texts := preload("res://io/texts.gd")
const CowsPage := preload("res://ui/pages/cows.gd")
const FieldsPage := preload("res://ui/pages/fields.gd")
const TradeWindow := preload("res://ui/trade_window.gd")
const BailiffWindow := preload("res://ui/bailiff_window.gd")
const Sheep := preload("res://ui/sheep.gd")

const IDLE_MSEC: int = 45000
## So lange nimmt nach dem Vogt nichts einen Druck an, wenn die Runde von selbst weitergeht.
const QUIET_MSEC: int = 600
const NEWS_LINES: int = 20
## Welche Ereignisse eigener Züge man in der Hand spürt.
const FELT: Dictionary = {"COW_BOUGHT": "deal", "COW_SOLD": "deal", "BID_YES": "deal", "GOOD_BOUGHT": "deal", "GOOD_SOLD": "deal", "BID_NO": "refused", "BID_INSULT": "refused"}

signal wants(what: String)

var play: Match
var data: Dictionary
var viewer: int = -1
var map: Map
var yard: Yard
var trade: TradeWindow
var bailiff: BailiffWindow
var sheep: Sheep
## Der eigene Zug läuft, die Bedienung ist da.
var awake: bool = false
var idle_msec: int = IDLE_MSEC
## Der Vogt kam zum Feierabend: Nach seiner Antwort geht es damit weiter.
var end_after_bailiff: bool = false
## Bis dahin gilt ein zweiter Druck noch dem Vogt, nicht dem, was danach kommt.
var quiet_until: int = 0
var _view: Dictionary = {}
var _maps: Dictionary = {}
var _last_input: int = 0
var _hands := Hands.new()
var _sayings: Array = []
## Je Hof die Münzen, die noch aufsteigen sollen.
var _coins: Dictionary = {}
var _dirty: bool = false
## Je Mensch: Besitz zu Beginn dieser und der letzten Runde, {round, now, before}.
var _marks: Dictionary = {}


func _init(new_match: Match) -> void:
	play = new_match
	data = play.data
	set_anchors_preset(Control.PRESET_FULL_RECT)


## Karte eines Orts. Sie wird beim ersten Besuch aufgebaut, zu sehen ist immer nur eine.
func map_for(location: String) -> Map:
	if not _maps.has(location):
		var fresh := Map.new(Places.LOCATIONS[location]["map"])
		_maps[location] = fresh
		add_child(fresh)
		move_child(fresh, map.get_index())
	map.visible = false
	map = _maps[location]
	map.visible = true
	return map


func _ready() -> void:
	map = Map.new(Places.LOCATIONS["yard"]["map"])
	add_child(map)
	_maps = {"yard": map}
	sheep = Sheep.new(map)
	map.poked.connect(func(key: String) -> void:
		if awake and not away() and not locked():
			sheep.poke(key))
	yard = Yard.new(self, map)
	add_child(yard)
	map.claimed = yard.on_sign
	_hands.triggers_repeat = true
	trade = TradeWindow.new(self)
	add_child(trade)
	bailiff = BailiffWindow.new(self)
	add_child(bailiff)
	play.sold.connect(func(human: int) -> void:
		if human == viewer:
			Rumble.play("deal"))
	for s: Dictionary in JSON.parse_string(FileAccess.get_file_as_string("res://data/sprueche.json")):
		if (s["epoche"] as Array).has("alle") or (s["epoche"] as Array).has(data["rules"]["id"]):
			_sayings.append(s["text"])
	_sayings.shuffle()


# --- Ablauf -----------------------------------------------------------------------------------------

## Liegt ein Blatt darüber, ist hier alles gesperrt.
func locked() -> bool:
	return focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED


## Nach dem Abschluss vorgemerkt. Steht nicht im Spielstand, nach dem Laden steigt also nichts noch einmal auf.
func keep_coins(lines: Array) -> void:
	_coins[viewer] = lines.filter(func(e: Dictionary) -> bool: return e["key"] == "CLOSE_SIDELINE") \
		.map(func(e: Dictionary) -> Array: return [e["args"]["sideline"], int(e["args"]["money"])])


## Handelsfenster oder Vogt offen: Der Hof selbst ist dann nicht zu bedienen.
func away() -> bool:
	return trade.visible or bailiff.visible


func _process(_delta: float) -> void:
	if locked():
		return
	# Ist ein Hof gefallen, kommt sein Blatt, bevor es weitergeht. Am Ende liest erst, wer gerade am Gerät sitzt.
	var gone: int = play.fallen()
	if gone >= 0 and not (play.is_over() and viewer >= 0 and not viewer in play.to_seat and not (play.reports[viewer] as Dictionary).is_empty()):
		if gone == viewer and not gone in play.to_seat:
			_wake(true)
			wants.emit("report")
			return
		_wake(false)
		if play.humans.size() > 1:
			wants.emit("handover")
		else:
			take_seat(gone)
		return
	if play.is_over():
		if _view.is_empty() or _view["phase"] != "over":
			viewer = play.humans[0] if viewer < 0 else viewer
			refresh_now()
			_wake(false)
		# Solange kein Blatt darüber liegt, fehlt noch das Ende.
		wants.emit("report")
		return
	var who: int = play.actor()
	# Ein nach dem Untergang geladener Stand hat noch keinen Platz, Bild und Menü brauchen einen.
	if viewer < 0 and play.watching():
		viewer = play.humans[0]
		refresh_now()
	if who < 0:
		_wake(false)
		play.advance()
		return
	if who != viewer:
		_wake(false)
		if play.humans.size() > 1:
			wants.emit("handover")
			return
		take_seat(who)
	elif not awake:
		_wake(true)
	if not (play.reports[viewer] as Dictionary).is_empty():
		wants.emit("report")
		return
	if trade.visible:
		for c: String in _hands.tick(Time.get_ticks_msec()):
			if c in Hands.TRIGGERS:
				trade.shift(c == "next")
	if _dirty:
		refresh_now()
	# Ohne Erben geht nichts weiter: erst die Wahl, dann wieder der Hof.
	if bool(_view["me"]["family"]["heir_due"]):
		wants.emit("heir")
		return
	if Settings.list_auto and not away():
		yard.offer_list()
	# Die Münzen warten, bis der Hof zu sehen ist.
	if _coins.has(viewer) and not away() and yard.mode == "yard" and yard.location == "yard" and not _dirty:
		yard.show_coins(_coins[viewer])
		_coins.erase(viewer)
	if not away() and not _sayings.is_empty() and Time.get_ticks_msec() - _last_input > idle_msec:
		_last_input = Time.get_ticks_msec()
		chatter()


## Wer als Nächstes ans Gerät muss.
func next_seat() -> int:
	var gone: int = play.fallen()
	return gone if gone >= 0 else play.actor()


## Ein Mensch setzt sich ans Gerät. Erst ab jetzt darf seine Sicht aufs Bild.
func take_seat(who: int) -> void:
	viewer = who
	play.to_seat.erase(who)
	end_after_bailiff = false
	bailiff.close()
	trade.visible = false
	_last_input = Time.get_ticks_msec()
	yard.fresh()
	_wake(true)


func _wake(on: bool) -> void:
	if on == awake:
		return
	awake = on
	if on:
		_dirty = true
	else:
		trade.visible = false
	yard.pause()


## Einer der Nachbarn wird ungeduldig.
func chatter() -> void:
	var slots: Array = []
	var slot: int = 0
	for i: int in (_view["farms"] as Array).size():
		if i == viewer:
			continue
		if _view["farms"][i]["alive"]:
			slots.append("farm:%d" % slot)
		slot += 1
	if slots.is_empty():
		return
	yard.chat(slots[randi() % slots.size()], _sayings[0])
	_sayings.push_back(_sayings.pop_front())


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton:
		_last_input = Time.get_ticks_msec()
	# Schon hier, denn Tab gehört sonst dem Fokus der Knöpfe.
	var got: Array[String] = _hands.read(event, Time.get_ticks_msec())
	if locked() or not trade.visible or trade.form == "":
		_hands.release()
		return
	for c: String in got:
		if c in Hands.TRIGGERS:
			trade.shift(c == "next")
			Rumble.note(event)
			get_viewport().set_input_as_handled()


## Handelsfenster und Vogt. Den Hof bedient yard.gd.
func _unhandled_input(event: InputEvent) -> void:
	if locked() or not awake or not away():
		return
	var key: int = event.keycode if event is InputEventKey and event.pressed and not event.echo else KEY_NONE
	var why_button: bool = event is InputEventJoypadButton and event.pressed and event.button_index in [JOY_BUTTON_X, JOY_BUTTON_Y]
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if bailiff.visible:
			bailiff.step_back()
		elif not trade.step_back():
			back()
	elif bailiff.visible:
		if key == KEY_I or why_button:
			bailiff.toggle_why()


## Öffnet das Handelsfenster, auf Wunsch gleich bei einer eigenen Kuh.
func open_trade(cow: int = -1) -> void:
	trade.offset_top = Yard.TOP * yard.unit()
	trade.open(cow)
	trade.visible = true
	yard.pause()
	refresh()


## Zurück auf den Hof.
func back() -> void:
	trade.visible = false
	refresh()


# --- Züge -------------------------------------------------------------------------------------------

func _full(move: Dictionary) -> Dictionary:
	return move.merged({"farm": viewer}, true)


func key_for(move: Dictionary) -> String:
	return play.check(_full(move))


func reason_for(move: Dictionary) -> String:
	var key: String = key_for(move)
	if key == "no_seed":
		var crop: Dictionary = data["crops"][move["crop"]]
		var lack: int = int(_view["me"]["seed"][move["crop"]]) - int(_view["me"]["stock"][crop["good"]])
		return Texts.say("UI_SEED_MISSING", {"n": lack, "good": "GOOD_" + str(crop["good"]).to_upper()})
	return "" if key == "" else Texts.reason(key)


func act(move: Dictionary) -> bool:
	var got: Dictionary = play.submit(_full(move))
	if not got["ok"]:
		yard.refuse(Texts.reason(got["reason"]))
		return false
	var said: Array = []
	_sound_move(move["type"])
	for e: Dictionary in got["events"]:
		_sound_event(e)
		if FELT.has(e["key"]):
			Rumble.play(FELT[e["key"]])
		said.append(Words.event(e))
	yard.answer(" ".join(said) if not said.is_empty() else _done(move))
	refresh()
	return true


## Die Schleife, die zum Bild gehört. Für den Hof gibt es bisher nur die vom Sommer.
func background() -> String:
	if _view.is_empty() or bailiff.visible:
		return ""
	if trade.visible:
		return "schleife_markt"
	return "schleife_hof_sommer" if int(_view["season"]) == 1 else ""


func _sound_move(type: String) -> void:
	match type:
		"care":
			Sound.play(Sound.next(["kuh_1", "kuh_2", "kuh_3"]))
		"manure":
			Sound.play("mist_forke")
		"mow":
			Sound.play("sense")
		"end_turn":
			Sound.play("feierabendglocke")


func _sound_event(e: Dictionary) -> void:
	match e["key"]:
		"GOOD_SOLD":
			Sound.play("muenze_auf")
		"BID_YES":
			Sound.play("handschlag")
		"COW_BOUGHT", "COW_SOLD":
			Sound.play("handschlag")
			Sound.play("kuh_2" if e["key"] == "COW_BOUGHT" else "kuh_3", 0.9)
		"BID_NO", "BID_INSULT":
			Sound.menu("menue_geht_nicht")
		"TOOL_BOUGHT", "REPAIRED":
			Sound.play("amboss")
		"PROPOSE_NO":
			Sound.play("korb")
		"CONTRACT_DONE", "CONTRACT_DONE_COW":
			Sound.play("auftrag_erfuellt")
		"SIDELINE_BOUGHT":
			if e["args"]["thing"] == "SIDELINE_HENHOUSE":
				Sound.play("hahn_2")


## Antwort für die Züge beim Lehnsherrn und Gesinde, zu denen der Regelkern nichts sagt.
func _done(move: Dictionary) -> String:
	match move["type"]:
		"corvee":
			return Texts.say("UI_DONE_CORVEE_" + str(move["mode"]).to_upper())
		"hire_hand":
			return Texts.say("UI_DONE_HAND")
		"hire_laborer":
			return Texts.say("UI_DONE_LABORER")
	return ""


## Viele gleiche Handgriffe: der Reihe nach so viele, wie gehen.
func act_all(moves: Array) -> void:
	for m: Dictionary in moves:
		if key_for(m) == "":
			act(m)


## Feierabend. Zu Martini lässt der Vogt keinen gehen, ohne dass er ihm geantwortet hat.
func end_day() -> void:
	var why: String = reason_for({"type": "end_turn"})
	if why != "":
		yard.refuse(why)
	elif bailiff_waits():
		visit_bailiff()
		end_after_bailiff = true
	elif Words.short(data, _view) > 0 or not lost_work().is_empty():
		yard.pause()
		wants.emit("short")
	else:
		act({"type": "end_turn"})


func view_now() -> Dictionary:
	return _view


func round_now() -> int:
	return int(_view["round"])


## Ein Blick voraus: was als Nächstes Geld kostet und was noch fehlt, im Sommer das Mähen für den Winter.
func ahead() -> Array:
	var out: Array = []
	var me: Dictionary = _view["me"]
	var rent: int = Words.rent_ahead(_view)
	if rent > 0:
		var lack: int = rent - int(me["money"])
		# Hat der Vogt schon etwas bekommen, geht es nur noch um den Rest.
		var bill: Dictionary = _view["bailiff"].get("bill", {})
		var rest: bool = int(bill.get("paid", 0)) > 0
		var key: String = "UI_AHEAD_REST" if rest else "UI_AHEAD_RENT"
		if lack > 0:
			key = "UI_AHEAD_REST_SHORT" if rest else "UI_AHEAD_RENT_SHORT"
		# Zu Martini steht der Fehlbetrag schon als Punkt darüber: keine zweite, abweichende Zahl.
		if int(_view["season"]) == 2 and open_work().any(func(w: Dictionary) -> bool: return w["id"] == "money"):
			key = "UI_AHEAD_REST_BARE" if rest else "UI_AHEAD_RENT_BARE"
		out.append(Texts.say(key, {"money_text": Texts.money(rent, "SHORT"), "lack": Texts.money(maxi(0, lack), "SHORT")}))
	if int(_view["season"]) == 1:
		out.append(Texts.say("UI_AHEAD_MOW", {"have": me["stock"]["hay"], "need": CowsPage.winter_hay(_view)}))
	return out


## Wie viele Tage fehlen, die ein Tagelöhner bringen kann: 0 = es reicht, oder es ist keiner zu haben oder zu bezahlen.
func days_short() -> int:
	var price: int = int(_view["day_price"])
	return days_missing() if price > 0 and int(_view["me"]["money"]) >= price else 0


## Wie viele Arbeitstage für Ernte, Mahd, Fron und unversorgte Kühe fehlen. 0 = es reicht.
func days_missing() -> int:
	var me: Dictionary = _view["me"]
	var work: Dictionary = me["work"]
	var need: int = 0
	for kind: Array in [["harvest", FieldsPage.ripe_fields(_view).size()], ["mow", FieldsPage.tall_meadows(_view).size()]]:
		var w: Dictionary = work[kind[0]]
		var n: int = kind[1] - (1 if int(w["next"]) == 0 and kind[1] > 0 else 0)
		need += ceili(maxi(0, n) / float(w["batch"])) * int(w["days"])
	if me["corvee"] == "open":
		need += int(data["rules"]["lord"]["corvee_days"][_view["season"]])
	for cow: Dictionary in CowsPage.hungry(me["cows"]):
		need += int(cow["care_days"])
	return maxi(0, need - int(me["days"]))


## Fehlt gerade Saat, und reicht das Geld, um welche zu kaufen?
func can_buy_seed() -> bool:
	var sow: Dictionary = Words.sowing(data, _view)
	return not sow.is_empty() and sow["empty"] > sow["fits"] and Words.affordable(data, _view, sow["good"]) >= int(sow["one"])


## Vom Acker aus in den Kauf, die Menge steht schon auf dem, was fehlt.
func buy_seed() -> void:
	yard.use("fields", "seed_buy")


## Was mit dem Feierabend verfällt. Davor wird gewarnt, gesperrt wird nichts. Vor unversorgten Kühen immer.
func lost_work() -> Array:
	return open_work(false).filter(func(w: Dictionary) -> bool: return w["id"] == "care" or w["lost"] and w["id"] in ["mow", "corvee", "harvest", "sow", "seed", "food", "hay", "fodder"])


## Aus der Warnung dorthin, wo es zu tun ist, auf demselben Weg wie aus „Das steht an“.
func go_to_work(w: Dictionary) -> void:
	yard.to_work(w)


## Der Punkt einer Auswahl, mit dem sich fehlendes Korn kaufen lässt. Reicht das Geld für keinen Scheffel, führt er wie bei
## der Saat zum Verkaufen. {} = kein Korn zu kaufen, oder es gibt auch nichts zu verkaufen. Die Saat selbst kauft to_work,
## hier steht für sie nur der Weg ohne Geld.
func grain_way(w: Dictionary) -> Dictionary:
	if w["id"] == "seed" and not can_buy_seed():
		var sell: Dictionary = FieldsPage.sell_way(self, _view, Words.sowing(data, _view)["good"])
		return sell if sell["reason"] == "" else {}
	if not w.has("buy"):
		return {}
	var good: String = w["buy"][0]
	if not grain_broke(w):
		return Places.option("grain_buy", "ui_sack", Texts.say("UI_BUY_SEED", {"good": Words.good(good)}), {"list": "goods_buy", "tile": good, "count": true, "amount": w["buy"][1]})
	var way: Dictionary = FieldsPage.sell_way(self, _view, good)
	return way if way["reason"] == "" else {}


func grain_broke(w: Dictionary) -> bool:
	return w.has("buy") and Words.affordable(data, _view, w["buy"][0]) == 0


func bailiff_waits() -> bool:
	var b: Dictionary = _view["bailiff"]
	return not b.is_empty() and b["answer"] == ""


func visit_bailiff() -> void:
	end_after_bailiff = false
	yard.pause()
	bailiff.open(_view)
	Rumble.play("knock")
	Sound.play("tuer_holz")


## Ohne Antwort ist auch der Wunsch nach Feierabend hinfällig.
func leave_bailiff() -> void:
	bailiff.close()
	var go_on: bool = end_after_bailiff
	end_after_bailiff = false
	refresh_now()
	if go_on and not bailiff_waits():
		quiet_until = Time.get_ticks_msec() + QUIET_MSEC
		end_day()


## Aus der Warnung vor dem Feierabend: zum Speicher ins Verkaufen.
func go_sell() -> void:
	yard.choose("goods")
	yard.command("a")
	yard.command("a")


## Was noch offen ist und Geld, Ernte oder Vieh kostet, wenn es liegen bleibt: [{id, text, place, lost}]. Das
## Dringendste zuerst. lost = nach dem Feierabend ist die Gelegenheit vorbei und es lässt sich noch tun. buy = [Ware, Menge],
## wenn nur Korn zu kaufen ist. planned: beim Essen zählt mit, was heute noch gesät und geerntet werden kann.
func open_work(planned: bool = true) -> Array:
	var me: Dictionary = _view["me"]
	var season: int = _view["season"]
	var out: Array = []
	var add: Callable = func(id: String, text: String, place: String, lost: bool = false) -> void:
		out.append({"id": id, "text": text, "place": place, "lost": lost})
	var lack_days: int = days_short()
	if lack_days > 0:
		add.call("days", Texts.say("UI_OPEN_DAYS", {"n": lack_days}), "people")
	var ripe: int = FieldsPage.ripe_fields(_view).size()
	if ripe > 0:
		add.call("harvest", Texts.say("UI_OPEN_FIELDS", {"n": ripe}), "fields", true)
	var tall: int = FieldsPage.tall_meadows(_view).size()
	if tall > 0:
		var enough: bool = int(me["days"]) >= int(me["work"]["mow"]["next"])
		add.call("mow", Texts.say("UI_OPEN_MEADOWS" if enough else "UI_OPEN_MEADOWS_NO_DAYS", {"n": tall}), "meadows", true)
	var sow: Dictionary = Words.sowing(data, _view)
	if not sow.is_empty() and sow["empty"] > 0:
		# Ein Feld, das nach Plan jetzt dran ist, bleibt sonst das ganze Jahr leer, im Frühling wie im Herbst: Was
		# heute nicht gesät wird, gehört in der nächsten Jahreszeit nicht zur anderen Sorte. Brache zählt nicht.
		var lost: bool = int(me["days"]) >= int(me["work"]["sow"]["next"])
		if sow["fits"] > 0:
			add.call("sow", Texts.say("UI_OPEN_SOW", {"n": sow["fits"], "good": "GOOD_" + str(sow["good"]).to_upper()}), "fields", lost)
		if sow["empty"] > sow["fits"]:
			add.call("seed", Texts.say("UI_OPEN_SEED_BUY" if can_buy_seed() else "UI_OPEN_SEED", {"n": sow["lack"], "good": "GOOD_" + str(sow["good"]).to_upper()}), "fields", lost)
	if me["corvee"] == "open":
		add.call("corvee", Texts.say("UI_OPEN_CORVEE"), "lord", true)
	var fed: Dictionary = Words.fodder_now(_view)
	var fodder: Array = Words.fodder_missing(_view, fed)
	var lacking: bool = fed["lack"].values().any(func(n: int) -> bool: return n > 0)
	var named: bool = (lacking and season == 2 and planned or season == 3) and fodder.any(func(p: Array) -> bool: return p[0] != "hay")
	var food: Dictionary = Words.meal(data, _view, planned)
	# Nennt das Winterfutter schon Korn, ist das Essen darin enthalten: keine zweite, abweichende Zahl.
	if not food.is_empty() and not named:
		add.call("food", Texts.say("UI_OPEN_FOOD", {"n": food["n"], "money_text": Texts.money(food["money"], "SHORT")}), "goods", true)
		out[-1]["buy"] = [food["good"], food["n"]]
	var hungry: int = CowsPage.hungry(me["cows"]).size()
	if hungry > 0:
		add.call("care", Texts.say("UI_OPEN_COWS", {"n": hungry}), "cows")
	# Zu Martini zählt der Zins schon, bevor der Vogt da war.
	var short: int = Words.short(data, _view)
	if season == 2 and (bailiff_waits() or (_view["bailiff"] as Dictionary).is_empty()):
		short = maxi(0, Words.due_sum(data, _view) + Words.rent_ahead(_view) - int(me["money"]))
	if short > 0:
		add.call("money", Texts.say("UI_OPEN_SHORT", {"money_text": Texts.money(short, "SHORT")}), "goods")
		if season == 2:
			out.push_front(out.pop_back())
	# Im Sommer zeigt das Mähen den Weg, ab Herbst hilft nur noch zukaufen oder eine Kuh weniger.
	if season >= 2:
		var missing: String = Words.amounts(fodder)
		var before: int = out.size()
		if lacking:
			add.call("hay", Texts.say("UI_OPEN_HAY" if int(fed["share"]["hay"]) == 100 else "UI_OPEN_FEED", {"what": missing}), "hay", season == 3)
		elif season == 3 and missing != "":
			# Im Winter wird gefüttert: Was dann an Saat oder Essen fehlt, ist weg.
			add.call("fodder", Texts.say("UI_OPEN_FODDER", {"what": missing}), "hay", true)
		if out.size() > before and fodder[0][0] != "hay":
			out[-1]["buy"] = fodder[0]
	if int(me["stock"]["milk"]) > 0:
		add.call("milk", Texts.say("UI_OPEN_MILK", {"n": me["stock"]["milk"]}), "cows")
	return out


# --- Anzeige ----------------------------------------------------------------------------------------

## Baut im nächsten Bild neu auf. Sofort ginge nicht: Der gedrückte Knopf steckt noch in seinem eigenen Signal.
func refresh() -> void:
	_dirty = true


func refresh_now() -> void:
	_dirty = false
	_view = play.view(viewer)
	_remember()
	if bailiff.visible:
		return
	sheep.show_round(viewer, round_now())
	yard.show_view(_view)
	if trade.visible:
		trade.show_view(_view, not locked())


## Hält zu Beginn jeder Runde fest, was da war.
func _remember() -> void:
	var mark: Dictionary = _marks.get(viewer, {})
	var me: Dictionary = _view["me"]
	var level: int = me["talents"]["level"]
	if not mark.is_empty() and level > int(mark["level"]):
		Sound.play("stufe_auf", 0.5)
		mark["level"] = level
	if not mark.is_empty() and int(mark["round"]) == int(_view["round"]):
		return
	if not mark.is_empty():
		# Nach der Feierabendglocke kräht der Hahn den neuen Tag ein.
		Sound.play("hahn_1", 1.5)
	var now: Dictionary = {"money": me["money"], "days": me["days"], "manure": me["manure"], "reputation": me["reputation"], "favor": me["favor"]}.merged(me["stock"])
	_marks[viewer] = {"level": level, "round": _view["round"], "now": now, "before": mark.get("now", {})}


## Veränderung seit Beginn der letzten Runde. Leer in der ersten Runde und gleich nach dem Laden.
func changes() -> Dictionary:
	var before: Dictionary = (_marks.get(viewer, {}) as Dictionary).get("before", {})
	var me: Dictionary = _view["me"]
	var out: Dictionary = {}
	for key: String in before:
		out[key] = int(me[key] if me.has(key) else me["stock"][key]) - int(before[key])
	return out


## Letzte Meldung oder das Wetter: [Symbol, Text]
func last_event() -> Array:
	var list: Array = play.feed[viewer]
	return ["ui_k_wetter", Texts.say("WEATHER_" + str(_view["weather"]).to_upper())] if list.is_empty() else ["ui_k_krug", Words.event(list[-1])]


func last_lines(n: int) -> String:
	return "\n".join((play.feed[viewer] as Array).slice(-n).map(Words.event))


## Alles, was es in dieser Runde zu wissen gab, neueste zuerst.
func news() -> Array:
	var out: Array = (play.feed[viewer] as Array).slice(-NEWS_LINES).map(Words.event)
	out.reverse()
	out.append(Texts.say("WEATHER_" + str(_view["weather"]).to_upper()))
	if not (_view["rumour"] as Dictionary).is_empty():
		out.append(Words.rumour(_view["rumour"]))
	return out


## Wo man gerade ist, für Hilfe und Protokoll.
func where() -> String:
	return "bailiff" if bailiff.visible else "market" if trade.visible else yard.at


func every_button() -> Array[Button]:
	return bailiff.buttons.duplicate() if bailiff.visible else trade.every_button() if trade.visible else ([] as Array[Button])
