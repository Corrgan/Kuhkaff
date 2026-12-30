#!/usr/bin/env python3
"""Übernimmt Bausteine der Epoche in assets/art/lehnszeit/ und schreibt assets/graphics_lehnszeit.json neu.

    python3 tools/import_art.py <Ordner mit gebaeude/, leute/, natur/ und tiere/> <Ordner mit den Köpfen>

Geholt wird nur, was assets/map.json nennt, dazu das Pferd aus dem Nebenbei. Maße, Fußpunkte, Bildzahl und Takt stehen in den bausteine.json der Zeichner.
Dazu kommen die Hofleute in allen Hoffarben und Karogrößen und die Kühe jeder Rasse und Farbe. Die Hofleute stehen im Ordner mit den Köpfen:
kahl, dazu Hüte, Haare und Bärte als Auflagen, deren Lage auflagen.json nennt. Zusammengesetzt werden sie erst im Spiel (ui/art.gd).
Boden, Weg und Wasser setzt das Werkzeug nach „land“ in assets/map.json aus Kacheln zusammen, Felder und Wiesen ebenso.
Mehrfach ausführen schadet nicht: Gleiche Bausteine ergeben gleiche Dateien. Braucht Python mit Pillow.
"""
import json
import math
import os
import re
import sys

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SUB = "lehnszeit/"
OUT = os.path.join(ROOT, "assets/art", SUB)
TABLE = os.path.join(ROOT, "assets/graphics_lehnszeit.json")
SEASONS = ["fruehling", "sommer", "herbst", "winter"]
AROUND = [(a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)]
# Name im Spiel: Kacheln je Jahreszeit
FIELDS = {"feld_brache": ["feld-brache"] * 3 + ["feld-verschneit"], "feld_gesaet": ["feld-gesaet"] * 3 + ["feld-verschneit"],
          "feld_roggen": ["feld-roggenhalbhoch"] * 3 + ["feld-verschneit"], "feld_roggen_reif": ["feld-roggenreif"] * 3 + ["feld-verschneit"],
          "feld_hafer_reif": ["feld-haferreif"] * 3 + ["feld-verschneit"],
          "feld_stoppel": ["feld-stoppeln"] * 3 + ["feld-verschneit"]}
MEADOWS = {"wiese": ["wiese-hoch-fruehling", "wiese-hoch-sommer", "wiese-hoch-herbst", "wiese-kurz-winter"],
           "wiese_gemaeht": ["wiese-kurz-fruehling", "wiese-gemaeht-sommer", "wiese-gemaeht-herbst", "wiese-kurz-winter"]}
# Gestalten der Hofleute: Figur und Haltung. Die Nummer steht im Spielstand (figure), neue kommen deshalb nur hinten dazu und
# auch in FIGURE_IS_FEMALE in core/family.gd.
FIGURES = [("bauer", "steht1"), ("baeuerin", "steht1"), ("bauer", "steht2"), ("oma", "steht1"), ("baeuerin", "steht2"), ("oma", "steht2"),
           ("jungbauer", "steht1"), ("jungbauer", "steht2")]
# Hemdfarben: Hoffarbe der Zeichner, Farbe der Stoffprobe in Listen. Auch ihre Nummer steht im Spielstand (shirt).
SHIRTS = [("rot", "#ad2f3b"), ("blau", "#4064a6"), ("senf", "#cc9843"), ("gruen", "#1f5646"),
          ("flieder", "#8c5b9c"), ("natur", "#74778c"), ("tuerkis", "#239690"), ("anthrazit", "#46465f")]
BREEDS = {"marsh": "kuh-marsch", "geest": "kuh-geest", "moor": "kuh-moor"}
# Fell: tiefster Ton, Schatten, Grundton, Licht. Gescheckte haben die Farbe des Fells unter den Flecken.
FUR = {"kuh-marsch": ["", "#28325f", "#46465f", "#74778c"], "kuh-geest": ["#5a2a30", "#8d4332", "#bc6b3d", "#e0995d"],
       "kuh-moor": ["#46465f", "#74778c", "#a8aaa6", "#dbd8c1"], "kalb": ["#5a2a30", "#8d4332", "#bc6b3d", "#e0995d"]}
COATS = {"red": ["#5a2a30", "#8d4332", "#bc6b3d", "#e0995d"], "red_pied": ["#5a2a30", "#8d4332", "#bc6b3d", "#e0995d"],
         "brown": ["#4c2f38", "#4c2f38", "#79493a", "#a87144"], "black": ["#2b1c30", "#2b1c30", "#2f2f45", "#46465f"],
         "black_pied": ["#28325f", "#28325f", "#46465f", "#74778c"], "blue_pied": ["#46465f", "#46465f", "#74778c", "#a8aaa6"],
         "grey": ["#46465f", "#74778c", "#a8aaa6", "#dbd8c1"]}

table = {}
written = set()


def die(text):
    sys.exit("FEHLER: " + text)


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save(img, name):
    img.save(os.path.join(OUT, name), optimize=True)
    written.add(name)
    return SUB + name


def flat(img):
    """Weniger Platz: 256 Farben reichen, die Palette hat keine 60. Durchsichtig bleibt durchsichtig."""
    colors = img.convert("RGB").getcolors(256)
    return img.convert("RGB").quantize(len(colors), dither=0) if colors and img.getextrema()[3][0] == 255 else img


def noise(*key):
    """Zufall aus der Lage, bei jedem Lauf gleich."""
    h = 2166136261
    for k in key:
        h = ((h ^ (k & 0xFFFFFFFF)) * 16777619) & 0xFFFFFFFF
        h ^= h >> 13
    return ((h * 2654435761) & 0xFFFFFFFF) / 2 ** 32


def soft(x, y, cell):
    x, y = x / cell, y / cell
    i, j = math.floor(x), math.floor(y)
    u, v = (t * t * (3 - 2 * t) for t in (x - i, y - j))
    top = noise(i, j, 3) * (1 - u) + noise(i + 1, j, 3) * u
    low = noise(i, j + 1, 3) * (1 - u) + noise(i + 1, j + 1, 3) * u
    return top * (1 - v) + low * v


class Parts:
    """Ein Ordner der Zeichner mit seiner bausteine.json."""

    def __init__(self, folder, pictures=""):
        self.folder = os.path.join(folder, pictures)
        self.data = load(os.path.join(folder, "bausteine.json"))
        self.moves = self.data["bewegungen"]
        self.cache = {}

    def picture(self, name, number=None):
        file = name + (".png" if number is None else "-%d.png" % number)
        if file not in self.cache:
            path = os.path.join(self.folder, file)
            if not os.path.exists(path):
                die("Bild fehlt: " + path)
            self.cache[file] = Image.open(path).convert("RGBA")
        return self.cache[file]

    def pictures(self, name):
        m = self.moves[name]
        many = [self.picture(name, i + 1) for i in range(m["bilder"])] if m["bilder"] > 1 or not os.path.exists(os.path.join(self.folder, name + ".png")) else [self.picture(name)]
        for img in many:
            if img.size != (m["breite"], m["hoehe"]):
                die("%s ist %s, angegeben ist %d × %d" % (name, img.size, m["breite"], m["hoehe"]))
        return many

    def tile(self, onto, name, x, y, pick=0.0, frame=None):
        """Kachel auf ihren Anker legen. pick wählt die Abwandlung, frame das Bild einer Bewegung."""
        if name not in self.moves:
            die("Kachel fehlt: " + name)
        many = self.pictures(name)
        img = many[int(pick * len(many)) if frame is None else frame % len(many)]
        ax, ay = self.moves[name]["anker"]
        onto.alpha_composite(img, (x - ax, y - ay)) if x >= ax and y >= ay else onto.alpha_composite(img, (max(x - ax, 0), max(y - ay, 0)), (max(ax - x, 0), max(ay - y, 0)))

    def moving(self, name):
        m = self.moves[name]
        many = self.pictures(name)
        files = [save(img, "%s-%02d.png" % (name, i)) for i, img in enumerate(many)] if len(many) > 1 else [save(many[0], name + ".png")]
        e = {"files": files, "size": [m["breite"], m["hoehe"]], "anchor": m["anker"], "scale": 1}
        if m["bilder_je_sekunde"] and len(many) > 1:
            e["moves"] = {"idle": {"frames": [i - 1 for i in m.get("ablauf") or range(1, len(many) + 1)], "fps": m["bilder_je_sekunde"]}}
        return e

    def shadow(self, name, anchor, at):
        """Schatten als volle Maske, die Deckkraft gibt das Spiel allen zusammen."""
        img = self.picture(name).copy()
        img.putalpha(img.getchannel("A").point(lambda v: 255 if v else 0))
        return {"shadow": save(img, name + ".png"), "shadow_offset": [anchor[0] - at[0], anchor[1] - at[1]]}


def seasonal(name, entries):
    """Vier Einträge zu einem Namen, None = in dieser Jahreszeit nicht da."""
    table[name] = {"seasons": entries}


# --- Dinge auf der Karte -----------------------------------------------------------------------------

def animal(src, name):
    m = src.moves[name]
    table[name] = src.moving(name) | src.shadow(m["schatten"]["datei"].removesuffix(".png"), m["anker"], m["schatten"]["anker"])


def person(src, name):
    """Der Schatten der Leute ist so groß wie das Bild und hat denselben Fußpunkt."""
    anchor = src.moves[name]["anker"]
    return src.moving(name) | src.shadow(name + "-schatten", anchor, anchor)


def farmers(src, wear):
    """Jede Gestalt in jeder Hemdfarbe und jeder Karogröße. Die Bilder sind je Gestalt dieselben, nur der Farbtausch wechselt.
    head ist die Lage des Kopfs je Einzelbild, natural die eigene Farbe von Haar und Bart.
    Wer grüßt, hebt im Bild greet den Arm vor den Hut: Der Arm liegt als eigenes Bild obenauf."""
    for i, (who, pose) in enumerate(FIGURES):
        usual = wear["vorgabe"][who]
        head = {"head": wear["kopf"]["%s-%s" % (who, pose)], "natural": [usual["haarfarbe"], usual["bartfarbe"]]}
        greets = "%s-%s" % (who, pose) in wear["gruss"]["figuren"]
        for check in ("arm", "mittel", "reich"):
            name = "%s-%s-%s-unten" % (who, check, pose)
            look = person(src, name)
            masks = [save(src.picture("%s-%d-hemd" % (name, n + 1)), "%s-%02d-hemd.png" % (name, n)) for n in range(len(look["files"]))]
            for k, (color, cloth) in enumerate(SHIRTS):
                swap = {a: b for a, b in src.data["hoffarben"][who][color].items() if a != b}
                more = {"greet": wear["gruss"]["einzelbild"] - 1, "arm": "arm_%d-%s" % (k, check)} if greets else {}
                table["hof_%d_%d-%s" % (i, k, check)] = look | {"shirt": cloth} | head | more | ({"swap": swap, "masks": masks} if swap else {})
                if greets:
                    arm = wear["arm"][check]
                    table[more["arm"]] = overlay(src, arm["datei"], arm["lage"]) | ({"swap": swap, "masks": [keep(src, arm["maske"])]} if swap else {})


def keep(src, file):
    return save(src.picture(file.removesuffix(".png")), file)


def overlay(src, file, at):
    """Ein Bild, das auf einem anderen liegt. at ist die Lage der linken oberen Ecke."""
    return {"files": [keep(src, file)], "size": list(src.picture(file.removesuffix(".png")).size), "anchor": [0, 0], "scale": 1, "at": at}


def heads(src, wear):
    """Hüte, Haare und Bärte. Die Lage gilt ab dem Kopf der Gestalt. Haare und Bärte gibt es in jeder Haarfarbe, getauscht werden die vier Grundtöne.
    greet gilt beim Gruß mit Hut, das tun nur Männer: Der Hut rutscht tiefer, und Haare über der Krempe fehlen."""
    for name, e in wear["auflagen"].items():
        lower = wear["gruss"]["hut_versatz"] if e["ebene"] == "hut" else [0, 0]
        for color, tones in {"": []}.items() if e["ebene"] == "hut" else wear["haarfarben"]["farben"].items():
            swap = {a: b for a, b in zip(wear["haarfarben"]["grundtoene"], tones) if a != b}
            swap = {"swap": swap} if swap else {}
            key = "kopf_%s%s" % (name, color and "-" + color)
            table[key] = overlay(src, e["datei"], e["versatz"]) | swap
            if e["geschlecht"] == "m" and ("gruss" in e or any(lower)):
                g = e.get("gruss", e)
                table[key + "_gruss"] = overlay(src, g["datei"], [g["versatz"][0] + lower[0], g["versatz"][1] + lower[1]]) | swap
                table[key]["greet"] = key + "_gruss"


def cattle(src, poses):
    """Rasse gibt die Gestalt, die Fellfarbe wird getauscht. Kälber stehen nur."""
    def beast(name, art, color):
        m = src.moves[name]
        swap = {a: b for a, b in zip(FUR[art], COATS[color]) if a and a != b}
        return src.moving(name) | src.shadow(m["schatten"]["datei"].removesuffix(".png"), m["anker"], m["schatten"]["anker"]) | ({"swap": swap} if swap else {})
    for breed in load(os.path.join(ROOT, "data/lehnszeit/breeds.json")):
        for color in [c.removeprefix("COLOR_").lower() for c in breed["colors"]]:
            for pose in poses:
                art = BREEDS[breed["id"]]
                table["kuh_%s_%s-%s" % (breed["id"], color, pose)] = beast(art + "-" + pose, art, color)
                calf = "steht-" + pose.split("-")[1]
                table["kalb_%s-%s" % (color, calf)] = beast("kalb-" + calf, "kalb", color)


def house(src, name):
    d = src.data["gebaeude"].get(name) or src.data["einzelteile"][name]
    size, anchor = [d["breite"], d["hoehe"]], d["anker"]
    dark = src.shadow(d["schatten"]["datei"].removesuffix(".png"), anchor, d["schatten"]["anker"])
    parts = []
    for part in [p for p in d.get("bewegte_teile", []) if "kaputt" not in p]:
        table[part] = src.moving(part)
        parts.append({"art": part, "at": [0, 0]})
    if d.get("rauch"):
        table["rauch-zieht"] = src.moving("rauch-zieht")
        parts.append({"art": "rauch-zieht", "at": [d["rauch"][0] - anchor[0], d["rauch"][1] - anchor[1]]})
    for look in ("normal", "verschneit"):
        img = src.picture(name + "-" + look)
        if list(img.size) != size:
            die("%s-%s ist %s, angegeben ist %s" % (name, look, img.size, size))
        if look == "normal" and d.get("bewegung"):
            e = src.moving(d["bewegung"])
        else:
            e = {"files": [save(img, "%s-%s.png" % (name, look))], "size": size, "anchor": anchor, "scale": 1}
        table[name + "-" + look] = e | dark | ({"parts": parts} if parts else {})
    seasonal(name, [name + "-normal"] * 3 + [name + "-verschneit"])


def plant(src, name):
    """„eiche1“, „schilf-a“, „zaun-0101“, „tor-zu-no“: Die Jahreszeit steht bei den Zeichnern mitten im Namen."""
    first, _, rest = name.partition("-")
    rest = "-" + rest if rest else ""
    found = []
    for s in SEASONS:
        tries = [first + "-" + s + rest, name + "-" + s + "-wind"]
        if first == "tor":
            word, way = rest[1:].split("-")
            tries = ["tor-%s%s-%s" % (word, "winter" if s == "winter" else "", way)]
        found.append(next((t for t in tries if t in src.moves), None))
    if found[1] and found[3] and not found[0] and not found[2]:
        found[0] = found[2] = found[1]
    if not any(found):
        die("Unbekannt: " + name)
    for n in set(found) - {None}:
        e = src.moving(n)
        if n + "-schatten" in src.moves:
            e |= src.shadow(n + "-schatten", src.moves[n]["anker"], src.moves[n + "-schatten"]["anker"])
        table[n + "-bild"] = e
    seasonal(name, [n and n + "-bild" for n in found])


# --- Land --------------------------------------------------------------------------------------------

def line(points):
    """Rasterpunkte auf geraden Strecken. Ein Rasterpunkt (i, j) liegt bei x = 16 (i - j), y = 8 (i + j)."""
    out = [tuple(points[0])]
    for a, b in zip(points, points[1:]):
        if a[0] != b[0] and a[1] != b[1]:
            die("Strecke %s bis %s läuft nicht am Raster entlang" % (a, b))
        n = max(abs(b[0] - a[0]), abs(b[1] - a[1]))
        out += [(a[0] + (b[0] - a[0]) * k // n, a[1] + (b[1] - a[1]) * k // n) for k in range(1, n + 1)]
    return out


def spread(plan):
    points = {}
    for way in plan:
        for p in line(way["line"]) if "line" in way else [(i, j) for i in range(way["area"][0], way["area"][2] + 1) for j in range(way["area"][1], way["area"][3] + 1)]:
            points[p] = max(points.get(p, 0), way["width"])
    for p in [tuple(p) for way in plan for p in way.get("without", [])]:
        points.pop(p, None)
    for i, j in points:
        if not any(p in points for p in ((i + 1, j), (i - 1, j), (i, j + 1), (i, j - 1))):
            die("Einzelner Punkt %d, %d" % (i, j))
    return points


def corners(i, j):
    return [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]


def land(src, plan):
    wide, high = plan["size"]
    ways, water = spread(plan["land"]["ways"]), spread(plan["land"]["water"])
    for i, j in water:
        if any((i + a, j + b) in ways for a, b in AROUND):
            die("Weg am Wasser bei %d, %d" % (i, j))
    grid = lambda at: ((at[0] // 16 + at[1] // 8) // 2, (at[1] // 8 - at[0] // 16) // 2)
    meadow, field = set(), set()
    for name, into, (n, m) in (("meadows", meadow, (4, 3)), ("fields", field, (4, 2))):
        for at in plan[name]:
            i, j = grid(at)
            if [16 * (i - j), 8 * (i + j)] != at:
                die("%s %s liegt nicht auf dem Raster" % (name, at))
            into |= {(i + a, j + b) for a in range(n) for b in range(m)}
    for i, j in meadow | field:
        if any((p[0] + a, p[1] + b) in water for p in corners(i, j) for a, b in AROUND):
            die("Feld oder Wiese am Wasser bei %d, %d" % (i, j))
        if any(p in ways for p in corners(i, j)):
            die("Feld oder Wiese auf dem Weg bei %d, %d" % (i, j))

    def raw(i, j):
        n = soft((i - j) * 16, (i + j) * 8, 62)
        return 1 if n > .66 else -1 if n < .30 else 0

    def patch(i, j):
        if any((i + a, j + b) in ways or (i + a, j + b) in water for a, b in AROUND):
            return 0
        if any((i + a, j + b) in meadow for a in (-1, 0) for b in (-1, 0)):
            return 0
        g = raw(i, j)
        return 0 if g < 0 and any(raw(i + a, j + b) > 0 for a, b in AROUND) else g

    seen = [(i, j) for i in range(-60, 140) for j in range(-60, 140) if -16 <= (i - j) * 16 <= wide + 16 and -16 <= (i + j) * 8 <= high]
    seen.sort(key=lambda p: (p[0] + p[1], p[0]))
    middle = {p for p in water if all((p[0] + a, p[1] + b) in water for a, b in AROUND)}
    wet = [(i, j) for i, j in seen if any(p in water for p in corners(i, j))]
    box = [max(min((i - j) * 16 for i, j in wet) - 16, 0), max(min((i + j) * 8 for i, j in wet), 0),
           min(max((i - j) * 16 for i, j in wet) + 16, wide), min(max((i + j) * 8 for i, j in wet) + 16, high)]
    names = []
    for s in SEASONS:
        ground = Image.new("RGBA", (wide, high))
        for i, j in seen:
            x, y, c = (i - j) * 16, (i + j) * 8 + 8, corners(i, j)
            if (i, j) in wet:
                continue
            way, spot = [ways.get(p, 0) for p in c], [patch(*p) for p in c]
            name = "boden-%s-glatt" % s
            if any(way):
                name = "weg-%s-%d%d%d%d" % (s, *way)
            elif 1 in spot:
                name = "boden-%s-hell%s" % (s, "".join("1" if q == 1 else "0" for q in spot))
            elif -1 in spot:
                name = "boden-%s-dunkel%s" % (s, "".join("1" if q == -1 else "0" for q in spot))
            src.tile(ground, name, x, y, noise(i, j, 101))
        frames = []
        for f in range(src.moves["wasser-%s-2222a" % s]["bilder"]):
            sea = Image.new("RGBA", (wide, high))
            for deep in (False, True):
                for i, j in wet:
                    c = corners(i, j)
                    bits = [int(p in middle) if deep else water.get(p, 0) for p in c]
                    if deep and (s == "winter" or not any(bits)):
                        continue
                    full = all(b == (1 if deep else 2) for b in bits)
                    letter = "abcdefgh"[int(noise(i, j, 108 if deep else 107) * (8 if full else 4))]
                    src.tile(sea, "%s-%s-%d%d%d%d%s" % ("wassertief" if deep else "wasser", s, *bits, letter), (i - j) * 16, (i + j) * 8 + 8, frame=f)
            frames.append(sea.crop(box))
        ground.alpha_composite(frames[0], (box[0], box[1]))
        if ground.getextrema()[3][0] != 255:
            die("Loch im Boden, " + s)
        name = "boden-" + s
        table[name] = {"files": [save(flat(ground), name + ".png")], "size": [wide, high], "anchor": [0, 0], "scale": 1}
        if len(frames) > 1:
            files = [save(img, "wasser-%s-%02d.png" % (s, f)) for f, img in enumerate(frames)]
            table["wasser-" + s] = {"files": files, "size": [box[2] - box[0], box[3] - box[1]], "anchor": [0, 0], "scale": 1,
                                    "moves": {"idle": {"frames": list(range(len(files))), "fps": src.moves["wasser-%s-2222a" % s]["bilder_je_sekunde"]}}}
            table[name]["parts"] = [{"art": "wasser-" + s, "at": box[:2]}]
        names.append(name)
    seasonal("boden", names)


# Brache, gesät und Stoppel unterscheidet man von weitem nur an der Helligkeit: Die Brache ist blass und trocken ohne
# Grün (grüne Tupfen sahen nach Saat aus), das Gesäte dunkle, frische Erde mit hellem Korn, die Stoppel bleibt dazwischen.
TINTS = {"feld-brache": {"a2714f": "c99a68", "a87144": "c99a68", "79493a": "a87144", "317842": "9a6a3f", "4f963f": "a87144",
                         "98c74c": "e3be8a", "72ad42": "e3be8a", "c99a68": "e3be8a"},
         "feld-gesaet": {"a2714f": "79493a", "a87144": "79493a", "79493a": "4c2f38", "c99a68": "eac25a", "eac25a": "fce596"}}


def tinted(img, colors):
    table_ = {tuple(bytes.fromhex(a)): tuple(bytes.fromhex(b)) for a, b in colors.items()}
    out = img.copy()
    out.putdata([(*table_.get(p[:3], p[:3]), p[3]) for p in img.getdata()])
    return out


def acre(src, name, n, m, tiles):
    """Ein Stück Land aus n × m Kacheln, für jede Jahreszeit. Fußpunkt ist die obere Ecke."""
    up, side = 16, 4
    for tile in tiles:
        if tile in table:
            continue
        img = Image.new("RGBA", ((n + m) * 16 + 2 * side, (n + m) * 8 + up + 2))
        for i, j in sorted(((i, j) for i in range(n) for j in range(m)), key=sum):
            full = tile if tile.startswith("wiese") else "%s-%d%d%d%d" % (tile, j == 0, i == n - 1, j == m - 1, i == 0)
            src.tile(img, full, side + (m + i - j) * 16, up + (i + j) * 8 + 8, noise(i, j, 103))
        if tile in TINTS:
            img = tinted(img, TINTS[tile])
        table[tile] = {"files": [save(img, tile + ".png")], "size": list(img.size), "anchor": [side + m * 16, up], "scale": 1}
    seasonal(name, tiles)


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    folder = sys.argv[1]
    houses, animals, nature = Parts(os.path.join(folder, "gebaeude")), Parts(os.path.join(folder, "tiere")), Parts(os.path.join(folder, "natur"), "bausteine")
    people, hofleute = Parts(os.path.join(folder, "leute")), Parts(sys.argv[2])
    wear = load(os.path.join(sys.argv[2], "auflagen.json"))
    plan = load(os.path.join(ROOT, "assets/map.json"))
    own = load(os.path.join(ROOT, "assets/graphics.json"))
    os.makedirs(OUT, exist_ok=True)
    land(nature, plan)
    for name, tiles in FIELDS.items():
        acre(nature, name, 4, 2, tiles)
    for name, tiles in MEADOWS.items():
        acre(nature, name, 4, 3, tiles)
    for name in sorted(set(plan["weather"].values())):
        table[name] = nature.moving(name)
    farmers(hofleute, wear)
    heads(hofleute, wear)
    cattle(animals, sorted(set(plan["cow_poses"]) | {"steht-rechtsunten"}))
    # Das Pferd steht erst auf der Karte, wenn es jemand kauft (ui/map.gd).
    for name in sorted(({t["art"] for t in plan["things"]} | {"pferd-steht-linksunten"}) - set(own)):
        if name in animals.moves:
            animal(animals, name)
        elif name in people.moves:
            table[name] = person(people, name)
        elif name in houses.data["gebaeude"] or name in houses.data["einzelteile"]:
            house(houses, name)
        else:
            plant(nature, name)
    with open(TABLE, "w", encoding="utf-8") as f:
        f.write("{\n" + ",\n".join("  %s: %s" % (json.dumps(k, ensure_ascii=False), json.dumps(v, ensure_ascii=False)) for k, v in sorted(table.items())) + "\n}\n")
    for name in written:
        with open(os.path.join(OUT, name + ".import"), "w", encoding="utf-8") as f:
            f.write('[remap]\n\nimporter="keep"\n')
    for file in sorted(os.listdir(OUT)):
        if file.removesuffix(".import") not in written:
            os.remove(os.path.join(OUT, file))
            print("entfernt:", file)
    print("%d Einträge, %d Bilder, %d kB" % (len(table), len(written), sum(os.path.getsize(os.path.join(OUT, n)) for n in written) // 1024))


main()
