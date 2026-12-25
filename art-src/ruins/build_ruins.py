"""Builds the ruins of the Forgotten Sanctuary, in the same painted plum stone as the crypt's entrance:
    python3 art-src/ruins/build_ruins.py [out.glb]        (needs bpy)

Writes assets/ruins/sanctuary/sanctuary_ruins.glb, a kit of pieces that scripts/forgotten_sanctuary.gd
sets out (LAYOUT) and paints with assets/shaders/crypt_props.gdshader. The masonry brushes are those of
art-src/crypt-entrance/build_entrance.py, so change the stone's colours there and rebuild both.

Metres; each piece stands on z = 0 round its own middle and faces -y (south in the game). The names
starting with "slab" are paving, laid by the hundred: keep them cheap."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-entrance"))
import bpy, bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import build_entrance as E  # noqa: E402
from build_entrance import DARK, PLUM, SLATE, TRIM, WORN, box, chipped, head, hexa, pick  # noqa: E402
from shapes import R, RX, RZ, S, T, Model, block, lin, skull, stone  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "assets", "ruins", "sanctuary", "sanctuary_ruins.glb")
G = 0.012      # half a joint


def wall(m, a0, a1, y0, y1, top, hole=None, turned=False, high=0.5, long=0.95, base=True):
    """Uneven courses along x (along y if turned), as high at each point as top(a) says, round an opening:
    hole(z) gives the two sides of it at that height, or None."""
    def put(f, a, b, c, d, z0, z1, *r, **k):
        f(m, *((c, d, a, b) if turned else (a, b, c, d)), z0, z1, *r, **k)

    def core(m, x0, x1, yy0, yy1, z0, z1):
        m.add(block(x1 - x0, yy1 - yy0, z1 - z0, 0), DARK, T(((x0 + x1) / 2, (yy0 + yy1) / 2, (z0 + z1) / 2)), 0.6)
    z, row = 0.0, 0
    peak = max(top(a0 + (a1 - a0) * i / 20) for i in range(21))
    while z < peak - 0.15:
        h = high * R.uniform(0.82, 1.2)
        gap = hole(z + h / 2) if hole else None
        for s0, s1 in ([(a0, a1)] if gap is None else [(a0, gap[0]), (gap[1], a1)]):
            if s1 - s0 < 0.12:
                continue
            n = max(1, round((s1 - s0) / long + (0.35 if row % 2 else -0.2)))
            ws = [R.uniform(0.7, 1.3) for _ in range(n)]
            k = (s1 - s0) / sum(ws)
            a, run = s0, []
            for w in ws:
                b = a + w * k
                if z + h * 0.55 < top((a + b) / 2) or (z == 0.0 and base):
                    out = R.uniform(0.0, 0.05)
                    put(box, a + G, b - G, y0 - out, y1 + out, z + G, z + h - G, pick(PLUM))
                    if run and run[-1][1] == a:
                        run[-1][1] = b
                    else:
                        run.append([a, b])
                a = b
            for a, b in run:                                # dark behind the joints, kept out of sight at the ends
                put(core, a + 0.06, b - 0.06, y0 + 0.05, y1 - 0.05, max(0, z - 0.06), z + h - 0.06)
        z += h
        row += 1


def slope(*pts):
    """A ruined top edge through (along, height) points, a little ragged."""
    def f(a):
        for (p, h), (q, g) in zip(pts, pts[1:]):
            if a <= q:
                return h + (g - h) * max(0, a - p) / (q - p)
        return pts[-1][1]
    return f


def opening(x, half, spring):
    """The two sides of a pointed doorway or window at a height."""
    def f(z):
        up = z - spring
        if up >= half * math.sqrt(3) + 0.1:
            return None
        w = half if up <= 0 else max(0.0, 2 * half * math.cos(math.asin(min(1, up / (2 * half)))) - half)
        return x - w - 0.1, x + w + 0.1
    return f


def pointed(m, x, half, spring, y0, y1, thick, n=5, sides=(-1, 1), key=0.3, last=None):
    """The wedge stones of a pointed arch. last: how many stones are left of its right side."""
    r0, r1 = 2 * half, 2 * half + thick
    for s in sides:
        for i in range(n if s < 0 or last is None else last):
            a, b = math.pi / 3 * i / n + 0.008, math.pi / 3 * (i + 1) / n - 0.008
            o = r1 + (0.07 if i % 2 else 0) + R.uniform(-0.02, 0.02)
            f = R.uniform(0, 0.04)
            c = [(x + s * (r * math.cos(t) - half), y, spring + r * math.sin(t)) for y in (y0 - f, y1 + f) for r, t in ((r0, a), (o, a), (o, b), (r0, b))]
            chipped(m, hexa(c, 0.05), pick(TRIM), grain=0.9)
    if key and last is None:
        z = spring + half * math.sqrt(3)
        box(m, x - 0.2, x + 0.2, y0 - 0.12, y1 + 0.12, z - 0.08, z + thick + key, pick(TRIM), 0.05)


def jambs(m, x, half, z0, z1, y0, y1, wide=0.34):
    for s in (-1, 1):
        z = z0
        while z < z1 - 0.1:
            h = min(R.uniform(0.42, 0.62), z1 - z)
            h = z1 - z if z1 - z - h < 0.25 else h
            a, b = sorted((x + s * half, x + s * (half + wide)))
            box(m, a, b, y0, y1, z + G, z + h - G, pick(TRIM), 0.05)
            z += h


def prism(outline, y0, y1, bev=0.05):
    """A bevelled slab from an outline of (x, z)."""
    bm = bmesh.new()
    a, b = [[bm.verts.new((p, y, q)) for p, q in outline] for y in (y0, y1)]
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(len(outline)):
        k = (i + 1) % len(outline)
        bm.faces.new((a[k], a[i], b[i], b[k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    new = bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=2, affect="EDGES", profile=0.6)["faces"]
    for f in bm.faces:
        f.index = 0
    for f in new:
        f.index = WORN
    return bm


def tumbled(m, spots):
    """Fallen stones: (x, y, size)."""
    for x, y, r in spots:
        if r > 0.3:
            m.add(block(r * R.uniform(1.3, 1.8), r * 1.2, r * 1.1, 0.06), pick(PLUM), T((x, y, r * 0.42)) @ RZ(R.uniform(0, 6)) @ RX(R.uniform(-0.25, 0.25)), 0.9)
        else:
            m.add(stone(r, 1), pick(PLUM), T((x, y, r * 0.35)) @ RZ(R.uniform(0, 6)), 0.9)


def frieze(m, x, y, z, wide, n, face=0.0, skulls=()):
    """A dark slot with a row of small stones standing in it. skulls: which of them are carved as skulls. Keep those
    few: Nick found the ruins had too many (the crypt's door has plenty of its own)."""
    at = T((x, y, z)) @ RZ(face)
    m.add(block(wide, 0.03, 0.36, 0), "#30283a", at, 0.5)
    for i in range(n):
        spot = at @ T(((i - (n - 1) / 2) * wide / n, -0.03, 0.01))
        if i in skulls:
            skull(m, spot @ S(1.75), pick(TRIM), 200)
        else:
            E.stud(m, spot, wide / n * 0.76)


# ---------------- the pieces ----------------
def wall_long(m):
    wall(m, -3.6, 3.6, -0.42, 0.42, slope((-3.6, 3.7), (-2.3, 3.6), (-1.2, 2.3), (0.6, 2.7), (2.2, 1.2), (3.6, 0.6)))
    box(m, -3.75, -2.75, -0.62, 0.62, 0, 0.4, pick(TRIM), 0.07)
    wall(m, -3.72, -2.85, -0.58, 0.58, lambda a: 4.0, high=0.55, long=1.2)       # a buttress still at its height
    box(m, -3.86, -2.72, -0.72, 0.72, 4.0, 4.28, pick(TRIM), 0.07)
    tumbled(m, [(2.6, -0.95, 0.42), (3.5, 0.9, 0.34), (1.5, -0.8, 0.2), (3.1, -0.75, 0.16), (0.8, 0.8, 0.24)])


def wall_short(m):
    wall(m, -2.4, 2.4, -0.4, 0.4, slope((-2.4, 0.7), (-1.2, 1.4), (0.2, 1.5), (1.2, 2.6), (2.4, 2.5)))
    box(m, 1.25, 2.55, -0.55, 0.55, 2.62, 2.88, pick(TRIM), 0.06)
    tumbled(m, [(-1.9, -0.85, 0.38), (-2.7, 0.3, 0.3), (-0.9, 0.75, 0.2)])


def wall_window(m):
    """The end wall of a temple: a tall pointed window, its right shoulder gone."""
    wall(m, -3.2, 3.2, -0.45, 0.45, slope((-3.2, 2.6), (-2.2, 4.3), (-0.6, 5.2), (0.4, 5.1), (1.4, 3.6), (2.3, 3.2), (3.2, 1.3)), opening(0, 1.0, 2.5))
    box(m, -1.42, 1.42, -0.62, 0.62, 0.95, 1.2, pick(TRIM), 0.06)
    wall(m, -1.0, 1.0, -0.42, 0.42, lambda a: 0.95, high=0.47)
    jambs(m, 0, 1.0, 1.2, 2.5, -0.56, 0.56)
    pointed(m, 0, 1.0, 2.5, -0.58, 0.58, 0.36)
    tumbled(m, [(2.9, -1.0, 0.45), (2.2, -0.85, 0.2), (3.5, 0.6, 0.36), (-2.6, -0.8, 0.18)])


def chapel(m):
    """A burial chapel without its roof: a pointed doorway, and a skull shrine on the wall within."""
    top = slope((-2.6, 3.0), (-1.9, 3.9), (1.7, 3.7), (2.6, 2.2))
    wall(m, -2.6, 2.6, -2.1, -1.35, top, opening(0, 1.05, 1.9))
    jambs(m, 0, 1.05, 0, 1.9, -2.24, -1.24, 0.36)
    pointed(m, 0, 1.05, 1.9, -2.26, -1.22, 0.38, 5)
    head(m, 0, 4.0, -2.42, 2.4)
    wall(m, -2.6, 2.6, 1.35, 2.1, slope((-2.6, 3.4), (-0.4, 3.6), (0.8, 3.9), (2.6, 2.5)))
    wall(m, -1.35, 1.35, -2.6, -1.9, slope((-1.35, 2.7), (0.2, 1.5), (1.35, 3.0)), turned=True)
    wall(m, -1.35, 1.35, 1.9, 2.6, slope((-1.35, 1.9), (0.4, 0.9), (1.35, 2.2)), turned=True)
    for s in (-1, 1):                                       # corner stones, one still with its horn
        box(m, s * 2.3 - 0.52, s * 2.3 + 0.52, -2.3, -1.2, 0, 0.36, pick(TRIM), 0.07)
    E.frame(m, 0, 1.33, 2.0, E.NICHE, 0.13, 0.2, TRIM)
    head(m, 0, 1.94, 1.24, 2.4)
    box(m, -1.0, 1.0, 0.75, 1.4, 0, 0.85, pick(SLATE), 0.06)
    box(m, -1.12, 1.12, 0.65, 1.42, 0.85, 1.05, pick(TRIM), 0.06)


def flare(m, x, z, foot, neck, tall, deep=1.0):
    """The widening head of a pillar, in three stones, so that the horns at its corners don't darken all of it."""
    cuts = [-1, R.uniform(-0.5, -0.3), R.uniform(0.25, 0.5), 1]
    for p, q in zip(cuts, cuts[1:]):
        p, q = p + (0.014 if p > -1 else 0), q - (0.014 if q < 1 else 0)
        c = [(x + a * k, b * k * deep, z + h) for k, h in ((foot, G), (neck, tall - G)) for a, b in ((p, -1), (q, -1), (q, 1), (p, 1))]
        chipped(m, hexa(c, 0.055), pick(PLUM), grain=0.9)


def pillar_tall(m):
    """A pillar of the avenue, flared and horned like the great ones by the door."""
    box(m, -0.72, 0.72, -0.72, 0.72, 0, 0.3, pick(PLUM), 0.07)
    box(m, -0.58, 0.58, -0.58, 0.58, 0.3, 0.8, pick(PLUM), 0.05)
    for f in range(4):
        a = f * math.pi / 2
        frieze(m, 0.59 * math.sin(a), -0.59 * math.cos(a), 0.56, 0.9, 3, a)
    box(m, -0.68, 0.68, -0.68, 0.68, 0.8, 1.04, pick(TRIM), 0.06)
    z = 1.04
    for h in (0.68, 0.6, 0.72, 0.62):
        box(m, -0.46, 0.46, -0.46, 0.46, z + G, z + h - G, pick(PLUM), 0.06, 0.02)
        z += h
    box(m, -0.58, 0.58, -0.58, 0.58, z, z + 0.18, pick(TRIM), 0.05)
    z += 0.18
    cuts = [(0.48, 0), (0.6, 0.4), (0.84, 0.85)]
    for (a, p), (b, q) in zip(cuts, cuts[1:]):
        flare(m, 0, z + p, a, b, q - p)
    for sx in (-1, 1):
        for sy in (-1, 1):
            if (sx, sy) == (1, 1):
                continue                                    # one horn has broken off
            for (a, p), (b, q) in zip(cuts, cuts[1:]):
                k = [(sx * (r + dx), sy * (r + dy), z + h) for r, h in ((a, p), (b, q)) for dx, dy in ((-0.13, -0.13), (0.05, -0.13), (0.05, 0.05), (-0.13, 0.05))]
                chipped(m, hexa(k, 0.025), pick(TRIM), grain=0.8)
            k = [(sx * (0.84 + dx), sy * (0.84 + dy), z + 0.85) for dx, dy in ((-0.13, -0.13), (0.07, -0.13), (0.07, 0.07), (-0.13, 0.07))]
            k += [(sx * (1.0 + dx), sy * (1.0 + dy), z + 1.3) for dx, dy in ((-0.05, -0.05), (0.03, -0.05), (0.03, 0.03), (-0.05, 0.03))]
            chipped(m, hexa(k, 0.018), pick(TRIM), grain=0.8)


def pillar_whole(m):
    E.post(m, 0, 0, True, False)


def pillar_broken(m):
    E.post(m, 0, 0, False, False)


def fallen_shaft(m):
    """The upper half of a pillar, lying in its drums. Low enough to jump."""
    x = -1.7
    for w, d in ((0.72, 0.03), (0.66, -0.05), (0.7, 0.08)):
        j = d * 1.5
        c = [(x + a * w, y + j, z) for z in (-0.12, 0.72) for a, y in ((0, -0.43), (1, -0.43), (1, 0.43), (0, 0.43))]
        chipped(m, hexa([(p + R.uniform(-0.03, 0.03), q + R.uniform(-0.03, 0.03), r + R.uniform(-0.03, 0.03)) for p, q, r in c], 0.07), pick(PLUM), grain=0.9)
        x += w + 0.03
    x += 0.12
    box(m, x, x + 0.34, -0.62, 0.62, -0.2, 0.92, pick(TRIM), 0.08, 0.03)
    tumbled(m, [(0.9, 0.75, 0.2), (1.35, -0.6, 0.24), (-0.4, -0.75, 0.15), (1.5, 0.3, 0.28)])


def fallen_blocks(m):
    tumbled(m, [(0, 0, 0.55), (0.85, 0.35, 0.42), (-0.7, 0.5, 0.36), (0.3, -0.75, 0.24), (-0.8, -0.35, 0.18), (1.2, -0.35, 0.16)])


def tomb(m):
    """A stone coffin above ground, its lid pushed askew. Low enough to jump."""
    box(m, -1.3, 1.3, -0.72, 0.72, 0, 0.18, pick(TRIM), 0.06)
    box(m, -1.1, 1.1, -0.52, 0.52, 0.18, 0.74, pick(PLUM), 0.05)
    frieze(m, 0, -0.53, 0.46, 1.8, 5, skulls=(2,))
    frieze(m, 0, 0.53, 0.46, 1.8, 5, math.pi)
    lid = T((0.06, -0.05, 0.86)) @ RZ(0.09)
    chipped(m, hexa([(x * k, y * k2, z) for z, k, k2 in ((-0.11, 1.25, 0.66), (0.1, 1.16, 0.54)) for x, y in ((-1, -1), (1, -1), (1, 1), (-1, 1))], 0.05), pick(TRIM), lid, 0.9)


def grave_a(m):
    chipped(m, prism([(-0.42, -0.3), (0.42, -0.3), (0.45, 0.62), (0, 1.12), (-0.45, 0.62)], -0.13, 0.13, 0.05), pick(PLUM), RX(-0.07) @ RZ(0.05), 0.9)
    box(m, -0.6, 0.6, -0.26, 0.26, -0.1, 0.16, pick(SLATE), 0.05)


def grave_b(m):
    chipped(m, prism([(-0.36, -0.3), (0.36, -0.3), (0.38, 0.86), (0.1, 0.7), (-0.12, 0.98), (-0.38, 0.9)], -0.12, 0.12, 0.045), pick(SLATE), RX(0.09) @ Matrix.Rotation(0.1, 4, "Y"), 0.9)
    box(m, -0.55, 0.55, -0.24, 0.24, -0.1, 0.14, pick(PLUM), 0.05)
    tumbled(m, [(0.5, -0.45, 0.17)])


def gateway(m):
    """The way into the sanctuary: a great pointed arch between two horned piers."""
    half, spring = 2.3, 2.6
    for s in (-1, 1):
        x = s * 3.3
        box(m, x - 1.1, x + 1.1, -1.05, 1.05, 0, 0.36, pick(TRIM), 0.08)
        z = 0.36
        for h in (0.62, 0.52, 0.66, 0.5, 0.6, 0.62, 0.52, 0.6):
            q = R.uniform(-0.25, 0.25)
            box(m, x - 0.86, x + q - G, -0.82, 0.82, z + G, z + h - G, pick(PLUM), 0.055)
            box(m, x + q + G, x + 0.86, -0.82, 0.82, z + G, z + h - G, pick(PLUM), 0.055)
            z += h
        m.add(block(1.5, 1.4, z - 0.5, 0), DARK, T((x, 0, z / 2 + 0.1)), 0.6)
        box(m, x - 1.02, x + 1.02, -0.98, 0.98, z, z + 0.24, pick(TRIM), 0.06)
        z += 0.24
        tall = 1.5 if s < 0 else 0.75                      # the right one has lost its head
        flare(m, x, z, 0.88, 0.88 + 0.32 * tall / 1.5, tall, 0.95)
        for a in (-1, 1):
            for b in (-1, 1):
                if s > 0 and a + b < 2:
                    continue
                r1 = 0.88 + 0.32 * tall / 1.5
                foot, neck, tip = [(x + a * r, b * r * 0.95, z + h) for r, h in ((0.9, 0), (r1 + 0.02, tall), (r1 + 0.3, tall + 0.75))]
                for (p, w), (q, v) in (((foot, 0.13), (neck, 0.13)), ((neck, 0.13), (tip, 0.04))):
                    c = [(o[0] + dx * u, o[1] + dy * u, o[2]) for o, u in ((p, w), (q, v)) for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
                    chipped(m, hexa(c, 0.025), pick(TRIM), grain=0.8)
        for turn in (1, -1):                                # a pointed niche, front and back, long empty
            n = Model("x", 0.5)
            n.v, n.f, n.c, n.g, n.uv, n.k = [], [], [], [], [], []
            E.frame(n, 0, -0.84, 2.9, E.NICHE, 0.13, 0.2, TRIM)
            o = len(m.v)
            m.v += [Vector((x + p.x * turn, p.y * turn, p.z)) for p in n.v]
            m.f += [[i + o for i in f] for f in n.f]
            m.c += n.c
            m.g += n.g
            m.uv += n.uv
            m.k += n.k
    jambs(m, 0, half, 0, spring, -0.62, 0.62, 0.3)
    pointed(m, 0, half, spring, -0.7, 0.7, 0.62, 7, key=0.34)
    pointed(m, 0, half - 0.02, spring, -0.45, 0.45, 0.2, 9, key=0)
    z = spring + half * math.sqrt(3)
    head(m, 0, z + 0.42, -0.92, 3.0)
    head(m, 0, z + 0.42, 0.92, 3.0, math.pi)
    for s, long in ((-1, 3.0), (1, 2.2)):                   # what is left of the precinct wall
        a, b = sorted((s * 4.1, s * (4.1 + long)))
        far, near = (0.7, 2.7) if s > 0 else (1.2, 3.2)
        wall(m, a, b, -0.42, 0.42, slope((a, far if s < 0 else near), (b, near if s < 0 else far)))
    tumbled(m, [(6.9, -0.9, 0.42), (-7.6, 0.5, 0.36), (5.2, 0.9, 0.22), (-6.2, -0.85, 0.2), (4.6, -1.3, 0.3)])


def slab(x, y, cuts):
    def f(m):
        E.SMOOTH[0] = 1
        c = [(px + R.uniform(-0.07, 0.07), py + R.uniform(-0.07, 0.07)) for px, py in ((-x, -y), (x, -y), (x, y), (-x, y))]
        if cuts:                                            # a corner broken off
            bm = prism([(p, q) for p, q in c[:2]] + [(x, y * 0.25), (x * 0.35, y)] + [c[3]], -0.1, 0.06, 0.03)
            chipped(m, bm, SLATE[0], RX(math.pi / 2), 1.0)
        else:
            chipped(m, hexa([(p, q, z) for z in (-0.1, 0.06) for p, q in c], 0.03), SLATE[0], grain=1.0)
        E.SMOOTH[0] = 2
    return f


def light(m):
    """The entrance's light: pale rosy tops, cool blue feet."""
    cool, warm = lin("#5f7486"), lin("#b48f9f")
    for i, p in enumerate(m.v):
        r, g, b, a = m.c[i]
        t = max(0.0, min(1.0, p.z / 5.5))
        c = [r, g, b]
        if b > r * 0.72:
            grey = sum(c) / 3
            low = 0.38 * (1 - t) ** 2
            c = [x + (grey * y / 0.17 - x) * low for x, y in zip(c, cool)]
            c = [x + (grey * y / 0.34 - x) * 0.3 * t for x, y in zip(c, warm)]
            a *= 0.45
        elif g > 0.2:
            c = [r * 1.12, g * 0.96, b * 0.86]
        k = 0.86 + 0.3 * t
        if m.name.startswith("slab"):                       # underfoot: darker than what stands on it
            c = [x * y for x, y in zip(c, (0.6, 0.55, 0.62))]
        m.c[i] = [max(0.0, x) * k for x in c] + [a]


PIECES = [(f.__name__, f) for f in (wall_long, wall_short, wall_window, chapel, pillar_tall, pillar_whole, pillar_broken,
                                    fallen_shaft, fallen_blocks, tomb, grave_a, grave_b, gateway)]
PIECES += [("slab_%d" % i, slab(*s)) for i, s in enumerate(((0.62, 0.62, 0), (0.8, 0.55, 0), (0.95, 0.68, 0), (0.7, 0.6, 1), (0.42, 0.5, 0)))]

if __name__ == "__main__":
    out = next((a for a in sys.argv[1:] if a.endswith(".glb")), OUT)
    for name, make in PIECES:
        paving = name.startswith("slab")
        m = Model(name, 0.3 if paving else 0.6, ground=not paving, moss=0.0 if paving else 0.55)
        make(m)
        light(m)
        m.done()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
    for o in bpy.context.scene.objects:
        o.data.calc_loop_triangles()
        print("%-14s %6d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
