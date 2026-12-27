#!/bin/bash
# Baut die Pakete zum Probespielen nach out/paket/: Linux und Windows, je ein Ordner und ein Archiv.
# Aufruf: GODOT=/pfad/zu/godot tools/package.sh      Die Exportvorlagen müssen zur Godot-Fassung passen und schon da sein.
cd "$(dirname "$0")/.." || exit 1
godot=${GODOT:-godot}
command -v "$godot" > /dev/null || { echo "Godot fehlt. Aufruf: GODOT=/pfad/zu/godot tools/package.sh"; exit 1; }
[ ! -e build.json ] || { echo "build.json liegt schon da. Erst nachsehen, woher sie kommt."; exit 1; }
commit=$(git rev-parse --short=12 HEAD)
if ! git diff --quiet HEAD; then
	[ "$1" = --probe ] || { echo "Es gibt Änderungen, die nicht eingetragen sind. Ein Paket soll zu einem Commit gehören. Zum Ausprobieren: --probe"; exit 1; }
	commit="$commit, geändert"
fi
mkdir -p out/paket/kuhkaff-linux out/paket/kuhkaff-windows && touch out/.gdignore || exit 1
trap 'rm -f build.json' EXIT
echo "{\"commit\": \"$commit\"}" > build.json

make() { # make <Vorlage> <Datei>
	"$godot" --headless --path . --export-release "$1" "$2" > "out/paket/$1.log" 2>&1
	local code=$?
	if [ $code -ne 0 ] || [ ! -s "$2" ] || grep -qE "^(SCRIPT |SHADER )?ERROR" "out/paket/$1.log"; then
		echo "FEHLER beim Export $1:"
		grep -E "ERROR" -A1 "out/paket/$1.log" | head -10
		exit 1
	fi
}
make Linux out/paket/kuhkaff-linux/kuhkaff.x86_64
make Windows out/paket/kuhkaff-windows/kuhkaff.exe
"$godot" --headless --path . --script res://tools/licenses.gd > /dev/null || exit 1
for dir in out/paket/kuhkaff-linux out/paket/kuhkaff-windows; do
	cp LICENSE LIZENZEN.md docs/fehlerbericht.md out/paket/GODOT-LIZENZEN.txt "$dir/" || exit 1
	cp assets/fonts/*.txt "$dir/" || exit 1
done
tar -C out/paket -czf out/paket/kuhkaff-linux.tar.gz kuhkaff-linux || exit 1
python3 - <<'P' || exit 1
import os, zipfile
with zipfile.ZipFile("out/paket/kuhkaff-windows.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for name in sorted(os.listdir("out/paket/kuhkaff-windows")):
        z.write("out/paket/kuhkaff-windows/" + name, "kuhkaff-windows/" + name)
P
ls -l out/paket/*.tar.gz out/paket/*.zip
