"""The skeletons of the crypt: bones, armour and grave cloth, for scripts/skeleton_model.gd.

    pip install bpy        (or Blender 5's own Python)
    python build_skeleton.py skeleton_joints.json OUTDIR skeleton_body
    python build_skeleton.py skeleton_big_joints.json OUTDIR skeleton_big_body
The joints come from bake_rig.gd.txt and dump_joints.gd.txt (Godot space: Y up, +Z forward, left = +X).
Each kind of surface is its own material, and the game picks which to show: Bone and Eye always (but
the ribs, the mesh called Cage, only without the armour),
Cloth (loincloth and belt), Cowl (shroud), Scrap (one shoulder plate), Iron (the full armour).
Colour is painted into the vertices. Takes about 15 seconds a body.
"""
import bpy, bmesh, math, sys, os, json, random
from mathutils import Vector, Matrix, Quaternion, noise

JFILE, OUT, NAME = sys.argv[1:4]
BIG = "big" in NAME      # the brutes: thicker bones on the broad rig
G = 1.3 if BIG else 1.0
os.makedirs(OUT, exist_ok=True)
random.seed(11)

bpy.ops.wm.read_factory_settings(use_empty=True)
scn = bpy.context.scene

RAW = json.load(open(JFILE))
# Godot (x, y up, z fwd) -> Blender (x, -z, y): the body faces -Y, its left is +X.
J = {n: Vector((d["p"][0], -d["p"][2], d["p"][1])) for n, d in RAW.items()}
PAR = {n: d["parent"] for n, d in RAW.items()}
# Put the feet on the ground and work in metres for a body of this height.
z0 = min(v.z for v in J.values())
for n in J:
    J[n].z -= z0
U = ((J["HeadTop_End"].z if "HeadTop_End" in J else J["Head"].z + 0.2)) / 1.82  # 1.0 for a 1.8 m man
print("U", U)

FWD = Vector((0, -1, 0))
BACKV = Vector((0, 1, 0))
UP = Vector((0, 0, 1))
LEFT = Vector((1, 0, 0))


def P(n):
    return J[n].copy()


def has(n):
    return n in J


def link(ob):
    scn.collection.objects.link(ob)
    return ob


BONY = ("bone", "cage", "tooth")     # "cage": ribs and shoulder blades, left off under a breastplate
PIECES = []  # (object, bone or {bone: share} or a function of the point giving that, kind of surface)


def add_piece(ob, bone, kind="bone"):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    PIECES.append((ob, bone, kind))
    return ob


# ------------------------------------------------------------------ mesh makers
def tube(pts, radii, segs=6, flat=1.0, up=UP, cap=True):
    bm = bmesh.new()
    rings = []
    n = len(pts)
    for i, p in enumerate(pts):
        p = Vector(p)
        d = (Vector(pts[min(i + 1, n - 1)]) - Vector(pts[max(i - 1, 0)])).normalized()
        side = d.cross(up)
        if side.length < 1e-4:
            side = d.cross(Vector((0, 1, 0)))
        side.normalize()
        nrm = side.cross(d).normalized()
        ring = []
        for s in range(segs):
            a = 2 * math.pi * s / segs
            ring.append(bm.verts.new(p + side * math.cos(a) * radii[i] * flat + nrm * math.sin(a) * radii[i]))
        rings.append(ring)
    for i in range(n - 1):
        for s in range(segs):
            bm.faces.new((rings[i][s], rings[i][(s + 1) % segs], rings[i + 1][(s + 1) % segs], rings[i + 1][s]))
    if cap:
        if radii[-1] > 1e-5:
            bm.faces.new(rings[-1])
        if radii[0] > 1e-5:
            bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-6)
    me = bpy.data.meshes.new("tube")
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new("tube", me))


def bead(p, r, segs=8, rings=5):
    """Ellipsoid r=(x,y,z) at p."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    for v in bm.verts:
        v.co = Vector((v.co.x * r[0], v.co.y * r[1], v.co.z * r[2])) + Vector(p)
    me = bpy.data.meshes.new("bead")
    bm.to_mesh(me)
    bm.free()
    return link(bpy.data.objects.new("bead", me))


def bez(p0, p1, p2, n):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [p0 * (1 - t) ** 2 + p1 * 2 * t * (1 - t) + p2 * t * t for t in [i / (n - 1) for i in range(n)]]


K = 0.575  # an isolated metaball's surface sits at about 0.575 x its radius (threshold 0.6, stiffness 2)
_mbn = [0]


class Blob:
    """Metaball sculpt -> voxel remesh -> smooth -> decimate."""

    def __init__(self, res):
        _mbn[0] += 1
        self.mb = bpy.data.metaballs.new("mb%d" % _mbn[0])
        self.mb.resolution = res
        self.mb.render_resolution = res
        self.mb.threshold = 0.6
        self.ob = link(bpy.data.objects.new("mbo%d" % _mbn[0], self.mb))
        self.res = res

    def ball(self, p, r, rot=None, neg=False, stiff=2.0):
        """r: surface radii (x, y, z) or one number."""
        if not isinstance(r, (tuple, list)):
            r = (r, r, r)
        m = max(r)
        e = self.mb.elements.new(type="ELLIPSOID")
        e.co = Vector(p)
        e.radius = m / K
        e.size_x, e.size_y, e.size_z = r[0] / m, r[1] / m, r[2] / m
        e.stiffness = stiff
        e.use_negative = neg
        if rot:
            e.rotation = rot
        return e

    def rod(self, a, b, r, stiff=2.0):
        a, b = Vector(a), Vector(b)
        e = self.mb.elements.new(type="CAPSULE")
        e.co = (a + b) / 2
        e.radius = r / K
        e.size_x = (b - a).length / 2
        e.rotation = Vector((1, 0, 0)).rotation_difference((b - a).normalized())
        e.stiffness = stiff
        return e

    def mesh(self, tris, voxel=None, smooth=3):
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = self.ob
        self.ob.select_set(True)
        bpy.ops.object.convert(target="MESH")
        ob = bpy.context.active_object
        rm = ob.modifiers.new("rm", "REMESH")
        rm.mode = "VOXEL"
        rm.voxel_size = voxel or self.res
        bpy.ops.object.modifier_apply(modifier="rm")
        if smooth:
            sm = ob.modifiers.new("sm", "SMOOTH")
            sm.iterations = smooth
            sm.factor = 0.5
            bpy.ops.object.modifier_apply(modifier="sm")
        n = len(ob.data.polygons) * 2
        if n > tris:
            dec = ob.modifiers.new("dec", "DECIMATE")
            dec.ratio = tris / n
            bpy.ops.object.modifier_apply(modifier="dec")
        return ob


def frame(a, b):
    """Unit axis along a->b and two side axes (x-ish, y-ish)."""
    d = (b - a).normalized()
    s = d.cross(FWD)
    if s.length < 0.3:
        s = d.cross(UP)
    s.normalize()
    t = s.cross(d).normalized()
    return d, s, t


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def shell(fn, nu, nv, thick, closed=True, skip=None):
    """A sheet of iron or cloth from fn(u, v), u round and v down, given a thickness."""
    bm = bmesh.new()
    cols = nu if closed else nu + 1
    g = [[bm.verts.new(fn(i / nu, j / nv)) for j in range(nv + 1)] for i in range(cols)]
    for i in range(nu):
        for j in range(nv):
            if skip and skip(i, j):
                continue
            a, b = g[i], g[(i + 1) % cols]
            bm.faces.new((a[j], b[j], b[j + 1], a[j + 1]))
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    me = bpy.data.meshes.new("shell")
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new("shell", me))
    so = ob.modifiers.new("so", "SOLIDIFY")
    so.thickness = thick
    so.offset = 0.0
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="so")
    return ob


def cut(ob, cutters):
    """Boolean-subtract ellipsoid cutters [(centre, radii, roll)], for crisp holes."""
    for cp, cr, roll in cutters:
        cu = bead((0, 0, 0), cr, 16, 10)
        cu.data.transform(Matrix.Translation(cp) @ Matrix.Rotation(roll, 4, "Y"))
        md = ob.modifiers.new("cut", "BOOLEAN")
        md.operation = "DIFFERENCE"
        md.solver = "EXACT"
        md.object = cu
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(cu)


# ------------------------------------------------------------------ skull
head, top = P("Head"), P("HeadTop_End")
k = (top - head).length / 0.2 * (1.2 if not BIG else 1.12)
# the joints lean forward through the head; the skull stands upright over the neck joint
c = Vector((0, head.y - 0.035 * k, head.z + 0.092 * k))


def L(x, y, z):
    """skull-local offset in Blender axes (x left, -y forward, z up), metres for a 20 cm head."""
    return c + Vector((x, y, z)) * k


sk = Blob(0.0042 * k)
sk.ball(L(0, 0.014, 0.036), (0.075, 0.1, 0.08))                     # cranium
sk.ball(L(0, -0.046, 0.046), (0.064, 0.05, 0.052))                  # forehead
sk.ball(L(0, 0.076, -0.008), (0.056, 0.04, 0.05))                   # back of the skull
for sx in (1, -1):
    sk.ball(L(sx * 0.12, 0.0, 0.02), (0.042, 0.08, 0.06), neg=True)            # flat sides
    sk.ball(L(sx * 0.084, -0.045, -0.004), (0.024, 0.03, 0.034), neg=True)     # sunken temple
    sk.ball(L(sx * 0.06, 0.035, -0.048), 0.012)                                # bump behind the ear
    # brow: a heavy ledge that slants down to the nose, so the face glowers
    sk.rod(L(sx * 0.014, -0.094, 0.021), L(sx * 0.055, -0.076, 0.035), 0.0105)
    # cheek bone, flaring wide, and the arch running back to the ear
    sk.ball(L(sx * 0.05, -0.081, -0.028), (0.022, 0.018, 0.016))
    sk.rod(L(sx * 0.05, -0.08, -0.03), L(sx * 0.028, -0.088, -0.052), 0.0125)  # its foot on the jaw
    sk.rod(L(sx * 0.058, -0.078, -0.022), L(sx * 0.06, -0.07, 0.026), 0.0085)  # outer rim of the eye
    sk.rod(L(sx * 0.058, -0.07, -0.027), L(sx * 0.07, -0.005, -0.022), 0.0105)
    sk.ball(L(sx * 0.044, -0.09, -0.056), (0.014, 0.022, 0.018), neg=True)     # hollow cheek
sk.rod(L(0, -0.092, 0.024), L(0, -0.1, -0.014), 0.0125)               # bridge of the nose
sk.ball(L(0, -0.078, -0.05), (0.038, 0.034, 0.032))                 # upper jaw
sk.ball(L(0, -0.088, -0.068), (0.036, 0.024, 0.014))                # tooth ridge
skull = sk.mesh(6000, smooth=1)
cut(skull, [(L(sx * 0.036, -0.108, -0.001), (0.0235 * k, 0.04 * k, 0.0205 * k), sx * -0.35) for sx in (1, -1)]
    + [(L(sx * 0.009, -0.114, -0.034), (0.0095 * k, 0.03 * k, 0.018 * k), sx * 0.25) for sx in (1, -1)]
    + [(L(0.055, -0.03, 0.098), (0.014 * k, 0.017 * k, 0.03 * k), 0.5), (L(0.045, -0.052, 0.098), (0.007 * k, 0.012 * k, 0.026 * k), 0.4)])
dec = skull.modifiers.new("dec", "DECIMATE")
dec.ratio = min(1.0, 2400 / max(1, len(skull.data.polygons) * 2))
bpy.context.view_layer.objects.active = skull
bpy.ops.object.modifier_apply(modifier="dec")
add_piece(skull, "Head")

jw = Blob(0.0042 * k)
gape = -0.012
for sx in (1, -1):
    jw.rod(L(sx * 0.064, -0.01, -0.036), L(sx * 0.06, -0.016, -0.09 + gape), 0.012)      # ramus
    jw.ball(L(sx * 0.059, -0.018, -0.094 + gape), 0.0145)                                 # corner
    jw.rod(L(sx * 0.058, -0.018, -0.094 + gape), L(sx * 0.03, -0.08, -0.106 + gape), 0.0135)
    jw.rod(L(sx * 0.03, -0.08, -0.106 + gape), L(sx * 0.012, -0.094, -0.11 + gape), 0.0145)
    jw.ball(L(sx * 0.017, -0.096, -0.117 + gape), (0.014, 0.012, 0.012))                  # square chin
jw.ball(L(0, -0.094, -0.113 + gape), (0.016, 0.012, 0.016))
add_piece(jw.mesh(520, smooth=1), "Head")

for row, (zt, yb, n) in enumerate(((-0.078, -0.094, 8), (-0.094 + gape, -0.088, 8))):
    for i in range(n):
        if (row, i) in ((0, 2), (1, 5)):
            continue
        t = (i + 0.5) / n
        a = (t - 0.5) * 2.4
        x = math.sin(a) * 0.038
        y = yb - math.cos(a) * 0.012 + abs(t - 0.5) * 0.02
        ln = 0.0155 if abs(t - 0.5) < 0.28 else 0.012
        p = L(x, y, zt + (-ln * 0.45 if row == 0 else ln * 0.45))
        add_piece(bead(p, (0.0062 * k, 0.0055 * k, ln * k * 0.72), 6, 4), "Head", "tooth")
for sx in (1, -1):
    add_piece(bead(L(sx * 0.033, -0.074, -0.001), (0.0105 * k, 0.007 * k, 0.0085 * k), 8, 5), "Head", "eye")

# ------------------------------------------------------------------ rib cage: one barrel shape for bones and plate
hp, s1, s2, nk = P("Hips"), P("Spine1"), P("Spine2"), P("Neck")
SHX = P("LeftArm").x
Z1 = nk.z - 0.02 * U                 # top rib at the spine
Z0 = Z1 - 0.335 * U                  # lowest rib at the spine
CW = SHX * 0.66                      # half width of the cage at its widest
CD = 0.118 * U * (1.15 if BIG else 1.0)     # half depth
CY = s2.y - 0.022 * U                # middle of the cage, front to back


def cage(z):
    """Half width and half depth of the cage at height z: narrow at the neck, widest two thirds down."""
    t = max(0.0, min(1.0, (Z1 + 0.02 * U - z) / (Z1 + 0.02 * U - Z0 + 0.1 * U)))
    w = 0.46 + 0.54 * math.sin(min(1.0, t * 1.75) * math.pi / 2)
    w *= 1.0 - 0.2 * smooth(0.62, 1.0, t)
    return CW * w, CD * (0.62 + 0.38 * math.sin(min(1.0, t * 1.5) * math.pi / 2)) * (1.0 - 0.1 * smooth(0.7, 1.0, t))


def seg_bone(z):
    return "Spine2" if z > s2.z - 0.05 * U else ("Spine1" if z > s1.z + 0.01 * U else ("Spine" if z > P("Spine").z else "Hips"))


# spine: heavy vertebrae in one gentle curve from the pelvis to the skull
def spine_pt(t):
    a, b = hp + BACKV * 0.055 * U + UP * 0.03 * U, nk + BACKV * 0.018 * U
    p = a.lerp(b, t)
    p.y += math.sin(t * math.pi) * 0.055 * U - math.sin(max(0, (0.35 - t) / 0.35) * math.pi) * 0.02 * U
    return p


NVERT = 13
for i in range(NVERT):
    t = i / (NVERT - 1)
    p = spine_pt(t)
    bn = seg_bone(p.z)
    r = (0.034 - 0.011 * t) * U * G
    add_piece(bead(p, (r, r * 0.86, r * 0.56), 8, 5), bn)
    tip = p + BACKV * (r + 0.026 * U) - UP * 0.018 * U
    add_piece(tube([p + BACKV * r * 0.4, tip], [0.011 * U * G, 0.0045 * U], 5), bn)
    if t < 0.4:
        add_piece(tube([p - LEFT * 0.052 * U, p + LEFT * 0.052 * U], [0.005 * U, 0.005 * U], 5), bn)
add_piece(tube([spine_pt(i / 8) for i in range(6)], [0.015 * U * G] * 6, 6), "Spine")
add_piece(tube([spine_pt(i / 8) for i in range(4, 9)], [0.013 * U * G] * 5, 6), "Spine2")
na, nb = nk + BACKV * 0.02 * U, Vector((0, head.y + 0.02 * U, c.z - 0.045 * k))
for i in range(4):
    p = na.lerp(nb, i / 3)
    add_piece(bead(p, (0.024 * U * G, 0.021 * U * G, 0.013 * U), 8, 4), "Neck")
    add_piece(tube([p, p + BACKV * 0.036 * U - UP * 0.01 * U], [0.009 * U, 0.004 * U], 5), "Neck")
add_piece(tube([na, nb], [0.013 * U * G] * 2, 6), "Neck")

RIBS = 7
fronts = []
for i in range(RIBS):
    f = i / (RIBS - 1)
    z = Z1 + (Z0 - Z1) * f
    bn = "Spine2"        # the cage moves as one, and stays inside a breastplate
    for sx in (1, -1):
        th_max = math.pi * (0.9 if i < 5 else (0.74 if i == 5 else 0.6))
        broken = (sx, i) in ((-1, 3), (1, 5))
        if broken:
            th_max *= 0.62
        pts, n = [], 11
        for j in range(n):
            th = 0.1 + (th_max - 0.1) * j / (n - 1)
            q = th / math.pi
            zz = z + 0.02 * U * math.sin(q * math.pi) - 0.1 * U * q ** 1.5 * (1.0 if i < 5 else 0.7)
            w, d = cage(zz)
            pts.append(Vector((sx * w * math.sin(th) ** 0.85, CY + d * math.cos(th), zz)))
        r = (0.0155 - 0.0015 * abs(f - 0.4)) * U * G
        rad = [r * 0.8] + [r] * (n - 3) + [r * 0.95, r * (0.35 if broken else 0.8)]
        add_piece(tube(pts, rad, 6, flat=0.55), bn, "cage" if i else "bone")
    if i < 5:
        fronts.append((z - 0.085 * U, CY - cage(z - 0.085 * U)[1]))
st = Blob(0.0055 * U)
stt = Vector((0, fronts[0][1] + 0.012 * U, fronts[0][0] + 0.05 * U))
stb = Vector((0, fronts[4][1] - 0.002 * U, fronts[4][0] - 0.01 * U))
st.ball(stt, (0.036 * U, 0.013 * U, 0.03 * U))
st.rod(stt, stb, 0.019 * U)
st.ball(stb, (0.016 * U, 0.01 * U, 0.026 * U))
add_piece(st.mesh(320), "Spine2", "cage")

# ------------------------------------------------------------------ shoulders
for side, sx in (("Left", 1), ("Right", -1)):
    arm, shb = P(side + "Arm"), side + "Shoulder"
    # collarbone: a short S from the top of the breastbone to the point of the shoulder, lying close on the
    # ribs. It bends with both ends, so it stays joined when the shoulder moves, and goes under a breastplate.
    cs = stt + LEFT * sx * 0.022 * U + UP * 0.012 * U
    ce = arm + UP * 0.012 * U + BACKV * 0.006 * U - LEFT * sx * 0.02 * U
    c1 = cs.lerp(ce, 0.33) + FWD * 0.03 * U - UP * 0.004 * U
    c2 = cs.lerp(ce, 0.7) + BACKV * 0.022 * U + UP * 0.004 * U
    pts = [cs * (1 - t) ** 3 + c1 * 3 * t * (1 - t) ** 2 + c2 * 3 * t * t * (1 - t) + ce * t ** 3 for t in [i / 9 for i in range(10)]]

    def along(p, cs=cs, ce=ce, shb=shb):
        t = smooth(0.1, 0.85, (p.x - cs.x) / (ce.x - cs.x))
        return {"Spine2": 1.0 - t, shb: t}

    add_piece(tube(pts, [r * U * G for r in (0.0135, 0.0115, 0.01, 0.0095, 0.0095, 0.01, 0.0105, 0.0115, 0.0125, 0.011)], 7), along, "cage")
    sp = Blob(0.0055 * U)
    bc = Vector((sx * SHX * 0.5, CY + CD * 0.93, Z1 - 0.075 * U))
    turn = Quaternion(UP, -sx * 0.45)
    sp.ball(bc, (0.052 * U, 0.013 * U, 0.066 * U), rot=turn)
    sp.ball(bc - UP * 0.062 * U - LEFT * sx * 0.016 * U, (0.022 * U, 0.011 * U, 0.036 * U), rot=turn)
    acro = arm + BACKV * 0.022 * U - LEFT * sx * 0.03 * U      # tucked in behind the shoulder, not a second rail
    sp.rod(bc + UP * 0.012 * U - LEFT * sx * 0.02 * U, acro, 0.015 * U)
    sp.ball(acro, (0.02 * U, 0.018 * U, 0.014 * U))
    add_piece(sp.mesh(300), shb, "cage")

# ------------------------------------------------------------------ pelvis
pl = Blob(0.006 * U)


def H_(x, y, z):
    return hp + Vector((x * PW, y, z)) * U


PW = P("LeftUpLeg").x / 0.108
pl.ball(H_(0, 0.055, 0.02), (0.045 * U, 0.024 * U, 0.06 * U), rot=Quaternion(LEFT, -0.35))
for sx in (1, -1):
    sock = P(("Left" if sx > 0 else "Right") + "UpLeg") + UP * 0.01 * U
    for x, y, z, r in ((0.055, 0.04, 0.035, 0.036), (0.092, 0.012, 0.062, 0.042), (0.118, -0.022, 0.08, 0.034), (0.106, -0.04, 0.046, 0.024)):
        pl.ball(H_(sx * x, y, z), (r * U, 0.014 * U, r * U), rot=Quaternion(UP, -sx * 0.7))
    pl.rod(H_(sx * 0.124, -0.028, 0.092), H_(sx * 0.045, 0.055, 0.08), 0.0145 * U)
    pl.rod(H_(sx * 0.07, 0.03, 0.02), sock, 0.023 * U)
    pl.ball(sock, 0.04 * U)
    pl.rod(sock, H_(sx * 0.018, -0.055, -0.07), 0.015 * U)
    pl.rod(sock - UP * 0.01 * U, H_(sx * 0.055, 0.025, -0.105), 0.018 * U)
    pl.rod(H_(sx * 0.055, 0.025, -0.105), H_(sx * 0.02, -0.045, -0.092), 0.013 * U)
pl.ball(H_(0, -0.055, -0.078), (0.024 * U, 0.014 * U, 0.028 * U))
add_piece(pl.mesh(800), "Hips")


# ------------------------------------------------------------------ limbs
def long_bone(a, b, bone, rs, rt, rb, tris, extra=(), twin=None, bow=0.0):
    """A shaft pinched in the middle and flared into its joints. rt, rb: end radii (across, along)."""
    d = (b - a).normalized()
    ln = (b - a).length
    lb = Blob(min(0.0065 * U, rs * 0.42))
    mid = (a + b) / 2 + FWD * bow
    for p, q in ((a, mid), (mid, b)):
        lb.rod(p.lerp(q, 0.08), q, rs)
    rot = d.to_track_quat("Z", "Y")
    for p, r, s_ in ((a, rt, 1), (b, rb, -1)):
        lb.ball(p + d * s_ * r[1] * 0.5, (r[0], r[0] * 0.92, r[1]), rot=rot)
        lb.ball(p + d * s_ * (r[1] * 1.0 + ln * 0.07), (r[0] * 0.72, r[0] * 0.66, ln * 0.1), rot=rot)
    for p, r in extra:
        lb.ball(p, r)
    if twin:
        lb.rod(*twin)
    add_piece(lb.mesh(tris), bone)


for side, sx in (("Left", 1), ("Right", -1)):
    A, F, H = P(side + "Arm"), P(side + "ForeArm"), P(side + "Hand")
    out = LEFT * sx
    g = G * U
    long_bone(A, F, side + "Arm", 0.0205 * g, (0.042 * g, 0.036 * g), (0.036 * g, 0.026 * g), 380,
              extra=[(F + UP * 0.02 * g - out * 0.012 * U, 0.017 * g), (F - UP * 0.02 * g - out * 0.012 * U, 0.017 * g)])
    d = (H - F).normalized()
    off = FWD * 0.015 * g
    long_bone(F + out * 0.006 * U - off * 0.4, H - off * 0.8, side + "ForeArm", 0.0125 * g, (0.027 * g, 0.026 * g), (0.024 * g, 0.018 * g),
              380, extra=[(F + BACKV * 0.022 * g + d * 0.004 * U, 0.017 * g)], twin=(F + off * 1.5 + d * 0.035 * U, H + off * 1.2 - d * 0.02 * U, 0.011 * g))
    hand_bone = side + "Hand"
    fingers = [f for f in ("Index", "Middle", "Ring", "Pinky") if has(side + "Hand" + f + "1")]
    hb = Blob(0.0045 * U)
    hb.ball(H + d * 0.02 * U, (0.03 * U, 0.024 * U, 0.017 * U), rot=d.to_track_quat("Z", "Y"))
    add_piece(hb.mesh(140), hand_bone)
    for f in fingers:
        f1 = P(side + "Hand" + f + "1")
        add_piece(tube([H + d * 0.025 * U + (f1 - H - d * (f1 - H).dot(d)) * 0.4, (H + f1) / 2 + UP * 0.003 * U, f1], [0.0095 * U, 0.0075 * U, 0.0095 * U], 6), hand_bone)
        add_piece(bead(f1, (0.011 * U,) * 3, 6, 4), hand_bone)
    for f in ["Thumb"] + fingers:
        for i in (1, 2, 3):
            a, b = side + "Hand" + f + str(i), side + "Hand" + f + str(i + 1)
            if not (has(a) and has(b)):
                continue
            pa, pb_ = P(a), P(b)
            r = (0.0088 if f != "Pinky" else 0.0076) * U * (1.0 - 0.1 * (i - 1))
            if f == "Thumb" and i == 1:
                add_piece(tube([H + (pa - H) * 0.35, pa], [r * 0.95, r * 1.05], 6), hand_bone)
                add_piece(bead(pa, (r * 1.2,) * 3, 6, 4), hand_bone)
            if i == 3:      # a claw
                add_piece(tube([pa, pa.lerp(pb_, 0.5), pb_ + (pb_ - pa) * 0.12 - UP * 0.004 * U], [r, r * 0.85, r * 0.22], 6), a)
            else:
                add_piece(tube([pa, pa.lerp(pb_, 0.5), pb_], [r * 1.05, r * 0.8, r], 6), a)
                add_piece(bead(pb_, (r * 1.22,) * 3, 6, 4), a)

    UL, LG, FT = P(side + "UpLeg"), P(side + "Leg"), P(side + "Foot")
    long_bone(UL, LG + UP * 0.012 * U, side + "UpLeg", 0.0265 * g, (0.04 * g, 0.04 * g), (0.044 * g, 0.032 * g), 460,
              extra=[(UL + out * 0.048 * U - UP * 0.02 * U, 0.03 * g), (LG + out * 0.024 * g + UP * 0.016 * U, 0.028 * g), (LG - out * 0.024 * g + UP * 0.016 * U, 0.028 * g)], bow=0.012 * U)
    add_piece(bead(LG + FWD * 0.045 * g + UP * 0.012 * U, (0.026 * g, 0.015 * g, 0.03 * g), 8, 6), side + "Leg")
    long_bone(LG - UP * 0.02 * U, FT + UP * 0.004 * U, side + "Leg", 0.0205 * g, (0.043 * g, 0.032 * g), (0.03 * g, 0.022 * g), 440,
              extra=[(FT - out * 0.028 * g + UP * 0.008 * U, 0.018 * g)],
              twin=(LG + out * 0.036 * g + BACKV * 0.012 * U - UP * 0.05 * U, FT + out * 0.032 * g + UP * 0.006 * U, 0.0115 * g))
    toe, tend = P(side + "ToeBase"), P(side + "Toe_End")
    toe.z = max(toe.z, 0.018 * U)
    fl = Vector((toe.x - FT.x, toe.y - FT.y, 0)).normalized()
    fs = Vector((-fl.y, fl.x, 0))
    ft = Blob(0.006 * U)
    heel = Vector((FT.x, FT.y, 0)) - fl * 0.045 * U
    ft.ball(heel + UP * 0.034 * U, (0.028 * g, 0.034 * g, 0.032 * U))
    ft.ball(FT - UP * 0.03 * U, (0.032 * g, 0.036 * g, 0.026 * U))
    ft.rod(heel + UP * 0.05 * U, FT + fl * 0.03 * U - UP * 0.05 * U, 0.027 * U)
    ft.ball(FT + fl * 0.045 * U - UP * 0.075 * U, (0.036 * g, 0.034 * U, 0.024 * U))
    add_piece(ft.mesh(320), side + "Foot")
    for i in range(5):
        o = (i - 2) * 0.0165 * g
        base = FT + fl * 0.05 * U - UP * 0.085 * U + fs * o * 0.75
        ball_ = toe + fs * o * 1.15 - fl * abs(i - 2) * 0.006 * U
        add_piece(tube([base, (base + ball_) / 2 + UP * 0.008 * U, ball_], [0.0105 * U, 0.0085 * U, 0.011 * U], 6), side + "Foot")
        add_piece(bead(ball_, (0.0115 * U,) * 3, 6, 4), side + "Foot")
        e = ball_ + fl * (0.062 - 0.006 * abs(i - 2)) * U
        e.z = 0.007 * U
        add_piece(tube([ball_, (ball_ + e) / 2 + UP * 0.009 * U, e], [0.0105 * U, 0.009 * U, 0.004 * U], 6), side + "ToeBase")



# ------------------------------------------------------------------ armour, worn by the deeper dead
def outer(objs, origin, d, far):
    best = None
    for ob in objs:
        hit, loc, nrm, _ = ob.ray_cast(origin + d * far, -d)
        if hit:
            dist = (loc - origin).dot(d)
            best = dist if best is None else max(best, dist)
    return best


# helm: a deep war helm, open at the face, with cheek plates, a nose guard and a ridge
HC = L(0, 0.01, 0.02)


def helm_pt(u, v, lift=0.009):
    a = 2 * math.pi * u
    front = 0.5 + 0.5 * math.cos(a)                     # 1 at the face
    side = abs(math.sin(a))
    low = -0.085 + 0.125 * smooth(0.6, 0.93, front)     # low at the neck and cheeks, over the brow in front
    low -= 0.03 * smooth(0.5, 1.0, side) * smooth(0.45, 0.62, front)
    el = math.asin(max(-0.95, min(0.95, low / 0.115)))
    phi = el + (math.pi / 2 - el) * (1 - v)
    r = math.cos(phi)
    d = Vector((math.sin(a) * r * 0.09, -math.cos(a) * r * 0.115, math.sin(phi) * 0.115)).normalized()
    base = 1.0 / math.sqrt((d.x / 0.088) ** 2 + (d.y / 0.118) ** 2 + (d.z / 0.098) ** 2)   # a plain dome, not every dent
    dist = max((outer([skull], HC, d, 0.4 * k) or 0) , base * k * 0.97)
    if d.z < -0.05:                                      # hangs straight below the ears
        dist = base * k * 1.02
    return HC + d * (dist + lift * k)


NH = 36
add_piece(shell(helm_pt, NH, 10, 0.006 * k), "Head", "iron")
rim = [helm_pt(i / NH, 1.0, 0.011) for i in range(NH + 1)]
add_piece(tube(rim, [0.0075 * k] * (NH + 1), 6, cap=False), "Head", "iron")
ridge = [helm_pt(0.0, v, 0.013) for v in (0.95, 0.7, 0.4)] + [helm_pt(0.0, 0.0, 0.018)] + [helm_pt(0.5, v, 0.013) for v in (0.25, 0.5, 0.75)]
add_piece(tube(ridge, [0.009 * k, 0.011 * k, 0.013 * k, 0.014 * k, 0.013 * k, 0.01 * k, 0.006 * k], 6), "Head", "iron")
nt = helm_pt(0.0, 1.0, 0.011)
add_piece(tube([nt + UP * 0.012 * k, nt + Vector((0, -0.006, -0.02)) * k, nt + Vector((0, -0.004, -0.052)) * k],
               [0.011 * k, 0.01 * k, 0.013 * k], 6, flat=0.5, up=BACKV), "Head", "iron")
for i in range(12):
    u = (i + 0.5) / 12
    q = helm_pt(u, 0.88, 0.013)
    add_piece(bead(q, (0.0055 * k,) * 3, 6, 4), "Head", "iron")


def plate_pt(u, v, lift=0.0):
    """Breastplate: follows the cage, deep chest, cut out at the neck and arms, drawn in at the waist."""
    a = 2 * math.pi * u
    front, side = max(0.0, math.cos(a)), abs(math.sin(a))
    zt = Z1 + 0.018 * U - 0.075 * U * front ** 2 - 0.03 * U * max(0.0, -math.cos(a)) ** 2 - 0.105 * U * smooth(0.72, 1.0, side)
    zb = Z0 - 0.03 * U - 0.04 * U * front ** 4
    z = zt + (zb - zt) * v
    w, d = cage(z)
    w = max(w, CW * 0.74) + 0.024 * U * G
    d = d * 0.86 + 0.027 * U * G
    keel = 0.034 * U * front ** 5 * math.sin(math.pi * min(1.0, 0.2 + v * 0.8))
    pec = 0.006 * U * front ** 1.5 * math.sin(math.pi * min(1.0, v * 1.25)) if v < 0.8 else 0.0
    waist = 1.0 - 0.24 * smooth(0.3, 0.94, v) + 0.07 * smooth(0.94, 1.0, v)
    n = Vector((math.sin(a) / w, -math.cos(a) / d, 0)).normalized()
    p = Vector((math.sin(a) * w * waist, CY - math.cos(a) * d * waist, z))
    return p + n * lift + FWD * (keel + pec)


NP = 40
add_piece(shell(plate_pt, NP, 10, 0.009 * U), "Spine2", "iron")
for v, r in ((0.0, 0.009), (1.0, 0.009), (0.72, 0.0065)):
    add_piece(tube([plate_pt(i / NP, v, 0.004 * U) for i in range(NP + 1)], [r * U] * (NP + 1), 6, cap=False), "Spine2", "iron")
add_piece(tube([plate_pt(0.0, i / 7, 0.003 * U) for i in range(8)], [0.008 * U] * 8, 6), "Spine2", "iron")
for sx in (1, -1):          # straps over the shoulders, a rivet at each end
    f0, b0 = plate_pt(sx * 0.12 % 1.0, 0.03, 0.006 * U), plate_pt((0.5 - sx * 0.12) % 1.0, 0.03, 0.006 * U)
    st_ = bez(f0, (f0 + b0) / 2 + UP * 0.07 * U, b0, 8)
    add_piece(shell(lambda u, v, st_=st_: st_[int(round(u * 7))] + LEFT * (v - 0.5) * 0.045 * U, 7, 1, 0.01 * U, closed=False), "Spine2", "iron")
    add_piece(bead(f0 + FWD * 0.006 * U, (0.011 * U,) * 3, 6, 4), "Spine2", "iron")
# belly lames under the plate
for j in range(3):
    def lame(u, v, j=j):
        a = 2 * math.pi * u
        z = Z0 - (0.028 + j * 0.03 + v * 0.045) * U - 0.02 * U * max(0, math.cos(a)) ** 4
        w = CW * (0.68 - 0.01 * j) + (0.012 + 0.014 * v) * U
        return Vector((math.sin(a) * w, CY * 0.9 - math.cos(a) * (CD * 0.78 + 0.012 * U * v), z))
    add_piece(shell(lame, 28, 1, 0.007 * U), "Spine1" if j == 0 else {"Spine1": 0.5, "Spine": 0.5}, "iron")


def pauldron(side, sx, kind, lames=3, size=1.0):
    A = P(side + "Arm")
    for j in range(lames):
        def lp(u, v, j=j):
            # u runs front to back over the shoulder, v outward and down
            a = (u - 0.5) * math.pi * 1.12
            t = (j + v * 1.25) / lames
            el = 0.05 + t * 1.3
            r = (0.108 - 0.007 * j + 0.012 * v) * U * size * (1.12 if BIG else 1.0)
            x = math.sin(el) * r * 1.12
            zz = math.cos(el) * r * 0.95
            pin = 1.0 - 0.1 * abs(2 * u - 1) ** 3
            return A + Vector((sx * (x * math.cos(a) ** 0.6 * pin if math.cos(a) > 0 else 0.0) - sx * 0.04 * U, math.sin(a) * (0.055 * U * size + r * 0.42 * min(1.0, el)), zz - 0.018 * U - 0.03 * U * abs(math.sin(a)) ** 3))
        wts = {side + "Shoulder": 0.6 - 0.15 * j, side + "Arm": 0.4 + 0.15 * j}
        add_piece(shell(lp, 14, 2, 0.008 * U, closed=False), wts, kind)
        add_piece(tube([lp(i / 14, 1.0) for i in range(15)], [0.0065 * U] * 15, 5), wts, kind)


for side, sx in (("Left", 1), ("Right", -1)):
    pauldron(side, sx, "iron")
    # the shoulder of the harness: one plate from the neck of the breastplate out under the pauldron, so the
    # arm doesn't hang off the armour by a bare bone
    A = P(side + "Arm")
    i0, i1 = Vector((sx * CW * 0.42, CY, Z1 + 0.022 * U)), Vector((A.x - sx * 0.012 * U, A.y, A.z + 0.052 * U))

    def yoke(u, v, i0=i0, i1=i1):
        a = (u - 0.5) * math.pi
        half = (CD * 0.86 + 0.03 * U * G) * (1.0 - v) + 0.062 * U * G * v
        p = i0.lerp(i1, v)
        return p + Vector((0, -math.sin(a) * half, math.cos(a) * 0.03 * U - 0.035 * U + 0.028 * U * math.sin(v * math.pi)))

    def ride(p, i0=i0, i1=i1, side=side):
        t = smooth(0.15, 0.9, (p.x - i0.x) / (i1.x - i0.x))
        return {"Spine2": 1.0 - t, side + "Shoulder": t}

    add_piece(shell(yoke, 12, 6, 0.008 * U, closed=False), ride, "iron")
    add_piece(tube([yoke(0.0, j / 6) for j in range(7)], [0.0065 * U] * 7, 5), ride, "iron")
    add_piece(tube([yoke(1.0, j / 6) for j in range(7)], [0.0065 * U] * 7, 5), ride, "iron")
    # greave on the shin and a vambrace on the forearm
    for a, b, bn, r in ((P(side + "Leg"), P(side + "Foot"), side + "Leg", 0.055), (P(side + "ForeArm"), P(side + "Hand"), side + "ForeArm", 0.043)):
        d = (b - a).normalized()
        e1 = FWD - d * FWD.dot(d) if bn.endswith("Leg") else UP - d * UP.dot(d)
        e1.normalize()
        e2 = d.cross(e1)

        def gr(u, v, a=a, b=b, r=r, e1=e1, e2=e2):
            th = (u - 0.5) * math.pi * 1.25
            q = a.lerp(b, 0.16 + 0.66 * v) + (e1 * math.cos(th) * 1.05 + e2 * math.sin(th) * 0.95) * r * G * U * (1.0 - 0.28 * v)
            return q - (b - a) * 0.07 * abs(math.sin(th)) * (0.0 if v > 0.5 else -1.0) * 0.6
        add_piece(shell(gr, 10, 4, 0.007 * U, closed=False), bn, "iron")
        for v in (0.0, 1.0):
            add_piece(tube([gr(i / 10, v) for i in range(11)], [0.006 * U] * 11, 5), bn, "iron")

# one battered shoulder plate for some of the plain dead
pauldron("Left", 1, "scrap", 3, 1.08)


# ------------------------------------------------------------------ grave cloth
def rag(fn, nu, nv, tear, weight, kind, closed=False, seed=0):
    """Cloth whose lower edge is torn: each column stops at its own length."""
    rnd = random.Random(seed)
    ends = [1.0 - tear * rnd.random() ** 1.5 for _ in range(nu + 1)]
    ends[-1] = ends[0] if closed else ends[-1]
    notch = [i for i in range(1, nu) if rnd.random() < 0.2]
    for i in notch:
        ends[i] *= 0.72
    def f(u, v):
        i = int(round(u * nu)) % (nu + 1)
        return fn(u, v * ends[i])
    ob = shell(f, nu, nv, 0.006 * U, closed=closed)
    PIECES.append((ob, weight, kind))
    for p in ob.data.polygons:
        p.use_smooth = True


def hang(p):
    """Loincloth weights: the hips at the belt, then more and more the leg on that side."""
    t = smooth(0.0, 0.3 * U, hp.z + 0.02 * U - p.z)
    s = max(0.0, min(1.0, 0.5 + p.x / (0.16 * U)))
    return {"Hips": 1.0 - 0.72 * t, "LeftUpLeg": 0.72 * t * s, "RightUpLeg": 0.72 * t * (1 - s)}


BW, BD = P("LeftUpLeg").x + 0.045 * U, 0.105 * U * (1.12 if BIG else 1.0)
for fr, ln, w0, seed in ((1, 0.44, 0.62, 3), (-1, 0.5, 0.72, 8)):
    def cloth(u, v, fr=fr, ln=ln, w0=w0):
        a = (u - 0.5) * math.pi * w0
        x = math.sin(a) * BW * (1.0 + 0.1 * v)
        y = hp.y - fr * (math.cos(a) * BD + 0.012 * U + 0.025 * U * v + 0.014 * U * math.sin(u * 17.0 + fr) * v)
        return Vector((x, y, hp.z + 0.045 * U - ln * U * v))
    rag(cloth, 14, 8, 0.45, hang, "cloth", seed=seed)


def belt(u, v):
    a = 2 * math.pi * u
    return Vector((math.sin(a) * (BW + 0.008 * U), hp.y - math.cos(a) * (BD + 0.016 * U), hp.z + (0.066 - 0.042 * v - 0.012 * max(0, math.cos(a))) * U))


add_piece(shell(belt, 28, 1, 0.012 * U), "Hips", "strap")
bk = belt(0.0, 0.5) + FWD * 0.01 * U
add_piece(tube([bk + Vector((x, 0, z)) * U for x, z in ((-0.024, -0.024), (0.024, -0.024), (0.024, 0.024), (-0.024, 0.024), (-0.024, -0.024))], [0.007 * U] * 5, 5), "Hips", "buckle")


# a torn shroud round the neck and shoulders, longer down the back
def shawl(p):
    out = max(0.0, abs(p.x) - SHX * 0.62) / (SHX * 0.6)
    t = min(0.75, out)
    sd = "Left" if p.x > 0 else "Right"
    return {"Spine2": 1.0 - t, sd + "Shoulder": t * 0.6, sd + "Arm": t * 0.4}


def drape(u, v):
    a = 2 * math.pi * u
    s, cc = math.sin(a), math.cos(a)
    back = max(0.0, -cc)
    n0 = Vector((s * 0.068 * U, nk.y + 0.012 * U - cc * 0.07 * U, nk.z + 0.052 * U))
    over = Vector((s * (SHX + 0.03 * U), CY * 0.6 - cc * (CD + (0.05 + 0.032 * back) * U), P("LeftArm").z + 0.055 * U - 0.03 * U * abs(cc)))
    low = Vector((s * (SHX + 0.062 * U), CY * 0.6 - cc * (CD + (0.062 + 0.03 * back) * U), P("LeftArm").z - (0.1 + 0.2 * back + 0.05 * max(0, cc)) * U))
    fold = 0.012 * U * math.sin(a * 9.0) * v
    p = bez(n0, over + UP * 0.012 * U, low, 21)[int(round(v * 20))]
    return p + Vector((s, -cc, 0)) * fold


rag(drape, 36, 9, 0.38, shawl, "cowl", closed=True, seed=5)
# its rolled collar
add_piece(tube([drape(i / 24, 0.06) + UP * (0.004 + 0.004 * math.sin(i * 2.1)) * U for i in range(25)], [(0.02 + 0.004 * math.sin(i * 1.7)) * U for i in range(24)] + [0.02 * U], 7, cap=False), "Spine2", "cowl")

# ------------------------------------------------------------------ colour, painted into the vertices
# Light comes from above, warm; hollows fall to a cool plum. That is the look of hand-painted stone and bone.
PAL = {"cage": ((0.60, 0.47, 0.29), (0.25, 0.165, 0.105), (0.04, 0.02, 0.03)),       # as bone
       "bone": ((0.60, 0.47, 0.29), (0.25, 0.165, 0.105), (0.04, 0.02, 0.03)),
       "tooth": ((0.55, 0.40, 0.19), (0.27, 0.17, 0.08), (0.04, 0.02, 0.02)),
       "iron": ((0.21, 0.2, 0.205), (0.075, 0.07, 0.08), (0.016, 0.012, 0.02)),
       "scrap": ((0.2, 0.18, 0.17), (0.075, 0.06, 0.06), (0.016, 0.01, 0.015)),
       "buckle": ((0.32, 0.23, 0.1), (0.12, 0.08, 0.04), (0.03, 0.018, 0.02)),
       "strap": ((0.1, 0.05, 0.028), (0.045, 0.021, 0.015), (0.012, 0.005, 0.007)),
       "cloth": ((0.12, 0.05, 0.05), (0.05, 0.02, 0.026), (0.011, 0.005, 0.01)),
       "cowl": ((0.115, 0.092, 0.092), (0.047, 0.036, 0.044), (0.011, 0.007, 0.013))}
RUST = Vector((0.2, 0.062, 0.018))
from mathutils.bvhtree import BVHTree


def tree(kinds):
    vs, fs = [], []
    for ob, _, kd in PIECES:
        if kd in kinds:
            o = len(vs)
            vs += [v.co.copy() for v in ob.data.vertices]
            fs += [[o + i for i in p.vertices] for p in ob.data.polygons]
    return BVHTree.FromPolygons(vs, fs)


BARE = tree(BONY)
WORN = {kd: tree(("bone", "tooth", kd) if kd == "iron" else BONY + (kd,)) for kd in PAL if kd not in BONY}
RAYS = []
for i in range(26):          # a spread of directions over the half ball
    z = (i + 0.5) / 26
    a = i * 2.39996
    RAYS.append(Vector((math.cos(a) * math.sqrt(1 - z * z), math.sin(a) * math.sqrt(1 - z * z), z)))


def edges(ob):
    """How much each vertex sits on a ridge (+) or in a dent (-)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.normal_update()
    out = []
    for v in bm.verts:
        if not v.link_edges:
            out.append(0.0)
            continue
        avg = sum((e.other_vert(v).co for e in v.link_edges), Vector()) / len(v.link_edges)
        el = sum(e.calc_length() for e in v.link_edges) / len(v.link_edges)
        out.append(max(-1.0, min(1.0, -(avg - v.co).dot(v.normal) / max(el, 1e-6) * 3.0)))
    bm.free()
    return out


def mix3(t, hi, mid, lo):
    hi, mid, lo = Vector(hi), Vector(mid), Vector(lo)
    return lo.lerp(mid, t * 2) if t < 0.5 else mid.lerp(hi, t * 2 - 1)


SOCK = [(L(sx * 0.034, -0.09, 0.0), 0.034 * k) for sx in (1, -1)] + [(L(0, -0.1, -0.034), 0.02 * k), (L(0.052, -0.035, 0.09), 0.02 * k)]
for ob, bone, kind in PIECES:
    me = ob.data
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    if kind == "eye":
        for v in me.vertices:
            col.data[v.index].color = (1, 1, 1, 1)
        continue
    edge = edges(ob)
    bvh = BARE if kind in BONY else WORN[kind]
    reach = 0.16 * U
    for v in me.vertices:
        p, n = v.co, v.normal
        q = UP.rotation_difference(n) if n.length > 0.5 else Quaternion()
        hid = 0.0
        for d in RAYS:
            hit = bvh.ray_cast(p + n * 0.003 * U, q @ d, reach)
            if hit[0] is not None:
                hid += 1.0 - hit[3] / reach * 0.7
        ao = 1.0 - min(1.0, hid / len(RAYS) * 1.35)
        n1 = noise.noise(p * 13.0) * 0.6 + noise.noise(p * 41.0) * 0.4
        n2 = noise.noise(p * 5.0 + Vector((7, 3, 1)))
        t = 0.02 + 0.6 * ao + 0.2 * n.z + 0.36 * edge[v.index] + 0.13 * n1
        if kind in BONY:
            t -= 0.2 * max(0.0, n2)                               # old stains
            t -= 0.35 * smooth(0.22, 0.0, p.z / U)               # grave soil up the shins
            if bone == "Head":
                for hole, rad in SOCK:
                    t = min(t, 0.02 + 1.1 * smooth(0.72, 1.3, (p - hole).length / rad))
        if kind in ("cloth", "cowl"):
            t += 0.12 * n2
        c = mix3(max(0.0, min(1.0, t)), *PAL[kind])
        if kind in ("iron", "scrap", "buckle"):
            rust = smooth(0.05, 0.45, n1 + n2 * 0.6 + (0.5 - ao) * 0.6 + (0.18 if kind == "scrap" else 0.0))
            c = c.lerp(RUST * (0.45 + 0.8 * t), rust * 0.85)
        col.data[v.index].color = (c[0], c[1], c[2], 1.0)

# ------------------------------------------------------------------ rig (Mixamo names, this body's joints)
arm_data = bpy.data.armatures.new("BonesRig")
arm = link(bpy.data.objects.new("BonesRig", arm_data))
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
eb = arm_data.edit_bones
kids = {}
for n, p in PAR.items():
    if p:
        kids.setdefault(p, []).append(n)
order = [n for n in RAW if not PAR[n]]
i = 0
while i < len(order):
    order += kids.get(order[i], [])
    i += 1
B = {}
for n in order:
    b = eb.new(n)
    b.head = J[n]
    ch = kids.get(n, [])
    pref = {"Hips": "Spine", "Spine2": "Neck", "Head": "HeadTop_End"}.get(n)
    tgt = J[pref] if pref in J and pref in ch else (J[ch[0]] if len(ch) == 1 else None)
    if tgt is None or (tgt - J[n]).length < 1e-3:
        d = (J[n] - J[PAR[n]]).normalized() if PAR[n] else UP
        tgt = J[n] + d * 0.05 * U
    b.tail = tgt
    if PAR[n]:
        b.parent = B[PAR[n]]
    B[n] = b
bpy.ops.object.mode_set(mode="OBJECT")

# weights: bones and plates rigid to a bone (or shared by two), cloth shared point by point
for ob, bone, kind in PIECES:
    for v in ob.data.vertices:
        for n, w in (bone(v.co) if callable(bone) else ({bone: 1.0} if isinstance(bone, str) else bone)).items():
            if w > 0.001:
                (ob.vertex_groups.get(n) or ob.vertex_groups.new(name=n)).add([v.index], w, "REPLACE")


def make_mat(name, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ca = nt.nodes.new("ShaderNodeVertexColor")
    ca.layer_name = "Col"
    nt.links.new(ca.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.75
    if emit:
        bsdf.inputs["Emission Color"].default_value = emit
        bsdf.inputs["Emission Strength"].default_value = 1.5
    return m


MATS = {}
for ob, bone, kind in PIECES:
    name = {"tooth": "Bone", "cage": "Bone", "buckle": "Cloth", "strap": "Cloth"}.get(kind, kind.capitalize())
    if name not in MATS:
        MATS[name] = make_mat(name, (1.0, 0.45, 0.15, 1.0) if name == "Eye" else None)
    ob.data.materials.clear()
    ob.data.materials.append(MATS[name])
# one mesh for each thing that is put on or left off
GROUP = {"bone": "Bones", "tooth": "Bones", "eye": "Bones", "strap": "Cloth", "buckle": "Cloth"}
bodies = []
for name in ("Bones", "Cage", "Cloth", "Cowl", "Scrap", "Iron"):
    obs = [ob for ob, _, kind in PIECES if GROUP.get(kind, kind.capitalize()) == name]
    bpy.ops.object.select_all(action="DESELECT")
    for ob in obs:
        ob.select_set(True)
    body = obs[0]
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    body.name = name
    body.data.name = name
    body.data.color_attributes.active_color = body.data.color_attributes["Col"]
    body.data.color_attributes.render_color_index = 0
    body.modifiers.new("rig", "ARMATURE").object = arm
    body.parent = arm
    bodies.append(body)
    print("TRIS", name, sum(len(p.vertices) - 2 for p in body.data.polygons), "VERTS", len(body.data.vertices))

bpy.ops.object.select_all(action="DESELECT")
for body in bodies:
    body.select_set(True)
arm.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
    export_animations=False, export_vertex_color="ACTIVE", export_skins=True, export_morph=False,
    export_def_bones=False, export_yup=True)
