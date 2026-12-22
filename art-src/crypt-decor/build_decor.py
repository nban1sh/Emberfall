"""Models that dress the crypt floors: rubble, bones, urns, coffins, gaol straw and irons, cave
flowstone and mushrooms, vault basalt and embers. Everything is made here from scratch.

    pip install bpy            (Blender as a Python module, 5.x)
    python build_decor.py      writes ../../assets/crypt/decor/crypt_decor.glb

One object per model, standing on z = 0 in metres (hanging ones start at z = 0 and go down).
Vertex colour rgb is the paint with ambient shade baked in, alpha how much stone grain the game adds
(scripts/crypt_decor.gd). Faces with the "glow" material shine.
"""
import math, os, random, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "crypt", "decor", "crypt_decor.glb")
bpy.ops.wm.read_factory_settings(use_empty=True)
MATS = [bpy.data.materials.new("decor"), bpy.data.materials.new("glow")]
R = random.Random(7)
T, S = Matrix.Translation, lambda x, y=None, z=None: Matrix.Diagonal((x, x if y is None else y, x if z is None else z, 1))
RX, RY, RZ = (lambda a: Matrix.Rotation(a, 4, "X")), (lambda a: Matrix.Rotation(a, 4, "Y")), (lambda a: Matrix.Rotation(a, 4, "Z"))
TAU = math.tau


def lin(h):
    return tuple(((c / 12.92) if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4) for c in (int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)))


class Model:
    def __init__(self, name, ao=0.5, ground=True):
        self.name, self.ao, self.ground = name, ao, ground
        self.v, self.f, self.c, self.g = [], [], [], []

    def add(self, bm, col, m=Matrix(), grain=0.4, glow=False, vary=0.08, paint=None):
        base = lin(col)
        o = len(self.v)
        bm.verts.index_update()
        k = 1 + R.uniform(-vary, vary)
        for v in bm.verts:
            p = m @ v.co
            c = base if paint is None else paint(v.co, base)
            n = 1 + 0.16 * noise.noise(p * 5.0)
            self.v.append(p)
            self.c.append([min(1, x * k * (1 if glow else n)) for x in c] + [grain])
        flip = m.determinant() < 0
        for f in bm.faces:
            idx = [o + v.index for v in f.verts]
            self.f.append(idx[::-1] if flip else idx)
            self.g.append(glow)
        bm.free()
        return self

    def done(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        for m in MATS:
            me.materials.append(m)
        for p, g in zip(me.polygons, self.g):
            p.material_index = 1 if g else 0
            p.use_smooth = True
        me.update()
        me.set_sharp_from_angle(angle=math.radians(38))
        # ambient shade: how much of the sky each vertex sees
        tv, tf = list(self.v), list(self.f)
        if self.ground:
            o = len(tv)
            tv += [Vector((x, y, 0)) for x, y in ((-9, -9), (9, -9), (9, 9), (-9, 9))]
            tf.append([o, o + 1, o + 2, o + 3])
        tree = BVHTree.FromPolygons(tv, tf)
        rr = random.Random(3)
        dirs = []
        while len(dirs) < 22:
            d = Vector((rr.gauss(0, 1), rr.gauss(0, 1), rr.gauss(0, 1))).normalized()
            dirs.append(d)
        glowv = {i for f, g in zip(self.f, self.g) if g for i in f}
        ca = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        for i, v in enumerate(me.vertices):
            r, g, b, a = self.c[i]
            if i not in glowv:
                n = v.normal
                hit = tot = 0
                for d in dirs:
                    w = d.dot(n)
                    if w < 0:
                        d, w = -d, -w
                    tot += w
                    h = tree.ray_cast(v.co + n * 0.012, d, self.ao)
                    if h[0] is not None:
                        hit += w * (1 - h[3] / self.ao * 0.6)
                s = max(0.16, 1 - 1.05 * hit / max(tot, 1e-5))
                r, g, b = r * s, g * s, b * s
            ca.data[i].color = (r, g, b, a)
        me.color_attributes.active_color = ca
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


# ---------------- shapes ----------------
def rough(bm, amt, freq=2.0, seed=None):
    off = Vector((R.uniform(0, 99),) * 3)
    bm.normal_update()
    for v in bm.verts:
        v.co += v.normal * amt * noise.noise(v.co * freq + off)
    return bm


def stone(r=0.3, sub=2, flat=0.7, cuts=7):
    """A worn block of stone: a ball cut by planes, its edges softened."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0)
    for _ in range(cuts):
        n = Vector((R.gauss(0, 1), R.gauss(0, 1), R.gauss(0, 0.8))).normalized()
        d = R.uniform(0.5, 0.82)
        for v in bm.verts:
            over = v.co.dot(n) - d
            if over > 0:
                v.co -= n * over * 0.93
    sx, sy = R.uniform(0.8, 1.25), R.uniform(0.8, 1.25)
    for v in bm.verts:
        v.co = Vector((v.co.x * sx, v.co.y * sy, v.co.z * flat)) * r
    return rough(bm, r * 0.12, 2.2 / r)


def block(x, y, z, bev=0.03, cuts=0, wear=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * x, v.co.y * y, v.co.z * z))
    if cuts:
        bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    if bev > 0:
        ed = [e for e in bm.edges if e.is_manifold and e.calc_face_angle() > 0.5]
        bmesh.ops.bevel(bm, geom=ed, offset=min(bev, min(x, y, z) * 0.45), segments=1 if min(x, y, z) < 0.06 else 2, affect="EDGES", profile=0.6)
    if wear:
        rough(bm, wear, 3.0)
    return bm


def lathe(prof, seg=16, wob=0.0, gap=None):
    """Turn a profile of (radius, height) round the z axis. gap(angle, height) True leaves a hole."""
    bm = bmesh.new()
    off = R.uniform(0, 50)
    rings = []
    for r, h in prof:
        ring = []
        for s in range(seg):
            a = TAU * s / seg
            k = r * (1 + wob * noise.noise(Vector((math.cos(a) * 1.7 + off, math.sin(a) * 1.7, h * 2.0))))
            ring.append(bm.verts.new((k * math.cos(a), k * math.sin(a), h)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for s in range(seg):
            if gap and gap(TAU * (s + 0.5) / seg, (prof[i][1] + prof[i + 1][1]) / 2):
                continue
            t = (s + 1) % seg
            bm.faces.new((rings[i][s], rings[i][t], rings[i + 1][t], rings[i + 1][s]))
    if prof[0][0] > 0.004 and not gap:
        bm.faces.new(rings[0][::-1])
    if prof[-1][0] > 0.004 and not gap:
        bm.faces.new(rings[-1])
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=0.0015)
    return bm


def rod(r, h, seg=8, r2=None):
    return lathe([(r, 0), (r if r2 is None else r2, h)], seg)


def tube(pts, rad, seg=6):
    """A tube along points; rad a number or one radius per point."""
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        p = Vector(p)
        d = (Vector(pts[min(i + 1, len(pts) - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
        u = d.cross(Vector((0.31, 0.77, 0.55))).normalized()
        w = d.cross(u)
        r = rad if isinstance(rad, (int, float)) else rad[i]
        rings.append([bm.verts.new(p + (u * math.cos(TAU * s / seg) + w * math.sin(TAU * s / seg)) * r) for s in range(seg)])
    for a, b in zip(rings, rings[1:]):
        for s in range(seg):
            bm.faces.new((a[s], a[(s + 1) % seg], b[(s + 1) % seg], b[s]))
    bm.faces.new(rings[0][::-1])
    bm.faces.new(rings[-1])
    return bm


def ring_link(r=0.06, t=0.014, long=1.5):
    pts = [(math.cos(a) * r, 0, math.sin(a) * r * long) for a in (TAU * i / 8 for i in range(9))]
    return tube(pts, t, 4)


def between(a, b):
    a, b = Vector(a), Vector(b)
    return T(a) @ (b - a).to_track_quat("Z", "Y").to_matrix().to_4x4()


# ---------------- pieces ----------------
STONE = ["#8d8578", "#7d766b", "#99907f", "#857c70"]
BONE = "#ada184"
WOOD, DARKWOOD = "#6b4b2e", "#46301f"
IRON, RUST = "#4b4742", "#6a4630"


def on_floor(r, h=0.0):
    a, d = R.uniform(0, TAU), r * math.sqrt(R.random())
    return Vector((math.cos(a) * d, math.sin(a) * d, h))


def spin():
    return RZ(R.uniform(0, TAU)) @ RX(R.uniform(-0.3, 0.3)) @ RY(R.uniform(-0.3, 0.3))


def rubble(m, n, rad, big, cols, small=8):
    for i in range(n):
        r = big * (1 - 0.65 * i / n) * R.uniform(0.8, 1.15)
        p = on_floor(rad * (0.35 + 0.65 * i / n))
        p.z = r * 0.32 + (big * 0.55 if 0 < i < n * 0.3 else 0)
        m.add(stone(r, 2 if r > 0.17 else 1), R.choice(cols), T(p) @ spin(), 1.0)
    for _ in range(small):
        r = R.uniform(0.03, 0.075)
        m.add(stone(r, 1, cuts=4), R.choice(cols), T(on_floor(rad * 1.35, r * 0.3)) @ spin(), 1.0)
    return m


def flag(m, x, y, col, mat):
    """One broken paving slab: an uneven polygon of worn stone."""
    bm = bmesh.new()
    k = R.choice([5, 6, 7])
    pts = []
    for i in range(k):
        a = TAU * (i + R.uniform(-0.28, 0.28)) / k
        pts.append(bm.verts.new((math.cos(a) * x * R.uniform(0.75, 1.1), math.sin(a) * y * R.uniform(0.75, 1.1), 0)))
    f = bm.faces.new(pts)
    top = bmesh.ops.extrude_face_region(bm, geom=[f])["geom"]
    for v in top:
        if isinstance(v, bmesh.types.BMVert):
            v.co.z += 0.09
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.022, segments=2, affect="EDGES", profile=0.6)
    m.add(rough(bm, 0.012, 6), col, mat, 1.0)


def bone(m, a, b, r=0.022, col=BONE):
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    prof = [(0.0, -r * 1.4), (r * 1.5, -r), (r * 1.75, r * 0.4), (r * 1.1, r * 2.2), (r * 0.8, L * 0.5), (r * 1.1, L - r * 2.2), (r * 1.75, L - r * 0.4), (r * 1.5, L + r), (0.0, L + r * 1.4)]
    m.add(lathe(prof, 7), col, between(a, b), 0.35)


def skull(m, mat, col=BONE, sub=3):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1)
    eyes = [Vector((-0.36, -0.86, 0.02)), Vector((0.36, -0.86, 0.02))]
    for v in bm.verts:
        c = v.co.copy()
        x, y, z = c.x * 0.078, c.y * 0.1, c.z * 0.085
        if c.y < -0.1 and c.z < 0.1:            # face: narrower and flatter toward the jaw
            k = min(1, (0.1 - c.z) * 1.1)
            x *= 1 - 0.3 * k
            y = y * (1 - 0.12 * k) - 0.004
        if c.z < -0.45:
            z = -0.05 - (-0.45 - c.z) * (0.05 if c.y < 0 else 0.0)
        for e in eyes:                          # sockets
            d = (c - e).length
            if d < 0.34:
                y += 0.042 * (1 - (d / 0.34) ** 2)
        d = (c - Vector((0, -0.95, -0.32))).length
        if d < 0.17:
            y += 0.024 * (1 - d / 0.17)
        v.co = (x, y, z)

    def paint(co, base):
        dark = 1.0
        for sx in (-1, 1):
            d = math.hypot(co.x - sx * 0.028, co.z - 0.002)
            if co.y < -0.03 and d < 0.024:
                dark = min(dark, 0.1 + 0.5 * max(0, d - 0.012) / 0.012)
        if co.y < -0.05 and math.hypot(co.x, (co.z + 0.027) * 0.8) < 0.011:
            dark = 0.15
        return [c * dark for c in base]
    m.add(bm, col, mat, 0.3, paint=paint)
    for i in range(6):                          # teeth
        a = (i - 2.5) * 0.3
        m.add(block(0.011, 0.01, 0.022, 0.003), "#d8cdae", mat @ T((math.sin(a) * 0.036, -0.066 - 0.022 * math.cos(a), -0.066)), 0.1)
    return m


def ribs(m, mat, n=6):
    m.add(tube([(0, y * 0.075, 0.035 + 0.02 * math.sin(y)) for y in range(n + 2)], 0.022, 6), BONE, mat, 0.35)
    for i in range(n):
        for s in (-1, 1):
            w = 0.15 * math.sin(math.pi * (i + 1.4) / (n + 1.6)) + 0.03
            if R.random() < 0.14:
                continue
            pts = [(s * w * math.sin(a) * 1.15, 0.06 + i * 0.075 + 0.03 * math.sin(a), 0.03 + w * (1 - math.cos(a)) * 0.95) for a in (math.pi * k / 7 * 0.93 for k in range(8))]
            m.add(tube(pts, [0.013, 0.014, 0.014, 0.013, 0.012, 0.011, 0.01, 0.007], 5), BONE, mat, 0.35)


def candle(m, p, h, r=0.035):
    prof = [(r * 1.9, 0), (r * 1.5, 0.012), (r * 1.08, 0.03), (r, h * 0.5), (r * 1.06, h * 0.85), (r * 0.9, h), (r * 0.55, h - 0.012), (0, h - 0.014)]
    m.add(lathe(prof, 10, 0.25), "#d9caa0", T(p), 0.05)
    m.add(lathe([(0.0, 0), (0.011, 0.012), (0.014, 0.028), (0.007, 0.055), (0, 0.078)], 7), "#ffc463", T(Vector(p) + Vector((0, 0, h - 0.004))), 0, True)


URNS = {
    "a": [(0.13, 0), (0.15, 0.03), (0.22, 0.16), (0.26, 0.32), (0.235, 0.46), (0.15, 0.55), (0.12, 0.6), (0.165, 0.65), (0.16, 0.67), (0.11, 0.63), (0.09, 0.5), (0, 0.46)],
    "b": [(0.12, 0), (0.16, 0.05), (0.27, 0.14), (0.31, 0.25), (0.27, 0.36), (0.2, 0.41), (0.22, 0.45), (0.21, 0.47), (0.15, 0.43), (0.0, 0.36)],
    "c": [(0.09, 0), (0.1, 0.03), (0.14, 0.2), (0.16, 0.42), (0.13, 0.58), (0.07, 0.68), (0.065, 0.76), (0.1, 0.81), (0.095, 0.825), (0.05, 0.79), (0, 0.74)]}


def urn(name, key, col, band):
    m = Model(name)
    prof = URNS[key]
    top = max(h for _, h in prof)

    def paint(co, base):
        z = co.z / top
        return lin(band) if (0.5 < z < 0.58 or 0.27 < z < 0.31) else base
    prof2 = []
    for (r0, h0), (r1, h1) in zip(prof, prof[1:]):
        k = max(1, int(abs(h1 - h0) / 0.045))
        prof2 += [(r0 + (r1 - r0) * i / k, h0 + (h1 - h0) * i / k) for i in range(k)]
    m.add(lathe(prof2 + [prof[-1]], 18, 0.02), col, grain=0.5, paint=paint)
    return m


def cof_body(m, L=2.1, W=0.95, H=0.72):
    c = "#8f877a"
    m.add(block(W + 0.22, L + 0.22, 0.14, 0.03, 3, 0.02), c, T((0, 0, 0.07)), 1.0)
    m.add(block(W, L, H - 0.14, 0.025, 4, 0.02), c, T((0, 0, 0.14 + (H - 0.14) / 2)), 1.0)
    for s in (-1, 1):                            # pilasters and arched panels down the sides
        for i in range(4):
            y = (i - 1.5) * L / 3.25
            m.add(block(0.07, 0.13, H - 0.2, 0.02), "#a0988a", T((s * W / 2, y, 0.14 + (H - 0.2) / 2)), 1.0)
        for i in range(3):
            y = (i - 1) * L / 3.25
            m.add(block(0.035, 0.34, 0.3, 0.012), "#6f685d", T((s * (W / 2 + 0.005), y, 0.42)), 1.0)
            m.add(lathe([(0.1, 0), (0.1, 0.025), (0.065, 0.035), (0.06, 0.02), (0, 0.02)], 12), "#a0988a", T((s * (W / 2 + 0.02), y, 0.42)) @ RY(s * math.pi / 2), 0.8)


def cof_lid(m, mat, L=2.1, W=0.95):
    c = "#9a9284"
    m.add(block(W + 0.16, L + 0.16, 0.12, 0.035, 4, 0.02), c, mat @ T((0, 0, 0.06)), 1.0)
    bm = block(W - 0.12, L - 0.1, 0.12, 0.05, 3, 0.012)
    m.add(bm, "#8b8376", mat @ T((0, 0, 0.16)), 1.0)
    # the carved figure: head on a pillow, folded arms, a sword down the body
    m.add(block(0.42, 0.26, 0.08, 0.035), c, mat @ T((0, L * 0.38, 0.25)), 0.9)
    m.add(lathe([(0, -0.13), (0.08, -0.1), (0.105, 0), (0.085, 0.09), (0, 0.13)], 12), "#a9a193", mat @ T((0, L * 0.37, 0.32)) @ RX(math.pi / 2), 0.7)
    m.add(rough(lathe([(0, -0.72), (0.14, -0.66), (0.17, -0.3), (0.2, 0.1), (0.25, 0.42), (0.19, 0.55), (0, 0.6)], 14), 0.01, 5), c, mat @ T((0, -0.05, 0.22)) @ S(1, 1, 0.62) @ RX(-math.pi / 2), 0.9)
    m.add(block(0.055, 1.0, 0.04, 0.012), "#b0a898", mat @ T((0, -0.28, 0.37)), 0.7)
    m.add(block(0.3, 0.055, 0.045, 0.012), "#b0a898", mat @ T((0, 0.2, 0.385)), 0.7)
    for s in (-1, 1):
        m.add(tube([(s * 0.24, 0.36, 0.3), (s * 0.27, 0.12, 0.33), (s * 0.05, 0.12, 0.4)], [0.06, 0.055, 0.045], 8), c, mat, 0.9)


def basalt(m, n, rad, hmax):
    for i in range(n):
        a, d = R.uniform(0, TAU), 0 if i == 0 else rad * math.sqrt(R.random())
        r = R.uniform(0.15, 0.24)
        h = hmax * (1 - 0.7 * d / rad) * R.uniform(0.65, 1.1)
        bm = lathe([(r, 0), (r, h * 0.5), (r * 0.98, h - 0.04), (r * 0.8, h)], 6)
        m.add(bm, R.choice(["#3b3836", "#33302f", "#454140"]), T((math.cos(a) * d, math.sin(a) * d, -0.02)) @ RX(R.uniform(-0.07, 0.07)) @ RY(R.uniform(-0.07, 0.07)) @ RZ(R.uniform(0, 1)), 1.0)


def shard(m, p, h, r, lean, col, glow=False, grain=0.3):
    bm = lathe([(r * 0.8, 0), (r, h * 0.3), (r * 0.72, h * 0.72), (0, h)], 6, 0.35)
    m.add(bm, col, T(p) @ RZ(R.uniform(0, TAU)) @ RX(lean), grain, glow)


def drip(m, p, h, r, col="#a3927a", down=False):
    """Flowstone: a drip cone with soft ribs and a melted foot."""
    n = max(5, int(h / 0.16))
    prof = []
    for i in range(n + 1):
        t = i / n
        k = r * ((1 - t) ** 0.8 * 0.72 + 0.045) * (1 + 0.12 * math.sin(t * h * 13 + r * 40))
        k += r * 0.75 * max(0, 1 - t * 5) ** 2
        prof.append((k, t * h))
    prof.append((0, h + 0.02))
    mat = T(p) @ (RX(math.pi) if down else Matrix())
    dark = "#6d6152"

    def paint(co, base):
        t = min(1, co.z / h)
        d = lin(dark)
        return [d[i] + (base[i] - d[i]) * (0.25 + 0.75 * t) for i in range(3)]
    m.add(lathe(prof, 11, 0.22), col, mat, 0.8, paint=paint)


def shroom(m, p, h, r, cap="#1f8f86"):
    b = Vector((R.uniform(-0.12, 0.12), R.uniform(-0.12, 0.12), 0)) * h
    m.add(tube([p, Vector(p) + b * 0.4 + Vector((0, 0, h * 0.5)), Vector(p) + b + Vector((0, 0, h))], [h * 0.07 + 0.012, h * 0.045 + 0.01, h * 0.05 + 0.01], 7), "#c9bfa2", grain=0.15)
    prof = [(r * 0.12, 0.0), (r * 0.7, -r * 0.05), (r, -r * 0.12), (r * 1.02, -r * 0.05), (r * 0.86, r * 0.22), (r * 0.5, r * 0.44), (0, r * 0.52)]
    top = T(Vector(p) + b + Vector((0, 0, h))) @ RX(R.uniform(-0.2, 0.2))
    m.add(lathe(prof[3:], 12, 0.08), cap, top, 0.1)
    m.add(lathe(prof[:4], 12, 0.0), "#6ff0dc", top, 0, True)


def barrel(m, mat, broken=False):
    n = 14
    for i in range(n):
        if broken and i in (2, 3, 4, 9):
            continue
        a = TAU * i / n
        pts = []
        w = 0.165
        for k in range(6):
            t = k / 5
            rr = 0.33 + 0.075 * math.sin(math.pi * t)
            pts.append((rr, t * 0.92))
        bm = bmesh.new()
        rows = []
        for rr, z in pts:
            ww = w * rr / 0.4 * 0.5
            rows.append([bm.verts.new(c) for c in ((rr - 0.03, -ww, z), (rr + 0.006, -ww, z), (rr + 0.012, 0, z), (rr + 0.006, ww, z), (rr - 0.03, ww, z))])
        for q, s in zip(rows, rows[1:]):
            for j in range(5):
                bm.faces.new((q[j], q[(j + 1) % 5], s[(j + 1) % 5], s[j]))
        bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
        m.add(bm, R.choice([WOOD, "#5e4128", "#745434"]), mat @ RZ(a), 0.45, vary=0.12)
    for z, rr in ((0.1, 0.372), (0.3, 0.408), (0.62, 0.408), (0.82, 0.372)):
        m.add(lathe([(rr, z - 0.025), (rr + 0.016, z - 0.025), (rr + 0.016, z + 0.025), (rr, z + 0.025)], 20), IRON, mat, 0.3)
    if not broken:
        m.add(lathe([(0.335, 0.86), (0, 0.861)], 16), "#5e4128", mat, 0.5)


def crate(m, mat, s=0.7):
    for ax in range(3):
        for sg in (-1, 1):
            rot = [Matrix(), RX(math.pi / 2), RY(math.pi / 2)][ax]
            f = mat @ T((0, 0, s / 2)) @ rot @ T((0, 0, sg * (s / 2 - 0.03)))
            for i in range(4):
                m.add(block(s * 0.235, s * 0.94, 0.035, 0.008), R.choice([WOOD, "#745434", "#5e4128"]), f @ T(((i - 1.5) * s * 0.243, 0, 0)), 0.45, vary=0.14)
            for e in (-1, 1):
                m.add(block(s, s * 0.13, 0.05, 0.012), "#54391f", f @ T((0, e * s * 0.43, sg * 0.025)), 0.45)


def straw(m, n, rad, h):
    for _ in range(n):
        p = on_floor(rad)
        L = R.uniform(0.16, 0.42)
        a = R.uniform(0, TAU)
        k = 1 - p.length / rad
        z = R.uniform(0.01, 0.03 + h * k)
        d = Vector((math.cos(a), math.sin(a), R.uniform(-0.25, 0.3))) * L
        q = p + Vector((0, 0, z))
        bm = bmesh.new()
        w = Vector((-math.sin(a), math.cos(a), 0)) * 0.008
        up = Vector((0, 0, 0.008))
        va = [bm.verts.new(q + o) for o in (w, -w, up)]
        vb = [bm.verts.new(q + d + o) for o in (w, -w, up)]
        for i in range(3):
            bm.faces.new((va[i], va[(i + 1) % 3], vb[(i + 1) % 3], vb[i]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        for v in bm.verts:
            v.co.z = max(v.co.z, 0.004)
        m.add(bm, R.choice(["#b59a55", "#9b8247", "#c6ad69", "#86703c"]), grain=0.1, vary=0.2)


def mound(m, r, h, col, grain=0.8, seg=20):
    prof = [(r * k, h * (1 - k * k) ** 1.6) for k in (1, 0.92, 0.8, 0.62, 0.42, 0.2)] + [(0, h)]
    m.add(lathe(prof, seg, 0.28), col, T((0, 0, -0.01)), grain)


def chain(m, p, n, col=IRON, sc=1.0):
    for i in range(n):
        m.add(ring_link(0.045 * sc, 0.012 * sc), col, T(Vector(p) + Vector((0, 0, -(i + 0.5) * 0.105 * sc))) @ RZ((i % 2) * math.pi / 2 + 0.2), 0.3)


# ---------------- the list ----------------
def build():
    for k, (n, rad, big) in {"a": (6, 0.55, 0.3), "b": (8, 0.75, 0.26), "c": (4, 0.4, 0.36)}.items():
        rubble(Model("rubble_" + k), n, rad, big, STONE).done()
    for k in "ab":
        m = Model("pebbles_" + k, 0.2)
        for _ in range(16):
            r = R.uniform(0.025, 0.08)
            m.add(stone(r, 1, 0.6, 4), R.choice(STONE), T(on_floor(0.85, r * 0.25)) @ spin(), 1.0)
        m.done()
    for k in "ab":
        m = Model("slabs_" + k, 0.35)
        for i in range(4):
            a = TAU * i / 4 + R.uniform(-0.3, 0.3)
            flag(m, R.uniform(0.3, 0.42), R.uniform(0.24, 0.34), R.choice(STONE), T((math.cos(a) * 0.45, math.sin(a) * 0.45, -0.035 + 0.02 * i)) @ RZ(a) @ RX(R.uniform(-0.14, 0.14)) @ RY(R.uniform(-0.14, 0.14)))
        for _ in range(7):
            r = R.uniform(0.03, 0.07)
            m.add(stone(r, 1, cuts=4), R.choice(STONE), T(on_floor(0.8, r * 0.3)) @ spin(), 1.0)
        m.done()

    # bones
    skull(Model("skull", 0.12), T((0, 0, 0.082)) @ RZ(0.5) @ RX(-0.12)).done()
    for k in "ab":
        m = Model("bones_" + k, 0.2)
        for _ in range(7):
            p = on_floor(0.5, 0.035)
            a, L = R.uniform(0, TAU), R.uniform(0.2, 0.42)
            bone(m, p, p + Vector((math.cos(a) * L, math.sin(a) * L, R.uniform(0, 0.03))), R.uniform(0.014, 0.024), R.choice([BONE, "#978b6e", "#bbb092"]))
        skull(m, T((0.12, -0.2, 0.075)) @ RZ(R.uniform(0, 6)) @ RX(0.35))
        if k == "b":
            ribs(m, T((-0.25, 0.1, 0.0)) @ RZ(1.1), 5)
        m.done()
    m = Model("bone_heap", 0.4)
    mound(m, 0.72, 0.3, "#5d5344")
    for i in range(34):
        p = on_floor(0.68)
        z = 0.3 * (1 - (p.length / 0.72) ** 2) ** 1.6 + 0.02
        a, L = R.uniform(0, TAU), R.uniform(0.2, 0.42)
        bone(m, p + Vector((0, 0, z)), p + Vector((math.cos(a) * L, math.sin(a) * L, max(0.03, z + R.uniform(-0.14, 0.1)))), R.uniform(0.014, 0.025), R.choice([BONE, "#978b6e", "#bbb092"]))
    for i in range(7):
        p = on_floor(0.5)
        z = 0.3 * (1 - (p.length / 0.72) ** 2) ** 1.6 + 0.085
        skull(m, T((p.x, p.y, z)) @ RZ(R.uniform(0, 6)) @ RX(R.uniform(-0.5, 0.4)))
    m.done()
    m = Model("remains", 0.25)                  # someone who sat down here and never got up
    ribs(m, T((0, -0.1, 0.03)), 7)
    skull(m, T((0.05, 0.6, 0.08)) @ RZ(2.6) @ RX(0.2))
    m.add(rough(block(0.24, 0.13, 0.09, 0.035, 2), 0.02, 8), BONE, T((0, -0.18, 0.05)), 0.35)
    for s in (-1, 1):
        bone(m, (s * 0.17, 0.4, 0.05), (s * 0.34, 0.14, 0.035), 0.02)
        bone(m, (s * 0.35, 0.12, 0.03), (s * 0.2 + 0.1, -0.1, 0.05), 0.015)
        bone(m, (s * 0.1, -0.22, 0.05), (s * 0.2, -0.62, 0.05), 0.026)
        bone(m, (s * 0.2, -0.65, 0.05), (s * 0.13 - 0.05, -1.02, 0.03), 0.02)
        for i in range(4):
            bone(m, (s * 0.12 + i * 0.02 - 0.08, -1.06, 0.02), (s * 0.12 + i * 0.03 - 0.09, -1.14, 0.02), 0.008)
    m.done()

    # light and grave goods
    for k, n in (("a", 5), ("b", 9)):
        m = Model("candles_" + k, 0.2)
        mound(m, 0.17 if k == "a" else 0.26, 0.025, "#c9b98e", 0.05, 14)
        for i in range(n):
            candle(m, on_floor(0.13 if k == "a" else 0.22, 0.004), R.uniform(0.06, 0.3), R.uniform(0.022, 0.036))
        m.done()
    urn("urn_a", "a", "#9a6a48", "#d3b27a").done()
    urn("urn_b", "b", "#7c7466", "#4a5f66").done()
    urn("urn_c", "c", "#a3805a", "#6b3324").done()
    m = Model("urn_broken", 0.3)
    cut = lambda a, z: z > 0.26 + 0.13 * math.sin(a * 2 + 1) + 0.05 * math.sin(a * 5)
    m.add(lathe([(0.13, 0), (0.15, 0.03), (0.2, 0.12), (0.235, 0.21), (0.26, 0.31), (0.24, 0.42), (0.22, 0.42), (0.235, 0.31), (0.21, 0.21), (0.17, 0.12), (0, 0.05)], 18, 0.02, cut), "#9a6a48", grain=0.5)
    m.add(lathe([(0.15, 0), (0, 0.005)], 12), "#5a4a38", T((0, 0, 0.06)), 0.8)
    for _ in range(9):
        L = R.uniform(0.05, 0.12)
        m.add(block(L, L * 0.75, 0.016, 0.005), R.choice(["#9a6a48", "#86593a"]), T(on_floor(0.5, 0.012)) @ spin(), 0.5)
    m.done()
    m = Model("sarcophagus", 0.6)
    cof_body(m); cof_lid(m, T((0, 0, 0.72)))
    m.done()
    m = Model("sarcophagus_open", 0.6)
    cof_body(m)
    m.add(block(0.72, 1.86, 0.01, 0), "#0d0b0a", T((0, 0, 0.725)), 0)
    cof_lid(m, T((0.42, 0.1, 0.72)) @ RZ(0.13) @ T((0.1, 0, 0)) @ RY(0.42))
    bone(m, (-0.2, -0.3, 0.74), (-0.42, 0.05, 0.76), 0.02)
    skull(m, T((-0.28, 0.55, 0.8)) @ RZ(-0.7))
    m.done()
    m = Model("stele", 0.5)                     # a leaning grave stone with a cut spiral
    bm = block(0.62, 0.2, 1.55, 0.05, 5, 0.035)
    for v in bm.verts:
        if v.co.z > 0.35:
            v.co.x *= 1 - 0.55 * (v.co.z - 0.35) ** 2 * 1.4
    lean = T((0, 0, 0.74)) @ RY(0.07) @ RX(-0.06)
    m.add(bm, "#8a8276", lean, 1.0)
    pts = [(0.035 + 0.016 * i) * Vector((math.cos(i * 0.62), 0, math.sin(i * 0.62))) + Vector((0, -0.115, 0.3)) for i in range(12)]
    m.add(tube(pts, 0.013, 5), "#c3b9a4", lean, 0.6)
    for i in range(5):
        m.add(block(0.3 - 0.04 * (i % 2), 0.03, 0.024, 0.008), "#57514a", lean @ T((0, -0.105, 0.0 - i * 0.1)), 0.6)
    mound(m, 0.5, 0.09, "#6a5f50")
    m.done()
    m = Model("grave_goods", 0.4)               # a round shield and a notched sword against the wall
    sh = T((0, 0.05, 0.37)) @ RX(math.radians(72))
    m.add(lathe([(0.38, 0), (0.385, 0.02), (0.3, 0.05), (0.14, 0.075), (0, 0.08)], 22), "#6b2f22", sh, 0.4)
    m.add(lathe([(0.365, 0.01), (0.4, 0.0), (0.4, 0.035), (0.36, 0.045)], 22), "#8c7a52", sh, 0.3)
    m.add(lathe([(0.1, 0.07), (0.085, 0.12), (0.04, 0.15), (0, 0.155)], 14), "#8c7a52", sh, 0.3)
    for i in range(4):
        m.add(block(0.05, 0.3, 0.012, 0.005), "#8c7a52", sh @ RZ(i * TAU / 4) @ T((0, 0.22, 0.062)) @ RX(-0.13), 0.3)
    sw = T((0.42, 0.0, 0.02)) @ RX(math.radians(-15)) @ RY(-0.12)
    m.add(block(0.055, 0.014, 0.85, 0.006), "#8f8b84", sw @ T((0, 0, 0.42)), 0.4)
    m.add(block(0.22, 0.035, 0.035, 0.01), "#8c7a52", sw @ T((0, 0, 0.86)), 0.3)
    m.add(rod(0.017, 0.16, 7), "#3e2a1c", sw @ T((0, 0, 0.87)), 0.3)
    m.add(lathe([(0, 0), (0.032, 0.025), (0, 0.055)], 8), "#8c7a52", sw @ T((0, 0, 1.02)), 0.3)
    for _ in range(14):
        m.add(lathe([(0.017, 0), (0.017, 0.006), (0, 0.006)], 8), "#c79a3e", T(on_floor(0.42, 0.006)) @ RX(R.uniform(-0.3, 0.3)), 0.1)
    m.done()
    m = Model("candelabra", 0.3)
    m.add(lathe([(0.2, 0), (0.17, 0.03), (0.05, 0.06), (0.022, 0.12), (0.022, 0.55), (0.04, 0.6), (0.022, 0.65), (0.02, 1.25), (0.05, 1.28), (0, 1.29)], 12), IRON, grain=0.25)
    for i in range(3):
        a = TAU * i / 3
        d = Vector((math.cos(a), math.sin(a), 0))
        m.add(tube([Vector((0, 0, 1.0)), d * 0.14 + Vector((0, 0, 0.98)), d * 0.25 + Vector((0, 0, 1.06)), d * 0.25 + Vector((0, 0, 1.16))], 0.014, 6), IRON, grain=0.25)
        m.add(lathe([(0.02, 0), (0.065, 0.02), (0.06, 0.035), (0, 0.02)], 10), IRON, T(d * 0.25 + Vector((0, 0, 1.14))), 0.25)
        candle(m, d * 0.25 + Vector((0, 0, 1.16)), 0.16, 0.024)
    candle(m, (0, 0, 1.28), 0.2, 0.026)
    m.done()
    for k in "ab":                              # roots through the roof
        m = Model("roots_" + k, 0.2, False)
        for _ in range(7):
            p = on_floor(0.35)
            L = R.uniform(0.7, 2.0)
            pts, q = [], Vector((p.x, p.y, 0.15))
            for i in range(8):
                pts.append(q.copy())
                q += Vector((R.uniform(-0.1, 0.1), R.uniform(-0.1, 0.1), -L / 7))
            r = R.uniform(0.02, 0.045)
            m.add(tube(pts, [r * (1 - i / 8.5) + 0.004 for i in range(8)], 5), R.choice(["#5a4633", "#4a3929", "#6a5640"]), grain=0.4)
        m.done()

    # the gaol
    m = Model("straw_a", 0.12); straw(m, 95, 0.8, 0.05); m.done()
    m = Model("straw_b", 0.15); straw(m, 120, 0.6, 0.16); m.done()
    m = Model("bucket", 0.3)
    m.add(lathe([(0.12, 0), (0.165, 0.27), (0.145, 0.27), (0.11, 0.05), (0, 0.05)], 14), WOOD, grain=0.5)
    for z, r in ((0.05, 0.13), (0.21, 0.158)):
        m.add(lathe([(r, z - 0.014), (r + 0.01, z - 0.014), (r + 0.012, z + 0.014), (r, z + 0.014)], 14), RUST, grain=0.3)
    m.add(tube([(-0.16, 0, 0.25), (-0.17, 0.08, 0.2), (0, 0.19, 0.16), (0.17, 0.08, 0.2), (0.16, 0, 0.25)], 0.008, 5), IRON, grain=0.2)
    m.done()
    m = Model("ball_chain", 0.25)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.14)
    m.add(rough(bm, 0.006, 9), IRON, T((0, 0, 0.135)), 0.4)
    q = Vector((0.13, 0, 0.09))
    for i in range(11):
        a = 0.5 * math.sin(i * 0.8)
        m.add(ring_link(0.035, 0.009), RUST if i % 3 else IRON, T(q) @ RZ(a) @ RY(math.pi / 2) @ RZ((i % 2) * 1.4), 0.3)
        q += Vector((math.cos(a) * 0.082, math.sin(a) * 0.082, 0)); q.z = max(0.02, q.z - 0.05)
    m.add(lathe([(0.06, -0.025), (0.072, -0.025), (0.072, 0.025), (0.06, 0.025), (0.06, -0.025)], 14), RUST, T(q + Vector((0.05, 0, 0.012))), 0.3)
    m.done()
    m = Model("cot", 0.35)                      # a plank bed with a rotten blanket
    for x in (-0.36, 0.36):
        for y in (-0.85, 0.85):
            m.add(block(0.08, 0.08, 0.34, 0.012), DARKWOOD, T((x, y, 0.17)), 0.5)
        m.add(block(0.07, 1.8, 0.08, 0.012), DARKWOOD, T((x, 0, 0.3)), 0.5)
    for i in range(7):
        if i != 4:
            m.add(block(0.8, 0.2, 0.03, 0.007), R.choice([WOOD, "#5a4129"]), T((0, (i - 3) * 0.245, 0.35)) @ RZ(R.uniform(-0.04, 0.04)), 0.5)
    bm = block(0.72, 1.0, 0.05, 0.02, 7)
    for v in bm.verts:
        v.co.z += 0.05 * noise.noise(Vector((v.co.x * 4, v.co.y * 4, 0))) - (0.17 if abs(v.co.x) > 0.34 else 0)
        v.co.x *= 1.2
    m.add(bm, "#6d6650", T((0, -0.35, 0.42)), 0.35)
    m.done()
    m = Model("chains_hang", 0.15, False)
    for i in range(4):
        n = R.randint(9, 20)
        p = on_floor(0.4, 0.05)
        chain(m, p, n, R.choice([IRON, RUST]))
        if i < 2:
            z = p.z - n * 0.105 - 0.02
            m.add(tube([(p.x, p.y, z), (p.x, p.y, z - 0.09), (p.x + 0.06, p.y, z - 0.17), (p.x + 0.12, p.y, z - 0.12), (p.x + 0.125, p.y, z - 0.05)], [0.013, 0.013, 0.013, 0.01, 0.003], 6), IRON, grain=0.3)
    m.done()
    m = Model("drain", 0.12)
    m.add(lathe([(0.52, 0), (0.52, 0.03), (0.49, 0.045), (0.4, 0.045), (0.385, 0.012), (0, 0.012)], 24), "#5b584f", grain=0.9, paint=lambda co, b: [c * (0.12 if co.length < 0.39 else 1) for c in b])
    for i in range(6):
        x = (i - 2.5) * 0.125
        m.add(block(0.032, 2 * math.sqrt(0.4 ** 2 - x * x), 0.02, 0.005), RUST, T((x, 0, 0.035)), 0.4)
    m.done()
    m = Model("moss", 0.1)
    for i in range(9):
        p = on_floor(0.55)
        r = R.uniform(0.1, 0.3)
        m.add(rough(lathe([(r, 0), (r * 0.85, 0.012), (r * 0.5, 0.026), (0, 0.03)], 13, 0.7), 0.012, 14), R.choice(["#2c3620", "#262f1c", "#343a22"]), T(p), 0.5, vary=0.2)
    m.done()
    m = Model("barrel", 0.4); barrel(m, Matrix()); m.done()
    m = Model("barrel_broken", 0.4)
    barrel(m, T((0, -0.4, 0.4)) @ RX(-math.pi / 2), True)
    for _ in range(5):
        m.add(block(0.1, R.uniform(0.3, 0.75), 0.025, 0.007), R.choice([WOOD, "#5e4128"]), T(on_floor(0.7, 0.02)) @ RZ(R.uniform(0, 6)), 0.5)
    m.done()
    m = Model("crate", 0.4); crate(m, Matrix()); m.done()
    m = Model("crates", 0.45)
    crate(m, T((-0.36, 0, 0)) @ RZ(0.1)); crate(m, T((0.4, 0.05, 0)) @ RZ(-0.2), 0.62); crate(m, T((-0.05, 0.02, 0.7)) @ RZ(0.5), 0.5)
    m.done()
    m = Model("sacks", 0.4)
    for p, sc in (((-0.3, 0, 0), 1), ((0.28, 0.06, 0), 0.92), ((0, -0.02, 0.33), 0.85)):
        bm = lathe([(0.12, 0), (0.24, 0.03), (0.29, 0.14), (0.26, 0.28), (0.15, 0.38), (0.06, 0.43), (0.1, 0.49), (0, 0.47)], 14, 0.25)
        m.add(bm, R.choice(["#8a7450", "#7a6646"]), T(p) @ RX(R.uniform(-0.25, 0.25)) @ S(sc), 0.45)
    m.done()

    # the caves
    for k, n, h in (("a", 4, 1.5), ("b", 6, 0.95), ("c", 3, 2.3)):
        m = Model("flowstone_" + k, 0.6)
        mound(m, 0.62, 0.12, "#7a6d5b")
        for i in range(n):
            p = on_floor(0.42) if i else Vector((0, 0, 0))
            drip(m, p, h * (1 if i == 0 else R.uniform(0.25, 0.6)), 0.3 if i == 0 else R.uniform(0.12, 0.2))
        m.done()
    for k, n, h in (("a", 6, 1.6), ("b", 9, 0.9)):
        m = Model("stalactites_" + k, 0.5, False)
        for i in range(n):
            p = on_floor(0.55, 0.15)
            drip(m, p, h * R.uniform(0.35, 1), R.uniform(0.09, 0.2), down=True)
        m.done()
    CAVE = ["#7f7464", "#6e6456", "#8b7f6c"]
    for k, r, fl in (("a", 0.62, 0.8), ("b", 0.8, 0.6), ("c", 0.45, 1.1)):
        m = Model("boulder_" + k, 0.5)
        m.add(stone(r, 3, fl, 9), CAVE[0], T((0, 0, r * fl * 0.42)), 1.0)
        for _ in range(5):
            q = R.uniform(0.06, 0.17)
            a = R.uniform(0, TAU)
            m.add(stone(q, 1), R.choice(CAVE), T((math.cos(a) * r * 1.05, math.sin(a) * r * 1.05, q * 0.3)) @ spin(), 1.0)
        m.done()
    for k, n in (("a", 5), ("b", 8)):
        m = Model("shrooms_" + k, 0.25)
        for i in range(n):
            h = R.uniform(0.35, 0.62) if i < 2 else R.uniform(0.08, 0.3)
            shroom(m, on_floor(0.38), h, h * R.uniform(0.32, 0.45) + 0.03, R.choice(["#1f7f8a", "#2a6f8f", "#1c8a78"]))
        m.done()
    m = Model("crystals", 0.4)
    for i in range(9):
        a, d = R.uniform(0, TAU), R.uniform(0, 0.28)
        shard(m, (math.cos(a) * d, math.sin(a) * d, -0.03), R.uniform(0.2, 0.75) * (1 - d), R.uniform(0.05, 0.1), R.uniform(0.05, 0.75), R.choice(["#58b7c9", "#3f9ab8"]), i % 3 == 0)
    rubble(m, 4, 0.4, 0.14, CAVE, 4)
    m.done()
    m = Model("minecart", 0.5)
    for s in (-1, 1):
        m.add(block(1.15, 0.05, 0.5, 0.01), WOOD, T((0, s * 0.38, 0.62)) @ RX(-s * 0.16), 0.5)
        m.add(block(0.05, 0.74, 0.5, 0.01), "#5e4128", T((s * 0.56, 0, 0.62)) @ RY(s * 0.1), 0.5)
        m.add(block(1.3, 0.06, 0.08, 0.012), IRON, T((0, s * 0.26, 0.33)), 0.4)
        for z in (0.45, 0.82):
            m.add(block(1.2, 0.025, 0.055, 0.008), RUST, T((0, s * (0.37 + (z - 0.45) * 0.17), z)) @ RX(-s * 0.16), 0.4)
        for x in (-0.38, 0.38):
            m.add(lathe([(0.17, -0.03), (0.17, 0.02), (0.2, 0.025), (0.2, 0.045), (0.05, 0.05), (0, 0.05)], 16), RUST, T((x, s * 0.34, 0.2)) @ RX(s * -math.pi / 2), 0.4)
    m.add(block(1.1, 0.7, 0.05, 0.01), DARKWOOD, T((0, 0, 0.4)), 0.5)
    for _ in range(15):
        p = Vector((R.uniform(-0.42, 0.42), R.uniform(-0.26, 0.26), R.uniform(0.7, 0.86)))
        m.add(stone(R.uniform(0.1, 0.17), 1), R.choice(CAVE + ["#8a5a34"]), T(p) @ spin(), 1.0)
    m.done()
    m = Model("rails", 0.2)
    for i in range(4):
        m.add(block(0.95, 0.16, 0.06, 0.012, 1, 0.012), DARKWOOD, T((0, (i - 1.5) * 0.5, 0.02)) @ RZ(R.uniform(-0.07, 0.07)), 0.5)
    for s in (-1, 1):
        m.add(block(0.045, 2.0, 0.055, 0.008), RUST, T((s * 0.34, 0, 0.075)), 0.4)
    m.done()
    m = Model("barricade", 0.4)
    for i in range(5):
        x = (i - 2) * 0.3
        a, b = Vector((x, -0.3, 0)), Vector((x + R.uniform(-0.08, 0.08), 0.42, 1.05))
        L = (b - a).length
        m.add(lathe([(0.05, 0), (0.055, L * 0.5), (0.045, L * 0.82), (0, L)], 7, 0.1), R.choice([WOOD, DARKWOOD]), between(a, b), 0.5)
    m.add(lathe([(0.05, 0), (0.045, 1.6)], 7, 0.1), DARKWOOD, between((-0.8, 0.02, 0.46), (0.8, 0.02, 0.5)), 0.5)
    for i in range(5):
        m.add(lathe([(0.075, -0.04), (0.08, 0.04)], 8), "#8a7450", T(((i - 2) * 0.3, 0.02, 0.48)) @ RX(-0.6), 0.3)
    skull(m, T((0.6, 0.42, 1.12)) @ RZ(math.pi))
    m.done()

    m = Model("tent", 0.7)                      # goblin hides thrown over a ridge pole, open at the front
    L, W, H, nu, nv = 2.7, 1.35, 1.85, 12, 9
    for side in (-1, 1):
        bm = bmesh.new(); g = []
        for i in range(nu + 1):
            u = i / nu; row = []
            for j in range(nv + 1):
                v = j / nv
                sag = 0.16 * math.sin(math.pi * u) * (1 - v) + 0.17 * math.sin(math.pi * v)
                x = side * (W * v ** 0.92 - sag * 0.55 * v)
                z = H * (1 - v) - sag * (1 - v * 0.6) + 0.05 * noise.noise(Vector((u * 5, v * 4, side * 3)))
                y = (u - 0.5) * L * (1 + 0.1 * v) + 0.1 * v * noise.noise(Vector((u * 9, side * 7, 1)))
                row.append(bm.verts.new((x, y, max(0.0, z) + (0.05 * abs(noise.noise(Vector((u * 11, side, 5)))) if j == nv else 0))))
            g.append(row)
        for i in range(nu):
            for j in range(nv):
                bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ret = bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.035)

        def hide(co, base, side=side):
            k = noise.cell(Vector((math.floor(co.y * 1.15 + 9), math.floor(co.z * 1.5 + side * 5), 2)))
            seam = min(abs((co.y * 1.15) % 1 - 0.5), abs((co.z * 1.5) % 1 - 0.5))
            return [c * (0.78 + 0.5 * k) * (0.62 if seam > 0.47 else 1) for c in base]
        m.add(bm, "#7d6040", grain=0.35, paint=hide)
    bm = bmesh.new()                            # the back, closed off in shadow
    bm.faces.new([bm.verts.new(p) for p in ((-0.85, L * 0.46, 0), (0.85, L * 0.46, 0), (0.0, L * 0.46, H - 0.6))])
    m.add(bm, "#1d1510", grain=0)
    m.add(lathe([(0.045, 0), (0.04, 3.5)], 7, 0.1), DARKWOOD, between((0, -1.75, H + 0.02), (0, 1.7, H + 0.0)), 0.5)
    for y in (-1.33, 1.3):
        for s in (-1, 1):
            m.add(lathe([(0.045, 0), (0.035, 2.35)], 7, 0.1), DARKWOOD, between((s * 0.75, y, 0), (-s * 0.12, y, 2.2)), 0.5)
    skull(m, T((0, -1.8, H + 0.12)))
    for s in (-1, 1):
        m.add(tube([(s * 0.3, -1.42, 1.35), (s * 0.31, -1.44, 1.1), (s * 0.3, -1.43, 0.95)], [0.035, 0.06, 0.02], 6), "#6b2f22", grain=0.3)
    m.done()

    # the vault
    for k, n, h in (("a", 9, 1.5), ("b", 7, 0.7), ("c", 14, 2.4)):
        m = Model("basalt_" + k, 0.5); basalt(m, n, 0.42 if k != "c" else 0.62, h); m.done()
    for k in "ab":
        m = Model("obsidian_" + k, 0.35)
        for i in range(7):
            a, d = TAU * i / 7, R.uniform(0.05, 0.3)
            shard(m, (math.cos(a) * d, math.sin(a) * d, -0.03), R.uniform(0.25, 0.85), R.uniform(0.07, 0.14), R.uniform(0.1, 0.6), R.choice(["#1e1a20", "#2a2228"]))
        m.done()
    m = Model("ember_rocks", 0.35)
    VAULT = ["#3a3533", "#2e2a29", "#46403d"]
    mound(m, 0.5, 0.06, "#ff5a1a", 0)
    m.g = [True] * len(m.g)
    rubble(m, 9, 0.5, 0.22, VAULT, 6)
    m.done()
    m = Model("vault_rubble", 0.4); rubble(m, 8, 0.65, 0.3, VAULT, 9); m.done()
    m = Model("fallen_pillar", 0.6)
    x = -1.35
    for L, tilt in ((1.05, 0.0), (0.85, 0.1), (0.5, -0.28)):
        bm = bmesh.new(); seg = 24
        rings = []
        for t in (0, 0.03, 0.5, 0.97, 1):
            rr = [0.37 if s % 2 else 0.4 for s in range(seg)]
            k = 0.94 if t in (0, 1) else 1
            rings.append([bm.verts.new((t * L, math.cos(TAU * s / seg) * rr[s] * k, math.sin(TAU * s / seg) * rr[s] * k)) for s in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for s in range(seg):
                bm.faces.new((a[s], b[s], b[(s + 1) % seg], a[(s + 1) % seg]))
        bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        m.add(rough(bm, 0.02, 4), "#4a4542", T((x, 0, 0.37)) @ RZ(tilt), 1.0)
        x += L + 0.07
    m.add(block(0.95, 0.95, 0.24, 0.05, 2, 0.02), "#554f4b", T((-1.75, 0.12, 0.4)) @ RY(1.35) @ RX(0.2), 1.0)
    rubble(m, 7, 1.0, 0.2, VAULT, 8)
    m.done()
    m = Model("statue", 0.6)                    # a hooded guardian with a sword before it
    c = "#5a5451"
    m.add(block(1.0, 1.0, 0.3, 0.05, 2, 0.015), "#494441", T((0, 0, 0.15)), 1.0)
    m.add(block(0.8, 0.8, 0.14, 0.04, 2, 0.01), "#494441", T((0, 0, 0.37)), 1.0)
    robe = [(0.36, 0), (0.37, 0.05), (0.3, 0.5), (0.26, 0.95), (0.29, 1.25), (0.33, 1.42), (0.27, 1.56), (0.14, 1.63)]
    bm = lathe(robe, 28)
    for v in bm.verts:
        a = math.atan2(v.co.y, v.co.x)
        k = 1 + 0.07 * math.sin(a * 9) * max(0, 1 - v.co.z / 1.2)
        v.co.x *= k * (1.12 if v.co.z > 1.1 else 1); v.co.y *= k * 0.8
    m.add(bm, c, T((0, 0, 0.44)), 1.0)
    m.add(lathe([(0.16, 0), (0.185, 0.1), (0.175, 0.22), (0.11, 0.33), (0, 0.38)], 18), c, T((0, 0.02, 2.02)), 1.0)
    m.add(lathe([(0, 0), (0.1, 0.005), (0.115, 0.02)], 14), "#0c0a0a", T((0, -0.155, 2.16)) @ RX(math.pi / 2) @ S(1, 1.35, 1), 0)
    for s in (-1, 1):
        m.add(tube([(s * 0.36, 0, 1.82), (s * 0.4, -0.1, 1.55), (s * 0.24, -0.3, 1.42), (s * 0.04, -0.36, 1.45)], [0.11, 0.105, 0.09, 0.06], 10), c, grain=1.0)
        m.add(lathe([(0, 0), (0.012, 0.004), (0, 0.01)], 8), "#ff6a24", T((s * 0.04, -0.17, 2.19)) @ RX(math.pi / 2), 0, True)
    m.add(block(0.11, 0.035, 1.0, 0.012), "#6b6561", T((0, -0.38, 0.95)), 0.8)
    m.add(block(0.4, 0.06, 0.07, 0.015), "#6b6561", T((0, -0.38, 1.42)), 0.8)
    m.add(rod(0.03, 0.22, 8), "#6b6561", T((0, -0.38, 1.45)), 0.8)
    m.done()


build()
os.makedirs(os.path.dirname(OUT), exist_ok=True)
if "--blend" in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "crypt_decor.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=False, export_animations=False, export_yup=True)
tot = 0
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    n = len(o.data.loop_triangles); tot += n
    print("%-18s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, n) + tuple(o.dimensions)))
print("total", tot, "bytes", os.path.getsize(OUT))
