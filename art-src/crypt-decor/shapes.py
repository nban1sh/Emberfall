"""Brushes for the crypt models: worn stone, turned and bent shapes, bones, chains, barrels.
Each Model gathers painted pieces, works out which painted surface (paint_decor.py) each one wears and
how it lies on it, and bakes shade, worn edges and dust into its vertex colours."""
import math, random, zlib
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


# The painted surfaces, in the order paint_decor.py stacks them, and how many metres one square of each covers
# (across, along the grain).
KINDS = {"stone": (0, 0.8, 0.8), "wood": (1, 0.42, 1.1), "iron": (2, 0.4, 0.4), "bone": (3, 0.16, 0.3),
         "clay": (4, 0.45, 0.45), "cloth": (5, 0.4, 0.4), "plain": (6, 0.4, 0.4)}
# What a colour is made of. Anything not named here is stone.
MADE_OF = {
    "wood": "#70543b #493829 #5e4735 #7f644a #634a33 #4a3423 #685341 #3e2a1c #5a4633 #4a3929 #6a5640 #7b2f20 #7a5c3c #1d1612 #4a3a2c #54221a #4a1c16 #4f1f18",
    "iron": "#50504f #684634 #9a9a98 #8e8c88 #7c7a75 #3a3937 #5e5c58 #8a6a34 #9c7c42 #c79a3e #6f675b #4a4947 #8f8b86 #6a645e #8a867e #6b6248 #55504a",
    "bone": "#c9b68c #a88f62 #dccba4 #e4d8b8 #b0a488 #b8ab8c",
    "clay": "#a8683f #7c7466 #b58a5a #8f5a36 #4d5a40",
    "cloth": "#96794a #84683e #7d6040 #6d6650 #5a3420 #4e1622 #3c2c30",
    "plain": "#d9caa0 #c9b98e #c9b68a #b8a478 #2b2018 #0d0b0a #0c0a0a #0c0a09 #0c0909 #140e0d #1d1510 #1d130c #17110e #3d0f0b #b9b09a "
             "#2c3620 #262f1c #343a22 #3c3a22 #c9bfa2 #1f7f8a #2a6f8f #1c8a78 #1f8f86 #58b7c9 #3f9ab8 #1e1a20 #2a2228 #4a1d16 #2c3324 "
             "#3a2a1a #26303a #55402a #7a1f18 #b59a55 #9b8247 #c6ad69 #86703c #5d5344 #6a5f50 #5a4f40 #54493b #4a3a26 #3a3320 #5a3126 #cfbb90 #b39a6c #7d6540",
}
MADE_OF = {h: k for k, hs in MADE_OF.items() for h in hs.split()}


class Model:
    def __init__(self, name, ao=0.5, ground=True, moss=0.0):
        """moss: how high (m) the damp has climbed up the stone."""
        self.name, self.ao, self.ground, self.moss = name, ao, ground, moss
        self.v, self.f, self.c, self.g, self.uv, self.k = [], [], [], [], [], []
        R.seed(zlib.crc32(name.encode()))        # so a change to one model leaves the others as they were

    def add(self, bm, col, m=Matrix(), grain=0.4, glow=False, vary=0.08, paint=None, kind=None, along=None):
        """kind: a name from KINDS, or None to go by the colour. along: the axis (0 to 2) the grain follows,
        or None for the longest."""
        base = lin(col)
        layer, across, down = KINDS[kind or MADE_OF.get(col, "stone")]
        o = len(self.v)
        bm.verts.index_update()
        bm.normal_update()
        k = 1 + R.uniform(-vary, vary)
        size = [max(v.co[i] for v in bm.verts) - min(v.co[i] for v in bm.verts) for i in range(3)]
        lead = size.index(max(size)) if along is None else along
        du, dv = R.random(), R.random()
        for v in bm.verts:
            p = m @ v.co
            c = base if paint is None else paint(v.co, base)
            n = 1 + 0.12 * noise.noise(p * 5.0)
            self.v.append(p)
            self.c.append([min(1, x * k * (1 if glow else n)) for x in c] + [grain])
        flip = m.determinant() < 0
        for f in bm.faces:
            n = [abs(x) for x in f.normal]
            side = n.index(max(n))              # the face lies on the picture seen from its flattest side
            rest = [i for i in range(3) if i != side]
            a, b = (rest[0], rest[1]) if rest[1] == lead else (rest[1], rest[0])
            vs = [(o + v.index, (v.co[a] / across + du + side * 0.37, v.co[b] / down + dv)) for v in f.verts]
            if flip:
                vs.reverse()
            self.f.append([i for i, _ in vs])
            self.uv.append([q for _, q in vs])
            self.k.append(layer)
            self.g.append(glow)
        bm.free()
        return self

    def done(self):
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        for m in MATS:
            me.materials.append(m)
        uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="Surface")
        i = 0
        for p, g, q, k in zip(me.polygons, self.g, self.uv, self.k):
            p.material_index = int(g)
            p.use_smooth = True
            for t in q:
                uv.data[i].uv = t
                uv2.data[i].uv = (k, 0.0)
                i += 1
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
        kind = [0] * len(self.v)
        for f, k in zip(self.f, self.k):
            for i in f:
                kind[i] = k
        # how far each vertex stands out from its neighbours: above 0 an edge, below 0 a crease
        out = [[0.0, 0] for _ in self.v]
        for e in me.edges:
            for i, j in (e.vertices[:], e.vertices[::-1]):
                d = (me.vertices[i].co - me.vertices[j].co).normalized()
                out[i][0] += d.dot(me.vertices[i].normal)
                out[i][1] += 1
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
                s = max(0.24, 1 - 0.95 * hit / max(tot, 1e-5))
                # worn, lighter edges and dust on what faces up, as a painter would pick them out
                e = out[i][0] / max(1, out[i][1])
                wear = 1 + (0.9 if kind[i] in (0, 1) else 0.5) * min(0.5, max(0, e - 0.24)) + 0.12 * max(0, n.z - 0.4)
                r, g, b = r * wear, g * wear, b * wear * (1 - 0.1 * (wear - 1))
                if self.moss and kind[i] == 0:
                    t = v.co.z / self.moss + 0.9 * noise.noise(v.co * 4.0) + 0.5 * noise.noise(v.co * 11.0)
                    t = 0.75 * max(0, min(1, 1.15 - t))
                    r, g, b = [x + (y - x) * t for x, y in zip((r, g, b), lin("#59603a"))]
                # shade falls warm: the blue goes first
                r, g, b = r * s, g * s ** 1.08, b * s ** 1.18
            ca.data[i].color = (min(1, r), min(1, g), min(1, b), a)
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


def curve(prof, step):
    """A profile of a few points, turned into a smooth one."""
    out = []
    for i in range(len(prof) - 1):
        p0, p1, p2, p3 = [Vector(prof[min(max(k, 0), len(prof) - 1)]) for k in (i - 1, i, i + 1, i + 2)]
        n = max(1, round((p2 - p1).length / step))
        for q in range(n):
            t = q / n
            p = 0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3)
            out.append((max(0.0, p.x), p.y))
    return out + [tuple(prof[-1])]


def thin(bm, tris):
    """Fewer triangles, kept where the shape needs them."""
    me = bpy.data.meshes.new("thin")
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new("thin", me)
    bpy.context.scene.collection.objects.link(ob)
    me.calc_loop_triangles()
    mod = ob.modifiers.new("d", "DECIMATE")
    mod.ratio = min(1, tris / len(me.loop_triangles))
    out = bmesh.new()
    out.from_object(ob, bpy.context.evaluated_depsgraph_get())
    bpy.data.objects.remove(ob)
    bpy.data.meshes.remove(me)
    return out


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
BONE, OLDBONE, PALEBONE = "#c9b68c", "#a88f62", "#dccba4"
WOOD, DARKWOOD = "#70543b", "#493829"
BOARDS = [WOOD, "#5e4735", "#7f644a", "#685341"]
IRON, RUST = "#50504f", "#684634"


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
    """A long bone: a thin, slightly bowed shaft with a two-knuckled head at each end."""
    a, b = Vector(a), Vector(b)
    L = (b - a).length
    prof = [(0.0, -r * 0.5), (r * 1.15, -r * 0.35), (r * 1.55, r * 0.5), (r * 1.3, r * 1.7), (r * 0.85, r * 3.4), (r * 0.72, L * 0.5),
            (r * 0.85, L - r * 3.4), (r * 1.3, L - r * 1.7), (r * 1.55, L - r * 0.5), (r * 1.15, L + r * 0.35), (0.0, L + r * 0.5)]
    bm = lathe(prof, 8)
    bow = R.uniform(-0.05, 0.05) * L
    for v in bm.verts:
        z = v.co.z
        end = max(0.0, 1 - min(z, L - z) / (r * 3.6))
        v.co.z += (1 if z > L / 2 else -1) * (abs(v.co.x) - r * 0.5) * 0.9 * min(1, end)
        v.co.x *= 1 + 0.45 * end
        v.co.y = v.co.y * (1 - 0.12 * end) + bow * math.sin(math.pi * max(0, min(1, z / L)))

    def paint(co, base):                        # the ends are browner than the shaft
        t = 0.6 * max(0.0, 1 - max(0.0, min(co.z, L - co.z)) / (L * 0.28))
        return [c + (d - c) * t for c, d in zip(base, lin(OLDBONE))]
    m.add(bm, col, between(a, b), 0.6, paint=paint, kind="bone", along=2)


def _egg(p, c, r):
    k = Vector(((p.x - c[0]) / r[0], (p.y - c[1]) / r[1], (p.z - c[2]) / r[2]))
    n = k.length
    return (n - 1) * min(r) if n < 1e-6 else n * (n - 1) / Vector((k.x / r[0], k.y / r[1], k.z / r[2])).length


def _melt(a, b, k):
    h = max(k - abs(a - b), 0) / k
    return min(a, b) - h * h * k * 0.25


SOCKETS = [((0.028, -0.088, -0.009), (0.0215, 0.05, 0.0205)), ((0.0, -0.1, -0.034), (0.0105, 0.042, 0.015))]     # eye, nose


def _skull_at(p):
    """How far a point is from the surface of a skull (x across, face toward -y)."""
    q = Vector((abs(p.x), p.y, p.z))
    d = _egg(q, (0, 0.018, 0.018), (0.07, 0.086, 0.066))
    d = _melt(d, _egg(q, (0.022, -0.062, 0.016), (0.034, 0.018, 0.013)), 0.02)     # brow
    d = _melt(d, _egg(q, (0.045, -0.044, -0.03), (0.017, 0.026, 0.011)), 0.014)     # cheekbone
    d = _melt(d, _egg(q, (0, -0.056, -0.044), (0.031, 0.034, 0.033)), 0.022)        # upper jaw
    d = _melt(d, _egg(q, (0, 0.012, -0.032), (0.044, 0.058, 0.026)), 0.02)
    d = -_melt(-d, _egg(q, (0.084, -0.04, 0.004), (0.022, 0.032, 0.026)), 0.014)   # temple
    for c, r in SOCKETS:
        d = -_melt(-d, _egg(q, c, r), 0.005)
    return d


_skulls = {}


def skull(m, mat, col=BONE, tris=430):
    if tris not in _skulls:
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=6, radius=1)
        for v in bm.verts:                      # walk in along each ray till it meets the bone
            d, t = v.co.normalized(), 0.15
            for _ in range(60):
                h = _skull_at(d * t + Vector((0, -0.012, -0.012)))
                if h < 0.0002 or t < 0.01:
                    break
                t -= h * 0.7
            v.co = d * t + Vector((0, -0.012, -0.012))
        bm = thin(bm, tris)
        me = bpy.data.meshes.new("skull_kept")
        bm.to_mesh(me)
        bm.free()
        _skulls[tris] = me
    bm = bmesh.new()
    bm.from_mesh(_skulls[tris])

    def paint(co, base):                        # the deeper into a socket, the darker
        k, q = 1.0, Vector((abs(co.x), co.y, co.z))
        for (c, r), front in zip(SOCKETS, (-0.072, -0.082)):
            if _egg(q, c, r) < 0.0035:
                k = min(k, max(0.05, 1 - max(0, co.y - front) / 0.009))
        low = 0.55 * max(0, min(1, (-0.01 - co.z) / 0.05))      # stained toward the jaw
        return [(c + (e - c) * low) * k for c, e in zip(base, lin(OLDBONE))] if col == BONE else [c * k for c in base]
    m.add(bm, col, mat, 0.5, paint=paint)
    if col == BONE:                             # the dark within: a disc set back in each socket
        for x, y, z, rx, rz in ((-0.028, -0.0635, -0.008, 0.0195, 0.017), (0.028, -0.0635, -0.008, 0.0195, 0.017), (0, -0.074, -0.035, 0.009, 0.0135)):
            bm = bmesh.new()
            bm.faces.new([bm.verts.new((x + rx * math.cos(TAU * i / 9), y + 0.35 * abs(x + rx * math.cos(TAU * i / 9)), z + rz * math.sin(TAU * i / 9))) for i in range(9)])
            m.add(bm, "#17110e", mat, 0.1)
    for i in range(7):                          # upper teeth, set in the jaw
        a = (i - 3) * 0.36
        m.add(block(0.0088, 0.008, 0.019, 0.0025), "#e4d8b8" if col == BONE else col,
              mat @ T((math.sin(a) * 0.026, -0.054 - 0.0275 * math.cos(a), -0.068)) @ RZ(a), 0.3, vary=0.1)
    return m


def ribs(m, mat, n=6):
    for i in range(n + 2):                      # the spine, bone by bone
        y = i * 0.075
        z = 0.035 + 0.02 * math.sin(i)
        m.add(lathe([(0.012, -0.034), (0.021, -0.028), (0.016, 0), (0.021, 0.026), (0.012, 0.032)], 6), OLDBONE if i % 2 else BONE, mat @ T((0, y, z)) @ RX(math.pi / 2), 0.6, along=2)
        m.add(block(0.008, 0.02, 0.036, 0), OLDBONE, mat @ T((0, y + 0.01, z - 0.022)), 0.6)
    for i in range(n):
        for s in (-1, 1):
            w = 0.15 * math.sin(math.pi * (i + 1.4) / (n + 1.6)) + 0.03
            if R.random() < 0.14:
                continue
            reach = 0.9 if R.random() < 0.75 else R.uniform(0.45, 0.7)       # some are snapped short
            pts = [(s * w * math.sin(a) * 1.15, 0.06 + i * 0.075 + 0.045 * math.sin(a), 0.03 + w * (1 - math.cos(a)) * 0.95) for a in (math.pi * k / 7 * reach for k in range(8))]
            m.add(tube(pts, [0.011, 0.014, 0.015, 0.014, 0.013, 0.012, 0.011, 0.007], 5), R.choice([BONE, BONE, PALEBONE]), mat, 0.6, vary=0.12)


def candle(m, p, h, r=0.035):
    prof = [(r * 1.9, 0), (r * 1.5, 0.012), (r * 1.08, 0.03), (r, h * 0.5), (r * 1.06, h * 0.85), (r * 0.9, h), (r * 0.55, h - 0.012), (0, h - 0.014)]
    m.add(lathe(prof, 10, 0.25), "#d9caa0", T(p), 0.05)
    m.add(lathe([(0.0, 0), (0.011, 0.012), (0.014, 0.028), (0.007, 0.055), (0, 0.078)], 7), "#ffc463", T(Vector(p) + Vector((0, 0, h - 0.004))), 0, True)


URNS = {
    "a": [(0.13, 0), (0.15, 0.03), (0.22, 0.16), (0.26, 0.32), (0.235, 0.46), (0.15, 0.55), (0.12, 0.6), (0.165, 0.65), (0.16, 0.67), (0.11, 0.63), (0.09, 0.5), (0, 0.46)],
    "b": [(0.12, 0), (0.16, 0.05), (0.27, 0.14), (0.31, 0.25), (0.27, 0.36), (0.2, 0.41), (0.22, 0.45), (0.21, 0.47), (0.15, 0.43), (0.0, 0.36)],
    "c": [(0.09, 0), (0.1, 0.03), (0.14, 0.2), (0.16, 0.42), (0.13, 0.58), (0.07, 0.68), (0.065, 0.76), (0.1, 0.81), (0.095, 0.825), (0.05, 0.79), (0, 0.74)]}


def urn(name, key, col, band):
    """A thrown pot: painted bands, a zigzag between them, a chipped foot; two handles on the tall one."""
    m = Model(name)
    prof = URNS[key]
    top = max(h for _, h in prof)
    rim = [h for _, h in prof].index(top)
    fine = curve(prof[:rim + 1], 0.045) + curve(prof[rim:], 0.06)[1:]
    cut = [0.27, 0.31, 0.50, 0.54]              # the bands' edges, each a pair of rings so the paint stops clean
    body = []
    for (r0, h0), (r1, h1) in zip(fine, fine[1:]):
        body.append((r0, h0))
        for z in cut if len(body) < len(fine) * 0.6 else []:
            if h0 < z * top < h1:
                t = (z * top - h0) / (h1 - h0)
                body += [(r0 + (r1 - r0) * t, z * top - 0.002), (r0 + (r1 - r0) * t, z * top + 0.002)]
    body.append(fine[-1])

    def paint(co, base):
        z = co.z / top
        inside = math.hypot(co.x, co.y) < 0.75 * max(r for r, h in prof if abs(h - co.z) < 0.09) and co.z > 0.1
        if inside:
            return [c * 0.45 for c in base]
        if cut[0] < z < cut[1] or cut[2] < z < cut[3]:
            return lin(band)
        soot = 1 - 0.35 * max(0, 1 - z / 0.16)
        return [c * soot for c in base]
    m.add(lathe(body, 20, 0.02), col, grain=0.8, paint=paint, along=2, kind="clay")
    rad = lambda z: next(r0 + (r1 - r0) * (z - h0) / max(1e-6, h1 - h0) for (r0, h0), (r1, h1) in zip(fine, fine[1:]) if h0 <= z <= h1)
    n = 22                                      # the zigzag, a thread of paint standing just off the clay
    pts = []
    for i in range(n * 2 + 1):
        z = (0.355, 0.405, 0.455, 0.405)[i % 4] * top
        a = math.pi * i / n
        r = rad(z) * 1.003
        pts.append((r * math.cos(a), r * math.sin(a), z))
    m.add(tube(pts, 0.006, 4), band, grain=0.4, kind="plain")
    if key != "b":
        for s in (0, math.pi):
            z0, z1 = (0.62, 0.86) if key == "c" else (0.60, 0.84)
            r0, r1 = rad(z0 * top), rad(z1 * top)
            pts = []
            for i in range(9):                  # an ear: out from the shoulder and back in at the neck
                t = i / 8
                pts.append((r0 + (r1 - r0) * t + 0.07 * math.sin(math.pi * t) ** 0.7 + 0.03 * math.sin(math.pi * t) * t - 0.004, 0, (z0 + (z1 - z0) * t) * top))
            m.add(tube(pts, [0.018, 0.015, 0.013, 0.012, 0.012, 0.012, 0.012, 0.013, 0.016], 6), col, RZ(s + 0.4), 0.6)
    return m


def cof_body(m, L=2.1, W=0.95, H=0.72, hollow=False):
    """The chest: a stepped foot, corner columns, and arched panels let into the sides and ends."""
    c, light, dark = "#8f8676", "#a89d89", "#665f54"
    m.add(block(W + 0.24, L + 0.24, 0.09, 0.025, 3, 0.012), "#7d7466", T((0, 0, 0.045)), 1.0)
    m.add(block(W + 0.14, L + 0.14, 0.07, 0.03, 3, 0.01), c, T((0, 0, 0.12)), 1.0)
    z0, h = 0.14, H - 0.14
    if hollow:
        t = 0.1
        m.add(block(W, L, 0.05, 0), dark, T((0, 0, 0.18)), 1.0)
        for s in (-1, 1):
            m.add(block(t, L, h, 0.012, 3, 0.006), c, T((s * (W - t) / 2, 0, z0 + h / 2)), 1.0)
            m.add(block(W - 2 * t, t, h, 0.012, 2, 0.006), c, T((0, s * (L - t) / 2, z0 + h / 2)), 1.0)
    else:
        m.add(block(W, L, h, 0.02, 4, 0.012), c, T((0, 0, z0 + h / 2)), 1.0)
        m.add(block(W + 0.05, L + 0.05, 0.05, 0.02), light, T((0, 0, H - 0.09)), 1.0)
    for x in (-1, 1):                           # a column at each corner
        for y in (-1, 1):
            m.add(lathe([(0.065, 0), (0.065, 0.04), (0.045, 0.07), (0.042, h - 0.13), (0.062, h - 0.09), (0.066, h - 0.03), (0.066, h - 0.005)], 10), light, T((x * W / 2, y * L / 2, z0)), 1.0)

    def panel(mat, w):                          # x across, front toward -y
        r = w / 2
        out = [(-r, 0), (r, 0)] + [(r * math.cos(math.pi * i / 8), 0.2 + r * 0.8 * math.sin(math.pi * i / 8)) for i in range(9)]
        bm = bmesh.new()
        bm.faces.new([bm.verts.new((x, -0.004, z)) for x, z in out])
        m.add(bm, dark, mat, 1.0)
        m.add(tube([(x, -0.008, z) for x, z in [(-r, -0.01)] + out[2:][::-1] + [(r, -0.01)]], 0.017, 5), light, mat, 0.9)
        # a mourner in the arch: hood, bowed head, robe
        m.add(lathe([(0.062, 0), (0.05, 0.1), (0.055, 0.18), (0.03, 0.23), (0.036, 0.26), (0.03, 0.295), (0, 0.315)], 8), c, mat @ S(min(1, r / 0.1), 0.55, 1) @ T((0, -0.01, 0.005)), 0.9)
    for s in (-1, 1):
        for i in range(4):
            panel(T((s * W / 2, (i - 1.5) * L / 4.35, z0 + 0.1)) @ RZ(s * math.pi / 2), 0.32)
        for i in (-1, 1):
            panel(T((i * W * 0.22, s * L / 2, z0 + 0.1)) @ RZ(math.pi if s > 0 else 0), 0.28)


def _knight(x, y):
    """Height of the carved figure over the lid: x across, y from the feet (0) to the crown (1.72)."""
    def dome(cx, cy, rx, ry, h, p=0.5):
        k = 1 - ((x - cx) / rx) ** 2 - ((y - cy) / ry) ** 2
        return h * k ** p if k > 0 else 0.0

    def bar(ax, ay, bx, by, r, h):
        d, q = Vector((bx - ax, by - ay)), Vector((x - ax, y - ay))
        t = max(0, min(1, q.dot(d) / d.length_squared))
        k = 1 - ((q - d * t).length / r) ** 2
        return h * k ** 0.5 if k > 0 else 0.0
    s = abs(x)
    z = 0.0
    if abs(x) < 0.21 and 1.36 < y < 1.72:       # the pillow
        z = 0.05 * min(1, (0.21 - abs(x)) / 0.05) ** 0.5 * min(1, (1.72 - y) / 0.05, (y - 1.36) / 0.05) ** 0.5
    z = max(z, dome(0, 1.54, 0.105, 0.135, 0.17))                                 # helm
    face = dome(0, 1.525, 0.066, 0.095, 0.17, 0.35)
    if face:                                    # the face in the helm's opening, with nose and brow
        z = max(z - 0.02, face - 0.008 + 0.022 * max(0, 1 - s / 0.013) * (1.47 < y < 1.55) - 0.016 * (abs(s - 0.027) < 0.015 and 1.535 < y < 1.56))
    z = max(z, bar(-0.17, 1.27, 0.17, 1.27, 0.095, 0.13), dome(0, 1.05, 0.2, 0.42, 0.15))   # shoulders, chest
    if y < 1.0:                                 # the robe, in long folds to the feet
        w = 0.17 + 0.045 * (1 - y)
        if s < w and y > 0.1:
            z = max(z, (0.115 + 0.014 * math.sin(x * 72)) * (1 - (s / w) ** 4) ** 0.5 * min(1, (y - 0.1) / 0.03))
    z = max(z, dome(-0.07, 0.08, 0.05, 0.09, 0.15), dome(0.07, 0.08, 0.05, 0.09, 0.15))      # feet
    z = max(z, bar(s, y, s, y + 1e-4, 1, 0), bar(0.225, 1.24, 0.25, 0.98, 0.055, 0.12) if x > 0 else bar(-0.225, 1.24, -0.25, 0.98, 0.055, 0.12))
    fore = bar(0.25, 0.98, 0.03, 1.08, 0.045, 0.05) if x > 0 else bar(-0.25, 0.98, -0.03, 1.06, 0.045, 0.05)
    if fore:
        z = max(z, 0.115 + fore * 0.95)
    if s < 0.028 and 0.22 < y < 0.98:           # the sword, point to the feet
        z = max(z, 0.16 - 0.55 * s)
    if s < 0.12 and abs(y - 0.985) < 0.022:
        z = max(z, 0.172)
    z = max(z, 0.125 + dome(0, 1.07, 0.055, 0.055, 0.06) if dome(0, 1.07, 0.055, 0.055, 1) else 0)   # hands on the hilt
    return z


def cof_lid(m, mat, L=2.1, W=0.95):
    c, light = "#9b907e", "#b0a48e"
    m.add(block(W + 0.18, L + 0.18, 0.08, 0.025, 4, 0.012), c, mat @ T((0, 0, 0.04)), 1.0)
    m.add(block(W + 0.08, L + 0.08, 0.06, 0.028, 3, 0.008), "#857b6b", mat @ T((0, 0, 0.1)), 1.0)
    m.add(block(W - 0.04, L - 0.04, 0.06, 0.025, 3, 0.006), c, mat @ T((0, 0, 0.15)), 1.0)
    nx, ny = 84, 200
    bm = bmesh.new()
    g = [[bm.verts.new(((i / nx - 0.5) * 0.66, (j / ny) * 1.76 - 0.88, max(-0.006, _knight((i / nx - 0.5) * 0.66, j / ny * 1.76) - 0.004))) for i in range(nx + 1)] for j in range(ny + 1)]
    for a, b in zip(g, g[1:]):
        for i in range(nx):
            if max(v.co.z for v in (a[i], a[i + 1], b[i + 1], b[i])) > 0:
                bm.faces.new((a[i], a[i + 1], b[i + 1], b[i]))
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    m.add(thin(bm, 1900), light, mat @ T((0, 0, 0.18)), 0.8)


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


def round_boards(m, mat, r, n, col, thick=0.03):
    """A round lid or bottom made of n boards."""
    w = 2 * r / n
    for i in range(n):
        x0, x1 = -r + i * w + 0.003, -r + (i + 1) * w - 0.003
        rim = lambda x: math.sqrt(max(0.0, r * r - x * x))
        xs = [x0 + (x1 - x0) * k / 4 for k in range(5)]
        bm = bmesh.new()
        f = bm.faces.new([bm.verts.new((x, -rim(x) - 0.001, 0)) for x in xs] + [bm.verts.new((x, rim(x) + 0.001, 0)) for x in xs[::-1]])
        for v in bmesh.ops.extrude_face_region(bm, geom=[f])["geom"]:
            if isinstance(v, bmesh.types.BMVert):
                v.co.z += thick
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        m.add(bm, R.choice(col), mat, 0.8, vary=0.14, along=1)


def barrel(m, mat, broken=False):
    n = 15
    belly = lambda t: 0.315 + 0.095 * math.sin(math.pi * (0.06 + 0.88 * t)) ** 0.9
    for i in range(n):
        if broken and i in (2, 3, 4, 9):
            continue
        rows = []
        bm = bmesh.new()
        top = 0.92 + R.uniform(-0.008, 0.008)
        for k in range(7):
            t = k / 6
            rr = belly(t)
            ww = math.pi * rr / n * 0.985
            chime = 0.012 if k in (0, 6) else 0.0            # the ends are shaved thinner
            rows.append([bm.verts.new((x, y, t * top)) for x, y in ((rr - 0.035 + chime, -ww * 0.93), (rr - 0.012 - chime, -ww), (rr + 0.004 - chime, -ww * 0.8), (rr + 0.004 - chime, ww * 0.8), (rr - 0.012 - chime, ww), (rr - 0.035 + chime, ww * 0.93))])
        for q, s in zip(rows, rows[1:]):
            for j in range(6):
                bm.faces.new((q[j], q[(j + 1) % 6], s[(j + 1) % 6], s[j]))
        bm.faces.new(rows[0][::-1]); bm.faces.new(rows[-1])
        m.add(bm, R.choice(BOARDS), mat @ RZ(TAU * i / n), 0.9, vary=0.16, along=2)
    for z in (0.07, 0.27, 0.65, 0.85):
        r0, r1 = belly((z - 0.028) / 0.92) + 0.002, belly((z + 0.028) / 0.92) + 0.002
        m.add(lathe([(r0, z - 0.028), (r0 + 0.012, z - 0.026), (r1 + 0.012, z + 0.026), (r1, z + 0.028), (r0, z - 0.028)], 24), IRON, mat, 0.9)
        a = TAU * z * 3
        m.add(lathe([(0.016, 0), (0.012, 0.009), (0, 0.012)], 6), RUST, mat @ RZ(a) @ T(((r0 + r1) / 2 + 0.01, 0, z)) @ RY(math.pi / 2), 0.5)
    if not broken:
        round_boards(m, mat @ T((0, 0, 0.84)), 0.305, 5, BOARDS)
        m.add(lathe([(0.034, 0), (0.028, 0.03), (0, 0.032)], 9), DARKWOOD, mat @ T((0.12, 0.06, 0.865)), 0.6)
    else:
        round_boards(m, mat @ T((0, 0, 0.05)), 0.305, 5, BOARDS)


def crate(m, mat, s=0.7):
    frame = "#634a33"
    for ax in range(3):
        for sg in (-1, 1):
            rot = [Matrix(), RX(math.pi / 2), RY(math.pi / 2)][ax]
            f = mat @ T((0, 0, s / 2)) @ rot @ T((0, 0, sg * (s / 2 - 0.03)))
            for i in range(4):
                m.add(block(s * 0.235, s * 0.94, 0.03, 0.007), R.choice(BOARDS), f @ T(((i - 1.5) * s * 0.243, 0, 0)), 0.9, vary=0.16)
            for e in (-1, 1):
                m.add(block(s, s * 0.13, 0.05, 0.012), frame, f @ T((0, e * s * 0.43, sg * 0.02)), 0.9, vary=0.12)
                for x in (-1, 1):               # a nail at each end
                    m.add(lathe([(0.011, 0), (0.008, 0.005), (0, 0.006)], 5), RUST, f @ T((x * s * 0.41, e * s * 0.43, sg * 0.045)) @ RX(0 if sg > 0 else math.pi), 0.3)
            if ax:                              # a brace from corner to corner on the sides
                m.add(block(s * 0.1, s * 0.98, 0.03, 0.009), frame, f @ T((0, 0, sg * 0.022)) @ RZ(0.84 * sg), 0.9, vary=0.12)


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
