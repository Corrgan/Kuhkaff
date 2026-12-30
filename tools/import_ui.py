#!/usr/bin/env python3
"""Übernimmt die Teile der Oberfläche in assets/art/oberflaeche/ und schreibt assets/graphics_oberflaeche.json neu.

    python3 tools/import_ui.py <Ordner der Entwürfe>

Erwartet dort bauteile.py, symbole.py, schrift.py, szenen.py und zeichnen.py. Geschrieben werden einzelne Bilder im
Raster des Spiels: Rahmen zum Aneinanderlegen („border“), Symbole, Tasten, Porträts und zwei Schriften („glyphs“).
Mehrfach ausführen schadet nicht: Gleiche Entwürfe ergeben gleiche Dateien. Braucht Python mit Pillow und NumPy.
"""
import json
import os
import sys

sys.dont_write_bytecode = True
if len(sys.argv) != 2 or not os.path.exists(os.path.join(sys.argv[1], "bauteile.py")):
    sys.exit(__doc__)
sys.path.insert(0, os.path.abspath(sys.argv[1]))

import numpy as np
from PIL import Image

import schmal
import schrift
import szenen
import zeichnen as z
from bauteile import FARBEN, IDX, RGB, SYMBOL, Blatt, karte, tausch

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SUB = "oberflaeche/"
OUT = os.path.join(ROOT, "assets/art", SUB)
# Breite der gekachelten Mitte. Beides gerade, weil die Maserung jede zweite Zeile auslässt.
WIDE, HIGH = 96, 24

# Zeichen, die in den Entwürfen der großen Schrift fehlen. Schreibweise wie in schrift.py.
MORE_TITLE = r"""
Q 2 .###. #...# #...# #...# #...# #...# #...# .###. ...##
X 2 #...# #...# .#.#. ..#.. ..#.. .#.#. #...# #...#
Y 2 #...# #...# #...# .#.#. ..#.. ..#.. ..#.. ..#..
q 4 .#### #...# #...# #...# #...# .#### ....# ....#
Ä 0 #...# ..... .###. #...# #...# #...# ##### #...# #...# #...#
Ö 0 #...# ..... .###. #...# #...# #...# #...# #...# #...# .###.
Ü 0 #...# ..... #...# #...# #...# #...# #...# #...# #...# .###.
! 2 # # # # # # . #
? 2 .###. #...# ....# ...#. ..#.. ..#.. ..... ..#..
: 5 # . . . #
% 2 #....# #...#. ....#. ...#.. ..#... .#.... .#...# #....#
+ 4 ..#.. ..#.. ##### ..#.. ..#..
( 2 .# #. #. #. #. #. #. .#
) 2 #. .# .# .# .# .# .# #.
– 6 #####
’ 2 # # #
„ 9 #..# #..# #..#
“ 2 #..# #..# #..#
… 9 #..#..#
"""

# Zeichen für Groschen: G mit Strich. Im großen Bild sind Lücken nur einen Punkt breit, deshalb ohne die doppelten Striche von MORE_TITLE.
GROSCHEN_TITLE = r"""
₲ 0 ...##... ...##... .######. ##.##.## ##.##... ##.##... ##.##### ##.##.## ##.##.## .######. ...##... ...##...
"""

# In der kleinen Schrift fehlen der Pfeil, mit dem Werkzeug und Gebäude „vorher → nachher“ nennen, und das Zeichen für Groschen.
MORE_TEXT = r"""
→ 6 ....#.. .....#. ####### .....#. ....#..
− 8 #####
₲ 1 ....##.... ....##.... .########. ##..##..## ##..##.... ##..##.... ##..##.### ##..##..## ##..##..## ##..##..## ##..##..## .########. ....##.... ....##....
"""

# Kleine Zeichen für die Namensschilder, die den Entwürfen fehlen. 11 x 10, Schreibweise wie in symbole.py.
MORE_SYMBOLS = {
    "k_heu": "...........|....000....|...0ede0...|..0edcde0..|.0edcdcde0.|.0dcdedcd0.|0edcdcdcde0|0cdcbcdcbc0|.000000000.|...........",
    "k_mist": "...........|..W...W....|...W...W...|..W...W....|.....00....|...00220...|..0233220..|.023322320.|02223222220|.000000000.",
    "k_sack": "...00.00...|....0h0....|....0b0....|...0hlh0...|..0hlllk0..|.0hllllkk0.|.0llllkkk0.|.0lllkkkj0.|..0kkkjj0..|...00000...",
    "k_zettel": ".000000000.|.0WWWBWWW0.|.0WWBBBWW0.|.0W22222W0.|.0WWWWWWW0.|.0W222222W0|.0WWWWWWW0.|.0W2222WW0.|.0WWWWWgg0.|.000000000.",
    "k_hammer": "..00000....|.0uvvvu0...|.0suuus0...|..00b00....|....0b0....|.....0b0...|......0b0..|.......0b0.|........00.|...........",
    "k_amboss": "...........|000000000..|0vvvvvvvv0.|.0uuuuuuu0.|..00ssu00..|....0su0...|...0ssuu0..|..0ssssuu0.|..00000000.|...........",
}

table = {}


def save(name, a, **more):
    """a = Palettennummern, negativ = durchsichtig."""
    h, w = a.shape
    img = np.zeros((h, w, 4), np.uint8)
    img[a >= 0, :3] = RGB[a[a >= 0]]
    img[a >= 0, 3] = 255
    store(name, Image.fromarray(img, "RGBA"), **more)


def store(name, img, **more):
    file = name.replace("_", "-") + ".png"
    img.save(os.path.join(OUT, file), optimize=True)
    with open(os.path.join(OUT, file + ".import"), "w") as f:
        f.write('[remap]\n\nimporter="keep"\n')
    table["ui_" + name] = {"files": [SUB + file], "size": list(img.size), "anchor": [0, 0], "scale": 1} | more


def sheet(w, h):
    return Blatt(np.full((h, w), -1, np.int16))


def patch(name, border, draw, w=WIDE, h=HIGH):
    s = sheet(w + 2 * border, h + 2 * border)
    draw(s, w + 2 * border, h + 2 * border)
    save(name, s.n, border=border)


def frames():
    for name, wood, grain in (("brett", "3221", .13), ("brett_dunkel", "2110", .05), ("brett_truhe", "3211", .04), ("brett_hell", "4321", .12), ("brett_ruhig", "3211", 0)):
        patch(name, 2, lambda s, w, h: s.holz(0, 0, w, h, wood, same=11, maser=grain))
    for name, cloth in (("leinen", "Whlg"), ("leinen_matt", "lgkj")):
        patch(name, 2, lambda s, w, h: s.leinen(0, 0, w, h, cloth, same=61, naht=False))
    for name, kind in (("knopf", "holz"), ("knopf_an", "an"), ("knopf_messing", "messing"), ("knopf_aus", "aus")):
        patch(name, 3, lambda s, w, h: s.knopf(0, 0, w, h, kind, same=0), h=16)

    def line(s, w, h):
        s.feld(0, 0, w, h, "0")
        s.feld(1, 1, w - 2, h - 2, "1")
        s.feld(1, 1, w - 2, 1, "2")
    patch("zeile", 2, line, 8, 8)
    # Die eine Markierung für „ausgewählt“, liegt drei Punkte außen um das Teil herum.
    patch("wahl", 5, lambda s, w, h: s.wahl(3, 3, w - 6, h - 6), 8, 8)
    def key(s, w, h):
        s.feld(1, 1, w - 2, h - 2, "h")
        s.feld(1, 1, w - 2, 2, "W")
        s.feld(1, h - 3, w - 2, 2, "g")
        s.rahmen(0, 0, w, h, "0")
    patch("taste_leer", 3, key, 8, 7)
    s = sheet(11, 6)
    for j in range(5):
        s.feld(1 + j, 5 - j, 9 - 2 * j, 1, "h")
        s.px(j, 5 - j, "0")
        s.px(10 - j, 5 - j, "0")
    s.px(5, 0, "0")
    save("spitze_oben", s.n)
    s = sheet(7, 4)
    for j in range(3):
        s.feld(1 + j, j, 5 - 2 * j, 1, "h")
        s.px(j, j, "0")
        s.px(6 - j, j, "0")
    s.px(3, 3, "0")
    save("spitze_unten", s.n)
    save("pfeil", karte("00....\n0e00..\n0ee00.\n0eed00\n0eddc0\n0ddc00\n0dc00.\n0c00..\n00...."))


def keys():
    for name, sign in (("a", "A"), ("b", "B"), ("x", "X"), ("y", "Y"), ("menue", "menue"), ("kreuz", "kreuz")):
        s = sheet(13, 13)
        schmal.taste(s, 0, 0, sign)
        save("taste_" + name, s.n)
    letters = {"L": "#... #... #... #... #... #... ####", "R": "###. #..# #..# ###. #.#. #..# #..#", "T": "##### ..#.. ..#.. ..#.. ..#.. ..#.. ..#..",
               "B": "###. #..# #..# ###. #..# #..# ###."}
    for name in ("lt", "rt", "lb", "rb"):
        s = sheet(15, 13)
        schmal.taste(s, 0, 0, name[0].upper())
        a = s.n[1:12]
        a[2:9, 3:12] = np.where(a[2:9, 3:12] == IDX["0"], IDX["h"], a[2:9, 3:12])
        a[2, 3:12] = IDX["W"]
        x = 3
        for c in name.upper():
            rows = letters[c].split()
            for y, row in enumerate(rows):
                for i, q in enumerate(row):
                    if q == "#":
                        a[2 + y, x + i] = IDX["0"]
            x += len(rows[0]) + 1
        save("taste_" + name, a)


def pennants():
    for name, cloth in (("sichel", "dcb"), ("wiese", z.GRUEN), ("stall", z.ROT), ("fron", z.LILA), ("milch", z.BLAU)):
        s = sheet(24, 26)
        SYMBOL["leer"] = np.full((1, 1), -1, np.int16)
        s.wimpel(2, 0, cloth, "leer", None, h=26)
        save("wimpel_" + name, s.n)


def symbols():
    del SYMBOL["leer"]
    for name in SYMBOL:
        if name not in ("karte", "zurueck", "schliessen", "auf", "zu"):
            save(name, SYMBOL[name])
    for name, rows in MORE_SYMBOLS.items():
        save(name, karte("\n".join(row[:11] for row in rows.split("|"))))
    save("jahresrad", karte(z.JAHRESRAD))
    s = sheet(9, 11)
    z.warnung(s, 0, 0)
    save("warnung", s.n)


def portraits():
    """Rahmen und Hintergrund. Davor stellt das Spiel die Figur von der Karte (ui/art.gd)."""
    s = sheet(34, 37)
    s.holz(0, 0, 34, 37, "4321", same=23, maser=.16)
    s.feld(3, 3, 28, 31, "0")
    save("portraet_rahmen", s.n)
    figur, szenen.figur = szenen.figur, lambda *a, **k: np.full((180, 320), -1, np.int16)
    save("portraet_grund", szenen.portraet(34, 38)[4:33, 3:29])
    szenen.figur = figur


def cowshed():
    s = szenen.stall(208, 48, [])
    save("stall_hinten", s[:34])
    p = sheet(6, 34)
    szenen.pfosten(p, 0, 0, 6, 47)
    save("stall_pfosten", p.n[:34])
    for breed, colors in (("marsh", ("black_pied", "black", "blue_pied")), ("geest", ("red", "red_pied", "brown")), ("moor", ("grey", "black", "brown"))):
        for color in colors:
            cow = {"breed": breed, "color": "COLOR_" + color.upper()}
            if breed == "moor" and color == "grey":
                a = tausch(szenen.grosse_kuh(cow | {"color": "COLOR_BROWN"}), "321", "vus")
            else:
                a = szenen.grosse_kuh(cow | {"color": {"black": "COLOR_BLACK_PIED"}.get(color, cow["color"]) if breed == "marsh" else cow["color"]})
                if breed == "geest" and color == "brown":
                    a = tausch(a, "NOML", "2311")
            left = 0 if breed == "moor" else 6
            save("stallkuh_%s_%s" % (breed, color), a[1:35, left:])
    # Wiese hinter der Kuh auf der Kachel, in den drei Höhen der Kacheln
    for name, w, h in (("kachel_wiese", 54, 37), ("kachel_wiese_flach", 54, 32), ("kachel_wiese_markt", 54, 34), ("kachel_wiese_zettel", 54, 30), ("kachel_wiese_gross", 68, 38)):
        s = sheet(w, h)
        z.beschnitten, kept = lambda a: np.full((1, 1), -1, np.int16), z.beschnitten
        z.kuhbild_auf_stroh(s, 0, 0, w, h, z.ICH["cows"][0], 1)
        z.beschnitten = kept
        save(name, s.n)


def letters(name, glyphs, gap):
    """Alle Zeichen nebeneinander, weiß auf durchsichtig. Die Farbe kommt beim Zeichnen dazu."""
    order = sorted(glyphs)
    high = next(iter(glyphs.values())).shape[0]
    a = np.full((high, sum(glyphs[c].shape[1] for c in order)), -1, np.int16)
    x = 0
    for c in order:
        m = glyphs[c]
        a[:, x:x + m.shape[1]][m] = IDX["W"]
        x += m.shape[1]
    save(name, a, glyphs="".join(order), widths=[glyphs[c].shape[1] for c in order], gap=gap)


def main():
    os.makedirs(OUT, exist_ok=True)
    frames()
    keys()
    pennants()
    symbols()
    portraits()
    cowshed()
    letters("schrift_klein", schrift.TEXT | schrift._lies(MORE_TEXT, 16, 0), 2)
    letters("schrift_gross", schrift.TITEL | schrift._lies(MORE_TITLE, 13, 1) | schrift._lies(GROSCHEN_TITLE, 13, 0), 1)
    with open(os.path.join(ROOT, "assets/graphics_oberflaeche.json"), "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join("%s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in table.items()) + "\n}\n")
    print("%d Bilder in assets/art/%s" % (len(table), SUB))


main()
