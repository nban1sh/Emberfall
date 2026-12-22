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


sk = Blob(0.0042 * k)
# vault: narrow sides, a high forehead and a heavy back
sk.ball(L(0, 0.012, 0.035), (0.076, 0.1, 0.086))                    # cranium
sk.ball(L(0, -0.05, 0.05), (0.066, 0.05, 0.058))                    # forehead
sk.ball(L(0, 0.072, -0.012), (0.056, 0.04, 0.05))                   # back of the skull
for sx in (1, -1):
    sk.ball(L(sx * 0.118, 0.0, 0.025), (0.04, 0.075, 0.06), neg=True)          # flat sides
    sk.ball(L(sx * 0.082, -0.04, -0.008), (0.022, 0.028, 0.03), neg=True)      # sunken temple
    sk.ball(L(sx * 0.06, 0.035, -0.048), 0.012)                                # bump behind the ear
    # brow: a hard ledge over each eye
    sk.ball(L(sx * 0.034, -0.094, 0.029), (0.03, 0.012, 0.011))
    # eye socket: a deep hole with a sharp rim
    sk.ball(L(sx * 0.033, -0.1, 0.002), (0.025, 0.034, 0.025), neg=True, stiff=3.0)
    sk.ball(L(sx * 0.03, -0.07, 0.0), (0.019, 0.03, 0.019), neg=True, stiff=3.0)
    # cheek bone and the thin arch running back to the ear, with a gap behind it
    sk.ball(L(sx * 0.052, -0.076, -0.024), (0.021, 0.019, 0.017))
    sk.rod(L(sx * 0.058, -0.06, -0.026), L(sx * 0.074, -0.012, -0.026), 0.0085)
    sk.ball(L(sx * 0.058, -0.03, -0.032), (0.011, 0.02, 0.014), neg=True)
    # hollow cheeks under the cheek bones
    sk.ball(L(sx * 0.046, -0.086, -0.052), (0.014, 0.02, 0.017), neg=True)
sk.ball(L(0, -0.098, 0.022), (0.013, 0.01, 0.012))                  # bridge between the brows
sk.ball(L(0, -0.076, -0.048), (0.038, 0.034, 0.034))                # upper jaw
sk.ball(L(0, -0.086, -0.066), (0.034, 0.024, 0.014))                # tooth ridge
skull = sk.mesh(6000, smooth=1)


def cut(ob, cutters):
    """Boolean-subtract ellipsoid cutters [(centre, radii)], for crisp holes."""
    for cp, cr in cutters:
        cu = bead(cp, cr, 16, 10)
        md = ob.modifiers.new("cut", "BOOLEAN")
        md.operation = "DIFFERENCE"
        md.solver = "EXACT"
        md.object = cu
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(cu)


cut(skull, [(L(sx * 0.033, -0.105, 0.003), (0.024 * k, 0.03 * k, 0.023 * k)) for sx in (1, -1)]
    + [(L(sx * 0.0085, -0.112, -0.034), (0.0095 * k, 0.03 * k, 0.017 * k)) for sx in (1, -1)]
    + [(L(0, -0.112, -0.02), (0.0065 * k, 0.03 * k, 0.011 * k))])
dec = skull.modifiers.new("dec", "DECIMATE")
dec.ratio = min(1.0, 2600 / max(1, len(skull.data.polygons) * 2))
bpy.context.view_layer.objects.active = skull
bpy.ops.object.modifier_apply(modifier="dec")
add_piece(skull, "Head")

# jaw: U-shaped with a square chin and hard corners, hanging a little open
jw = Blob(0.0042 * k)
gape = -0.016
for sx in (1, -1):
    jw.rod(L(sx * 0.062, -0.008, -0.036), L(sx * 0.058, -0.014, -0.092 + gape), 0.0105)    # ramus
    jw.ball(L(sx * 0.064, -0.005, -0.034), (0.008, 0.011, 0.007))                           # hinge knob
    jw.ball(L(sx * 0.057, -0.016, -0.094 + gape), 0.012)                                    # corner
    jw.rod(L(sx * 0.057, -0.016, -0.094 + gape), L(sx * 0.028, -0.078, -0.104 + gape), 0.0115)  # body
    jw.rod(L(sx * 0.028, -0.078, -0.104 + gape), L(sx * 0.012, -0.09, -0.108 + gape), 0.012)
    jw.ball(L(sx * 0.015, -0.093, -0.112 + gape), (0.012, 0.01, 0.011))                     # chin corner
jw.ball(L(0, -0.092, -0.11 + gape), (0.014, 0.011, 0.014))
jaw = jw.mesh(500, smooth=1)
add_piece(jaw, "Head")

# teeth: two rows along an arc, a couple missing
for row, (zt, yb, n) in enumerate(((-0.077, -0.091, 9), (-0.093 + gape, -0.084, 9))):
    for i in range(n):
        if (row, i) in ((0, 2), (1, 6)):
            continue
        t = (i + 0.5) / n
        a = (t - 0.5) * 2.4
        x = math.sin(a) * 0.036
        y = yb - math.cos(a) * 0.012 + abs(t - 0.5) * 0.02
        w = 0.0062 if abs(t - 0.5) < 0.25 else 0.0075
        ln = 0.013 if abs(t - 0.5) < 0.25 else 0.01
        p = L(x, y, zt + (-ln * 0.5 if row == 0 else ln * 0.5))
        add_piece(bead(p, (w * k * 0.75, 0.0055 * k, ln * k * 0.7), 6, 4), "Head", "tooth")

# glowing eyes deep in the sockets
for sx in (1, -1):
    add_piece(bead(L(sx * 0.032, -0.072, 0.002), (0.01 * k, 0.007 * k, 0.009 * k), 8, 5), "Head", "eye")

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
    hb.ball(H + d * 0.006 * U, (0.024 * U, 0.022 * U, 0.02 * U), rot=d.to_track_quat("Z", "Y"))  # carpal knot
    hb.ball(H + d * 0.03 * U, (0.036 * U, 0.03 * U, 0.017 * U), rot=d.to_track_quat("Z", "Y"))  # solid palm
    # a solid palm plate out to the knuckles, so the long Mixamo hands read as a bony fist, not spokes
    if fingers:
        pk_ks = [P(side + "Hand" + f + "1") for f in fingers]
        pk_kc = sum(pk_ks, Vector((0, 0, 0))) / len(pk_ks)
        pk_w = max((pk_ks[0] - pk_ks[-1]).length * 0.5, 0.02 * U)
        pk_ax = (pk_kc - H).normalized()
        pk_q = pk_ax.to_track_quat("Z", "Y")
        pk_n = 4
        for i in range(pk_n):
            pk_t = 0.2 + 0.75 * i / (pk_n - 1)
            pk_c = H.lerp(pk_kc, pk_t)
            hb.ball(pk_c, (pk_w * (0.6 + 0.3 * pk_t), 0.008 * U, (pk_kc - H).length / pk_n * 0.85), rot=pk_q)
    add_piece(hb.mesh(200), hand_bone)
    for f in fingers:
        f1 = P(side + "Hand" + f + "1")
        mr = max(0.0105 * U, (f1 - H).length * 0.05)
        a0 = H + d * 0.025 * U
        add_piece(tube([a0, a0.lerp(f1, 0.15), a0.lerp(f1, 0.55), f1 - d * 0.004 * U], [mr * 1.25, mr * 0.95, mr * 0.8, mr * 1.1], 6), hand_bone)
        add_piece(bead(f1, (0.012 * U,) * 3, 6, 4), hand_bone)  # knuckle
    for f in ["Thumb"] + fingers:
        prev = hand_bone if f != "Thumb" else hand_bone
        for i in (1, 2, 3):
            a, b = side + "Hand" + f + str(i), side + "Hand" + f + str(i + 1)
            if not (has(a) and has(b)):
                continue
            pa, pb_ = P(a), P(b)
            r = max((0.0095 if f != "Pinky" else 0.008) * U, (pb_ - pa).length * 0.13) * (1.0 - 0.1 * (i - 1))
            tip = i == 3
            if f == "Thumb" and i == 1:
                pa = H + (pa - H) * 0.4
            add_piece(tube([pa, pa.lerp(pb_, 0.5), pb_ if not tip else pb_ - (pb_ - pa) * 0.1],
                           [r * 1.05, r * 0.85, r * (0.95 if not tip else 0.5)], 5), a)
            if not tip:
                add_piece(bead(pb_, (r * 1.3,) * 3, 5, 3), a)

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

# ------------------------------------------------------------------ armour (worn by the later undead)
def shell(fn, nu, nv, thick, close_u=True):
    """Grid surface fn(u, v) -> Vector, u around (0..1), v down (0..1); made solid with thickness."""
    bm = bmesh.new()
    rows = []
    for j in range(nv + 1):
        row = []
        for i in range(nu if close_u else nu + 1):
            row.append(bm.verts.new(fn(i / nu, j / nv)))
        rows.append(row)
    for j in range(nv):
        for i in range(nu if close_u else nu):
            i2 = (i + 1) % nu if close_u else i + 1
            bm.faces.new((rows[j][i], rows[j][i2], rows[j + 1][i2], rows[j + 1][i]))
    me = bpy.data.meshes.new("shell")
    bm.to_mesh(me)
    bm.free()
    ob = link(bpy.data.objects.new("shell", me))
    so = ob.modifiers.new("so", "SOLIDIFY")
    so.thickness = thick
    so.offset = 1.0
    so.use_even_offset = True
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier="so")
    return ob


# helm: an iron cap over the vault with a rim, a crest and a nose guard
HC = L(0, 0.012, 0.03)
HR = Vector((0.088, 0.112, 0.098)) * k


def rim_h(u):
    """how far down the helm comes at angle u (0 = front): low at the back, above the brow at the front."""
    a = 2 * math.pi * u
    y = -math.cos(a)                    # -1 front .. +1 back
    return (0.03 - 0.062 * (y + 1) / 2) * k


def outer(objs, origin, d, far):
    """Outermost surface point of objs along direction d from origin (cast inward from far out)."""
    best = None
    for ob in objs:
        o = origin + d * far
        hit, loc, nrm, _ = ob.ray_cast(o, -d)
        if hit:
            dist = (loc - origin).dot(d)
            if best is None or dist > best:
                best = dist
    return best


def helm_pt(u, v):
    a = 2 * math.pi * u
    lo = rim_h(u) / HR.z
    el = math.asin(max(-0.95, min(0.95, lo)))
    phi = el + (math.pi / 2 - el) * (1 - v)
    r = math.cos(phi)
    d = Vector((math.sin(a) * r * HR.x, -math.cos(a) * r * HR.y, math.sin(phi) * HR.z)).normalized()
    dist = outer([skull], HC, d, 0.4 * k) or HR.length * 0.55
    return HC + d * (dist + 0.004 * k)


helm = shell(helm_pt, 28, 9, 0.006 * k)
add_piece(helm, "Head", "iron")
rim = [helm_pt(i / 28, 1.0) for i in range(29)]
add_piece(tube([HC + (p - HC) * 1.04 for p in rim], [0.0065 * k] * 29, 6, cap=False), "Head", "iron")
crest = [helm_pt(0.0, v) for v in (0.6, 0.3)] + [HC + Vector((0, 0, HR.z))] + [helm_pt(0.5, v) for v in (0.3, 0.6, 0.95)]
add_piece(tube([HC + (p - HC) * 1.03 for p in crest], [0.006 * k] * len(crest), 6), "Head", "iron")
nt = helm_pt(0.0, 1.0)
add_piece(tube([nt + Vector((0, -0.004, 0.006)) * k, nt + Vector((0, -0.012, -0.03)) * k, nt + Vector((0, -0.01, -0.052)) * k],
               [0.009 * k, 0.008 * k, 0.006 * k], 6, flat=0.45, up=Vector((0, 1, 0))), "Head", "iron")
for i in range(10):
    u = (i + 0.5) / 10
    add_piece(bead(HC + (helm_pt(u, 0.88) - HC) * 1.06, (0.0045 * k,) * 3, 5, 3), "Head", "iron")

# breastplate: front and back plates round the rib cage, a ridge down the front, a flared skirt
cx_y = y_sp - 0.09 * U
ztop_f = z_top + 0.0 * U
zbot = z_bot - 0.025 * U


CAGE = [ob for ob, bn, kd in PIECES if bn in ("Spine1", "Spine2") and kd == "bone"]
ztop_b = z_top + 0.02 * U
NU, NV = 32, 10
RAD = {(i, j): 0.0 for i in range(NU) for j in range(NV + 1)}
for ob in CAGE:
    for vt in ob.data.vertices:
        q = ob.matrix_world @ vt.co
        a = math.atan2(q.x, -(q.y - cx_y))
        i = int(round(a / (2 * math.pi) * NU)) % NU
        front = max(0.0, -math.cos(a))
        zt = ztop_b - 0.07 * U * front
        jf = (q.z - zt) / (zbot - zt) * NV
        r = math.hypot(q.x, q.y - cx_y)
        for j in range(int(math.floor(jf)) - 1, int(math.ceil(jf)) + 2):
            if 0 <= j <= NV:
                for di in (-1, 0, 1):
                    key = ((i + di) % NU, j)
                    RAD[key] = max(RAD[key], r)
for key in RAD:
    if RAD[key] < 0.06 * U:
        RAD[key] = 0.06 * U
# smooth the radii so the plate doesn't follow every rib
for it in range(4):
    R2 = {}
    for (i, j), r in RAD.items():
        nb = [RAD[(i - 1) % NU, j], RAD[(i + 1) % NU, j]] + [RAD[i, jj] for jj in (j - 1, j + 1) if 0 <= jj <= NV]
        R2[i, j] = max(r, sum(nb) / len(nb)) if it < 2 else (r + sum(nb) / len(nb)) / 2
    RAD = R2


SECT = [max(RAD[i, j] for j in range(NV + 1)) for i in range(NU)]


def cuirass_pt(u, v):
    i = int(round(u * NU)) % NU
    a = 2 * math.pi * u
    front = max(0.0, -math.cos(a))
    side = abs(math.sin(a))
    zt = ztop_b - 0.075 * U * front ** 2 - 0.06 * U * side ** 6       # neckline and arm holes
    zb = zbot - 0.035 * U * front ** 3                                 # a point at the front
    z = zt + (zb - zt) * v
    r = SECT[i] + 0.016 * U
    r *= 0.92 + 0.08 * math.sin(min(1.0, v / 0.3) * math.pi / 2)       # rounded over the top
    r += (0.022 * U * math.sin(math.pi * min(1.0, v * 1.1)) + 0.014 * U * front ** 12) * front   # chest and ridge
    d = Vector((math.sin(a), -math.cos(a), 0))
    taper = 1.0 - 0.16 * smooth(0.3, 0.95, v)                          # narrower at the waist
    return Vector((d.x * r * taper, cx_y + d.y * r, z))


def smooth(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


cu = shell(cuirass_pt, 32, 10, 0.008 * U)
add_piece(cu, "Spine2", "iron")
edge = [cuirass_pt(i / 32, 0.0) for i in range(33)]
add_piece(tube(edge, [0.006 * U] * 33, 6, cap=False), "Spine2", "iron")
for vb in (0.62, 0.8):
    band = [cuirass_pt(i / 32, vb) for i in range(33)]
    band = [p + (p - Vector((0, cx_y, p.z))).normalized() * 0.006 * U for p in band]
    add_piece(tube(band, [0.0055 * U] * 33, 6, cap=False), "Spine2", "iron")
edge = [cuirass_pt(i / 32, 1.0) + Vector((0, 0, 0.002)) for i in range(33)]
add_piece(tube(edge, [0.007 * U] * 33, 6, cap=False), "Spine2", "iron")
# shoulder straps
for sx in (1, -1):
    f0 = cuirass_pt(0.5 - sx * 0.39, 0.02)
    b0 = cuirass_pt(sx * 0.11, 0.02)
    mid = (f0 + b0) / 2 + UP * 0.035 * U + LEFT * sx * 0.01 * U
    add_piece(tube(bez(f0, mid, b0, 7), [0.012 * U] * 7, 6, flat=0.35), "Spine2", "iron")

# ------------------------------------------------------------------ colour
BONE = Vector((0.93, 0.9, 0.84))
GRIME = Vector((0.2, 0.15, 0.11))
TOOTH = Vector((0.96, 0.9, 0.72))
EYE = Vector((1, 1, 1))
IRON = Vector((0.33, 0.33, 0.34))
RUST = Vector((0.3, 0.16, 0.08))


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


HOLES = [(L(0.033, -0.088, 0.002), 0.03 * k), (L(-0.033, -0.088, 0.002), 0.03 * k), (L(0, -0.095, -0.028), 0.022 * k)]
for ob, bone, kind in PIECES:
    me = ob.data
    col = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    cav = cavity(ob) if kind in ("bone", "iron") else [0.0] * len(me.vertices)
    for v in me.vertices:
        p = ob.matrix_world @ v.co
        if kind == "eye":
            c = EYE
        elif kind == "iron":
            n = noise.noise(p * 11.0) * 0.6 + noise.noise(p * 37.0) * 0.4
            c = IRON * (1.0 + 0.12 * n)
            rust = max(0.0, n + 0.15) * 1.3 + min(1.0, cav[v.index] * 6.0) * 0.6
            c = c.lerp(RUST, min(0.75, rust))
        else:
            base = TOOTH if kind == "tooth" else BONE
            n = noise.noise(p * 14.0) * 0.6 + noise.noise(p * 47.0) * 0.4
            c = base * (1.0 + 0.07 * n)
            g = min(1.0, cav[v.index] * (8.0 if bone == "Head" else 5.0)) * 0.75 + max(0.0, -n) * 0.12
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
        bsdf.inputs["Emission Strength"].default_value = 1.5
    return m


m_bone = make_mat("Bone")
m_eye = make_mat("Eye", (1.0, 0.45, 0.15, 1.0))
m_iron = make_mat("Iron")
m_iron.node_tree.nodes["Principled BSDF"].inputs["Metallic"].default_value = 0.6
m_iron.node_tree.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.5
for ob, bone, kind in PIECES:
    ob.data.materials.clear()
    ob.data.materials.append(m_eye if kind == "eye" else (m_iron if kind == "iron" else m_bone))
    for p in ob.data.polygons:
        p.material_index = 0
bpy.ops.object.select_all(action="DESELECT")
for ob, _, _ in PIECES:
    ob.select_set(True)
body = PIECES[0][0]
bpy.context.view_layer.objects.active = body
bpy.ops.object.join()
body.name = "BarrowBones"
for ca in list(body.data.color_attributes):
    if ca.name != "Col":
        body.data.color_attributes.remove(ca)
body.data.color_attributes.active_color = body.data.color_attributes["Col"]
body.data.color_attributes.render_color_index = 0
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
