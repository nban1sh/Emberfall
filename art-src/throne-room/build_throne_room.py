"""Morcant's throne room: the dais, the throne, the columns with their banners, the stone guards, the fire
bowls, the chandeliers and the carpet. Made with the crypt decor's own brushes (../crypt-decor/shapes.py),
so they wear the same painted surfaces and tints as the rest of the crypt.

    pip install bpy                       (5.3.1 works)
    python build_throne_room.py ../../assets/crypt/decor/throne_room.glb          about 20 seconds

Metres, z up, fronts toward -y. scripts/throne_room.gd stands them in the room.
"""
import math, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "crypt-decor"))
import shapes
from shapes import *

OUT = os.path.abspath(sys.argv[-1])
# hewn stone, a cool violet grey; the pale one for caps and kerbs, the dark one for what is set back
ROCK, PALE, DEEP = ["#7c748a", "#6f677d", "#857d92", "#736b80"], "#a59cab", "#3d3748"
GOLD, IRONS, REDS = "#c79a3e", "#4a4947", "#7a1f18"
EMBER = "#ffb04a"


# ---------------- brushes ----------------
def hewn(x, y, z, top=None, bev=0.05, wear=0.014, cuts=1):
    """A squared stone with fat worn edges. top = (x, y) of its upper face, for one that widens or narrows."""
    bm = block(x, y, z, 0)
    if top:
        for v in bm.verts:
            if v.co.z > 0:
                v.co.x *= top[0] / x
                v.co.y *= top[1] / y
    if cuts:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    ed = [e for e in bm.edges if e.is_manifold and e.calc_face_angle() > 0.5]
    bmesh.ops.bevel(bm, geom=ed, offset=min(bev, min(x, y, z) * 0.4), segments=1, affect="EDGES")
    return rough(bm, wear, 2.4) if wear else bm


def plate(outline, y0, y1, bev=0.03):
    """An outline of (x, z) points given a thickness from y0 to y1, its edges bevelled."""
    bm = bmesh.new()
    f = bm.faces.new([bm.verts.new((x, y0, z)) for x, z in outline])
    for v in [g for g in bmesh.ops.extrude_face_region(bm, geom=[f])["geom"] if isinstance(g, bmesh.types.BMVert)]:
        v.co.y = y1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    if bev:
        ed = [e for e in bm.edges if e.calc_face_angle(0) > 0.6]
        bmesh.ops.bevel(bm, geom=ed, offset=bev, segments=2, affect="EDGES", profile=0.6)
    return bm


def arch(w, z0, spring, top, n=6):
    """A pointed arch: (x, z) from its left foot over the point to its right foot."""
    left = []
    for i in range(n + 1):
        t = i / n
        left.append((-w / 2 * math.cos(t * math.pi / 2) ** 0.8, spring + (top - spring) * math.sin(t * math.pi / 2) ** 1.15))
    return [(-w / 2, z0)] + left + [(-x, z) for x, z in left[::-1][1:]] + [(w / 2, z0)]


def rim(m, pts, y, r, col, mat=Matrix(), seg=6, kind=None):
    m.add(tube([(x, y, z) for x, z in pts], r, seg), col, mat, 0.9, kind=kind)


def bare_skull(m, mat, tris=170):
    """A skull without the teeth: enough for one that is only seen from a few steps away."""
    if tris not in shapes._skulls:
        skull(Model("spare"), Matrix(), tris=tris)
    bm = bmesh.new()
    bm.from_mesh(shapes._skulls[tris])
    m.add(bm, BONE, mat, 0.5)
    for x, y, z, rx, rz in ((-0.028, -0.071, -0.008, 0.02, 0.018), (0.028, -0.071, -0.008, 0.02, 0.018), (0, -0.081, -0.036, 0.009, 0.014)):
        bm = bmesh.new()
        bm.faces.new([bm.verts.new((x + rx * math.cos(TAU * i / 8), y + 0.35 * abs(x + rx * math.cos(TAU * i / 8)), z + rz * math.sin(TAU * i / 8))) for i in range(8)])
        m.add(bm, "#17110e", mat, 0.1)
    m.add(block(0.056, 0.03, 0.022, 0.004), "#e4d8b8", mat @ T((0, -0.068, -0.07)), 0.3)


def niche(m, mat, w, z0, spring, top, skulled=True, r=0.055):
    """A pointed recess in a face, painted dark, with a fat stone moulding and a skull inside."""
    bm = bmesh.new()
    bm.faces.new([bm.verts.new((x, -0.012, z)) for x, z in arch(w, z0, spring, top)])
    m.add(bm, "#1e1a20", mat, 0.6)
    rim(m, arch(w + r, z0, spring, top + r), -0.03, r, PALE, mat)
    m.add(hewn(w + r * 5, 0.2, r * 2.4, bev=0.025, wear=0.006, cuts=0), PALE, mat @ T((0, -0.06, z0)), 1.0)
    if skulled:
        bare_skull(m, mat @ T((0, -0.1, z0 + r + 0.17 * w / 0.5)) @ RX(0.12) @ S(1.9 * w / 0.5))


def device(m, mat, r):
    """Morcant's sign: a sun whose heart is a spiral."""
    pts = [(math.cos(a) * r * 0.5 * a / 15, 0, math.sin(a) * r * 0.5 * a / 15) for a in (i * 0.42 for i in range(2, 37))]
    m.add(tube(pts, r * 0.045, 5), GOLD, mat, 0.7)
    for i in range(12):
        a, L = TAU * i / 12, r * (1.0 if i % 2 == 0 else 0.78)
        q = [(math.cos(a + s) * d, math.sin(a + s) * d) for s, d in ((-0.13, r * 0.58), (0, L), (0.13, r * 0.58))]
        m.add(plate(q, -r * 0.03, r * 0.03, 0), GOLD, mat, 0.7, kind="iron")


def spike(m, mat, h, r, col, bend=0.0):
    pts = [(bend * (t ** 2) * h, 0, h * t) for t in (0, 0.25, 0.5, 0.75, 1)]
    m.add(tube(pts, [r, r * 0.86, r * 0.64, r * 0.36, r * 0.05], 6), col, mat, 0.8)


def sword(m, mat, L, col="#8e8c88"):
    """Point down, guard at the origin: the blade runs to -L, the hilt stands above."""
    bl = [(-0.085, 0), (-0.075, -L * 0.8), (0, -L), (0.075, -L * 0.8), (0.085, 0)]
    m.add(plate(bl, -0.018, 0.018, 0.012), col, mat, 0.9, kind="iron", along=2)
    m.add(block(0.62, 0.09, 0.08, 0.02), "#8a6a34", mat, 0.8)
    m.add(lathe([(0.035, 0), (0.03, 0.4), (0.035, 0.42)], 6), "#4a3423", mat, 0.8)
    m.add(lathe([(0, 0.4), (0.06, 0.43), (0.06, 0.5), (0, 0.54)], 8), "#8a6a34", mat, 0.8)


def hanging(m, mat, w, L, seed, sign=True):
    """A torn banner on a pole, falling in folds from z = 0 to -L."""
    bm = bmesh.new()
    nx, nz = 10, 12
    g = []
    for j in range(nz + 1):
        t = j / nz
        row = []
        for i in range(nx + 1):
            u = i / nx * 2 - 1
            low = L * (1 - 0.13 * (abs(noise.noise(Vector((u * 3.1 + seed, seed, 0)))) + 0.55 * abs(u)))
            row.append(bm.verts.new((u * w / 2 * (1 - 0.05 * t), -0.05 - 0.05 * t * math.sin(u * 7 + seed) - 0.03 * math.sin(u * 13 + t * 2), -low * t)))
        g.append(row)
    for a, b in zip(g, g[1:]):
        for i in range(nx):
            bm.faces.new((a[i], b[i], b[i + 1], a[i + 1]))

    def paint(co, base):
        u, t = abs(co.x) / (w / 2), -co.z / L
        if u > 0.8 and u < 0.95 and t < 0.9:
            return lin("#a87a2c")
        fold = 0.72 + 0.4 * (0.5 + 0.5 * math.sin(co.x / (w / 2) * 7 + seed + 1.4))
        return [c * fold * (1 - 0.55 * max(0, t - 0.45) / 0.55) for c in base]
    m.add(bm, REDS, mat, 0.7, paint=paint, kind="cloth", along=2)
    m.add(tube([(-w / 2 - 0.16, 0, 0.02), (w / 2 + 0.16, 0, 0.02)], 0.045, 6), "#5e4735", mat, 0.8)
    for s in (-1, 1):
        m.add(lathe([(0, 0), (0.08, 0.04), (0.08, 0.1), (0, 0.18)], 8), GOLD, mat @ T((s * (w / 2 + 0.12), 0, 0.02)) @ RY(s * math.pi / 2), 0.7)
    if sign:
        device(m, mat @ T((0, -0.14, -L * 0.4)), w * 0.34)


def ring_iron(m, mat, r):
    """An iron boss with a ring, bolted to the stone."""
    m.add(plate([(0, r * 1.5), (r, 0), (0, -r * 1.5), (-r, 0)], -0.05, 0, 0.015), IRONS, mat, 0.9)
    d = r * 0.62
    m.add(tube([(0, -0.09, d * 1.3), (d, -0.09, 0), (0, -0.09, -d * 1.3), (-d, -0.09, 0), (0, -0.09, d * 1.3), (d, -0.09, 0)], r * 0.14, 6), "#6f675b", mat, 0.9)


def turned(m, k):
    return RZ(k * math.pi / 2)


# ---------------- the dais: three steps cut for a giant ----------------
STEP = 0.42


def dais():
    m = Model("king_dais", 0.9)
    for n, (hw, y0) in enumerate(((6.4, -4.7), (5.3, -3.85), (4.2, -3.0))):
        z = STEP * n
        y1 = 3.4
        # kerb stones along the front and both sides, fitted by eye rather than by rule
        def course(a, b, at, turn, deep):
            x = a
            while x < b - 0.05:
                L = min(R.uniform(0.95, 1.6), b - x)
                if b - x - L < 0.5:
                    L = b - x
                out = R.uniform(-0.03, 0.04)
                m.add(hewn(L - 0.025, deep, STEP * R.uniform(0.97, 1.05), bev=0.055), R.choice(ROCK + [PALE]),
                      turn @ T((x + L / 2, at + deep / 2 - out, z + STEP / 2)) @ RZ(R.uniform(-0.012, 0.012)), 1.0)
                x += L
        course(-hw, hw, y0, Matrix(), 0.95 if n < 2 else 0.75)
        course(-y1, -y0 - 0.72, -hw, RZ(math.pi / 2), 1.2 if n < 2 else 0.75)        # one flank, front to back, and the other
        course(y0 + 0.72, y1, -hw, RZ(-math.pi / 2), 1.2 if n < 2 else 0.75)
        if n == 2:                                          # only the top one's paving is ever seen
            y = y0 + 0.75
            while y < 3.2:
                d, x = R.uniform(0.95, 1.3), -hw + 0.74
                while x < hw - 0.8:
                    L = min(R.uniform(0.9, 1.7), hw - 0.74 - x)
                    if hw - 0.74 - x - L < 0.5:
                        L = hw - 0.74 - x
                    m.add(hewn(L - 0.03, d - 0.03, 0.2, bev=0.035, cuts=0, wear=0), R.choice(ROCK), T((x + L / 2, y + d / 2, z + STEP - 0.1 + R.uniform(-0.015, 0.015))), 1.0)
                    x += L
                y += d
    # offerings left on the steps: his sworn men's skulls, and candles
    for s in (-1, 1):
        for x, st in ((2.6, 1), (3.1, 1), (4.35, 0), (4.8, 0), (5.45, 0), (3.7, 1), (5.0, 1)):
            y = (-4.35, -3.42)[st]
            if R.random() < 0.55:
                bare_skull(m, T((s * x, y + R.uniform(-0.1, 0.1), STEP * (st + 1) + 0.13)) @ RZ(R.uniform(-0.5, 0.5)) @ S(1.5))
            else:
                candle(m, (s * x, y, STEP * (st + 1)), R.uniform(0.16, 0.4), 0.05)
    m.done()


# ---------------- the throne ----------------
def throne():
    m = Model("king_throne", 1.0)
    # his guard's swords, forty by the stone, set in a fan behind him
    for i in range(15):
        a = (i - 7) / 7 * 1.18
        L = 2.1 + 0.55 * math.cos(a) + R.uniform(-0.2, 0.2)
        mat = T((0, 1.42 + 0.05 * (i % 2), 3.15)) @ RY(a) @ T((0, 0, 2.05 + (0.2 if i % 2 else 0))) @ RX(math.pi)
        sword(m, mat @ RZ(R.uniform(-0.15, 0.15)), L * 0.72 + 0.6, "#7c7a75" if i % 2 else "#9a9a98")
    # the back: a slab that widens as it climbs, broken along the top
    back = [(-1.15, 0), (-1.2, 1.6), (-1.42, 2.9), (-1.95, 4.05), (-1.5, 4.0), (-1.2, 4.45), (-0.78, 4.25), (-0.42, 4.95), (0, 5.35),
            (0.42, 4.95), (0.78, 4.25), (1.2, 4.45), (1.5, 4.0), (1.95, 4.05), (1.42, 2.9), (1.2, 1.6), (1.15, 0)]
    m.add(plate(back, 0.75, 1.3, 0.07), ROCK[1], Matrix(), 1.0)
    # a sunk panel in it, hung with red and his sign in gold over where his head comes
    inner = arch(1.72, 1.15, 2.7, 4.35, 8)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new((x, 0.735, z)) for x, z in inner])
    m.add(bm, DEEP, Matrix(), 0.9)
    rim(m, arch(1.86, 1.1, 2.7, 4.45, 8), 0.72, 0.1, PALE, seg=8)
    device(m, T((0, 0.69, 3.62)), 0.5)
    # posts either side, built of flaring stones, with a skull in each niche and a horn on top
    for s in (-1, 1):
        x, z = 1.62, 0.0
        for i, (w, h) in enumerate(((0.95, 0.5), (0.74, 0.62), (0.7, 0.6), (0.7, 0.62), (0.76, 0.5), (0.9, 0.42))):
            nxt = (0.8, 0.72, 0.7, 0.74, 0.86, 1.08)[i]
            m.add(hewn(w, w * 0.95, h - 0.015, (nxt, nxt * 0.95), bev=0.05), R.choice(ROCK) if i else PALE, T((s * x, 0.72, z + h / 2)), 1.0)
            z += h
        m.add(hewn(1.16, 1.1, 0.2, bev=0.06), PALE, T((s * x, 0.72, z + 0.1)), 1.0)
        niche(m, T((s * x, 0.36, 0.0)), 0.42, 1.25, 1.6, 2.0, r=0.045)
        ring_iron(m, T((s * x, 0.36, 2.55)), 0.15)
        for dx, dy, h, b in ((0.42, -0.35, 0.85, 0.35), (0.42, 0.35, 0.7, 0.3), (-0.38, -0.35, 0.45, -0.2)):
            spike(m, T((s * x, 0.72, z + 0.16)) @ S(s, 1, 1) @ T((dx, dy, 0)), h, 0.13, PALE, b)
    # the seat, low enough for his heels to reach the dais, its cushion of rotted red, and arms that end in skulls
    m.add(hewn(2.35, 1.75, 0.36, bev=0.07), ROCK[0], T((0, 0.0, 0.18)), 1.0)
    m.add(hewn(2.1, 1.6, 0.32, bev=0.07), ROCK[2], T((0, 0.02, 0.52)), 1.0)
    m.add(hewn(1.72, 1.45, 0.13, bev=0.05, wear=0.02, cuts=3), "#5a1c1a", T((0, 0.0, 0.73)), 0.9, kind="cloth")
    for s in (-1, 1):
        m.add(hewn(0.36, 1.5, 0.62, bev=0.06), ROCK[3], T((s * 1.02, 0.08, 0.98)), 1.0)
        m.add(hewn(0.46, 1.66, 0.17, bev=0.055), PALE, T((s * 1.02, 0.02, 1.36)), 1.0)
        skull(m, T((s * 1.02, -0.8, 1.4)) @ RX(-0.1) @ S(2.5), tris=420)
        niche(m, T((s * 0.62, -0.885, 0.0)), 0.34, 0.07, 0.3, 0.5, skulled=False, r=0.04)
    m.done()


# ---------------- the great door ----------------
def door(name="king_door", king=True):
    """The arch over the way into the hall, front toward -y, its middle on the wall's face. The way through is
    10 m wide between the rocks; the piers cover its corners and leave 9.2 m, 5.7 m high in the middle.
    Morcant's wears his sign and banners, the other bosses' a skull on the keystone."""
    m = Model(name, 1.0)
    IN, FOOT, TOP = 4.6, 3.3, 5.7
    for s in (-1, 1):
        m.add(hewn(2.3, 1.9, 0.5, (2.2, 1.8), bev=0.08), ROCK[1], T((s * (IN + 1.05), 0, 0.24)), 1.0)
        m.add(hewn(2.0, 1.62, 0.3, (1.8, 1.45), bev=0.07), PALE, T((s * (IN + 1.0), 0, 0.62)), 1.0)
        z = 0.77
        for i, h in enumerate((0.72, 0.6, 0.74)):
            if i % 2:
                for k in (-1, 1):
                    m.add(hewn(0.84, 1.36, h - 0.02, bev=0.06), R.choice(ROCK), T((s * (IN + 0.95) + k * 0.435, 0, z + h / 2)), 1.0)
            else:
                m.add(hewn(1.72, 1.38, h - 0.02, bev=0.06), R.choice(ROCK), T((s * (IN + 0.95), 0, z + h / 2)), 1.0)
            z += h
        m.add(hewn(1.96, 1.66, FOOT - z, (2.08, 1.76), bev=0.07), PALE, T((s * (IN + 0.98), 0, (z + FOOT) / 2)), 1.0)
    # the arch: two rings of cut stones over a dark core, so no light shows through the joints
    def ring(r0, r1, y0, y1, n, cols, bev, gap=0.03):
        a, b = arch(2 * IN + 2 * r0, FOOT, FOOT, TOP + r0, 24)[1:-1], arch(2 * IN + 2 * r1, FOOT, FOOT, TOP + r1, 24)[1:-1]
        last = len(a) - 1

        def at(path, t):
            f = t * last
            i = min(int(f), last - 1)
            return [path[i][k] + (path[i + 1][k] - path[i][k]) * (f - i) for k in (0, 1)]
        for i in range(n):
            t0, t1 = i / n, (i + 1) / n
            pts = [at(a, t0 + gap / n), at(a, t1 - gap / n), at(b, t1 - gap / n), at(b, t0 + gap / n)]
            m.add(plate(pts, y0 + R.uniform(-0.04, 0.04), y1, bev), cols[i % len(cols)], Matrix(), 1.0)
    ring(0.04, 1.3, -0.5, 0.5, 24, [DEEP], 0, 0)
    ring(0.0, 0.62, -0.7, 0.62, 16, ROCK, 0.06)
    ring(0.64, 1.36, -0.6, 0.55, 19, [ROCK[2], PALE, ROCK[0], ROCK[3]], 0.06)
    # the keystone with Morcant's sign, a skull over each foot of the arch, and banners down the piers
    m.add(hewn(1.25, 1.7, 1.75, (1.65, 1.7), bev=0.08), PALE, T((0, -0.03, TOP + 0.72)), 1.0)
    if king:
        device(m, T((0, -0.93, TOP + 0.75)), 0.52)
    else:
        bare_skull(m, T((0, -0.95, TOP + 0.8)) @ RX(0.12) @ S(3.0))
    for s in (-1, 1):
        bare_skull(m, T((s * (IN + 0.98), -0.86, FOOT + 0.42)) @ RX(0.12) @ S(2.6))
        if king:
            hanging(m, T((s * (IN + 0.98), -0.95, FOOT - 0.12)), 1.0, 2.3, 7.0 + s)
    m.done()


# ---------------- columns ----------------
def column():
    m = Model("king_column", 1.0)
    m.add(hewn(2.1, 2.1, 0.42, (2.04, 2.04), bev=0.08), ROCK[1], T((0, 0, 0.2)), 1.0)
    m.add(hewn(1.86, 1.86, 0.34, (1.6, 1.6), bev=0.07), PALE, T((0, 0, 0.58)), 1.0)
    z = 0.74
    for i, h in enumerate((0.78, 0.62, 0.74, 0.66, 0.7, 0.62)):
        if i % 2:                                         # two stones side by side, then one across
            for s in (-1, 1):
                m.add(hewn(0.68, 1.38, h - 0.02, bev=0.06), R.choice(ROCK), T((s * 0.35, 0, z + h / 2)) @ RZ(R.uniform(-0.01, 0.01)), 1.0)
        else:
            m.add(hewn(1.4, 1.4, h - 0.02, bev=0.06), R.choice(ROCK), T((0, 0, z + h / 2)) @ RZ(R.uniform(-0.012, 0.012)), 1.0)
        z += h
    m.add(hewn(1.72, 1.72, 0.26, bev=0.07), PALE, T((0, 0, z + 0.13)), 1.0)          # collar
    z += 0.26
    for w0, w1, h in ((1.42, 1.5, 0.95), (1.5, 1.78, 0.9), (1.78, 2.4, 0.95), (2.4, 3.3, 1.0), (3.4, 3.6, 1.6)):
        m.add(hewn(w0, w0, h - 0.02, (w1, w1), bev=0.07), R.choice(ROCK), T((0, 0, z + h / 2)), 1.0)
        z += h
    for k in range(4):
        niche(m, RZ(k * math.pi / 2) @ T((0, -0.755, 0)), 0.56, 5.24, 5.62, 6.12, r=0.06)
        for s in (-1, 1):                                # ribs that climb the corners into the vault
            pts = [(s * 0.78, -0.78, 5.2), (s * 0.8, -0.8, 6.0), (s * 0.92, -0.92, 6.9), (s * 1.24, -1.24, 7.85), (s * 1.75, -1.75, 8.85)]
            if s > 0:
                m.add(tube(pts, 0.1, 6), PALE, RZ(k * math.pi / 2), 1.0)
    ring_iron(m, RZ(math.pi / 2) @ T((0, -0.71, 1.9)), 0.2)
    ring_iron(m, RZ(-math.pi / 2) @ T((0, -0.71, 1.9)), 0.2)
    hanging(m, T((0, -0.98, 4.82)), 0.92, 3.0, 2.0)
    m.done()
    # the torch bracket, set on whichever side looks down the hall
    m = Model("king_sconce", 0.4, False)
    m.add(plate([(-0.11, -0.3), (0.11, -0.3), (0.13, 0.2), (0, 0.34), (-0.13, 0.2)], -0.05, 0, 0.015), IRONS, Matrix(), 0.9)
    m.add(tube([(0, -0.03, -0.18), (0, -0.2, -0.2), (0, -0.34, -0.06), (0, -0.36, 0.08)], 0.03, 6), IRONS, Matrix(), 0.9)
    m.add(lathe([(0.05, 0), (0.13, 0.1), (0.17, 0.24), (0.14, 0.24), (0.08, 0.12), (0, 0.1)], 10), IRONS, T((0, -0.36, 0.06)), 0.9)
    m.add(lathe([(0.0, 0.2), (0.13, 0.22), (0, 0.27)], 8), "#ff7a22", T((0, -0.36, 0.06)), 0, True)
    m.done()


# ---------------- one of his sworn guard, in stone ----------------
def guard():
    m = Model("king_guard", 0.8)
    m.add(hewn(1.7, 1.7, 0.4, bev=0.08), ROCK[1], T((0, 0, 0.2)), 1.0)
    m.add(hewn(1.4, 1.4, 0.5, (1.3, 1.3), bev=0.07), ROCK[0], T((0, 0, 0.65)), 1.0)
    m.add(hewn(1.5, 1.5, 0.14, bev=0.05), PALE, T((0, 0, 0.95)), 1.0)
    niche(m, T((0, -0.665, 0)), 0.36, 0.48, 0.62, 0.84, skulled=False, r=0.035)
    o = T((0, 0, 1.0))
    st, li = ROCK[2], PALE
    # a long coat in deep folds, over greaves
    prof = [(0.47, 0.0), (0.46, 0.25), (0.4, 0.8), (0.33, 1.3), (0.29, 1.52)]
    bm = lathe(curve(prof, 0.2), 28)
    for v in bm.verts:
        a = math.atan2(v.co.y, v.co.x)
        k = 1 + 0.085 * math.sin(a * 9) * max(0, 1 - v.co.z / 1.5)
        v.co.x *= k * 1.1
        v.co.y *= k * 0.82
    m.add(bm, st, o, 1.0)
    m.add(lathe([(0.33, 1.42), (0.37, 1.45), (0.37, 1.55), (0.33, 1.58)], 16), li, o @ S(1.06, 0.8, 1), 1.0)
    chest = lathe(curve([(0.3, 1.5), (0.37, 1.8), (0.43, 2.08), (0.36, 2.32), (0.16, 2.42)], 0.12), 18)
    m.add(chest, ROCK[3], o @ S(1.12, 0.78, 1), 1.0)
    # helm: a closed one with a slit and a broken crest
    m.add(lathe(curve([(0.17, 2.34), (0.2, 2.5), (0.215, 2.68), (0.17, 2.86), (0.0, 2.97)], 0.08), 14), li, o @ S(0.95, 1.08, 1), 1.0)
    m.add(block(0.3, 0.04, 0.035, 0), "#1e1a20", o @ T((0, -0.22, 2.64)), 0.4)
    m.add(block(0.035, 0.04, 0.24, 0), "#1e1a20", o @ T((0, -0.222, 2.54)), 0.4)
    m.add(plate([(-0.2, 2.8), (-0.05, 3.05), (0.16, 3.16), (0.2, 2.96), (0.24, 2.7), (0.1, 2.86)], -0.035, 0.035, 0.012), st, o @ RZ(math.pi / 2), 1.0)
    for s in (-1, 1):
        for i in range(3):                               # shoulder plates
            m.add(lathe([(0.25 - 0.02 * i, -0.06), (0.24 - 0.02 * i, 0.03), (0.15, 0.13), (0, 0.17)], 12), li if i == 0 else st, o @ T((s * (0.47 + 0.05 * i), 0, 2.2 - 0.12 * i)) @ RY(s * (0.45 + 0.12 * i)), 1.0)
        m.add(tube([(s * 0.52, 0, 2.12), (s * 0.6, -0.1, 1.82), (s * 0.56, -0.2, 1.62)], [0.14, 0.12, 0.13], 9), st, o, 1.0)
        m.add(tube([(s * 0.56, -0.2, 1.62), (s * 0.34, -0.42, 1.58), (s * 0.1, -0.52, 1.6)], [0.13, 0.115, 0.09], 9), li, o, 1.0)
        m.add(stone(0.125, 2, 0.9, 3), st, o @ T((s * 0.06, -0.54, 1.6 + 0.07 * s)), 1.0)
        m.add(hewn(0.24, 0.42, 0.16, bev=0.05, cuts=0), li, o @ T((s * 0.2, -0.34, 0.08)), 1.0)
    # the sword he leans on, stone like the rest of him
    m.add(plate([(-0.1, 1.36), (-0.09, 0.3), (0, 0.02), (0.09, 0.3), (0.1, 1.36)], -0.035, 0.035, 0.02), li, o @ T((0, -0.56, 0)), 1.0)
    m.add(hewn(0.66, 0.12, 0.11, bev=0.03, cuts=0, wear=0), st, o @ T((0, -0.56, 1.4)), 1.0)
    m.add(rod(0.045, 0.42, 8), st, o @ T((0, -0.56, 1.42)), 1.0)
    m.add(stone(0.085, 2, 1, 3), li, o @ T((0, -0.56, 1.88)), 1.0)
    # a cloak down his back
    bm = bmesh.new()
    g = [[bm.verts.new(((u * (0.42 + 0.2 * t)), 0.27 + 0.16 * t - 0.16 * u * u + 0.035 * math.sin(u * 11), 2.3 - 2.26 * t)) for u in (i / 7 - 1 for i in range(15))] for t in (j / 7 for j in range(8))]
    for a, b in zip(g, g[1:]):
        for i in range(14):
            bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    m.add(bm, ROCK[1], o, 1.0)
    m.done()


# ---------------- fire bowls, chandeliers, carpet ----------------
def bowl():
    m = Model("king_bowl", 0.7)
    z = 0.0
    for w0, w1, h, c in ((1.15, 1.1, 0.24, ROCK[1]), (0.94, 0.72, 0.24, PALE), (0.66, 0.62, 0.7, ROCK[0]), (0.62, 0.95, 0.42, ROCK[2]), (1.06, 1.06, 0.16, PALE)):
        m.add(hewn(w0, w0, h - 0.01, (w1, w1), bev=0.05), c, T((0, 0, z + h / 2)), 1.0)
        z += h
    for k in range(4):
        niche(m, RZ(k * math.pi / 2) @ T((0, -0.335, 0)), 0.32, 0.56, 0.8, 1.06, r=0.035)
        spike(m, RZ(k * math.pi / 2 + math.pi / 4) @ T((0.62, 0, z - 0.06)), 0.5, 0.085, PALE, 0.35)
    m.add(lathe([(0.12, 0), (0.34, 0.08), (0.5, 0.24), (0.56, 0.42), (0.5, 0.42), (0.42, 0.3), (0, 0.26)], 14), IRONS, T((0, 0, z)), 0.9)
    m.add(lathe([(0.45, 0.33), (0.25, 0.4), (0, 0.42)], 9, 0.2), "#ff6a1c", T((0, 0, z)), 0, True)
    m.done()


def chandelier():
    m = Model("king_chandelier", 0.4, False)
    lights = Model("king_candles", 0.1, False)
    for r, z, n in ((1.35, 0.0, 14), (0.72, 0.62, 8)):
        m.add(lathe([(r, -0.05), (r + 0.05, -0.05), (r + 0.05, 0.06), (r, 0.06), (r, -0.05)], 28), IRONS, T((0, 0, z)), 0.9)
        for i in range(n):
            a = TAU * i / n
            p = Vector((math.cos(a) * (r + 0.02), math.sin(a) * (r + 0.02), z))
            h = R.uniform(0.12, 0.26)
            m.add(lathe([(0.02, 0.04), (0.1, 0.09), (0.1, 0.11), (0, 0.1)], 8), "#5e5c58", T(p), 0.9)
            m.add(lathe([(0.05, 0.1), (0.045, 0.1 + h), (0, 0.1 + h)], 7, 0.2), "#d9caa0", T(p), 0.1)
            lights.add(lathe([(0, 0), (0.022, 0.025), (0.028, 0.055), (0.013, 0.11), (0, 0.16)], 6), "#ffc463", T(p + Vector((0, 0, 0.1 + h))), 0, True)
            if i % 2 == 0:
                spike(m, T(p + Vector((0, 0, -0.03))) @ RX(math.pi), 0.24, 0.035, IRONS)
    for i in range(4):
        a = TAU * i / 4 + 0.4
        q = Vector((math.cos(a), math.sin(a), 0))
        m.add(tube([q * 1.37, q * 0.74 + Vector((0, 0, 0.62)), Vector((0, 0, 1.75))], 0.022, 4), "#50504f", Matrix(), 0.9)
    m.add(tube([(0, 0, 1.7), (0, 0, 5.2)], 0.035, 5), "#50504f", Matrix(), 0.9)
    m.add(lathe([(0, 1.6), (0.12, 1.68), (0.12, 1.78), (0, 1.86)], 8), IRONS, Matrix(), 0.9)
    m.done()
    lights.done()


def carpet(name, L, seed, torn):
    """A runner L long down the hall (toward -y), its far end rotted away."""
    m = Model(name, 0.1)
    bm = bmesh.new()
    W, nx, ny = 3.4, 14, max(8, int(L / 0.55))
    g = []
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            u, y = i / nx * 2 - 1, j / ny
            end = L * (1 - torn * (0.1 + 0.16 * abs(noise.noise(Vector((u * 2.3, seed, 0.3))))))
            start = L * torn * 0.05 * abs(noise.noise(Vector((u * 3.1, seed + 9, 0.3))))
            side = 0.09 * noise.noise(Vector((y * L * 0.8, seed, u)))
            ruck = 0.02 + 0.02 * (1 + noise.noise(Vector((u * 1.5, y * L * 0.7, seed))))
            row.append(bm.verts.new((u * W / 2 + side, -(start + (end - start) * y), ruck)))
        g.append(row)
    for a, b in zip(g, g[1:]):
        for i in range(nx):
            c = (a[i].co + b[i + 1].co) / 2
            if noise.noise(Vector((c.x * 1.1, c.y * 0.8, seed + 4))) < -0.52:
                continue                                 # worn right through
            bm.faces.new((a[i], b[i], b[i + 1], a[i + 1]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")

    def paint(co, base):
        u = abs(co.x) / (W / 2)
        if 0.8 < u < 0.93:
            return lin("#94692a")
        walked = 0.7 + 0.45 * min(1, u * 1.4) + 0.2 * noise.noise(co * 1.3)
        return [c * walked for c in base]
    m.add(bm, "#6e1f1c", Matrix(), 0.8, paint=paint, kind="cloth", along=1)
    m.done()


dais(); throne(); column(); guard(); bowl(); chandelier()
carpet("king_carpet_a", 15.0, 1.0, 1.0)
carpet("king_carpet_b", 17.0, 5.0, 1.0)
door()          # after the rest, so the stones made before it keep their chips
door("boss_door", False)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    print("%-16s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
print("bytes", os.path.getsize(OUT))
