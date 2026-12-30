#!/usr/bin/env python3
"""Zeichnet die Bilder zum Hof-Baum nach assets/art/hof/: zwölf Talente offen und gesperrt, das Reiterzeichen und das
Zeichen für den vierten Nebenbei-Platz. Die Einträge stehen von Hand in assets/graphics.json.

    python3 tools/zeichne_hof.py <Ordner der Entwürfe>

Gezeichnet wird mit den Bausteinen der Entwürfe (talente.py), damit Palette und Strich zu den übrigen Talenten passen;
die Entwürfe liest auch tools/import_orte.py. Braucht Python mit Pillow und NumPy.
"""
import os
import sys

sys.dont_write_bytecode = True
if len(sys.argv) != 2 or not os.path.exists(os.path.join(sys.argv[1], "talente.py")):
    sys.exit(__doc__)
sys.path.insert(0, os.path.abspath(sys.argv[1]))

import numpy as np
from PIL import Image

import talente as TA
from bauteile import RGB

KH = TA.KH
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets/art/hof")


def box(x, y, w, h):
    return (KH.XX >= x) & (KH.XX < x + w) & (KH.YY >= y) & (KH.YY < y + h)


def walls():
    """Feldsteinmauer mit Maurerkelle"""
    a = TA.flaeche()
    for r, y in enumerate((10, 14, 18)):
        x = 1 - (r % 2) * 3
        while x < 23:
            m = box(max(x, 1), y, min(x + 7, 23) - max(x, 1), 5)
            if m.sum() > 5:
                KH.teil(a, m, "v", [("w", 0, -1)], [("u", 1, 0), ("u", 0, 1)])
            x += 6
    # Kelle: Blatt nach unten links, Holzgriff oben rechts
    KH.zug(a, [(13, 8), (16, 5)], "0", 3)
    KH.teil(a, KH.viel([(5, 10), (12, 5), (14, 8), (12, 11)]), "u", [("w", 0, -1)], [("s", 0, 1)])
    KH.teil(a, KH.glied((16.5, 5, 1.7), (20.5, 2.5, 1.9)), "3", [("4", 0, -1)], [("2", 0, 1)])
    return TA.aus(a)


def regular():
    """Hammer und Säge über Kreuz, darunter die gesparte Münze"""
    a = TA.flaeche()
    KH.teil(a, KH.viel([(1, 3), (5, 1), (18, 14), (14, 18)]), "v", [("w", 0, -1)], [("u", 1, 0)])
    for i in range(6):
        KH.pix(a, 3 + i * 2, 6 + i * 2, "0")
    KH.teil(a, KH.glied((17, 17, 2.4), (20.5, 20.5, 2.6)), "3", [("4", 0, -1)], [("2", 0, 1)])
    KH.teil(a, KH.glied((17, 6, 1.4), (4, 20, 1.6)), "4", (), [("2", 1, 0)])
    KH.teil(a, KH.viel([(12.5, 3.5), (16, 0.5), (23, 7.5), (20, 10.5)]), "u", [("w", 0, -1)], [("s", 1, 0)])
    KH.teil(a, KH.oval(11.5, 19, 4, 4), "d", [("e", -1, -1)], [("c", 1, 1)])
    TA.f(a, box(11, 17, 2, 5), "b")
    return TA.aus(a)


def servants():
    """Knecht mit Hut und Magd mit Kopftuch"""
    a = TA.flaeche()

    def head(cx, cy):
        KH.teil(a, KH.oval(cx, cy, 4.2, 4.6), "z", [], [("y", 1, 0), ("y", 0, 1)])
        for dx in (-2, 2):
            KH.pix(a, int(cx + dx), int(cy), "0")
        KH.zeile(a, int(cx) - 1, int(cy) + 2, "xxx")

    KH.teil(a, KH.rund([(0, 24), (1, 18), (6, 15), (11, 18), (12, 24)]) & (KH.YY < 24), "F", [("G", -1, 0)], [("E", 1, 0)])
    head(6, 10)
    KH.teil(a, KH.oval(6, 6.4, 6, 2.2) | KH.oval(6, 4.6, 3.6, 2.8), "d", [("e", 0, -1)], [("c", 0, 1)])
    KH.teil(a, KH.rund([(12, 24), (13, 19), (17.5, 16), (22, 19), (23.5, 24)]) & (KH.YY < 24), "p", [("r", -1, 0)], [("7", 1, 0)])
    KH.teil(a, KH.rund([(12, 17), (12.5, 8), (17.5, 4.5), (22.5, 8), (23, 17)]), "B", [("C", 0, -1), ("C", -1, 0)], [("A", 1, 0)])
    head(17.5, 11.5)
    return TA.aus(a)


def standing():
    """alte Eiche mit breiten Wurzeln"""
    a = TA.flaeche()
    KH.teil(a, KH.viel([(9, 11), (15, 11), (15.5, 19), (21, 23), (15, 22), (12, 23.5), (9, 22), (3, 23), (8.5, 19)]), "3", [("4", -1, 0)], [("2", 1, 0)])
    KH.zug(a, [(11, 15), (11, 20)], "2")
    crown = KH.oval(6, 10, 5.4, 4.6) | KH.oval(18, 10, 5.4, 4.6) | KH.oval(12, 6, 6.6, 5.4) | KH.oval(12, 11, 7, 3.4)
    KH.teil(a, crown, "p", [("r", 0, -1), ("r", -1, 0)], [("7", 1, 0), ("7", 0, 1)])
    for x, y in ((7, 9), (11, 4), (16, 8), (13, 11), (5, 12), (18, 12)):
        KH.zeile(a, x, y, "7")
        KH.zeile(a, x + 1, y - 1, "r")
    return TA.aus(a)


def house():
    """Korb voller Eier: das Nebenbei"""
    a = TA.flaeche()
    KH.zug(a, [(4, 13), (6, 5), (12, 2), (18, 5), (20, 13)], "0", 3)
    KH.zug(a, [(4, 13), (6, 5), (12, 2), (18, 5), (20, 13)], "3", 1)
    for x, y in ((6.5, 11), (17.5, 11), (12, 9.5)):
        KH.teil(a, KH.oval(x, y, 3.4, 4.2), "W", [], [("g", 1, 0), ("g", 0, 1)])
    m = KH.viel([(1, 13), (23, 13), (19, 23), (5, 23)])
    KH.teil(a, m, "d", [], [("c", 1, 0)])
    for y in range(15, 23, 3):
        TA.f(a, m & (KH.YY == y) & (KH.XX > 2) & (KH.XX < 22), "b")
    for x in range(5, 21, 4):
        TA.f(a, m & (KH.XX == x) & (KH.YY > 13), "c")
    KH.teil(a, box(1, 12, 22, 3), "d", [("e", 0, -1)], [("c", 0, 1)])
    return TA.aus(a)


def oldlaw():
    """Urkunde mit rotem Siegel"""
    a = TA.flaeche()
    KH.teil(a, box(4, 3, 16, 17), "h", [("W", -1, 0)], [("g", 1, 0)])
    for y in (7, 10, 13):
        KH.zeile(a, 7, y, "kkkkkkkkkk" if y < 13 else "kkkkk")
    for y in (1, 18):
        KH.teil(a, box(2, y, 20, 4), "W", [], [("g", 0, 1), ("k", 1, 0)])
    KH.teil(a, KH.viel([(13, 17), (16, 17), (15, 23.5), (13.5, 21.5), (12, 23)]), "B", [], [("A", 1, 0)])
    KH.teil(a, KH.viel([(17, 17), (20, 17), (21.5, 23), (19.5, 21.5), (18, 23.5)]), "B", [], [("A", 1, 0)])
    KH.teil(a, KH.oval(16.5, 16, 4.2, 4.2), "B", [("C", -1, -1)], [("A", 1, 1)])
    TA.f(a, KH.oval(16.5, 16, 1.6, 1.6), "C")
    return TA.aus(a)


def neighbor():
    """zwei Häuser Wand an Wand, rot und grün gedeckt"""
    a = TA.flaeche()
    for x, roof, light, dark in ((0, "B", "C", "A"), (12, "p", "r", "7")):
        KH.teil(a, box(x + 2, 12, 9, 11), "h", [], [("g", 1, 0)])
        KH.teil(a, KH.viel([(x, 13), (x + 6, 4), (x + 12, 13)]) & (KH.YY < 13), roof, [(light, -1, 0)], [(dark, 1, 0), (dark, 0, 1)])
        KH.teil(a, box(x + 4, 17, 4, 6), "3", [], [("2", 1, 0)])
    KH.drauf(a, KH.karte(".00.00.\n0CC0CB0\n0CCCCB0\n.0CCB0.\n..0B0..\n...0..."), 8, 0)
    return TA.aus(a)


def kin():
    """praller Geldbeutel aus der Verwandtschaft, daneben Münzen"""
    a = TA.flaeche()
    KH.teil(a, KH.viel([(5, 1), (9, 3), (12, 1), (15, 3), (19, 1), (15, 8), (9, 8)]), "3", [("4", -1, 0)], [("2", 1, 0)])
    KH.teil(a, KH.rund([(9, 7), (15, 7), (20, 13), (21, 19), (16, 23), (8, 23), (3, 19), (4, 13)]), "3", [("4", -1, 0), ("4", 0, -1)], [("2", 1, 0), ("2", 0, 1)])
    KH.teil(a, box(8, 7, 9, 3), "B", [("C", 0, -1)], [("A", 0, 1)])
    for x, y in ((19, 20.5), (5, 21)):
        KH.teil(a, KH.oval(x, y, 3.6, 2.8), "d", [("e", 0, -1)], [("c", 0, 1)])
    KH.drauf(a, KH.karte(".00.00.\n0ee0ed0\n0eeedd0\n.0edd0.\n..0d0..\n...0..."), 9, 13)
    return TA.aus(a)


def fourth():
    """vier Beete, drei bestellt, das vierte neu dazu"""
    a = TA.flaeche()
    for x, y in ((1, 1), (12, 1), (1, 12)):
        KH.teil(a, box(x, y, 11, 11), "3", [("4", 0, -1)], [("2", 1, 0), ("2", 0, 1)])
        for dx, dy in ((2, 3), (6, 3), (4, 7)):
            KH.zeile(a, x + dx, y + dy, "r.r")
            KH.zeile(a, x + dx + 1, y + dy + 1, "p")
    KH.teil(a, box(12, 12, 11, 11), "d", [("e", 0, -1), ("e", -1, 0)], [("c", 1, 0), ("c", 0, 1)])
    TA.f(a, box(16, 14, 3, 7) | box(14, 16, 7, 3), "0")
    TA.f(a, box(17, 15, 1, 5) | box(15, 17, 5, 1), "W")
    return TA.aus(a)


def school():
    """Schiefertafel im Holzrahmen mit Kreide"""
    a = TA.flaeche()
    KH.teil(a, box(1, 2, 22, 18), "3", [("4", 0, -1), ("4", -1, 0)], [("2", 1, 0), ("2", 0, 1)])
    KH.teil(a, box(4, 5, 16, 12), "s", [], [])
    # ein großes A und ein Haken, wie in der ersten Stunde
    KH.zug(a, [(6, 15), (9, 7), (12, 15)], "w")
    KH.zug(a, [(7, 12), (11, 12)], "w")
    KH.zug(a, [(13, 12), (15, 14), (18, 8)], "e")
    KH.teil(a, KH.glied((13, 22, 1.3), (20, 19, 1.3)), "W", [], [("g", 0, 1)])
    return TA.aus(a)


def land():
    """Fernrohr über dem weiten Land"""
    a = TA.flaeche()
    hill = KH.rund([(0, 24), (1, 18), (7, 15), (13, 18), (18, 16), (23, 18), (24, 24)]) & (KH.YY < 24)
    KH.teil(a, hill, "p", [("r", 0, -1)], [("7", 0, 1)])
    KH.zug(a, [(6, 23), (10, 19), (15, 18)], "d")
    KH.teil(a, KH.glied((3.5, 13, 1.8), (9, 10, 2.1)), "3", [("4", 0, -1)], [("2", 0, 1)])
    KH.teil(a, KH.glied((9, 10, 2.8), (14, 7, 3)), "d", [("e", 0, -1)], [("c", 0, 1)])
    KH.teil(a, KH.glied((14.5, 6.8, 3.6), (19.5, 4.2, 4.2)), "d", [("e", 0, -1)], [("c", 0, 1)])
    KH.teil(a, KH.oval(20.3, 4, 2, 3.4), "H", [("w", -1, -1)], [("F", 1, 1)])
    return TA.aus(a)


def orders():
    """Brett mit drei Aufträgen"""
    a = TA.flaeche()
    KH.teil(a, box(0, 2, 24, 20), "3", [("4", 0, -1)], [("2", 0, 1), ("2", 1, 0)])
    for x, y in ((2, 4), (9, 6), (16, 4)):
        KH.teil(a, box(x, y, 6, 13), "h", [("W", -1, 0)], [("g", 1, 0), ("g", 0, 1)])
        for k in (4, 7, 10):
            KH.zeile(a, x + 1, y + k, "kkkk")
        KH.teil(a, KH.oval(x + 3, y + 1, 1.6, 1.6), "C", [], [("A", 1, 1)])
    return TA.aus(a)


# Reiter Hof: so groß wie die Kornähre und der Kuhkopf der anderen Reiter.
TAB = """
.....0.....
....0C0....
...0CCB0...
..0CCCBB0..
.0CCCBBBB0.
00000000000
.0hhhhhhh0.
.0h00hhFh0.
.0h33hhhg0.
.000000000.
"""
# Vierter Platz: grünes Schildchen wie das Band „bleibt am Hof“, darauf die Vier.
FOUR = """
.000000000.
0rrrrrrrrr0
0rppppWppp0
0rpppWWppp0
0rppWpWppp0
0rpWppWppp0
0rpWWWWWpp0
0rppppWppp0
07777777770
.000000000.
"""

DESIGNS = {"hb_walls": walls, "hb_regular": regular, "hb_servants": servants, "hb_standing": standing,
           "hb_house": house, "hb_oldlaw": oldlaw, "hb_neighbor": neighbor, "hb_kin": kin,
           "hb_fourth": fourth, "hb_school": school, "hb_land": land, "hb_orders": orders}


def save(name, a):
    img = np.zeros(a.shape + (4,), np.uint8)
    img[a >= 0, :3] = RGB[a[a >= 0]]
    img[a >= 0, 3] = 255
    path = os.path.join(OUT, name.replace("_", "-") + ".png")
    Image.fromarray(img, "RGBA").save(path, optimize=True)
    with open(path + ".import", "w", encoding="utf-8") as f:
        f.write('[remap]\n\nimporter="keep"\n')


os.makedirs(OUT, exist_ok=True)
for talent, draw in DESIGNS.items():
    picture = draw()
    save("ui_talent_" + talent, picture)
    save("ui_talentzu_" + talent, TA.geritzt(picture))
save("ui_k_hof", TA.karte(TAB.strip("\n")))
save("ui_platz_vier", TA.karte(FOUR.strip("\n")))
