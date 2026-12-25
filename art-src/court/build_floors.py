#!/usr/bin/env python3
"""Lays out the Buried Court, crypt floors 10 to 12, in data/barrow.json.

    python3 art-src/court/build_floors.py
    python3 art-src/crypt-routes/reroute.py             (always after it: this lays the halls straight)
    python3 art-src/crypt-braziers/place_braziers.py
    python3 art-src/crypt-secrets/place_secrets.py

Takes out what it wrote before and writes it again; the other floors stay as they are. "map" as an
argument prints the floors instead. Each floor is 80 x 91 tiles. The Court lies east of the Ember Vault (AT) though it comes before it on the way down,
because the Vault was there first and old saves remember where they stood in it. Coordinates below are the
floor's own (x to the right, y down); you arrive at the bottom and the boss holds the stair at the top."""
import collections
import json
import math
import os
import random
import re
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PATH = os.path.join(ROOT, "data", "barrow.json")
FIRST, LAST, W, H = 10, 12, 80, 91
AT = {9: 800, 10: 1200, 11: 1300, 12: 1400, 13: 900}      # where each floor starts; 9 and 13 are the neighbours
THEME, SECTION, PART = "court", 4, "The Buried Court"

FLOORS = {
    10: dict(
        name="The Palace Gate", levels=[27, 29], hp=2.42, dmg=2.25, start=(39, 84),
        rooms=[("arr", "The King's Stair", 33, 77, 12, 10, "arrive"),
               ("shelf", "The Fallen Forecourt", 24, 54, 32, 17, "cave"),
               ("drift", "The Long Cloister", 5, 50, 13, 20, "cave"),
               ("hang", "The Dripping Hall", 63, 48, 13, 20, "cave"),
               ("column", "The Last Watch", 7, 24, 20, 18, "hall"),
               ("fall", "The Broken Arch", 33, 27, 14, 20, "cave"),
               ("crev", "The Royal Crypt", 54, 23, 21, 18, "cave"),
               ("court_gate", "The Inner Gate", 27, 4, 26, 15, "boss")],
        halls=[(39, 70, 39, 77, 5), (17, 61, 24, 61, 4), (55, 58, 63, 58, 4), (11, 41, 11, 50, 4), (69, 40, 69, 48, 4),
               (39, 46, 39, 54, 5), (26, 36, 33, 36, 4), (46, 33, 54, 33, 4), (39, 20, 39, 27, 5), (20, 22, 60, 22, 3), (20, 22, 20, 25, 4), (60, 22, 60, 24, 4),
               (18, 47, 28, 55, 0)],
        islands=[(33, 61), (34, 61), (33, 62), (46, 64), (47, 64), (47, 65), (39, 37), (40, 37), (62, 31), (68, 34), (15, 33), (21, 30), (10, 59), (69, 57)],
        arena=dict(boss="court_captain", door=(38, 40, 19), pillars=[(33, 9), (47, 9), (33, 14), (47, 14)], at=(40, 8)),
        braziers=[(29, 56), (51, 69), (8, 52), (73, 50), (9, 40), (25, 26), (45, 45), (56, 39), (73, 25), (36, 20)],
        chests=[(6, 68), (74, 67), (74, 39)],
        traps=[(39, 74), (20, 61), (59, 58), (11, 45), (30, 36), (50, 33)],
        dead=[(29, 65, 200), (50, 57, 160), (9, 27, 20), (13, 27, 0), (17, 27, 0), (21, 27, 0), (25, 38, 180), (43, 40, 90), (66, 62, 270), (57, 28, 60)],
        lore=[("king_stair", "Cut Over the Stair", "carving", (43, 79.5),
               "Down this stair went Osric, Halla and Osric the Younger, kings, with four hundred men and a chain.\n\nThe hill was burning from underneath in those days. Under the names, in letters no thane ever used: IT IS HELD. BUILD HERE, AND KEEP COURT."),
              ("last_watch", "Orders of the Last Watch", "tablet", (17, 39.5),
               "Stand until the Queen says rest.\n\nBelow it, scratched with the point of a sword, forty small marks in a row, and then one long line, as if the hand had stopped caring where one day ended.")],
    ),
    11: dict(
        name="The Candle Court", levels=[30, 32], hp=2.5, dmg=2.35, start=(39, 84),
        rooms=[("arr", "The Courtiers' Stair", 33, 77, 12, 10, "arrive"),
               ("gallery", "The Long Gallery", 32, 36, 15, 35, "nave"),
               ("mirrors", "The Hall of Mirrors", 6, 55, 19, 16, "hall"),
               ("garden", "The Dead Garden", 54, 55, 20, 16, "cave"),
               ("petition", "The Petitioners", 6, 31, 19, 16, "hall"),
               ("feast", "The Unfinished Feast", 54, 31, 20, 16, "hall"),
               ("ante", "The Antechamber", 18, 23, 44, 7, "hall"),
               ("court_kennel", "The Kennel Court", 27, 4, 26, 14, "boss")],
        halls=[(39, 70, 39, 77, 5), (24, 62, 32, 62, 4), (46, 62, 54, 62, 4), (24, 38, 32, 38, 4), (46, 38, 54, 38, 4),
               (14, 46, 14, 55, 4), (64, 46, 64, 55, 4), (39, 29, 39, 36, 6), (21, 29, 21, 31, 4), (57, 29, 57, 31, 4), (39, 19, 39, 23, 5)],
        islands=[(35, 41), (43, 41), (35, 48), (43, 48), (35, 55), (43, 55), (35, 62), (43, 62), (60, 60), (68, 65), (61, 66), (26, 26), (53, 26)],
        arena=dict(boss="pale_huntsman", door=(38, 40, 18), pillars=[(33, 11), (46, 11)], at=(40, 8)),
        braziers=[(33, 69), (45, 37), (8, 57), (23, 69), (72, 57), (56, 69), (8, 45), (72, 33), (20, 28), (59, 24)],
        chests=[(7, 69), (73, 70), (7, 32)],
        traps=[(39, 73), (28, 62), (50, 62), (14, 51), (64, 51), (39, 33)],
        dead=[(9, 60, 90), (9, 64, 90), (21, 57, 200), (21, 64, 250), (10, 35, 160), (13, 35, 180), (16, 35, 200), (12, 41, 170), (18, 41, 190), (59, 36, 90), (59, 41, 90), (69, 36, 270), (69, 41, 270), (66, 58, 0)],
        lore=[("court_roll", "The Court Roll", "journal", (22, 45.2),
               "Present at the high table of Queen Ysmere: the Lords of the Nine Fords. The Lady of Larks. Their children. Their hounds.\n\nPresent. Present. Present. The clerk has written it down the whole page, and the last one is only half finished."),
              ("treaty", "The Offer of the Thanes", "tablet", (71, 44.8),
               "To the Queen under the hill. Your chain grows thin and your court grows old. Give us the stair behind your throne, and the thanes of Aldmere will feed what is down there, a little at a time, and it will sleep.\n\nUnder it, in the thin tall letters of the court: And when it is hungry, thane, whom will you feed it?")],
    ),
    12: dict(
        name="The Black Throne", levels=[32, 34], hp=2.62, dmg=2.6, start=(39, 84),
        rooms=[("arr", "The Last Landing", 33, 78, 12, 9, "arrive"),
               ("walk", "The Queen's Walk", 33, 52, 13, 21, "nave"),
               ("crowns", "The Vault of Crowns", 7, 55, 18, 17, "hall"),
               ("guard", "The Sleeping Guard", 54, 55, 19, 17, "hall"),
               ("approach", "The Black Approach", 12, 41, 56, 8, "hall"),
               ("court_throne", "The Black Throne", 20, 4, 39, 31, "boss")],
        halls=[(39, 72, 39, 78, 5), (24, 63, 33, 63, 4), (45, 63, 54, 63, 4), (39, 48, 39, 52, 6), (15, 48, 15, 55, 4), (64, 48, 64, 55, 4), (39, 36, 39, 41, 5)],
        islands=[(36, 57), (42, 57), (36, 62), (42, 62), (36, 67), (42, 67), (20, 44), (28, 45), (50, 45), (58, 44), (13, 62), (18, 66), (60, 60), (66, 60), (60, 66), (66, 66)],
        arena=dict(boss="queen_ysmere", door=(38, 40, 35), pillars=[], at=(39, 12)),
        braziers=[(34, 71), (45, 53), (9, 57), (23, 70), (56, 57), (71, 70), (14, 47), (66, 42), (35, 42)],
        chests=[(8, 70), (72, 56), (13, 42)],
        traps=[(39, 75), (28, 63), (50, 63), (15, 52), (64, 52)],
        dead=[(57, 63, 90), (63, 57, 180), (63, 69, 0), (69, 63, 270), (57, 69, 45), (69, 57, 225), (11, 66, 90), (21, 58, 230), (25, 42, 0), (31, 42, 0), (47, 42, 0), (53, 42, 0)],
        lore=[("queen_word", "The Queen's Word", "carving", (44, 80.8),
               "The chain holds while there is a crown above it and a court sitting. So we shall sit. No one is to rise until the candles burn down.\n\nI have told the candles not to."),
              ("bargain", "What the Chain Was For", "tablet", (17, 47.6),
               "Three kings forged it. Every ruler since has been a link of it. While the court sits, the fire sleeps badly and stays where it is.\n\nWhoever breaks up this court had better be ready to go down after it.")],
    ),
}
# the boss that holds the stair down to each floor, 13 being the way on into the Ember Vault
STAIRS = {10: ("skrag", "Goblin fetishes and a wall of hot rock block the way. Skrag the Ember-Eater's magic holds it shut."),
          11: ("court_captain", "The inner gate is shut, and somebody on the other side of the hall is still holding it shut."),
          12: ("pale_huntsman", "Dogs growl on the stair the moment you come near. The Huntsman hasn't called the hunt off."),
          13: ("queen_ysmere", "The stair behind the throne is chained from wall to wall. Nobody goes down while the court is sitting.")}

# Who stands together, for each floor. fill(): the share of each band.
BANDS = {
    10: [(["palace_guard", "palace_guard"], 6), (["waxen_ghoul", "waxen_ghoul", "waxen_ghoul"], 5), (["palace_guard", "waxen_ghoul"], 3),
         (["bone_weaver", "bone_weaver"], 4), (["marble_guard"], 2), (["bone_weaver"], 2), (["marble_guard", "palace_guard"], 1)],
    11: [(["pale_courtier", "pale_courtier"], 6), (["palace_guard", "pale_courtier"], 5), (["court_hound", "court_hound"], 4),
         (["marble_guard", "pale_courtier"], 2), (["court_hound", "court_hound", "court_hound"], 2), (["marble_guard"], 2), (["waxen_ghoul", "waxen_ghoul"], 2)],
    12: [(["marble_guard", "palace_guard"], 6), (["palace_guard", "palace_guard", "palace_guard"], 5), (["pale_courtier", "marble_guard"], 3),
         (["court_hound", "court_hound"], 3), (["pale_courtier", "pale_courtier"], 2), (["marble_guard", "marble_guard"], 1)],
}
FEW = [1.65, 1.35, 1.1]
OURS = {"court_captain", "pale_huntsman", "queen_ysmere", "palace_guard", "waxen_ghoul", "bone_weaver", "marble_guard", "pale_courtier", "court_hound"}


def strip(b):
    """Takes these floors back out of the crypt."""
    def ours(e):
        x = (e["at"] if "at" in e else [e["x"]])[0] if isinstance(e, dict) else e[0]
        return AT[FIRST] - 5 <= x < AT[LAST] + W + 5
    for k in ["rooms", "halls", "pillars", "coffins", "braziers", "bones", "gore", "chests", "decor", "traps", "stairs", "level_info",
              "corpses", "lore", "waystones", "props", "lava", "arenas"]:
        b[k] = [e for e in b[k] if not ours(e)]
    b["spawns"] = {t: v for t, v in b["spawns"].items() if t not in OURS}
    b["light_loop"]["start_lit_rooms"] = [r for r in b["light_loop"]["start_lit_rooms"] if r not in ("court_gate", "court_kennel", "court_throne")]


def grid(f):
    g = [[0] * W for _ in range(H)]

    def cut(x0, y0, w, h, v=1):
        for y in range(y0, y0 + h):
            for x in range(x0, x0 + w):
                g[y][x] = v
    rng = random.Random(f["name"])
    for r in f["rooms"]:
        cut(*r[2:6])
        if r[6] == "cave":                      # a cave's corners are never square: take uneven bites out of them
            x, y, w, h = r[2:6]
            for cx, cy, sx, sy in ((x, y, 1, 1), (x + w - 1, y, -1, 1), (x, y + h - 1, 1, -1), (x + w - 1, y + h - 1, -1, -1)):
                n = rng.randint(2, 4)
                for i in range(n):
                    for j in range(n - i):
                        g[cy + sy * j][cx + sx * i] = 0
    for x1, y1, x2, y2, w in f["halls"]:
        if w == 0:                              # a slanting crack, three wide
            n = max(abs(x2 - x1), abs(y2 - y1)) * 2
            for i in range(n + 1):
                cut(round(x1 + (x2 - x1) * i / n) - 1, round(y1 + (y2 - y1) * i / n) - 1, 3, 3)
            continue
        lo = (w - 1) // 2
        if x1 == x2:
            cut(x1 - lo, min(y1, y2), w, abs(y2 - y1) + 1)
        else:
            cut(min(x1, x2), y1 - lo, abs(x2 - x1) + 1, w)
    a = f["rooms"][-1]
    x, y, w, h = a[2:6]
    cut(x - 1, y - 1, w + 2, h + 2, 0)          # solid rock all round the boss, and one door
    cut(x, y, w, h)
    d0, d1, dy = f["arena"]["door"]
    assert dy == y + h, f["name"]
    cut(d0, dy, d1 - d0 + 1, 1)
    for px, py in f["islands"] + f["arena"]["pillars"]:
        g[py][px] = 0
    return g


def reach(g, start, block=()):
    seen, q = {start: 0}, collections.deque([start])
    while q:
        x, y = q.popleft()
        for a, c in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if g[c][a] and (a, c) not in seen and (a, c) not in block:
                seen[(a, c)] = seen[(x, y)] + 1
                q.append((a, c))
    return seen


def main():
    text = open(PATH, encoding="utf-8").read()
    b = json.loads(text)
    strip(b)
    looking = "map" in sys.argv
    names = {li["n"]: li["name"] for li in b["level_info"]} | {n: f["name"] for n, f in FLOORS.items()}
    next(st for st in b["stairs"] if st["id"] == "down9").update(to=[AT[10] + 39, 84], label="Down to " + names[10], sealed_text=STAIRS[10][1])
    next(st for st in b["stairs"] if st["id"] == "up13").update(to=[AT[12] + 39, 6], label="Up to " + names[12])
    for n, f in FLOORS.items():
        X = AT[n]
        g = grid(f)
        rng = random.Random(1300 + n)
        a = f["rooms"][-1]
        arena = {(x, y) for y in range(a[3], a[3] + a[5]) for x in range(a[2], a[2] + a[4])}
        doors = {(x, f["arena"]["door"][2]) for x in range(f["arena"]["door"][0], f["arena"]["door"][1] + 1)}
        solid = {(x, y) for x, y, _ in f["dead"]}
        for t in solid:
            assert g[t[1]][t[0]], (n, "waxen dead in rock", t)
        walk = reach(g, f["start"], solid)
        lost = [(x, y) for y in range(H) for x in range(W) if g[y][x] and (x, y) not in walk and (x, y) not in solid]
        assert not lost, (n, "cut off", lost[:8])
        for k in ["braziers", "chests", "traps"]:
            # a cave's bitten corners may have taken the very tile: use the nearest one left
            f[k] = [min(walk, key=lambda t: (math.dist(t, p), t)) for p in f[k]]
            assert len(set(f[k])) == len(f[k]), (n, k)

        b["level_info"].append({"n": n, "name": f["name"], "x": X, "y": 0, "w": W, "h": H, "mob_levels": f["levels"], "start": [X + f["start"][0], f["start"][1]],
                                "face_deg": 180, "theme": THEME, "part": PART, "section": SECTION, "mob_hp": f["hp"], "mob_dmg": f.get("dmg", f["hp"]), "few_dmg": FEW})
        cover = [[0] * W for _ in range(H)]
        for id_, name, x, y, w, h, kind in f["rooms"]:
            boss = kind == "boss"
            if kind == "cave":                  # its floor is written as rows below, because of the bites; the room only names it
                continue
            b["rooms"].append({"id": id_ if boss else "l%d_%s" % (n, id_), "name": name, "x": X + x, "y": y, "w": w, "h": h, "level": n, "lit": boss, "kind": kind})
            for yy in range(y, y + h):
                for xx in range(x, x + w):
                    cover[yy][xx] = 1
        for id_, name, x, y, w, h, kind in f["rooms"]:
            if kind == "cave":
                m = 4                           # the biggest rectangle that the bites leave whole
                b["rooms"].append({"id": "l%d_%s" % (n, id_), "name": name, "x": X + x, "y": y + m, "w": w, "h": h - 2 * m, "level": n, "lit": False, "kind": "cave"})
                for yy in range(y + m, y + h - m):
                    for xx in range(x, x + w):
                        cover[yy][xx] = 1
        for y in range(H):
            x = 0
            while x < W:
                if g[y][x] and not cover[y][x]:
                    x0 = x
                    while x < W and g[y][x] and not cover[y][x]:
                        x += 1
                    b["halls"].append([X + x0, y, X + x - 1, y, 1])
                else:
                    x += 1
        for y in range(H):
            for x in range(W):
                if cover[y][x] and not g[y][x]:
                    b["pillars"].append([X + x, y])

        # stairs: back up to the floor above, and down past the boss. The two floors next to these have theirs
        # already (down9 and up13), which only need to lead here.
        above = names[n - 1]
        b["stairs"].append({"id": "up%d" % n, "dir": "up", "at": [X + 39, 86], "wall": [0, 1], "to": [AT[n - 1] + 39, 6], "to_face_deg": 0,
                            "label": "Up to " + above, "level": n})
        by, words = STAIRS[n + 1]
        b["stairs"].append({"id": "down%d" % n, "dir": "down", "at": [X + 39, 4], "wall": [0, -1], "to": [AT[n + 1] + 39, 84], "to_face_deg": 180,
                            "label": "Down to " + names[n + 1], "level": n, "sealed_by": by, "sealed_text": words})
        ar = f["arena"]
        b["arenas"].append({"boss": ar["boss"], "level": n, "room": a[0], "x": X + a[2], "y": a[3], "w": a[4], "h": a[5],
                            "gate": [[X + x, y] for x, y in sorted(doors)], "inside": [float(X + ar["door"][1] - 1), ar["door"][2] - 2]})
        b["light_loop"]["start_lit_rooms"].append(a[0])
        lv = {10: 30, 11: 33, 12: 35}[n]
        b["spawns"][ar["boss"]] = [[X + ar["at"][0], ar["at"][1], lv, lv]]

        ax, ay, aw, ah = a[2:6]
        b["braziers"] += [[X + x, y] for x, y in f["braziers"]]
        ix, iy = (8, 6) if ah > 25 else (2, 2)      # further in from the walls of the throne room: the Queen's fight is run between the fires
        b["braziers"] += [[X + x, y] for x, y in ((ax + ix, ay + iy), (ax + aw - 1 - ix, ay + iy), (ax + ix, ay + ah - 1 - iy), (ax + aw - 1 - ix, ay + ah - 1 - iy))]
        if n == LAST:
            b["braziers"] += [[X + ax + ix, ay + 15], [X + ax + aw - 1 - ix, ay + 15]]
            b["props"].append({"kind": "model", "model": "black_throne", "at": [X + 39, 8.2], "rot": 0, "scale": 1.0, "level": n})
            for x in range(37, 42):
                for y in (7, 8):
                    b["coffins"].append([X + x, y, 0, "blocked"])
            solid |= {(x, y) for x in range(37, 42) for y in (7, 8)}
        for x, y in f["chests"]:
            b["chests"].append({"at": [X + x, y], "table": "chest_%d" % n, "rot": 30 if x < 40 else -30})
        if n == LAST:
            b["chests"].append({"at": [X + 48, 7], "table": "chest_ysmere", "rot": 0, "big": True})
        for x, y in f["traps"]:
            b["traps"].append({"kind": "spikes", "at": [X + x, y], "damage": 0.14, "period": 3.6})
        for i, (x, y, rot) in enumerate(f["dead"]):
            b["props"].append({"kind": "model", "model": "waxen_dead_" + "ab"[(i + n) % 2], "at": [X + x, y], "rot": rot, "scale": round(rng.uniform(1.0, 1.12), 2), "level": n})
            b["coffins"].append([X + x, y, 0, "blocked"])
        for id_, title, kind, at, words in f["lore"]:
            b["lore"].append({"id": id_, "title": title, "kind": kind, "text": words, "at": [X + at[0], at[1]], "level": n})
        if n == FIRST:
            b["waystones"].append({"id": THEME, "name": PART, "level": n, "at": [X + 35, 79.5], "to": [X + 39, 84]})

        # monsters: bands spread over the floor, well away from the stair, the fires and each other
        busy = [(p[0], p[1], 2.5) for p in f["chests"]] + [(p[0], p[1], 2.0) for p in f["traps"]] + [(p[0], p[1], 2.0) for p in f["braziers"]] + [(p[0], p[1], 1.6) for p in solid]
        free = [t for t in walk if t not in arena and t not in doors and walk[t] > 13 and all(g[t[1] + j][t[0] + i] for i in (-1, 0, 1) for j in (-1, 0, 1))
                and all(math.dist(t, p[:2]) >= p[2] for p in busy) and not (abs(t[0] - 39) < 4 and t[1] - f["arena"]["door"][2] in range(0, 5))]
        homes, count = [], 0
        bands = [m for m, k in BANDS[n] for _ in range(k)]
        rng.shuffle(bands)
        for gap in (10.5, 9.5, 8.5, 7.5):
            while bands:
                open_ = [t for t in free if all(math.dist(t, h) >= gap for h in homes)]
                if not open_:
                    break
                c = min(rng.sample(open_, min(12, len(open_))), key=lambda t: min([math.dist(t, h) for h in homes], default=0))
                near = [t for t in free if math.dist(t, c) <= 2.9]
                band, put = bands[-1], [c]
                for _ in band[1:]:
                    more = [t for t in near if all(math.dist(t, p) >= 1.4 for p in put)]
                    if more:
                        put.append(rng.choice(more))
                homes.append(c)
                if len(put) < len(band):
                    continue
                bands.pop()
                for kind, p in zip(band, put):
                    b["spawns"].setdefault(kind, []).append([X + p[0], p[1]] + f["levels"])
                    count += 1
        # bones and old blood, thinly: this place was never a slaughterhouse
        for _ in range(9):
            t = rng.choice(free)
            b["bones"].append([X + t[0], t[1]])
        print("floor %d: %d tiles, %d creatures, %d bands left over" % (n, len(walk), count, len(bands)))
        if looking:
            m = [["." if c else " " for c in row] for row in g]
            for k, ch in (("braziers", "*"), ("chests", "$"), ("traps", "^"), ("dead", "i")):
                for p in f[k]:
                    m[p[1]][p[0]] = ch
            for t, v in b["spawns"].items():
                for p in v:
                    if X <= p[0] < X + W:
                        m[p[1]][p[0] - X] = t[0].upper()
            print("\n".join("%2d %s" % (y, "".join(r)) for y, r in enumerate(m)))
    if looking:
        return
    for k in ("level_info", "arenas"):           # in the order you meet them; code counts on it
        b[k].sort(key=lambda e: e.get("n", e.get("level")))
    b["waystones"].sort(key=lambda e: e["level"])
    b["about"] = "The Barrow of the Stones: fifteen crypt levels going down under the Standing Stones (mob levels 4 to 39). They were edited by hand since they were enlarged; the script that first made them no longer matches. Only floors 10 to 12 are written by a script, art-src/court/build_floors.py. They lie east of floors 13 to 15 (x in level_info), which were there first."
    b["levels"] = "4 to 39"
    b["size"][0] = 1480
    b["xp_sections"]["soft_cap"] = b["xp_sections"]["soft_cap"][:4] + [40]
    b["runtime_themes"][THEME] = {"light_color": "#ffe8cc", "light_range": 16.0, "fog_density": 0.036, "fog_color": "#0a080b", "ambient": "#66667e", "ambient_energy": 0.95}
    with open(PATH, "w", encoding="utf-8") as out:
        # few_dmg stays on one line, as it was written by hand
        new = re.sub(r"\"few_dmg\": \[\s+([\d.]+),\s+([\d.]+),\s+([\d.]+)\s+\]", r'"few_dmg": [\1, \2, \3]', json.dumps(b, indent=1, ensure_ascii=False))
        out.write(new + ("\n" if text.endswith("\n") else ""))


main()
