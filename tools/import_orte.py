#!/usr/bin/env python3
"""Übernimmt die Orte aus den Entwürfen: assets/art/orte/, assets/graphics_orte.json und assets/map_<ort>.json.

    python3 tools/import_orte.py <Ordner der Entwürfe>

Erwartet dort ansichten.py, orte.py, schmiede.py, stadtorte.py und szenen.py; die Häuser kommen aus dem Baukasten, den
ansichten.py selbst nennt. Je Ort ein Boden mit allem, was nie ausgewählt wird; Gebäude zum Auswählen und was davor steht
als eigene Bilder. Dazu die Titelbilder der Fenster und die gemalten Kacheln. Braucht Python mit Pillow und NumPy.
"""
import json
import os
import sys

sys.dont_write_bytecode = True
if len(sys.argv) != 2 or not os.path.exists(os.path.join(sys.argv[1], "ansichten.py")):
    sys.exit(__doc__)
sys.path.insert(0, os.path.abspath(sys.argv[1]))

import numpy as np
from PIL import Image, ImageDraw

import karte as K
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
K.SPIEL = os.path.join(ROOT, "assets") + "/"  # gelesen werden die Bilder dieses Stands

import ansichten as A
import zeichnen as Z
import orte as O
import schmiede as S
import stadtorte as T
import familie as F
import talente as TA
import nebenbei as NB
import szenen
from bauteile import IDX, RGB, Blatt, tausch

SUB = "orte/"
OUT = os.path.join(ROOT, "assets/art", SUB)
# Die Entwürfe sind 480 x 270 groß. Rundherum kommt Rand dazu, damit auch ein breiterer Blick nie ins Leere geht.
SIZE = (640, 360)
OFF = (80, 45)
SEASONS = ["fruehling", "sommer", "herbst", "winter"]
# Rundherum um den Ort geht die Landschaft weiter, damit auch ein großes Fenster beim Rauszoomen nie ins Leere schaut.
PAD = (320, 180)
WIDE = (SIZE[0] + 2 * PAD[0], SIZE[1] + 2 * PAD[1])
# Name der Kuh im Spiel: nur dort, wo sie auf dem Platz steht. Gezeichnet werden die, die wirklich zu haben sind.
HERD = "kuh-platz"

table = {}
pictures = {}


def rgba(a):
    """a = Palettennummern, negativ = durchsichtig."""
    img = np.zeros(a.shape + (4,), np.uint8)
    img[a >= 0, :3] = RGB[a[a >= 0]]
    img[a >= 0, 3] = 255
    return Image.fromarray(img, "RGBA")


def store(name, img):
    """Gleiche Bilder gibt es nur einmal."""
    key = (img.size, img.tobytes())
    if key not in pictures:
        file = name.replace("_", "-") + ".png"
        img.save(os.path.join(OUT, file), optimize=True)
        with open(os.path.join(OUT, file + ".import"), "w") as f:
            f.write('[remap]\n\nimporter="keep"\n')
        pictures[key] = SUB + file
    return pictures[key]


def entry(name, img, anchor=(0, 0)):
    table[name] = {"files": [store(name, img)], "size": list(img.size), "anchor": list(anchor), "scale": 1}


PFEIL_BAU = ("00.........\n0e00.......\n0eee00.....\n0eeeee00...\n0eeeeeee00.\n0eeddddddd0\n0dddddddcc0\n0ddddcccc0.\n0dddccc00..\n"
             "0dccc00....\n0dcc0......\n0c00.......\n00.........")


def pile(symbol, corner):
    """Titelbild eines Zettels wie im Entwurf, für die Waren, die er nicht zeigt."""
    s = Blatt(np.full((28, 52), IDX["g"], np.int16))
    s.feld(0, 19, 52, 9, "3")
    s.feld(0, 19, 52, 1, "4")
    for x in range(0, 52, 13):
        s.feld(x, 0, 1, 19, "k")
    for x, y in ((3, 2), (18, 2), (33, 2), (10, 10), (26, 10)):
        s.symbol(symbol, x, y)
    if corner:
        for x in (1, 40):
            s.symbol(corner, x, 15)
    return s.n


def roof(a, w, h):
    """Die Giebelseite vom Dachrand abwärts: Dach über dem Giebel, wie man das Haus auf der Karte kennt."""
    ys, xs = np.nonzero(a >= 0)
    left = max(0, xs.max() + 2 - w)
    top = max(0, ys[xs >= left + w // 4].min() - 1)
    out = np.full((h, w), -1, np.int16)
    part = a[top:top + h, left:left + w]
    out[:part.shape[0], :part.shape[1]] = part
    return out


def paste(onto, a, x, y):
    """Wie Blatt.bild, auch über den Rand hinaus."""
    h, w = a.shape
    x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, onto.shape[1]), min(y + h, onto.shape[0])
    if x0 < x1 and y0 < y1:
        q = a[y0 - y:y1 - y, x0 - x:x1 - x]
        onto[y0:y1, x0:x1][q >= 0] = q[q >= 0]


# --- Ansichten abfangen: Statt zu malen wird aufgehoben, was wo steht ----------------------------------

spots = []
_boden, _pflaster, _spiel, _stempel = A.boden, A.pflaster, A.Ansicht.spiel, S.stempel


# Womit der Ort zuletzt Boden bekommen hat: daraus wächst der Rand.
last = []


# Für die Kulisse: derselbe Ort noch einmal ohne die Häuser, die man nicht anklickt.
HIDDEN = [False]
_haus = A.Ansicht.haus


def haus(self, bild, x, y, gruppe=""):
    if not HIDDEN[0] or gruppe:
        _haus(self, bild, x, y, gruppe)


def boden(karte, ox, oy, spiegel=False, b=None, h=None):
    if b is not None:  # ein Fleck zum Aufstempeln
        return _boden(karte, ox, oy, spiegel, b, h)
    last[:] = [karte, ox - OFF[0], oy - OFF[1], spiegel]
    g = _boden(karte, ox - OFF[0], oy - OFF[1], spiegel, *SIZE)
    # Am Rand der Vorlagenkarte fehlt ein Streifen: dort wird die Wiese gespiegelt fortgesetzt.
    g = np.pad(g, ((0, SIZE[1] - g.shape[0]), (0, SIZE[0] - g.shape[1])), mode="symmetric")
    last.append(g.copy())
    return g


def spiel(self, name, x, y, nr=0, tausche=None, gruppe=""):
    if name == HERD:
        spots.append([x + OFF[0], y + OFF[1]])
    elif self.karte.aussehen(name) is not None:
        _spiel(self, name, x, y, nr, tausche, gruppe)


_kuh = szenen.grosse_kuh


def grosse_kuh(kuh, kauen=0):
    """Graue Moorkühe kennt der Entwurf nicht: die braune, umgefärbt."""
    if kuh["breed"] == "moor" and kuh["color"] == "COLOR_GREY":
        return tausch(_kuh(dict(kuh, color="COLOR_BROWN"), kauen), "321", "vus")
    return _kuh(kuh, kauen)


szenen.grosse_kuh = grosse_kuh
A.boden = boden
A.Ansicht.haus = haus
A.pflaster = lambda b, h: _pflaster(*SIZE)
A.kuh = lambda *a: HERD
A.Ansicht.spiel = spiel
A.Ansicht.male = lambda self, wahl=None: self
S.stempel = lambda ziel, karte, kasten, farben, x, y, saum=1: _stempel(ziel, karte, kasten, farben, x + OFF[0], y + OFF[1], saum)


def cobbles(w, h, dx, dy):
    """Das Pflaster des Entwurfs (A.pflaster), nur um (dx, dy) verschoben, damit die Fugen am Rand der Mitte weiterlaufen."""
    a = np.full((h, w), IDX["l"], np.int16)
    for y in range(h):
        for x in range(w):
            u, v = x - dx + 2 * (y - dy), 2 * (y - dy) - (x - dx) + 2000
            r = v // 10
            k = (u + (r % 2) * 8) // 16
            f, grain = A.D.streu(k // 3, r // 3, 11), A.D.streu(k, r, 5)
            if f < .62 and (v % 10 < 2 or (u + (r % 2) * 8) % 16 < 2):
                a[y, x] = IDX["k"]
            elif f < .62 and grain > .86:
                a[y, x] = IDX["k" if (x + y) % 2 and v % 10 > 7 else "h" if v % 10 == 5 and grain > .93 else "l"]
    return a


def around(name, ground):
    """Der Boden eines Orts mit Rand: Wiese und Wege aus derselben Karte, in der Stadt Pflaster mit Häusern."""
    karte = Z.KARTE
    if last:
        k, ox, oy, mirrored, base = last
        whole = _boden(k, 0, 0, False, 4000, 4000)
        # Reicht die Karte nicht für die ganze Breite, ist die Mitte schmaler geschnitten: dann spiegelt sich um diese Breite.
        wide = min(SIZE[0], whole.shape[1] - ox)
        room = 1400
        whole = np.pad(whole, ((room, room), (room, room)), mode="symmetric")
        y0 = room + oy - PAD[1]
        if mirrored:
            x1 = room + ox + wide + PAD[0]
            big = whole[y0:y0 + WIDE[1], x1 - WIDE[0]:x1][:, ::-1].copy()
        else:
            x0 = room + ox - PAD[0]
            big = whole[y0:y0 + WIDE[1], x0:x0 + WIDE[0]].copy()
    else:
        big = cobbles(WIDE[0], WIDE[1], PAD[0], PAD[1])
    view = A.Ansicht(big, karte)
    # Weg und Wasser: häufige Farben, die nicht zu den großen Wiesenflächen gehören. Blüten und Tupfer liegen darunter.
    colors, counts = np.unique(big, return_counts=True)
    way = colors[(counts >= .008 * big.size) & (counts < .05 * big.size)]
    for row in range(8):
        for col in range(10):
            x = 40 + col * 134 + int(O.wuerfel(row, col, 1) * 70)
            y = 60 + row * 96 + int(O.wuerfel(row, col, 2) * 40)
            roll = O.wuerfel(row, col, 3)
            before = len(view.dinge)
            if name == "city":
                if roll < .7:
                    view.haus((A.backsteinhaus if (row + col) % 2 else A.fachwerkhaus)(), x - OFF[0], y - OFF[1])
                else:
                    view.spiel(("faesser", "karren", "marktstand", "koerbe")[int(roll * 40) % 4], x - OFF[0], y - OFF[1])
            elif roll < .75:
                view.spiel(("eiche1", "eiche2", "tanne1", "tanne2", "busch1", "busch2", "weide1", "apfel1")[int(roll * 97) % 8], x - OFF[0], y - OFF[1])
            # Was die Mitte auch nur mit Dach oder Schatten berührt, bleibt weg: Sie wird darüber gelegt und schnitte es ab.
            # Entschieden wird am ersten Bild eines Orts (Frühling), damit in jeder Jahreszeit dieselben Dinge stehen.
            if (name, row, col) not in KEPT:
                KEPT[name, row, col] = not any(touches_middle(d) or (name != "city" and on_way(big, way, d)) for d in view.dinge[before:])
            if not KEPT[name, row, col]:
                del view.dinge[before:]
    big = scene(view, {})[0]
    middle = big[PAD[1]:PAD[1] + SIZE[1], PAD[0]:PAD[0] + SIZE[0]]
    # Auf der Wiese nur, was der Ort selbst hingelegt hat. So läuft die Landschaft ohne Naht durch.
    middle[...] = np.where(ground != base, ground, middle) if last else ground
    return big


KEPT = {}


def touches_middle(d):
    """Ragt ein Ding des Rands (Bild oder Schatten) in die Mitte?"""
    parts = [(d[0] >= 0, d[1], d[2])]
    if d[4] and d[4][0] is not None:
        parts.append(d[4])
    for mask, x, y in parts:
        x, y = int(x) + OFF[0], int(y) + OFF[1]
        x0, y0 = max(PAD[0] - 2 - x, 0), max(PAD[1] - 2 - y, 0)
        x1, y1 = PAD[0] + SIZE[0] + 2 - x, PAD[1] + SIZE[1] + 2 - y
        if x1 > x0 and y1 > y0 and mask[y0:y1, x0:x1].any():
            return True
    return False


def on_way(big, way, d):
    """Steht ein Ding des Rands auf oder über Weg oder Wasser?"""
    rows, cols = np.nonzero(d[0] >= 0)
    if not rows.size:
        return False
    x, y = int(d[1]) + OFF[0], int(d[2]) + OFF[1]
    box = big[max(y + rows.min(), 0):max(y + rows.max() + 10, 0), max(x + cols.min(), 0):max(x + cols.max() + 1, 0)]
    return box.size > 0 and np.isin(box, way).sum() > 24


def overlaps(a, b):
    return a[1] < b[1] + b[0].shape[1] and b[1] < a[1] + a[0].shape[1] and a[2] < b[2] + b[0].shape[0] and b[2] < a[2] + a[0].shape[0]


def scene(view, chosen):
    """view = gesammelte Ansicht, chosen = {Gruppe: Rolle}. Liefert (Boden, [(Bild, x, Fußlinie, Rolle)])."""
    ground = view.blatt.n.copy()
    things = [(d[0], int(d[1]) + OFF[0], int(d[2]) + OFF[1], d[3] + OFF[1], d[4], d[5]) for d in view.dinge]
    dark = np.zeros(ground.shape, np.int16) - 1
    for d in things:
        if d[4] and d[4][0] is not None:
            m, x, y = d[4]
            paste(dark, np.where(m, 0, -1).astype(np.int16), int(x) + OFF[0], int(y) + OFF[1])
    ground[dark >= 0] = A.DUNKEL[ground[dark >= 0]]
    chosen_layers = []
    for group, role in chosen.items():
        mine = sorted([d for d in things if d[5] == group], key=lambda d: d[3])
        x0, y0 = min(d[1] for d in mine), min(d[2] for d in mine)
        x1, y1 = max(d[1] + d[0].shape[1] for d in mine), max(d[2] + d[0].shape[0] for d in mine)
        layer = np.full((y1 - y0, x1 - x0), -1, np.int16)
        for d in mine:
            paste(layer, d[0], d[1] - x0, d[2] - y0)
        # Die Fußlinie ist die hinterste Kante: Was auf dem Platz steht, gehört davor.
        chosen_layers.append((layer, x0, y0, max(d[3] for d in mine), role))
    front = []
    rest = sorted([d for d in things if d[5] not in chosen], key=lambda d: d[3])
    above = list(chosen_layers)
    for d in rest:
        if any(d[3] > o[3] and overlaps(d, o) for o in above):
            front.append((d[0], d[1], d[2], d[3], ""))
            above.append(front[-1])
        else:
            paste(ground, d[0], d[1], d[2])
    return ground, chosen_layers + front


# --- Kontor und Kulisse ------------------------------------------------------------------------------------

## So weit wird die Kulisse der Stadt zum Pflaster hin ausgeblichen.
FADE = 0.45


def fade(big, bare):
    """Die Häuser, die in der Stadt nur dastehen, treten zurück: samt Schatten zum Pflaster hin gemischt.
    bare = derselbe Ort ohne sie."""
    img = np.array(rgba(big))
    stone = RGB[cobbles(WIDE[0], WIDE[1], PAD[0], PAD[1])].reshape(-1, 3).mean(axis=0)
    there = big != bare
    img[there, :3] = np.round(img[there, :3] * (1 - FADE) + stone * FADE).astype(np.uint8)
    return img


def kontor(a):
    """Das Kontor zwischen lauter Backsteinhäusern: Kupferdach, Fahne, Banner mit Siegel und der Aushang mit Zetteln.
    a = das Haus als Palettennummern. Liefert das Bild mit Platz für die Fahne darüber und wie viel dazukam."""
    top = 8
    a = np.pad(a, ((top, 0), (0, 0)), constant_values=-1)
    h, w = a.shape
    yy, xx = np.mgrid[0:h, 0:w]
    # Das Dach: alles im Umriss des Ziegeldachs bekommt Grünspan.
    roof_mask = Image.new("1", (w, h), 0)
    ImageDraw.Draw(roof_mask).polygon([(x, y + top) for x, y in ((28, -1), (84, 25), (68, 35), (68, 46), (61, 49), (61, 58), (53, 62), (53, 82), (6, 59), (0, 58), (0, 55))], fill=1)
    roof_mask = np.array(roof_mask)
    for old, new in (("N", "β"), ("O", "γ"), ("M", "α"), ("x", "γ"), ("L", "5"), ("1", "5")):
        a[roof_mask & (a == IDX[old])] = IDX[new]

    def wall(x0, y0, wide, high, slope, color):
        """Fläche auf einer Hauswand: je Punkt nach rechts um slope tiefer."""
        for i in range(wide):
            y = y0 + int(np.floor(i * slope))
            a[y:y + high, x0 + i] = IDX[color]

    # Aushang an der langen Wand: Holzrahmen, darin helle Zettel mit Siegel.
    wall(9, top + 70, 38, 25, .5, "0")
    wall(10, top + 71, 36, 23, .5, "4")
    wall(12, top + 74, 32, 18, .5, "1")
    for x, y in ((13, 76), (23, 81), (33, 86)):
        wall(x, top + y, 9, 12, .5, "W")
        for row in (3, 6, 9):
            wall(x + 1, top + y + row, 6, 1, .5, "2")
        wall(x + 3, top + y, 2, 2, .5, "B")
    # Banner am Seilzug: blaues Tuch mit goldenem Siegel.
    wall(76, top + 45, 16, 34, -.5, "0")
    wall(77, top + 46, 14, 32, -.5, "F")
    wall(77, top + 46, 2, 32, -.5, "G")
    wall(89, top + 45, 2, 30, -.5, "E")
    wall(75, top + 43, 18, 2, -.5, "c")
    for i in range(14):  # unten ein Zipfel
        y = top + 78 + int(np.floor(i * -.5))
        a[y:y + 1 + max(0, 6 - abs(2 * i - 13) // 2), 77 + i] = IDX["F"]
        a[y + 1 + max(0, 6 - abs(2 * i - 13) // 2), 77 + i] = IDX["0"]
    seal = (xx - 84) ** 2 + (yy - (top + 56)) ** 2
    a[seal <= 30] = IDX["0"]
    a[seal <= 20] = IDX["d"]
    a[seal <= 6] = IDX["B"]
    # Fahne auf dem Giebel.
    a[1:top + 24, 87] = IDX["0"]
    a[1:top + 24, 88] = IDX["1"]
    a[0:3, 86:90] = IDX["d"]
    for i in range(18):
        y = 3 + (1 if 5 <= i < 11 else 0)
        a[y:y + 12, 89 + i] = IDX["0"]
        if i < 17:
            a[y + 1:y + 11, 89 + i] = IDX["F"]
            a[y + 8:y + 11, 89 + i] = IDX["E"]
    flag = (xx - 97) ** 2 + (yy - 9) ** 2
    a[flag <= 14] = IDX["d"]
    a[flag <= 3] = IDX["B"]
    return a, top


def place(name, make, chosen, seasons, extra):
    """Ein Ort: Karte, Boden und Bilder. seasons = welche Jahreszeiten anders aussehen können."""
    looks = []
    for season in seasons:
        Z.KARTE.jz = season
        del spots[:]
        del last[:]
        ground, layers = scene(make(Z.KARTE), chosen)
        big = around(name, ground)
        if name == "city":
            HIDDEN[0] = True
            seen = list(spots)
            del last[:]
            bare = around(name, scene(make(Z.KARTE), chosen)[0])
            spots[:] = seen
            HIDDEN[0] = False
            big = fade(big, bare)
        else:
            big = rgba(big)
        looks.append((big, layers))
    many = len(looks) > 1

    def named(base, imgs, anchors):
        if not many or all(i.tobytes() == imgs[0].tobytes() and i.size == imgs[0].size for i in imgs):
            entry(base, imgs[0], anchors[0])
            return
        for s, (img, anchor) in enumerate(zip(imgs, anchors)):
            entry("%s-%s" % (base, SEASONS[s]), img, anchor)
        table[base] = {"seasons": ["%s-%s" % (base, SEASONS[s]) for s in range(4)]}

    named("ort_%s_boden" % name, [Image.fromarray(np.asarray(g), "RGBA") for g, _ in looks], [(0, 0)] * len(looks))
    things = []
    count = min(len(l) for _, l in looks)
    if count != max(len(l) for _, l in looks):
        sys.exit("FEHLER: %s hat je Jahreszeit verschieden viele Teile" % name)
    for i in range(count):
        imgs, anchors, at = [], [], None
        for _, layers in looks:
            a, x, y, base, role = layers[i]
            base = int(np.ceil(base))
            ys, xs = np.nonzero(a >= 0)
            a, x, y = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1], x + int(xs.min()), y + int(ys.min())
            if role == "office":
                a, up = kontor(a)
                y -= up
            # Der Fußpunkt muss im Bild liegen. Sonst wird es leer nach unten verlängert.
            foot = (a.shape[1] // 2, base - y)
            if foot[1] < 0:
                a, y, foot = np.pad(a, ((-foot[1], 0), (0, 0)), constant_values=-1), base, (foot[0], 0)
            if foot[1] >= a.shape[0]:
                a = np.pad(a, ((0, foot[1] - a.shape[0] + 1), (0, 0)), constant_values=-1)
            imgs.append(rgba(a))
            anchors.append(foot)
            if at is None:
                at = [x + foot[0] + PAD[0], base + PAD[1]]
        role = looks[0][1][i][4]
        base_name = "ort_%s_%s" % (name, role if role else "vorn%d" % i)
        named(base_name, imgs, anchors)
        thing = {"art": base_name, "at": at}
        if role:
            thing["role"] = role
        things.append(thing)
    with open(os.path.join(ROOT, "assets/map.json"), encoding="utf-8") as f:
        home = json.load(f)
    plan = {"size": list(WIDE), "ground": "ort_%s_boden" % name, "zoom": home["zoom"], "start_zoom": home["start_zoom"],
            "home": [WIDE[0] // 2, WIDE[1] // 2], "seen": [480, 270], "background": home["background"], "weather": home["weather"],
            "things": things}
    plan.update(extra())
    with open(os.path.join(ROOT, "assets/map_%s.json" % name), "w", encoding="utf-8") as f:
        f.write(json.dumps(plan, ensure_ascii=False, indent=1) + "\n")


def banner(name, a, high=34):
    entry("ui_titel_" + name, rgba(a[:high]))


def meadow(w, h, seed, house):
    """Haus vor Gras, mit dunklem Rand wie auf den Kacheln der Zimmerei."""
    s = Blatt(np.full((h, w), IDX["p"], np.int16))
    for k in range(26):
        s.zeile(2 + int(O.wuerfel(k, seed, 3) * (w - 8)), 2 + int(O.wuerfel(k, seed, 4) * (h - 6)), "o.o" if k % 3 else "r.r")
    s.bild(house(), 1, 1)
    out = s.n.copy()
    out[0, :] = out[-1, :] = IDX["0"]
    out[:, 0] = out[:, -1] = IDX["0"]
    return out


def windows():
    """Titelbilder der Fenster und gemalte Kacheln."""
    banner("amtsstube", O.amtsstube(260))
    banner("zimmerei", O.zimmerei_bild(272))  # so breit wie das Flickfenster
    banner("schmiede", S.schmiede_innen(260))
    banner("kontor", T.kontor_bild(204))
    banner("stube", F.stube(232, leer=True))
    # Die Erben: die gemalten Köpfe der Erwachsenen aus dem Entwurf. Die Kinder im Spiel haben noch keine eigenen.
    entry("ui_kopf_tochter", rgba(F.HB.brustbild(F.gesche_gross)[6:60, 6:78]))
    entry("ui_kopf_sohn", rgba(F.HB.brustbild(F.hinnerk_gross)[6:60, 6:78]))
    entry("ui_kopf_maedchen", rgba(F.HB.brustbild(F.gesche)[14:68, 6:78]))
    entry("ui_kopf_junge", rgba(F.HB.brustbild(F.hinnerk)[14:68, 6:78]))
    with open(os.path.join(ROOT, "data/lehnszeit/breeds.json"), encoding="utf-8") as f:
        breeds = json.load(f)
    for breed in breeds:
        for color in breed["colors"]:
            cow = {"breed": breed["id"], "color": color}
            banner("markt_%s_%s" % (breed["id"], color.removeprefix("COLOR_").lower()), szenen.viehmarkt(208, 44, cow)[2:])
    for building, german in (("house", "haupthaus"), ("stable", "kuhstall"), ("barn", "scheune"), ("granary", "speicher"), ("hayloft", "heuschober")):
        for level in range(1, 4 if building == "house" else 3):
            entry("ui_haus_%s_%d" % (building, level), rgba(meadow(75, 72, level, lambda: O.ausschnitt(O.spielbild(german + str(level)), 73, 70))))
        for z in range(4):
            # Heile Häuser zeigt der Entwurf von unten her; dabei bleibt vom Dach kaum etwas. Hier sitzt das Dach oben an.
            shot = (lambda: roof(O.haus_im_zustand(german, 0), 52, 36)) if z == 0 else (lambda: O.schadstelle(german, z, 52, 36))
            entry("ui_schaden_%s_%d" % (building, z), rgba(meadow(54, 38, z, shot)))
    entry("ui_siegel", rgba(O.SIEGEL))
    entry("ui_pfeil_dick", rgba(Z.karte("....0..\n....00.\n0000000\n....00.\n....0..")))
    for good, design in (("milk", "milch"), ("oats", "hafer")):
        entry("ui_ware_" + good, rgba(T.ware(design)))
    for good, symbol, corner in (("rye", "sack", "k_roggen"), ("hay", "heu", None)):
        entry("ui_ware_" + good, rgba(pile(symbol, corner)))
    entry("ui_pfeil_bau", rgba(Z.karte(PFEIL_BAU)))
    for kind in ["zins", "fron", "land", "gunst"]:
        entry("ui_bild_" + kind, rgba(O.kleinbild(52, 29, kind)))
    for kind, name in zip(["forke", "sense", "pflug", "wagen"], ["dung_fork", "scythe", "plough", "wagon"]):
        a = S.werkbild(kind)
        entry("ui_bild_" + name, rgba(a.n if isinstance(a, Blatt) else a))


# Kandidaten aus den Anzeigen; welche Figur es wird, entscheidet die Oberfläche.
PEOPLE = ("elske", "levke", "wobke", "fiete", "onno", "hauke")


def family():
    """Gesichter für Krug, Familienfenster und Lehre, dazu die Symbole der Wahlpunkte."""
    heads = {name: F.HB.brustbild(getattr(F.HB, name)) for name in PEOPLE}
    for name, a in heads.items():
        entry("ui_mensch_" + name, rgba(a[2:58, 15:69]))
        entry("ui_gross_" + name, rgba(a[2:62, 6:78]))
    heads.update(du=F.HB.brustbild(F.du), mudder=F.HB.brustbild(F.mudder), tochter=F.HB.brustbild(F.gesche_gross), sohn=F.HB.brustbild(F.hinnerk_gross))
    for name, a in heads.items():
        top = {"du": 8, "mudder": 9}.get(name, 4)
        entry("ui_wand_" + name, rgba(a[top:top + 50, 24:61]))
    for name, wer, top in (("maedchen", F.gesche, 15), ("junge", F.hinnerk, 15), ("tochter", F.gesche_gross, 6), ("sohn", F.hinnerk_gross, 6)):
        entry("ui_kind_" + name, rgba(F.HB.brustbild(wer)[top:top + 47, 18:66]))
    for sign in ("ring", "strauss", "geige", "hof"):
        entry("ui_zeichen_" + sign, rgba(T.zeichen(sign)))
    for trade, symbol in (("smith", "schmied"), ("carpenter", "zimmerei"), ("office", "kontor"), ("official", "lehnsherr")):
        entry("ui_stelle_" + trade, rgba(T.SYMBOL[symbol]))
    banner("krug", T.krug_bild(224))
    banner("familie", F.stube(268))


def sidelines():
    """Nebenbei: die Sachen auf dem Hof, ihre Kacheln und das Titelbild des Fensters."""
    for name in NB.MALER:
        a, shade = NB.sache(name)
        img = np.array(rgba(a))
        img[(a < 0) & shade] = (0x2b, 0x1c, 0x30, 80)
        entry("ui_side_" + name, Image.fromarray(img, "RGBA"), (NB.EX, NB.EY))
    for i, thing in enumerate(NB.SACHEN):
        name = thing[0]
        s = Blatt(np.full((36, 48), IDX["p"], np.int16))
        for k in range(16):
            s.zeile(1 + int(O.wuerfel(k, i, 3) * 43), 1 + int(O.wuerfel(k, i, 4) * 33), "o.o" if k % 3 else "r.r")
        a = NB.reif() if name == "obstwiese" else NB.sache(name)[0]
        x, y = NB.AUSSCHNITT[name]
        a = a[y:y + 36, x:x + 48]
        s.bild(a, 0, 0)
        entry("ui_neben_" + name, rgba(s.n))
        # Noch nicht zu haben: nur der Umriss in Holzfarben, mit Schloss.
        light = RGB[a].sum(-1)
        s.n[:] = IDX["1"]
        s.bild(np.where(a < 0, a, np.where(light > 330, IDX["3"], np.where(light > 200, IDX["2"], IDX["1"]))), 0, 0)
        s.bild(Z.karte(TA.SCHLOSS), 1, 1)
        entry("ui_neben_%s_zu" % name, rgba(s.n))
    banner("nebenbei", NB.hofbild(260))


def city(k):
    """Die Stadt aus dem Entwurf, dazu links der Krug. Er steht im Entwurf nur auf seinem eigenen Ausschnitt."""
    make = A.Ansicht.male

    def with_tavern(view, choice):
        view.spiel("krug", 84, 190, gruppe="tavern")
        # Der Rauch bekommt keinen Umriss.
        view.dinge = [d[:5] + ("",) if d[5] == "tavern" and d[2] + d[0].shape[0] < 140 else d for d in view.dinge]
        A.Ansicht.male = make
        return make(view, choice)

    A.Ansicht.male = with_tavern
    return A.stadt(k, [{}] * 8, None)


def sheet(w, h):
    return Blatt(np.full((h, w), -1, np.int16), b=w, h=h)


def talents():
    """Talentfenster: die Symbole offen und gesperrt, die drei Felder, Schloss, Haken, Truhe und die Bilder der Meisterstücke."""
    with open(os.path.join(ROOT, "data/lehnszeit/talents.json"), encoding="utf-8") as f:
        ids = json.load(f)
    blank = np.full((24, 24), -1, np.int16)
    for tree, name in (("field", "feld"), ("cow", "kuh"), ("talk", "schnack")):
        own = sorted((t for t in ids if t["tree"] == tree), key=lambda t: (t["row"], t["col"]))
        for t, design in zip(own, TA.BAEUME[name][1]):
            picture = design[1]()
            entry("ui_talent_" + t["id"], rgba(picture))
            entry("ui_talentzu_" + t["id"], rgba(TA.geritzt(picture)))
        masters = TA.BAEUME[name][2]
        low = 11 * any(isinstance(m[0], tuple) for m in masters)
        for i, t in enumerate(own[len(TA.BAEUME[name][1]):]):
            s = sheet(92, 128)
            TA.meisterkarte(s, 0, 0, i, False, baum=name)
            entry("ui_meister_" + t["id"], rgba(s.n[4:52 - low, 4:88]))
    for kind, size in (("voll", 36), ("offen", 32), ("zu", 32)):
        s = sheet(40, 40)
        # Bei „zu“ käme das Schloss mit, es hat sein eigenes Bild.
        was = TA.karte
        TA.karte = lambda text: was(text) if text is not TA.SCHLOSS else np.full((1, 1), -1, np.int16)
        TA.feld_talent(s, 4, 4, blank, kind, "")
        TA.karte = was
        off = 2 if kind == "voll" else 4
        part = s.n[off:off + size, off:off + size].copy()
        if kind == "voll":
            part[part < 0] = -1
        entry("ui_talentfeld_" + kind, rgba(part))
    entry("ui_schloss", rgba(TA.karte(TA.SCHLOSS)))
    entry("ui_freipunkt", rgba(TA.karte(TA.PUNKT)))
    entry("ui_schnack", rgba(TA.karte(TA.SCHNACK)))
    for name, draw, size in (("zu", TA.meister_zu, 44), ("offen", TA.meister_offen, 48)):
        s = sheet(56, 56)
        draw(s, 4, 4)
        off = 4 if name == "zu" else 2
        entry("ui_meistertruhe_" + name, rgba(s.n[off:off + size, off:off + size]))


def main():
    os.makedirs(OUT, exist_ok=True)
    herd = lambda: {"herd": [[x + PAD[0], y + PAD[1]] for x, y in spots], "herd_poses": ["steht-rechtsunten", "steht-rechtsunten", "steht-linksunten", "steht-linksunten"][:len(spots)]}
    place("city", city, {"viehmarkt": "market", "kontor": "office", "tavern": "tavern"}, [1], herd)
    place("manor", lambda k: A.gutshof(k, None), {"gut": "lord"}, [0, 1, 2, 3], dict)
    place("carpenter", lambda k: A.zimmerplatz(k, None), {"werkstatt": "workshop"}, [0, 1, 2, 3], dict)
    place("smithy", lambda k: S.dorfschmiede(k, None), {"schmiede": "smith"}, [0, 1, 2, 3], dict)
    Z.KARTE.jz = 1
    windows()
    family()
    sidelines()
    talents()
    with open(os.path.join(ROOT, "assets/graphics_orte.json"), "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join('%s: %s' % (json.dumps(k), json.dumps(v, ensure_ascii=False)) for k, v in sorted(table.items())) + "\n}\n")
    for old in os.listdir(OUT):
        if SUB + old.removesuffix(".import") not in pictures.values():
            os.remove(os.path.join(OUT, old))
    print("%d Bilder, %d Einträge" % (len(pictures), len(table)))


if __name__ == "__main__":
    main()
