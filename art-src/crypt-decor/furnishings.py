"""Graves, furniture, the gaol's irons and the vault's altars: the crypt's single pieces.
Fronts look down -y here, which is +z in the game."""
import math
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from shapes import *

GRAVE = ["#918674", "#80786a", "#9d917c"]
BLACK = ["#3a3533", "#2e2a29", "#46403d"]
BRONZE, LEATHER, BLOOD = "#8a6a34", "#5a3420", "#3d0f0b"
WAX, PAPER, INK = "#d9caa0", "#c9b68a", "#2b2018"
EMBER, GOLD, SIGN = "#ff6a24", "#e8b04a", "#8fc4e6"
PI = math.pi


def beam(m, a, b, w, d=None, col=DARKWOOD, wear=0.006, grain=0.5):
    """A sawn timber from a to b."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    m.add(block(w, d or w, L, min(w, d or w) * 0.16, 2 if L > 0.5 else 0, wear), col, between(a, b) @ T((0, 0, L / 2)), grain, vary=0.12)


def plank(m, size, mat, col=None, wear=0.004):
    m.add(block(*size, min(size) * 0.25, 2, wear), col or R.choice(BOARDS), mat, 0.5, vary=0.14)


def rivet(m, p, r=0.014, col=IRON, d=(0, -1, 0)):
    m.add(lathe([(r, 0), (r * 0.8, r * 0.5), (0, r * 0.75)], 6), col, between(p, Vector(p) + Vector(d)), 0.2)


def hoop(m, r, w, t, mat, col=IRON, seg=22):
    m.add(lathe([(r - t, -w / 2), (r, -w / 2), (r, w / 2), (r - t, w / 2), (r - t, -w / 2)], seg), col, mat, 0.3)


def outline_slab(pts, depth, bev=0.02, wear=0.012, cuts=1):
    """A slab of stone cut to an outline of (x, z), standing up, depth thick."""
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((x, -depth / 2, z)) for x, z in pts])
    top = bmesh.ops.extrude_face_region(bm, geom=[f])["geom"]
    for v in top:
        if isinstance(v, bmesh.types.BMVert):
            v.co.y += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    ed = [e for e in bm.edges if e.calc_face_angle(0) > 0.7]
    bmesh.ops.bevel(bm, geom=ed, offset=bev, segments=2, affect="EDGES", profile=0.6)
    return rough(bm, wear, 4)


def arch(w, h, seg=9, point=1.0):
    """Outline of a round (or, point > 1, pointed) headed stone, from the foot."""
    r = w / 2
    pts = [(-r, 0), (r, 0)]
    for i in range(seg + 1):
        a = PI * i / seg
        pts.append((r * math.cos(a), h - r * point + r * point * math.sin(a) ** (1 / point)))
    return pts


def script(m, mat, w, rows, step, col, glow=False, size=0.03, deep=0.008):
    """Rows of cut letters: short strokes standing just off a face at y = 0."""
    for i in range(rows):
        x = -w / 2
        while x < w / 2 - size * 0.5:
            k = R.random()
            z = -i * step
            if k < 0.82:
                h = size * R.uniform(0.7, 1.15)
                m.add(block(size * 0.22, deep, h, 0), col, mat @ T((x, 0, z)) @ RY(R.choice([0, 0, 0.5, -0.5])), 0.1 if glow else 0.5, glow)
                if R.random() < 0.6:
                    m.add(block(size * 0.55, deep, size * 0.2, 0), col, mat @ T((x + size * 0.2, 0, z + R.choice([-0.35, 0, 0.35]) * size)) @ RY(R.choice([0, 0.5, -0.5])), 0.1 if glow else 0.5, glow)
            x += size * R.uniform(0.75, 1.1)


def page(side, w=0.2, h=0.29):
    """One side of an open book: a curved leaf over a block of pages."""
    bm = bmesh.new()
    nx, ny = 9, 40
    g = []
    for i in range(nx + 1):
        u = i / nx
        z = 0.012 + 0.036 * math.sin(PI * min(1, u * 1.15 + 0.12)) * (1 - 0.35 * u)
        g.append([bm.verts.new((side * u * w, (j / ny - 0.5) * h, z)) for j in range(ny + 1)])
    for i in range(nx):
        for j in range(ny):
            bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
    rim = [v for v in bm.verts if len(v.link_faces) < 4]
    ret = bmesh.ops.extrude_edge_only(bm, edges=[e for e in bm.edges if e.is_boundary])["geom"]
    for v in ret:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z = 0.0
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    return bm


def book_open(m, mat, w=0.2, h=0.29):
    m.add(block(w * 2 + 0.03, h + 0.03, 0.012, 0.004), "#4a1d16", mat @ T((0, 0, 0.004)), 0.2)
    for s in (-1, 1):
        seed = R.uniform(0, 50)

        def ink(co, base, s=s, seed=seed):
            u, v = abs(co.x) / w, co.y / h + 0.5
            if co.z < 0.011:
                return [c * 0.6 for c in base]
            row = int(v * 40 + 0.5)
            old = 1 - 0.35 * max(0, abs(v - 0.5) * 2 - 0.75) * 4 * 0.5
            if 0.12 < u < 0.9 and 4 < row < 36 and row % 3 == 0 and noise.noise(Vector((co.x * 60, row * 3.1, seed))) > -0.32:
                return lin("#6b5636")
            return [c * old * (0.72 if u < 0.06 else 1) for c in base]
        m.add(page(s, w, h), PAPER, mat, 0.05, paint=ink, vary=0.02)
    m.add(tube([(0.0, h * 0.5, 0.03), (0.015, 0, 0.034), (0.02, -h * 0.5, 0.025), (0.03, -h * 0.62, -0.02), (0.02, -h * 0.75, -0.06)], 0.005, 4), "#7a1f18", mat, 0)


def book(m, mat, w=0.05, h=0.24, d=0.17, col=None):
    col = col or R.choice(["#4a1d16", "#2c3324", "#3a2a1a", "#26303a", "#55402a"])
    m.add(block(w * 0.72, d * 0.94, h * 0.93, 0), PAPER, mat @ T((0, 0.006, h / 2)), 0.05)
    for s in (-1, 1):
        m.add(block(w * 0.16, d, h, 0.002), col, mat @ T((s * w * 0.42, 0, h / 2)), 0.2)
    m.add(block(w, 0.012, h, 0.003), col, mat @ T((0, -d / 2, h / 2)), 0.2)
    for z in (0.25, 0.75):
        m.add(block(w * 1.04, 0.014, 0.012, 0), BRONZE, mat @ T((0, -d / 2 - 0.001, h * z)), 0.1)


def skeleton(m, mat):
    """Someone slumped sitting against whatever is behind them."""
    def b(a, c, r):
        bone(m, mat @ Vector(a), mat @ Vector(c), r)
    ribs(m, mat @ T((0, 0.02, 0.12)) @ RX(PI / 2 - 0.25), 7)
    skull(m, mat @ T((0.03, -0.12, 0.78)) @ RZ(0.35) @ RX(0.5))
    m.add(rough(block(0.23, 0.12, 0.1, 0.035, 2), 0.02, 8), BONE, mat @ T((0, 0.0, 0.08)), 0.35)
    for s in (-1, 1):
        b((s * 0.16, -0.06, 0.6), (s * 0.25, -0.08, 0.33), 0.018)
        b((s * 0.25, -0.09, 0.32), (s * 0.12, -0.26, 0.2), 0.014)
        b((s * 0.09, -0.04, 0.08), (s * 0.16, -0.34, 0.34), 0.023)
        b((s * 0.16, -0.35, 0.33), (s * 0.12, -0.4, 0.04), 0.018)


def manacle(m, mat, r=0.055):
    hoop(m, r, 0.045, 0.009, mat, RUST, 14)
    m.add(block(0.03, 0.03, 0.055, 0.006), IRON, mat @ T((r + 0.008, 0, 0)), 0.3)


def links(m, a, b, sag=0.0, sc=1.0, col=None):
    """A chain hanging between two points."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length * (1 + sag * 1.3)
    n = max(2, int(L / (0.105 * sc)))
    pts = [a.lerp(b, i / n) + Vector((0, 0, -sag * L * 4 * (i / n) * (1 - i / n))) for i in range(n + 1)]
    for i in range(n):
        m.add(ring_link(0.045 * sc, 0.012 * sc), col or (IRON if i % 3 else RUST), between(pts[i], pts[i + 1]) @ T((0, 0, (pts[i + 1] - pts[i]).length / 2)) @ RZ((i % 2) * PI / 2 + 0.2), 0.3)


def pebbles(m, n, rad, cols=GRAVE, big=0.09):
    for _ in range(n):
        r = R.uniform(0.03, big)
        m.add(stone(r, 1, cuts=4), R.choice(cols), T(on_floor(rad, r * 0.25)) @ spin(), 1.0)


def drips(m, p, n=3, r=0.03):
    for i in range(n):
        q = Vector(p) + on_floor(r * 2)
        m.add(lathe([(r * R.uniform(0.5, 1), 0), (r * 0.4, 0.006), (0, 0.008)], 8, 0.4), WAX, T(q), 0.05)


# ---------------- reading matter ----------------
def reading():
    m = Model("lectern", 0.4)
    m.add(block(0.62, 0.52, 0.09, 0.025, 2, 0.006), DARKWOOD, T((0, 0, 0.045)), 0.5)
    m.add(block(0.46, 0.38, 0.06, 0.02), DARKWOOD, T((0, 0, 0.115)), 0.5)
    m.add(lathe([(0.12, 0.14), (0.13, 0.17), (0.075, 0.22), (0.06, 0.3), (0.095, 0.42), (0.105, 0.5), (0.07, 0.62), (0.055, 0.7), (0.085, 0.75), (0.09, 0.79), (0.06, 0.83), (0.07, 0.94)], 14), WOOD, grain=0.45)
    for i in range(4):
        a = i * PI / 2 + PI / 4
        m.add(tube([(math.cos(a) * 0.06, math.sin(a) * 0.06, 0.34), (math.cos(a) * 0.17, math.sin(a) * 0.17, 0.24), (math.cos(a) * 0.24, math.sin(a) * 0.2, 0.14)], [0.018, 0.024, 0.03], 6), DARKWOOD, grain=0.5)
    d = T((0, 0, 0.99)) @ RX(0.5)
    for i in range(3):
        plank(m, (0.62, 0.142, 0.035), d @ T((0, (i - 1) * 0.146, 0)))
    m.add(block(0.64, 0.035, 0.075, 0.012), DARKWOOD, d @ T((0, -0.225, 0.02)), 0.5)
    for s in (-1, 1):
        m.add(block(0.03, 0.44, 0.06, 0.01), DARKWOOD, d @ T((s * 0.31, 0, 0.0)), 0.5)
    book_open(m, d @ T((0, 0.0, 0.02)))
    arm = [(0.3, 0.12, 1.05), (0.4, 0.14, 1.04), (0.42, 0.14, 1.1)]
    m.add(tube(arm, 0.012, 6), IRON, grain=0.2)
    m.add(lathe([(0.015, 0), (0.06, 0.012), (0.065, 0.028), (0, 0.016)], 12), IRON, T((0.42, 0.14, 1.1)), 0.2)
    candle(m, (0.42, 0.14, 1.115), 0.15, 0.024)
    drips(m, (0.42, 0.14, 1.12), 2, 0.018)
    m.add(tube([(-0.24, 0.13, 1.07), (-0.27, 0.2, 1.2), (-0.32, 0.23, 1.3)], [0.004, 0.022, 0.003], 5), "#b9b09a", grain=0.05)
    m.add(lathe([(0.025, 0), (0.032, 0.02), (0.02, 0.045), (0.022, 0.055), (0, 0.05)], 10), INK, T((-0.24, 0.13, 1.045)), 0.1)
    m.done()

    m = Model("tablet", 0.4)
    m.add(block(1.45, 0.75, 0.16, 0.04, 3, 0.018), "#6f685d", T((0, 0, 0.08)), 1.0)
    m.add(block(1.2, 0.55, 0.14, 0.035, 3, 0.015), "#7a7266", T((0, 0, 0.22)), 1.0)
    lean = T((0, 0, 0.27)) @ RX(-0.05)
    m.add(outline_slab(arch(0.98, 1.62), 0.22, 0.03, 0.015), "#837a6d", lean, 1.0)
    m.add(outline_slab([(x * 0.8, z * 0.86 + 0.12) for x, z in arch(0.98, 1.62)], 0.03, 0.01, 0.004), "#5a5349", lean @ T((0, -0.105, 0)), 1.0)
    hd = lean @ T((0, -0.125, 1.28)) @ RX(PI / 2)
    m.add(lathe([(0.13, 0), (0.13, 0.02), (0.105, 0.02), (0.105, 0)], 20), "#a89d8a", hd, 0.7)
    for i in range(8):
        m.add(block(0.018, 0.085, 0.014, 0), GOLD, hd @ RZ(i * PI / 4) @ T((0, 0.05, 0.008)), 0, True)
    script(m, lean @ T((0, -0.124, 1.05)), 0.62, 8, 0.095, GOLD, True, 0.05)
    for s in (-1, 1):
        candle(m, (s * 0.58, -0.22, 0.16), 0.12 + 0.05 * s, 0.03)
    pebbles(m, 9, 0.8)
    m.done()

    m = Model("carving_stone", 0.4)             # an old standing stone with a cut spiral and signs, still alight
    out = [(-0.5, -0.1), (0.52, -0.1), (0.55, 0.45), (0.47, 0.95), (0.49, 1.4), (0.33, 1.83), (0.08, 1.98), (-0.2, 1.9), (-0.42, 1.55), (-0.45, 1.0), (-0.54, 0.5)]
    lean = RY(0.03) @ RX(-0.05)
    m.add(outline_slab(out, 0.34, 0.07, 0.025, 2), "#837b6e", lean, 1.0)
    f = -0.196
    m.add(tube([(math.cos(a) * (0.025 + a * 0.0145), f, 1.42 + math.sin(a) * (0.025 + a * 0.0145)) for a in (i * 0.35 for i in range(48))], 0.0105, 5), SIGN, lean, 0, True)
    for s in (-1, 1):
        m.add(tube([(s * 0.3, f, 1.5), (s * 0.34, f, 1.3), (s * 0.28, f, 1.12)], 0.009, 5), SIGN, lean, 0, True)
    script(m, lean @ T((0, f, 0.95)), 0.6, 4, 0.15, SIGN, True, 0.085)
    rubble(m, 5, 0.75, 0.13, GRAVE, 8)
    candle(m, (-0.5, -0.42, 0), 0.13, 0.03); candle(m, (-0.36, -0.5, 0), 0.08, 0.028)
    m.done()

    m = Model("bookshelf", 0.35)
    for s in (-1, 1):
        plank(m, (0.05, 0.34, 1.95), T((s * 0.6, 0, 0.975)), DARKWOOD)
    plank(m, (1.32, 0.38, 0.06), T((0, 0, 1.97)), DARKWOOD)
    for i in range(5):
        plank(m, (0.28, 0.02, 1.9), T((-0.5 + i * 0.25, 0.16, 0.97)), "#4a3423")
    for k in range(4):
        z = 0.12 + k * 0.46
        mt = T((0, 0, z)) @ RY(0.09 if k == 2 else 0)
        plank(m, (1.18, 0.32, 0.035), mt)
        x = -0.54
        while x < 0.5:
            w = R.uniform(0.035, 0.07)
            q = R.random()
            if q < 0.7:
                book(m, mt @ T((x + w / 2, -0.03, 0.018)) @ RY(0.16 if q < 0.12 else 0), w, R.uniform(0.2, 0.31), 0.2)
                x += w + 0.004 + (0.05 if q < 0.12 else 0)
            elif q < 0.8:
                for j in range(3):
                    book(m, mt @ T((x + 0.02, -0.02, 0.045 + j * 0.052)) @ RZ(R.uniform(-0.2, 0.2)) @ RY(PI / 2), 0.05, 0.22, 0.17)
                x += 0.28
            elif q < 0.88:
                m.add(rod(0.025, 0.24, 8), PAPER, mt @ T((x + 0.03, 0.08, 0.045)) @ RX(PI / 2), 0.05)
                x += 0.08
            else:
                x += R.uniform(0.06, 0.16)
    skull(m, T((0.36, -0.04, 2.08)) @ RZ(0.4))
    for _ in range(3):
        book(m, T(on_floor(0.4, 0.03) + Vector((0, -0.45, 0))) @ RZ(R.uniform(0, 6)) @ RX(PI / 2), 0.05)
    m.done()


# ---------------- graves ----------------
def graves():
    def bed(m, col="#5a4f40"):
        mound(m, 0.55, 0.1, col, 0.9)
        pebbles(m, 7, 0.6)
    m = Model("grave_a", 0.4, moss=0.34)                   # round headed, with a border and a cut cross
    lean = T((0, 0, -0.05)) @ RX(0.05) @ RY(0.05)
    m.add(outline_slab(arch(0.68, 1.15), 0.17, 0.03, 0.014), GRAVE[0], lean, 1.0)
    m.add(outline_slab([(x * 0.78, z * 0.82 + 0.13) for x, z in arch(0.68, 1.15)], 0.02, 0.008, 0.003), "#6a6358", lean @ T((0, -0.083, 0)), 1.0)
    for sz in ((0.045, 0.34, 0.9), (0.2, 0.045, 0.94)):
        m.add(block(sz[0], 0.03, sz[1], 0.008), "#a59b89", lean @ T((0, -0.1, sz[2] - 0.05)), 0.9)
    script(m, lean @ T((0, -0.096, 0.6)), 0.42, 4, 0.085, "#38332d", False, 0.04)
    bed(m); m.done()
    m = Model("grave_b", 0.4, moss=0.34)                   # a ringed cross on a stepped foot
    m.add(block(0.66, 0.42, 0.18, 0.035, 3, 0.015), GRAVE[1], T((0, 0, 0.08)), 1.0)
    m.add(block(0.46, 0.3, 0.14, 0.03, 2, 0.012), GRAVE[1], T((0, 0, 0.23)), 1.0)
    c = T((0, 0, 0.28)) @ RY(-0.06)
    k = [(-0.11, 0), (0.11, 0), (0.075, 0.66), (0.09, 0.75), (0.3, 0.72), (0.3, 0.92), (0.09, 0.89), (0.1, 1.16), (-0.1, 1.16), (-0.09, 0.89), (-0.3, 0.92), (-0.3, 0.72), (-0.09, 0.75), (-0.075, 0.66)]
    m.add(outline_slab(k, 0.15, 0.022, 0.01), GRAVE[2], c, 1.0)
    m.add(lathe([(0.2, -0.04), (0.255, -0.04), (0.255, 0.04), (0.2, 0.04), (0.2, -0.04)], 26), GRAVE[2], c @ T((0, 0, 0.82)) @ RX(PI / 2), 1.0)
    m.add(lathe([(0.065, 0), (0.05, 0.025), (0, 0.03)], 14), "#a59b89", c @ T((0, -0.07, 0.82)) @ RX(PI / 2), 0.8)
    for z in range(5):                          # knotwork up the shaft
        m.add(tube([(0.045 * math.cos(a), -0.078, 0.1 + z * 0.115 + 0.045 * math.sin(a)) for a in (TAU * i / 9 for i in range(10))], 0.009, 4), "#a59b89", c, 0.7)
    bed(m); m.done()
    m = Model("grave_c", 0.4, moss=0.34)                   # snapped across, the head lying before it
    base = [(-0.36, 0), (0.36, 0), (0.36, 0.34), (0.27, 0.37), (0.16, 0.35), (0.04, 0.44), (-0.1, 0.46), (-0.2, 0.55), (-0.36, 0.59)]
    m.add(outline_slab(base, 0.18, 0.025, 0.014), GRAVE[1], T((0, 0, -0.03)) @ RX(-0.08), 1.0)
    script(m, T((0, -0.12, 0.3)) @ RX(-0.08), 0.48, 2, 0.09, "#38332d", False, 0.045)
    top = [(-0.36, 0.17), (-0.2, 0.13), (-0.1, 0.04), (0.04, 0.02), (0.16, -0.06), (0.36, -0.08)] + arch(0.72, 0.62)[2:]
    m.add(outline_slab(top, 0.17, 0.025, 0.014), GRAVE[1], T((0.12, -0.3, 0.12)) @ RZ(0.35) @ RX(PI / 2 - 0.2), 1.0)
    rubble(m, 3, 0.5, 0.12, GRAVE, 8)
    bed(m); m.done()
    m = Model("grave_d", 0.4, moss=0.34)                   # a pointed stone sinking to one side, a skull cut in it
    lean = T((0.02, 0, -0.08)) @ RY(0.2) @ RX(-0.08)
    m.add(outline_slab(arch(0.6, 1.3, 10, 1.7), 0.16, 0.028, 0.013), GRAVE[2], lean, 1.0)
    skull(m, lean @ T((0, -0.06, 0.88)) @ S(1.25), GRAVE[2])
    for s in (-1, 1):                           # bones crossed under it
        bone(m, lean @ Vector((s * 0.15, -0.09, 0.6)), lean @ Vector((-s * 0.15, -0.09, 0.74)), 0.016, "#a59b89")
    script(m, lean @ T((0, -0.084, 0.48)), 0.38, 3, 0.085, "#38332d", False, 0.04)
    bed(m)
    candle(m, (0.3, -0.28, 0.05), 0.14, 0.03); candle(m, (0.2, -0.36, 0.03), 0.08, 0.026)
    m.done()
    m = Model("grave_plot", 0.4, moss=0.34)                # a whole grave: kerb, earth, stone and a dead wreath
    lean = T((0, 0.92, -0.05)) @ RX(-0.05)
    m.add(outline_slab(arch(0.76, 1.05), 0.17, 0.03, 0.014), GRAVE[0], lean, 1.0)
    script(m, lean @ T((0, -0.09, 0.7)), 0.5, 5, 0.09, "#38332d", False, 0.045)
    bm = lathe([(1 - 0.12 * i, 0.26 * math.sin(i / 8 * PI / 2) ** 0.8) for i in range(8)] + [(0, 0.27)], 24, 0.06)
    for v in bm.verts:
        v.co.x *= 0.42; v.co.y *= 0.9
    m.add(rough(bm, 0.025, 7), "#54493b", T((0, -0.05, -0.01)), 0.9)
    for s in (-1, 1):
        for i in range(5):
            m.add(block(0.16, 0.34, 0.17, 0.03, 1, 0.014), R.choice(GRAVE), T((s * 0.5, -0.82 + i * 0.37, 0.05)) @ RZ(R.uniform(-0.08, 0.08)) @ RY(R.uniform(-0.1, 0.1)), 1.0)
    for i in range(3):
        m.add(block(0.32, 0.16, 0.17, 0.03, 1, 0.014), R.choice(GRAVE), T(((i - 1) * 0.34, -1.02, 0.05)) @ RZ(R.uniform(-0.08, 0.08)), 1.0)
    for i in range(14):
        a = TAU * i / 14
        m.add(tube([(0.14 * math.cos(a), 0.14 * math.sin(a), 0), (0.17 * math.cos(a + 0.5), 0.17 * math.sin(a + 0.5), 0.02), (0.13 * math.cos(a + 1), 0.13 * math.sin(a + 1), 0.01)], 0.009, 4), R.choice(["#4a3a26", "#3a3320", "#5a3126"]), T((0, 0.45, 0.24)) @ RX(0.35), 0.3)
    pebbles(m, 9, 0.8)
    m.done()

    def coffin(m, mat, lid=True):
        out = [(-0.2, 0), (0.2, 0), (0.36, 1.42), (0.22, 1.95), (-0.22, 1.95), (-0.36, 1.42)]
        flat = mat @ T((0, -0.98, 0)) @ RX(-PI / 2)     # outline z runs along y, its depth goes up
        n = len(out)
        for i in range(n):
            a, b = Vector((out[i][0], out[i][1] - 0.98, 0)), Vector((out[(i + 1) % n][0], out[(i + 1) % n][1] - 0.98, 0))
            mid, d = (a + b) / 2, b - a
            for z in (0.1, 0.27):
                m.add(block(d.length + 0.02, 0.035, 0.165, 0.008, 1, 0.003), R.choice([WOOD, "#5e4735"]), mat @ T((mid.x, mid.y, z)) @ RZ(math.atan2(d.y, d.x)), 0.5, vary=0.14)
        m.add(outline_slab(out, 0.03, 0.004, 0), DARKWOOD, mat @ T((0, -0.98, 0.03)) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1))), 0.4)
        return out
    up = Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

    def lid(m, mat, out):
        big = [(x * 1.07, (z - 0.98) * 1.03) for x, z in out]
        m.add(outline_slab(big, 0.045, 0.012, 0.004), "#5e4735", mat @ up, 0.5)
        for s in (-0.12, 0.12):
            m.add(block(0.007, 1.9, 0.008, 0), "#1d130c", mat @ T((s, 0, 0.022)), 0)
        m.add(block(0.07, 1.0, 0.02, 0.006), IRON, mat @ T((0, 0.1, 0.028)), 0.3)
        m.add(block(0.36, 0.07, 0.02, 0.006), IRON, mat @ T((0, 0.38, 0.03)), 0.3)
        for y in (-0.8, -0.4, 0.45, 0.85):
            for s in (-1, 1):
                rivet(m, mat @ Vector((s * (0.2 + 0.04 * (y + 0.8)), y, 0.02)), 0.014, RUST, (0, 0, 1))
    m = Model("coffin_wood", 0.4)
    o = coffin(m, Matrix())
    lid(m, T((0, 0, 0.375)), o)
    m.done()
    m = Model("coffin_open", 0.4)
    o = coffin(m, Matrix())
    lid(m, T((0.55, -0.1, 0.2)) @ RY(0.72) @ RZ(0.08), o)
    ribs(m, T((0, 0.1, 0.06)), 7)
    skull(m, T((0.02, 0.83, 0.13)) @ RZ(PI - 0.3) @ RX(-0.9))
    for s in (-1, 1):
        bone(m, (s * 0.16, 0.52, 0.09), (s * 0.2, 0.22, 0.07), 0.018)
        bone(m, (s * 0.2, 0.2, 0.07), (s * 0.06, 0.02, 0.13), 0.014)
        bone(m, (s * 0.08, -0.05, 0.08), (s * 0.09, -0.45, 0.08), 0.023)
        bone(m, (s * 0.09, -0.47, 0.08), (s * 0.07, -0.84, 0.07), 0.018)
    m.done()


# ---------------- furniture ----------------
def furniture():
    def chair(m, mat, missing=None):
        for i, (x, y) in enumerate(((-0.21, -0.19), (0.21, -0.19), (-0.21, 0.2), (0.21, 0.2))):
            if i == missing:
                beam(m, mat @ Vector((x, y, 0.3)), mat @ Vector((x * 1.04, y, 0.46)), 0.05)
                continue
            top = 1.12 if y > 0 else 0.46
            beam(m, mat @ Vector((x * 1.08, y * 1.05, 0)), mat @ Vector((x, y, 0.46)), 0.05)
            if y > 0:
                beam(m, mat @ Vector((x, y, 0.44)), mat @ Vector((x, y + 0.09, top)), 0.048)
                m.add(lathe([(0.02, 0), (0.032, 0.03), (0.02, 0.06), (0, 0.075)], 8), DARKWOOD, mat @ T((x, y + 0.09, top)), 0.4)
        for i in range(3):
            plank(m, (0.158, 0.46, 0.032), mat @ T(((i - 1) * 0.162, 0.0, 0.475)))
        for x in (-0.21, 0.21):
            beam(m, mat @ Vector((x, -0.18, 0.2)), mat @ Vector((x, 0.19, 0.2)), 0.03)
        beam(m, mat @ Vector((-0.2, 0, 0.2)), mat @ Vector((0.2, 0, 0.2)), 0.028)
        back = mat @ T((0, 0.24, 0.78)) @ RX(-0.13)
        for z, h in ((-0.12, 0.07), (0.24, 0.12)):
            plank(m, (0.4, 0.026, h), back @ T((0, 0, z)), DARKWOOD)
        for x in (-0.11, 0, 0.11):
            plank(m, (0.055, 0.018, 0.34), back @ T((x, 0, 0.06)))
    m = Model("chair", 0.3); chair(m, Matrix()); m.done()
    m = Model("chair_broken", 0.3)
    chair(m, T((0, 0.1, 0.23)) @ RZ(0.4) @ RY(-PI / 2 + 0.06), 1)
    beam(m, (0.3, -0.45, 0.03), (0.62, -0.2, 0.03), 0.05)
    plank(m, (0.055, 0.018, 0.34), T((-0.4, -0.5, 0.015)) @ RZ(0.7) @ RX(PI / 2))
    m.done()
    m = Model("stool", 0.3)
    m.add(lathe([(0.17, 0.4), (0.185, 0.415), (0.185, 0.44), (0.17, 0.455), (0, 0.45)], 16, 0.03), WOOD, grain=0.5)
    for i in range(3):
        a = TAU * i / 3 + 0.3
        m.add(rod(0.024, 0.43, 7, 0.02), DARKWOOD, between((math.cos(a) * 0.2, math.sin(a) * 0.2, 0), (math.cos(a) * 0.1, math.sin(a) * 0.1, 0.42)), 0.5)
    m.done()

    def table(m, L=1.5, W=0.75, H=0.78):
        for i in range(4):
            plank(m, (L, W / 4 - 0.006, 0.05), T((0, (i - 1.5) * W / 4, H)) @ RZ(R.uniform(-0.006, 0.006)))
        for x in (-1, 1):
            for y in (-1, 1):
                m.add(lathe([(0.05, 0), (0.05, 0.08), (0.032, 0.12), (0.045, 0.3), (0.055, 0.42), (0.034, 0.52), (0.052, 0.56), (0.052, H - 0.02)], 10), DARKWOOD, T((x * (L / 2 - 0.12), y * (W / 2 - 0.1), 0)), 0.5)
            beam(m, (x * (L / 2 - 0.12), -W / 2 + 0.1, 0.16), (x * (L / 2 - 0.12), W / 2 - 0.1, 0.16), 0.05)
        beam(m, (-L / 2 + 0.12, 0, 0.16), (L / 2 - 0.12, 0, 0.16), 0.05)
        for y in (-1, 1):
            plank(m, (L - 0.2, 0.03, 0.09), T((0, y * (W / 2 - 0.08), H - 0.07)), DARKWOOD)
        return H + 0.025

    def mug(m, p, col="#685341"):
        m.add(lathe([(0.045, 0), (0.05, 0.02), (0.042, 0.1), (0.048, 0.12), (0.04, 0.12), (0.035, 0.03), (0, 0.03)], 12), col, T(p), 0.4)
        m.add(tube([Vector(p) + Vector((0.045, 0, 0.1)), Vector(p) + Vector((0.085, 0, 0.085)), Vector(p) + Vector((0.08, 0, 0.04)), Vector(p) + Vector((0.046, 0, 0.025))], 0.008, 5), col, grain=0.4)
    m = Model("table_mess", 0.35)
    h = table(m)
    for x, y in ((-0.45, -0.18), (0.4, 0.15)):
        m.add(lathe([(0.07, 0), (0.12, 0.018), (0.115, 0.022), (0.06, 0.008), (0, 0.008)], 16), "#6f675b", T((x, y, h)), 0.4)
        bone(m, (x - 0.06, y, h + 0.03), (x + 0.07, y + 0.02, h + 0.025), 0.011)
    mug(m, (-0.2, -0.2, h)); mug(m, (0.15, 0.2, h))
    m.add(lathe([(0.045, 0), (0.05, 0.02), (0.042, 0.1), (0.048, 0.12), (0, 0.11)], 12), "#685341", T((0.1, -0.2, h + 0.045)) @ RX(PI / 2) @ RZ(0.3), 0.4)
    m.add(lathe([(0.075, 0), (0.1, 0.06), (0.1, 0.15), (0.045, 0.24), (0.035, 0.3), (0.045, 0.31), (0, 0.29)], 14), "#4d5a40", T((0.0, 0.05, h)), 0.3)
    candle(m, (0.58, -0.15, h), 0.13, 0.03); candle(m, (0.52, -0.22, h), 0.07, 0.026); drips(m, (0.56, -0.18, h), 4)
    for i in range(6):
        m.add(lathe([(0.014, 0), (0.014, 0.005), (0, 0.005)], 8), "#c79a3e", T((-0.05 + R.uniform(-0.1, 0.1), -0.05 + R.uniform(-0.1, 0.1), h)), 0.1)
    m.done()
    m = Model("desk", 0.35)                     # a clerk's table under his papers
    h = table(m, 1.35, 0.7)
    book_open(m, T((0.05, -0.08, h)) @ RZ(0.08), 0.17, 0.25)
    for i in range(5):
        m.add(block(0.17, 0.23, 0.003, 0), R.choice([PAPER, "#b8a478"]), T((-0.42 + R.uniform(-0.08, 0.08), R.uniform(-0.1, 0.12), h + 0.003 * i + 0.002)) @ RZ(R.uniform(-0.6, 0.6)), 0.05)
    for i in range(3):
        book(m, T((0.42, 0.12, h + 0.028 + i * 0.056)) @ RZ(R.uniform(-0.25, 0.25)) @ RY(PI / 2) @ T((0, 0, -0.12)), 0.054, 0.25, 0.19)
    m.add(lathe([(0.03, 0), (0.038, 0.025), (0.022, 0.05), (0.026, 0.06), (0, 0.055)], 10), INK, T((-0.18, 0.14, h)), 0.1)
    m.add(tube([(-0.18, 0.14, h + 0.04), (-0.21, 0.19, h + 0.16), (-0.26, 0.21, h + 0.26)], [0.004, 0.02, 0.003], 5), "#b9b09a", grain=0.05)
    candle(m, (0.3, 0.24, h), 0.16, 0.03); drips(m, (0.3, 0.24, h), 3)
    m.done()
    m = Model("weapon_rack", 0.35)
    for s in (-1, 1):
        beam(m, (s * 0.7, 0.12, 0), (s * 0.7, 0.12, 1.5), 0.09)
        beam(m, (s * 0.7, -0.25, 0.04), (s * 0.7, 0.3, 0.04), 0.08)
    for z, y in ((0.42, 0.02), (1.25, 0.05)):
        plank(m, (1.5, 0.09, 0.08), T((0, y, z)), DARKWOOD)
    plank(m, (1.4, 0.3, 0.04), T((0, -0.06, 0.1)))
    for x, L in ((-0.5, 0.95), (-0.22, 0.85)):      # swords, points down
        q = T((x, -0.07, 0.13)) @ RX(-0.08)
        m.add(outline_slab([(-0.008, 0), (0.008, 0), (0.028, 0.08), (0.032, L), (-0.032, L), (-0.028, 0.08)], 0.012, 0.003, 0), "#8e8c88", q, 0.35)
        m.add(block(0.21, 0.035, 0.035, 0.01), BRONZE, q @ T((0, 0, L)), 0.3)
        m.add(rod(0.016, 0.16, 7), LEATHER, q @ T((0, 0, L)), 0.3)
        m.add(lathe([(0, 0), (0.03, 0.022), (0, 0.05)], 8), BRONZE, q @ T((0, 0, L + 0.15)), 0.3)
    m.add(rod(0.019, 1.85, 7), WOOD, T((0.08, -0.05, 0.12)) @ RX(-0.05), 0.5)
    m.add(outline_slab([(-0.02, 0), (0.02, 0), (0.05, 0.1), (0, 0.3), (-0.05, 0.1)], 0.016, 0.004, 0), "#8e8c88", T((0.08, 0.04, 1.95)) @ RX(-0.05), 0.35)
    ax = T((0.42, -0.06, 0.12)) @ RX(-0.08)
    m.add(rod(0.021, 1.15, 7), WOOD, ax, 0.5)
    m.add(outline_slab([(0.0, 0.93), (0.1, 0.9), (0.2, 0.8), (0.24, 0.97), (0.2, 1.13), (0.1, 1.05), (0.0, 1.03), (-0.07, 1.02), (-0.07, 0.94)], 0.03, 0.008, 0.002), "#7c7a75", ax, 0.4)
    m.done()
    m = Model("cauldron", 0.35)
    m.add(lathe([(0.12, 0.17), (0.3, 0.24), (0.39, 0.38), (0.4, 0.52), (0.33, 0.66), (0.31, 0.7), (0.37, 0.74), (0.36, 0.76), (0.28, 0.71), (0.27, 0.62), (0, 0.6)], 22), IRON, grain=0.45)
    for i in range(3):
        a = TAU * i / 3 + 0.5
        m.add(tube([(math.cos(a) * 0.24, math.sin(a) * 0.24, 0.26), (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.12), (math.cos(a) * 0.29, math.sin(a) * 0.29, 0.0)], [0.05, 0.035, 0.045], 7), IRON, grain=0.45)
    for s in (-1, 1):
        hoop(m, 0.075, 0.02, 0.018, T((s * 0.4, 0, 0.62)) @ RX(PI / 2), RUST, 12)
    m.add(rough(lathe([(0.27, 0), (0.12, 0.006), (0, 0.004)], 20), 0.012, 9), "#3c3a22", T((0, 0, 0.64)), 0.2)
    bone(m, (-0.05, 0.05, 0.62), (0.16, 0.1, 0.8), 0.018)
    m.add(tube([(0.05, -0.08, 0.6), (0.12, -0.2, 0.86), (0.18, -0.3, 1.06)], [0.02, 0.014, 0.018], 6), WOOD, grain=0.4)
    for i in range(6):
        a = TAU * i / 6
        m.add(rod(0.035, 0.42, 7), "#1d1612", T((math.cos(a) * 0.36, math.sin(a) * 0.36, 0.05)) @ RZ(a + PI / 2) @ RX(PI / 2 - 0.1), 0.5)
    coals(m, 0.22, 0.02, 14)
    m.done()
    m = Model("bench", 0.3)
    for i in range(2):
        plank(m, (1.5, 0.15, 0.05), T((0, (i - 0.5) * 0.158, 0.45)))
    for s in (-1, 1):
        plank(m, (0.055, 0.28, 0.43), T((s * 0.58, 0, 0.215)) @ RY(s * 0.08), DARKWOOD)
    beam(m, (-0.57, 0, 0.2), (0.57, 0, 0.2), 0.05)
    m.done()


# ---------------- the gaol ----------------
def gaol():
    W, H = 6.0, 3.2
    for broken in (False, True):
        m = Model("cell_bars_broken" if broken else "cell_bars", 0.2)
        n = 34
        gap = 1.68 if broken else 0
        for i in range(n + 1):
            x = -W / 2 + W * i / n
            if abs(x) < gap:
                continue
            m.add(rod(0.026, H, 6), IRON if i % 4 else RUST, T((x, 0, 0)), 0.35, vary=0.15)
        for z, hh in ((0.12, 0.08), (1.2, 0.09), (2.2, 0.06), (H - 0.05, 0.09)):
            for sx in ((-1, 1) if broken else (0,)):
                w = W if not broken else W / 2 - gap
                m.add(block(w, 0.075, hh, 0.012), RUST if z == 2.2 else IRON, T((sx * (gap + w / 2), 0, z)), 0.35)
                for k in range(int(w / 0.53) + 1):
                    rivet(m, (sx * (gap + w / 2) - w / 2 + 0.08 + k * 0.53, -0.037, z), 0.018, RUST)
        for s in (-1, 1):                       # door posts, and the door between them
            x = s * (gap if broken else 0.62)
            m.add(block(0.085, 0.1, 2.35, 0.014), IRON, T((x, 0, 1.17)), 0.35)
            for z in (0.5, 1.8):
                m.add(rod(0.032, 0.16, 8), RUST, T((x + 0.0, -0.06, z)), 0.3)
        if not broken:
            m.add(block(1.3, 0.1, 0.1, 0.014), IRON, T((0, 0, 2.32)), 0.35)
            m.add(block(0.24, 0.05, 0.3, 0.015), RUST, T((0.44, -0.055, 1.18)), 0.35)
            m.add(lathe([(0.03, 0), (0.022, 0.014), (0, 0.014)], 10), "#0c0a09", T((0.44, -0.08, 1.2)) @ RX(PI / 2), 0)
            m.add(lathe([(0.05, -0.008), (0.062, -0.008), (0.062, 0.008), (0.05, 0.008), (0.05, -0.008)], 14), IRON, T((0.44, -0.09, 1.08)) @ RX(PI / 2 - 0.3), 0.3)
            links(m, (0.5, -0.07, 1.3), (0.7, -0.07, 1.22), 0.35, 0.7)
        else:
            d = T((-gap, -0.04, 0)) @ RZ(-1.25) @ RY(0.06)
            L = 1.45
            for i in range(9):
                q = [Vector((0.06 + i * (L - 0.1) / 8 + (0.09 * math.sin(k / 5 * PI) if i in (3, 4) else 0), (0.1 * math.sin(k / 5 * PI) if i in (3, 4) else 0), 0.12 + k * 0.42)) for k in range(6)]
                m.add(tube(q, 0.022, 6), RUST, d, 0.35)
            for z in (0.12, 1.15, 2.22):
                m.add(block(L, 0.055, 0.075, 0.012), IRON, d @ T((L / 2, 0, z)), 0.35)
            for x in (0.02, L):
                m.add(block(0.06, 0.06, 2.16, 0.012), IRON, d @ T((x, 0, 1.17)), 0.35)
            m.add(block(0.2, 0.05, 0.26, 0.015), RUST, d @ T((L - 0.14, -0.04, 1.15)) @ RY(0.3), 0.35)
            for x in (-0.9, 0.3, 0.9):
                m.add(tube([(x, 0, 0), (x + 0.02, -0.05, 0.12), (x + 0.03, -0.16, 0.22)], [0.026, 0.024, 0.016], 6), RUST, grain=0.35)
        m.done()

    m = Model("cell_side", 0.2)                 # 2 m of plain bars, for a cell with no wall down one side
    for i in range(12):
        m.add(rod(0.026, H, 6), IRON if i % 4 else RUST, T(((i + 0.5) / 6 - 1, 0, 0)), 0.35, vary=0.15)
    for z, hh in ((0.12, 0.08), (1.2, 0.09), (2.2, 0.06), (H - 0.05, 0.09)):
        m.add(block(2.0, 0.075, hh, 0.012), RUST if z == 2.2 else IRON, T((0, 0, z)), 0.35)
        for k in range(4):
            rivet(m, (k * 0.5 - 0.75, -0.037, z), 0.018, RUST)
    m.done()

    def cage(m, z0):
        t = T((0, 0, z0))
        prof = [(0.3, 0.0), (0.44, 0.1), (0.5, 0.35), (0.5, 1.15), (0.42, 1.5), (0.2, 1.76), (0.05, 1.86)]
        for i in range(12):
            a = TAU * i / 12
            m.add(tube([(math.cos(a) * r, math.sin(a) * r, z) for r, z in prof], 0.016, 5), IRON if i % 3 else RUST, t, 0.3)
        for r, z in ((0.45, 0.1), (0.515, 0.42), (0.515, 1.08), (0.44, 1.48)):
            hoop(m, r, 0.05, 0.014, t @ T((0, 0, z)), IRON, 24)
        m.add(lathe([(0, 0), (0.32, 0), (0.44, 0.09), (0.43, 0.1), (0.3, 0.025), (0, 0.025)], 20), RUST, t, 0.4)
        m.add(lathe([(0.09, 1.83), (0.08, 1.88), (0.03, 1.93), (0, 1.94)], 12), IRON, t, 0.3)
        m.add(ring_link(0.055, 0.016, 1.2), IRON, t @ T((0, 0, 1.98)), 0.3)
        skeleton(m, t @ T((0.02, 0.18, 0.05)))
        links(m, (0.28, -0.3, z0 + 0.95), (0.05, -0.2, z0 + 0.3), 0.1, 0.7)
    m = Model("cage", 0.25); cage(m, 0.0); m.done()
    m = Model("cage_hang", 0.25, False)         # hangs from 0; its chain runs 2.3 m up from the cage
    cage(m, -4.3); chain(m, (0, 0, 0), 22); m.done()

    m = Model("rack", 0.4)                      # long way is x: rollers at the ends, a ratchet, straps
    for x in (-0.95, 0.95):
        for y in (-0.42, 0.42):
            beam(m, (x, y, 0), (x, y, 1.02), 0.13)
            for z in (0.12, 0.6):
                m.add(block(0.15, 0.15, 0.04, 0.006), RUST, T((x, y, z)), 0.35)
        beam(m, (x, -0.42, 0.22), (x, 0.42, 0.22), 0.08)
        m.add(lathe([(0.03, -0.62), (0.03, -0.5), (0.075, -0.49), (0.075, -0.35), (0.095, -0.34), (0.095, 0.34), (0.075, 0.35), (0.075, 0.49), (0.03, 0.5), (0.03, 0.62)], 14), WOOD, T((x, 0, 0.94)) @ RX(PI / 2), 0.5)
        for k in range(5):
            m.add(lathe([(0.1, -0.012), (0.112, 0), (0.1, 0.012)], 14), "#96794a", T((x, -0.24 + k * 0.03, 0.94)) @ RX(PI / 2), 0.2)
            m.add(lathe([(0.1, -0.012), (0.112, 0), (0.1, 0.012)], 14), "#96794a", T((x, 0.12 + k * 0.03, 0.94)) @ RX(PI / 2), 0.2)
        for k in range(4):
            m.add(rod(0.02, 0.62, 7), DARKWOOD, T((x, -0.58, 0.94)) @ RY(k * PI / 4 + 0.2) @ T((0, 0, -0.31)), 0.5)
        m.add(lathe([(0.13, -0.02), (0.13, 0.02), (0, 0.02)], 12, 0.12), RUST, T((x, 0.55, 0.94)) @ RX(PI / 2), 0.35)
    for y in (-0.38, 0.38):
        beam(m, (-0.95, y, 0.76), (0.95, y, 0.76), 0.09, 0.12)
    for i in range(9):
        if i != 5:
            plank(m, (0.185, 0.8, 0.035), T(((i - 4) * 0.195, 0, 0.825)) @ RZ(R.uniform(-0.03, 0.03)))
    m.add(rough(lathe([(0.34, 0), (0.25, 0.003), (0, 0.005)], 20, 0.8), 0.002), BLOOD, T((0.1, 0, 0.846)), 0.1)
    for s in (-1, 1):
        for y in (-0.18, 0.18):
            m.add(tube([(s * 0.95, y, 1.04), (s * 0.8, y, 0.9), (s * 0.62, y, 0.87)], 0.013, 5), "#96794a", grain=0.2)
            hoop(m, 0.055, 0.05, 0.01, T((s * 0.57, y, 0.885)) @ RY(PI / 2), LEATHER, 12)
    ribs(m, T((0.12, 0, 0.86)) @ RZ(PI / 2), 6)
    skull(m, T((-0.52, 0.02, 0.92)) @ RZ(-PI / 2) @ RX(-0.8))
    m.done()

    m = Model("iron_maiden", 0.35)
    prof = [(0.36, 0.06), (0.4, 0.12), (0.38, 0.5), (0.42, 1.0), (0.45, 1.35), (0.36, 1.58), (0.2, 1.68), (0.17, 1.76)]
    sq = S(1, 0.72, 1)
    m.add(block(1.0, 0.8, 0.1, 0.02, 1, 0.008), DARKWOOD, T((0, 0, 0.05)), 0.5)
    fr = lambda a, z: (-PI + 0.12) < (a if a < PI else a - TAU) < -0.12
    m.add(lathe(prof, 26, 0, fr), "#50504f", sq, 0.4)
    m.add(lathe([(r - 0.03, z) for r, z in prof[::-1]], 26, 0, fr), "#3a3937", sq, 0.2)
    for r, z in ((0.41, 0.16), (0.4, 0.62), (0.45, 1.12), (0.44, 1.42)):
        m.add(tube([(math.cos(a) * r * 1.01, math.sin(a) * r * 0.735, z) for a in (PI * k / 12 for k in range(13))], 0.018, 5), RUST, grain=0.3)
    for s in (-1, 1):                           # the doors, flung open, spiked within
        hinge = T((s * 0.41, -0.02, 0)) @ RZ(s * 1.95)
        half = lambda a, z, s=s: not ((-PI / 2 < (a if a < PI else a - TAU) < -0.02) if s > 0 else (-PI + 0.02 < (a if a < PI else a - TAU) < -PI / 2))
        dm = hinge @ T((-s * 0.41, 0.02, 0)) @ sq
        m.add(lathe(prof, 26, 0, half), "#50504f", dm, 0.4)
        m.add(lathe([(r - 0.025, z) for r, z in prof[::-1]], 26, 0, half), "#3a3937", dm, 0.2)
        for z in (0.35, 0.6, 0.85, 1.1, 1.35):
            for a in (0.35, 0.75, 1.15):
                ang = -a if s > 0 else -PI + a
                r = 0.39
                p = Vector((math.cos(ang) * r, math.sin(ang) * r, z))
                m.add(lathe([(0.016, 0), (0.011, 0.07), (0, 0.15)], 5), "#7c7a75", dm @ between(p, p * 0.6 + Vector((0, 0, z * 0.4))), 0.2)
    for x in range(-2, 3):
        for z in (0.4, 0.7, 1.0, 1.3):
            m.add(lathe([(0.014, 0), (0.01, 0.06), (0, 0.13)], 5), "#7c7a75", between((x * 0.12, 0.25, z), (x * 0.1, 0, z)), 0.2)
    # her face: a cast mask over the top
    m.add(lathe([(0.17, 0), (0.2, 0.05), (0.2, 0.16), (0.17, 0.26), (0.09, 0.33), (0, 0.35)], 20), "#4a4947", T((0, 0, 1.74)) @ S(1, 0.95, 1), 0.4)
    fc = T((0, -0.17, 1.9))
    m.add(lathe([(0, -0.13), (0.07, -0.1), (0.1, 0), (0.085, 0.09), (0, 0.13)], 16), "#5e5c58", fc @ S(1, 0.55, 1), 0.3)
    for s in (-1, 1):
        m.add(lathe([(0.021, 0), (0, 0.006)], 8), "#0c0909", fc @ T((s * 0.038, -0.05, 0.02)) @ RX(PI / 2) @ S(1, 0.6, 1), 0)
    m.add(block(0.018, 0.03, 0.055, 0.006), "#5e5c58", fc @ T((0, -0.058, -0.01)), 0.3)
    m.add(block(0.045, 0.012, 0.01, 0.002), "#140e0d", fc @ T((0, -0.05, -0.062)), 0)
    m.add(rough(lathe([(0.42, 0), (0.3, 0.004), (0, 0.006)], 22, 0.8), 0.001), BLOOD, T((0, -0.25, 0.1)) @ S(1, 0.6, 1), 0.1)
    m.done()

    m = Model("pillory", 0.35)
    m.add(block(1.3, 0.85, 0.12, 0.02, 2, 0.008), DARKWOOD, T((0, 0, 0.06)), 0.5)
    for s in (-1, 1):
        beam(m, (s * 0.55, 0, 0.1), (s * 0.55, 0, 1.62), 0.12)
        beam(m, (s * 0.55, 0.36, 0.12), (s * 0.55, 0.05, 0.62), 0.07)
        m.add(block(0.14, 0.14, 0.05, 0.008), RUST, T((s * 0.55, 0, 1.0)), 0.35)
    for lo in (True, False):                    # two boards meet round neck and wrists
        pts = [(-0.62, 0), (0.62, 0)]
        for cx, r in ((0.36, 0.055), (0, 0.095), (-0.36, 0.055)):
            pts += [(cx + r * math.cos(PI * k / 8), 0.19 - r * math.sin(PI * k / 8)) for k in range(9)]
        pts = [(0.62, 0), (0.62, 0.19)] + pts[2:] + [(-0.62, 0.19), (-0.62, 0)]
        m.add(outline_slab(pts, 0.075, 0.006, 0.002), WOOD if lo else "#5e4735", T((0, -0.02, 1.2)) if lo else T((0, -0.02, 1.585)) @ Matrix.Diagonal((1, 1, -1, 1)), 0.5)
    for s in (-1, 1):
        m.add(block(0.05, 0.1, 0.36, 0.01), IRON, T((s * 0.22, -0.02, 1.4)), 0.3)
    links(m, (0.62, -0.08, 1.4), (0.62, -0.1, 0.95), 0, 0.7)
    manacle(m, T((0.62, -0.1, 0.9)) @ RX(0.4))
    m.done()

    m = Model("wheel_breaking", 0.35)            # Godot makes a vehicle wheel of any node called "..._wheel"
    beam(m, (0, 0.14, 0), (0, 0.14, 1.5), 0.16)
    for s in (-1, 1):
        beam(m, (s * 0.55, 0.14, 0.05), (0, 0.14, 0.6), 0.09)
    beam(m, (-0.7, 0.14, 0.05), (0.7, 0.14, 0.05), 0.13); beam(m, (0, -0.45, 0.05), (0, 0.5, 0.05), 0.13)
    wm = T((0, -0.06, 1.28)) @ RX(PI / 2 - 0.08)
    for i in range(10):                         # felloes, spokes, hub, iron tyre
        a = TAU * i / 10
        m.add(block(0.52, 0.11, 0.09, 0.012, 1, 0.004), R.choice([WOOD, "#5e4735"]), wm @ RZ(a) @ T((0, 0.73, 0)), 0.5, vary=0.14)
        m.add(lathe([(0.03, 0.1), (0.036, 0.35), (0.028, 0.7)], 8), DARKWOOD, wm @ RZ(a + 0.3) @ RX(-PI / 2), 0.5)
    hoop(m, 0.815, 0.07, 0.016, wm, RUST, 40)
    m.add(lathe([(0.07, -0.14), (0.12, -0.09), (0.135, 0), (0.12, 0.09), (0.07, 0.14), (0, 0.15)], 16), WOOD, wm, 0.5)
    for i in range(4):
        a = i * PI / 2 + PI / 4
        q = wm @ Vector((math.cos(a) * 0.62, math.sin(a) * 0.62, 0.06))
        hoop(m, 0.055, 0.05, 0.01, T(q) @ RX(PI / 2) @ RY(PI / 2), LEATHER, 12)
    bone(m, wm @ Vector((0.4, 0.45, 0.08)), wm @ Vector((0.15, 0.2, 0.17)), 0.018)
    bone(m, wm @ Vector((-0.42, 0.44, 0.08)), wm @ Vector((-0.12, 0.22, 0.17)), 0.018)
    links(m, wm @ Vector((-0.45, -0.45, 0.06)), wm @ Vector((-0.5, -0.45, 0.06)) + Vector((0, -0.05, -0.45)), 0, 0.7)
    m.done()

    m = Model("torture_chair", 0.35)
    for x in (-0.33, 0.33):
        beam(m, (x, -0.3, 0), (x, -0.3, 0.8), 0.09)
        beam(m, (x, 0.3, 0), (x, 0.38, 1.55), 0.1)
        beam(m, (x, -0.36, 0.8), (x, 0.36, 0.8), 0.11, 0.07)
        for y in (-0.22, 0.05):
            hoop(m, 0.075, 0.055, 0.012, T((x, y, 0.88)) @ RX(PI / 2), IRON, 14)
        for k in range(5):
            m.add(lathe([(0.011, 0), (0, 0.05)], 5), "#7c7a75", T((x + 0.03, -0.12 + k * 0.05, 0.835)), 0.2)
    for i in range(4):
        plank(m, (0.6, 0.155, 0.045), T((0, -0.24 + i * 0.16, 0.5)))
    for i in range(5):
        plank(m, (0.6, 0.04, 0.17), T((0, 0.32 + i * 0.012, 0.64 + i * 0.19)) @ RX(-0.05))
    for x in range(-3, 4):                      # spikes on the seat and up the back
        for k in range(4):
            m.add(lathe([(0.012, 0), (0, 0.06)], 5), "#7c7a75", T((x * 0.078, -0.24 + k * 0.15, 0.522)), 0.2)
            m.add(lathe([(0.012, 0), (0, 0.06)], 5), "#7c7a75", T((x * 0.078, 0.3 + k * 0.012, 0.7 + k * 0.19)) @ RX(PI / 2), 0.2)
    m.add(tube([(-0.3, 0.28, 1.4), (-0.12, 0.12, 1.42), (0.12, 0.12, 1.42), (0.3, 0.28, 1.4)], 0.018, 6), IRON, grain=0.3)
    for x in (-0.2, 0.2):
        hoop(m, 0.06, 0.05, 0.012, T((x, -0.36, 0.2)), RUST, 12)
    beam(m, (-0.33, -0.3, 0.2), (0.33, -0.3, 0.2), 0.08)
    m.add(rough(lathe([(0.45, 0), (0.3, 0.004), (0, 0.006)], 22, 0.8), 0.001), BLOOD, T((0, -0.2, 0.004)), 0.1)
    m.done()

    m = Model("irons_brazier", 0.3)             # brands heating in the coals
    for i in range(3):
        a = TAU * i / 3 + 0.4
        m.add(tube([(math.cos(a) * 0.36, math.sin(a) * 0.36, 0), (math.cos(a) * 0.24, math.sin(a) * 0.24, 0.35), (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.72)], 0.022, 6), IRON, grain=0.3)
    hoop(m, 0.27, 0.04, 0.014, T((0, 0, 0.36)))
    m.add(lathe([(0.1, 0.5), (0.27, 0.58), (0.35, 0.74), (0.37, 0.8), (0.34, 0.8), (0.3, 0.72), (0, 0.7)], 18), IRON, grain=0.4)
    coals(m, 0.3, 0.74)
    for i, a in enumerate((0.3, 1.5, 2.6, 4.4)):
        q = Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, 0.8))
        e = Vector((math.cos(a) * 0.62, math.sin(a) * 0.62, 1.12))
        m.add(rod(0.011, (e - q).length, 6), RUST, between(q, e), 0.3)
        m.add(rod(0.02, 0.17, 7), DARKWOOD, between(q.lerp(e, 0.78), e), 0.4)
    m.done()

    m = Model("tool_table", 0.3)
    for x in (-0.55, 0.55):
        for y in (-0.24, 0.24):
            beam(m, (x, y, 0), (x, y, 0.8), 0.075)
    for i in range(3):
        plank(m, (1.35, 0.215, 0.05), T((0, (i - 1) * 0.222, 0.82)))
    beam(m, (-0.55, 0.24, 0.2), (0.55, 0.24, 0.2), 0.05); beam(m, (-0.55, -0.24, 0.2), (0.55, -0.24, 0.2), 0.05)
    z = 0.852
    m.add(rough(lathe([(0.26, 0), (0.2, 0.002), (0, 0.003)], 18, 0.8), 0.001), BLOOD, T((-0.1, 0, z - 0.006)), 0.1)
    for s in (-1, 1):                           # tongs
        m.add(tube([(-0.5 + s * 0.05, -0.22, z + 0.01), (-0.5 + s * 0.02, 0.02, z + 0.01), (-0.5 - s * 0.04, 0.12, z + 0.01), (-0.5 - s * 0.005, 0.2, z + 0.01)], 0.009, 5), IRON, grain=0.3)
    for i, L in enumerate((0.24, 0.19, 0.28)):  # knives
        k = T((-0.25 + i * 0.13, -0.05 + 0.03 * i, z + 0.008)) @ RZ(0.12 * (i - 1))
        m.add(outline_slab([(-0.016, 0), (0.018, 0), (0.018, L * 0.8), (-0.012, L)], 0.006, 0.001, 0), "#9a9a98", k @ T((0, 0, 0)) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1))), 0.2)
        m.add(rod(0.013, 0.11, 6), DARKWOOD, k @ RX(PI / 2), 0.4)
    m.add(outline_slab([(0, 0), (0.42, 0.02), (0.42, 0.07), (0, 0.11)], 0.005, 0.001, 0), "#8e8c88", T((0.2, 0.05, z + 0.006)) @ RZ(-0.2) @ Matrix(((1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1))), 0.3)
    m.add(tube([(0.2, 0.06, z + 0.012), (0.12, 0.05, z + 0.012), (0.1, 0.12, z + 0.012), (0.17, 0.17, z + 0.012), (0.2, 0.15, z + 0.012)], 0.013, 6), WOOD, grain=0.4)
    m.add(lathe([(0.04, 0), (0.05, 0.04), (0.05, 0.1), (0.035, 0.11), (0, 0.11)], 10), IRON, T((0.35, -0.2, z + 0.045)) @ RY(PI / 2), 0.3)
    m.add(rod(0.015, 0.3, 7), WOOD, T((0.4, -0.2, z + 0.045)) @ RX(PI / 2), 0.4)
    candle(m, (0.58, 0.22, z), 0.12, 0.03); drips(m, (0.58, 0.22, z), 3)
    skull(m, T((-0.42, 0.0, 0.29)) @ RZ(0.5))
    m.add(lathe([(0.12, 0), (0.165, 0.27), (0.145, 0.27), (0.11, 0.05), (0, 0.05)], 14), WOOD, T((0.25, 0, 0.0)), 0.5)
    m.done()

    for k in "ab":                              # irons let into the wall: y = 0 is the wall, 0 the plate
        m = Model("wall_irons_" + k, 0.2, False)
        xs = (-0.42, 0.42) if k == "a" else (0,)
        for x in xs:
            m.add(block(0.17, 0.035, 0.22, 0.012), RUST, T((x, -0.01, 0)), 0.35)
            for a in (-0.055, 0.055):
                for z in (-0.08, 0.08):
                    rivet(m, (x + a, -0.027, z), 0.015)
            m.add(lathe([(0.045, -0.011), (0.066, -0.011), (0.066, 0.011), (0.045, 0.011), (0.045, -0.011)], 14), IRON, T((x, -0.055, -0.06)) @ RZ(PI / 2) @ RX(PI / 2), 0.3)
            n = 8 if k == "a" else 13
            chain(m, (x, -0.055, -0.1), n)
            manacle(m, T((x, -0.055, -0.1 - n * 0.105 - 0.06)) @ RX(0.35) @ RZ(0.6), 0.06)
        if k == "a":
            links(m, (-0.42, -0.06, -0.07), (0.42, -0.06, -0.07), 0.12)
        else:
            chain(m, (0.12, -0.05, -0.02), 6)
            m.add(tube([(0.12, -0.05, -0.66), (0.12, -0.05, -0.74), (0.12, -0.12, -0.83), (0.12, -0.19, -0.77), (0.12, -0.19, -0.7)], [0.014, 0.014, 0.014, 0.01, 0.003], 6), IRON, grain=0.3)
        m.done()

    m = Model("chain_hook", 0.2, False)
    chain(m, (0, 0, 0), 26, IRON, 1.25)
    z = -26 * 0.105 * 1.25 - 0.02
    m.add(tube([(0, 0, z), (0, 0, z - 0.14), (0.05, 0, z - 0.25), (0.15, 0, z - 0.29), (0.23, 0, z - 0.22), (0.24, 0, z - 0.12)], [0.02, 0.022, 0.024, 0.022, 0.015, 0.003], 7), RUST, grain=0.3)
    m.done()
    m = Model("trap_spikes", 0.35, False)       # a trap's plate of barbed iron spikes, 1.5 m square
    for i in range(4):
        for j in range(4):
            x, y = -0.6 + i * 0.4 + R.uniform(-0.03, 0.03), -0.6 + j * 0.4 + R.uniform(-0.03, 0.03)
            h = R.uniform(0.62, 0.78)
            lean = T((x, y, 0)) @ RX(R.uniform(-0.07, 0.07)) @ RY(R.uniform(-0.07, 0.07)) @ RZ(R.uniform(0, 1.5))
            m.add(lathe([(0.055, 0), (0.05, 0.03), (0.026, 0.05), (0.022, h * 0.62)], 8), IRON, lean, 0.35, vary=0.15)
            m.add(lathe([(0.022, h * 0.62), (0.046, h * 0.68), (0.02, h * 0.88), (0, h)], 4), "#7c7a75", lean, 0.2, vary=0.1)
            if R.random() < 0.4:
                m.add(lathe([(0.047, h * 0.685), (0.0215, h * 0.885), (0, h * 1.005)], 4), BLOOD, lean, 0.2)
    m.done()
    m = Model("chain_run", 0.2, False)          # 2.6 m of chain up from 0, to reach a high roof
    chain(m, (0, 0, 2.62), 25); m.done()
    m = Model("chain_pit", 0.5)
    for i in range(20):
        a = TAU * i / 20
        m.add(block(0.8, 0.62, 0.34, 0.05, 2, 0.02), R.choice(STONE), RZ(a) @ T((0, 2.62, 0.12)) @ RX(R.uniform(-0.05, 0.05)), 1.0, vary=0.14)
    for i in range(11):
        x = -2.1 + i * 0.42
        L = 2 * math.sqrt(max(0.1, 2.42 ** 2 - x * x))
        m.add(block(0.07, L, 0.05, 0.012), IRON if i % 2 else RUST, T((x, 0, 0.17)), 0.35)
        m.add(block(L, 0.07, 0.05, 0.012), IRON, T((0, x, 0.21)), 0.35)
    hoop(m, 2.4, 0.09, 0.07, T((0, 0, 0.19)), RUST, 40)
    m.done()


def coals(m, r, z, n=22):
    m.add(lathe([(r, 0), (r * 0.6, 0.02), (0, 0.03)], 14, 0.2), "#ff4a12", T((0, 0, z)), 0, True)
    for i in range(n):
        q = R.uniform(0.035, 0.07) * (r / 0.3) ** 0.5
        hot = i % 4 == 0
        m.add(stone(q, 1, cuts=5), "#ffa040" if hot else R.choice(["#2a1a14", "#3a1d12", "#241a17"]), T(on_floor(r * 0.88, z + q * 0.45)) @ spin(), 0 if hot else 0.4, hot)


# ---------------- fires, camps and the vault ----------------
def rites():
    m = Model("brazier", 0.35)                  # the ones the player lights
    c = "#7b7365"
    m.add(block(0.92, 0.92, 0.12, 0.03, 2, 0.012), c, T((0, 0, 0.05)), 1.0)
    m.add(lathe([(0.4, 0.1), (0.41, 0.15), (0.33, 0.2), (0.2, 0.26), (0.15, 0.36), (0.135, 0.5), (0.15, 0.68), (0.2, 0.76), (0.22, 0.82), (0.17, 0.86)], 20), c, grain=1.0)
    hoop(m, 0.165, 0.05, 0.02, T((0, 0, 0.44)), BRONZE, 20)
    m.add(lathe([(0.14, 0.84), (0.24, 0.87), (0.38, 0.97), (0.45, 1.1), (0.475, 1.17), (0.48, 1.2), (0.44, 1.2), (0.4, 1.1), (0, 1.06)], 24), IRON, grain=0.4)
    hoop(m, 0.485, 0.045, 0.02, T((0, 0, 1.17)), BRONZE, 28)
    for i in range(6):
        a = TAU * i / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        m.add(tube([d * 0.17 + Vector((0, 0, 0.8)), d * 0.36 + Vector((0, 0, 0.84)), d * 0.5 + Vector((0, 0, 1.02)), d * 0.5 + Vector((0, 0, 1.24)), d * 0.46 + Vector((0, 0, 1.33))], [0.024, 0.026, 0.024, 0.02, 0.004], 6), IRON, grain=0.3)
        rivet(m, d * 0.484 + Vector((0, 0, 1.17)), 0.018, BRONZE, d)
    # charcoal, unlit until the flame is
    for i in range(20):
        q = R.uniform(0.05, 0.085)
        m.add(stone(q, 1, cuts=5), R.choice(["#2a211c", "#1d1714", "#352a23"]), T(on_floor(0.34, 1.09 + q * 0.4)) @ spin(), 0.5)
    m.done()

    m = Model("ember_bowl", 0.35)
    m.add(block(0.72, 0.72, 0.14, 0.03, 2, 0.012), BLACK[2], T((0, 0, 0.06)), 1.0)
    m.add(lathe([(0.26, 0.12), (0.27, 0.18), (0.17, 0.26), (0.14, 0.5), (0.15, 0.72), (0.22, 0.8)], 8), BLACK[0], grain=1.0)
    m.add(lathe([(0.2, 0.8), (0.4, 0.88), (0.55, 1.03), (0.58, 1.16), (0.52, 1.18), (0.46, 1.08), (0, 1.02)], 20), BLACK[2], grain=1.0)
    for i in range(4):
        a = i * PI / 2 + PI / 4
        d = Vector((math.cos(a), math.sin(a), 0))
        m.add(tube([d * 0.2 + Vector((0, 0, 0.5)), d * 0.42 + Vector((0, 0, 0.72)), d * 0.6 + Vector((0, 0, 0.98)), d * 0.62 + Vector((0, 0, 1.24)), d * 0.5 + Vector((0, 0, 1.42))], [0.03, 0.05, 0.05, 0.035, 0.006], 6), BLACK[1], grain=0.9)
    for i in range(10):
        a = TAU * i / 10
        m.add(block(0.018, 0.012, R.uniform(0.04, 0.08), 0), EMBER, RZ(a) @ T((0, -0.574, 1.1)) @ RX(-0.15), 0, True)
    coals(m, 0.45, 1.06, 26)
    m.done()

    m = Model("obelisk", 0.45)
    m.add(block(1.45, 1.45, 0.2, 0.045, 3, 0.02), BLACK[1], T((0, 0, 0.08)), 1.0)
    m.add(block(1.12, 1.12, 0.2, 0.04, 3, 0.015), BLACK[2], T((0, 0, 0.27)), 1.0)
    bm = lathe([(0.52, 0.36), (0.53, 0.4), (0.49, 1.2), (0.44, 2.0), (0.38, 3.0), (0.33, 3.72), (0.35, 3.74), (0.35, 3.8), (0.0, 4.35)], 4)
    ed = [e for e in bm.edges if e.is_manifold and e.calc_face_angle() > 0.4]
    bmesh.ops.bevel(bm, geom=ed, offset=0.022, segments=2, affect="EDGES", profile=0.6)
    bmesh.ops.subdivide_edges(bm, edges=[e for e in bm.edges if e.calc_length() > 0.4], cuts=2)
    m.add(rough(bm, 0.014, 5), BLACK[0], RZ(PI / 4), 1.0)
    for k in range(4):                          # one column of cut signs down each face
        for j in range(6):
            z = 0.75 + j * 0.47
            r = (0.52 + (0.33 - 0.52) * (z - 0.36) / 3.36) * 0.707 + 0.006
            f = RZ(k * PI / 2) @ T((0, -r, z)) @ RX(-0.04)
            q = R.randint(0, 3)
            strokes = [[(0, 0, 0.05, 0.3, 0), (0.08, 0.08, 0.03, 0.17, 0.8), (-0.08, 0.08, 0.03, 0.17, -0.8)],
                       [(0, 0, 0.035, 0.3, 0.6), (0, 0, 0.035, 0.3, -0.6), (0, -0.14, 0.2, 0.03, 0)],
                       [(-0.08, 0, 0.035, 0.28, 0), (0.08, 0, 0.035, 0.28, 0), (0, 0.02, 0.035, 0.2, 0.95)],
                       [(0, 0.1, 0.22, 0.035, 0), (0, -0.02, 0.035, 0.28, 0), (0, -0.12, 0.14, 0.035, 0.4)]][q]
            for x, dz, w, h, a in strokes:
                m.add(block(w * 0.8, 0.012, h * 0.85, 0), EMBER, f @ T((x * 0.8, 0, dz)) @ RY(a), 0, True)
    rubble(m, 4, 0.95, 0.13, BLACK, 7)
    m.done()

    def slab_altar(m, L, W, H, cols):
        m.add(block(L * 1.1, W * 1.15, 0.16, 0.04, 3, 0.016), cols[1], T((0, 0, 0.07)), 1.0)
        m.add(block(L * 0.8, W * 0.72, H - 0.26, 0.03, 3, 0.014), cols[0], T((0, 0, 0.12 + (H - 0.26) / 2)), 1.0)
        for x in (-1, 1):
            for y in (-1, 1):
                m.add(lathe([(0.13, 0.14), (0.14, 0.2), (0.09, 0.26), (0.085, H - 0.3), (0.13, H - 0.22), (0.14, H - 0.15)], 12), cols[2], T((x * L * 0.41, y * W * 0.37, 0)), 1.0)
        m.add(block(L, W, 0.16, 0.035, 4, 0.014), cols[2], T((0, 0, H - 0.08)), 1.0)
        m.add(block(L * 0.94, 0.02, 0.05, 0.006), cols[1], T((0, -W / 2 - 0.004, H - 0.08)), 1.0)
    m = Model("altar", 0.4)
    slab_altar(m, 2.0, 1.15, 1.02, BLACK)
    script(m, T((0, -0.42, 0.66)), 1.3, 3, 0.13, EMBER, True, 0.08, 0.012)
    z = 1.02
    m.add(rough(lathe([(0.42, 0), (0.3, 0.003), (0, 0.004)], 24, 0.9), 0.001), BLOOD, T((0.1, 0, z)), 0.1)
    for i in range(3):
        m.add(tube([(0.1 + i * 0.13, -0.5, z), (0.1 + i * 0.13, -0.59, z - 0.02), (0.11 + i * 0.13, -0.592, z - 0.1 - 0.09 * (i % 2))], [0.02, 0.016, 0.006], 5), BLOOD, grain=0.1)
    skull(m, T((-0.5, 0.05, z + 0.085)) @ RZ(0.3)); skull(m, T((-0.72, 0.22, z + 0.085)) @ RZ(-0.4))
    m.add(lathe([(0.07, 0), (0.05, 0.015), (0.018, 0.04), (0.02, 0.1), (0.07, 0.14), (0.085, 0.2), (0.075, 0.2), (0.05, 0.14), (0, 0.13)], 14), BRONZE, T((0.62, 0.2, z)), 0.2)
    dg = T((0.12, -0.12, z + 0.015)) @ RZ(0.9)
    m.add(block(0.035, 0.3, 0.008, 0.003), "#9a9a98", dg, 0.2)
    m.add(block(0.13, 0.025, 0.022, 0.005), BRONZE, dg @ T((0, -0.16, 0)), 0.2)
    m.add(rod(0.012, 0.11, 7), LEATHER, dg @ T((0, -0.16, 0)) @ RX(PI / 2), 0.3)
    for x, y, h in ((-0.88, -0.4, 0.2), (-0.78, -0.47, 0.11), (0.86, -0.4, 0.17), (0.9, 0.42, 0.24), (-0.9, 0.44, 0.14), (0.77, -0.48, 0.08)):
        candle(m, (x, y, z), h, 0.034); drips(m, (x, y, z), 2)
    m.done()
    m = Model("ember_altar", 0.45)              # the goblins' shard in its cradle of bones
    slab_altar(m, 2.3, 1.35, 0.98, ["#6e6456", "#5c5347", "#7f7464"])
    for i in range(12):
        a = TAU * i / 12
        bone(m, (math.cos(a) * 0.46, math.sin(a) * 0.4, 0.98), (math.cos(a + 0.5) * 0.24, math.sin(a + 0.5) * 0.2, 1.42 + R.uniform(-0.1, 0.15)), 0.024)
    for i in range(6):
        a = TAU * i / 6 + 0.3
        skull(m, T((math.cos(a) * 0.66, math.sin(a) * 0.48, 1.065)) @ RZ(a + PI / 2))
    shard(m, (0, 0, 0.95), 1.15, 0.2, 0.08, "#ff5a1c", True)
    for i in range(4):
        shard(m, (R.uniform(-0.15, 0.15), R.uniform(-0.12, 0.12), 0.97), R.uniform(0.35, 0.6), 0.09, R.uniform(0.2, 0.5), "#ff8a3a", True)
    for x, y, h in ((-1.0, -0.5, 0.2), (1.02, -0.48, 0.14), (0.95, 0.5, 0.22)):
        candle(m, (x, y, 0.98), h, 0.034)
    m.done()
    m = Model("ember_heart", 0.6)
    for r0, z0, h in ((2.35, 0.0, 0.3), (1.95, 0.3, 0.3), (1.6, 0.6, 0.34)):
        m.add(lathe([(r0, z0 - 0.02), (r0, z0 + h - 0.04), (r0 - 0.05, z0 + h), (r0 - 0.5, z0 + h)], 8, 0.02), R.choice(BLACK), RZ(z0), 1.0)
    m.add(lathe([(1.2, 0.92), (0, 0.98)], 14), "#ff4a12", grain=0, glow=True)
    for i in range(16):
        a = TAU * i / 16
        m.add(block(0.06, 0.02, 0.2, 0), EMBER, RZ(a) @ T((0, -1.5, 0.76)) @ RX(-0.02), 0, True)
        if i % 2:
            shard(m, (math.cos(a) * 1.35, math.sin(a) * 1.35, 0.85), R.uniform(0.9, 1.8), 0.22, 0.1, R.choice(["#1e1a20", "#2a2228"]), False, 0.4)
    for i in range(9):
        a = TAU * i / 9
        d = 0 if i == 0 else R.uniform(0.35, 0.85)
        L = 4.2 if i == 0 else R.uniform(1.2, 2.8)
        shard(m, (math.cos(a) * d, math.sin(a) * d, 0.8), L, 0.44 if i == 0 else R.uniform(0.2, 0.34), 0.03 if i == 0 else 0.25, R.choice(["#ff5a1c", "#ff7a2c", "#ff3f10"]), True)
    m.done()

    m = Model("totem", 0.35)
    m.add(lathe([(0.085, 0), (0.08, 1.2), (0.06, 2.45)], 9, 0.18), DARKWOOD, grain=0.5)
    m.add(lathe([(0.05, 0), (0.045, 0.6), (0.03, 1.2)], 8, 0.15), DARKWOOD, between((-0.6, 0, 1.82), (0.6, 0, 1.92)), 0.5)
    for i in range(6):
        m.add(lathe([(0.085, -0.016), (0.1, 0), (0.085, 0.016)], 10), "#96794a", T((0, 0, 1.76 + i * 0.03)) @ RY(0.25 * (-1) ** i), 0.2)
    skull(m, T((0, -0.03, 2.56)) @ S(1.5))
    for s in (-1, 1):
        m.add(tube([(s * 0.08, 0, 2.64), (s * 0.28, 0, 2.7), (s * 0.4, -0.02, 2.88), (s * 0.36, -0.04, 3.06)], [0.045, 0.04, 0.025, 0.004], 7), "#8f8468", grain=0.35)
        m.add(lathe([(0.016, 0), (0, 0.012)], 7), EMBER, T((s * 0.042, -0.125, 2.565)) @ RX(PI / 2), 0, True)
        skull(m, T((s * 0.52, -0.04, 1.62)) @ RZ(s * 0.3) @ S(0.85))
        m.add(tube([(s * 0.52, 0, 1.9), (s * 0.52, -0.02, 1.7)], 0.007, 4), "#96794a", grain=0.2)
        bm = bmesh.new()                        # torn cloth
        g = [[bm.verts.new((s * 0.27 + (x - 1.5) * 0.075, -0.05 + 0.035 * math.sin(x * 1.9 + z), 1.85 - z * 0.13 - (0.1 * (x % 2) if z == 6 else 0))) for x in range(4)] for z in range(7)]
        for z in range(6):
            for x in range(3):
                bm.faces.new((g[z][x], g[z][x + 1], g[z + 1][x + 1], g[z + 1][x]))
        bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.012)
        m.add(bm, "#6b2a20", grain=0.3)
    for i in range(5):
        bone(m, (-0.12 + 0.02 * i, -0.09, 1.2 + i * 0.07), (0.12, -0.09, 1.26 + i * 0.06), 0.011)
    rubble(m, 6, 0.32, 0.17, ["#7f7464", "#6e6456"], 5)
    m.done()

    m = Model("campfire", 0.35)
    for i in range(11):
        a = TAU * i / 11
        r = R.uniform(0.12, 0.18)
        m.add(stone(r, 2, 0.75), R.choice(["#6e6456", "#5a5146", "#7b7060"]), T((math.cos(a) * 0.6, math.sin(a) * 0.6, r * 0.35)) @ spin(), 1.0)
    coals(m, 0.42, 0.03, 26)
    for i in range(5):
        a = TAU * i / 5 + 0.3
        q = [Vector((math.cos(a) * 0.46, math.sin(a) * 0.46, 0.08)), Vector((math.cos(a) * 0.04, math.sin(a) * 0.04, 0.42))]

        def char(co, base):
            k = min(1, max(0, (co.z - 0.12) / 0.25))
            return [c * (1 - k) + d * k for c, d in zip(base, lin("#17110e"))]
        L = (q[1] - q[0]).length
        m.add(lathe([(0.06, 0), (0.065, L * 0.35), (0.055, L * 0.7), (0.03, L)], 8, 0.2), DARKWOOD, between(*q), 0.5, paint=char)
    m.done()

    m = Model("mine_post", 0.4)                 # one prop, rough hewn, wedged and strapped
    m.add(rough(block(0.27, 0.27, 3.45, 0.04, 6, 0), 0.022, 2.5), DARKWOOD, T((0, 0, 1.7)), 0.6)
    for z in (0.5, 3.1):
        m.add(block(0.31, 0.31, 0.07, 0.01), RUST, T((0, 0, z)), 0.35)
        for s in (-1, 1):
            rivet(m, (s * 0.08, -0.155, z), 0.022)
    m.add(block(0.45, 0.42, 0.12, 0.02, 1, 0.01), "#634a33", T((0, 0, 3.4)), 0.5)
    rubble(m, 5, 0.32, 0.15, ["#7f7464", "#6e6456"], 5)
    m.done()
    m = Model("mine_beam", 0.4, False)          # 1 m of beam from x = -0.5; the game stretches it
    m.add(rough(block(1.0, 0.34, 0.3, 0.035, 5, 0), 0.02, 3), DARKWOOD, grain=0.6)
    m.done()
    m = Model("mine_brace", 0.4, False)
    beam(m, (0, 0, -0.75), (0.62, 0, -0.1), 0.15)
    for p in ((0.06, -0.08, -0.68), (0.55, -0.08, -0.17)):
        rivet(m, p, 0.025, RUST)
    m.done()

    m = Model("picks", 0.25)
    for i in range(3):
        d = T(((i - 1) * 0.28, 0.1 * (i % 2), 0.05 + 0.03 * i)) @ RZ(0.5 * (i - 1) + 0.2) @ RX(PI / 2 - 0.03)
        m.add(lathe([(0.026, 0), (0.021, 0.4), (0.024, 0.9), (0.03, 1.0)], 8, 0.08), WOOD, d, 0.5)
        if i < 2:
            m.add(tube([(-0.34, 0, 0.82), (-0.2, 0, 0.9), (0, 0, 0.94), (0.2, 0, 0.9), (0.34, 0, 0.82)], [0.004, 0.024, 0.034, 0.024, 0.004], 6), IRON, d, 0.35)
        else:
            m.add(outline_slab([(-0.12, 0), (0.12, 0), (0.13, 0.2), (0.06, 0.3), (0, 0.32), (-0.06, 0.3), (-0.13, 0.2)], 0.016, 0.004, 0.004), RUST, d @ T((0, 0, 0.95)), 0.35)
    crate(m, T((0.85, 0.35, 0)) @ RZ(0.4), 0.55)
    pebbles(m, 10, 0.8, ["#7f7464", "#6e6456"])
    m.done()

    m = Model("wall_fall", 0.5)                 # masonry down from the gaol's lowest wall
    for z in range(5):
        for x in range(4 - (z > 1) - (z > 3)):
            m.add(block(0.5, 0.42, 0.27, 0.03, 2, 0.018), R.choice(STONE), T((-1.0 + x * 0.52 + (z % 2) * 0.24, 0.75, 0.14 + z * 0.28)) @ RZ(R.uniform(-0.05, 0.05)), 1.0, vary=0.14)
    for i in range(17):
        p = on_floor(1.15)
        z = max(0.1, 0.62 * (1 - (p.length / 1.1)) + 0.1)
        m.add(block(R.uniform(0.36, 0.55), R.uniform(0.28, 0.4), R.uniform(0.22, 0.28), 0.035, 2, 0.02), R.choice(STONE), T((p.x, p.y * 0.8, z)) @ RZ(R.uniform(0, 6)) @ RX(R.uniform(-0.5, 0.5)) @ RY(R.uniform(-0.4, 0.4)), 1.0, vary=0.14)
    pebbles(m, 22, 1.4, STONE, 0.11)
    m.done()


def build():
    reading()
    graves()
    furniture()
    gaol()
    rites()
