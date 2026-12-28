#!/usr/bin/env python3
"""Makes the furniture on floors 7 to 9 solid and stands it where it belongs, in data/barrow.json.

    python3 art-src/goblin-floors/tidy_floors.py

- Tents, barrels, crates, sacks, cages, boulders, campfires, picks and fallen walls stand on tiles of their own
  ("coffins" entries marked "blocked"). They could be walked through before.
- Creatures whose home was inside one of those, or on top of a chest, stand beside it.
- Mine timbers that stood free in the middle of a cave hold up the nearest narrow passage, wall to wall. One with no such passage near goes.

Boss rooms and Sourroot Camp are never touched. Running it twice changes nothing the second time. Run it after
reroute.py, place_braziers.py, place_secrets.py and dress_camp.py, if one of those is run again.
"""
import json
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-braziers"))
from place_braziers import PATH, ROOT, carve, replace  # noqa: E402

LEVELS = (7, 8, 9)
SOLID = ("tent", "barrel", "crate", "sack_pile", "cage", "rock", "campfire", "pick_pile", "broken_wall")
SIDES = [(1, 0), (-1, 0), (0, 1), (0, -1)]
GAP = 1.1           # tiles between a creature and the middle of what it stands beside
LINK = 3.0          # tiles; creatures closer than this fight together (enemies.json "link_range", 6 m)
PACK = 4
NARROW = (4, 8)     # tiles across, the passages that get timbers
LONG = 3            # tiles a passage goes on, both ways, from its timbers


def tile(at):
    return round(at[0]), round(at[1])


def main():
    with open(PATH, encoding="utf-8") as f:
        text = f.read()
    b = json.loads(text)
    was = json.loads(text)
    with open(os.path.join(ROOT, "data", "secrets.json"), encoding="utf-8") as f:
        secrets = json.load(f)["secrets"]
    g = {(x, y): v for y, row in enumerate(carve(b)) for x, v in enumerate(row) if v}
    for n in LEVELS:
        tidy(b, g, n, secrets)
    for key in b:
        if b[key] != was[key]:
            text = replace(text, key, b[key])
    if json.loads(text) != b:
        raise SystemExit("the edited file doesn't read back as what was meant")
    with open(PATH, "w", encoding="utf-8") as f:
        f.write(text)


def tidy(b, g, n, secrets):
    li = b["level_info"][n - 1]
    x0, x1 = li["x"], li["x"] + li["w"]
    here = lambda at: x0 <= at[0] < x1  # noqa: E731
    boss = next(a for a in b["arenas"] if a["level"] == n)
    in_boss = lambda x, y: boss["x"] - 1 <= x <= boss["x"] + boss["w"] and boss["y"] - 1 <= y <= boss["y"] + boss["h"] + 3  # noqa: E731
    free = lambda t: g.get(t) == 1  # noqa: E731
    start = tuple(int(v) for v in li["start"])
    before = len(walk_all(g, start))
    keep = [tile(c["at"]) for c in b["chests"] if here(c["at"])] + [tile(p) for p in b["braziers"] if here(p)]
    keep += [tile(p[k]) for p in b["stairs"] for k in ("at", "to") if here(p[k])] + [start]
    keep += [tile(p["at"]) for k in ("lore", "waystones") for p in b[k] if here(p["at"])]
    keep += [(s["neck"][0] - s["dir"][0] * k, s["neck"][1] - s["dir"][1] * k) for s in secrets if s["level"] == n for k in (0, 1)]
    props = [p for p in b["props"] if p.get("level") == n and not p.get("camp") and not in_boss(*p["at"])]
    made = 0
    for p in props:
        if p["kind"] not in SOLID or p.get("hang"):
            continue
        at = tile(p["at"])
        if g.get(at) == 2 and p["at"] == list(at):
            continue        # done before
        spots = [(x, y) for y in range(at[1] - 2, at[1] + 3) for x in range(at[0] - 2, at[0] + 3)
                 if free((x, y)) and min(math.dist((x, y), k) for k in keep) >= 1.4]
        spots.sort(key=lambda s: math.dist(s, p["at"]))
        for s in spots:
            g[s] = 2
            if len(walk_all(g, start)) == before - made - 1:
                p["at"] = list(s)
                b["coffins"].append([s[0], s[1], 0, "blocked"])
                made += 1
                break
            g[s] = 1
        else:
            raise SystemExit("floor %d: no room for the %s at %s" % (n, p["kind"], p["at"]))

    # creatures
    homes = [q for v in b["spawns"].values() if isinstance(v, list) for q in v if isinstance(q, list) and here(q)]
    full = [tuple(p["at"]) for p in props if p["kind"] in SOLID] + keep
    crowd = lambda q, at: sum(1 for o in homes if o is not q and math.dist(o[:2], at) < LINK)  # noqa: E731
    clear = lambda at: min(math.dist(at, k) for k in full) >= GAP and all(  # noqa: E731
        free((round(at[0] + dx), round(at[1] + dy))) for dx in (-0.2, 0.2) for dy in (-0.2, 0.2))
    moved = 0
    for q in homes:
        if in_boss(*q[:2]) or clear(q[:2]):
            continue
        much = max(crowd(q, q[:2]), PACK - 1)
        spots = [(round(q[0] + math.cos(a * math.pi / 12) * r / 4, 2), round(q[1] + math.sin(a * math.pi / 12) * r / 4, 2))
                 for r in range(1, 17) for a in range(24)]
        q[:2] = next(s for s in spots if clear(s) and crowd(q, s) <= much
                     and all(crowd(o, o[:2]) + (math.dist(o[:2], s) < LINK and math.dist(o[:2], q[:2]) >= LINK) < PACK
                             for o in homes if o is not q)
                     and all(o is q or math.dist(o[:2], s) >= 0.6 for o in homes))
        moved += 1

    # timbers
    sets = [tuple(p["at"]) for p in props if p.get("braced")]
    for p in props:
        if p["kind"] != "timber" or p.get("braced"):
            continue
        best = None
        for (x, y), v in g.items():
            if v != 1 or not here((x, y)) or in_boss(x, y):
                continue
            for along in ((1, 0), (0, 1)):
                side = (along[1], along[0])
                runs = [run(g, (x + along[0] * k, y + along[1] * k), side) for k in (-1, 0, 1)]
                if any(r is None or not NARROW[0] <= r[1] - r[0] + 1 <= NARROW[1] for r in runs):
                    continue
                lo, hi = runs[1]
                if x * side[0] + y * side[1] != lo:
                    continue
                mid = (x + side[0] * (hi - lo) / 2, y + side[1] * (hi - lo) / 2)
                ends = [(x, y), (x + side[0] * (hi - lo), y + side[1] * (hi - lo))]
                if any(math.dist(e, k) < 2.5 for e in ends + [mid] for k in keep) or any(math.dist(mid, s) < 5 for s in sets):
                    continue
                if any(g.get((round(mid[0]) + along[0] * k, round(mid[1]) + along[1] * k)) != 1 for k in range(-LONG, LONG + 1)):
                    continue
                far = math.dist(mid, p["at"]) + (hi - lo) * 0.8
                if best is None or far < best[0]:
                    best = (far, mid, hi - lo + 1, 0 if along[0] else 90)
        if best is None:
            b["props"].remove(p)      # no narrow passage near it that wants timbers
            continue
        p["at"], p["rot"], p["half"] = [round(v, 2) for v in best[1]], best[3], round(best[2] / 2 - 0.1, 2)
        p["braced"] = True      # stands wall to wall already
        sets.append(best[1])
        print("  timbers at", p["at"], "across", best[2], "tiles")
    print("floor %d: %d things made solid, %d creatures moved" % (n, made, moved))


def run(g, t, side):
    """How far the open floor reaches to both sides of t, as [first, last] along that way, or None where it
    starts in rock or ends at something that stands on the floor."""
    if g.get(t) != 1:
        return None
    out = []
    for s in (-1, 1):
        x, y = t
        while g.get((x + side[0] * s, y + side[1] * s)) == 1:
            x, y = x + side[0] * s, y + side[1] * s
        if g.get((x + side[0] * s, y + side[1] * s)):
            return None
        out.append(x * side[0] + y * side[1])
    return out


def walk_all(g, start):
    seen, todo = {start}, [start]
    while todo:
        x, y = todo.pop()
        for dx, dy in SIDES:
            t = (x + dx, y + dy)
            if g.get(t) == 1 and t not in seen:
                seen.add(t)
                todo.append(t)
    return seen


if __name__ == "__main__":
    main()
