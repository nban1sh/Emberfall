"""Brushes for the crypt models: worn stone, turned and bent shapes, bones, chains, barrels.
Each Model gathers painted pieces and bakes ambient shade into its vertex colours."""
import math, random
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

bpy.ops.wm.read_factory_settings(use_empty=True)
MATS = [bpy.data.materials.new("decor"), bpy.data.materials.new("glow"), bpy.data.materials.new("wax")]
WAXY = 2       # add(..., glow=WAXY) for candle wax; True shines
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
            p.material_index = int(g)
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
        glowv = {i for f, g in zip(self.f, self.g) if g == 1 for i in f}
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
    closed = prof[0] == prof[-1]                 # a hoop: nothing to cap
    if prof[0][0] > 0.004 and not gap and not closed:
        bm.faces.new(rings[0][::-1])
    if prof[-1][0] > 0.004 and not gap and not closed:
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
WOOD, DARKWOOD = "#574737", "#392d24"
IRON, RUST = "#4b4742", "#544234"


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
        m.add(bm, R.choice([WOOD, "#4b3c2f", "#615141"]), mat @ RZ(a), 0.45, vary=0.12)
    for z, rr in ((0.1, 0.372), (0.3, 0.408), (0.62, 0.408), (0.82, 0.372)):
        m.add(lathe([(rr, z - 0.025), (rr + 0.016, z - 0.025), (rr + 0.016, z + 0.025), (rr, z + 0.025)], 20), IRON, mat, 0.3)
    if not broken:
        m.add(lathe([(0.335, 0.86), (0, 0.861)], 16), "#4b3c2f", mat, 0.5)


def crate(m, mat, s=0.7):
    for ax in range(3):
        for sg in (-1, 1):
            rot = [Matrix(), RX(math.pi / 2), RY(math.pi / 2)][ax]
            f = mat @ T((0, 0, s / 2)) @ rot @ T((0, 0, sg * (s / 2 - 0.03)))
            for i in range(4):
                m.add(block(s * 0.235, s * 0.94, 0.035, 0.008), R.choice([WOOD, "#615141", "#4b3c2f"]), f @ T(((i - 1.5) * s * 0.243, 0, 0)), 0.45, vary=0.14)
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
