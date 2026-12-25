"""The crypt's built stonework and hangings: pillars, wall pillars, doorways, shelves of skulls, banners, rugs and
chandeliers. Chunky blocks with wide chamfers whose edges are painted pale, like the walls (art-src/crypt-paint).

    pip install bpy              (Blender as a Python module, 5.x)
    python build_masonry.py      writes ../../assets/crypt/decor/crypt_masonry.glb

Fronts look down -y here, which is +z in the game. Wall pieces have their back at y = 0 and reach into the wall
behind it. scripts/crypt_decor.gd places them and tints the stone for each part of the crypt."""
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from shapes import *
from furnishings import BRONZE

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "crypt", "decor", "crypt_masonry.glb")
PI = math.pi
FACES = ["#7f7a88", "#77747f", "#87808c", "#757683"]     # the faces of the blocks
EDGE = 1.75                                                # how much paler a chamfer is than its face
DEEP = "#17131d"
RED, REDDARK, GOLD = "#6e1f22", "#3f161b", "#94723a"
ROOF = 13.0                                                # pillars run on up into any roof


def cut(x, y, z, bev=0.05, taper=0.0, bottom=1.0):
    """A block x by y by z on z = 0, chamfered all round, its faces inset so that the edges can be painted.
    taper: how much wider (above 0) or narrower the top is, in metres each side."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        k = taper if v.co.z > 0 else 0
        v.co = Vector((v.co.x * (x + 2 * k), v.co.y * (y + 2 * k), (v.co.z + 0.5) * z))
        v.co += Vector([R.uniform(-1, 1) * bev * 0.22 for _ in range(3)])      # no two alike
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=bev, segments=1, affect="EDGES")
    face = [f for f in bm.faces if f.calc_area() > 0 and len(f.verts) == 4 and max(abs(c) for c in f.normal) > 0.8 and min(e.calc_length() for e in f.edges) > bev * 1.6]
    edge = bm.verts.layers.float.new("edge")
    for v in bm.verts:
        v[edge] = 1.0
    if face:
        w = min(bev * 1.1, min(min(e.calc_length() for e in f.edges) for f in face) * 0.3)
        bmesh.ops.inset_individual(bm, faces=face, thickness=w)
        for f in face:
            for v in f.verts:
                v[edge] = 0.0
    return bm


def lay(m, bm, col, mat, vary=0.10, kind="stone", grain=0.75, edge=EDGE):
    """Adds a cut() block with its edges painted pale, in broken lines, brighter toward the top."""
    ly = bm.verts.layers.float.get("edge")
    top = max(v.co.z for v in bm.verts)
    low = min(v.co.z for v in bm.verts)
    pale = {}
    for v in bm.verts:
        up = (v.co.z - low) / max(top - low, 1e-4)
        chip = 0.55 + 0.75 * noise.noise(v.co * 3.1 + Vector((R.random() * 0.2, 5, 9)))
        pale[tuple(round(c, 4) for c in v.co)] = v[ly] * (0.45 + 0.55 * up) * max(0.25, chip + 0.35)

    def paint(co, base):
        k = pale.get(tuple(round(c, 4) for c in co), 0)
        up = (co.z - low) / max(top - low, 1e-4)
        return [c * (0.86 + 0.2 * up) * (1 + (edge - 1) * k) for c in base]
    m.add(bm, col, mat, grain, vary=vary, paint=paint, kind=kind)


def stone_at(m, x, y, z, at, bev=0.05, taper=0.0, turn=0.0, col=None):
    lay(m, cut(x, y, z, bev, taper), col or R.choice(FACES), T(at) @ RZ(turn))


def course(m, w, d, h, z, bev, split=0.6, back=0.0):
    """One course of a square pillar: a whole block, or two side by side. back: how far it is set back in y."""
    if R.random() < split:
        a = w * R.uniform(0.36, 0.64)
        g = 0.012
        for x, q in ((-w / 2 + a / 2, a), (a / 2, w - a)):
            stone_at(m, q - g, d + R.uniform(-0.03, 0.03), h - g, (x, back, z), bev)
    else:
        stone_at(m, w, d, h - 0.012, (0, back, z), bev)


def small_skull(m, at, turn=0.0, s=1.5, tilt=0.0):
    """A skull big enough to read from the camera, without teeth."""
    skull_mesh = skulls_lo()
    bm = bmesh.new()
    bm.from_mesh(skull_mesh)

    def paint(co, base):
        k, q = 1.0, Vector((abs(co.x), co.y, co.z))
        for (c, r), front in zip(SOCKETS, (-0.072, -0.082)):
            if _egg(q, c, r) < 0.006:
                k = min(k, max(0.06, 1 - max(0, co.y - front) / 0.008))
        low = 0.6 * max(0, min(1, (-0.01 - co.z) / 0.05))
        return [(c + (e - c) * low) * k for c, e in zip(base, lin(OLDBONE))]
    m.add(bm, "#dccba4", T(at) @ RZ(turn) @ RX(tilt) @ S(s), 0.4, paint=paint, kind="bone")


import shapes
_egg = shapes._egg
_lo = []


def skulls_lo():
    if not _lo:
        tmp = Model("tmp")
        skull(tmp, Matrix(), tris=190)
        _lo.append(shapes._skulls[190])
    return _lo[0]


def flared(m, w, d, z, h, out, back=0.0):
    """A capital: leaves of stone that lean out to a heavy slab."""
    stone_at(m, w + 0.16, d + 0.16, 0.16, (0, back, z), 0.045)
    stone_at(m, w - 0.02, d - 0.02, h, (0, back, z + 0.15), 0.06, out)
    stone_at(m, w + 2 * out + 0.16, d + 2 * out + 0.16, 0.30, (0, back, z + 0.15 + h), 0.075)


def niche(m, y, z, turn=0.0, n=2):
    """A pointed recess in the face of a pillar (at distance y from its axis) with skulls on its sill."""
    M = RZ(turn)
    w, h = 0.50, 0.86
    dark = bmesh.new()
    pts = [(-w / 2, 0), (w / 2, 0), (w / 2, h * 0.5), (0, h), (-w / 2, h * 0.5)]
    dark.faces.new([dark.verts.new((x, -y - 0.012, z + q)) for x, q in pts])
    m.add(dark, DEEP, M, 0.0, kind="plain")
    for s in (-1, 1):                            # the frame: two uprights and two leaning stones
        lay(m, cut(0.10, 0.15, h * 0.52, 0.03), R.choice(FACES), M @ T((s * (w / 2 + 0.04), -y - 0.05, z)))
        a, b = Vector((s * (w / 2 + 0.05), -y - 0.05, z + h * 0.48)), Vector((0, -y - 0.05, z + h + 0.07))
        lay(m, cut(0.10, 0.15, (b - a).length, 0.03), R.choice(FACES), M @ T(a) @ RY(math.atan2(b.x - a.x, b.z - a.z)))
    lay(m, cut(w + 0.30, 0.26, 0.11, 0.035), R.choice(FACES), M @ T((0, -y - 0.09, z - 0.10)))
    if n == 1:
        small_skull(m, M @ Vector((0, -y - 0.10, z + 0.18)), turn + R.uniform(-0.2, 0.2), 2.2)
    else:
        small_skull(m, M @ Vector((-0.12, -y - 0.09, z + 0.15)), turn + 0.25, 1.8)
        small_skull(m, M @ Vector((0.125, -y - 0.13, z + 0.145)), turn - 0.2, 1.75)


def banner(m, y, z, w, h, turn=0.0, sign=True):
    """A torn red hanging from a gilded pole, its top at height z, on a face at distance y."""
    M = RZ(turn)
    nx, nz = 8, 9
    rip = [R.uniform(0.0, 0.32) * h * (0.4 + 0.6 * abs(math.sin(i * 1.9))) for i in range(nx + 1)]

    def grid(side):
        bm = bmesh.new()
        g = []
        for i in range(nx + 1):
            u = i / nx - 0.5
            g.append([bm.verts.new((u * w, -y - 0.055 + side * 0.006 - 0.028 * math.sin(i * 2.4) * (0.3 + j / nz), z - (h - rip[i]) * j / nz)) for j in range(nz + 1)])
        for i in range(nx):
            for j in range(nz):
                q = (g[i][j], g[i][j + 1], g[i + 1][j + 1], g[i + 1][j])
                bm.faces.new(q)
        return bm

    def dye(co, base):
        u, t = abs(co.x) / (w / 2), (z - co.z) / h
        fold = 1 + 0.45 * math.sin(round((co.x / w + 0.5) * nx) * 2.4)
        c = lin(GOLD) if u > 0.92 else base
        return [k * fold * (1.15 - 0.55 * t) for k in c]
    m.add(grid(-1), RED, M, 0.6, paint=dye, kind="cloth", vary=0)
    m.add(tube([(-w / 2 - 0.09, -y - 0.06, z + 0.01), (w / 2 + 0.09, -y - 0.06, z + 0.01)], 0.028, 6), DARKWOOD, M, 0.4, kind="wood")
    for s in (-1, 1):
        m.add(lathe([(0.0, -0.05), (0.045, -0.03), (0.05, 0.03), (0.0, 0.06)], 6), BRONZE, M @ T((s * (w / 2 + 0.11), -y - 0.06, z + 0.01)) @ RY(s * PI / 2), 0.3)
    if sign:                                     # a plain flame, sewn on
        bm = bmesh.new()
        pts = [(0, 0), (0.11, 0.10), (0.10, 0.22), (0.035, 0.30), (0.045, 0.42), (-0.03, 0.31), (-0.10, 0.20), (-0.10, 0.09)]
        k = w / 0.62
        bm.faces.new([bm.verts.new((x * k, -y - 0.105, z - h * 0.52 + q * k)) for x, q in pts])
        m.add(bm, GOLD, M, 0.4, kind="cloth", vary=0)


def pillar(name, kind):
    """A free-standing square pillar, 1.3 m through and as high as any roof."""
    m = Model(name, 0.6)
    stone_at(m, 1.86, 1.86, 0.26, (0, 0, 0), 0.07)
    stone_at(m, 1.62, 1.62, 0.24, (0, 0, 0.25), 0.07, -0.08)
    z = 0.48
    w = 1.26
    rows = [0.62, 0.50, 0.66, 0.52, 0.60, 0.54, 0.62]
    for h in rows:
        course(m, w + R.uniform(-0.03, 0.03), w + R.uniform(-0.03, 0.03), h, z, 0.055)
        z += h
    flared(m, w, w, z, 0.95, 0.34)
    stone_at(m, 1.2, 1.2, ROOF - z - 1.3, (0, 0, z + 1.35), 0.08, col=FACES[3])
    if kind == "skulls":
        for t in range(4):
            niche(m, 0.63, 1.62, t * PI / 2, 2 - t % 2)
    elif kind == "banner":
        for t in (0, 2):
            banner(m, 0.63, z - 0.06, 0.74, 2.5, t * PI / 2)
    m.done()


def wall_pillar(name, kind):
    """Half a pillar standing out of a wall, 0.5 m proud of it and 1 m wide."""
    m = Model(name, 0.6)
    back = 0.45                                  # it runs this far into the rock
    def d(out): return out + back
    def y(out): return (back - out) / 2
    stone_at(m, 1.36, d(0.66), 0.30, (0, y(0.66), 0), 0.07)
    stone_at(m, 1.18, d(0.56), 0.22, (0, y(0.56), 0.29), 0.06, -0.05)
    z = 0.50
    for h in (0.70, 0.54, 0.74, 0.60, 0.72):
        course(m, 0.92 + R.uniform(-0.03, 0.03), d(0.42), h, z, 0.055, 0.35, y(0.42))
        z += h
    flared(m, 0.92, d(0.42), z, 0.85, 0.30, y(0.42))
    stone_at(m, 0.9, d(0.5), 3.4, (0, y(0.5), z + 1.25), 0.07, col=FACES[3])
    if kind == "skulls":
        niche(m, 0.42, 1.72, 0, 2)
    elif kind == "banner":
        banner(m, 0.42, z - 0.04, 0.66, 2.3)
    m.done()


def doorway():
    """The arch of a stair: piers either side of a passage 2.6 m wide, a round head above it. y = 0 is the wall's face."""
    m = Model("doorway", 0.6)
    y0, dep = 0.0, 1.05
    for s in (-1, 1):
        x = s * 1.68
        stone_at(m, 0.98, dep + 0.24, 0.30, (x, y0, 0), 0.07)
        z = 0.29
        for h in (0.62, 0.50, 0.56):
            stone_at(m, 0.74 + R.uniform(-0.02, 0.03), dep + R.uniform(-0.03, 0.03), h - 0.01, (x, y0, z), 0.055)
            z += h
        stone_at(m, 0.96, dep + 0.20, 0.24, (x, y0, z), 0.06)                       # the slab the arch springs from
    spring, r0, r1, n = 2.18, 1.30, 1.98, 9
    for i in range(n):
        a = PI * (i + 0.5) / n
        L = r1 - r0 + (0.16 if i == n // 2 else R.uniform(-0.03, 0.05))
        wide = (r0 + r1) / 2 * PI / n - 0.012
        bm = cut(wide, dep + (0.16 if i == n // 2 else R.uniform(-0.04, 0.04)), L, 0.055)
        for v in bm.verts:                       # a wedge: narrow end inward
            v.co.x *= 1 + (v.co.z / L - 0.5) * (r1 - r0) / ((r0 + r1) / 2) * 0.95
        lay(m, bm, R.choice(FACES), T((0, y0, spring)) @ RY(PI / 2 - a) @ T((0, 0, r0)))
    small_skull(m, Vector((0, -dep / 2 - 0.13, spring + 1.62)), 0, 2.6)
    m.done()


def shelf():
    """A ledge on a wall with a row of skulls under a hood of stone."""
    m = Model("skull_shelf", 0.5, False)
    stone_at(m, 1.7, 0.72, 0.16, (0, 0.04, 1.05), 0.045)
    for s in (-1, 1):
        stone_at(m, 0.22, 0.56, 0.24, (s * 0.58, 0.08, 0.82), 0.04, 0.03)
        stone_at(m, 0.20, 0.62, 0.62, (s * 0.72, 0.09, 1.20), 0.045)
    stone_at(m, 1.86, 0.80, 0.20, (0, 0.04, 1.81), 0.05)
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p) for p in ((-0.66, -0.02, 1.2), (0.66, -0.02, 1.2), (0.66, -0.02, 1.83), (-0.66, -0.02, 1.83))])
    m.add(bm, DEEP, Matrix(), 0, kind="plain")
    x = -0.46
    for i in range(4):
        small_skull(m, Vector((x, -0.15 + R.uniform(-0.03, 0.03), 1.33)), R.uniform(-0.35, 0.35), R.uniform(1.4, 1.65), R.uniform(-0.08, 0.08))
        x += 0.31
    small_skull(m, Vector((-0.30, -0.13, 1.54)), 0.2, 1.4, 0.1)
    m.done()


def rug(name, L, W):
    """A long worn carpet with a gold border, lying a finger's breadth over the floor, its hem curled and torn."""
    m = Model(name, 0.2)
    # the border's inner line is two rows of points close together, so its gold ends in a clean edge
    us = [-1, -0.86, -0.85, -0.5, -0.17, 0.17, 0.5, 0.85, 0.86, 1]
    e = 1 - 0.14 * W / L
    vs = [-1, -e, -e + 0.004] + [(-1 + 2 * j / 14) * (e - 0.05) for j in range(15)] + [e - 0.004, e, 1]
    bm = bmesh.new()
    g = []
    for u in us:
        row = []
        for v in vs:
            x = u * W / 2 + 0.10 * noise.noise(Vector((v * 2.6, 0, 1.7)))
            y = v * L / 2 + (0.30 * noise.noise(Vector((u * 5, v * 3, 4.4))) if abs(v) == 1 else 0)
            row.append(bm.verts.new((x, y, 0.022 + 0.03 * max(0, noise.noise(Vector((x * 1.7, y * 1.3, 8)))))))
        g.append(row)
    gilt = {tuple(round(c, 4) for c in g[i][j].co) for i in range(len(us)) for j in range(len(vs)) if abs(us[i]) > 0.855 or abs(vs[j]) > e - 0.002}
    for i in range(len(us) - 1):
        for j in range(len(vs) - 1):
            bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))

    def dye(co, base):
        worn = 0.75 + 0.5 * noise.noise(co * 1.3) + 0.2 * noise.noise(co * 4)
        c = lin(GOLD) if tuple(round(q, 4) for q in co) in gilt else base
        return [k * worn for k in c]
    m.add(bm, REDDARK, Matrix(), 0.6, paint=dye, kind="cloth", vary=0)
    m.done()


def chandelier():
    """An iron wheel of candles on a chain. Its top (z = 0) hangs from the roof; the wheel is 3.2 m below."""
    m = Model("chandelier", 0.3, False)
    z = -3.2
    m.add(tube([(0, 0, 0.6), (0, 0, z + 0.75)], 0.022, 5), IRON, grain=0.3)
    for r, h, n in ((0.78, z, 10), (0.40, z + 0.34, 5)):
        m.add(lathe([(r - 0.035, -0.04), (r + 0.035, -0.04), (r + 0.035, 0.04), (r - 0.035, 0.04), (r - 0.035, -0.04)], 20), IRON, T((0, 0, h)), 0.3)
        for i in range(n):
            a = TAU * i / n
            p = Vector((math.cos(a) * r, math.sin(a) * r, h + 0.04))
            m.add(lathe([(0.0, 0), (0.06, 0.0), (0.075, 0.03)], 6), IRON, T(p), 0.3)
            tall = R.uniform(0.10, 0.17)
            m.add(lathe([(0.03, 0), (0.026, tall), (0, tall)], 6), "#d9caa0", T(p), 0.1, kind="plain")
            m.add(lathe([(0.0, 0), (0.020, 0.03), (0.0, 0.10)], 5), "#ffb45a", T(p + Vector((0, 0, tall))), 0, True)
        for i in range(4):
            a = TAU * i / 4 + 0.4
            m.add(tube([(math.cos(a) * r, math.sin(a) * r, h), (0, 0, z + 0.8)], 0.014, 4), IRON, grain=0.3)
    m.done()


pillar("pillar_skulls", "skulls")
pillar("pillar_banner", "banner")
pillar("pillar_plain", "")
wall_pillar("wall_pillar_skulls", "skulls")
wall_pillar("wall_pillar_banner", "banner")
wall_pillar("wall_pillar_plain", "")
doorway()
shelf()
rug("rug_long", 6.4, 2.3)
rug("rug_short", 3.4, 2.0)
chandelier()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    print("%-20s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
