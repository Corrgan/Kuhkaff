# Schnittstelle zum Spielkern

Für alle, die Bedienung, Netz oder eigene Computerspieler bauen. Der Kern in `core/` kennt keine Szenen, Dateien oder Uhren.
Er nimmt Züge an, rechnet und gibt je Hof eine Sicht heraus.

| Ordner | Aufgabe |
|---|---|
| `core/` | Regeln, Zustand, Sicht. Einstieg: `core/game.gd` |
| `control/` | Wer einen Hof steuert: `human.gd`, `rule_ai.gd`; `session.gd` verbindet sie mit dem Kern |
| `io/` | Daten laden (`data_loader.gd`), Texte (`texts.gd`), Spielstände (`saves.gd`), Protokoll und Fehlerbericht (`journal.gd`, `report.gd`, `privacy.gd`; siehe [fehlerbericht.md](fehlerbericht.md)) |
| `ui/` | die Bedienung; Einstieg `ui/main.gd`, die laufende Partie steckt in `ui/match.gd` |
| `assets/` | Bilder und Schriften, siehe „Bilder austauschen“ |
| `data/lehnszeit/` | alle Zahlen und Inhalte |
| `locale/de.po` | alle Sätze |
| `tools/`, `tests/` | Probepartien und Tests |

Eingebunden wird mit `preload`, es gibt keine globalen Klassennamen. Dadurch läuft alles auch ohne vorherigen Import im Editor.

## Partie anlegen

```gdscript
const Loader := preload("res://io/data_loader.gd")
const Texts := preload("res://io/texts.gd")
const Session := preload("res://control/session.gd")

var loaded: Dictionary = Loader.load_epoch("res://data/lehnszeit")      # zweites Argument: Liste von Mod-Ordnern
Texts.setup(loaded["texts"])
if not loaded["ok"]:
	for e in loaded["errors"]: print(Texts.say(e["key"], e["args"]))

var made: Dictionary = Session.start(loaded["data"], {
	"seed": 7,
	"farms": [                                       # 4 bis 8
		{"name": "Hof Achterdiek", "control": "human", "shirt": 6, "figure": 1, "person": "Femke",   # Hemdfarbe, Gestalt, Vorname
			"look": {"hat": "sonnenhut", "hair": "zoepfe", "beard": "", "hair_color": "blond"},      # Hut, Haare, Bart, Haarfarbe
			"nature": "mule"},                                                                       # Eigenart
		{"name": "Hof Moorkamp", "control": "rule", "character": "geizhals", "shirt": 1},
		{"name": "Hof Windschief", "control": "rule", "character": "zocker", "shirt": 2},
		{"name": "Hof Plietsch", "control": "rule", "character": "kuhnaerrin", "shirt": 3},
	],
	"rounds": 40,                                    # 4 bis 60
	"goal": {"type": "estate"},                      # estate, richest, breeder, race (race braucht "target" in Pfennig)
	"debug": false,                                  # true: Verborgenes ist über game.hidden() lesbar, die Partie bleibt gekennzeichnet
})
# made = {ok, reason, session}; reason als Satz: Texts.reason(made["reason"])
var session: Session = made["session"]
```

`figure`, `person` und `look` sind freiwillig. `figure` ist die Gestalt des Kopfs (0 bis 7), sie legt auch fest, ob es eine Frau oder ein Mann ist.
`person` ist der Vorname und muss in `names.json` in der passenden Liste stehen, "" heißt würfeln. Ohne `figure` folgt die Gestalt aus dem Hemd,
und das Geschlecht wird gewürfelt. `look` ist das Aussehen und braucht `figure`: immer alle vier Felder, erlaubt ist, was `Looks.choices(figure, Feld)` in `core/looks.gd`
nennt. `hat` und `beard` "" heißt ohne, `hair` ist nie leer. `hair_color` "" ist die eigene Farbe der Gestalt, sonst gilt sie für Haar und Bart. Ohne
`look` sieht die Gestalt aus wie gezeichnet (`Looks.USUAL`). Was nicht passt, lehnt der Kern mit `config_farm` ab, im Spielstand mit `save_broken`.
Am Zufall der Partie ändert nichts davon etwas: Gleicher Startwert, gleiche Kühe, gleicher Markt.

`nature` ist die Eigenart und ebenfalls freiwillig: eine aus `Talents.natures(data)` in `core/talents.gd`, "" oder weggelassen heißt keine. Als Einzige dieser Angaben ändert sie
die Regeln für den Hof, siehe „Chancen und Fähigkeiten“. Der Kern nimmt sie auch für Computerhöfe an (zum Messen), das Startbild gibt ihnen keine.

## Ablauf

`session.step()` fragt den Hof, der dran ist, und führt seine Züge aus. `false` heißt: Es geht gerade nicht weiter, weil ein Mensch
überlegt oder die Partie vorbei ist (`game.is_over()`). Die Bedienung macht je Bild oder je Klick:

```gdscript
session.controllers[0].submit({"farm": 0, "type": "care", "cow": 1})  # Zug des Menschen ablegen
while session.step(): pass                                          # bis wieder ein Mensch gefragt ist
show(session.game.view(0))                                          # Anzeige nur aus der Sicht füttern
```

Nach jedem Schritt liegt in `session.last_result` das Ergebnis: `{ok, reason, events}`. `session.log` ist das Zugprotokoll, damit
lässt sich die ganze Partie nachspielen: `control/replay.gd`, Werkzeug `tools/replay.gd`. Was eine Sitzung mit `Session.start` begonnen hat,
steht in `session.origin`, und `session.marks` sammelt je Runde einen Prüfwert (ohne Hofnamen gerechnet). Sitzen mehrere Menschen an einem Rechner, zeigt `view(n)` immer nur, was Hof n wissen darf.

**Regel:** Die Bedienung liest nie `game.state`. Dort stehen geheime niedrigste Preise und echte Kuhwerte.

## Der Kern direkt

| Aufruf | Wirkung |
|---|---|
| `game.view(hof)` | Sicht des Hofs, eigene Kopie |
| `game.legal_moves(hof)` | alle erlaubten Züge; Zahlen als Bereich (`qty_min`/`qty_max`, ebenso `amount`, `price`, `floor`), Kühe einzeln |
| `game.check(zug)` | `""` oder Grund, ohne etwas zu ändern – für ausgegraute Knöpfe |
| `game.apply(zug)` | führt aus: `{ok, reason, events}`; bei Ablehnung bleibt alles, wie es war |
| `game.current_farm()` | wer dran ist, -1 nach dem Ende |
| `game.to_json()`, `Game.from_json(data, text)` | Speichern und Laden, auch mitten in einer Runde |
| `session.to_data()`, `Session.from_data(data, stand)` | dasselbe samt Zugprotokoll und Gedächtnis der Computerhöfe |
| `game.hidden()` | wahre Werte und geheime Preise, nur in Debug-Partien, sonst leer |
| `game.state_hash()` | Prüfwert: gleicher Startwert und gleiche Züge ergeben denselben |

Geld ist immer in Pfennig (12 = 1 Groschen), Alter in Jahreszeiten. `Texts.money(231)` ergibt „19 ₲ 3“.
Ereignisse und Meldungen haben die Form `{key, args}` und werden mit `Texts.say(key, args)` zum Satz.
Züge aus JSON vorher durch `Canon.parse` (`core/canon.gd`) schicken, denn Godot macht aus JSON-Zahlen Kommazahlen, und die lehnt der Kern ab.

## Züge

Jeder Zug trägt `farm` und `type`. Fehlende oder zusätzliche Felder führen zur Ablehnung.

| type | Felder | Wann |
|---|---|---|
| `sow` | `field`, `crop` („oats“, „rye“) | Hafer im Frühling, Roggen im Herbst |
| `harvest`, `mow` | `field` bzw. `meadow` | Sommer |
| `manure` | `field` | immer, wenn genug Mist da ist |
| `care` | `cow` | jede erwachsene Kuh, jede Runde |
| `corvee` | `mode`: „work“ oder „pay“ | Sommer, Herbst |
| `buy_good`, `sell_good` | `good`, `qty` | immer; höchstens `trade.max_qty` (500) je Zug. Heu zählt in Bund, zwölf sind ein Fuder |
| `hire_laborer` | – | Sommer, Herbst |
| `hire_hand` | – | Herbst, für das ganze Folgejahr |
| `buy_land` | `kind`: „field“ oder „meadow“ | Winter, vom Lehnsherrn, ein Stück je Hof und Winter, mit dem Hof-Talent `hb_land` zwei; gehört ihm sofort |
| `list_land` | `plot`, `price`, `floor` | immer; ein eigenes Stück anderen Höfen anbieten, beide Preise mindestens `sale_min`. Noch einmal ändert das Angebot |
| `unlist_land` | `plot` | Angebot zurückziehen |
| `take_land` | `plot` | Winter, vom Nachbarn zum genannten Preis; zählt mit `buy_land` zusammen |
| `bid_land` | `plot`, `amount` | Winter, das eine Gegengebot je Stück und Runde |
| `buy_cows` | `cows` (Liste) | kauft eine oder mehrere angebotene Kühe zum genannten Preis, alle oder keine |
| `bid_cow` | `cow`, `amount` | das eine Gegengebot je Kuh und Runde; die Antwort kommt sofort als Ereignis |
| `look` | `cow` | genauer ansehen, 1 Arbeitstag |
| `sell_cows` | `cows` (Liste) | sofort an den Viehmarkt; jede drückt den Preis für die nächste |
| `list_cow` | `cow`, `price`, `floor`, `told` | anderen Höfen anbieten; `told` sind die genannten Macken, der Rest gilt als verschwiegen. Noch einmal ändert das Angebot |
| `unlist_cow` | `cow` | Angebot zurückziehen |
| `bailiff` | `answer`: „honest“, „bad_year“, „hide_cow“, „ham“ | Herbst, einmal; gewürfelt und gezahlt wird sofort, soweit das Geld reicht, der Rest beim Abschluss. Wer nichts sagt, zahlt dann ehrlich |
| `buy_tool` | `tool` | immer, beim Schmied; jedes Stück einmal, kostet keine Arbeitstage |
| `build` | `building` | immer, in der Zimmerei; Geld und Arbeitstage sofort, fertig nach dem Abschluss dieser Runde. Ein Bau zur Zeit |
| `repair` | `buildings` (Liste) | flickt ein oder mehrere Gebäude, alle oder keins |
| `take_contract` | `contract` | Zettel im Kontor annehmen, höchstens zwei gleichzeitig, mit dem Hof-Talent `hb_orders` drei |
| `deliver` | `contract`, `qty`, `cow` | liefern, auch in Teilen. `cow` ist bei Waren 0. Bei einem Kuh-Auftrag ist `qty` 1 und `cow` die Kuh |
| `post_contract` | `good`, `qty`, `price`, `due_in` | eigenen Zettel aushängen; `price` für alles zusammen wird hinterlegt. `due_in` 0 = noch diese Jahreszeit |
| `withdraw_contract` | – | eigenen Zettel abnehmen, solange ihn keiner angenommen hat |
| `learn` | `talent` | immer, wenn ein Punkt frei ist |
| `learn_hof` | `talent` | immer, wenn ein Hofpunkt frei ist; Gründe `no_such_talent`, `talent_full`, `row_locked`, `no_points` |
| `relearn` | – | alle Punkte des Bauern zurück, gegen Geld; der Baum des Hofs bleibt |
| `use_master` | `talent`, `cow` | aktives Meisterstück, einmal je Jahr; `cow` 0, wenn keine Kuh gemeint ist |
| `propose` | `suitor`, `present`, `dance`, `brag` | ledig, ein Versuch je Jahreszeit |
| `apprentice` | `child`, `trade` („smith“, „carpenter“, „office“, „official“), `bribe` | Kind ab 8 Runden |
| `choose_heir` | `child` | nach einem Todesfall; bis dahin geht nichts anderes |
| `plan_field` | `field`, `crop` („oats“, „rye“, „rest“, "") | was die Kinder auf dem Feld säen sollen |
| `set_wish` | `good`, `price` | ab diesem Preis verkauft ein Kontorlehrling; 0 = nie |
| `feed` | `rye`, `oats` | Herbst und Winter; Winterfutter für den ganzen Stall. Anteile am Bedarf in Prozent, in Zehnerschritten, zusammen höchstens 100, der Rest ist Heu. Nach dem Winterabschluss gilt wieder nur Heu |
| `buy_sideline` | `sideline` | freier Platz, jede Sache einmal |
| `clear_sideline` | `sideline` | Platz freimachen, ohne Geld zurück |
| `end_turn` | – | nächster Hof; nach dem letzten kommt der Abschluss |

Auf ein Gegengebot folgt `BID_YES` (gekauft), `BID_NO` (genannter Preis gilt weiter) oder `BID_INSULT` (diese Kuh ist für diesen Hof
in dieser Runde weg). Verkauft ein Hof an einen anderen, erfährt er es im Bericht des nächsten Abschlusses (`CLOSE_COW_SOLD`).
Bei Land heißt es `LAND_TRADED`, `LAND_BID_NO`, `LAND_BID_INSULT` und `CLOSE_LAND_SOLD`. Was auf dem Stück ist, geht mit, auch die Wintersaat.
Abgelehnt wird mit `no_such_plot`, `last_field` (der letzte Acker bleibt), `price_too_low`, `floor_above_price`, `not_listed`, beim Kauf mit
`land_closed`, `land_limit`, `farm_full`, `seller_done` und `already_bid`.

## Die Sicht

| Feld | Inhalt |
|---|---|
| `round`, `rounds`, `season` (0 Frühling bis 3 Winter), `year`, `phase`, `current`, `order` | Stand der Partie |
| `weather`, `rumour`, `report` | Neuigkeiten; `report` sind die Meldungen des letzten Abschlusses, nur eigene und öffentliche |
| `harvest_grade` | 0 schlecht, 1 mittel, 2 gut; im Frühling -1 |
| `market` | je Gut `price` in Pfennig für `lot` Stück (Heu: 12 Bund, sonst 1), `level` (10000 = üblich), Auf- und Abschlag für diesen Hof |
| `me` | eigener Hof: Geld, Tage, Lager, Felder, Wiesen, Kühe, Gunst, Ansehen, Zins, Lohn |
| `me.fields[]`, `me.meadows[]` | jedes Stück mit eigener Nummer `id`, die auch beim Verkauf bleibt, und `sale` ({} oder `price`, `floor`) |
| `me.cows[]` | bekannte Kühe mit allen Werten, Tierart `kind` (bisher immer `cow`), `day_price` (zahlt der Markt heute) und `sale` ({} oder `price`, `floor`, `told`); frisch gekaufte (`revealed` = false) nur mit `info`, dem Wissen vom Kauf |
| `bailiff` | nur im Herbst, sonst {}. Vor der Antwort `choices[]`: `id`, `safe`, `percent` (genau damit wird gewürfelt), `parts` (woraus sich die Chance ergibt), `good`/`bad` = was zu zahlen ist, wenn es klappt oder nicht. Danach `answer`, `caught` und `bill` |
| `me.cows[].well_fed` | so viel Prozent mehr Milch gibt sie bis zum nächsten Winterabschluss, weil im letzten Winter gemischt gefüttert wurde, 0 = nichts; nur bei bekannten Kühen |
| `me.fodder` | Winterfutter, siehe unten |
| `me.tools`, `me.work` | eigene Ausrüstung; je Arbeit (`sow`, `harvest`, `mow`, `manure`) `days` je Arbeitsgang, `batch` = Felder oder Wiesen je Arbeitsgang, `next` = was das nächste Stück kostet (0, wenn der letzte Arbeitsgang noch reicht) |
| `smith`, `carpenter`, `office` | alles für die Anzeige an diesen Orten, siehe unten |
| `land` | je `field` und `meadow`: `free` und `total` (Vorrat des Lehnsherrn), `price` (eigener Preis), `full_price` (ohne Gunst), `sale_min` (das Wenigste unter Höfen), `reason`. Dazu `offers[]`, was andere Höfe anbieten: `plot`, `owner`, `kind`, `price`, `soil`, `crop`, `manured`, `bid_done`, `reason` (für `take_land`). Der niedrigste Preis steht nie dabei |
| `farms[].buildings` | je Gebäude `level`, `condition` (0 gut bis 3 baufällig), `site` (Gerüst steht); das sehen alle |
| `farms[]` | Öffentliches über alle Höfe, auch `figure` (Gestalt), `look` (Hut, Haare, Bart, Haarfarbe), `shirt` (Hemdfarbe) und `shirt_check` (1 = riesige Karos bis 8 = winzige) |
| `traders[]` | Name, Typ, `attitude` (-1 nachtragend, 0, 1 freundlich) |
| `offers[]` | alles, was zu haben ist. Vom Markt: `trader` ≥ 0, von einem Hof: `owner` ≥ 0. `adult` = kein Kalb, `ask` = genannter Preis, `spans` = Alter, Milch, Gesundheit und nach dem Hinsehen Gemüt als `from`/`to`, mit `said` = nur laut Verkäufer, `told` = zugegebene, `found` = selbst entdeckte Macken, dazu `looked`, `bid_done`, `blocked` |
| `ranking` | nach dem Ende: Liste aus `[Punkte, Hof]`, Lebende vor Gefallenen. Sind alle gefallen, gibt es keinen Sieger (Meldung `GAME_OVER_NOBODY`) |

`bill` ist die Rechnung des Vogts in Pfennig: `rent` (Zins nach Nachlass), `fine` (Strafe), `cost` (Schinken), `total` als Summe und `cut` als
Nachlass. Sie steht mit der Antwort fest. `paid` ist davon schon abgebucht, `open` wird noch beim Abschluss fällig. Die Meldung zur Antwort
heißt bei offenem Rest `BAILIFF_…_PART` (mit `money`, `paid`, `open`); in `CLOSE_RENT…` ist `money` die ganze Rechnung und `early`, falls
vorhanden, der schon vorher gezahlte Teil. Chancen, Misstrauen und die Antwort eines Hofs sehen andere nicht, nur wer erwischt wurde, steht im Dorftratsch.

Der niedrigste Preis (`floor`) steht nur in der Sicht des Hofs, der ihn festgelegt hat. `tests/test_trade.gd` und `tests/test_view.gd` wachen darüber.

## Winterfutter

`me.fodder` rechnet mit der geltenden Verteilung: `share` = Prozent je Ware (`hay`, `rye`, `oats`), `need` = was je Ware jetzt im Lager liegen
müsste, der Schwund bis zum Winter eingerechnet, `lack` = was davon fehlt, beim Getreide erst nach dem Essen der Leute. `want` = so viel Korn soll beim
Füttern in den Trog, `eaten` = Roggen, den die Leute vorher noch essen, wenn das Vieh welchen bekommt. `milk` und `health` sind der
Bonus in Prozent und Punkten, wenn alles da ist, `milk_now` und `health_now` der mit dem Lager von heute. `reason` ist leer oder der Grund, warum sich gerade
nichts wählen lässt, `bundles` der ganze Bedarf in Bund Heu. Jede andere Verteilung rechnet `Fodder.offer` aus derselben Sicht. Vor dem Herbst fehlt
nichts, die Ernte kommt ja noch. Gerechnet wird nur mit bekannten Macken. Was die Wahl an Getreide braucht, steht auch in `me.reserve[ware].fodder`. Was für Saat und Küche bleiben muss und was dafür
fehlt, rechnen `Reserve.beside` und `Reserve.missing`. Die
Zahlen liegen in `rules.json` unter `fodder`, die Rechnung in `core/fodder.gd`.

Der Bonus richtet sich nach m, dem kleineren der beiden Teile Heu und Getreide (0 bis 50): Milch `milk_percent` × m / 50, Gesundheit `health` × m / 50.
Es zählt, was wirklich im Trog war. `legal_moves` nennt je Anteil Roggen einen Zug mit `oats_min` und `oats_max`.
Im Bericht: `CLOSE_FED` (Heu), `CLOSE_FED_GRAIN`, `CLOSE_WELL_FED` (`milk` und `health` in Prozent) und `CLOSE_FED_SHORT` (weniger Bonus als gewählt).

## Schmied, Zimmerei, Kontor

Je Ort steht in der Sicht fertig, was angezeigt wird. `reason` ist überall leer, wenn der Zug jetzt geht, sonst der Grundschlüssel für
`Texts.reason`. Ob der Hof überhaupt dran ist, prüft weiter `game.check`. `effects` sind Paare `{key, args}` für `Texts.say`, in `args` stehen
`before` und `after`. **Arbeitstage nie aus `rules.work` anzeigen, sondern aus `me.work`**, sonst stimmen sie nach einem Kauf nicht mehr.

`view["smith"]["tools"][]`:

| Feld | Inhalt |
|---|---|
| `id`, `price`, `owned`, `reason` | Name als Text: `TOOL_…` |
| `effects` | vorher und nachher; bei gekauften Stücken steht in `before`, wie es ohne sie wäre |

`view["carpenter"]`:

| Feld | Inhalt |
|---|---|
| `buildings[]` | `id` (Text `BUILDING_…`), `level`, `condition` (0 bis 3), `condition_id` (Text `CONDITION_…`), `site` = hier steht das Gerüst |
| `buildings[].build` | nächster Ausbau: `level`, `price`, `days`, `reason`, `effects`; {} = mehr geht nicht |
| `buildings[].repair` | `price`, `days`, `reason`, `effects`; {} = nichts zu flicken |
| `site` | Gebäude im Bau oder "" |
| `repair_all` | „alles flicken“: `buildings` (so in den Zug `repair`), `price`, `days`, `reason` |

`view["office"]`:

| Feld | Inhalt |
|---|---|
| `notices[]` | hängende Zettel, `reason` gilt fürs Annehmen |
| `held[]` | angenommene Aufträge, `reason` gilt fürs Liefern; dazu `open` = was noch fehlt und `qty_max` = was davon jetzt gleich hin kann |
| `own` | eigener Zettel, {} = keiner; dazu `taken`, `reason` gilt fürs Abnehmen |
| `post` | `reason` = warum gerade kein eigener Zettel geht, `due_max` je Ware = längste Frist |
| `held_max`, `done`, `failed`, `reputation_done`, `reputation_failed`, `own_value_min` | Obergrenze, Zähler des Hofs, Ansehen für erfüllt und geplatzt, Tageswert, ab dem ein eigener Zettel dem Lieferanten Ansehen bringt |

Jeder Zettel hat `id`, `owner` (-1 = aus dem Dorf, sonst der Hof), `good` („cattle“ = eine Kuh), `qty`, `delivered`, `price` für alles zusammen,
`day_value` (Tagespreis derselben Menge heute), `due_in` (0 = nur noch diese Jahreszeit), `counts` (false = bringt weder Ansehen noch Erfahrung), bei Kühen `color` und `max_years`, und `text` als
fertigen Satz `{key, args}`. `cows` nennt die eigenen Kühe, die passen.

Geliefertes liegt im Kontor, bis alles da ist: Erst mit dem letzten Stück gibt es Geld, Ansehen und beim Zettel eines Hofs die Ware für ihn.
Ist die Frist um, ist es weg. Teile meldet `CONTRACT_PART`, den Abschluss `CONTRACT_DONE`, einen geplatzten Auftrag der Bericht mit
`CLOSE_CONTRACT_FAILED` und `CLOSE_CONTRACT_LOST`. Wer einen Zettel ausgehängt hat, liest dort `CLOSE_NOTICE_SERVED` oder `CLOSE_NOTICE_BACK`.

| Ablehnungsgrund | bei |
|---|---|
| `no_such_tool`, `already_owned` | `buy_tool` |
| `no_such_building`, `already_building`, `top_level` | `build` |
| `no_such_building`, `nothing_to_repair`, `under_scaffold` | `repair` |
| `no_such_contract`, `contract_taken`, `own_contract`, `contracts_full` | `take_contract` |
| `no_such_contract`, `bad_quantity`, `more_than_open`, `no_stock`, `no_such_cow`, `cow_too_new`, `wrong_cow` | `deliver` |
| `no_such_good`, `notice_up`, `bad_quantity`, `bad_due`, `goods_spoil` | `post_contract` |
| `no_such_contract`, `contract_taken` | `withdraw_contract` |

Dazu wie überall `no_money`, `no_days` und `move_shape`.

Im Spielstand stehen je Hof `tools`, `work_left` (angefangene Arbeitsgänge), `buildings` (`level`, `condition`, `wear`), `site` und in `stats` die
Zähler `contracts_taken`, `contracts_done`, `contracts_near` (davon für andere Höfe) und `contracts_failed`; alle Zettel liegen in `contracts`.
`wear`, die Runden bis zur nächsten Stufe abwärts, bleibt geheim. Spielstände einer anderen Fassung lehnt der Kern mit `save_format` ab,
nur die aus Testversion Nr. 3 und Nr. 4 (Fassung 10), Nr. 5 (Fassung 11), Nr. 6 (Fassung 12) und Nr. 7 (Fassung 14) lädt er, dazu Fassung 14 mit dem Pferd in den Spieldaten, Fassung 15 und Fassung 16 ohne `heir_even_years` in den Spieldaten. Bis Fassung 15 fehlt `nature`, dort hat keiner eine Eigenart. Bis Fassung 14 fehlen `figure`, `look` und `head.chosen`: Die Gestalt folgt dort aus dem Hemd, sieht aus wie gezeichnet und gilt nicht als ausgesucht. Bis Fassung 12 fehlt der Baum des Hofs:
`hof_xp` beginnt mit den XP des jetzigen Bauern, `hof` leer, `mastered` nach dem, was er gelernt hat. In Fassung 10 fehlen `bill_rent` und `bill_paid`, dort ist beim Vogt
noch nichts gezahlt. Bis Fassung 12 steht an den Tieren keine Art, sie werden alle `cow`. Bis Fassung 11 fehlt der Landvorrat `land` (je Sorte `free`, `total`, `mark` = frei zu Rundenbeginn): Er wird aus dem gebildet, was die
Höfe über den Anfang hinaus haben, und jedes Stück bekommt eine Nummer aus `next_plot`. Eine offene Bitte um Land verfällt. Heu lag in Fudern: Lager, Heuzettel und
offene Meldungen werden mit 12 malgenommen, der alte Bericht entfällt. Die Futterwahl steht auf Heu. Angehoben wird nur
auf genau die ausgelieferten Spieldaten (`HASH_NOW` in `core/game.gd`, wer `data/` ändert, muss ihn nachziehen). Von vorn nachspielen lässt sich so ein Stand nicht mehr.

Die Angebote stehen in `tools.json`, `buildings.json`, `conditions.json` und `contracts.json`, Fristen, Aufschlag und Verfall in `rules.json` unter
`contracts` und `buildings`. In `characters.json` steuern `wish` (Vorlieben in Pfennig), `repair_from`, `contracts`, `contract_bet`, `contract_goods` und
`posts`, wie Computerspieler damit umgehen. `rule_ai.gd` hat dazu `closed`: Arbeitsschritte, die ausfallen, `TOWN` steht für alle drei Orte, mit `feed` füttert er nur Heu.

## Stufen und Talente

`me.talents`: `xp`, `level`, `xp_into`/`xp_next` (Fortschritt zur nächsten Stufe), `points` (frei), `armed` (Handschlag wartet), `free_harvest`,
`relearn` {`price`, `reason`} und `trees[]` mit `id` (Text `TREE_…`), `points`, `full`, `talents[]` (`id`, `row`, `col`, `level`, `max`, `reason`
fürs Lernen, `effect`, `value`, `hint` als Satz) und `masters[]` (dazu `active`, bei aktiven `ready` = Grund oder ""). Namen: `TRAIT_…`.
`farms[].level` sehen alle. `me.seed` = Saatbedarf je Frucht für diesen Hof, `me.hay_percent` = Heubedarf in Prozent, `offers[].floor` nur, wenn
der Hof ihn mit Talent sieht. Ereignisse: `TALENT_LEARNED`, `TALENTS_RESET`, `MASTER_USED`.

Der Baum des Hofs steht für sich: `me.hof` mit `xp` (alles, was auf dem Hof je verdient wurde), `points` (frei), `xp_next` (bei wie viel XP insgesamt
der nächste Punkt kommt, 0 = alle verdient) und `talents[]` (`id`, `row`, `col`, `level`, `max`, `reason` für `learn_hof`, `hint` als Satz mit `n` und
demselben Wert als `money`). `me.mastered` = auf dem Hof wurde je ein Meisterstück gelernt. Ereignis: `HOF_LEARNED`. Andere sehen davon nichts.
Beim Erben und beim Umlernen bleibt alles davon. Im Spielstand: `hof_xp`, `hof` als Liste `{id, level}`, `mastered`. Die Talente stehen in `hof.json`,
Punktkurve und Reihen in `rules.json` unter `hof`, der Geschmack der Computerspieler in `characters.json` unter `hof_talents`. Was dort bei `on`
stehen darf, sagt `Talents.HOF_ON`; `Talents.effect` zählt beide Bäume zusammen.

## Familie

`me.family`: `head` {`name`, `female`, `years`, `health` 0 gesund, 1 Husten, 2 Bett, `chosen` = vor der Partie ausgesucht, dann zeigt das Familienfenster die Figur; bei Erben false}, `partner` ({} = ledig; `name`, `female`, `kind`, `look`),
`elder` (Elternteil als zweite Kraft nach einem Erbe, sonst ""), `retired` (Mudder auf dem Altenteil), `lead` (was der Kopf gelernt hat),
`heir_due`, `asked`, `children_max`, die Preise `present_price`, `apprentice_price`, `bribe_price`, `dance_days`.

`suitors[]`: `id`, `name`, `female`, `kind` (Text `SUITOR_…`), `tier`, `look`, `dowry` {`money`, `cows`, `calves`, `fields`, `days`},
`choices[]` = alle acht Zusammenstellungen aus `present`/`dance`/`brag` mit `percent`, `parts`, `reason`.

Stirbt der Kopf und es gibt Kinder, ist `heir_due` gesetzt und nur `choose_heir` geht. Ohne Kinder übernimmt sofort Verwandtschaft
(`NEWS_NEPHEW` / `NEWS_NIECE` mit `farm` und `name`), `heir_due` bleibt aus.
Was ein Kind an XP mitbringt, steht in `rules.json` unter `family.heir_even_years`: XP des alten Kopfs mal Alter durch so viele Jahre, höchstens
alles, abgerundet (`Family.heir_xp`). Ausgeliefert sind 6 Jahre. 0 = aus, jeder Erbe beginnt bei null. Verwandtschaft beginnt immer bei null.

`children[]`: `id`, `name`, `female`, `years`, `rounds`, `adult`, `gift`, `learned`, `trade` (gerade in der Lehre), `rounds_left`, `helps`
("" = hilft nicht), `apply[]` je Lehre `trade` (Text `TRADE_…`), `percent`, `parts`, `reason` und `bribe` {`percent`, `parts`, `reason`}.

Außerdem `me.food_need` (Korn, das in der laufenden Jahreszeit aus dem Lager gegessen wird, Gemüsegarten schon abgezogen),
`me.food_by_season` (dasselbe für Frühling, Sommer, Herbst, Winter), `me.spoil_permille` (je Gut, was beim Abschluss vor Füttern und
Essen verdirbt; die Bedarfszahlen sind ohne diesen Verlust), `me.wish`, `farms[].married` und `farms[].children`. Gründe in `parts`: `source` „situation“ mit
`id` house, present, dance, brag, gift, bribe, apprenticed (Text `INFLUENCE_SITUATION_…`) und `source` „reputation“. Was die Helfer getan haben,
steht als `CHORE_…` im Bericht, mit `n`, `money` und `d_<ware>` (Änderung mit Vorzeichen).

## Nebenbei

`me.sidelines`: `slots`, `free`, `offers[]` mit `id` (Text `SIDELINE_…`), `price`, `owned`, `place` (fester Platz 1 bis `slots`, 0 = nicht da; verschiebt sich nicht, wenn ein anderer geräumt wird), `reason` (Kaufen), `clear_reason`, `income[]` und
`grain[]` je Jahreszeit, `weather_low`/`weather_high` (Bienen), `fox_percent`, `bonus`, `bonus_with`, `after_rounds`, `ripe_in`,
`upkeep` (Kosten je Runde) und `days_off` (Arbeitstage weniger je Runde, ab der nächsten).
`farms[].sidelines` sehen alle: je Sache `{id, place}`, in der Reihenfolge der Daten. Jeder Ertrag kommt als `CLOSE_SIDELINE` in den Bericht, `args.sideline` sagt, an welchem Gebäude die Münze
aufsteigt; ein Fuchs als `CLOSE_FOX`.
Der Unterhalt geht als Letztes ab, nach einer Pleite, und nimmt nur, was noch da ist: `CLOSE_UPKEEP`, `CLOSE_UPKEEP_SHORT` (mit dem gezahlten `money`) oder `CLOSE_UPKEEP_NONE`.
Nur das Pferd (`horse`) hat einen. Dazu kommt je Runde einer der Sätze `CLOSE_HORSE_1` bis `CLOSE_HORSE_5` mit `name` aus der Familie, am Partieende `GAME_OVER_HORSE`.

## Chancen und Fähigkeiten

`core/chance.gd` rechnet eine Chance aus einem Grundwert und einer Liste von Einflüssen, alles in ganzen Prozentpunkten und zwischen
Unter- und Obergrenze. Jeder Einfluss hat eine Herkunft: `skill`, `talent`, `perk`, `reputation`, `distrust`, `repeat` oder `situation`.
Das nutzen der Vogt, die Partnersuche und die Lehre. Beim Vogt stehen die Grundwerte in `answers.json`, Einflüsse und Grenzen in `rules.json` unter `bailiff`.

Jeder Hof trägt im Spielstand die Liste `traits` aus `{id, level}`, das sind die gelernten Talente des Bauern (`talents.json`). Daneben steht `nature`, seine Eigenart,
"" = keine. Was eine Eigenart bewirkt, steht in `traits.json`, `kind` ist immer `skill`:

```json
{"id": "mule", "kind": "skill", "effects": [{"on": "bailiff", "answers": [], "value": 8}, {"on": "courting", "answers": [], "value": -8}]}
```

`on` nennt, wofür es gilt, `answers` schränkt auf einzelne Antworten ein (leer = alle), `value` darf negativ sein. Eine Eigenart hat genau zwei Wirkungen: erst den
Vorteil, dann den Nachteil. Erlaubt ist, was in `Talents.ON` und `Talents.HOF_ON` steht, ohne `Talents.NOT_IN_TRAITS`; alles andere meldet `Schema.check`.
„Alte Schule“ verstärkt sie nicht, Umlernen lässt sie stehen und gibt keinen Arbeitstag zurück, und beim Erben bleibt sie.
Die Texte sind `TRAIT_<ID>` (Name), `…_TEXT`, `…_UP` (Vorteil) und `…_DOWN` (Nachteil), beide mit `{n}` aus den Daten. Bei Vogt, Krug und Lehre steht sie als Einfluss `skill`.

`me.nature` ist {} oder `id`, `up` und `down`, die beiden als `{key, args}` für `Texts.say`. Andere Höfe sehen sie nicht, sie steht in keinem `farms[]`.

## Eine ganze Runde als Beispiel

Echte Ausgabe von `tools/example_round.gd` (Startwert 7, Hof 0 ist ein Mensch). Zeilen mit `{` sind die Züge, eingerückt stehen die
Ereignisse als Satz, mit `#` Auszüge aus der Sicht.

```
# Frühling, Tage 20, 60 ₲, Der Frühling ist nass. Die Enten sind zufrieden.
{"cow":1,"farm":0,"type":"care"}
{"cow":2,"farm":0,"type":"care"}
{"crop":"oats","farm":0,"field":2,"type":"sow"}
{"crop":"oats","farm":0,"field":3,"type":"sow"}
{"farm":0,"good":"rye","qty":5,"type":"sell_good"}
    Verkauft: 5 Scheffel Roggen für 6 ₲ 11.
# offers[0] = {"adult":true,"ask":528,"bid_done":false,"blocked":false,"breed":"moor","color":"COLOR_BROWN","found":[],"id":9,"looked":false,"name":"Frauke","owner":-1,"spans":{"age":{"from":36,"said":true,"to":48},"health":{"from":75,"said":true,"to":100},"milk":{"from":240,"said":true,"to":320}},"told":[],"trader":3,"weight":170}
{"cow":9,"farm":0,"type":"look"}
    Frauke genau angesehen. Frauke hat zurückgeguckt.
# offers[0] = {"adult":true,"ask":528,"bid_done":false,"blocked":false,"breed":"moor","color":"COLOR_BROWN","found":[],"id":9,"looked":true,"name":"Frauke","owner":-1,"spans":{"age":{"from":45,"said":false,"to":50},"health":{"from":63,"said":false,"to":75},"milk":{"from":249,"said":false,"to":289},"temper":{"from":70,"said":false,"to":95}},"told":[],"trader":3,"weight":170}
{"amount":422,"cow":9,"farm":0,"type":"bid_cow"}
    „Joa.“ Antje Flink schlägt ein: Frauke für 35 ₲ 2.
{"cow":1,"farm":0,"floor":889,"price":1066,"told":[],"type":"list_cow"}
    Inge steht zum Verkauf, für 88 ₲ 10. Jetzt müssen die Nachbarn nur noch gucken.
{"cow":9,"farm":0,"type":"care"}
# aus office.notices: {"color":"","counts":true,"cows":[],"day_value":183,"delivered":0,"due_in":2,"good":"rye","id":13,"max_years":0,"owner":-1,"price":231,"qty":11,"reason":"","text":{"args":{"good":"GOOD_RYE","money":231,"n":11,"season":"SEASON_2","unit":"UNIT_RYE"},"key":"CONTRACT_GOOD"}}
{"contract":13,"farm":0,"type":"take_contract"}
    Zettel eingesteckt: 11 Scheffel Roggen, spätestens im Herbst, für 19 ₲ 3.
{"contract":13,"cow":0,"farm":0,"qty":2,"type":"deliver"}
    2 Scheffel Roggen im Kontor abgegeben. Fehlen noch 9. Geld gibt es, wenn alles da ist.
{"farm":0,"type":"end_turn"}
# Sommer, 31 ₲ 9, report:
    Frauke hat sich eingelebt. Jetzt weiß man, was man gekauft hat. Macken: 0.
    22 Kannen Milch gemolken.
    Gegessen: 6 Scheffel Roggen.
# state_hash = ede71dbfb1f1489316e43634fd8be9f95490cce17f31c49f09c3abbb63b290f8
```

## Eigene Steuerung einhängen

`control/controller.gd` hat zwei Funktionen: `next_moves(view)` liefert Züge oder ein leeres Array für „noch nicht so weit“,
`rejected(move, reason)` meldet eine Ablehnung. Ein Netz- oder Modellspieler rechnet im Hintergrund und liefert so lange `[]`.
Einhängen: `session.controllers[2] = MeineSteuerung.new()`.

Die Regel-KI trennt `plaene(view)` (gültige Möglichkeiten mit geschätztem Gewinn und Risiko) und `waehle(view, plaene)` (Nummer des
gewählten Plans). Ein Sprachmodell ersetzt später nur `waehle` und fällt bei Zeitablauf auf die Regelwahl zurück. Eingebaut ist keins.

## Daten und Mods

Ein Mod ist ein Ordner mit JSON-Dateien, die so heißen wie die in `data/lehnszeit/`. Listeneinträge mit bekannter `id` ändern einzelne
Felder, neue kommen dazu. Jede Ware braucht `lot` (1 bis 30): `base` und `impact` gelten für so viele Stück. Beim Heu sind das 12 Bund, `base` ist dort also
weiter der Preis je Fuder, `feed_adult` und `feed_young` in `species.json` und `hay_per_meadow` zählen in Bund. Was eine Tierart ausmacht (Gewicht, Wert, Futter, Nachwuchs, Startbestand), steht in `species.json`. In `rules.json` und `names.json` genügt das geänderte Feld. Eigene Sätze gehören in `locale_de.json`.
Beim Laden wird alles gegen `core/schema.gd` geprüft. Skripte, `.tres` und `.pck` lädt das Spiel aus Mods nicht.

## Bilder austauschen

`assets/graphics.json` ordnet jedem Namen seine Dateien in `assets/art/` zu. Größe, Fußpunkt, Vergrößerung und Bewegungen stehen dort
und nicht im Programm. Wer ein PNG ersetzt, ändert nur diesen Eintrag. Die Felder erklärt der Kopf von `ui/art.gd`.
`assets/map.json` legt fest, was wo auf der Karte steht; `things` darf beliebig lang werden, `in` begrenzt etwas auf Jahreszeiten (0 bis 3).

Häuser, Pflanzen, Leute, Tiere, Boden und Wetter kommen aus den Bausteinen der Zeichner. `python3 tools/import_art.py <Ordner> <Ordner mit den Köpfen>` holt alles, was
die Karte nennt, nach `assets/art/lehnszeit/` und schreibt `assets/graphics_lehnszeit.json` neu. Beides nicht von Hand ändern. Wege und Wasser
stehen in `land` als Rasterpunkte (x = 16 · (i − j), y = 8 · (i + j)). Das Werkzeug bricht ab, wenn ein Weg am Wasser liegt, ein Feld
den Weg berührt oder ein Bild nicht zu seinen Maßen passt.

Wer für welchen Hof auf der Karte steht, sagen `figure`, `shirt` und `look` aus der Sicht. `hof_<Gestalt>_<Hemd>-<Karo>` ist die Gestalt ohne Hut, Haare und Bart. Die liegen
als `kopf_<Kennung>` (Hüte) und `kopf_<Kennung>-<Haarfarbe>` (Haare, Bärte) in derselben Tabelle und werden erst im Spiel darübergelegt, von unten nach oben:
Gestalt, Bart, Haare, Hut, beim Grüßenden der Arm (`arm_<Hemd>-<Karo>`). Das macht `Art.farmer`, jede Zusammenstellung einmal, danach liegt sie bereit. Porträt
(`Art.portrait`), Wand im Familienfenster (`Art.wall`) und Hofkarte auf dem Startbild (`Art.face`) sind Ausschnitte derselben Figur. Wo der Kopf je Einzelbild sitzt,
steht in `head`, die Lage auf dem Kopf in `at`; `greet` nennt das Einzelbild mit gelüftetem Hut und was dann stattdessen auf dem Kopf liegt.
Die Gestalten stehen in `FIGURES`, die Hemdfarben in `SHIRTS` in dem Werkzeug. Beide Nummern liegen im Spielstand:
Neue kommen nur hinten dazu, eine Gestalt auch in `FIGURE_IS_FEMALE` in `core/family.gd` und mit ihrem eigenen Aussehen in `USUAL` in `core/looks.gd`. Neue Hüte, Haare und Bärte
kommen in `choices` ebendort und als `UI_LOOK_<KENNUNG>` in `locale/de.po`. Gefärbt wird nur unter der Maske (`masks`). Die Karos zeigen den Besitz aus der Sicht (`shirt_check`): Stufe 1 und 2 groß, 3 und 4 mittel, ab 5 klein. Kühe haben die Gestalt
ihrer Rasse, die Fellfarbe wird getauscht. Welche Haltung ein Platz auf der Weide bekommt, steht in `cow_poses` der Karte.

Filme wie der Besuch des Vogts sind Bilderbögen (`vogt_*`): Bilder nebeneinander, `columns` je Zeile, `count` insgesamt. Dort steht auch,
wann wer spricht (`says`) und wann welcher Betrag aufsteigt (`pays`).
Das Karo des Vogts bleibt am Bildschirm stehen. Im Bild steht dafür nur Merkfarbe, das Muster zeichnet `ui/plaid.gdshader` nach dem
Eintrag `plaid`: Feldgröße, Farben und das Überkaro mit Abstand, Dicke und Lage, alles in Bildpixeln und je Figur einstellbar.
Einen Betrag mit Münze lässt `ui/amount.gd` aufsteigen: Pfennig, Farbe, Startpunkt. Ausgaben bekommen ein Minus, Einnahmen ein Plus.
Fehlt der Eintrag `bild_handel`, bleibt der Streifen im Handelsfenster leer, sonst ändert sich nichts.
Zu jedem PNG gehört eine `.import`-Datei mit `importer="keep"`, damit Godot die Rohdatei ins fertige Spiel legt.

## Orte und Bedienung des Hofs

`ui/places.gd` beschreibt, was auf einem Ort auszuwählen ist: Ort → Plätze (Gebäude, Land) → Punkte der Auswahl → Kachelfenster. Der Kopf
der Datei erklärt alle Felder. Die Seiten in `ui/pages/` bauen diese Beschreibung aus der Sicht des Hofs, `ui/yard.gd` zeichnet und bedient sie.
Ein neuer Ort ist ein Eintrag in `LOCATIONS` mit Karte, Startplatz und Seiten. Die Kennung eines Platzes ist die Rolle (`role`) auf der Karte.

`ui/hands.gd` macht aus Tasten, Sticks und Triggern einzelne Befehle, `ui/rumble.gd` ist die einzige Stelle für Vibration, `ui/pointer.gd`
die für den Mauszeiger (Bild `zeiger`, `anchor` ist der Klickpunkt). Gezeichnet
wird in Punkten: Ein Punkt ist so groß wie ein Kartenpunkt bei passendem Zoom. Rahmen, Symbole, Tasten und Schriften stehen in
`assets/graphics_oberflaeche.json`; `python3 tools/import_ui.py <Ordner der Entwürfe>` schreibt sie neu. Wie ein neues Fenster oder ein neuer Ort
dazukommt, steht in `docs/oberflaeche.md`.

## Befehle

```
GODOT=/pfad/zu/godot tools/check.sh                      # alles prüfen, Pflicht vor jedem Commit
godot --path .                                           # spielen
godot --headless --path . --script res://tests/run.gd
godot --headless --path . --script res://tests/ui_play.gd -- --device keys   # ganze Partie nur über Eingaben: mouse, keys, pad
godot --headless --path . --script res://tests/ui_round.gd -- --device pad   # jede Tätigkeit auf dem Hof, Trigger, Vibration: pad, keys
godot --headless --path . --script res://tools/replay.gd -- bericht.zip      # Fehlerbericht nachspielen
GODOT=/pfad/zu/godot tools/package.sh                    # Pakete für Linux und Windows nach out/paket/
godot --headless --path . --script res://tools/play.gd -- --seed 7 --farms 4 --story --replay
godot --headless --path . --script res://tools/bailiff.gd                    # lohnt sich Schummeln beim Vogt?
godot --headless --path . --script res://tools/batch.gd -- --games 300 --farms 4 --lineup characters --out out/probe
godot --headless --path . --script res://tools/batch.gd -- --games 300 --probe scythe --out out/sense   # was bringt ein Stück? Vergleich mit --probe none
```
