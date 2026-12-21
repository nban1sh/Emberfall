"""Barrow bones: a sculpted skeleton body on a Mixamo-named rig, for scripts/skeleton_model.gd.

Run with Blender 4.2+ or `pip install bpy`:
    python build_bones.py JOINTS.json OUTDIR
JOINTS.json holds Mixamo joint positions in Godot space (Y up, +Z forward, the body's left = +X),
as written by dump_joints.gd from the body the bones are fitted to (the Barrow Ghoul, maw_j_leygo).
Every piece is rigid on one bone. The game moves each piece onto whatever body wears the bones,
so the same file fits the ghoul, warrok and vampire rigs.
Writes barrow_bones.glb (mesh + rig) and barrow_bones.blend.
"""
import bpy, bmesh, math, sys, os, json, random
from mathutils import Vector, Matrix, Quaternion, noise

JFILE, OUT = sys.argv[-2], sys.argv[-1]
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


PIECES = []  # (object, bone, kind) kind: bone / tooth / eye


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


# ------------------------------------------------------------------ skull
head, top = P("Head"), (P("HeadTop_End") if has("HeadTop_End") else P("Head") + UP * 0.2 * U)
k = (top - head).length / 0.2
c = head + (top - head) * 0.5 + BACKV * 0.005 * k


def L(x, y, z):
    """skull-local offset in Blender axes (x left, -y forward, z up), metres for a 20 cm head."""
    return c + Vector((x, y, z)) * k


sk = Blob(0.0055 * k)
sk.ball(L(0, -0.005, 0.03), (0.088, 0.108, 0.092))          # cranium
sk.ball(L(0, -0.045, 0.045), (0.08, 0.06, 0.07))            # forehead
sk.ball(L(0, -0.06, -0.04), (0.058, 0.045, 0.05))           # face / upper jaw
sk.ball(L(0, -0.085, -0.06), (0.04, 0.03, 0.025))           # muzzle under the nose
for sx in (1, -1):
    sk.ball(L(sx * 0.055, -0.06, -0.025), (0.026, 0.028, 0.02))   # cheek bone
    sk.rod(L(sx * 0.06, -0.05, -0.03), L(sx * 0.075, 0.0, -0.025), 0.011)  # zygomatic arch
    sk.ball(L(sx * 0.07, 0.01, -0.02), (0.018, 0.03, 0.03))        # temple / ear
    sk.ball(L(sx * 0.034, -0.088, 0.004), (0.029, 0.04, 0.027), neg=True, stiff=3.0)  # eye socket
sk.rod(L(-0.05, -0.088, 0.03), L(0.05, -0.088, 0.03), 0.017)         # brow ridge
sk.ball(L(0, -0.1, -0.033), (0.012, 0.035, 0.022), neg=True)          # nose hole
sk.ball(L(0, 0.05, -0.02), (0.06, 0.05, 0.06))                         # back of the skull
skull = sk.mesh(1500, smooth=2)
add_piece(skull, "Head")

# jaw: U-shaped, hanging a little open
jw = Blob(0.005 * k)
gape = -0.012
for sx in (1, -1):
    jw.rod(L(sx * 0.062, -0.005, -0.035), L(sx * 0.058, -0.015, -0.09 + gape), 0.013)   # ramus
    jw.rod(L(sx * 0.058, -0.015, -0.09 + gape), L(sx * 0.03, -0.075, -0.105 + gape), 0.013)  # body
    jw.rod(L(sx * 0.03, -0.075, -0.105 + gape), L(0, -0.088, -0.108 + gape), 0.014)
jw.ball(L(0, -0.088, -0.112 + gape), (0.022, 0.016, 0.017))  # chin
jaw = jw.mesh(320, smooth=2)
add_piece(jaw, "Head")

# teeth: two rows along an arc
for row, (zt, yb, n) in enumerate(((-0.074, -0.083, 8), (-0.092 + gape, -0.078, 8))):
    for i in range(n):
        t = (i + 0.5) / n
        a = (t - 0.5) * 2.3
        x = math.sin(a) * 0.04
        y = yb - math.cos(a) * 0.012
        w = 0.0065 if abs(t - 0.5) < 0.25 else 0.0075
        ln = 0.011 if abs(t - 0.5) < 0.25 else 0.009
        p = L(x, y, zt + (-ln * 0.5 if row == 0 else ln * 0.5))
        add_piece(bead(p, (w * k, 0.006 * k, ln * k), 5, 3), "Head", "tooth")

# glowing eyes deep in the sockets
for sx in (1, -1):
    add_piece(bead(L(sx * 0.033, -0.068, 0.004), (0.011 * k, 0.008 * k, 0.01 * k), 8, 5), "Head", "eye")

# ------------------------------------------------------------------ spine
spine_chain = [n for n in ("Hips", "Spine", "Spine1", "Spine2", "Neck", "Head") if has(n)]
BACK = -FWD
for i in range(len(spine_chain) - 1):
    bn = spine_chain[i]
    neck = bn == "Neck"
    a = P(spine_chain[i]) + BACK * (0.015 if neck else 0.045) * U
    b = P(spine_chain[i + 1]) + BACK * (0.015 if spine_chain[i + 1] in ("Neck", "Head") else 0.045) * U
    if spine_chain[i + 1] == "Head":
        b = b - UP * 0.01 * U
    # the column itself, then a vertebra every few centimetres
    add_piece(tube([a, b], [0.009 * U, 0.009 * U], 5, cap=False), bn)
    steps = 2 if neck else 3
    for st in range(steps):
        p = a.lerp(b, (st + 0.5) / steps)
        r = 0.017 if neck else (0.027 if bn in ("Hips", "Spine") else 0.022)
        add_piece(bead(p, (r * U, r * 0.85 * U, r * 0.5 * U), 7, 4), bn)
        if not neck:
            add_piece(tube([p + BACK * r * 0.5 * U, p + BACK * (r + 0.022) * U - UP * 0.014 * U],
                           [0.008 * U, 0.0035 * U], 5), bn)
        if bn in ("Hips", "Spine"):
            add_piece(tube([p - LEFT * 0.038 * U, p + LEFT * 0.038 * U], [0.0045 * U, 0.0045 * U], 5), bn)

# ------------------------------------------------------------------ rib cage
s1, s2, nk = P("Spine1"), P("Spine2"), P("Neck")
z_top = s2.z + (nk.z - s2.z) * 0.72
z_bot = s1.z - (s2.z - s1.z) * 0.15
y_sp = s2.y + 0.045 * U  # where the ribs meet the spine (behind the joints)
RIBS = 6
front_y = []
for i in range(RIBS):
    f = i / (RIBS - 1)
    z = z_top + (z_bot - z_top) * f
    W = (0.085 + 0.075 * math.sin(min(1.0, f * 1.4 + 0.15) * math.pi * 0.62)) * U
    D = (0.15 + 0.07 * math.sin(min(1.0, f * 1.2 + 0.2) * math.pi * 0.6)) * U
    th_max = math.pi * (0.93 if i < 4 else (0.8 if i == 4 else 0.68))
    bn = "Spine2" if f < 0.45 else "Spine1"
    for sx in (1, -1):
        pts = []
        n = 9
        for j in range(n):
            th = 0.12 + (th_max - 0.12) * j / (n - 1)
            x = sx * W * math.sin(th)
            y = y_sp - D * 0.5 + D * 0.5 * math.cos(th)
            zz = z + 0.025 * U * math.sin(th * 0.9) - 0.085 * U * (th / math.pi) ** 1.4
            pts.append(Vector((x, y, zz)))
        r = 0.0115 * U
        add_piece(tube(pts, [r * 0.8] + [r] * (n - 2) + [r * 0.7], 5, flat=0.5), bn)
    front_y.append((z - 0.085 * U * 0.85, y_sp - D))
# breastbone
stt = Vector((0, front_y[0][1] - 0.006 * U, front_y[0][0] + 0.03 * U))
stb = Vector((0, front_y[3][1] - 0.004 * U, front_y[3][0] - 0.02 * U))
sb = Blob(0.005 * U)
sb.ball(stt, (0.03 * U, 0.012 * U, 0.025 * U))
sb.rod(stt, stb, 0.014 * U)
sb.ball(stb, (0.012 * U, 0.009 * U, 0.02 * U))
st_ob = sb.mesh(300)
for v in st_ob.data.vertices:  # flatten front-to-back
    v.co.y = stt.y + (v.co.y - stt.y) * 0.55
add_piece(st_ob, "Spine2")

# ------------------------------------------------------------------ shoulders
for side, sx in (("Left", 1), ("Right", -1)):
    arm = P(side + "Arm")
    shb = side + "Shoulder" if has(side + "Shoulder") else "Spine2"
    # collar bone: from the top of the breastbone out to the shoulder
    cs = stt + LEFT * sx * 0.022 * U + UP * 0.01 * U
    ce = arm + UP * 0.025 * U + FWD * 0.005 * U - LEFT * sx * 0.01 * U
    add_piece(tube(bez(cs, cs.lerp(ce, 0.5) + FWD * 0.03 * U + UP * 0.01 * U, ce, 7),
                   [0.011 * U, 0.01 * U, 0.009 * U, 0.009 * U, 0.01 * U, 0.012 * U, 0.009 * U], 6), shb)
    # shoulder blade: a flat triangle on the back of the rib cage
    sp = Blob(0.005 * U)
    bc = Vector((sx * 0.085 * U, y_sp + 0.03 * U, z_top - 0.06 * U))
    sp.ball(bc, (0.04 * U, 0.011 * U, 0.055 * U), rot=Quaternion(UP, sx * 0.3))
    sp.ball(bc - UP * 0.05 * U - LEFT * sx * 0.012 * U, (0.018 * U, 0.009 * U, 0.03 * U))
    acro = arm + UP * 0.025 * U + BACK * 0.012 * U - LEFT * sx * 0.012 * U
    sp.rod(bc + UP * 0.03 * U - LEFT * sx * 0.03 * U, acro, 0.012 * U)          # spine of the blade
    sp.ball(acro, (0.02 * U, 0.018 * U, 0.012 * U))                             # acromion
    add_piece(sp.mesh(200), shb)

# ------------------------------------------------------------------ pelvis
hp = P("Hips")
pl = Blob(0.0055 * U)


def H_(x, y, z):
    return hp + Vector((x, y, z)) * U


pl.ball(H_(0, 0.05, 0.02), (0.038 * U, 0.02 * U, 0.055 * U), rot=Quaternion(LEFT, -0.35))   # sacrum
for sx in (1, -1):
    upl = P(("Left" if sx > 0 else "Right") + "UpLeg")
    sock = upl + LEFT * sx * 0.008 * U + UP * 0.012 * U
    # iliac wing: a thin curved plate flaring up and out, facing forward-out
    for j, (x, y, z, r) in enumerate(((0.06, 0.035, 0.03, 0.03), (0.095, 0.01, 0.065, 0.034), (0.115, -0.02, 0.085, 0.026), (0.1, -0.035, 0.05, 0.02))):
        pl.ball(H_(sx * x, y, z), (r * U, 0.012 * U, r * U), rot=Quaternion(UP, -sx * 0.7))
    pl.rod(H_(sx * 0.115, -0.025, 0.09), H_(sx * 0.05, 0.05, 0.075), 0.011 * U)          # crest
    pl.rod(H_(sx * 0.07, 0.03, 0.02), sock, 0.019 * U)                                    # wing to socket
    pl.ball(sock, 0.036 * U)                                                              # hip socket
    pl.rod(sock, H_(sx * 0.018, -0.055, -0.075), 0.012 * U)                               # pubic arm
    pl.rod(sock - UP * 0.01 * U, H_(sx * 0.055, 0.025, -0.11), 0.016 * U)                 # sitting bone
    pl.rod(H_(sx * 0.055, 0.025, -0.11), H_(sx * 0.02, -0.045, -0.1), 0.011 * U)          # lower ring
pl.ball(H_(0, -0.055, -0.085), (0.02 * U, 0.012 * U, 0.025 * U))                          # pubic joint
add_piece(pl.mesh(600), "Hips")


# ------------------------------------------------------------------ limbs
def long_bone(a, b, bone, r_shaft, r_top, r_bot, tris=320, top_extra=None, bot_extra=None, twin=None):
    d, s, t = frame(a, b)
    ln = (b - a).length
    lb = Blob(min(0.006 * U, r_shaft * 0.45))
    lb.rod(a + d * ln * 0.1, b - d * ln * 0.1, r_shaft)
    lb.ball(a + d * r_top[1] * 0.6, (r_top[0], r_top[1], r_top[2]), rot=d.to_track_quat("Z", "Y"))
    lb.ball(b - d * r_bot[1] * 0.6, (r_bot[0], r_bot[1], r_bot[2]), rot=d.to_track_quat("Z", "Y"))
    for e in (top_extra or []) + (bot_extra or []):
        lb.ball(e[0], e[1])
    if twin:
        lb.rod(twin[0], twin[1], twin[2])
    add_piece(lb.mesh(tris), bone)


for side, sx in (("Left", 1), ("Right", -1)):
    A, F, H = P(side + "Arm"), P(side + "ForeArm"), P(side + "Hand")
    # upper arm: round head at the shoulder, flared elbow
    long_bone(A, F, side + "Arm", 0.017 * U, (0.032 * U, 0.032 * U, 0.03 * U), (0.03 * U, 0.018 * U, 0.02 * U), 280)
    # forearm: radius and ulna side by side
    d, s_, t_ = frame(F, H)
    off = FWD * 0.012 * U
    long_bone(F - off * 0.4, H - off, side + "ForeArm", 0.0095 * U, (0.018 * U, 0.02 * U, 0.018 * U), (0.02 * U, 0.012 * U, 0.016 * U),
              280, twin=(F + off * 1.2 + d * 0.03 * U, H + off * 0.9 - d * 0.02 * U, 0.008 * U))
    # wrist and palm bones
    hand_bone = side + "Hand"
    fingers = [f for f in ("Index", "Middle", "Ring", "Pinky") if has(side + "Hand" + f + "1")]
    hb = Blob(0.004 * U)
    hb.ball(H + d * 0.018 * U, (0.024 * U, 0.02 * U, 0.014 * U), rot=d.to_track_quat("Z", "Y"))
    add_piece(hb.mesh(120), hand_bone)
    for f in fingers:
        f1 = P(side + "Hand" + f + "1")
        mr = max(0.0065 * U, (f1 - H).length * 0.045)
        add_piece(tube([H + d * 0.025 * U, f1 - d * 0.004 * U], [mr, mr * 0.9], 5), hand_bone)
        add_piece(bead(f1, (0.0075 * U,) * 3, 5, 3), hand_bone)
    for f in ["Thumb"] + fingers:
        prev = hand_bone if f != "Thumb" else hand_bone
        for i in (1, 2, 3):
            a, b = side + "Hand" + f + str(i), side + "Hand" + f + str(i + 1)
            if not (has(a) and has(b)):
                continue
            pa, pb_ = P(a), P(b)
            r = max((0.0062 if f != "Pinky" else 0.0052) * U, (pb_ - pa).length * 0.09) * (1.0 - 0.12 * (i - 1))
            tip = i == 3
            if f == "Thumb" and i == 1:
                pa = H + (pa - H) * 0.4
            add_piece(tube([pa, pa.lerp(pb_, 0.5), pb_ if not tip else pb_ - (pb_ - pa) * 0.1],
                           [r * 1.05, r * 0.85, r * (0.95 if not tip else 0.5)], 5), a)
            if not tip:
                add_piece(bead(pb_, (r * 1.15,) * 3, 5, 3), a)

    # legs
    UL, LG, FT = P(side + "UpLeg"), P(side + "Leg"), P(side + "Foot")
    d, s_, t_ = frame(UL, LG)
    long_bone(UL + d * 0.01 * U, LG, side + "UpLeg", 0.021 * U, (0.034 * U, 0.034 * U, 0.034 * U), (0.036 * U, 0.025 * U, 0.03 * U), 320,
              top_extra=[(UL + LEFT * sx * 0.045 * U - UP * 0.035 * U, 0.026 * U)],                  # trochanter
              bot_extra=[(LG + LEFT * sx * 0.018 * U + UP * 0.02 * U, 0.024 * U), (LG - LEFT * sx * 0.018 * U + UP * 0.02 * U, 0.024 * U)])
    add_piece(bead(LG + FWD * 0.032 * U + UP * 0.012 * U, (0.02 * U, 0.012 * U, 0.024 * U), 8, 5), side + "Leg")  # knee cap
    d2, _, _ = frame(LG, FT)
    long_bone(LG - UP * 0.015 * U, FT - UP * 0.012 * U, side + "Leg", 0.016 * U, (0.036 * U, 0.03 * U, 0.03 * U), (0.022 * U, 0.016 * U, 0.02 * U), 300,
              bot_extra=[(FT - LEFT * sx * 0.022 * U + UP * 0.012 * U, 0.016 * U)],
              twin=(LG + LEFT * sx * 0.028 * U + BACK * 0.01 * U - UP * 0.04 * U, FT + LEFT * sx * 0.026 * U + UP * 0.02 * U, 0.0085 * U))
    # foot: one block for heel, ankle and arch, then the long foot bones and toes
    toe = P(side + "ToeBase") if has(side + "ToeBase") else FT + FWD * 0.13 * U - UP * 0.07 * U
    toe = Vector((toe.x, toe.y, max(toe.z, 0.012 * U)))
    tend = P(side + "Toe_End") if has(side + "Toe_End") else toe + FWD * 0.06 * U
    tend = Vector((tend.x, tend.y, max(tend.z, 0.008 * U)))
    fl = Vector((toe.x - FT.x, toe.y - FT.y, 0)).normalized()          # along the foot, on the ground
    fs = fl.cross(UP).normalized() * (-1)                                # across the foot (to the left)
    fb = Blob(0.005 * U)
    talus = FT - UP * 0.02 * U
    heel = Vector((FT.x, FT.y, 0.028 * U)) - fl * 0.035 * U
    mid = Vector((FT.x, FT.y, 0.035 * U)).lerp(Vector((toe.x, toe.y, 0.03 * U)), 0.4)
    fb.ball(talus, (0.025 * U, 0.025 * U, 0.02 * U))
    fb.ball(heel, (0.022 * U, 0.03 * U, 0.025 * U), rot=fl.to_track_quat("Y", "Z"))
    fb.rod(talus, heel, 0.017 * U)
    fb.ball(mid, (0.032 * U, 0.026 * U, 0.016 * U), rot=fl.to_track_quat("Y", "Z"))
    fb.rod(talus, mid, 0.017 * U)
    add_piece(fb.mesh(260), side + "Foot")
    tb = side + "ToeBase" if has(side + "ToeBase") else side + "Foot"
    for i, ox in enumerate((-0.022, -0.007, 0.008, 0.022)):
        o = fs * ox * U
        big = (ox * sx) < -0.015   # big toe on the inside
        r = (0.0095 if big else 0.0075) * U
        mt0 = mid + o * 0.7 + UP * 0.006 * U
        kn = toe + o + UP * 0.006 * U
        add_piece(tube([mt0, kn], [r, r * 0.9], 5), side + "Foot")
        add_piece(bead(kn, (r * 1.2,) * 3, 5, 3), side + "Foot")
        ln = min((tend - toe).length, 0.075 * U) * (0.9 if big else 0.75 - abs(ox) * 4)
        tip = kn + fl * ln + o * 0.3
        tip.z = 0.007 * U
        add_piece(tube([kn, kn.lerp(tip, 0.5) + UP * 0.003 * U, tip], [r * 0.9, r * 0.75, r * 0.45], 5), tb)

# ------------------------------------------------------------------ colour
BONE = Vector((0.93, 0.9, 0.84))
GRIME = Vector((0.2, 0.15, 0.11))
TOOTH = Vector((0.96, 0.9, 0.72))
EYE = Vector((1, 1, 1))


def cavity(ob):
    """Dirty-vertex style: how much each vertex sits in a dent (0 flat or bulging, 1 deep)."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    out = []
    for v in bm.verts:
        if not v.link_edges:
            out.append(0.0)
            continue
        avg = Vector()
        el = 0.0
        for e in v.link_edges:
            o = e.other_vert(v)
            avg += o.co
            el += e.calc_length()
        avg /= len(v.link_edges)
        el /= len(v.link_edges)
        out.append(max(0.0, (avg - v.co).dot(v.normal) / max(el, 1e-6)))
    bm.free()
    return out


HOLES = [(L(0.034, -0.088, 0.004), 0.036 * k), (L(-0.034, -0.088, 0.004), 0.036 * k), (L(0, -0.1, -0.033), 0.025 * k)]
for ob, bone, kind in PIECES:
    me = ob.data
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    cav = cavity(ob) if kind == "bone" else [0.0] * len(me.vertices)
    for v in me.vertices:
        p = ob.matrix_world @ v.co
        if kind == "eye":
            c = EYE
        else:
            base = TOOTH if kind == "tooth" else BONE
            n = noise.noise(p * 14.0) * 0.6 + noise.noise(p * 47.0) * 0.4
            c = base * (1.0 + 0.07 * n)
            g = min(1.0, cav[v.index] * 5.0) * 0.7 + max(0.0, -n) * 0.12
            g += max(0.0, 0.18 - p.z / U) * 1.5   # soil on the feet
            if bone == "Head":
                for hole, rad in HOLES:
                    dd = (p - hole).length / rad
                    g = max(g, min(1.0, (1.35 - dd) * 1.6))
            c = c.lerp(GRIME, min(0.9, g))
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

# weights: every piece rigid to its bone, then one mesh with two materials
for ob, bone, kind in PIECES:
    vg = ob.vertex_groups.new(name=bone)
    vg.add([v.index for v in ob.data.vertices], 1.0, "REPLACE")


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
        bsdf.inputs["Emission Strength"].default_value = 4.0
    return m


m_bone = make_mat("Bone")
m_eye = make_mat("Eye", (1.0, 0.45, 0.15, 1.0))
for ob, bone, kind in PIECES:
    ob.data.materials.append(m_eye if kind == "eye" else m_bone)
bpy.ops.object.select_all(action="DESELECT")
for ob, _, _ in PIECES:
    ob.select_set(True)
body = PIECES[0][0]
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = "BarrowBones"
mod = body.modifiers.new("rig", "ARMATURE")
mod.object = arm
body.parent = arm
print("TRIS", sum(len(p.vertices) - 2 for p in body.data.polygons), "VERTS", len(body.data.vertices))

bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "barrow_bones.blend"))
bpy.ops.object.select_all(action="DESELECT")
body.select_set(True)
arm.select_set(True)
bpy.ops.export_scene.gltf(
    filepath=os.path.join(OUT, "barrow_bones.glb"), export_format="GLB", use_selection=True,
    export_animations=False, export_vertex_color="ACTIVE", export_skins=True, export_morph=False,
    export_def_bones=False, export_yup=True)
print("GLB", os.path.getsize(os.path.join(OUT, "barrow_bones.glb")))
