#!/usr/bin/env python3
"""Lays out Sourroot Camp on crypt floor 7: the cave, everything in it, and its safe ground, in data/barrow.json.

    python3 art-src/sourroot/dress_camp.py
    python3 art-src/crypt-braziers/place_braziers.py     (after it, so the braziers keep clear of the camp)

Nick, Dec 25: the camp should be "its own like isolated section near the start", without monsters wandering in, and
feel like a "cozy" goblin sanctuary. So it is a side cave of its own, east of the stair: a tunnel, a gate, and one
round room with nooks. The camp's goblins are in data/npcs.json. Running it twice changes nothing the second time.
Everything here is in the floor's own tiles (2 m; x to the right, y down).
"""
import json
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "crypt-braziers"))
from place_braziers import PATH, carve, replace, walk  # noqa: E402

LEVEL, X0 = 7, 600
MARK = "sourroot"
AT, R = (62.0, 80.0), 8.9          # the safe ground: the whole cave, as far as the gate
OLD = ((32.5, 78.5), 7.0)          # where the camp stood until map 8
TUNNEL = [(44, 82, 49, 84), (48, 81, 57, 83)]                                   # x1, y1, x2, y2
# Elisabeth, Dec 27: the cave was too cramped. It reaches four tiles further east and one north and south, and what
# was floor before is still floor, for whoever saved there.
CAVE = [(60.2, 78.2, 3.6, 3.1), (57.3, 75.8, 1.9, 1.7), (60.2, 74.6, 2.4, 1.8), (63.4, 75.8, 2.0, 1.8),     # x, y, half sizes
        (64.0, 78.6, 2.0, 1.9), (62.4, 81.0, 2.2, 1.9), (58.4, 82.0, 1.7, 1.5),
        (62.2, 78.4, 5.0, 3.8), (57.7, 75.2, 2.2, 2.0), (61.4, 73.6, 2.7, 2.0), (66.4, 75.0, 2.4, 2.0),
        (67.2, 78.4, 2.4, 2.4), (64.2, 82.4, 3.0, 1.9)]
FIRE = (62, 78)
# (model, x, y, which way its front looks: 0 = down the map, 90 = right, 180 = up, blocks its tile, scale)
THINGS = [
    ("gob_gate", 53, 82, -90, False), ("gob_sign", 44.4, 81.3, -35, False),
    ("gob_pot", *FIRE, 20, True), ("gob_rug", 62, 76.9, 0, False, 0.58),
    ("gob_chair", 62, 76, 0, True, 0.85), ("gob_log", 61, 79, 135, True), ("gob_log", 63, 79, -135, True),
    ("gob_stall", 57, 75, 8, True), ("gob_mat", 57.2, 76.0, 8, False),
    ("gob_hut_a", 62, 73, 0, True), ("gob_mat", 62, 74.0, 0, False), ("gob_rack", 60, 73, 0, True),
    ("gob_hut_b", 67, 74, -40, True), ("gob_mat", 66.4, 74.75, -40, False), ("gob_nest", 65.0, 75.7, -50, False),
    ("gob_bench", 68.64, 79, -90, True), ("gob_pantry", 69, 77, -80, True),
    ("gob_hut_c", 65, 83, -150, True), ("gob_mat", 64.45, 82.15, -150, False), ("gob_garden", 62, 83, 180, True),
    ("gob_table", 66, 81, 0, True), ("gob_wood", 57, 79, 75, True), ("gob_toy", 58.6, 77.2, 60, False),
    ("gob_string", 60.6, 74.8, 6, False), ("gob_string", 65.4, 77.6, 72, False), ("gob_string", 62.0, 81.2, -8, False),
    ("gob_lamp", 55.6, 80.7, 20, False), ("gob_lamp", 48.4, 81.2, 20, False),
]
# (x, y, colour, reach in metres, strength). None throws a shadow.
LIGHTS = [
    (62, 77.9, "#ffa860", 18.0, 3.4),                    # the fire's glow off the walls
    (44.8, 81.8, "#ffa850", 9.0, 3.2), (52.4, 82, "#ffa850", 9.0, 3.0), (56.0, 81.4, "#ffb060", 9.0, 3.4),
    (57.2, 75.9, "#ffb868", 7.5, 2.6), (62, 74.2, "#ff9a44", 6.5, 2.4), (66.3, 74.9, "#ff9a44", 6.5, 2.2),
    (68.3, 78.4, "#ffc070", 7.0, 2.6), (64.0, 81.8, "#ffb45c", 8.0, 2.6),
]
WAYSTONE, SET_DOWN = (58.4, 82.5), (58.3, 81.0)


def main():
    with open(PATH, encoding="utf-8") as f:
        text = f.read()
    b = json.loads(text)
    was = json.loads(text)

    # the cave, as runs of floor
    tiles = {(x, y) for x1, y1, x2, y2 in TUNNEL for x in range(x1, x2 + 1) for y in range(y1, y2 + 1)}
    for cx, cy, rx, ry in CAVE:
        tiles |= {(x, y) for x in range(40, 77) for y in range(66, 88) if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1}
    runs = []
    for y in sorted({t[1] for t in tiles}):
        xs = sorted(x for x, yy in tiles if yy == y)
        while xs:
            n = 1
            while n < len(xs) and xs[n] == xs[0] + n:
                n += 1
            runs.append([xs[0] + X0, y, xs[n - 1] + X0, y, 1])
            xs = xs[n:]
    b["halls"] = [h for h in b["halls"] if h not in runs] + runs

    # what stood in the old camp, or was put here by this script before, goes
    def gone(p):
        if p.get("level") != LEVEL:
            return False
        x, y = p["at"][0] - X0, p["at"][1]
        (ox, oy), r = OLD
        camp = p["kind"] in ("campfire", "tent", "crate", "barrel", "sack_pile", "glow") or p.get("model") in ("cot", "bucket", "bones_b")
        return p.get("camp") == MARK or (camp and (x - ox) ** 2 + (y - oy) ** 2 < r * r)
    b["props"] = [p for p in b["props"] if not gone(p)]
    at = lambda x, y: [round(X0 + x, 2), round(y, 2)]
    b["props"].append({"kind": "campfire", "at": at(*FIRE), "scale": 0.62, "level": LEVEL, "camp": MARK, "_note": "Sourroot Camp: laid out by art-src/sourroot/dress_camp.py."})
    b["coffins"] = [c for c in b["coffins"] if not (len(c) > 3 and X0 + 51 <= c[0] < X0 + 80 and 68 <= c[1] < 89)]
    for name, x, y, rot, solid, *size in THINGS:
        b["props"].append({"kind": "model", "model": name, "at": at(x, y), "rot": rot, **({"scale": size[0]} if size else {}), "level": LEVEL, "camp": MARK})
        if solid:
            b["coffins"].append([X0 + round(x), round(y), 0, "blocked"])
    for x, y, col, far, much in LIGHTS:
        b["props"].append({"kind": "glow", "at": at(x, y), "color": col, "range": far, "energy": much, "level": LEVEL, "camp": MARK})
    # the gate stands on the tiles either side of its opening
    for y in (81, 83):
        b["coffins"].append([X0 + 53, y, 0, "blocked"])

    camp = next(c for c in b["camps"]["list"] if c["id"] == MARK)
    camp.update({"at": at(*AT), "r": R, "gate": at(53, 82), "was": {"at": at(*OLD[0]), "r": 5.5, "to": at(*SET_DOWN), "map": 8},
                 "text": "It's warm in here. Nothing from outside comes past the gate."})
    stone = next(w for w in b["waystones"] if w["id"] == "deep")
    stone["at"], stone["to"] = at(*WAYSTONE), at(*SET_DOWN)

    g = carve(b)
    start = tuple(int(v) for v in b["level_info"][LEVEL - 1]["start"])
    if not walk(g, start, [(X0 + round(SET_DOWN[0]), round(SET_DOWN[1]))], X0, X0 + 80):
        raise SystemExit("the camp can't be reached from the stair")
    for key in b:
        if b[key] != was[key]:
            text = replace(text, key, b[key])
    if json.loads(text) != b:
        raise SystemExit("the edited file doesn't read back as what was meant")
    with open(PATH, "w", encoding="utf-8") as f:
        f.write(text)
    print("Sourroot Camp: %d tiles of cave, %d things, %d lights" % (len(tiles), len(THINGS) + 1, len(LIGHTS)))


if __name__ == "__main__":
    main()
