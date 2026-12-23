"""The Buried Court's own models: candles, the wax of centuries, the waxen dead, banners and the Black Throne.

    pip install bpy
    python3 art-src/court/build_wax.py        writes assets/crypt/decor/court_decor.glb

Same conventions as art-src/crypt-decor/build_decor.py, whose brushes it borrows: metres, standing on
z = 0 (hanging ones go down from it), front toward -y, paint and shade in the vertex colours. Faces made with
glow=WAXY get the wax material (assets/shaders/crypt_wax.gdshader), glow=True the shining one."""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-decor"))
import bpy                                              # noqa: E402
import bmesh                                            # noqa: E402
from mathutils import Matrix, Vector, noise             # noqa: E402
from shapes import *                                    # noqa: E402,F403

OUT = os.path.join(HERE, "..", "..", "assets", "crypt", "decor", "court_decor.glb")
WAX, OLD, DEEP = "#cfbb90", "#b39a6c", "#7d6540"        # fresh wax, old wax, and where it lies thick
MARBLE = ["#3a373b", "#322f34", "#454147"]
SILVER, WINE = "#8f8b86", "#4e1622"


def candle(m, p, h, r, lit=True, col=None, runs=3):
    """A fat candle, burned hollow at the top, with wax run down its sides."""
    x, y, z = p
    col = col or R.choice([WAX, WAX, OLD])
    lo, hi = lin(DEEP), lin(col)
    prof = [(r * 1.45, 0), (r * 1.05, 0.07 * h + 0.01), (r * 0.97, 0.85 * h), (r * 1.03, h), (r * 0.7, h - r * 0.1), (0, h - r * 0.5)]
    bm = lathe(prof, 8 if r > 0.06 else 6)
    k = R.uniform(0, 6)
    for v in bm.verts:
        if v.co.z > 0.8 * h:                            # no candle burns down level
            v.co.z += r * 0.5 * math.sin(math.atan2(v.co.y, v.co.x) + k)
    m.add(bm, col, T(p), 0.0, WAXY, paint=lambda co, b: [a + (c - a) * min(1, 0.35 + 0.65 * co.z / h) for a, c in zip(lo, hi)])
    for i in range(runs):
        a = k + TAU * i / runs + R.uniform(-0.5, 0.5)
        L = h * R.uniform(0.3, 0.9)
        q = [Vector((x + math.cos(a) * r * w, y + math.sin(a) * r * w, z + h - L * t)) for w, t in ((0.8, -0.02), (1.02, 0.1), (1.03, 1.0))]
        m.add(tube(q, [r * 0.2, r * 0.26, r * 0.3], 4), col, grain=0.0, glow=WAXY)
    if lit:
        fz = z + h - r * 0.3
        f = min(0.05, 0.022 + r * 0.25)
        m.add(lathe([(0, 0), (f * 0.62, f * 0.7), (f * 0.5, f * 1.5), (0, f * 3.4)], 5), "#ffc060", T((x, y, fz)), 0.0, True)


def pool(m, x, y, h, p=(0, 0, 0), turn=0.0, n=14, col=WAX, lobes=6):
    """Wax that ran out over the floor and set: a smooth low mound with a rounded, lobed edge."""
    off, ph = R.uniform(0, 50), R.uniform(0, 6)
    prof = [(1.0, -0.01), (1.02, 0.16), (0.95, 0.34), (0.82, 0.45), (0.6, 0.62), (0.35, 0.86), (0.0, 1.0)]
    bm = bmesh.new()
    seg = max(12, n + 6)
    rows = []
    for w, z in prof[:-1]:
        row = []
        for i in range(seg):
            a = TAU * i / seg
            e = 1 + (0.16 * math.sin(a * lobes + ph) + 0.3 * noise.noise(Vector((math.cos(a) * 1.7 + off, math.sin(a) * 1.7, 0)))) * w
            row.append(bm.verts.new((math.cos(a) * w * e * x, math.sin(a) * w * e * y, max(-0.01, z * min(h, 0.04 + h * 0.4)) if w > 0.8 else z * h)))
        rows.append(row)
    for a, b in zip(rows, rows[1:]):
        for i in range(seg):
            bm.faces.new((a[i], a[(i + 1) % seg], b[(i + 1) % seg], b[i]))
    top = bm.verts.new((0, 0, h))
    for i in range(seg):
        bm.faces.new((rows[-1][i], rows[-1][(i + 1) % seg], top))
    lo, hi = lin(DEEP), lin(col)
    m.add(bm, col, T(p) @ RZ(turn), 0.0, WAXY, paint=lambda co, b: [a + (c - a) * min(1, 0.55 + 0.6 * noise.noise(co * 3 + Vector((off, 0, 0))) + 0.4 * co.z / max(h, 0.01)) for a, c in zip(lo, hi)])


def drip(m, p, L, r, col=None):
    """Wax hanging: thick at the root, thin, and a fat drop at the end."""
    pts = [Vector((p[0] + 0.01 * math.sin(i * 1.9 + r * 90), p[1] + 0.01 * math.cos(i * 2.3), p[2] - L * t)) for i, t in enumerate((0, 0.12, 0.4, 0.75, 0.92, 0.98, 1.0))]
    m.add(tube(pts, [r * k for k in (2.0, 1.25, 0.85, 0.62, 0.72, 0.5, 0.08)], 7), col or R.choice([WAX, OLD]), grain=0.0, glow=WAXY)


def mantle(m, prof, wob, mat=Matrix(), col=WAX, seg=26, drips=9, L=(0.15, 0.45)):
    """Wax poured over something: a skin of revolution whose lower edge runs down in tongues."""
    ph = R.uniform(0, 6)
    bm = lathe(prof, seg)
    low = min(z for _, z in prof)
    for v in bm.verts:
        a = math.atan2(v.co.y, v.co.x)
        k = 1 + wob * math.sin(a * 5 + ph + v.co.z * 2) + wob * 0.6 * math.sin(a * 9 - ph)
        v.co.x *= k
        v.co.y *= k
        if v.co.z < low + 0.02:
            v.co.z -= 0.12 * (0.5 + 0.5 * math.sin(a * 7 + ph)) ** 2
    lo, hi = lin(DEEP), lin(col)
    m.add(bm, col, mat, 0.0, WAXY, paint=lambda co, b: [x + (y - x) * min(1, max(0.2, 0.75 + 0.6 * noise.noise(co * 4))) for x, y in zip(lo, hi)])
    r = max(w for w, z in prof if z < low + 0.02)
    for i in range(drips):
        a = TAU * i / drips + R.uniform(-0.2, 0.2)
        drip(m, mat @ Vector((math.cos(a) * r * 0.98, math.sin(a) * r * 0.98, low + 0.03)), R.uniform(*L), 0.02, col)


def soldier(m, mat, col="#3c2c30", arms="up"):
    """Someone who stood here while the candles above them dripped: cloak, helm, face and hands under the wax."""
    robe = [(0.27, 0), (0.29, 0.08), (0.24, 0.45), (0.2, 0.85), (0.235, 1.15), (0.25, 1.34), (0.2, 1.46), (0.1, 1.53)]
    bm = lathe(robe, 24)
    for v in bm.verts:
        a = math.atan2(v.co.y, v.co.x)
        k = 1 + 0.09 * math.sin(a * 8 + v.co.z * 1.4) * max(0, 1 - v.co.z / 1.25)
        v.co.x *= k * (1.12 if v.co.z > 1.05 else 1)
        v.co.y *= k * 0.78
    white = lin(WAX)

    def waxed(co, base):
        t = max(0, noise.noise(co * 3.1) * 0.9 + (co.z - 0.9) * 0.45)
        return [a * (1 - min(1, t)) + b * min(1, t) for a, b in zip(base, white)]
    m.add(bm, col, mat, 0.35, paint=waxed)
    skull(m, mat @ T((0, -0.02, 1.62)) @ S(1.12), "#b0a488")
    m.add(lathe([(0.112, 0.0), (0.118, 0.05), (0.1, 0.12), (0.055, 0.175), (0, 0.19)], 18), "#6a645e", mat @ T((0, 0.0, 1.635)), 0.4, paint=waxed)
    m.add(block(0.022, 0.03, 0.12, 0.006), "#6a645e", mat @ T((0, -0.115, 1.6)), 0.4)
    for s in (-1, 1):
        sh = Vector((s * 0.25, 0, 1.36))
        el = Vector((s * 0.36, -0.12, 1.12))
        ha = Vector((s * 0.2, -0.36, 1.42)) if arms == "up" else Vector((s * 0.05, -0.34, 1.06))
        m.add(tube([sh, (sh + el) / 2 + Vector((s * 0.03, 0, 0)), el, (el + ha) / 2, ha], [0.085, 0.08, 0.07, 0.06, 0.045], 9), col, mat, 0.35, paint=waxed)
        m.add(stone(0.055, 2, 0.9, 3), "#b0a488", mat @ T(ha + Vector((0, -0.03, 0.01))), 0.3)
    if arms != "up":
        m.add(block(0.055, 0.018, 0.98, 0.006), "#8a867e", mat @ T((0, -0.38, 0.52)), 0.35)
        m.add(block(0.26, 0.04, 0.045, 0.01), "#6b6248", mat @ T((0, -0.38, 1.02)), 0.35)
        m.add(rod(0.018, 0.2, 8), "#4a3a2c", mat @ T((0, -0.38, 1.03)), 0.35)


def crown(m, mat, r, h, points=9, col=SILVER):
    bm = lathe([(r, 0), (r * 1.03, h * 0.12), (r * 1.0, h * 0.4), (r * 0.97, h * 0.4), (r * 0.97, 0)], 24)
    m.add(bm, col, mat, 0.4)
    for i in range(points):
        a = TAU * i / points
        m.add(lathe([(r * 0.17, 0), (r * 0.13, h * 0.3), (0, h * (0.75 if i % 2 else 1.0))], 5), col, mat @ T((math.cos(a) * r * 0.985, math.sin(a) * r * 0.985, h * 0.36)), 0.4)


def banner(m, w, L, torn):
    """The Court's colours on a pole: wine cloth, a silver crown, and a hem that has rotted into strips."""
    m.add(rod(0.03, w + 0.3, 8), "#4a3a2c", T((0, 0, -0.35)) @ RY(math.pi / 2), 0.4)
    for s in (-1, 1):
        m.add(tube([Vector((s * w * 0.42, 0, 0.02)), Vector((s * w * 0.42, 0, -0.33))], [0.012, 0.012], 5), "#55504a", grain=0.4)
    nx, nz = 12, 14
    dark, cloth, silver = lin("#2a0c14"), lin(WINE), lin(SILVER)
    for side in (1, -1):
        bm = bmesh.new()
        g = []
        for j in range(nz + 1):
            row = []
            for i in range(nx + 1):
                u, v = i / nx * 2 - 1, j / nz
                cut = L * (1 - torn * max(0, noise.noise(Vector((u * 4 + torn * 9, 0, 0))) + 0.45))
                z = -0.35 - cut * v
                yy = 0.05 * math.sin(u * 5 + v * 2) * (0.3 + v) + side * 0.006
                row.append(bm.verts.new((u * w / 2 * (1 - 0.06 * v), yy, z)))
            g.append(row)
        for j in range(nz):
            for i in range(nx):
                q = (g[j][i], g[j][i + 1], g[j + 1][i + 1], g[j + 1][i])
                bm.faces.new(q if side < 0 else q[::-1])

        def paint(co, _):
            u, v = co.x / (w / 2), (-0.35 - co.z) / L
            c = [a + (b - a) * min(1, 0.55 + 0.5 * math.sin(u * 5 + v * 2 + 1.2)) for a, b in zip(dark, cloth)]
            band = abs(abs(u) - 0.82) < 0.09
            cr = 0.24 < v < 0.36 and abs(u) < 0.42 or (0.12 < v < 0.24 and min(abs(u - k) for k in (-0.38, 0, 0.38)) < 0.1)
            return [a * 0.35 + b * 0.65 for a, b in zip(c, silver)] if band or cr else c
        m.add(bm, WINE, grain=0.3, paint=paint)


def build():
    # against the walls
    for k, n, h, rad, r0 in (("a", 9, 0.55, 0.42, 0.055), ("b", 12, 0.34, 0.5, 0.045), ("c", 10, 1.15, 0.52, 0.085)):
        m = Model("candle_cluster_" + k, 0.4)
        pool(m, rad * 1.35, rad * 1.2, 0.1)
        for i in range(n):
            a = TAU * i / n * 2.4 + R.uniform(-0.3, 0.3)
            d = 0.0 if i == 0 else rad * R.uniform(0.35, 0.95)
            hh = h * (1 if i == 0 else R.uniform(0.25, 0.8))
            candle(m, (math.cos(a) * d, math.sin(a) * d, 0.03), hh, r0 * R.uniform(0.75, 1.25), i % 3 != 2, runs=3 if hh > 0.25 else 1)
        m.done()
    for k, x, y, h in (("a", 0.95, 0.7, 0.16), ("b", 0.7, 0.55, 0.12), ("c", 1.25, 0.85, 0.24)):
        m = Model("wax_pool_" + k, 0.3)
        pool(m, x, y, h)
        pool(m, x * 0.5, y * 0.55, h * 1.5, (x * 0.2, -y * 0.1, 0), 0.5, 10, OLD, 4)
        for i in range(3):
            candle(m, (x * 0.2 + R.uniform(-0.2, 0.2), R.uniform(-0.15, 0.15), h * 1.1), R.uniform(0.08, 0.2), 0.045, i == 0, runs=1)
        m.done()
    for k, n, rad, big in (("a", 6, 0.6, 0.32), ("b", 7, 0.75, 0.26)):
        m = Model("rubble_wax_" + k, 0.5)
        rubble(m, n, rad, big, MARBLE, 5)
        for i in range(3):
            p = on_floor(rad * 0.5)
            pool(m, R.uniform(0.16, 0.26), R.uniform(0.15, 0.22), 0.07, (p.x, p.y, big * R.uniform(0.8, 1.05)), R.uniform(0, 6), 6)
            candle(m, (p.x, p.y, big * 1.1), R.uniform(0.08, 0.2), 0.04, i != 1, runs=2)
        m.done()
    m = Model("wax_mound", 0.5)                         # what a hundred years of candles in one spot comes to
    mantle(m, [(0.62, 0.02), (0.55, 0.2), (0.42, 0.45), (0.34, 0.7), (0.27, 0.86), (0.12, 0.93), (0, 0.94)], 0.07, drips=0)
    pool(m, 0.95, 0.85, 0.12)
    for i in range(6):
        a = TAU * i / 6
        candle(m, (math.cos(a) * 0.17, math.sin(a) * 0.17, 0.82), R.uniform(0.1, 0.3), 0.045, i % 2 == 0, runs=2)
    m.done()

    # underfoot
    m = Model("candle_ends", 0.2)
    for i in range(7):
        p = on_floor(0.75)
        candle(m, (p.x, p.y, 0), R.uniform(0.03, 0.09), R.uniform(0.025, 0.04), i == 0, runs=0)
    for _ in range(4):
        p = on_floor(0.8)
        pool(m, R.uniform(0.08, 0.2), R.uniform(0.07, 0.15), 0.015, (p.x, p.y, 0), R.uniform(0, 6), 6)
    m.done()

    # overhead
    for k, n, L in (("a", 12, 1.3), ("b", 16, 0.7)):
        m = Model("wax_hang_" + k, 0.4, False)
        for _ in range(n):
            p = on_floor(0.55, 0.18)
            q = L * R.uniform(0.25, 1) * (1.15 - p.xy.length)
            drip(m, p, q + 0.18, 0.026 + 0.03 * q / L)
        m.done()
    for k, w, L, torn in (("a", 1.1, 2.3, 0.35), ("b", 0.9, 1.7, 0.75)):
        m = Model("banner_" + k, 0.3, False)
        banner(m, w, L, torn)
        m.done()

    # the waxen dead, some reaching and some leaning on a sword
    for k, arms in (("a", "up"), ("b", "down")):
        m = Model("waxen_dead_" + k, 0.4)
        soldier(m, Matrix(), arms=arms)
        mantle(m, [(0.33, 1.02), (0.315, 1.2), (0.285, 1.36), (0.2, 1.48), (0.13, 1.56)], 0.07, S(1.0, 0.84, 1.0), drips=11, L=(0.15, 0.5))
        mantle(m, [(0.135, 1.72), (0.13, 1.8), (0.08, 1.85), (0, 1.865)], 0.05, col=WAX, seg=16, drips=6, L=(0.06, 0.16))
        mantle(m, [(0.52, 0.0), (0.46, 0.07), (0.37, 0.2), (0.31, 0.42), (0.27, 0.6)], 0.09, drips=0, col=OLD)
        candle(m, (0.0, 0.0, 1.84), 0.13, 0.036, True, WAX, 2)
        for s, h in ((-1, 0.1), (1, 0.17)):
            candle(m, (s * 0.21, 0.0, 1.42), h, 0.032, s > 0, WAX, 2)
        for i in range(4):
            a = TAU * i / 4 + 0.7
            candle(m, (math.cos(a) * 0.55, math.sin(a) * 0.5, 0), R.uniform(0.12, 0.35), 0.05, i % 2 == 0, runs=2)
        pool(m, 0.85, 0.75, 0.1)
        m.done()

    # the Black Throne: marble steps, a back as tall as a door, the kings' crowns along it, and wax over everything
    m = Model("black_throne", 0.8)
    for i, (x, y) in enumerate(((3.4, 2.8), (2.7, 2.2), (2.1, 1.7))):
        m.add(block(x, y, 0.2, 0.03, 4, 0.02), MARBLE[i], T((0, 0.1 * i, 0.1 + 0.2 * i)), 1.0)
    st = "#29262b"
    m.add(block(1.15, 0.95, 0.52, 0.05, 3, 0.01), st, T((0, 0.25, 0.86)), 1.0)
    m.add(block(1.3, 0.26, 2.6, 0.05, 4, 0.01), st, T((0, 0.74, 1.9)), 1.0)
    m.add(block(0.8, 0.05, 1.5, 0.02, 3, 0.0), WINE, T((0, 0.6, 1.95)), 0.4)
    for s in (-1, 1):
        m.add(block(0.24, 0.95, 0.42, 0.05, 2, 0.01), st, T((s * 0.62, 0.22, 1.25)), 1.0)
        skull(m, T((s * 0.62, -0.24, 1.55)) @ S(1.1), "#b8ab8c")
        m.add(block(0.3, 0.34, 3.3, 0.05, 4, 0.01), st, T((s * 0.8, 0.76, 2.25)), 1.0)      # a post each side
        for i in range(4):
            m.add(lathe([(0.2, 0), (0.22, 0.04), (0.2, 0.08)], 12), SILVER, T((s * 0.8, 0.76, 1.0 + 0.8 * i)) @ S(1, 1.05, 1), 0.4)
        crown(m, T((s * 0.8, 0.76, 3.9)), 0.17, 0.34)
        for i in range(5):
            candle(m, (s * (0.72 + 0.04 * i), 0.66 + 0.05 * (i % 3), 3.88), 0.1 + 0.05 * (i % 2), 0.03, True, WAX, 0)
        mantle(m, [(0.27, 3.55), (0.25, 3.75), (0.2, 3.9), (0, 3.93)], 0.06, T((s * 0.8, 0.76, 0)), drips=9, L=(0.3, 1.1), seg=18)
        mantle(m, [(0.2, 1.38), (0.17, 1.47), (0, 1.5)], 0.08, T((s * 0.62, 0.45, 0)), drips=7, L=(0.15, 0.5), seg=14)
        for i in range(12):                             # and hundreds more on the steps
            x, y = s * R.uniform(0.75, 1.6), R.uniform(-1.0, 0.8)
            z = 0.2 if abs(x) > 1.33 or y < -0.85 else 0.4 if abs(x) > 1.03 or y < -0.5 else 0.6
            candle(m, (x, y, z), R.uniform(0.12, 0.5), R.uniform(0.035, 0.06), i % 4 != 3, runs=2)
        pool(m, 0.55, 0.5, 0.1, (s * 1.3, -0.55, 0.19), 0.3, 12)
        pool(m, 0.6, 0.5, 0.08, (s * 1.7, -1.1, 0), 0.3, 12, OLD)
    crown(m, T((0, 0.74, 3.2)), 0.36, 0.62, 11)
    for i in range(11):
        drip(m, ((i - 5) * 0.11, 0.6, 3.2), R.uniform(0.2, 1.1), 0.024)
    m.done()


build()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=False, export_animations=False, export_yup=True)
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    print("%-16s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
print("bytes", os.path.getsize(OUT))
