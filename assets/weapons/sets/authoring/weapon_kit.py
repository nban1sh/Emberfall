"""Tools for modelling weapons and shields in code, used by build_weapons.py.

Everything is in metres in Godot's own axes. A weapon points up (+Y) with the middle of the holding fist at
0,0,0, its flat sides face +Z and -Z, and a single cutting edge faces -X (away from the wrist). A shield stands
up (+Y) with its face to +Z and the arm behind 0,0,0.

There are no textures: each face has a material (paint, below) and the finished colour, with creases darkened and
edges worn bright, is baked into the vertices, which set_weapon.gdshader then lights like the armour."""
import math
import bpy, bmesh
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

TAU = 2 * math.pi
X, Y, Z = np.eye(3)


def unit(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def lerp(a, b, t):
    return a + (b - a) * t


def ease(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def paint(hexa, metal=0.0, rough=0.9, glow=0.0):
    """A material: colour, how metallic, how rough and how much it shines by itself."""
    h = hexa.lstrip('#')
    return (tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)), metal, rough, glow)


def steel(hexa):
    return paint(hexa, 0.65, 0.5)


def leather(hexa):
    return paint(hexa, 0.0, 0.72)


def light(hexa, glow=1.0):
    return paint(hexa, 0.0, 1.0, glow * 0.6)


def curve(points, n):
    """A smooth line of n points through the given ones (Catmull-Rom)."""
    p = np.asarray(points, float)
    p = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]])
    out = []
    for q in np.linspace(0, len(p) - 3 - 1e-9, n):
        i = int(q)
        t = q - i
        a, b, c, d = p[i:i + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out)


def turn_y(a):
    """Turns points about the weapon's length."""
    c, s = math.cos(a), math.sin(a)
    return lambda p: np.array([p[0] * c + p[2] * s, p[1], -p[0] * s + p[2] * c])


def shift(v, then=None):
    v = np.asarray(v, float)
    return lambda p: (then(np.asarray(p) + v) if then else np.asarray(p) + v)


class Model:
    def __init__(s):
        s.v, s.f, s.m = [], [], []
        s.even = {}   # points that take their shade from here, not from what stands round them

    # ---- the one way in: a closed solid. Its faces are turned outwards here.
    def add(s, pts, faces, mats, xf=None):
        pts = [np.asarray(xf(p) if xf else p, float) for p in pts]
        if not isinstance(mats, list):
            mats = [mats] * len(faces)
        bm = bmesh.new()
        seen, idx = {}, []
        for p in pts:
            k = tuple(np.round(p, 6))
            if k not in seen:
                seen[k] = bm.verts.new(p)
            idx.append(seen[k])
        made = []
        for f, m in zip(faces, mats):
            vs, keep = [], []
            for i in f:
                if idx[i] not in vs:
                    vs.append(idx[i])
                    keep.append(i)
            if len(vs) < 3:
                continue
            try:
                made.append((bm.faces.new(vs), keep, m))
            except ValueError:
                pass
        bm.normal_update()
        before = [f.normal.copy() for f, _, _ in made]
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        turned = [f.normal.dot(b) < 0 for (f, _, _), b in zip(made, before)]
        if bm.calc_volume(signed=True) < 0:
            turned = [not t for t in turned]
        n = len(s.v)
        s.v += [tuple(p) for p in pts]
        for (_, keep, m), t in zip(made, turned):
            s.f.append(tuple(i + n for i in (keep[::-1] if t else keep)))
            s.m.append(m)
        bm.free()

    def loft(s, rings, mat, xf=None, closed=False):
        """A skin over rings of points. mat: a material, or mat(row, column)."""
        R = np.asarray(rings, float)
        a, b = R.shape[:2]
        F, M = [], []
        for i in range(a if closed else a - 1):
            for j in range(b):
                k, q = (j + 1) % b, (i + 1) % a
                F.append((i * b + j, i * b + k, q * b + k, q * b + j))
                M.append(mat(i, j) if callable(mat) else mat)
        if not closed:
            F += [tuple(range(b)), tuple((a - 1) * b + j for j in range(b))]
            M += [mat(0, 0), mat(a - 2, 0)] if callable(mat) else [mat, mat]
        s.add(R.reshape(-1, 3), F, M, xf)

    def turned(s, prof, mat, seg=12, flat=1.0, xf=None):
        """A shape turned on a lathe: prof = [(radius, height), ...]; flat squashes it front to back.
        mat may be a list, one per step of the profile."""
        A = np.linspace(0, TAU, seg, endpoint=False) + math.pi / seg
        s.loft([[(r * math.cos(t), y, r * flat * math.sin(t)) for t in A] for r, y in prof],
               (lambda i, j: mat[i]) if isinstance(mat, list) else mat, xf)

    def tube(s, path, radii, mat, seg=8, flat=1.0, side=None, xf=None, closed=False, square=False):
        """A bar along a path, with a radius per point (or one for all). side: the direction the wide way of the
        section points; flat: how thick the other way is. square gives it four corners."""
        P = np.asarray(path, float)
        r = np.broadcast_to(np.asarray(radii, float), (len(P),))
        T = np.roll(P, -1, 0) - np.roll(P, 1, 0) if closed else np.gradient(P, axis=0)
        n = np.asarray(side, float) if side is not None else np.cross(unit(T[0]), [0.31, 0.52, 0.79])
        A = np.array([0.5, 1.5, 2.5, 3.5]) * math.pi / 2 if square else np.linspace(0, TAU, seg, endpoint=False)
        k = math.sqrt(2) if square else 1.0
        rings = []
        for p, t, q in zip(P, T, r):
            t = unit(t)
            a = unit(n - t * (n @ t))
            n = a if side is None else n
            b = np.cross(t, a)
            rings.append([p + a * q * k * math.cos(x) + b * q * k * flat * math.sin(x) for x in A])
        s.loft(rings, mat, xf, closed)

    def spike(s, base, tip, r, mat, bend=(0, 0, 0), seg=7, n=5, xf=None):
        """A thorn, horn or tooth from base to tip, bowed by bend at its middle."""
        base, tip, bend = (np.asarray(q, float) for q in (base, tip, bend))
        t = np.linspace(0, 1, n)
        s.tube([lerp(base, tip, x) + bend * 4 * x * (1 - x) for x in t], [r * (1 - x) ** 0.8 + 0.0006 for x in t], mat, seg, xf=xf)

    def plate(s, outline, thick, mat, bevel=0.003, rim=None, xf=None):
        """A flat piece cut to an outline in the X-Y plane, with bevelled edges (rim: their material)."""
        P = np.asarray(outline, float)
        n = len(P)
        area = sum(P[i][0] * P[(i + 1) % n][1] - P[(i + 1) % n][0] * P[i][1] for i in range(n))
        if area < 0:
            P = P[::-1]
        ins = []
        for i in range(n):
            a, b = unit(P[i] - P[i - 1]), unit(P[(i + 1) % n] - P[i])
            na, nb = np.array([-a[1], a[0]]), np.array([-b[1], b[0]])
            m = unit(na + nb)
            ins.append(P[i] + m * bevel / max(m @ na, 0.45))
        h = thick / 2
        lay = [(ins, h), (P, h - min(bevel, h * 0.8)), (P, -h + min(bevel, h * 0.8)), (ins, -h)]
        pts = [(q[0], q[1], z) for L, z in lay for q in L]
        F = [tuple(range(n)), tuple(range(3 * n, 4 * n))]
        M = [mat, mat]
        for i in range(3):
            for j in range(n):
                k = (j + 1) % n
                F.append((i * n + j, i * n + k, (i + 1) * n + k, (i + 1) * n + j))
                M.append(rim or mat)
        s.add(pts, F, M, xf)

    def blade(s, outline, thick, flat, edge, core=None, bevel=0.35, fuller=0.0, fuller_end=0.8, fuller_start=0.0,
              bend=None, rows=22, spine=False, tip_thick=0.35, smooth=True):
        """A blade. outline = [(height, reach towards -X, reach towards +X), ...] from guard to tip.
        core: the material of the groove down the middle (fuller = its half width as a share of the blade's).
        bend(y) moves the middle line sideways. spine: the +X side is a blunt back. Every facet has hard edges."""
        o = np.asarray(outline, float)
        ys = np.concatenate([np.linspace(o[0][0], o[-1][0], rows), o[:, 0]]) if not smooth else None
        if smooth:
            row = curve(o, rows)
            row[:, 1:] = np.maximum(row[:, 1:], 0.0005)
        else:
            ys = np.unique(np.round(ys, 5))
            row = np.stack([ys, np.maximum(np.interp(ys, o[:, 0], o[:, 1]), 0.0005), np.maximum(np.interp(ys, o[:, 0], o[:, 2]), 0.0005)], 1)
        y0, y1 = row[0][0], row[-1][0]
        cols = []
        for y, l, r in row:
            t = (y - y0) / (y1 - y0)
            T = thick / 2 * lerp(1, tip_thick, t ** 1.5)
            w = l + r
            T *= min(1.0, w / (thick * 1.6) + 0.05)
            on = core is not None and fuller_start <= t <= fuller_end
            f = min(l, r) * fuller if core is not None else 0
            if core is not None and t > fuller_end - 0.12:
                f *= max(0.0, min(1.0, (fuller_end - t) / 0.12))
            d = T * 0.45 if on else 0
            c = bend(y) if bend else 0
            bl, br = l * bevel, (r * 0.12 if spine else r * bevel)
            cols.append([(c - l, y, 0), (c - l + bl, y, T), (c - f, y, T), (c, y, T - d), (c + f, y, T), (c + r - br, y, T), (c + r, y, T * 0.55 if spine else 0)])
        pts, F, M = [], [], []
        k = len(cols)

        def strip(a, b, m, sg):
            n = len(pts)
            for i in range(k):
                for q in (a, b):
                    p = cols[i][q]
                    pts.append((p[0], p[1], p[2] * sg))
            for i in range(k - 1):
                F.append((n + 2 * i, n + 2 * i + 1, n + 2 * i + 3, n + 2 * i + 2))
                t = (row[i][0] + row[i + 1][0]) / 2
                on = (t - y0) / (y1 - y0) <= fuller_end
                M.append(m if m is not core or on else flat)
        for sg in (1, -1):
            strip(0, 1, edge, sg)
            strip(1, 2, flat, sg)
            strip(2, 3, core or flat, sg)
            strip(3, 4, core or flat, sg)
            strip(4, 5, flat, sg)
            strip(5, 6, flat if spine else edge, sg)
        if spine:   # the blunt back between both sides
            n = len(pts)
            for i in range(k):
                for sg in (1, -1):
                    p = cols[i][6]
                    pts.append((p[0], p[1], p[2] * sg))
            for i in range(k - 1):
                F.append((n + 2 * i, n + 2 * i + 1, n + 2 * i + 3, n + 2 * i + 2))
                M.append(flat)
        for i in (0, k - 1):   # ends
            n = len(pts)
            c = cols[i]
            pts += [(p[0], p[1], p[2]) for p in c] + [(p[0], p[1], -p[2]) for p in c[::-1]]
            F.append(tuple(range(n, n + 14)))
            M.append(flat)
        s.add(pts, F, M)

    def grip(s, y0, y1, r, mat, cord=None, turns=7, flat=0.86, swell=0.12, seg=10):
        """A handle with a cord wound round it."""
        n = max(int((y1 - y0) / 0.02), 4)
        thick = lambda t: r * (1 + swell * math.sin(math.pi * t))
        s.turned([(thick(i / n), lerp(y0, y1, i / n)) for i in range(n + 1)], mat, seg, flat)
        if cord:
            T = np.linspace(0.02, 0.98, int(turns * 9) + 1)
            s.tube([(math.cos(TAU * turns * t) * thick(t), lerp(y0, y1, t), math.sin(TAU * turns * t) * thick(t) * flat) for t in T],
                   0.0030, cord, 4, flat=0.65, side=Y)

    def gem(s, c, n, w, h, depth, mat, up=Y, seg=10, xf=None, diamond=False):
        """A cut stone sitting on a surface at c, facing n."""
        c, n = np.asarray(c, float), unit(n)
        a = unit(np.cross(up, n))
        b = np.cross(n, a)
        A = np.linspace(0, TAU, 4 if diamond else seg, endpoint=False)
        s.loft([[c + a * w * k * math.cos(t) + b * h * k * math.sin(t) + n * d for t in A]
                for d, k in ((-depth * 0.5, 1.0), (depth * 0.25, 1.0), (depth, 0.55))], mat, xf)

    def ring(s, c, normal, R, r, mat, n=16, seg=6, xf=None, start=0.0, sweep=TAU, stretch=1.0, up=Y):
        """A ring, or part of one."""
        c, normal = np.asarray(c, float), unit(normal)
        a = unit(np.cross(up, normal))
        b = np.cross(normal, a)
        whole = sweep >= TAU - 1e-6
        T = start + np.linspace(0, sweep, n, endpoint=not whole)
        s.tube([c + a * R * math.cos(t) + b * R * stretch * math.sin(t) for t in T], r, mat, seg, side=None if whole else normal, xf=xf, closed=whole)

    def chain(s, path, mat, size=0.016, r=0.0023, n=8, seg=4):
        """Links along a path, every other one on edge."""
        P = np.asarray(path, float)
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
        cnt = max(int(d[-1] / (size * 0.72)), 1)
        at = lambda x: np.array([np.interp(x, d, P[:, k]) for k in range(3)])
        for i in range(cnt):
            x = (i + 0.5) / cnt * d[-1]
            t = unit(at(min(x + 0.003, d[-1])) - at(max(x - 0.003, 0)))
            q = unit(np.cross(t, [0.2, 0.3, 0.9]))
            q = q if i % 2 else np.cross(t, q)
            w = np.cross(t, q)
            c = at(x)
            s.tube([c + t * size * 0.5 * math.cos(a) + w * size * 0.30 * math.sin(a) for a in np.linspace(0, TAU, n, endpoint=False)], r, mat, seg, closed=True)

    # ---- shields
    def shell(s, reach, dome, front, back, rim, rim_r=0.014, rings=7, seg=40, thick=0.012, rim_flat=0.8):
        """The body of a shield. reach(angle) = how far the outline is from the middle (angle 0 = up, growing towards
        +X), dome(x, y) = how far the face stands forward, front(share of the way out, angle) = its material."""
        A = np.linspace(0, TAU, seg, endpoint=False)
        D = np.stack([np.sin(A), np.cos(A)], 1)
        R = np.array([reach(a) for a in A])
        rad = np.linspace(0, 1, rings + 1)[1:]
        pts, F, M = [], [], []
        for side, off in ((1, 0.0), (-1, -thick)):
            n = len(pts)
            pts.append((0, 0, dome(0, 0) + off))
            for q in rad:
                for d, r in zip(D, R):
                    x, y = d * r * q
                    pts.append((x, y, dome(x, y) + off))
            for j in range(seg):
                k = (j + 1) % seg
                mid = TAU * (j + 0.5) / seg
                F.append((n, n + 1 + j, n + 1 + k))
                M.append(front(rad[0] / 2, mid) if side > 0 else back)
                for i in range(rings - 1):
                    a, b = n + 1 + i * seg, n + 1 + (i + 1) * seg
                    F.append((a + j, a + k, b + k, b + j))
                    M.append(front((rad[i] + rad[i + 1]) / 2, mid) if side > 0 else back)
        e, g = 1 + (rings - 1) * seg, 1 + rings * seg + 1 + (rings - 1) * seg
        for j in range(seg):
            k = (j + 1) % seg
            F.append((e + j, e + k, g + k, g + j))
            M.append(back)
        s.add(pts, F, M)
        n = len(pts) // 2   # an even shade over the wide face, a little darker towards the rim
        s.even.update({(round(x, 5), round(-z, 5), round(y, 5)): 1.0 - 0.32 * ((k - 1) // seg / (rings - 1)) ** 3 if k else 1.0 for k, (x, y, z) in enumerate(pts[:n])})
        path = [(d[0] * r, d[1] * r, dome(d[0] * r, d[1] * r) - thick / 2) for d, r in zip(D, R)]
        s.tube(path, rim_r, rim, 6, flat=rim_flat, closed=True, side=Z)

    def band(s, path, width, dome, mat, lift=0.006, rim=None):
        """A raised strip lying on a shield's face along a path in X-Y; width is one number or one per point."""
        P = np.asarray(path, float)
        T = np.gradient(P, axis=0)
        W = np.broadcast_to(np.asarray(width, float), (len(P),))
        rings = []
        for p, t, w in zip(P, T, W):
            t = unit(t)
            a = np.array([t[1], -t[0]])
            w = max(w, 0.0008)
            b = min(0.003, w * 0.4)
            ring = []
            for x, h in ((-w, -0.004), (-w, lift * 0.6), (-w + b, lift), (w - b, lift), (w, lift * 0.6), (w, -0.004)):
                q = p + a * x
                ring.append((q[0], q[1], dome(*q) + h))
            rings.append(ring)
        s.loft(rings, (lambda i, j: mat if j == 2 else rim) if rim else mat)

    def dot(s, x, y, dome, r, mat, h=0.6, seg=8):
        """A rivet on a shield's face."""
        z = dome(x, y)
        A = np.linspace(0, TAU, seg, endpoint=False)
        s.loft([[(x + r * k * math.cos(a), y + r * k * math.sin(a), z + r * d) for a in A] for d, k in ((-0.4, 1), (h * 0.35, 1), (h * 0.85, 0.7), (h, 0.25))], mat)

    def straps(s, dome, mat, buckle):
        """The arm strap and the hand grip on the back."""
        for x0, w in ((-0.075, 0.020), (0.105, 0.015)):
            z = dome(x0, 0) - 0.014
            s.tube(curve([(x0, -0.075, z), (x0, -0.045, z - 0.045), (x0, 0.045, z - 0.045), (x0, 0.075, z)], 9), w, mat, square=True, flat=0.16, side=X)
            for y in (-0.075, 0.075):
                s.turned([(0.008, -0.004), (0.008, 0.002), (0.004, 0.005)], buckle, 6, xf=lambda p, x0=x0, y=y, z=z: np.array([x0 + p[0], y + p[2], z - p[1]]))

    # ---- finishing
    def forward(s, d):
        """Moves everything towards +Z."""
        s.v = [(x, y, z + d) for x, y, z in s.v]
        s.even = {(a, round(b - d, 5), c): k for (a, b, c), k in s.even.items()}

    def write(s, path, wear=1.0, tone=None):
        """Bakes creases, worn edges and mottling into the colours and exports. tone(p) multiplies the colour by place."""
        me = bpy.data.meshes.new(path.split('/')[-1][:-4])
        blend = [(x, -z, y) for x, y, z in s.v]   # Godot's axes to Blender's
        me.from_pydata(blend, [], s.f)
        ob = bpy.data.objects.new(me.name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.update()
        for p in me.polygons:
            p.use_smooth = True
        key = lambda p: tuple(np.round(p, 5))
        bm = bmesh.new()
        seen = {}
        for p in blend:
            if key(p) not in seen:
                seen[key(p)] = bm.verts.new(p)
        for f in s.f:
            try:
                bm.faces.new([seen[key(blend[i])] for i in f])
            except ValueError:
                pass
        bm.normal_update()
        tree = BVHTree.FromBMesh(bm)
        g = (1 + 5 ** 0.5) / 2
        dirs = []
        for i in range(28):
            z = (i + 0.5) / 28 * 2 - 1
            r = math.sqrt(1 - z * z)
            dirs.append(Vector((math.cos(TAU * i / g) * r, math.sin(TAU * i / g) * r, z)))
        shade = {}
        for k, v in seen.items():
            p = v.co + v.normal * 0.0015
            hit = tot = 0.0
            for d in dirs:
                c = d.dot(v.normal)
                if c <= 0.05:
                    continue
                tot += c
                h = tree.ray_cast(p, d, 0.05)[3]
                if h is not None:
                    hit += c * (1 - h / 0.05) ** 0.5
            sharp = max([e.calc_face_angle_signed(0) for e in v.link_edges if len(e.link_faces) == 2] or [0])
            x, y, z = v.co
            n = 0.5 + 0.5 * math.sin(x * 61 + math.sin(z * 47) * 2) * math.sin(z * 33 + y * 39)
            shade[k] = (s.even.get(tuple(round(float(q), 5) for q in k), 1 - hit / max(tot, 1e-6)), min(max((sharp - 0.25) / 0.9, 0), 1) * (0.45 + 0.55 * n) * wear, n, tone((x, z, -y)) if tone else 1.0)
        bm.free()
        col = me.color_attributes.new('Col', 'FLOAT_COLOR', 'CORNER').data
        uv, uv2 = me.uv_layers.new(name='UVMap').data, me.uv_layers.new(name='Glow').data
        keys = [key(p) for p in blend]
        for p, m in zip(me.polygons, s.m):
            (r, gr, b), metal, rough, glow = m
            for l in p.loop_indices:
                ao, edge, n, tn = shade[keys[me.loops[l].vertex_index]]
                k = lerp(0.55, 1.03, ao) * lerp(0.94, 1.04, n) * tn if glow == 0 else 1.0
                up = edge * (0.30 if metal > 0.3 else 0.12) if glow == 0 else 0.0
                col[l].color = tuple(min(max(lerp(c * k, min(c * 1.35 + 0.14, 1), up), 0), 1) for c in (r, gr, b)) + (1.0,)
                uv[l].uv = (metal, 1 - rough)      # the exporter flips the second number
                uv2[l].uv = (glow, 1.0)
        me.set_sharp_from_angle(angle=math.radians(40))
        me.validate()
        bpy.ops.object.select_all(action='DESELECT')
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=path, export_format='GLB', use_selection=True, export_animations=False, export_materials='NONE',
                                  export_yup=True, export_vertex_color='ACTIVE', export_active_vertex_color_when_no_material=True)
        a = np.array(s.v)
        print('OK', me.name, sum(len(p.vertices) - 2 for p in me.polygons), 'triangles', np.round(a.min(0), 2), np.round(a.max(0), 2), flush=True)
