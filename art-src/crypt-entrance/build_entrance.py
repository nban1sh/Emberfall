"""Builds the entrance to the crypt that stands in the Forgotten Sanctuary:
    python3 art-src/crypt-entrance/build_entrance.py [out.glb]        (needs bpy)

Writes assets/ruins/crypt_entrance/crypt_entrance.glb, placed by scripts/crypt_entrance.gd. Look: Nick's
picture of 2026-12-24, painted plum and slate stone in chunky blocks, a round arch on heavy piers, pillars
that flare at the top, warm skulls in pointed niches. Brushes come from art-src/crypt-decor/shapes.py, so
it wears the same painted surfaces as the crypt's props (assets/shaders/crypt_props.gdshader).

Metres. The middle of the door tile is 0,0,0 and the ground is z = 0; the player comes from -y (south in
the game). The stair goes down below the ground, so world_data.gd leaves out the ground under it
(stair_hole): x -3 to 3, y -1 to 7. Whatever is in that square must be covered here.
Two models: "entrance" is all that blocks, "court" the paving, low enough to walk on."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-decor"))
import bpy, bmesh  # noqa: E402
from mathutils import Matrix, Vector  # noqa: E402
import shapes  # noqa: E402
from shapes import R, RX, RY, RZ, S, T, Model, block, lathe, lin, rough, skull, stone  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "assets", "ruins", "crypt_entrance", "crypt_entrance.glb")
# The crypt's own palette (art-src/crypt-paint): edges #ccc3cc, middle #787085, shade #332e41, joints #171420.
PLUM = ["#7d7289", "#787085", "#87788f", "#6f6b85", "#83707f", "#6c7487"]       # the blocks
TRIM = ["#93879b", "#8b8196", "#988a97"]                             # arch, caps and ledges, a shade lighter
EDGE = "#ccc3cc"
DARK = "#241f30"                                                     # mortar and what lies behind the blocks
BRICK = ["#74454a", "#6a3d45", "#7d4e4e"]                                                    # the red brick let into the piers
SLATE = ["#686577", "#736c80", "#5f6275"]                            # paving, treads and roof
VOID = "#0c0a0a"
SKULL = "#c9b68c"
IRON = "#50504f"

SPRING = 2.15          # height the arch springs from
INNER = 1.4            # half the width of the way in
FRONT, BACK = -2.3, -0.8      # the wall's two faces
STEP, DROP = 0.42, 0.28       # one stair: how deep, how high
STAIR0 = -0.3          # where the first step down starts
SEG = 1.25             # one length of the passage's vault
SEGS = 5


def chipped(m, bm, col, mat=Matrix(), grain=0.9, kind=None):
    """Adds a bevelled block with the middle of its bevels worn pale, most of all where it faces up."""
    one = SMOOTH[0] == 1
    flat = set() if one else {v for f in bm.faces if f.index != WORN for v in f.verts}
    bm.normal_update()
    turn = mat.to_3x3()
    worn = {tuple(v.co): (0.08 if one else 0.34) + 0.3 * (turn @ v.normal).z for v in bm.verts if v not in flat}
    pale = lin(EDGE)

    def paint(co, base):
        k = worn.get(tuple(co), 0.0) * R.uniform(0.5, 1.25)
        return [a + (b - a) * max(0.0, k) for a, b in zip(base, pale)]
    m.add(bm, col, mat, grain=grain, kind=kind, paint=paint)


WORN = -7       # marks the faces a bevel made


SMOOTH = [2]    # steps in a bevel: 2 where the player looks, 1 round the back and in the dark


def hexa(c, bev=0.04, seg=None):
    """A bevelled block from its 8 corners: the four below, then the four above them, same order."""
    seg = seg or SMOOTH[0]
    bm = bmesh.new()
    v = [bm.verts.new(p) for p in c]
    for f in ((3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bev:
        new = bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=seg, affect="EDGES", profile=0.6)["faces"]
        for f in bm.faces:
            f.index = 0
        for f in new:
            f.index = WORN
    return bm


def box(m, x0, x1, y0, y1, z0, z1, col, bev=0.045, skew=0.012, kind=None):
    """A block between two corners, no two of them quite square."""
    j = lambda: R.uniform(-skew, skew)
    c = [(x + j(), y + j(), z + j()) for z in (z0, z1) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
    small = min(x1 - x0, y1 - y0, z1 - z0)
    chipped(m, hexa(c, min(bev, small * 0.3)), col, grain=0.9, kind=kind)


def pick(cols):
    return R.choice(cols)


def courses(m, x0, x1, y0, y1, z0, z1, cols=PLUM, high=0.5, long=0.95, miss=0.0):
    """A run of masonry: uneven courses of blocks over dark mortar."""
    n = max(1, round((z1 - z0) / high))
    hs = [R.uniform(0.8, 1.2) for _ in range(n)]
    k = (z1 - z0) / sum(hs)
    z = z0
    along_x = (x1 - x0) >= (y1 - y0) * 0.8
    a0, a1 = (x0, x1) if along_x else (y0, y1)
    for i, h in enumerate(hs):
        h *= k
        q = max(1, round((a1 - a0) / long + (0.35 if i % 2 else -0.2)))
        ws = [R.uniform(0.7, 1.3) for _ in range(q)]
        w = (a1 - a0) / sum(ws)
        a = a0
        for j in range(q):
            b = a + ws[j] * w
            top_end = i == n - 1 and R.random() < miss
            if not top_end:
                out = R.uniform(0.0, 0.05)
                if along_x:
                    box(m, a + 0.014, b - 0.014, y0 - out, y1 + out, z + 0.014, z + h - 0.014, pick(cols))
                else:
                    box(m, x0 - out, x1 + out, a + 0.014, b - 0.014, z + 0.014, z + h - 0.014, pick(cols))
            a = b
        z += h
    g = 0.07
    m.add(block(x1 - x0 - g, y1 - y0 - g, z1 - z0 - g - (0.45 if miss else 0), 0), DARK,
          T(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1 - (0.45 if miss else 0)) / 2)), 0.6)


def ring(m, cz, r0, r1, y0, y1, n, cols, uneven=0.0, bev=0.05, key=None):
    """Half an arch of n wedge stones round (x 0, z cz)."""
    for i in range(n):
        a, b = math.pi * i / n + 0.008, math.pi * (i + 1) / n - 0.008
        o = r1 + (uneven if i % 2 else 0) + R.uniform(-0.02, 0.02)
        f = R.uniform(0, 0.05)
        if key is not None and i == n // 2:
            o, f = r1 + key, 0.16
        c = [(r * math.cos(t), y, cz + r * math.sin(t)) for y in (y0 - f, y1 + f * 0.5) for r, t in ((r0, a), (o, a), (o, b), (r0, b))]
        chipped(m, hexa(c, bev), pick(cols), grain=0.9)


def head(m, x, z, y, size=2.3, turn=0.0, tilt=0.0):
    skull(m, T((x, y, z)) @ RZ(turn) @ RX(tilt) @ S(size), SKULL)


def stud(m, at, wide):
    """A small upright stone standing out of a dark slot, facing -y."""
    chipped(m, hexa([(p * wide / 2, y, q) for q in (-0.13, 0.13) for p, y in ((-1, -0.08), (1, -0.08), (1, 0.06), (-1, 0.06))], 0.03), pick(TRIM), at, 0.8)


def frame(m, x, y, z, pts, wide, deep, cols):
    """A raised stone frame along a closed outline of (x, z), its front at y - deep."""
    n = len(pts)
    pts = [Vector(p) for p in pts]
    mid = sum(pts, Vector((0, 0))) / n
    inner = [mid + (p - mid) * (1 - wide / (p - mid).length) for p in pts]
    for i in range(n):
        k = (i + 1) % n
        q = [pts[i], pts[k], inner[k], inner[i]]
        c = [(x + p.x, yy, z + p.y) for yy in (y - deep, y + 0.05) for p in q]
        chipped(m, hexa(c, 0.025), pick(cols), grain=0.8)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new((x + p.x, y - 0.03, z + p.y)) for p in inner])
    bm.normal_update()
    if bm.faces[:][0].normal.y > 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    m.add(bm, "#2a2028", grain=0.4)


NICHE = [(0, 0.98), (0.3, 0.52), (0.4, 0.05), (0.3, -0.4), (0, -0.82), (-0.3, -0.4), (-0.4, 0.05), (-0.3, 0.52)]


def pillar(m, x, tall=1.0):
    """A great square pillar that flares at the top, with skulls in a pointed niche and round its foot."""
    yc = -2.25
    w = 0.74
    box(m, x - 1.12, x + 1.12, yc - 1.12, yc + 1.0, 0, 0.3, pick(TRIM), 0.07)
    box(m, x - 0.95, x + 0.95, yc - 0.95, yc + 0.9, 0.3, 0.55, pick(PLUM), 0.07)
    z = 0.55
    for h in (0.62, 0.5, 0.66, 0.5, 0.62, 0.55):
        if R.random() < 0.55:
            s = R.uniform(-0.25, 0.25)
            box(m, x - w, x + s - 0.01, yc - w, yc + w, z + 0.012, z + h - 0.012, pick(PLUM))
            box(m, x + s + 0.01, x + w, yc - w, yc + w, z + 0.012, z + h - 0.012, pick(PLUM))
        else:
            box(m, x - w, x + w, yc - w, yc + w, z + 0.012, z + h - 0.012, pick(PLUM))
        z += h
    box(m, x - 0.9, x + 0.9, yc - 0.9, yc + 0.9, z, z + 0.2, pick(TRIM), 0.05)
    z += 0.2
    flare = lambda t: 0.76 + 0.62 * t ** 1.7
    cuts = [0, 0.34, 0.7, 1.0]
    H = 2.1 * tall
    for t0, t1 in zip(cuts, cuts[1:]):          # the flare, two stones to a course
        a, b = flare(t0), flare(t1)
        z0, z1 = z + H * t0 + 0.012, z + H * t1 - 0.012
        s = R.uniform(-0.3, 0.3)
        for x0, x1 in ((-1, s - 0.012), (s + 0.012, 1)):
            c = [(x + (q * k), yc + yy * k, zz) for k, zz in ((a, z0), (b, z1)) for q, yy in ((x0, -1), (x1, -1), (x1, 1), (x0, 1))]
            chipped(m, hexa(c, 0.05), pick(PLUM), grain=0.9)
    top = z + H
    b = flare(1.0)
    for sx in (-1, 1):                          # ribs up the corners, ending in horns
        for sy in (-1, 1):
            for t0, t1 in zip(cuts, cuts[1:]):
                q = lambda k, zz, o: [(x + sx * (k + dx), yc + sy * (k + dy), zz) for dx, dy in ((-0.17, -0.17), (o, -0.17), (o, o), (-0.17, o))]
                chipped(m, hexa(q(flare(t0), z + H * t0, 0.07) + q(flare(t1), z + H * t1, 0.08), 0.03), pick(TRIM), grain=0.8)
            tip = b + 0.2
            c = q(b, top, 0.1) + [(x + sx * (tip + d), yc + sy * (tip + e), top + 0.5) for d, e in ((-0.09, -0.09), (0.04, -0.09), (0.04, 0.04), (-0.09, 0.04))]
            chipped(m, hexa(c, 0.02), pick(TRIM), grain=0.8)
    box(m, x - b + 0.1, x + b - 0.1, yc - b + 0.1, yc + b - 0.1, top - 0.06, top + 0.12, DARK, 0.03)
    # the niche on the front, half on the shaft
    front = yc - w
    frame(m, x, front, 3.05, NICHE, 0.13, 0.24, TRIM)
    head(m, x, 2.98, front - 0.1, 2.5, R.uniform(-0.15, 0.15))
    # skulls in a pointed rail at the foot
    for dx, dz, dy in ((-0.52, 0.72, 0.06), (0.03, 0.74, -0.04), (0.55, 0.71, 0.07), (0.22, 1.08, 0.12)):
        head(m, x + dx, dz + 0.02, front - 0.24 + dy, R.uniform(2.1, 2.5), R.uniform(-0.4, 0.4), R.uniform(-0.12, 0.12))
    zig = [(-0.92, 0.98), (-0.46, 0.56), (0, 0.86), (0.46, 0.56), (0.92, 0.98)]
    for (xa, za), (xb, zb) in zip(zig, zig[1:]):
        y0, y1 = front - 0.52, front - 0.38
        c = [(x + xx, yy, zz + dz) for dz in (-0.1, 0.09) for xx, yy, zz in ((xa, y0, za), (xb, y0, zb), (xb, y1, zb), (xa, y1, za))]
        chipped(m, hexa(c, 0.02), pick(TRIM), grain=0.8)


def diamond(m, x, y, z, r):
    """An iron ornament on the wall: a pointed ring on a plate, with studs."""
    bm = hexa([(px * k, yy, pz * k * 1.35) for yy, k in ((-0.05, r * 0.92), (0.02, r)) for px, pz in ((0, -1), (1, 0), (0, 1), (-1, 0))], 0.012)
    m.add(bm, "#3a3937", T((x, y, z)), 0.8)
    pts = [Vector((r * 0.86 * a, r * 1.16 * b)) for a, b in ((0, 1), (1, 0), (0, -1), (-1, 0))]
    for i in range(4):
        p, q = pts[i], pts[(i + 1) % 4]
        c = [(x + v.x, yy, z + v.y) for yy in (y - 0.16, y) for v in (p, q, q * 0.68, p * 0.68)]
        chipped(m, hexa(c, 0.015), "#684634" if i % 2 else IRON, grain=0.8)
    for p in pts:
        m.add(lathe([(0.05, 0), (0.045, 0.03), (0, 0.05)], 8), IRON, T((x + p.x * 0.84, y - 0.15, z + p.y * 0.84)) @ RX(math.pi / 2), 0.5)


def gate_leaf(m, side):
    """One leaf of the iron gate, thrown open against the passage wall."""
    w, h = 1.25, 2.1
    hinge = T((side * (INNER - 0.06), BACK + 0.14, 0.05)) @ RZ(math.radians(90 - side * 7))
    put = lambda bm, p, c=IRON: m.add(bm, c, hinge @ T(p), 0.7)
    for z in (0.12, 1.15, h - 0.12):
        put(block(w, 0.06, 0.09, 0.012), (w / 2, 0, z))
    for i in range(7):
        x = 0.04 + (w - 0.08) * i / 6
        top = h + 0.5 * math.sqrt(max(0, 1 - ((x - w) / w) ** 2)) - 0.12
        put(shapes.rod(0.028, top, 6), (x, 0, 0), "#684634" if i in (2, 5) else IRON)
        put(lathe([(0.05, 0), (0.035, 0.05), (0, 0.18)], 6), (x, 0, top))


def facade(m):
    ring(m, SPRING, 1.76, 2.5, FRONT - 0.2, BACK + 0.12, 11, TRIM, uneven=0.12, bev=0.06, key=0.38)
    ring(m, SPRING, INNER, 1.78, FRONT + 0.22, BACK - 0.02, 13, PLUM, bev=0.035)
    head(m, 0, SPRING + 2.28, FRONT - 0.42, 3.0)
    for s in (-1, 1):
        def span(a, b, *r, **k):
            box(m, *((a, b) if s > 0 else (-b, -a)), *r, **k)
        span(1.28, 2.72, FRONT - 0.34, BACK + 0.2, 0, 0.26, pick(TRIM), bev=0.06)          # foot
        z = 0.26
        for h in (0.62, 0.48, 0.47):            # the pier, brick showing between its two stacks
            span(1.98, 2.52, FRONT - 0.18, BACK + 0.1, z + 0.01, z + h - 0.01, pick(TRIM), bev=0.06)
            span(INNER, 1.76, FRONT + 0.16, BACK, z + 0.01, z + h - 0.01, pick(PLUM), bev=0.05)
            z += h
        span(1.6, 2.1, FRONT + 0.2, BACK - 0.05, 0.2, z, DARK, bev=0.0)
        for i in range(10):                     # red brick between them, one and two to a row
            b0, b1 = 0.27 + i * 0.157, 0.27 + (i + 1) * 0.157 - 0.02
            for a, b in ([(1.72, 2.0)] if i % 2 else [(1.72, 1.85), (1.87, 2.0)]):
                span(a, b, FRONT + 0.03 + R.uniform(-0.02, 0.03), FRONT + 0.4, b0, b1, pick(BRICK), bev=0.02)
        span(1.3, 2.68, FRONT - 0.3, BACK + 0.16, z, SPRING, pick(TRIM), bev=0.06)         # impost
        run = lambda a, b, z0, z1, **k: courses(m, *((a, b) if s > 0 else (-b, -a)), FRONT, BACK, z0, z1, **k)
        run(2.45, 4.1, 0, 4.0)
        run(5.0, 6.7, 0, 3.4, miss=0.3)
        run(6.7, 7.75, 0, 2.3, miss=0.4)
        run(7.75, 8.7, 0, 1.15, miss=0.5)
        span(2.52, 4.0, FRONT - 0.16, BACK + 0.14, 4.0, 4.3, pick(TRIM), bev=0.06)         # coping
        span(2.75, 3.35, FRONT - 0.08, BACK + 0.08, 4.3, 4.78, pick(PLUM), bev=0.06)       # a tooth of the parapet
        span(5.72, 6.66, FRONT - 0.18, FRONT + 0.3, 1.5, 1.78, pick(TRIM), bev=0.05)       # ledge
        m.add(lathe([(0.27, 0), (0.27, 0.14), (0.2, 0.22), (0.185, 1.2), (0.215, 1.24), (0.215, 1.34), (0.185, 1.38), (0.175, 2.75), (0.25, 2.85), (0.28, 3.05), (0.28, 3.2)], 12),
              pick(TRIM), T((s * 5.62, FRONT - 0.1, 0)), 0.9)
        diamond(m, s * 6.24, FRONT - 0.05, 2.5, 0.36)
        diamond(m, s * 3.27, FRONT - 0.05, 1.05, 0.33)
        pillar(m, s * 4.55, 1.0 if s < 0 else 0.94)
        gate_leaf(m, s)
    # the wall over the arch: mortar cut to the arch, then blocks where they fit round it
    bm = bmesh.new()
    arc = [(2.1 * math.cos(math.pi * i / 16), SPRING + 2.1 * math.sin(math.pi * i / 16)) for i in range(17)]
    edge = [(2.5, SPRING)] + arc + [(-2.5, SPRING), (-2.5, 3.95), (2.5, 3.95)]
    # as strips, so the hollow outline can't be filled wrongly
    for (x0, z0), (x1, z1) in zip(arc, arc[1:]):
        if min(z0, z1) < 3.95:
            for y, o in ((FRONT + 0.06, 1), (BACK - 0.06, -1)):
                q = [bm.verts.new(p) for p in ((x0, y, z0), (x0 * 1.0, y, 3.95), (x1, y, 3.95), (x1, y, z1))]
                f = bm.faces.new(q)
                f.normal_update()
                if f.normal.y * o > 0:
                    f.normal_flip()
    m.add(bm, DARK, grain=0.6)
    for s in (-1, 1):
        for a, b, z0, z1 in ((2.02, 2.46, 3.45, 3.98), (2.3, 2.5, 2.9, 3.42)):
            box(m, min(s * a, s * b), max(s * a, s * b), FRONT, BACK, z0, z1, pick(PLUM))


def passage(m):
    """The stair and the vault over it, going down into the dark, and its stone roof as seen from outside."""
    for i in range(16):
        y = STAIR0 + STEP * i
        z = -DROP * (i + 1)
        box(m, -INNER - 0.05, INNER + 0.05, y, y + STEP + 0.05, z - 0.3, z, pick(SLATE), 0.035)
    for i in range(SEGS):
        y0, y1 = BACK + SEG * i, BACK + SEG * (i + 1)
        cz = SPRING - 0.1 - SEG * DROP / STEP * i
        ring(m, cz, INNER, INNER + 0.32, y0 + 0.01, y1 - 0.01, 9, PLUM, bev=0.03)
        if i:                                   # the step from the higher vault to this one, walled up
            for k in range(12):
                a, b = math.pi * k / 12, math.pi * (k + 1) / 12
                c = [(r * math.cos(t), y, cz + r * math.sin(t)) for y in (y0 - 0.02, y0 + 0.1) for r, t in ((INNER + 0.2, a), (INNER + 1.05, a), (INNER + 1.05, b), (INNER + 0.2, b))]
                m.add(hexa(c, 0), pick(PLUM), grain=0.9)
        low = -DROP * ((y1 - STAIR0) / STEP) - 0.4
        for s in (-1, 1):                       # the walls the vault stands on
            x0, x1 = (INNER, INNER + 0.45) if s > 0 else (-INNER - 0.45, -INNER)
            courses(m, x0, x1, y0, y1, low, cz, high=0.62, long=SEG)
            if cz + 0.5 > 0.1:                  # outside: blocks up to the eaves
                a, b = (INNER + 0.4, INNER + 1.0) if s > 0 else (-INNER - 1.0, -INNER - 0.4)
                courses(m, a, b, y0, y1, -0.1, max(0.25, cz + 0.55), high=0.55, long=0.9)
        eave, ridge = cz + 0.5, cz + INNER + 0.72
        if ridge > 0.2:
            for s in (-1, 1):                   # two great roof slabs leaning on a ridge stone
                p = [(s * 2.62, eave), (s * 0.1, ridge), (s * 0.1, ridge - 0.34), (s * 2.62, eave - 0.3)]
                c = [(x, y, z) for y in (y0 - 0.12, y1 + 0.02) for x, z in p]
                chipped(m, hexa(c, 0.05), pick(SLATE), grain=1.0)
            box(m, -0.3, 0.3, y0 - 0.16, y1 + 0.04, ridge - 0.12, ridge + 0.16, pick(TRIM), 0.05)
    end = BACK + SEG * SEGS
    m.add(block(2 * INNER + 0.9, 0.1, 6.0, 0), VOID, T((0, end + 0.02, -2.6)), 0)
    courses(m, -2.4, 2.4, end + 0.1, end + 0.6, -0.1, 0.55, high=0.6)
    # a stone kerb over the edge of the cut in the ground
    for s in (-1, 1):
        a, b = sorted((s * (INNER + 0.35), s * 3.1))       # dark under its joints
        m.add(block(b - a, 8.3, 0.06, 0), VOID, T(((a + b) / 2, 3.0, -0.38)), 0)
        y = -1.15
        while y < 7.1:
            d = min(R.uniform(0.9, 1.5), 7.2 - y)
            a, b = sorted((s * (INNER + 0.3), s * 3.2))
            box(m, a, b, y + 0.01, y + d - 0.01, -0.35, 0.1, pick(SLATE), 0.04)
            y += d
            if y > 7.0:
                break
    box(m, -1.8, 0, end + 0.3, 7.2, -0.35, 0.1, pick(SLATE), 0.04)
    box(m, 0, 1.8, end + 0.3, 7.2, -0.35, 0.1, pick(SLATE), 0.04)


def post(m, x, y, whole, skulls=True):
    """A square column standing free in the court, a row of skulls cut into its foot, or plain stones there."""
    box(m, x - 0.8, x + 0.8, y - 0.8, y + 0.8, 0, 0.32, pick(PLUM), 0.07)
    box(m, x - 0.62, x + 0.62, y - 0.62, y + 0.62, 0.3, 0.78, pick(PLUM), 0.05)
    for f in range(4):
        face = T((x, y, 0.54)) @ RZ(f * math.pi / 2)
        m.add(block(0.98, 0.03, 0.34, 0), "#30283a", face @ T((0, -0.63, 0)), 0.5)
        for i in range(3):
            at = face @ T(((i - 1) * 0.31, -0.585, 0.01))
            if skulls:
                skull(m, at @ S(1.75), pick(TRIM), 200)
            else:
                stud(m, at, 0.24)
    box(m, x - 0.74, x + 0.74, y - 0.74, y + 0.74, 0.78, 1.04, pick(TRIM), 0.07)
    z = 1.04
    for i, h in enumerate((0.72, 0.66, 0.7) if whole else (0.72, 0.6)):
        w = 0.5 - 0.015 * i
        box(m, x - w, x + w, y - w, y + w, z + 0.01, z + h - 0.01, pick(PLUM), 0.06, 0.02)
        z += h
    if whole:
        box(m, x - 0.72, x + 0.72, y - 0.72, y + 0.72, z, z + 0.36, pick(TRIM), 0.08)
        if skulls:
            head(m, x + 0.05, z + 0.36 + 0.17, y - 0.1, 2.4, 0.25)
    else:                                       # snapped off: the rest lies beside it
        c = [(x - 0.45, y - 0.45, z), (x + 0.45, y - 0.45, z), (x + 0.45, y + 0.45, z), (x - 0.45, y + 0.45, z),
             (x - 0.4, y - 0.42, z + 0.5), (x + 0.38, y - 0.4, z + 0.12), (x + 0.4, y + 0.4, z + 0.2), (x - 0.36, y + 0.4, z + 0.42)]
        chipped(m, hexa(c, 0.05), pick(PLUM), grain=0.9)


def rubble(m):
    for s in (-1, 1):
        for x, y, r in ((8.9, -2.5, 0.42), (9.3, -1.5, 0.32), (8.2, -2.95, 0.26), (7.3, -2.75, 0.2)):
            m.add(stone(r, 2), pick(PLUM), T((s * x, y, r * 0.35)) @ RZ(R.uniform(0, 6)), 1.0)
    m.add(block(1.0, 0.95, 0.9, 0.08, 1, 0.02), pick(PLUM), T((6.05, -7.9, 0.36)) @ RZ(0.5) @ RX(0.2), 1.0)


def court(m):
    """A round of worn slabs before the door and the way from it to the arch, all but level with the ground."""
    cx, cy, top = 0.0, -6.1, 0.05
    for r0, r1, n, cols in ((0.0, 0.7, 1, TRIM), (0.74, 1.45, 8, SLATE), (1.49, 2.35, 13, TRIM), (2.39, 2.75, 20, PLUM)):
        turn = R.uniform(0, 1)
        for i in range(n):
            if n == 1:
                m.add(lathe([(r1, -0.1), (r1, top - 0.02), (r1 - 0.03, top + 0.01), (0, top + 0.01)], 14), pick(cols), T((cx, cy, 0)), 1.0)
                continue
            g = 0.02 / r0
            a, b = turn + math.tau * i / n + g, turn + math.tau * (i + 1) / n - g
            mid = (a + b) / 2
            bm = bmesh.new()
            k = max(1, round((b - a) * r1 / 0.35))
            arc = [a + (b - a) * j / k for j in range(k + 1)]
            pts = [(r1 * math.cos(t), r1 * math.sin(t)) for t in arc] + [(r0 * math.cos(t), r0 * math.sin(t)) for t in arc[::-1]]
            f = bm.faces.new([bm.verts.new((cx + p, cy + q, top + R.uniform(-0.012, 0.012))) for p, q in pts])
            f.normal_update()
            if f.normal.z < 0:
                f.normal_flip()
            up = bmesh.ops.inset_region(bm, faces=[f], thickness=0.03, depth=0.02)
            m.add(bm, pick(cols), grain=1.0)
    y = -3.4
    while y < STAIR0 - 0.05:
        d = min(R.uniform(0.55, 0.8), STAIR0 - y)
        w = 1.9 if y < FRONT - 0.4 else INNER + 0.02
        s = R.uniform(-0.6, 0.6)
        box(m, -w, s - 0.012, y + 0.012, y + d - 0.012, -0.3, 0.06, pick(SLATE), 0.03, 0.006)
        box(m, s + 0.012, w, y + 0.012, y + d - 0.012, -0.3, 0.06, pick(SLATE), 0.03, 0.006)
        y += d


def light(m):
    """The painter's light over the whole: pale rosy tops, cool blue feet, and the stair fading to black."""
    cool, warm = lin("#5f7486"), lin("#b48f9f")
    for i, p in enumerate(m.v):
        r, g, b, a = m.c[i]
        t = max(0.0, min(1.0, p.z / 5.5))
        c = [r, g, b]
        grey = sum(c) / 3
        if b > r * 0.72:                        # stone, not bone or rust
            low = 0.38 * (1 - t) ** 2
            c = [x + (grey * 1.0 * y / 0.17 - x) * low for x, y in zip(c, cool)]
            c = [x + (grey * y / 0.34 - x) * 0.3 * t for x, y in zip(c, warm)]
        elif g > 0.2:                           # bone, warmed
            c = [r * 1.12, g * 0.96, b * 0.86]
        k = 0.86 + 0.3 * t
        roof = SPRING - 0.1 - DROP / STEP * (p.y - BACK) + INNER + 0.12
        if p.y > BACK - 0.05 and abs(p.x) < INNER + 0.14 and p.z < roof:
            k = max(0.0, 0.9 * (1 - (p.y - BACK) / 5.6)) ** 1.4
        if b > r * 0.72:                        # less grain on the stone: broad and smooth, as in the picture
            a *= 0.45
        m.c[i] = [max(0.0, x) * k for x in c] + [a]


if __name__ == "__main__":
    out = next((a for a in sys.argv[1:] if a.endswith(".glb")), OUT)
    m = Model("entrance", 0.6, ground=False, moss=0.35)
    facade(m)
    SMOOTH[0] = 1
    passage(m)
    SMOOTH[0] = 2
    post(m, -4.5, -7.4, True)
    post(m, 4.5, -7.4, False)
    rubble(m)
    light(m)
    m.done()
    m = Model("court", 0.3, ground=False)
    court(m)
    light(m)
    m.done()
    os.makedirs(os.path.dirname(out), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=out, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
    for o in bpy.context.scene.objects:
        o.data.calc_loop_triangles()
        print("%-10s %6d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
