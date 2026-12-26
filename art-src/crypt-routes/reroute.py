#!/usr/bin/env python3
"""Turns the crypt's straight floors into winding ones, in data/barrow.json.

    python3 art-src/crypt-routes/reroute.py
    python3 art-src/crypt-braziers/place_braziers.py     (always after it: five braziers a floor)
    python3 art-src/crypt-secrets/place_secrets.py       (then the hidden rooms)

Nick, Dec 24: the floors felt like "a single hallway with offshooting branches". On 9 of the 15 the way
from the stair to the boss was a straight line, 35 to 70 tiles. Now the straight halls are closed with
rock and the way leads through the side rooms instead, with dead ends and side loops off it.

Boss rooms are never touched. Running it twice changes nothing the second time. art-src/court/build_floors.py
writes floors 10 to 12 straight again, so run this after it. When the floors move, raise MAP_VERSION in
scripts/main.gd: a character saved in the crypt then wakes at the start of the same floor.

FLOORS, in the floor's own tiles (x to the right, y down, both ends included):
  rock    [x1, y1, x2, y2]  filled in; only halls, never part of a room (split the room for that)
  cut     (width, [points])  a new passage along the points, with ragged sides and small widenings
  rooms   (id, name, x, y, w, h)  new rooms; their ids start with "way_"
  door    [x1, y1, x2, y2]  the way through the boss room's wall; the row against the room is where the gate falls
  calm    [x1, y1, x2, y2]  no creature is moved here
  split   {room id: [(x, y, w, h), ...]}  a room cut into pieces; the first keeps the id
What stood in filled rock moves into the new passages (creatures, traps, bones, blood) or goes (furniture).
"""
import json
import math
import os
import random
import sys
from collections import deque

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-braziers"))
from place_braziers import PATH, carve, replace, walk  # noqa: E402

W, H, EDGE = 80, 91, 3
WALL = 2          # tiles of rock a new passage leaves between itself and a boss room
CAMP_ROOM = 8     # tiles kept between a safe camp's edge and anything moved
FLOORS = {
    1: dict(rock=[[32, 58, 47, 71], [48, 56, 63, 65], [31, 24, 47, 35], [39, 22, 47, 24]],
            cut=[(5, [(9, 54), (9, 45), (27, 45)])]),
    2: dict(rock=[[33, 58, 46, 72], [29, 17, 40, 30]],
            cut=[(5, [(34, 83), (15, 83), (15, 72)])],
            rooms=[("way_shroud", "The Shroud Racks", 18, 78, 11, 9)]),
    # Nick, Dec 25: the way to Morcant came in through a hole in his wall and a narrow hall. Now both ways round
    # meet at the foot of a forecourt, and a wide door stands at the head of it (scripts/throne_room.gd).
    3: dict(rock=[[33, 66, 46, 70], [33, 32, 45, 46], [9, 27, 62, 32]],
            cut=[(5, [(13, 46), (13, 37)]), (5, [(18, 37), (25, 37), (25, 41), (32, 41)]),
                 (4, [(65, 30), (59, 30), (59, 41), (47, 41)])],
            rooms=[("way_shields", "The Broken Shields", 8, 33, 11, 8), ("way_court", "The King's Threshold", 32, 31, 15, 14)],
            door=[37, 28, 41, 30], calm=[32, 28, 46, 38]),
    # floors 4 and 6: the hall ran past the boss's door; now it comes in at the foot of the ground before it
    4: dict(rock=[[36, 50, 46, 55], [23, 19, 32, 21]],
            cut=[(4, [(70, 58), (74, 58), (74, 32), (70, 32)]), (4, [(22, 23), (33, 23)])],
            rooms=[("way_stores", "The Turnkeys' Store", 67, 44, 9, 8)]),
    5: dict(rock=[[34, 54, 46, 58], [35, 28, 46, 32], [18, 39, 27, 41]],
            cut=[(4, [(8, 61), (5, 61), (5, 48), (17, 48)])],
            rooms=[("way_wash", "The Wash House", 4, 46, 9, 7)]),
    6: dict(rock=[[43, 58, 57, 60], [21, 28, 34, 31], [21, 27, 33, 28]],
            cut=[(4, [(70, 63), (74, 63), (74, 42), (70, 42)]), (4, [(8, 63), (5, 63), (5, 51), (11, 51)]), (3, [(32, 33), (34, 33)])],
            rooms=[("way_scales", "The Weighing Room", 66, 49, 10, 8)]),
    7: dict(rock=[[28, 58, 74, 61], [48, 27, 51, 47], [28, 26, 51, 28]], cut=[]),
    8: dict(rock=[[33, 72, 48, 76], [4, 28, 18, 31], [18, 25, 46, 28]],
            cut=[(5, [(35, 81), (20, 81), (20, 74)]), (5, [(69, 46), (69, 38), (55, 38), (55, 32)])]),
    9: dict(rock=[[12, 56, 44, 59], [36, 31, 54, 36], [20, 31, 35, 32]],
            cut=[(5, [(44, 82), (64, 82), (66, 76)]), (5, [(9, 42), (9, 25)]), (4, [(9, 27), (20, 28)])],
            rooms=[("way_spoil", "The Spoil Heap", 49, 77, 11, 9)]),
    10: dict(rock=[[34, 24, 46, 26], [35, 49, 45, 52], [68, 42, 74, 47], [20, 20, 34, 23]], cut=[]),
    11: dict(rock=[[36, 31, 44, 35], [20, 30, 25, 30], [62, 48, 68, 53]],
             cut=[], split={"l11_gallery": [(32, 55, 15, 16), (32, 36, 15, 15)]}),
    12: dict(rock=[[36, 49, 44, 51], [36, 73, 44, 77], [12, 50, 20, 54]],
             cut=[(5, [(33, 83), (14, 83), (14, 72)])],
             rooms=[("way_robes", "The Robing Room", 18, 78, 11, 9)]),
    13: dict(rock=[[33, 69, 46, 74], [20, 40, 27, 43]],
             cut=[(5, [(33, 81), (12, 81), (12, 67)]), (5, [(50, 60), (58, 60)])],
             split={"l10_nave": [(28, 48, 22, 20), (28, 26, 22, 18)]},
             rooms=[("way_ash", "The Ash Chute", 16, 77, 11, 9)]),
    14: dict(rock=[[30, 65, 50, 76], [28, 37, 52, 47], [24, 20, 29, 36]],
             cut=[(5, [(33, 81), (13, 81), (13, 65)])],
             rooms=[("way_coal", "The Coal Hall", 17, 77, 11, 9)]),
    15: dict(rock=[[30, 72, 48, 77]],
             cut=[(5, [(33, 83), (9, 83), (9, 72)]), (5, [(17, 67), (34, 67)]), (5, [(43, 67), (60, 67)]),
                  (5, [(66, 62), (66, 57), (43, 57)])],
             split={"l12_proc": [(34, 57, 10, 5), (34, 65, 10, 7)]},
             rooms=[("way_urns", "The Hall of Urns", 4, 60, 15, 13), ("way_chains", "The Broken Links", 60, 60, 15, 13),
                    ("way_cinders", "The Cinder Walk", 14, 78, 12, 10)]),
}
# The great doors (scripts/boss_doors.gd), Nick, Dec 25: "a small hallway" is no way in to a boss. Each is five tiles wide,
# with open ground before it: floor -> (its middle, the gate's row, the ground). Morcant's is in FLOORS, with a room of its
# own; floor 15 keeps its two stone leaves (scripts/last_door.gd).
DOORS = {
    1: (40, 16, [33, 17, 47, 22]),
    2: (44, 16, [38, 17, 50, 25]),
    4: (40, 18, [33, 19, 47, 25]),
    5: (40, 15, [33, 16, 47, 22]),
    6: (38, 26, [34, 27, 44, 34]),
    7: (40, 16, [34, 17, 46, 24]),
    8: (37, 16, [31, 17, 43, 24]),
    9: (39, 26, [33, 27, 46, 31]),
    10: (39, 19, [32, 20, 46, 24]),
    11: (39, 18, [33, 19, 45, 22]),
    12: (39, 35, [33, 36, 45, 40]),
    13: (39, 19, [33, 20, 45, 25]),
    14: (40, 17, [34, 18, 46, 20]),
}
# Floor 15 had five creatures besides its boss; the longer way there needs more. (type, room)
MORE = {15: [("ember_dead", 5), ("cinder_ghoul", 6), ("ember_brute", 1), ("ash_priest", 1)]}


def rect(r):
    return {(x, y) for y in range(r[1], r[3] + 1) for x in range(r[0], r[2] + 1)}


def passage(wide, pts, rng):
    """The tiles of a passage: wide tiles across, its sides ragged, a small widening now and then."""
    out = set()
    step = 0
    lo, hi = (wide - 1) // 2, wide // 2
    for (x1, y1), (x2, y2) in zip(pts, pts[1:]):
        n = max(abs(x2 - x1), abs(y2 - y1))
        for i in range(n + 1):
            x, y = round(x1 + (x2 - x1) * i / n), round(y1 + (y2 - y1) * i / n)
            step += 1
            big = 1 if step % 11 in (4, 5, 6) else 0
            a = lo + big + (rng.random() < 0.3)
            b = hi + big + (rng.random() < 0.3)
            if i in (0, n):
                a, b = lo, hi
            if abs(x2 - x1) >= abs(y2 - y1):
                out |= {(x, y + k) for k in range(-a, b + 1)}
            else:
                out |= {(x + k, y) for k in range(-a, b + 1)}
        # the corner itself, so a bend is as wide as the rest
        out |= {(x2 + i, y2 + j) for i in range(-lo, hi + 1) for j in range(-lo, hi + 1)}
    return out


def flood(g, x0, start):
    far = {start: 0}
    q = deque([start])
    while q:
        t = q.popleft()
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            n = (t[0] + dx, t[1] + dy)
            if 0 <= n[0] < W and 0 <= n[1] < H and n not in far and g[n[1]][n[0] + x0] == 1:
                far[n] = far[t] + 1
                q.append(n)
    return far


def main():
    with open(PATH, encoding="utf-8") as f:
        text = f.read()
    b = json.loads(text)
    was = json.loads(text)
    dropped = {}
    for li in b["level_info"]:
        n, x0 = li["n"], li["x"]
        fl = FLOORS.get(n)
        if not fl:
            continue
        rng = random.Random(100 + n)
        arena = next(a for a in b["arenas"] if a["level"] == n)
        ax, ay = arena["x"] - x0, arena["y"]
        door, ground = rect(fl["door"]) if "door" in fl else set(), set()
        if n in DOORS:
            mid, row, r = DOORS[n]
            door, ground = rect([mid - 2, row, mid + 2, row]), rect(r)
        if door:
            arena["gate"] = [[x + x0, y] for x, y in sorted(door) if y == ay + arena["h"]]
            arena["inside"] = [arena["gate"][len(arena["gate"]) // 2][0], arena["inside"][1]]
            arena["door"] = "king_door" if arena["boss"] == "hollow_king" else "boss_door"
        boss_room = rect([ax, ay, ax + arena["w"] - 1, ay + arena["h"] - 1]) | {(t[0] - x0, t[1]) for t in arena["gate"]}

        # rooms: split, add
        again = any(r["id"].endswith("_b") and r["id"][:-2] in fl.get("split", {}) for r in b["rooms"])
        rooms = [r for r in b["rooms"] if not (r["level"] == n and r["id"].startswith("way_"))]
        lost = set()
        for rid, parts in fl.get("split", {}).items():
            if again:
                continue
            i = next(i for i, r in enumerate(rooms) if r["id"] == rid)
            old = rooms.pop(i)
            lost |= rect([old["x"] - x0, old["y"], old["x"] - x0 + old["w"] - 1, old["y"] + old["h"] - 1])
            for k, p in enumerate(parts):
                r = dict(old, id=rid + ("_b" if k else ""), x=p[0] + x0, y=p[1], w=p[2], h=p[3])
                rooms.insert(i + k, r)
                lost -= rect([p[0], p[1], p[0] + p[2] - 1, p[1] + p[3] - 1])
        rooms += [{"id": a, "name": nm, "x": x + x0, "y": y, "w": w, "h": h, "level": n, "lit": False}
                  for a, nm, x, y, w, h in fl.get("rooms", [])]
        b["rooms"] = rooms
        in_rooms = set()
        for r in rooms:
            if x0 <= r["x"] < x0 + W:
                in_rooms |= rect([r["x"] - x0, r["y"], r["x"] - x0 + r["w"] - 1, r["y"] + r["h"] - 1])

        # halls: as single tiles, less the rock, plus the passages
        g = carve(dict(was, rooms=[], pillars=[], coffins=[]))
        before = carve(was)
        halls = {(x, y) for y in range(H) for x in range(-5, W + 15) if 0 <= x + x0 < b["size"][0] and g[y][x + x0]}
        rock = set(lost)
        for r in fl["rock"]:
            rock |= rect(r)
        rock -= in_rooms
        cut = set()
        for wide, pts in fl["cut"]:
            cut |= passage(wide, pts, rng)
        # A passage that runs beside a boss room must never break through its wall: the only way in is the gate.
        walls = rect([ax - WALL, ay - WALL, ax + arena["w"] - 1 + WALL, ay + arena["h"] - 1 + WALL])
        cut = {t for t in cut if EDGE <= t[0] < W - 1 and EDGE <= t[1] < H - 2} - boss_room - walls | door | ground
        fresh = (cut | in_rooms) - {(x, y) for y in range(H) for x in range(W) if before[y][x + x0]}
        halls = ((halls - rock) | cut) - in_rooms
        runs = []
        for y in range(H):
            xs = sorted(x for x, yy in halls if yy == y)
            i = 0
            while i < len(xs):
                j = i
                while j + 1 < len(xs) and xs[j + 1] == xs[j] + 1:
                    j += 1
                runs.append([xs[i] + x0, y, xs[j] + x0, y, 1])
                i = j + 1
        b["halls"] = [h for h in b["halls"] if not x0 - 5 <= h[0] < x0 + W + 15] + runs

        # what stood in the rock
        def in_rock(at):
            return (int(math.floor(at[0] - x0 + 0.5)), int(math.floor(at[1] + 0.5))) in rock - cut

        def here(at):
            return x0 - 5 <= at[0] < x0 + W + 5

        def drop(what):
            dropped.setdefault(n, []).append(what)

        for k in ["pillars", "coffins", "lava"]:
            for p in [p for p in b[k] if here(p) and in_rock(p)]:
                b[k].remove(p)
                drop(k[:-1])
        ng = carve(b)
        start = (int(round(li["start"][0] - x0)), int(round(li["start"][1])))
        far = flood(ng, x0, start)
        stand = [t for t in sorted(far) if t not in boss_room and all(
            (t[0] + i, t[1] + j) in far for i in (-1, 0, 1) for j in (-1, 0, 1))]
        # nothing is put in or beside a safe camp (tests/goblin_camp_check.gd)
        camps = [(c["at"][0] - x0, c["at"][1], c["r"] + CAMP_ROOM) for c in b.get("camps", {}).get("list", [])]
        stand = [t for t in stand if all(math.dist(t, (x, y)) > r for x, y, r in camps)]
        if "calm" in fl:
            stand = [t for t in stand if t not in rect(fl["calm"])]
        new = [t for t in stand if t in fresh]
        gate = [(t[0] - x0, t[1]) for t in arena["gate"]]
        way = walk([r[x0:x0 + W] for r in ng], start, gate, 0, W)
        if not way:
            raise SystemExit("floor %d: no way from the stair to the boss" % n)

        taken = [(p[0] - x0, p[1]) for v in b["spawns"].values() for p in v if here(p) and not in_rock(p)]
        packs = []

        def pack(size):
            """Middle of a clear place for a few creatures: in the new passages first, away from the others."""
            for pool in (new, stand):
                ok = [t for t in pool if far[t] > 14 and all(math.dist(t, p) > 9 for p in packs)]
                if ok:
                    t = max(ok, key=lambda t: (min([math.dist(t, p) for p in taken] + [30]), rng.random()))
                    packs.append(t)
                    return t
            raise SystemExit("floor %d: nowhere for creatures" % n)

        def seat(mid):
            t = min((t for t in stand if all(math.dist(t, p) >= 1.5 for p in taken)), key=lambda t: math.dist(t, mid))
            taken.append(t)
            return [round(t[0] + x0, 2), t[1]]

        moving = []
        for kind, pts in b["spawns"].items():
            for p in [p for p in pts if here(p) and in_rock(p)]:
                pts.remove(p)
                moving.append((kind, p[2:]))
        if n in MORE and not any(r["level"] == n and r["id"].startswith("way_") for r in was["rooms"]):
            for kind, count in MORE[n]:
                moving += [(kind, list(li["mob_levels"])) for _ in range(count)]
        rng.shuffle(moving)
        while moving:
            some, moving = moving[:3], moving[3:]
            mid = pack(len(some))
            for kind, rest in some:
                b["spawns"][kind].append(seat(mid) + rest)
        for t in [t for t in b["traps"] if in_rock(t["at"])]:
            # a trap goes where the new way is walked, never two close together
            others = [(o["at"][0] - x0, o["at"][1]) for o in b["traps"] if o is not t and here(o["at"])]
            ok = [w for w in way if w in fresh and w in stand and all(math.dist(w, o) > 9 for o in others)]
            if ok:
                spot = rng.choice(ok)
                t["at"] = [spot[0] + x0, spot[1]]
            else:
                b["traps"].remove(t)
                drop("trap")
        for k in ["bones", "gore"]:
            for p in list(b[k]):
                at = p if k == "bones" else p["at"]
                if here(at) and in_rock(at):
                    if new:
                        s = rng.choice(new)
                        at[0], at[1] = s[0] + x0 + round(rng.uniform(-0.3, 0.3), 2), s[1] + round(rng.uniform(-0.3, 0.3), 2)
                    else:
                        b[k].remove(p)
        for k in ["props", "decor"]:
            for p in list(b[k]):
                if not here(p["at"]) or p.get("level", n) != n:
                    continue
                x, y = p["at"][0] - x0, p["at"][1]
                opened = p["kind"] in ("wall_chain", "head_clamp", "bars", "bars_broken") and any(math.dist((x, y), t) < 1.6 for t in fresh)
                if in_rock(p["at"]) or opened:
                    b[k].remove(p)
                    drop(p.get("model", p["kind"]))
        for k in ["chests", "lore", "waystones", "stairs", "corpses", "events"]:
            for p in b.get(k, []):
                if here(p["at"]) and in_rock(p["at"]):
                    raise SystemExit("floor %d: %s at %s is in the rock" % (n, k, p["at"]))
        # every room that could be walked into still can be
        far_then = flood(before, x0, start)
        for r in b["rooms"]:
            tiles = rect([r["x"] - x0, r["y"], r["x"] - x0 + r["w"] - 1, r["y"] + r["h"] - 1])
            if r["level"] == n and not tiles & far.keys() and (tiles & far_then.keys() or r["id"].startswith("way_")):
                raise SystemExit("floor %d: %s can't be reached" % (n, r["id"]))
        old_way = walk([r[x0:x0 + W] for r in before], start, gate, 0, W)
        alone = sum(1 for t in way if all(math.dist(t, p) > 11 for p in taken))
        print("floor %2d: way to the boss %3d tiles, was %3d; %2d%% of it with nothing near; gone: %s" % (
            n, len(way), len(old_way), 100 * alone // len(way), ", ".join(dropped.get(n, [])) or "nothing"))

    for key in b:
        if b[key] != was[key]:
            text = replace(text, key, b[key])
    if json.loads(text) != b:
        raise SystemExit("the edited file doesn't read back as what was meant")
    with open(PATH, "w", encoding="utf-8") as f:
        f.write(text)


if __name__ == "__main__":
    main()
