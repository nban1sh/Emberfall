#!/usr/bin/env python3
"""Finds places in solid rock for the crypt's hidden rooms and writes data/secrets.json.

    python3 art-src/crypt-secrets/place_secrets.py

Run it again whenever the floors in data/barrow.json change; it only reads that file. Each floor gets
a treasure room and a cursed room. A room is reached by a neck two tiles wide and two deep, behind a
stretch of wall that scripts/crypt_secrets.gd sinks into the floor when the player finds it. Rooms
keep two tiles of rock between them and everything else, so nothing already there changes shape.
"""
import json
import math
import os
import random

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
NECK = 2
ROCK = 2          # tiles of rock kept round a hidden room
CLEAR = 3.0       # tiles kept free of furniture in front of the hidden wall, less where a floor is crowded
CLEAR_LEAST = 1.5
SIZES = [(6, 5), (5, 6), (5, 5), (6, 4), (4, 6), (5, 4), (4, 5), (4, 4)]

# Per floor: the treasure room's name, the cursed room's name, and the waves that guard the cursed
# chest. The last creature of the last wave is an elite where the game has them.
FLOORS = {
    1: ("The Gravedigger's Cache", "The Unquiet Shelf", [["skeleton", "zombie", "skeleton"], ["ghoul", "ghoul", "skeleton"]]),
    2: ("The Embalmer's Savings", "The Nameless Niche", [["skeleton", "ghoul", "skeleton"], ["ghoul", "ghoul", "warden"]]),
    3: ("Morcant's Second Hoard", "The Oathless Tomb", [["skeleton", "skeleton", "ghoul"], ["skeleton", "ghoul", "warden"]]),
    4: ("The Turnkey's Bribes", "The Forgotten Cell", [["starved_prisoner", "gaol_skeleton", "starved_prisoner"], ["gaol_skeleton", "starved_prisoner", "gaol_warden"]]),
    5: ("The Smuggler's Drain", "The Weeping Wall", [["starved_prisoner", "starved_prisoner", "gaol_skeleton"], ["gaol_skeleton", "gaol_skeleton", "chained_thrall"]]),
    6: ("The Confiscated Goods", "The Oubliette", [["gaol_skeleton", "starved_prisoner", "gaol_skeleton"], ["starved_prisoner", "chained_thrall", "gaol_warden"]]),
    7: ("The Lost Miner's Stake", "The Butcher's Larder", [["deep_goblin", "goblin_cutthroat", "deep_goblin"], ["deep_goblin", "deep_goblin", "goblin_brute"]]),
    8: ("Magpie Hollow", "The Silk Pocket", [["cave_lurker", "cave_lurker", "cave_lurker"], ["cave_lurker", "deep_goblin", "goblin_brute"]]),
    9: ("Skrag's Private Stash", "The Idol's Mouth", [["deep_goblin", "goblin_cutthroat", "deep_goblin"], ["goblin_cutthroat", "cave_lurker", "goblin_brute"]]),
    10: ("The Tithe Vault", "The Cinder Cell", [["cinder_ghoul", "ember_dead", "cinder_ghoul"], ["ember_dead", "cinder_ghoul", "ember_brute"]]),
    11: ("The Founders' Reserve", "The Scorched Reliquary", [["ember_dead", "cinder_ghoul", "ember_dead"], ["cinder_ghoul", "ember_dead", "ember_brute"]]),
    12: ("Aldmere's Last Coffer", "The Dragon's Leavings", [["cinder_ghoul", "ember_dead", "cinder_ghoul"], ["ember_dead", "ember_dead", "ember_brute"]]),
}


def carve(b):
    """The crypt's tiles as world_data.load_crypt cuts them: 0 rock, 1 floor, 2 blocked floor."""
    w, h = b["size"]
    g = [[0] * w for _ in range(h)]

    def put(x, y, v):
        if 0 <= x < w and 0 <= y < h:
            g[y][x] = v

    for r in b["rooms"]:
        for y in range(r["y"], r["y"] + r["h"]):
            for x in range(r["x"], r["x"] + r["w"]):
                put(x, y, 1)
    for x1, y1, x2, y2, wide in b["halls"]:
        lo, hi = -((wide - 1) // 2), wide // 2
        for y in range(min(y1, y2) + (lo if y1 == y2 else 0), max(y1, y2) + 1 + (hi if y1 == y2 else 0)):
            for x in range(min(x1, x2) + (lo if x1 == x2 else 0), max(x1, x2) + 1 + (hi if x1 == x2 else 0)):
                put(x, y, 1)
    for p in b["pillars"]:
        put(p[0], p[1], 0)
    for p in b["coffins"]:
        put(p[0], p[1], 2)
    return g


def things(b):
    """Everything that stands somewhere, as (x, y)."""
    out = []
    for k in ["chests", "lore", "waystones", "traps", "corpses", "props", "decor", "stairs", "events"]:
        out += [tuple(d["at"][:2]) for d in b.get(k, []) if "at" in d]
    for k in ["braziers", "bones", "lava", "pillars"]:
        out += [tuple(p[:2]) for p in b.get(k, [])]
    out += [tuple(c[:2]) for c in b["coffins"]]
    return out


def spots(g, li, stuff, clear, flat):
    """Every place on a floor where a hidden room fits: (neck rect, room rect, direction in, front tile).
    flat asks for a tile of plain wall on each side of the neck."""
    x0, x1, h = li["x"] + 2, li["x"] + li["w"] - 2, len(g)
    out = []

    def rock(x, y, w, hh):
        if x < x0 or y < 2 or x + w > x1 or y + hh > h - 2:
            return False
        return all(g[j][i] == 0 for j in range(y, y + hh) for i in range(x, x + w))

    for y in range(2, h - 2):
        for x in range(x0, x1):
            for dx, dy in [(0, -1), (0, 1), (-1, 0), (1, 0)]:
                ax, ay = abs(dy), abs(dx)      # along the wall
                # two tiles of neck side by side, one more tile of flat wall each side, open floor before it
                front = [(x + ax * k, y + ay * k) for k in range(-1, 3)]
                if not all(g[b_][a] == 1 and g[b_ - dy][a - dx] == 1 for a, b_ in (front if flat else front[1:3])):
                    continue
                if not all(g[b_ + dy][a + dx] == 0 for a, b_ in (front if flat else front[1:3])):
                    continue
                mid = (x + ax * 0.5, y + ay * 0.5)
                if any(math.dist(mid, s) < clear for s in stuff):
                    continue
                for rw, rh in SIZES:
                    for side in range(0, (rw if ax else rh) - 1):
                        if ax:
                            nx, ny, nw, nh = x, (y - NECK if dy < 0 else y + 1), 2, NECK
                            rx, ry = x - side, (ny - rh if dy < 0 else ny + NECK)
                        else:
                            nx, ny, nw, nh = (x - NECK if dx < 0 else x + 1), y, NECK, 2
                            rx, ry = (nx - rw if dx < 0 else nx + NECK), y - side
                        if rock(rx - ROCK, ry - ROCK, rw + 2 * ROCK, rh + 2 * ROCK):
                            out.append(((nx, ny, nw, nh), (rx, ry, rw, rh), (dx, dy), mid))
                            break
                    else:
                        continue
                    break
    return out


def main():
    b = json.load(open(os.path.join(ROOT, "data", "barrow.json")))
    g = carve(b)
    stuff = things(b)
    rng = random.Random(77)
    out = []
    for li in b["level_info"]:
        n = li["n"]
        ends = [tuple(s["at"]) for s in b["stairs"] if s["level"] == n] + [tuple(li["start"])]
        # nothing opens into a boss's arena or right beside its gate
        arenas = [a for a in b.get("arenas", []) if li["x"] <= a["x"] < li["x"] + li["w"]]

        def by_arena(m):
            return any(a["x"] - 4 <= m[0] <= a["x"] + a["w"] + 3 and a["y"] - 4 <= m[1] <= a["y"] + a["h"] + 3 for a in arenas)

        def worth(s, other):
            far = min(math.dist(s[3], e) for e in ends)
            v = min(far, 30) + s[1][2] * s[1][3] * 0.6
            return v + (min(math.dist(s[3], other[3]), 45) if other else 0)

        def apart(s, o):
            (x, y, w, h), (p, q, r, t) = s[1], o[1]
            return x + w + ROCK <= p or p + r + ROCK <= x or y + h + ROCK <= q or q + t + ROCK <= y

        pair = None
        for clear, flat in [(CLEAR, True), (CLEAR, False), (2.2, True), (2.2, False), (CLEAR_LEAST, False)]:
            all_spots = [s for s in spots(g, li, stuff, clear, flat) if not by_arena(s[3])]
            rng.shuffle(all_spots)
            for a in sorted(all_spots, key=lambda s: -worth(s, None))[:60]:
                for c in all_spots:
                    if apart(a, c) and math.dist(a[3], c[3]) > 12:
                        v = worth(a, None) + worth(c, a)
                        if pair is None or v > pair[0]:
                            pair = (v, a, c)
            if pair is not None:
                break
        if pair is None:
            raise SystemExit("floor %d has no room for two hidden rooms (%d places)" % (n, len(all_spots)))
        for kind, s in zip(["treasure", "cursed"], pair[1:]):
            (nx, ny, nw, nh), (rx, ry, rw, rh), (dx, dy), _ = s
            cx, cy = rx + (rw - 1) / 2, ry + (rh - 1) / 2
            # the treasure stands against the far wall, the cursed chest in the middle of its room
            back = 0.5 if kind == "treasure" else 0.0
            chest = [cx + dx * (rw / 2 - 1.3) * 2 * back, cy + dy * (rh / 2 - 1.3) * 2 * back]
            e = {"id": "%s_%d" % (kind, n), "kind": kind, "name": FLOORS[n][0 if kind == "treasure" else 1], "level": n,
                 "neck": [nx, ny, nw, nh], "room": [rx, ry, rw, rh], "dir": [dx, dy],
                 "chest": [round(v, 2) for v in chest], "table": "%s_%d" % ("secret" if kind == "treasure" else "cursed", li["section"])}
            if kind == "cursed":
                e["waves"] = FLOORS[n][2]
            out.append(e)
        print("floor %2d: %4d places (clear %.1f, flat %s), chose %s and %s" % (n, len(all_spots), clear, flat, pair[1][:2], pair[2][:2]))
    lines = ",\n".join("\t\t" + json.dumps(e) for e in out)
    about = ("The crypt's hidden rooms. Written by art-src/crypt-secrets/place_secrets.py from the floors in barrow.json: "
             "run it again when they change. Names and guards are set in that script. Read by world_data.gd and crypt_secrets.gd.")
    with open(os.path.join(ROOT, "data", "secrets.json"), "w") as f:
        f.write('{\n\t"about": %s,\n\t"secrets": [\n%s\n\t]\n}\n' % (json.dumps(about), lines))


main()
