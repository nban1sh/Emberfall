"""Brushes for chunky, painted barrels, crates and chests. Every piece is a few big flat faces with a cut
edge, and the painting goes on face by face: a lighter line along each cut edge, darker toward the ground and
in the corners. That gives the look of a hand-painted model from few triangles.

A Box collects pieces and becomes one mesh. Its vertex colour is the paint (alpha: how much of the grain
shows), UV lies on the painted surfaces of crypt_decor_paint.png, and UV2.x says which of them (KINDS in
art-src/crypt-decor/shapes.py). z is up and fronts look down -y, which is +z in the game."""
import math, os, random, sys, zlib
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "crypt-decor"))
from shapes import KINDS, MADE_OF, MATS, RX, RY, RZ, S, T, TAU, lin, tube, lathe  # noqa: E402,F401

PI = math.pi
R = random.Random(1)


class Box:
    def __init__(self, name, ground=True, tall=1.0, ao=0.35):
        """tall: the height (m) over which the paint gets lighter from the ground up."""
        self.name, self.ground, self.tall, self.ao = name, ground, tall, ao
        self.v, self.f, self.k, self.c, self.uv, self.g, self.e, self.s = [], [], [], [], [], [], [], []
        R.seed(zlib.crc32(name.encode()))

    def add(self, bm, col, m=Matrix(), kind="wood", grain=0.42, edge=0.0, glow=False, along=None, vary=0.1, smooth=False, paint=None):
        """edge: faces smaller across than this (m) are cut edges, and are painted lighter."""
        bm.verts.index_update()
        bm.normal_update()
        layer, across, down = KINDS[kind]
        k = 1 + R.uniform(-vary, vary)
        base = [x * k for x in lin(col)]
        size = [max(v.co[i] for v in bm.verts) - min(v.co[i] for v in bm.verts) for i in range(3)]
        lead = size.index(max(size)) if along is None else along
        du, dv, o = R.random(), R.random(), len(self.v)
        own = None if paint is None else [list(paint(v.co, base)) for v in bm.verts]
        self.v += [m @ v.co for v in bm.verts]
        flip = m.determinant() < 0
        for f in bm.faces:
            n = [abs(x) for x in f.normal]
            side = n.index(max(n))
            rest = [i for i in range(3) if i != side]
            a, b = (rest[0], rest[1]) if rest[1] == lead else (rest[1], rest[0])
            vs = [(o + v.index, (v.co[a] / across + du + side * 0.37, v.co[b] / down + dv)) for v in f.verts]
            if flip:
                vs.reverse()
            thin = f.calc_area() / max(e.calc_length() for e in f.edges)
            self.f.append([i for i, _ in vs])
            self.uv.append([q for _, q in vs])
            self.k.append(layer)
            self.g.append(int(glow))
            self.c.append([(own[i - o] if own else base) + [grain] for i, _ in vs])
            self.e.append(thin < edge)
            self.s.append(smooth)
        bm.free()

    def unseen(self, tree, dirs):
        """Takes out the faces nobody can see from anywhere: the backs of boards, the inside of what is shut."""
        keep = []
        for p, f in enumerate(self.f):
            vs = [self.v[i] for i in f]
            mid = sum(vs, Vector()) / len(vs)
            n = sum((a.cross(b) for a, b in zip([v - mid for v in vs], [v - mid for v in vs[1:] + vs[:1]])), Vector()).normalized()
            def free(q):
                for d in dirs:
                    d = -d if d.dot(n) < 0 else d
                    if tree.ray_cast(q + n * 0.002, d, 4.0)[0] is None:
                        return True
                return False
            if any(free(q) for q in [mid] + [v.lerp(mid, 0.06) for v in vs]):
                keep.append(p)
        for a in ("f", "k", "c", "uv", "g", "e", "s"):
            setattr(self, a, [getattr(self, a)[p] for p in keep])

    def done(self):
        tv, tf = list(self.v), list(self.f)
        if self.ground:
            o = len(tv)
            tv += [Vector((x, y, 0)) for x, y in ((-9, -9), (9, -9), (9, 9), (-9, 9))]
            tf.append([o, o + 1, o + 2, o + 3])
        tree = BVHTree.FromPolygons(tv, tf)
        rr, dirs = random.Random(3), []
        while len(dirs) < 90:
            dirs.append(Vector([rr.gauss(0, 1) for _ in range(3)]).normalized())
        self.unseen(tree, dirs)
        dirs = dirs[:40]
        me = bpy.data.meshes.new(self.name)
        me.from_pydata([tuple(p) for p in self.v], [], self.f)
        for mt in MATS:
            me.materials.append(mt)
        me.update()
        uv, uv2 = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="Surface")
        ca = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
        li = 0
        for p, poly in enumerate(me.polygons):
            poly.material_index = self.g[p]
            poly.use_smooth = self.s[p]
            n, mid = poly.normal, poly.center
            for vi, q, paint in zip(poly.vertices, self.uv[p], self.c[p]):
                uv.data[li].uv, uv2.data[li].uv = q, (self.k[p], 0.0)
                r, g, b, a = paint
                if self.g[p] != 1:
                    co = me.vertices[vi].co
                    at = co.lerp(mid, 0.12) + n * 0.008          # a little in from the corner, clear of the neighbours
                    hit = tot = 0.0
                    for d in dirs:
                        w = d.dot(n)
                        if w < 0:
                            d, w = -d, -w
                        tot += w
                        h = tree.ray_cast(at, d, self.ao)
                        if h[0] is not None:
                            hit += w * (1 - h[3] / self.ao * 0.7)
                    s = max(0.3, 1 - 0.9 * hit / tot)
                    s *= 0.74 + 0.32 * min(1, max(0, co.z / self.tall)) if self.ground else 1.0
                    s *= 1 + 0.10 * noise.noise(co * 3.0)
                    if self.e[p]:
                        s *= 1.5
                        r, g, b = r + 0.02, g + 0.017, b + 0.012
                    s *= 1 + 0.12 * max(0, n.z)
                    r, g, b = r * s, g * s ** 1.06, b * s ** 1.14   # shade falls warm
                ca.data[li].color = (min(1, r), min(1, g), min(1, b), a)
                li += 1
        me.color_attributes.active_color = ca
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


class Smooth:
    """Lets the round pieces of ../crypt-decor (a skull, letters, wax) be added to a Box."""
    def __init__(self, box):
        self.box = box

    def add(self, bm, col, m=Matrix(), grain=0.4, glow=False, vary=0.08, paint=None, kind=None, along=None):
        self.box.add(bm, col, m, kind or MADE_OF.get(col, "stone"), grain, 0, glow, along, vary, not glow or glow == 2, paint)
        return self


# ---------------- shapes ----------------
def slab(x, y, z, cut=0.012, warp=0.0):
    """A board or block with its edges cut off. warp: how far its corners stray."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * x + R.uniform(-warp, warp), v.co.y * y + R.uniform(-warp, warp), v.co.z * z + R.uniform(-warp, warp)))
    if cut:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(cut, min(x, y, z) * 0.4), segments=1, affect="EDGES")
    return bm


def board(m, x, y, z, col, mat, cut=0.012, warp=0.003, **kw):
    kw.setdefault("edge", cut * 1.9)
    m.add(slab(x, y, z, cut, warp), col, mat, **kw)


def iron(m, x, y, z, col, mat, cut=0.006, **kw):
    board(m, x, y, z, col, mat, cut, 0.0, kind="iron", grain=0.3, vary=0.05, **kw)


def stud(m, p, d=(0, -1, 0), r=0.016, col="#8e8c88"):
    """A nail's head: a four-sided point."""
    p, d = Vector(p), Vector(d)
    q = T(p) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    bm = bmesh.new()
    rim = [bm.verts.new((r * math.cos(a), r * math.sin(a), 0)) for a in (PI / 4, PI * 0.75, PI * 1.25, PI * 1.75)]
    tip = bm.verts.new((0, 0, r * 0.7))
    for i in range(4):
        bm.faces.new((rim[i], rim[(i + 1) % 4], tip))
    m.add(bm, col, q, kind="iron", grain=0.1)


def ring(m, r, t, mat, col, seg=10, kind="iron"):
    """A plain ring lying flat, square in section."""
    m.add(lathe([(r - t, 0), (r, -t), (r + t, 0), (r, t), (r - t, 0)], seg), col, mat, kind=kind, grain=0.2, edge=0)


# ---------------- barrels ----------------
def belly(t, r, bulge):
    return r + bulge * math.sin(PI * (0.05 + 0.90 * t)) ** 0.85


def stave(n, i, h, r, bulge, rows, thick=0.045, cut=0.014, top=None):
    """One stave, standing at angle 0: a bent board with its outer long edges cut."""
    bm = bmesh.new()
    out = []
    for k in range(rows + 1):
        t = k / rows
        rr = belly(t, r, bulge)
        w = math.tan(PI / n) * rr
        out.append([bm.verts.new((x, y, t * h if k < rows else (top or h))) for x, y in
                    ((rr - thick, -w * (1 - thick / rr)), (rr - cut * 0.8, -w), (rr, -w + cut), (rr, w - cut), (rr - cut * 0.8, w), (rr - thick, w * (1 - thick / rr)))])
    for a, b in zip(out, out[1:]):
        for j in (0, 1, 2, 3, 4, 5):
            if j == 5 and a is not out[-2] and a is not out[0]:
                continue                                       # nobody sees the inside but at the rims
            bm.faces.new((a[j], a[(j + 1) % 6], b[(j + 1) % 6], b[j]))
    bm.faces.new(out[-1])
    bm.faces.new(out[0][::-1])
    bm.normal_update()
    return bm


def hoop(m, z, w, h, r, bulge, col, mat, seg, t=0.017, cut=0.007):
    """An iron band that follows the belly."""
    a, b = belly((z - w / 2) / h, r, bulge), belly((z + w / 2) / h, r, bulge)
    k = 1 / math.cos(PI / seg)                                # over the staves' flats
    prof = [(a - 0.004, z - w / 2), (a + t - cut, z - w / 2), (a + t, z - w / 2 + cut), (b + t, z + w / 2 - cut), (b + t - cut, z + w / 2), (b - 0.004, z + w / 2)]
    m.add(lathe_open([(x * k, y) for x, y in prof], seg), col, mat @ RZ(PI / seg), kind="iron", grain=0.3, edge=cut * 1.9, vary=0.05)


def lathe_open(prof, seg):
    bm = bmesh.new()
    rings = [[bm.verts.new((r * math.cos(TAU * s / seg), r * math.sin(TAU * s / seg), h)) for s in range(seg)] for r, h in prof]
    for a, b in zip(rings, rings[1:]):
        for s in range(seg):
            bm.faces.new((a[s], a[(s + 1) % seg], b[(s + 1) % seg], b[s]))
    return bm


def head(m, r, z, cols, mat, n=4, seg=12, thick=0.03):
    """The round end of a barrel, of n boards."""
    pts = [Vector((r * math.cos(TAU * (i + 0.5) / seg), r * math.sin(TAU * (i + 0.5) / seg))) for i in range(seg)]
    for i in range(n):
        x0, x1 = -r + 2 * r * i / n + 0.004, -r + 2 * r * (i + 1) / n - 0.004
        poly = pts
        for x, sg in ((x0, 1), (x1, -1)):                       # what is left of the round between two cuts
            out = []
            for a, b in zip(poly, poly[1:] + poly[:1]):
                ia, ib = (a.x - x) * sg >= 0, (b.x - x) * sg >= 0
                if ia:
                    out.append(a)
                if ia != ib:
                    out.append(a.lerp(b, (x - a.x) / (b.x - a.x)))
            poly = out
        if len(poly) < 3:
            continue
        bm = bmesh.new()
        top = [bm.verts.new((p.x, p.y, 0)) for p in poly]
        low = [bm.verts.new((p.x, p.y, -thick)) for p in poly]
        bm.faces.new(top)
        for j in range(len(poly)):
            bm.faces.new((top[j], low[j], low[(j + 1) % len(poly)], top[(j + 1) % len(poly)]))
        m.add(bm, R.choice(cols), mat @ T((0, 0, z + R.uniform(-0.004, 0.004))), along=1, vary=0.14)


def barrel(m, mat, h, r, bulge, woods, band, n=12, hoops=(0.09, 0.30, 0.70, 0.91), wide=0.062, skip=(), lid=True, floor=False, bung=True, rows=6, nail="#8e8c88"):
    last = None
    for i in range(n):
        if i in skip:
            continue
        col = R.choice([c for c in woods if c != last])
        last = col
        m.add(stave(n, i, h, r, bulge, rows, top=h + R.uniform(-0.012, 0.006)), col, mat @ RZ(TAU * i / n), along=2, edge=0.021, vary=0.06)
    for z in hoops:
        hoop(m, z * h, wide, h, r, bulge, band, mat, n)
        a = TAU * round(z * 31 % n) / n
        rr = belly(z, r, bulge) + 0.017
        for dz in (0,):
            stud(m, mat @ Vector((rr * math.cos(a), rr * math.sin(a), z * h + dz)), (mat.to_3x3() @ Vector((math.cos(a), math.sin(a), 0))), 0.02, nail)
    if lid:
        head(m, belly(1, r, bulge) - 0.03, h - 0.055, woods, mat, seg=n)
        if bung:
            m.add(lathe([(0.04, 0), (0.032, 0.03)], 7), woods[-1], mat @ T((0.13, 0.05, h - 0.058)), edge=0, vary=0)
    if floor:
        head(m, belly(0, r, bulge) - 0.03, 0.07, woods, mat, seg=n)


# ---------------- crates ----------------
def crate(m, mat, s, woods, frame, corner=None, nail="#8e8c88", brace=True, lid=True, sides=(0, 1, 2, 3), planks=4):
    """A cube of planks held by a heavy frame, a little wider than it is deep in its joints."""
    t = s * 0.13                                                # the frame's timbers
    inn = s - t * 0.7
    def wall(f, up, n):
        for i in range(n):
            w = inn / n
            board(m, w - 0.008, 0.03, inn, R.choice(woods), f @ T(((i - (n - 1) / 2) * w, 0, 0)) if up else f @ RY(PI / 2) @ T(((i - (n - 1) / 2) * w, 0, 0)), 0.012, along=2, vary=0.12)
    mid = mat @ T((0, 0, s / 2))
    if lid:                                                     # the dark behind the gaps
        m.add(slab(s * 0.86, s * 0.86, s * 0.86, 0), "#1d1612", mid, grain=0.2, vary=0)
    for q in sides:
        f = mid @ RZ(q * PI / 2)
        wall(f @ T((0, -s / 2 + 0.040, 0)), False, planks)
        if brace:
            L = (s - 2 * t) * math.sqrt(2) + t * 0.55
            board(m, t * 0.8, 0.034, L, frame, f @ T((0, -s / 2 + 0.022, 0)) @ RY(PI / 4 if q % 2 else -PI / 4), 0.010, along=2)
        for e in (-1, 1):
            board(m, s - 2 * t, t * 0.9, t, frame, f @ T((0, -s / 2 + t * 0.45, e * (s - t) / 2)), 0.014, along=0)
    if lid:
        wall(mid @ T((0, 0, s / 2 - 0.034)) @ RX(PI / 2), True, planks)
    for x in (-1, 1):
        for y in (-1, 1):
            c = mid @ T((x * (s - t) / 2, y * (s - t) / 2, 0))
            board(m, t, t, s, frame, c, 0.016, along=2)
            if corner:
                for z in (-1, 1):
                    iron(m, t * 1.28, t * 1.28, t * 1.28, corner, mid @ T((x * (s - t * 1.16) / 2, y * (s - t * 1.16) / 2, z * (s - t * 1.16) / 2)), 0.012)
                    for d in ((x, 0, 0), (0, y, 0)):
                        p = Vector((x * (s - t * 1.16) / 2, y * (s - t * 1.16) / 2, z * (s - t * 1.16) / 2)) + Vector(d) * t * 0.64
                        stud(m, mid @ p, mid.to_3x3() @ Vector(d), 0.013, nail)


# ---------------- leaving ----------------
def export(path, names=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    for o in bpy.context.scene.objects:
        o.select_set(names is None or o.name in names)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                              export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
    for o in bpy.context.scene.objects:
        if o.select_get():
            o.data.calc_loop_triangles()
            print("%-24s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))


def clear():
    for o in list(bpy.context.scene.objects):
        bpy.data.objects.remove(o)
