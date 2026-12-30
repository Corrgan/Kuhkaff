#!/bin/bash
# Prüfung vor jedem Commit. Zeigt alle Fehler, nicht nur den ersten, und liefert dann Rückgabewert 1.
#   tools/check.sh          alles; geprüft wird genau das, was vorgemerkt ist (git add), sonst gilt es als Fehler
#   tools/check.sh --lose   dasselbe ohne die Git-Prüfung, für zwischendurch
# Godot: Umgebungsvariable GODOT oder „godot“ im Suchpfad. So viele Läufe gleichzeitig wie JOBS, sonst einer nach dem anderen. Ausgaben: out/check/
cd "$(dirname "$0")/.." || exit 1
godot=${GODOT:-godot}
command -v "$godot" > /dev/null || { echo "Godot fehlt. Aufruf: GODOT=/pfad/zu/godot tools/check.sh"; exit 1; }
logs=out/check
mkdir -p "$logs" || exit 1
touch out/.gdignore # Godot soll Fotos und Messwerte unter out/ nicht als Spielinhalt einlesen
failed=0

say() { # say <0|1> <Text>
	if [ "$1" -eq 0 ]; then echo "ok      $2"; else echo "FEHLER  $2"; failed=1; fi
}

run() { # run <Name> <Godot-Argumente …>
	local name=$1
	shift
	timeout 900 "$godot" --headless --path . "$@" > "$logs/$name" 2>&1
	echo $? > "$logs/$name.code"
}

clean() { # Rückgabewert 0 und keine Fehlermeldung von Godot
	[ "$(cat "$logs/$1.code")" = 0 ] && ! grep -qE "^(SCRIPT |SHADER )?ERROR|^WARNING|Parse Error" "$logs/$1"
}

# --- Git: Geprüft und eingetragen wird dasselbe, und nichts Fremdes ist dabei
if [ "$1" != --lose ]; then
	git diff --quiet
	say $? "Vorgemerkt ist derselbe Stand, der geprüft wird"
	lost=$(git ls-files --others --exclude-standard)
	[ -z "$lost" ]
	say $? "Keine vergessenen Dateien ${lost//$'\n'/, }"
	allowed='^(core|control|io|ui|tests|tools)/[a-z0-9_/]+\.(gd|gd\.uid|tscn|sh|py|json|gdshader|gdshader\.uid)$|^data/[a-z0-9_/]+\.json$|^locale/[a-z]+\.po$|^docs/[a-z-]+\.md$|^docs/bilder/(\.gdignore|[a-z0-9-]+\.png)$|^assets/(graphics|graphics_[a-z]+|map|map_[a-z]+)\.json$|^assets/art/([a-z]+/)?[a-z0-9_-]+\.png(\.import)?$|^assets/fonts/[A-Za-z-]+\.(ttf|ttf\.import|txt)$|^assets/audio/([a-z0-9_]+\.(wav|ogg)(\.import)?|QUELLEN\.md)$|^(README|CONTRIBUTING|LIZENZEN)\.md$|^LICENSE[A-Za-z0-9.-]*$|^project\.godot$|^export_presets\.cfg$|^\.git(ignore|attributes)$|^\.editorconfig$'
	strange=$(git ls-files | grep -vE "$allowed")
	[ -z "$strange" ]
	say $? "Keine Fremddateien ${strange//$'\n'/, }"
	big=$(git ls-files -z | xargs -0 du -k -- | awk '$1 > 1024 {print $2}')
	[ -z "$big" ]
	say $? "Keine Datei über 1 MB ${big//$'\n'/, }"
	inside=$(git grep -nIE '/home/[a-z]|/tmp/[a-z]|192\.168\.|BEGIN [A-Z ]*PRIVATE KEY' -- . ':!tools/check.sh' | cut -c1-120)
	[ -z "$inside" ]
	say $? "Keine Rechnerpfade, Adressen oder Schlüssel ${inside//$'\n'/, }"
fi

# --- Läufe
"$godot" --headless --path . --import > "$logs/import" 2>&1
echo $? > "$logs/import.code"
clean import
say $? "Projekt lädt ohne Fehlermeldung"
names=(import partie start bedienung runde-pad runde-keys erbe-maus maus plaetze-maus schilder-maus knoepfe zuschauen-maus fuehrung figur-maus hof-pad hof-keys hof-mouse bericht)
suites=()
for f in tests/test_*.gd; do
	f=${f#tests/test_}
	suites+=("${f%.gd}")
	names+=("test-${f%.gd}")
done
jobs_of() {
	for s in "${suites[@]}"; do echo "test-$s --script res://tests/run.gd -- --only test_$s."; done
	echo "partie --script res://tools/play.gd -- --seed 4711 --farms 5 --replay"
	echo "start --quit-after 90"
	echo "bedienung --script res://tests/ui_play.gd -- --device keys --seed 11 --farms 4 --rounds 3"
	for d in pad keys; do echo "runde-$d --script res://tests/ui_round.gd -- --device $d"; done
	# Mit der Maus läuft nur die Erbenwahl einzeln, den Rest deckt die ganze Partie ab.
	echo "erbe-maus --script res://tests/ui_round.gd -- --device mouse --only _heir"
	echo "maus --script res://tests/ui_round.gd -- --device mouse --only _pointer"
	echo "plaetze-maus --script res://tests/ui_round.gd -- --device mouse --only _free_plots"
	echo "schilder-maus --script res://tests/ui_round.gd -- --device mouse --only _tags"
	echo "knoepfe --script res://tests/ui_round.gd -- --device mouse --only _every_button"
	echo "zuschauen-maus --script res://tests/ui_round.gd -- --device mouse --only _fallen_watching"
	echo "fuehrung --script res://tests/ui_round.gd -- --device mouse --only _mudder_leads"
	echo "land-maus --script res://tests/ui_round.gd -- --device mouse --only _land_near"
	echo "anbieten-maus --script res://tests/ui_round.gd -- --device mouse --only _land_offer"
	echo "klang-maus --script res://tests/ui_round.gd -- --device mouse --only _variety"
	echo "figur-maus --script res://tests/ui_round.gd -- --device mouse --only _person"
	echo "wild-maus --script res://tests/ui_round.gd -- --device mouse --only _lost"
	for d in pad keys mouse; do echo "hof-$d --script res://tests/ui_hof.gd -- --device $d"; done
	echo "bericht --script res://tests/ui_report.gd"
	echo "kacheln --script res://tests/ui_tiles.gd"
}
export godot logs
export -f run
jobs_of | xargs -P "${JOBS:-1}" -I{} bash -c 'run {}'

for s in "${suites[@]}"; do
	grep -q "bestanden, 0 fehlgeschlagen" "$logs/test-$s" && clean "test-$s"
	say $? "Tests $s: $(grep -E 'bestanden, [0-9]+ fehlgeschlagen' "$logs/test-$s")"
done
clean partie && [ "$(grep -oE 'Prüfwert: [0-9a-f]{64}' "$logs/partie" | sort | uniq -c | awk '{print $1}')" = 2 ]
say $? "Probepartie nachgespielt, $(grep -m1 -oE 'Prüfwert: [0-9a-f]{64}' "$logs/partie")"
clean start
say $? "Spiel startet ohne Fehlermeldung"
grep -q "^BESTANDEN" "$logs/bedienung" && clean bedienung
say $? "Drei Runden nur über die Tastatur, gleiche Züge wie ohne Oberfläche"
for d in pad keys; do
	grep -q "^BESTANDEN" "$logs/runde-$d" && clean "runde-$d"
	say $? "Hof nur mit $d: jede Tätigkeit, Auswahl, Trigger, Vibration: $(grep -oE '[0-9]+ Prüfungen$' "$logs/runde-$d")"
done
grep -q "^BESTANDEN" "$logs/bericht" && clean bericht
say $? "Fehlerbericht an jeder Stelle: keine Namen, nachgespielt mit gleichem Prüfwert"
grep -q "^BESTANDEN" "$logs/erbe-maus" && clean erbe-maus
say $? "Offenes Erbe mit der Maus: Menü, Speichern, Laden, Übergabe"
grep -q "^BESTANDEN" "$logs/maus" && clean maus
say $? "Zeiger: was die Maus trifft"
grep -q "^BESTANDEN" "$logs/plaetze-maus" && clean plaetze-maus
say $? "Jeder freie Platz reagiert auf die Maus: $(grep -oE '[0-9]+ Prüfungen$' "$logs/plaetze-maus")"
grep -q "^BESTANDEN" "$logs/schilder-maus" && clean schilder-maus
say $? "Jedes Gebäude trägt sein Schild, keins deckt ein anderes, ein Klick öffnet: $(grep -oE '[0-9]+ Prüfungen$' "$logs/schilder-maus")"
grep -q "^BESTANDEN" "$logs/knoepfe" && clean knoepfe
say $? "Jeder Knopf in jedem Fenster mit der Maus, keine Kennung doppelt: $(grep -oE '[0-9]+ Prüfungen$' "$logs/knoepfe")"
grep -q "^BESTANDEN" "$logs/zuschauen-maus" && clean zuschauen-maus
say $? "Nach dem Untergang mit der Maus ins Menü: $(grep -oE '[0-9]+ Prüfungen$' "$logs/zuschauen-maus")"
grep -q "^BESTANDEN" "$logs/fuehrung" && clean fuehrung
say $? "Mudders Kasten führt von jeder Karte hin"
for d in pad keys mouse; do
	grep -q "^BESTANDEN" "$logs/hof-$d" && clean "hof-$d"
	say $? "Baum des Hofs mit $d: $(grep -oE '[0-9]+ Prüfungen$' "$logs/hof-$d")"
done
for d in land-maus anbieten-maus; do
	grep -q "^BESTANDEN" "$logs/$d" && clean "$d"
	say $? "Land mit der Maus ($d): $(grep -oE '[0-9]+ Prüfungen$' "$logs/$d")"
done
grep -q "^BESTANDEN" "$logs/klang-maus" && clean klang-maus
say $? "Klicks mit der Maus klingen nie zweimal gleich: $(grep -oE '[0-9]+ Prüfungen$' "$logs/klang-maus")"
grep -q "^BESTANDEN" "$logs/figur-maus" && clean figur-maus
say $? "Figur aussuchen mit der Maus, zwei Menschen nacheinander: $(grep -oE '[0-9]+ Prüfungen$' "$logs/figur-maus")"
grep -q "^BESTANDEN" "$logs/wild-maus" && clean wild-maus
say $? "Wildes Klicken mit der Maus verliert keine Auswahl: $(grep -oE '[0-9]+ Prüfungen$' "$logs/wild-maus")"
grep -q "^BESTANDEN" "$logs/kacheln" && clean kacheln
say $? "Jede Kachel mit den längsten Werten: nichts ragt hinaus oder deckt sich: $(grep -oE '[0-9]+ Kacheln' "$logs/kacheln")"

# Shader übersetzt Godot nur, wenn es ein Bild gibt.
if command -v xvfb-run > /dev/null; then
	timeout 300 xvfb-run -a -s "-screen 0 1280x720x24" "$godot" --path . --audio-driver Dummy --resolution 1280x720 --script res://tests/ui_plaid.gd > "$logs/karo" 2>&1
	grep -q "^BESTANDEN" "$logs/karo" && ! grep -qE "^(SCRIPT |SHADER )?ERROR" "$logs/karo"
	bad=$?
	say $bad "Karo des Vogts bei jeder Vergrößerung gleich groß, Shader laufen"
	[ $bad -eq 0 ] || grep -E "ERROR|falsche" -A1 "$logs/karo" | head -12
else
	echo "--      Karo und Shader nicht geprüft, dafür fehlt xvfb-run"
fi

if [ $failed -ne 0 ]; then
	echo
	for name in "${names[@]}"; do
		clean "$name" || grep -HE "^(SCRIPT |SHADER )?ERROR|^WARNING|^FEHLER|^        |FEHLGESCHLAGEN|Parse Error|^Züge gleich" "$logs/$name" | head -12
	done
	echo "NICHT EINTRAGEN: Es gibt Fehler."
	exit 1
fi
echo "ALLES IN ORDNUNG"
