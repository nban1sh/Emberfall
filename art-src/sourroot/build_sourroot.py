"""Everything that makes Sourroot Camp (crypt floor 7) somewhere goblins live: patched huts with a light on inside,
Rikket's stall, the stew pot, seats, rugs, lanterns, the sourroot rack and garden, Cogg's bench and the gate. Made here
from scratch with the same brushes as ../crypt-decor/build_decor.py. dress_camp.py puts the pieces where they stand.

    pip install bpy              (Blender as a Python module, 5.x)
    python build_sourroot.py     writes ../../assets/crypt/decor/sourroot.glb

Goblins are about 1.2 m tall, so seats, counters and doorways are low. Fronts look down -y here, which is +z in the
game. Lights are not in the models: dress_camp.py lists them.
"""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-decor"))
import bpy, bmesh
from mathutils import Vector, noise
from shapes import *
from furnishings import beam, hoop, plank

OUT = os.path.join(HERE, "..", "..", "assets", "crypt", "decor", "sourroot.glb")
PI = math.pi
CLOTHS = ["#a07238", "#80482f", "#5f6638", "#6c4650", "#4c665f", "#a89068", "#8a5832"]     # the clan's patches
HIDES = ["#8a6a48", "#745638", "#96794a", "#6b4e34"]
STITCH, ROPE, LAMP, ROOT = "#cdb27c", "#96794a", "#ffb24e", "#9a7448"


def cloth(m, col, bm, mat=Matrix(), **k):
    m.add(bm, col, mat, 0.45, kind="cloth", **k)


def sheet(pts, thick=0.02):
    """A cloth through a grid of points."""
    bm = bmesh.new()
    g = [[bm.verts.new(p) for p in row] for row in pts]
    for a, b in zip(g, g[1:]):
        for i in range(len(a) - 1):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if thick:
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=thick)
    elif sum((f.normal.dot(f.calc_center_median() - Vector((0, 0, 0.4))) for f in bm.faces)) < 0:
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])       # one skin, facing out
    return bm


def cushion(m, p, r, col, h=0.13, sq=False):
    prof = [(r * 0.55, 0), (r * 0.95, h * 0.25), (r, h * 0.5), (r * 0.9, h * 0.8), (r * 0.5, h), (0.02, h * 0.88)]
    bm = lathe(prof, 14 if not sq else 12, 0.12)
    cloth(m, col, bm, T(p) @ RZ(R.uniform(0, 6)))


def lantern(m, p, s=1.0, col=LAMP):
    """A little cage of iron round a flame, hung by its ring from p."""
    M = T(p) @ S(s)
    m.add(tube([(0.0, 0, 0), (0.05, 0, -0.04), (0.05, 0, -0.08)], 0.008, 4), IRON, M, 0.2)
    m.add(lathe([(0.01, -0.06), (0.05, -0.1), (0.115, -0.14), (0.115, -0.16)], 8), RUST, M, 0.3)
    m.add(lathe([(0.115, -0.37), (0.115, -0.4), (0.07, -0.42)], 8), RUST, M, 0.3)
    m.add(lathe([(0.05, -0.37), (0.088, -0.33), (0.095, -0.26), (0.075, -0.18), (0.04, -0.15)], 8), col, M, 0, True)
    for i in range(4):
        a = TAU * i / 4 + 0.4
        x, y = math.cos(a) * 0.108, math.sin(a) * 0.108
        m.add(tube([(x, y, -0.15), (x * 1.08, y * 1.08, -0.27), (x, y, -0.38)], 0.008, 4), IRON, M, 0.2)


def root(m, a, L, r, col=ROOT):
    """One twisted sourroot, hanging from a."""
    a = Vector(a)
    w = R.uniform(0, 6)
    pts = [a + Vector((math.sin(w + t * 5) * 0.035, math.cos(w + t * 4) * 0.03, -L * t)) for t in (0, 0.25, 0.5, 0.75, 1)]
    m.add(tube(pts, [r * 0.7, r, r * 0.85, r * 0.5, 0.003], 6), col, grain=0.7, kind="wood")
    if L > 0.2:
        q = pts[2]
        m.add(tube([q, q + Vector((R.uniform(-0.09, 0.09), R.uniform(-0.06, 0.06), -L * 0.35))], [r * 0.45, 0.003], 4), col, grain=0.7, kind="wood")


def bottle(m, p, col, h=0.2, lit=False):
    m.add(lathe([(0.03, 0), (0.05, 0.02), (0.052, h * 0.5), (0.02, h * 0.72), (0.02, h * 0.92), (0.026, h * 0.95)], 7), col, T(p), 0.1, lit, kind="plain")
    m.add(rod(0.018, 0.04, 6), WOOD, T(Vector(p) + Vector((0, 0, h * 0.93))), 0.3)


def mug(m, p):
    m.add(lathe([(0.045, 0), (0.05, 0.02), (0.048, 0.1), (0.038, 0.1), (0.036, 0.07), (0, 0.07)], 9), R.choice(["#7f644a", "#685341"]), T(p), 0.5)
    hoop(m, 0.051, 0.014, 0.005, T(Vector(p) + Vector((0, 0, 0.03))), RUST, 9)


def bowl(m, p, food="#a8683f"):
    m.add(lathe([(0.04, 0), (0.085, 0.03), (0.1, 0.07), (0.088, 0.07), (0, 0.05)], 10), "#7f644a", T(p), 0.5)
    m.add(lathe([(0.082, 0.056), (0, 0.062)], 10), food, T(p), 0.2, kind="plain")


# ---------------- homes ----------------
def hut(name, cloths, rad=1.18, high=1.75, lean=0.1):
    """A burrow above ground: bent ribs, a dome of patches, a round doorway with the light on inside, a crooked flue."""
    m = Model(name, 0.5)
    seg, rows = 18, 7
    door = 0.5                                     # half the doorway's width in radians, at the front (-y)

    def at(a, t, k=1.0):
        r = rad * k * math.cos(t * PI / 2) ** 0.62
        sag = 1 + 0.035 * math.sin(a * 9 + t * 3)
        return Vector((math.cos(a) * r * sag + lean * t, math.sin(a) * r * sag, high * k * math.sin(t * PI / 2)))
    for i in range(seg):                           # patches, each a bit over the next
        for j in range(rows):
            a0, a1 = -PI / 2 + TAU * i / seg, -PI / 2 + TAU * (i + 1) / seg
            t0, t1 = j / rows, (j + 1) / rows
            off = abs((((a0 + a1) / 2 + PI / 2 + PI) % TAU) - PI)
            if off < door and t1 < 0.62:
                continue
            if (i + j * 2) % 3 == 0 and j < rows - 2:
                col = cloths[(i * 5 + j * 3) % len(cloths)]
            else:
                col = HIDES[(i // 2 + j) % len(HIDES)]
            k = 1 + 0.012 * ((i + j) % 3)
            e = 0.02
            pts = [[at(a0 - e + (a1 - a0 + 2 * e) * u / 2, min(1, t0 - 0.02 + (t1 - t0 + 0.03) * v / 2), k) for u in range(3)] for v in range(3)]
            cloth(m, col, sheet(pts, 0), vary=0.12)
    for i in range(7):                             # the ribs show through
        a = -PI / 2 + door * 1.12 + (TAU - door * 2.24) * i / 6
        m.add(tube([at(a, t, 1.035) for t in (0, 0.2, 0.4, 0.6, 0.8, 0.97)], [0.045, 0.04, 0.036, 0.034, 0.03, 0.025], 6), DARKWOOD, grain=0.6)
    for t in (0.3, 0.62):                          # and the rope that ties them
        n = 26
        m.add(tube([at(-PI / 2 + door * 1.05 + (TAU - door * 2.1) * i / n, t, 1.05) for i in range(n + 1)], 0.016, 5), ROPE, grain=0.4)
    # doorway: a round frame of bent roots, darkness lit amber, a curtain pulled aside
    fy, w, h = -rad * 0.93, 0.46, 1.08
    arc = [(-w, 0.0)] + [(-w * math.cos(PI * i / 10), 0.5 + (h - 0.5) * math.sin(PI * i / 10)) for i in range(11)] + [(w, 0.0)]
    m.add(tube([(x, fy + 0.06 * (z / h), z) for x, z in arc], [0.08] + [0.07] * 11 + [0.08], 7), "#5a4633", grain=0.8)
    for s in (-1, 1):                              # cheeks between the frame and the dome
        cloth(m, HIDES[1], sheet([[(s * w, fy + 0.05, z), (s * (w + 0.14), fy + 0.16, z), (s * (w + 0.26), fy + 0.34, z)] for z in (0, 0.3, 0.6, 0.85)]))
    cloth(m, HIDES[0], sheet([[(x, fy + y, h - 0.05 + z - abs(x) * 0.42) for x in (-0.5, -0.25, 0, 0.25, 0.5)] for y, z in ((0.0, 0.0), (0.28, 0.12), (0.62, 0.2))]))
    bm = bmesh.new()
    mid = bm.verts.new((0, fy + 0.4, 0.4))
    ring = [[bm.verts.new((x * k * 0.98, fy + 0.4, 0.4 + (z * 0.98 + 0.01 - 0.4) * k)) for x, z in arc] for k in (0.55, 1)]
    for i in range(len(arc)):
        j = (i + 1) % len(arc)
        bm.faces.new((mid, ring[0][j], ring[0][i]))
        bm.faces.new((ring[0][i], ring[0][j], ring[1][j], ring[1][i]))

    def inside(co, base):                          # brightest low down, where the lamp stands
        k = max(0.1, 1 - math.hypot(co.x * 1.5, co.z - 0.4) / 0.72)
        return [c * k for c in base]
    m.add(bm, "#ff8426", glow=True, paint=inside)
    cloth(m, cloths[0], sheet([[(-w + 0.02 + u * 0.05 + 0.03 * math.sin(u * 2.2), fy + 0.02 + 0.045 * math.cos(u * 2.4 + z), z) for u in range(6)] for z in (0.06, 0.35, 0.65, 0.92)], 0.015))
    m.add(tube([(-w - 0.02, fy - 0.03, 0.55), (-w + 0.15, fy - 0.07, 0.5), (-w + 0.3, fy + 0.0, 0.56)], 0.016, 5), ROPE, grain=0.3)
    # flue, hat askew
    top = at(1.2, 0.72)
    m.add(tube([top - Vector((0, 0, 0.15)), top + Vector((0.02, 0.02, 0.2)), top + Vector((0.12, 0.05, 0.38)), top + Vector((0.12, 0.05, 0.58))], [0.085, 0.085, 0.08, 0.08], 9), RUST, grain=0.6)
    m.add(lathe([(0.17, 0), (0.02, 0.12)], 9), IRON, T(top + Vector((0.13, 0.05, 0.63))) @ RX(0.15), 0.5)
    for x, z in ((-0.68, 0.12), (0.62, 0.1), (0.8, 0.09)):
        m.add(stone(z, 1), R.choice(STONE), T((x, -rad * 0.92 + abs(x) * 0.25, z * 0.4)) @ spin(), 1.0)
    m.done()


def nest():
    m = Model("gob_nest", 0.3)                     # cushions and quilts to sprawl on
    cushion(m, (0, 0.05, 0), 0.72, HIDES[0], 0.16)
    for p, r, c in (((-0.36, 0.3, 0.1), 0.34, 1), ((0.32, 0.34, 0.1), 0.36, 4), ((0.0, 0.46, 0.17), 0.3, 0), ((0.5, -0.12, 0.05), 0.25, 3)):
        cushion(m, p, r, CLOTHS[c], 0.18)
    quilt(m, T((-0.3, -0.28, 0.13)) @ RZ(0.5), 0.62, 0.5)
    m.done()


def quilt(m, mat, w, d, n=4):
    for i in range(n):
        for j in range(3):
            x0, y0 = (i / n - 0.5) * w, (j / 3 - 0.5) * d
            pts = [[(x0 + u * w / n / 2, y0 + v * d / 3 / 2, 0.02 + 0.03 * noise.noise(Vector((x0 + u * w / n / 2, y0 + v * d / 6, 1)) * 5)) for u in range(3)] for v in range(3)]
            cloth(m, CLOTHS[(i * 2 + j * 3) % 7], sheet(pts, 0.018), mat, vary=0.1)


# ---------------- round the fire ----------------
def fireside():
    m = Model("gob_pot", 0.4)                      # stands over the campfire: three legs, a chain, the stew
    for i in range(3):
        a = TAU * i / 3 + 0.5
        m.add(tube([(math.cos(a) * 0.85, math.sin(a) * 0.85, 0), (math.cos(a) * 0.42, math.sin(a) * 0.42, 0.88), (-math.cos(a) * 0.06, -math.sin(a) * 0.06, 1.8)], [0.04, 0.036, 0.03], 7), DARKWOOD, grain=0.7)
    m.add(tube([(0, 0, 1.52), (0.07, 0.02, 1.6), (0.0, 0.07, 1.66), (-0.06, -0.02, 1.6), (0, 0, 1.52)], 0.022, 5), ROPE, grain=0.3)
    m.add(tube([(0, 0, 1.6), (0, 0, 1.2)], 0.014, 5), IRON, grain=0.3)
    m.add(lathe([(0.12, 0.58), (0.26, 0.61), (0.36, 0.72), (0.385, 0.86), (0.35, 0.98), (0.37, 1.02), (0.39, 1.04), (0.35, 1.05), (0.33, 0.98)], 18), "#4a4947", grain=0.6, kind="iron")
    m.add(lathe([(0.34, 0.975), (0.2, 0.985), (0, 0.98)], 14), "#a86a2c", grain=0.2, kind="plain")
    for i in range(9):
        p = on_floor(0.26, 0.98)
        m.add(stone(R.uniform(0.025, 0.05), 1, 0.6, 3), R.choice(["#c98a3c", "#8a9a4a", "#b0522c", "#d8b878"]), T(p), 0.1, kind="plain")
    m.add(tube([(-0.37, 0, 0.98), (-0.3, 0, 1.12), (0, 0, 1.22), (0.3, 0, 1.12), (0.37, 0, 0.98)], 0.014, 5), IRON, grain=0.3)
    m.done()

    m = Model("gob_log", 0.35)                     # half a log on two stumps, 0.34 m to the seat, a hide thrown over
    bm = lathe([(0.16, -0.78), (0.19, -0.74), (0.18, 0), (0.19, 0.74), (0.16, 0.78)], 12, 0.12)
    for v in bm.verts:
        v.co.x = min(v.co.x, 0.05)
    m.add(bm, "#70543b", T((0, 0, 0.26)) @ RY(-PI / 2), 0.9, along=2)
    for x in (-0.5, 0.5):
        m.add(lathe([(0.12, 0), (0.13, 0.12), (0.11, 0.2)], 8, 0.15), DARKWOOD, T((x, 0, 0)), 0.7)
    cloth(m, HIDES[0], sheet([[(x, y, z) for x in (-0.32, -0.1, 0.12, 0.34)] for y, z in ((-0.24, 0.1), (-0.2, 0.27), (-0.1, 0.34), (0.1, 0.345), (0.2, 0.28), (0.23, 0.14))]))
    m.done()

    m = Model("gob_chair", 0.4)                    # Vosk's: roots grown and bent into an armchair, seat at 0.36 m
    for s in (-1, 1):
        m.add(tube([(s * 0.36, -0.3, 0), (s * 0.34, -0.31, 0.32), (s * 0.4, -0.26, 0.58), (s * 0.42, 0.02, 0.62), (s * 0.38, 0.26, 0.6)], [0.06, 0.05, 0.05, 0.045, 0.04], 7), "#5a4633", grain=0.9)
        m.add(tube([(s * 0.36, 0.3, 0), (s * 0.35, 0.28, 0.5), (s * 0.33, 0.36, 0.95), (s * 0.16, 0.42, 1.28), (s * 0.02, 0.43, 1.32)], [0.065, 0.06, 0.05, 0.045, 0.04], 7), "#5a4633", grain=0.9)
        m.add(tube([(s * 0.13, 0.28, 0.35), (s * 0.12, 0.36, 0.8), (s * 0.2, 0.42, 1.22)], 0.026, 6), WOOD, grain=0.8)
        m.add(tube([(s * 0.16, 0.42, 1.27), (s * 0.3, 0.42, 1.42), (s * 0.27, 0.4, 1.56)], [0.03, 0.02, 0.004], 6), "#5a4633", grain=0.8)
    m.add(block(0.7, 0.62, 0.07, 0.02, 2, 0.01), WOOD, T((0, 0, 0.29)), 0.7)
    cushion(m, (0, -0.02, 0.31), 0.31, CLOTHS[3], 0.1)
    cloth(m, CLOTHS[0], sheet([[(x, 0.33 + z * 0.07 - 0.03 * math.cos(x * 5), z) for x in (-0.24, -0.08, 0.08, 0.24)] for z in (0.4, 0.65, 0.9, 1.12)]))
    lantern(m, (0.3, 0.38, 1.44), 0.62)
    m.done()

    m = Model("gob_rug", 0.05, False)              # a braided round rug, 3.9 m across
    rs = [0, 0.32, 0.62, 0.92, 1.2, 1.48, 1.72, 1.95]
    for i, (a, b) in enumerate(zip(rs, rs[1:])):
        bm = lathe([(b, 0.012), (b - 0.02, 0.028), ((a + b) / 2, 0.036), (a + 0.012, 0.028), (a, 0.012)] if a else [(b, 0.012), (b - 0.02, 0.028), (0, 0.034)], 36, 0.02)
        cloth(m, [CLOTHS[1], HIDES[2], CLOTHS[0], HIDES[1], CLOTHS[2], HIDES[2], CLOTHS[1]][i], bm, vary=0.03)
    for i in range(48):
        a = TAU * i / 48
        m.add(block(0.012, 0.11, 0.008, 0), STITCH, RZ(a) @ T((0, -1.99, 0.014)) @ RZ(R.uniform(-0.2, 0.2)), 0.2, kind="cloth")
    m.done()

    m = Model("gob_mat", 0.05, False)              # a stitched hide by a door
    n = 22
    out = [(math.cos(TAU * i / n) * 0.75 * (1 + 0.13 * math.sin(i * 2.3)), math.sin(TAU * i / n) * 0.5 * (1 + 0.16 * math.cos(i * 1.7))) for i in range(n)]
    bm = bmesh.new()
    c = bm.verts.new((0, 0, 0.034))
    ring = [bm.verts.new((x, y, 0.012)) for x, y in out]
    for i in range(n):
        bm.faces.new((c, ring[i], ring[(i + 1) % n]))
    cloth(m, "#54402c", bm)
    for x, y, k in ((-0.25, 0.08, 1), (0.22, -0.1, 4), (0.12, 0.18, 0)):
        cloth(m, CLOTHS[k], block(0.24, 0.2, 0.014, 0.004), T((x, y, 0.033)) @ RZ(R.uniform(-0.5, 0.5)))
    m.done()

    m = Model("gob_table", 0.35)                   # a stump with a round top, supper on it, stools
    m.add(lathe([(0.24, 0), (0.2, 0.12), (0.18, 0.36)], 10, 0.14), DARKWOOD, grain=0.8)
    m.add(lathe([(0.55, 0.37), (0.57, 0.4), (0.55, 0.44), (0, 0.445)], 18, 0.04), "#7f644a", grain=0.8)
    for i in range(3):
        a = TAU * i / 3 + 0.4
        bowl(m, (math.cos(a) * 0.34, math.sin(a) * 0.34, 0.44), ["#a86a2c", "#8a6a2c", "#b0522c"][i])
        mug(m, (math.cos(a + 0.55) * 0.38, math.sin(a + 0.55) * 0.38, 0.44))
        q = (math.cos(a) * 0.92, math.sin(a) * 0.92, 0)
        m.add(lathe([(0.17, 0), (0.15, 0.1), (0.17, 0.26), (0.0, 0.27)], 10, 0.1), WOOD, T(q), 0.8)
        cushion(m, (q[0], q[1], 0.25), 0.18, CLOTHS[(i * 2 + 1) % 7], 0.07)
    candle(m, (0.02, 0.0, 0.445), 0.14, 0.03)
    candle(m, (-0.08, 0.07, 0.445), 0.08, 0.026)
    m.done()

    m = Model("gob_wood", 0.35)                    # firewood, stacked
    for r in range(4):
        for i in range(5 - r):
            m.add(lathe([(0.085, -0.42), (0.09, 0), (0.085, 0.42)], 8, 0.15), R.choice([WOOD, "#5e4735", "#7f644a"]), T(((i - (4 - r) / 2) * 0.185, R.uniform(-0.04, 0.04), 0.09 + r * 0.155)) @ RX(PI / 2), 0.8, vary=0.15)
    for x in (-0.5, 0.5):
        beam(m, (x, 0.25, 0), (x * 1.06, 0.25, 0.75), 0.06)
        beam(m, (x, -0.25, 0), (x * 1.06, -0.25, 0.75), 0.06)
    m.done()

    m = Model("gob_toy", 0.2)                      # a wooden boar on rollers, and a ball of rags
    m.add(lathe([(0.03, -0.19), (0.09, -0.14), (0.11, 0), (0.09, 0.12), (0.055, 0.2), (0.04, 0.22)], 9), "#7f644a", T((0, 0, 0.18)) @ RX(PI / 2), 0.7)
    for s in (-1, 1):
        m.add(tube([(s * 0.03, -0.18, 0.15), (s * 0.06, -0.24, 0.18), (s * 0.055, -0.25, 0.23)], [0.012, 0.01, 0.002], 5), BONE, grain=0.3)
        for y in (-0.1, 0.11):
            m.add(lathe([(0.062, -0.015), (0.065, 0), (0.062, 0.015)], 10), RUST, T((s * 0.1, y, 0.063)) @ RY(PI / 2), 0.4)
    m.add(tube([(0, -0.2, 0.2), (0.1, -0.45, 0.03), (0.02, -0.7, 0.015)], 0.007, 4), ROPE, grain=0.2)
    cushion(m, (0.42, 0.1, 0), 0.12, CLOTHS[1], 0.22)
    m.done()


# ---------------- light ----------------
def lights():
    m = Model("gob_lamp", 0.3)                     # a crooked post with one lantern, or
    m.add(tube([(0, 0, 0), (0.03, 0, 0.7), (-0.04, 0, 1.4), (0.04, 0, 1.95), (0.24, -0.02, 2.14), (0.42, -0.02, 2.06)], [0.06, 0.05, 0.046, 0.04, 0.03, 0.014], 7), "#5a4633", grain=0.9)
    lantern(m, (0.38, -0.02, 2.06), 1.05)
    for i in range(3):
        m.add(stone(0.12, 1), R.choice(STONE), T((math.cos(i * 2.1) * 0.12, math.sin(i * 2.1) * 0.12, 0.04)) @ spin(), 1.0)
    cloth(m, CLOTHS[0], sheet([[(x + 0.04, -0.045 - 0.01 * i, z) for i, x in enumerate((-0.07, 0.0, 0.07))] for z in (1.66, 1.45, 1.25)], 0.012))
    m.done()

    m = Model("gob_string", 0.2)                   # a rope of lanterns and rags between two poles, 5 m
    for s in (-1, 1):
        m.add(tube([(s * 2.5, 0, 0), (s * 2.53, 0.02, 1.2), (s * 2.5, 0, 2.5)], [0.055, 0.045, 0.035], 7), "#5a4633", grain=0.9)
        m.add(stone(0.14, 1), STONE[0], T((s * 2.5 + 0.1, 0.05, 0.05)), 1.0)
    z = lambda x: 1.98 + 0.44 * (x / 2.5) ** 2
    m.add(tube([(x / 4, 0, z(x / 4)) for x in range(-10, 11)], 0.012, 5), ROPE, grain=0.3)
    for i, x in enumerate((-2.0, -1.0, 0.0, 1.0, 2.0)):
        lantern(m, (x, 0, z(x)), 0.72, [LAMP, "#ff8a3a", "#ffc870", "#ff9a44", LAMP][i])
    for i in range(8):
        x = -2.2 + i * 0.63 + (0.12 if i % 2 else 0)
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(v) for v in ((x - 0.09, 0, z(x) - 0.01), (x + 0.09, 0, z(x) - 0.01), (x + 0.02, 0.03, z(x) - 0.27))])
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.01)
        cloth(m, CLOTHS[(i * 3) % 7], bm)
    m.done()


# ---------------- work ----------------
def stall():
    m = Model("gob_stall", 0.45)                   # Rikket's: he stands 1.1 m behind the counter's middle
    for x in (-0.82, 0.82):
        m.add(lathe([(0.2, 0), (0.25, 0.18), (0.26, 0.35), (0.25, 0.5), (0.2, 0.68)], 12), "#70543b", T((x, 0, 0)), 0.8, along=2)
        for zz in (0.13, 0.54):
            hoop(m, 0.25, 0.045, 0.012, T((x, 0, zz)), RUST, 14)
    for i in range(3):
        plank(m, (2.25, 0.2, 0.05), T((0, (i - 1) * 0.21, 0.71)) @ RZ(R.uniform(-0.015, 0.015)), BOARDS[i], 0.006)
    cloth(m, CLOTHS[1], sheet([[(x, -0.33 - 0.02 * math.sin(x * 9), z - (0.05 if z < 0.4 and int(x * 5 + 9) % 2 else 0)) for x in [i * 0.16 - 0.88 for i in range(12)]] for z in (0.75, 0.55, 0.33)], 0.014))
    for x in (-1.15, 1.15):                        # the awning on four poles
        for y, h in ((-0.42, 1.95), (1.75, 2.3)):
            m.add(tube([(x, y, 0), (x * 1.02, y, h * 0.5), (x, y, h)], [0.045, 0.04, 0.035], 6), DARKWOOD, grain=0.7)
    for i in range(7):
        x0 = -1.33 + i * 0.38
        pts = [[(x0 + u * 0.19, y, z - 0.07 * math.sin((x0 + u * 0.19 + 1.33) * PI / 1.33) ** 2 * (1 if 0 < k < 4 else 0)) for u in range(3)] for k, (y, z) in enumerate(((-0.86, 1.62), (-0.72, 1.86), (0.1, 2.06), (1.0, 2.2), (1.86, 2.34)))]
        cloth(m, CLOTHS[0] if i % 2 else CLOTHS[5], sheet(pts, 0.018), vary=0.05)
    for z in (0.5, 0.95, 1.4):                     # shelves at his back
        plank(m, (2.1, 0.26, 0.04), T((0, 1.68, z)), BOARDS[1], 0.005)
    for i in range(14):
        z = (0.52, 0.97, 1.42)[i % 3]
        x = -0.92 + (i // 3) * 0.36 + R.uniform(-0.05, 0.05)
        if i % 5 == 4:
            m.add(lathe([(0.07, 0), (0.1, 0.08), (0.07, 0.2), (0.08, 0.23), (0, 0.22)], 9), R.choice(["#a8683f", "#b58a5a"]), T((x, 1.66, z)), 0.6)
        else:
            c = ["#c0392c", "#d8662c", "#58a04a", "#4a78b0", "#c23a4a"][i % 5]
            bottle(m, (x, 1.66, z), c, R.uniform(0.2, 0.28), i % 4 == 0)
    for x, y, c in ((-0.75, 0.08, "#c0392c"), (-0.6, -0.05, "#c23a4a"), (-0.62, 0.14, "#58a04a")):
        bottle(m, (x, y, 0.735), c, 0.2)
    m.add(block(0.3, 0.24, 0.1, 0.012), RUST, T((0.1, 0.05, 0.785)) @ RZ(0.2), 0.4)       # the strongbox, some shiny things
    for i in range(14):
        m.add(lathe([(0.022, 0), (0.022, 0.006), (0, 0.007)], 7), "#c79a3e", T((0.42 + R.uniform(-0.12, 0.12), R.uniform(-0.12, 0.12), 0.735 + 0.005 * (i % 3))), 0.2)
    skull(m, T((0.82, 0.02, 0.81)) @ RZ(0.3))
    lantern(m, (-0.98, -0.6, 1.8), 0.95)
    lantern(m, (0.98, -0.6, 1.8), 0.95)
    for x in (-0.5, -0.2, 0.15, 0.5):
        root(m, (x, 1.35, 2.2), R.uniform(0.3, 0.45), 0.035)
    m.done()


def works():
    m = Model("gob_rack", 0.35)                    # sourroot hung up to dry
    for s in (-1, 1):
        beam(m, (s * 0.95, -0.32, 0), (s * 0.95, 0.04, 1.6), 0.07)
        beam(m, (s * 0.95, 0.32, 0), (s * 0.95, -0.04, 1.6), 0.07)
    for z, y in ((1.52, 0), (0.98, -0.14), (0.98, 0.14)):
        m.add(tube([(-1.08, y, z), (0, y, z - 0.03), (1.08, y, z)], 0.026, 6), WOOD, grain=0.7)
    for z, y, n in ((1.5, 0, 9), (0.97, -0.14, 8), (0.97, 0.14, 7)):
        for i in range(n):
            x = -0.8 + 1.6 * i / (n - 1) + R.uniform(-0.03, 0.03)
            hoop(m, 0.035, 0.03, 0.006, T((x, y, z - 0.05)), ROPE, 5)
            for _ in range(1 + i % 2):
                root(m, (x + R.uniform(-0.03, 0.03), y, z - 0.02), R.uniform(0.28, 0.42), R.uniform(0.026, 0.038), R.choice([ROOT, "#8a6238", "#a8834e"]))
    m.done()

    m = Model("gob_garden", 0.35)                  # a trough of dark earth: sourroot shoots and a few lit caps
    for y in (-0.36, 0.36):
        for i in range(2):
            plank(m, (1.7, 0.07, 0.17), T((0, y, 0.1 + i * 0.18)) @ RX(R.uniform(-0.03, 0.03)), BOARDS[i], 0.006)
    for x in (-0.84, 0.84):
        plank(m, (0.07, 0.74, 0.34), T((x, 0, 0.18)), BOARDS[2], 0.006)
    m.add(rough(block(1.6, 0.66, 0.12, 0.03, 4), 0.03, 4), "#3a2a1a", T((0, 0, 0.3)), 0.9, kind="stone")
    for i in range(11):
        p = Vector((-0.68 + (i % 6) * 0.27 + R.uniform(-0.05, 0.05), -0.16 + (i // 6) * 0.32, 0.34))
        for k in range(4):
            a, L = R.uniform(0, TAU), R.uniform(0.13, 0.24)
            d = Vector((math.cos(a), math.sin(a), 0))
            m.add(tube([p, p + d * L * 0.35 + Vector((0, 0, L * 0.8)), p + d * L * 0.95 + Vector((0, 0, L * 0.75))], [0.012, 0.022, 0.003], 4), R.choice(["#7a9a42", "#94a84a", "#5f7f38"]), grain=0.3, kind="plain")
    for x, y, h in ((0.6, 0.1, 0.16), (0.72, -0.12, 0.1), (-0.76, 0.0, 0.13)):
        m.add(rod(0.016, h, 6), "#d9caa0", T((x, y, 0.34)), 0.1)
        m.add(lathe([(0.075, 0), (0.06, 0.035), (0, 0.06)], 9), "#ffb060", T((x, y, 0.33 + h)), 0, True)
    m.add(lathe([(0.07, 0), (0.1, 0.02), (0.11, 0.2), (0.095, 0.2), (0.09, 0.05), (0, 0.05)], 10), WOOD, T((1.1, -0.2, 0)), 0.7, along=2)
    m.done()

    m = Model("gob_bench", 0.45)                   # Cogg's: he works at the front, a thing with cogs half made
    for x in (-0.78, 0.78):
        for y in (-0.22, 0.24):
            beam(m, (x, y, 0), (x * 0.96, y, 0.62), 0.08)
    for i in range(3):
        plank(m, (1.9, 0.21, 0.06), T((0, (i - 1) * 0.215, 0.65)) @ RZ(R.uniform(-0.02, 0.02)), BOARDS[i], 0.007)
    plank(m, (1.7, 0.4, 0.04), T((0, 0.02, 0.2)), BOARDS[1], 0.006)
    plank(m, (1.9, 0.05, 0.75), T((0, 0.33, 1.08)), BOARDS[3], 0.006)

    def cog(mat, r, col, n=9):
        m.add(lathe([(r * 0.35, -0.018), (r, -0.018), (r, 0.018), (r * 0.35, 0.018), (r * 0.35, -0.018)], 12), col, mat, 0.4)
        for i in range(n):
            m.add(block(r * 0.3, r * 0.3, 0.034, 0), col, mat @ RZ(TAU * i / n) @ T((r * 1.08, 0, 0)), 0.4)
    cog(T((-0.55, 0.29, 1.2)) @ RX(PI / 2), 0.15, RUST)
    cog(T((-0.27, 0.29, 1.08)) @ RX(PI / 2), 0.1, "#8a6a34")
    cog(T((0.12, 0.05, 0.7)), 0.09, "#8a6a34")
    cog(T((0.55, -0.02, 0.88)) @ RX(PI / 2), 0.13, "#9c7c42")
    m.add(block(0.32, 0.24, 0.3, 0.02), "#7f644a", T((0.55, 0.12, 0.83)), 0.6)
    m.add(tube([(0.55, 0.1, 0.98), (0.55, 0.1, 1.15), (0.68, 0.06, 1.26), (0.8, 0.0, 1.2)], 0.022, 6), "#8a6a34", grain=0.3)
    m.add(block(0.16, 0.1, 0.12, 0.015), IRON, T((-0.15, -0.12, 0.74)), 0.5)               # the little anvil
    m.add(block(0.28, 0.11, 0.06, 0.012), IRON, T((-0.15, -0.12, 0.83)), 0.5)
    for i, x in enumerate((0.1, 0.25, 0.4, 0.55, 0.7)):
        m.add(tube([(x, 0.29, 1.38), (x, 0.28, 1.12)], 0.013, 5), WOOD, grain=0.5)
        m.add(block(0.09 if i % 2 else 0.05, 0.03, 0.05 if i % 2 else 0.12, 0.006), IRON, T((x, 0.28, 1.1)), 0.4)
    candle(m, (-0.78, 0.1, 0.68), 0.16)
    candle(m, (-0.68, 0.18, 0.68), 0.09)
    for i in range(8):
        m.add(block(0.05, 0.04, 0.03, 0.006), R.choice([IRON, RUST]), T((R.uniform(-0.7, 0.7), R.uniform(-0.1, 0.12), 0.24)) @ spin(), 0.4)
    m.done()

    m = Model("gob_pantry", 0.4)                   # crates stacked for a cupboard: jars, bowls, a string of roots
    for x, z, w in ((-0.36, 0.0, 0.7), (0.36, 0.0, 0.7), (-0.1, 0.5, 0.8)):
        for a, b, c, d in ((0, 0.02, w, 0.04), (0, 0.46, w, 0.04), (-w / 2 + 0.02, 0.24, 0.04, 0.44), (w / 2 - 0.02, 0.24, 0.04, 0.44)):
            m.add(block(c, 0.42, d, 0.008), R.choice(BOARDS), T((x + a, 0, z + b)), 0.6)
        m.add(block(w - 0.06, 0.03, 0.42, 0), DARKWOOD, T((x, 0.18, z + 0.24)), 0.6)
    for x, z in ((-0.55, 0.05), (-0.22, 0.05), (0.2, 0.05), (-0.35, 0.55), (0.12, 0.55), (-0.3, 1.0)):
        m.add(lathe([(0.07, 0), (0.095, 0.08), (0.07, 0.2), (0.08, 0.23), (0, 0.22)], 9), R.choice(["#a8683f", "#b58a5a", "#8f5a36"]), T((x, -0.03, z)), 0.6)
    bowl(m, (0.5, -0.03, 0.05))
    bowl(m, (-0.08, -0.03, 0.55), "#8a9a4a")
    mug(m, (0.05, -0.05, 1.0))
    candle(m, (0.18, 0.0, 1.0), 0.13)
    m.done()


def ways_in():
    m = Model("gob_gate", 0.5)                     # across the tunnel, 1.7 m to walk through, a light on either side
    for s in (-1, 1):
        for i in range(9):
            x = s * (1.12 + i * 0.3)
            h = 2.5 - 0.05 * i + R.uniform(-0.25, 0.2)
            m.add(lathe([(0.15, 0), (0.15, h * 0.5), (0.13, h - 0.28), (0.012, h)], 8, 0.1), R.choice([WOOD, "#5e4735", DARKWOOD, "#685341"]), T((x, R.uniform(-0.05, 0.05), 0)) @ RY(R.uniform(-0.04, 0.04)), 0.9, vary=0.14, along=2)
        for z in (0.6, 1.7):
            m.add(tube([(s * 0.95, -0.17, z), (s * 2.2, -0.18, z + 0.05), (s * 3.6, -0.17, z - 0.03)], 0.045, 6), DARKWOOD, grain=0.8)
        m.add(tube([(s * 0.95, -0.02, 0), (s * 0.98, -0.02, 1.4), (s * 0.82, -0.02, 2.2), (s * 0.4, -0.02, 2.62), (0, -0.02, 2.72)], [0.13, 0.11, 0.1, 0.085, 0.08], 8), "#5a4633", grain=0.9)
        m.add(tube([(s * 0.8, -0.05, 2.2), (s * 1.1, -0.4, 2.36), (s * 1.12, -0.52, 2.28)], [0.04, 0.03, 0.012], 6), "#5a4633", grain=0.8)
        lantern(m, (s * 1.12, -0.5, 2.28), 1.15)
        cloth(m, CLOTHS[0 if s < 0 else 4], sheet([[(s * (0.88 - u * 0.055), -0.06 + 0.05 * math.sin(u * 2.4 + z), z) for u in range(5)] for z in (0.12, 0.7, 1.3, 1.9)], 0.015))
        m.add(tube([(s * 0.94, -0.12, 1.05), (s * 0.76, -0.16, 0.98), (s * 0.6, -0.05, 1.04)], 0.02, 5), ROPE, grain=0.3)
    m.add(outline_board(1.15, 0.42), "#7f644a", T((0, -0.16, 2.6)), 0.7)
    sigil(m, T((0, -0.215, 2.6)), 0.17)
    for x in (-0.42, 0.42):
        root(m, (x, -0.2, 2.42), 0.35, 0.035)
    m.done()

    m = Model("gob_sign", 0.35)                    # points down the tunnel, to its right as you read it
    m.add(tube([(0, 0, 0), (0.03, 0, 0.8), (-0.02, 0, 1.75)], [0.065, 0.055, 0.045], 7), "#5a4633", grain=0.9)
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((x, 0, z)) for x, z in ((-0.42, -0.15), (0.38, -0.17), (0.62, 0.0), (0.38, 0.17), (-0.42, 0.15), (-0.36, 0.0))])
    bmesh.ops.solidify(bm, geom=[f], thickness=0.05)
    m.add(bm, "#7f644a", T((0.06, -0.08, 1.36)) @ RY(0.05), 0.7)
    sigil(m, T((-0.05, -0.145, 1.37)), 0.11)
    m.add(tube([(-0.02, 0, 1.7), (-0.2, -0.05, 1.86), (-0.32, -0.08, 1.8)], [0.03, 0.022, 0.01], 6), "#5a4633", grain=0.8)
    lantern(m, (-0.31, -0.08, 1.8), 1.0)
    for i in range(4):
        m.add(stone(0.13, 1), R.choice(STONE), T((math.cos(i * 1.7) * 0.15, math.sin(i * 1.7) * 0.15, 0.04)) @ spin(), 1.0)
    m.done()


def outline_board(w, h):
    bm = block(w, 0.07, h, 0.02, 3, 0.012)
    for v in bm.verts:
        v.co.z += 0.06 * math.cos(v.co.x * 2.6)
    return bm


def sigil(m, mat, r):
    """The clan's mark in pale paint: a root with three twists under a small sun."""
    k = dict(grain=0.2, kind="plain")
    for a in (-0.7, 0, 0.7):
        m.add(tube([(0, 0, r * 0.1), (math.sin(a) * r * 0.5, 0, -r * 0.35), (math.sin(a) * r * 0.75 + r * 0.1, 0, -r * 0.85)], [r * 0.12, r * 0.1, 0.004], 4), "#e0c888", mat, **k)
    m.add(tube([(math.cos(t) * r * 0.42, 0, r * 0.55 + math.sin(t) * r * 0.42) for t in [TAU * i / 12 for i in range(13)]], r * 0.07, 4), "#e0c888", mat, **k)


hut("gob_hut_a", [CLOTHS[0], CLOTHS[1], CLOTHS[5]])
hut("gob_hut_b", [CLOTHS[4], CLOTHS[2], CLOTHS[5]], 1.12, 1.62, -0.12)
hut("gob_hut_c", [CLOTHS[3], CLOTHS[0], CLOTHS[6]], 1.05, 1.55, 0.14)
nest()
fireside()
lights()
stall()
works()
ways_in()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    print("%-14s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
