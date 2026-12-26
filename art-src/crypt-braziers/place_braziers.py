#!/usr/bin/env python3
"""Chooses five brazier spots on every crypt floor and writes them into data/barrow.json.

    python3 art-src/crypt-braziers/place_braziers.py          every floor
    python3 art-src/crypt-braziers/place_braziers.py 7 9      only these floors, the rest stay as they are

Nick, Dec 25: five braziers on each floor (ten before), none in the boss room, and the first a good way
from the stairs, so nobody lights two as soon as they arrive. Every cold brazier makes that floor's boss
stronger (scripts/crypt.gd boss_mult), so they have to be where a player walking from the stairs to the
boss will see them.

How a spot is chosen:
- The shortest walk from the floor's stair to its boss gate is found. Its first FIRST tiles are left
  without a brazier and the rest is cut into five equal stretches, one brazier for each.
- A spot is open floor with open floor all round it (so it never narrows a hall), at least two tiles off
  that walk, outside the boss room, and clear of everything else that stands somewhere: chests,
  writings, waystones, traps, creatures, camps, props, stairs and the ways into hidden rooms.
- It is at least FIRST tiles' walk from the stair, side branches included.
- It must be seen (a clear line over open floor, up to SEE tiles away) from at least SEEN tiles of its
  stretch. Of those, one a few steps aside from the walk is liked best, so each is a small find.

The braziers that stood in boss rooms (and the one in the first room, Barrow Steps) become fire bowls
hung on chains ("hanging_lamps"), so those rooms keep their light. Brazier props go. The script only
replaces "braziers", "hanging_lamps" and the brazier entries of "props"; run it again whenever the
floors change. tests/crypt_layout_check.gd checks the result.
"""
import json
import math
import os
import sys
from collections import deque

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
PATH = os.path.join(ROOT, "data", "barrow.json")
PER_FLOOR = 5
SEE = 11.0        # tiles (22 m): about as far as a lit brazier shows through the crypt's dark
OFF_WALK = 2      # tiles kept between a brazier and the shortest walk, so it never stands in the way
FIRST = 28        # tiles (56 m) of walking from the stair before the first brazier
SEEN = 5          # tiles of its stretch of the walk (and a quarter either side) a brazier must be seen from
ASIDE = 7         # tiles off the walk up to which further aside is better
APART = 12.0      # tiles between braziers
KEEP = 200
KEEP_LIT_ROOMS = ["entry"]   # rooms that aren't boss rooms but keep a hung fire bowl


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


def things(b, secrets):
    """Everything that stands somewhere, as (x, y, tiles to keep clear round it)."""
    out = []
    for k, r in [("chests", 2.5), ("lore", 2.5), ("waystones", 3.0), ("traps", 2.5), ("corpses", 2.0),
                 ("decor", 1.2), ("stairs", 3.0)]:
        out += [(d["at"][0], d["at"][1], r) for d in b.get(k, []) if "at" in d]
    out += [(s["to"][0], s["to"][1], 3.0) for s in b.get("stairs", [])]
    for e in b.get("events", []):
        out.append((e["at"][0], e["at"][1], float(e.get("radius", 2.0)) + 1.0))
    for p in b.get("props", []):
        if p.get("kind") != "brazier":
            big = p.get("kind") in ["tent", "chain_pit", "ember_heart", "model", "altar", "ember_altar", "campfire"]
            out.append((p["at"][0], p["at"][1], 2.2 if big else 1.6))
    for k, r in [("bones", 1.2), ("lava", 1.5), ("pillars", 1.2)]:
        out += [(p[0], p[1], r) for p in b.get(k, [])]
    out += [(c[0], c[1], 1.4) for c in b["coffins"]]
    for pts in b.get("spawns", {}).values():
        out += [(p[0], p[1], 1.4) for p in pts]
    for c in b.get("camps", {}).get("list", []):
        out.append((c["at"][0], c["at"][1], float(c["r"]) + 2.0))
    if b.get("throne"):
        out.append((b["throne"][0], b["throne"][1], 6.0))
        # the guards and columns of the forecourt (scripts/throne_room.gd)
        out += [(b["throne"][0] + s * x, b["throne"][1] + y, 2.2) for s in (-1, 1) for x, y in ((4, 24), (5, 27), (5, 31))]
    for a in b.get("arenas", []):            # nothing in the middle of the way up to a boss's door
        if a.get("door"):
            g = a["gate"][len(a["gate"]) // 2]
            deep = 14 if a["door"] == "king_door" else 6
            out += [(g[0], g[1] + i, 3.6) for i in range(1, deep + 1)]
    for s in secrets:
        k = s["neck"]
        mid = (k[0] + (k[2] - 1) * 0.5, k[1] + (k[3] - 1) * 0.5)
        out.append((mid[0], mid[1], 3.0))
        out.append((mid[0] - s["dir"][0] * 1.5, mid[1] - s["dir"][1] * 1.5, 3.0))
    return out


def in_rect(x, y, r, pad=0.0):
    return r["x"] - pad <= x < r["x"] + r["w"] + pad and r["y"] - pad <= y < r["y"] + r["h"] + pad


def walk(g, start, goals, x0, x1):
    """The shortest walk over open floor from start to the nearest goal tile, as a list of tiles."""
    goals = set(goals)
    prev = {start: None}
    q = deque([start])
    while q:
        t = q.popleft()
        if t in goals:
            out = []
            while t is not None:
                out.append(t)
                t = prev[t]
            return out[::-1]
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (t[0] + dx, t[1] + dy)
            if x0 <= n[0] < x1 and 0 <= n[1] < len(g) and g[n[1]][n[0]] == 1 and n not in prev:
                prev[n] = t
                q.append(n)
    return []


def steps(g, start, x0, x1):
    """How many tiles' walk every reachable tile is from start."""
    far = {start: 0}
    q = deque([start])
    while q:
        t = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (t[0] + dx, t[1] + dy)
            if x0 <= n[0] < x1 and 0 <= n[1] < len(g) and g[n[1]][n[0]] == 1 and n not in far:
                far[n] = far[t] + 1
                q.append(n)
    return far


def clear_line(g, a, b):
    """Whether nothing taller than a coffin stands between the middles of tiles a and b."""
    n = int(max(abs(b[0] - a[0]), abs(b[1] - a[1])) * 3) + 1
    for i in range(1, n):
        f = i / n
        x = int(math.floor(a[0] + 0.5 + (b[0] - a[0]) * f))
        y = int(math.floor(a[1] + 0.5 + (b[1] - a[1]) * f))
        if g[y][x] == 0:
            return False
    return True


def main():
    only = [int(a) for a in sys.argv[1:]]
    with open(PATH, encoding="utf-8") as f:
        text = f.read()
    b = json.loads(text)
    with open(os.path.join(ROOT, "data", "secrets.json"), encoding="utf-8") as f:
        secrets = json.load(f).get("secrets", [])
    g = carve(b)
    stuff = things(b, secrets)
    rooms = {r["id"]: r for r in b["rooms"]}
    arenas = {a["level"]: a for a in b["arenas"]}

    # Braziers that light a boss room or a kept room become hung fire bowls; keep any made before.
    lamps = [list(p) for p in b.get("hanging_lamps", [])]
    lit_rooms = [rooms[k] for k in KEEP_LIT_ROOMS if k in rooms]
    olds = [(float(p[0]), float(p[1])) for p in b.get("braziers", [])]
    olds += [(float(p["at"][0]), float(p["at"][1])) for p in b.get("props", []) if p.get("kind") == "brazier"]
    for x, y in olds:
        if any(in_rect(x, y, a) for a in arenas.values()) or any(in_rect(x, y, r) for r in lit_rooms):
            if not any(abs(x - l[0]) < 0.6 and abs(y - l[1]) < 0.6 for l in lamps):
                lamps.append([x, y])

    out = []
    for li in b["level_info"]:
        n, x0, x1 = li["n"], li["x"], li["x"] + li["w"]
        if only and n not in only:
            out += [p for p in b["braziers"] if x0 <= p[0] < x1]
            continue
        arena = arenas[n]
        start = (int(round(li["start"][0])), int(round(li["start"][1])))
        route = walk(g, start, [tuple(t) for t in arena["gate"]], x0, x1)
        if not route:
            raise SystemExit("floor %d: no walk from the stair to the boss" % n)
        here = [s for s in stuff if x0 - 3 <= s[0] < x1 + 3]
        on_route = set(route)
        far = steps(g, start, x0, x1)
        long = (len(route) - FIRST) / PER_FLOOR   # tiles in a stretch
        cands = []
        for y in range(1, len(g) - 1):
            for x in range(x0 + 1, x1 - 1):
                if any(g[y + dy][x + dx] != 1 for dy in (-1, 0, 1) for dx in (-1, 0, 1)):
                    continue
                if far.get((x, y), 0) < FIRST:
                    continue
                if in_rect(x, y, arena, 2.0) or any(in_rect(x, y, r, 1.0) for r in lit_rooms):
                    continue
                if any((x - rx) ** 2 + (y - ry) ** 2 < rr * rr for rx, ry, rr in here):
                    continue
                if any(abs(x - tx) <= OFF_WALK and abs(y - ty) <= OFF_WALK for tx, ty in on_route):
                    continue
                seen = [i for i, t in enumerate(route)
                        if (t[0] - x) ** 2 + (t[1] - y) ** 2 <= SEE * SEE and clear_line(g, (x, y), t)]
                aside = min(max(abs(x - tx), abs(y - ty)) for tx, ty in route)
                for k in range(PER_FLOOR):
                    mid = FIRST + (k + 0.5) * long
                    # a stretch with no room for a brazier may use a little of its neighbours
                    # (and one in a side branch off the empty first part, far enough to walk to, is fine)
                    own = sum(1 for i in seen if abs(i - mid) <= long * 0.75 or k == 0 and i < mid)
                    if own >= SEEN:
                        near = min(seen, key=lambda i: math.dist((x, y), route[i]))
                        s = min(own, 12) + 1.5 * min(aside, ASIDE) - 20.0 * abs(near - mid) / long
                        cands.append((k, s, (x, y), near))
        cands.sort(key=lambda c: (-c[1], c[2]))
        # one for each stretch, all far enough from each other, with the best sum of scores (the best
        # KEEP beginnings are carried from stretch to stretch)
        sets = [(0.0, [])]
        for k in range(PER_FLOOR):
            sets = [(s + c[1], got + [c]) for s, got in sets for c in cands
                    if c[0] == k and all(math.dist(c[2], o[2]) >= APART for o in got)]
            sets = sorted(sets, key=lambda t: (-t[0], [c[2] for c in t[1]]))[:KEEP]
            if not sets:
                raise SystemExit("floor %d: no brazier spot in stretch %d of the walk" % (n, k + 1))
        chosen = sorted(sets[0][1], key=lambda c: c[3])
        print("floor %2d: walk %3d tiles, braziers beside tile %s, %s tiles' walk from the stair" % (
            n, len(route), " ".join("%3d" % c[3] for c in chosen), min(far[c[2]] for c in chosen)))
        out += [list(c[2]) for c in chosen]

    b["braziers"] = out
    b["hanging_lamps"] = lamps
    b["props"] = [p for p in b["props"] if p.get("kind") != "brazier"]
    text = replace(text, "braziers", out)
    text = replace(text, "props", b["props"])
    if '"hanging_lamps"' in text:
        text = replace(text, "hanging_lamps", lamps)
    else:
        text = text.replace('\n "braziers": [', '\n "hanging_lamps": ' + dump(lamps) + ',\n "braziers": [', 1)
    if json.loads(text) != b:
        raise SystemExit("the edited file doesn't read back as what was meant")
    with open(PATH, "w", encoding="utf-8") as f:
        f.write(text)
    print("%d braziers, %d hung fire bowls" % (len(out), len(lamps)))


def dump(v):
    """A value as the rest of barrow.json is written: one space a level, under a top-level key."""
    return json.dumps(v, indent=1, ensure_ascii=False).replace("\n", "\n ")


def replace(text, key, value):
    """Puts value in place of the top-level key's value, leaving the rest of the file as it was."""
    tag = '\n "%s": ' % key
    i = text.index(tag) + len(tag)
    depth, j, quoted = 0, i, False
    while True:
        ch = text[j]
        if quoted:
            if ch == "\\":
                j += 1
            elif ch == '"':
                quoted = False
        elif ch == '"':
            quoted = True
        elif ch in "[{":
            depth += 1
        elif ch in "]}":
            depth -= 1
            if depth == 0:
                break
        j += 1
    return text[:i] + dump(value) + text[j + 1:]


if __name__ == "__main__":
    main()
