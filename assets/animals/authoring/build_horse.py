"""Rigs and animates the draft horse again (the pack's rig had the right hind leg's bones beside the
front leg). Keeps the mesh and pictures, throws away the old bones, weights and clips.

    python build_horse.py <draft_horse.glb in> <draft_horse.glb out>     (needs the bpy package)

Every bone points straight up at rest, so a turn about X is a turn in the horse's side view.
Blender axes: the horse faces -Y, up is +Z, its left is +X. Positive X angles swing a hanging leg
backward and lower the neck."""
import sys
from math import sin, cos, pi, atan2, acos, sqrt, exp
import bpy
import bmesh
from mathutils import Vector, Quaternion

SRC, OUT = sys.argv[-2], sys.argv[-1]
FPS = 30
SMOOTH = 6          # rounds of evening out the weights, so no edge tears where two bones meet

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.context.scene.render.fps = FPS
bpy.ops.import_scene.gltf(filepath=SRC)
body = bpy.data.objects["Body"]
mw = body.matrix_world.copy()
body.parent = None
body.matrix_world = mw
for o in list(bpy.data.objects):
    if o != body:
        bpy.data.objects.remove(o)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
body.modifiers.clear()
body.vertex_groups.clear()

# ---------------- the tail cut free ----------------
# The pack fused the tail to the back of both hind legs, so a step dragged the tail into a web.
CUT_Y, CUT_TOP = 1.07, 1.36


def free_tail():
    bm = bmesh.new()
    bm.from_mesh(body.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)     # the picture's seams had split the surface
    low = [f for f in bm.faces if f.calc_center_median().z < CUT_TOP]
    geom = list(set(low) | {e for f in low for e in f.edges} | {v for f in low for v in f.verts})
    cut = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=(0, CUT_Y, 0), plane_no=(0, 1, 0))["geom_cut"]
    seam = [e for e in cut if isinstance(e, bmesh.types.BMEdge) and all(v.co.z < CUT_TOP for v in e.verts)]
    for f in bm.faces:
        f.smooth = True
    bmesh.ops.split_edges(bm, edges=seam)
    uv = bm.loops.layers.uv.active
    open_edges = [e for e in bm.edges if e.is_boundary and all(abs(v.co.y - CUT_Y) < 1e-4 for v in e.verts)]
    tail_edges = [e for e in open_edges if e.link_faces[0].calc_center_median().y > CUT_Y]
    def rim_of(edges):
        return [(v.co.copy(), v.link_loops[0][uv].uv.copy()) for e in edges for v in e.verts]

    def strip(rim, y, facing, shade=None):
        """A band of faces across the rim of the cut, height by height, looking along facing * Y."""
        rows = []
        z = 0.02
        while z <= CUT_TOP + 0.05:
            here = [(c, t) for c, t in rim if abs(c.z - z) < 0.05]
            if len(here) > 1:
                lo, hi = min(here, key=lambda ct: ct[0].x), max(here, key=lambda ct: ct[0].x)
                if hi[0].x - lo[0].x > 0.02:
                    rows.append([(bm.verts.new((c.x, y, z)), shade(c.x, z) if shade else t) for c, t in (lo, hi)])
            z += 0.06
        for r0, r1 in zip(rows, rows[1:]):
            corners = [r0[0], r0[1], r1[1], r1[0]]
            f = bm.faces.new([v for v, _ in corners])
            for loop, (_, t) in zip(f.loops, corners):
                loop[uv].uv = t
            f.normal_update()
            if f.normal.y * facing < 0:
                f.normal_flip()

    legs = rim_of([e for e in open_edges if e not in set(tail_edges)])
    # the tail's open front, in the grey of its own hair
    grey = next(f for f in bm.faces if f.calc_center_median().y > 1.22 and 0.5 < f.calc_center_median().z < 0.8).loops[0][uv].uv.copy()
    strip(rim_of(tail_edges), CUT_Y + 0.004, -1, lambda x, z: grey + Vector((x, z)) * 0.015)
    # each hind leg's open back gets a band of its own, with nothing across the gap between them
    for side in (1, -1):
        strip([(c, t) for c, t in legs if (c.x - 0.02) * side > 0], CUT_Y - 0.004, 1)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    bm.to_mesh(body.data)
    bm.free()


free_tail()

# ---------------- joints (y, z), measured off the mesh ----------------
FRONT = {"S": (-0.42, 1.28), "E": (-0.36, 0.93), "K": (-0.52, 0.55), "F": (-0.51, 0.19), "T": (-0.60, 0.02)}
HIND = {"S": (0.72, 1.30), "E": (0.66, 0.97), "K": (0.97, 0.60), "F": (0.91, 0.21), "T": (0.85, 0.02)}
LEGS = {   # name: joints, x of the leg, how far the mesh's own leg stands ahead of or behind the pair
    "fl": (FRONT, 0.23, -0.06), "fr": (FRONT, -0.24, 0.07),
    "hl": (HIND, 0.23, 0.03), "hr": (HIND, -0.17, -0.04)}
SEG = ["thigh", "shin", "cannon", "foot"]          # shoulder/hip, forearm/gaskin, cannon, hoof
JOINTS = "SEKFT"

BONES = {"root": (None, (0, 0.2, 1.2)), "spine.1": ("root", (0, 0.2, 1.38)), "spine.2": ("root", (0, 0.2, 1.38)),
         "neck": ("spine.2", (0, -0.58, 1.38)), "neck.2": ("neck", (0, -0.78, 1.64)), "head": ("neck.2", (0, -0.98, 1.86)),
         "ear.l": ("head", (0.09, -1.04, 2.01)), "ear.r": ("head", (-0.09, -1.04, 2.01)),
         "tail.1": ("spine.1", (0, 0.94, 1.60)), "tail.2": ("tail.1", (0, 1.15, 1.36)),
         "tail.3": ("tail.2", (0, 1.21, 1.02)), "tail.4": ("tail.3", (0, 1.21, 0.66))}
for leg, (J, x, dy) in LEGS.items():
    par = "spine.2" if leg[0] == "f" else "spine.1"
    for i, s in enumerate(SEG):
        y, z = J[JOINTS[i]]
        BONES["%s.%s" % (s, leg)] = (par, (x, y + (dy if i > 1 else dy * 0.5 * i), z))
        par = "%s.%s" % (s, leg)

arm = bpy.data.objects.new("Rig", bpy.data.armatures.new("Rig"))
bpy.context.collection.objects.link(arm)
bpy.context.view_layer.objects.active = arm
bpy.ops.object.mode_set(mode="EDIT")
for name, (par, pos) in BONES.items():
    b = arm.data.edit_bones.new(name)
    b.head = pos
    b.tail = Vector(pos) + Vector((0, 0, 0.08))
    b.roll = 0.0
    if par:
        b.parent = arm.data.edit_bones[par]
bpy.ops.object.mode_set(mode="OBJECT")


# ---------------- weights ----------------
def smooth(a, b, v):
    t = min(1.0, max(0.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def along(v, stops, names, soft):
    """Splits weight between bones in order: stops[i] is where names[i] hands over to names[i + 1]."""
    out, left = {}, 1.0
    for i, st in enumerate(stops):
        t = smooth(st - soft, st + soft, v)
        out[names[i]] = left * (1 - t)
        left *= t
    out[names[len(stops)]] = left
    return out


def hair_of_vertices():
    """How grey each point is in the colour picture: 1 for mane, tail and socks, 0 for the coat."""
    img = next(n.image for n in body.data.materials[0].node_tree.nodes
               if n.type == "TEX_IMAGE" and any(l.to_socket.name == "Base Color" for o in n.outputs for l in o.links))
    wide, high = img.size
    px = list(img.pixels)
    seen = {}
    uv = body.data.uv_layers[0].data
    for loop in body.data.loops:
        u, v = uv[loop.index].uv
        i = (int((v % 1) * (high - 1)) * wide + int((u % 1) * (wide - 1))) * 4
        r, g, b = px[i:i + 3]
        sat = (max(r, g, b) - min(r, g, b)) / max(max(r, g, b), 1e-4)
        seen.setdefault(loop.vertex_index, []).append(1 - smooth(0.22, 0.45, sat))
    return {k: sum(a) / len(a) for k, a in seen.items()}


def weigh(p, hair, freed):
    x, y, z = p
    w = {}
    # tail: behind the rump and hind legs
    if freed:
        tail = 1.0
    elif z < CUT_TOP:
        tail = 0.0
    else:
        tail = max(hair * smooth(0.92, 1.06, y), smooth(1.20, 1.30, y)) * (1 - smooth(1.66, 1.76, z))
    for n, k in along(-z, [-1.36, -1.02, -0.66], ["tail.1", "tail.2", "tail.3", "tail.4"], 0.12).items():
        w[n] = k * tail
    rest = 1 - tail
    # head, then neck
    head = smooth(-0.07, 0.07, (-0.88 - (z - 1.52) * 0.28) - y) * smooth(1.22, 1.32, z)
    ear = head * smooth(2.00, 2.06, z)
    w["ear.l" if x > 0 else "ear.r"] = ear * rest
    w["head"] = (head - ear) * rest
    rest *= 1 - head
    s = (y + 0.58) * -0.62 + (z - 1.38) * 0.78             # along the neck from its root
    neck = smooth(-0.14, 0.14, s) * smooth(-0.28, -0.52, y) * smooth(1.05, 1.3, z) if y < -0.28 else 0.0
    for n, k in along(s, [0.33], ["neck", "neck.2"], 0.12).items():
        w[n] = k * neck * rest
    rest *= 1 - neck
    # legs
    front = y < 0.15
    leg = ("f" if front else "h") + ("l" if x > 0 else "r")
    J, lx, dy = LEGS[leg]
    top = J["S"][1]
    if z < top:
        # how much this point belongs to the leg: all of it low down, fading into the body higher up
        cy = J["E"][0] if z > J["E"][1] - 0.1 else y
        low = 1 - smooth(0.80, 1.02, z)
        side = smooth(0.03, 0.17, abs(x))
        near = 1 - smooth(0.14, 0.36, abs(y - cy))
        high = near * side * (1 - smooth(0.95, top, z))
        amount = max(low, high) * rest
        segs = along(-z, [-J["E"][1], -J["K"][1], -J["F"][1]], ["%s.%s" % (s, leg) for s in SEG], 0.055)
        for n, k in segs.items():
            w[n] = w.get(n, 0) + k * amount
        rest -= amount
    for n, k in along(y, [0.2], ["spine.2", "spine.1"], 0.35).items():
        w[n] = w.get(n, 0) + k * rest
    return w


groups = {n: body.vertex_groups.new(name=n) for n in BONES if n != "root"}
hair = hair_of_vertices()
# points that sit in the same place (the picture's seams) are one point for the smoothing
same, index = {}, []
behind = [[] for _ in body.data.vertices]
for f in body.data.polygons:
    c = mw @ f.center
    for i in f.vertices:
        behind[i].append(c.z < CUT_TOP and c.y > CUT_Y)
freed = [bool(b) and all(b) for b in behind]
for v in body.data.vertices:
    key = (tuple(round(c, 4) for c in v.co), freed[v.index])     # the two sides of the cut stay apart
    index.append(same.setdefault(key, len(same)))
ws = [None] * len(same)
near = [set() for _ in same]
for v in body.data.vertices:
    w = weigh(mw @ v.co, hair.get(v.index, 0.0), freed[v.index])
    i = index[v.index]
    ws[i] = w if ws[i] is None else {n: (ws[i].get(n, 0) + w.get(n, 0)) / 2 for n in set(w) | set(ws[i])}
for e in body.data.edges:
    a, b = index[e.vertices[0]], index[e.vertices[1]]
    if a != b:
        near[a].add(b)
        near[b].add(a)
for _ in range(SMOOTH):
    new = []
    for i, w in enumerate(ws):
        sums = {}
        for j in near[i]:
            for n, k in ws[j].items():
                sums[n] = sums.get(n, 0) + k / len(near[i])
        new.append({n: 0.5 * w.get(n, 0) + 0.5 * sums.get(n, 0) for n in set(w) | set(sums)} if near[i] else w)
    ws = new
for v in body.data.vertices:
    top4 = sorted(((n, k) for n, k in ws[index[v.index]].items() if k > 0.001), key=lambda nk: -nk[1])[:4]
    tot = sum(k for _, k in top4)
    for n, k in top4:
        groups[n].add([v.index], k / tot, "REPLACE")
body.parent = arm
mod = body.modifiers.new("Armature", "ARMATURE")
mod.object = arm


# ---------------- posing ----------------
def rot(a, v):
    """Turns (y, z) by angle a about X."""
    return (v[0] * cos(a) - v[1] * sin(a), v[0] * sin(a) + v[1] * cos(a))


def add(a, b):
    return (a[0] + b[0], a[1] + b[1])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1])


def ang(v):
    return atan2(v[1], v[0])


def wrap(a):
    return (a + pi) % (2 * pi) - pi


def solve_leg(leg, hip, toe, cannon, pastern):
    """World angles of the four leg bones so the toe lands on `toe`. cannon and pastern are how far
    those two are turned from the way they stand."""
    J, lx, dy = LEGS[leg]
    rest = {k: J[k] for k in JOINTS}
    f = sub(toe, rot(pastern, sub(rest["T"], rest["F"])))
    k = sub(f, rot(cannon, sub(rest["F"], rest["K"])))
    a = sub(rest["E"], rest["S"])
    b = sub(rest["K"], rest["E"])
    la, lb = sqrt(a[0] ** 2 + a[1] ** 2), sqrt(b[0] ** 2 + b[1] ** 2)
    d = sub(k, hip)
    ld = min(sqrt(d[0] ** 2 + d[1] ** 2), (la + lb) * 0.999)
    ld = max(ld, abs(la - lb) + 0.02)
    spread = acos(max(-1, min(1, (la * la + ld * ld - lb * lb) / (2 * la * ld))))
    bend = 1 if leg[0] == "f" else -1          # elbow points back, stifle points forward
    up = ang(d) + bend * spread
    elbow = add(hip, (la * cos(up), la * sin(up)))
    knee = add(hip, (ld * cos(ang(d)), ld * sin(ang(d))))
    return [wrap(up - ang(a)), wrap(ang(sub(knee, elbow)) - ang(b)), cannon, pastern]


class Pose:
    def __init__(self):
        self.pitch = {}                    # bone: angle about X, on top of its parent
        self.yaw = {}                      # bone: turn about Z
        self.roll = {}                     # bone: swing about Y
        self.lift = 0.0                    # whole body up
        self.rump = 0.0                    # hind end up, on top of lift
        self.toes = {}                     # leg: (ahead of standing, height, cannon, pastern)

    def apply(self, arm, frame):
        pitch = dict(self.pitch)
        back, front = pitch.get("spine.1", 0.0), pitch.get("spine.2", 0.0)
        for leg, (J, lx, dy) in LEGS.items():
            ahead, high, cannon, pastern = self.toes.get(leg, (0.0, 0.0, 0.0, 0.0))
            spine = front if leg[0] == "f" else back
            pivot = BONES["spine.1"][1][1:]
            hip = add(pivot, rot(spine, sub(J["S"], pivot)))
            hip = (hip[0], hip[1] + self.lift + (self.rump if leg[0] == "h" else 0.0))
            toe = (J["T"][0] - ahead, J["T"][1] + high)
            world = solve_leg(leg, hip, toe, cannon, pastern)
            above = spine
            for s, a in zip(SEG, world):
                pitch["%s.%s" % (s, leg)] = wrap(a - above)
                above = a
        for name in BONES:
            pb = arm.pose.bones[name]
            pb.rotation_mode = "QUATERNION"
            # local axes of an upright bone: x is world X, y is world Z, z is world -Y
            q = (Quaternion((0, 1, 0), self.yaw.get(name, 0.0)) @ Quaternion((0, 0, 1), -self.roll.get(name, 0.0))
                 @ Quaternion((1, 0, 0), pitch.get(name, 0.0)))
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=frame)
            if name in ("root", "spine.1", "spine.2"):
                up = {"root": self.lift, "spine.1": self.rump, "spine.2": 0.0}[name]
                pb.location = (0, up, 0)
                pb.keyframe_insert("location", frame=frame)


# ---------------- clips ----------------
def bump(t, at, width, length):
    """A smooth rise and fall centred on `at`, in a clip that loops after `length` seconds."""
    d = (t - at + length / 2) % length - length / 2
    return 0.5 + 0.5 * cos(pi * d / width) if abs(d) < width else 0.0


def step(phase, duty, reach, height, front):
    """One leg through one stride: (ahead, height, cannon, pastern)."""
    phase %= 1.0
    if phase < duty:                       # on the ground, carried back at a steady speed
        k = phase / duty
        ahead = reach * (0.5 - k)
        heel = smooth(0.72, 1.0, k)         # rolls off the toe at the end
        return (ahead, 0.0, 0.0, 0.55 * heel - 0.1 * sin(pi * k))
    k = (phase - duty) / (1 - duty)        # in the air, coming forward
    e = k * k * (3 - 2 * k)
    ahead = reach * (-0.5 + e)
    up = height * sin(pi * min(1.0, k * 1.08)) ** 1.0 * (1 - 0.25 * k)
    fold = sin(pi * min(1.0, k * 1.15))
    if front:                              # the knee folds, the hoof comes up behind it
        return (ahead, up, 1.35 * fold * height / 0.2, 0.55 * (1 - smooth(0.0, 0.3, k)) + 0.8 * fold - 0.15 * bump(k, 0.88, 0.12, 9))
    return (ahead, up, 0.55 * fold * height / 0.2, 0.55 * (1 - smooth(0.0, 0.3, k)) + 0.7 * fold)


def swish(p, t, length, at, width, size, side=1.0):
    """The tail flicked across and back."""
    b = bump(t, at, width, length)
    s = sin((t - at) * 2 * pi / (width * 1.1)) * b * size * side
    for i, n in enumerate(["tail.1", "tail.2", "tail.3", "tail.4"]):
        p.roll[n] = p.roll.get(n, 0.0) + s * (0.35 + 0.2 * i) * cos(i * 0.5)
        p.pitch[n] = p.pitch.get(n, 0.0) + b * size * 0.18


def idle(t, T):
    p = Pose()
    br = sin(2 * pi * t / 3.0)                                 # breathing
    p.lift = -0.012 + 0.008 * br
    look = bump(t, 3.0, 1.7, T)                                # looks round to one side
    down = bump(t, 7.2, 1.5, T)                                # lets the head sink, then tosses it up
    toss = bump(t, 8.8, 0.45, T)
    p.pitch["neck"] = 0.02 * br + 0.22 * down - 0.12 * toss - 0.04 * look
    p.pitch["neck.2"] = 0.14 * down - 0.10 * toss
    p.pitch["head"] = 0.015 * sin(2 * pi * t / 2.0) + 0.10 * down - 0.22 * toss
    p.yaw["neck"] = 0.22 * look
    p.yaw["neck.2"] = 0.20 * look
    p.yaw["head"] = 0.20 * look + 0.14 * bump(t, 9.1, 0.3, T) * sin(t * 20)
    p.pitch["ear.l"] = 0.5 * bump(t, 1.2, 0.2, T) + 0.4 * bump(t, 5.6, 0.25, T) - 0.2 * look
    p.pitch["ear.r"] = 0.5 * bump(t, 2.3, 0.2, T) + 0.45 * bump(t, 6.3, 0.2, T) - 0.2 * look
    p.roll["ear.l"] = 0.25 * bump(t, 1.35, 0.2, T)
    p.roll["ear.r"] = -0.25 * bump(t, 6.45, 0.2, T)
    for i, n in enumerate(["tail.1", "tail.2", "tail.3", "tail.4"]):
        p.roll[n] = 0.035 * sin(2 * pi * t / 5.0 - i * 0.7)
    swish(p, t, T, 4.6, 1.0, 0.55)
    swish(p, t, T, 9.6, 0.8, 0.45, -1.0)
    # rests a hind leg on its toe for a while, the rump dropping on that side
    rest = smooth(3.8, 4.8, t) * (1 - smooth(8.4, 9.4, t))
    p.toes["hr"] = (0.04 * rest, 0.0 + 0.012 * rest, 0.10 * rest, 0.75 * rest)
    p.rump = -0.025 * rest
    # and paws once with a fore hoof
    paw = bump(t, 11.0, 0.7, T)
    scrape = sin((t - 11.0) * 2 * pi / 0.7) * paw
    p.toes["fl"] = (0.16 * paw + 0.12 * scrape, 0.13 * paw * max(0.0, 1 - abs(scrape) * 0.6), 0.75 * paw, 0.7 * paw)
    return p


def walk(t, T):
    p = Pose()
    ph = t / T
    # four beats: near hind, near fore, off hind, off fore
    for leg, off in (("hl", 0.0), ("fl", 0.25), ("hr", 0.5), ("fr", 0.75)):
        p.toes[leg] = step(ph - off, 0.64, 0.74, 0.14 if leg[0] == "f" else 0.11, leg[0] == "f")
    p.lift = -0.05 + 0.018 * cos(4 * pi * (ph - 0.32))
    p.rump = 0.012 * cos(4 * pi * (ph - 0.07))
    nod = cos(4 * pi * (ph - 0.25))
    p.pitch["neck"] = 0.06 + 0.055 * nod
    p.pitch["neck.2"] = 0.03 * nod
    p.pitch["head"] = -0.04 * nod
    for i, n in enumerate(["tail.1", "tail.2", "tail.3", "tail.4"]):
        p.roll[n] = 0.07 * sin(2 * pi * ph - i * 0.8)
        p.pitch[n] = 0.03 * sin(4 * pi * ph - i)
    p.pitch["ear.l"] = 0.06 * sin(4 * pi * ph)
    p.pitch["ear.r"] = 0.06 * sin(4 * pi * ph + 1)
    return p


def trot(t, T):
    p = Pose()
    ph = t / T
    for leg, off in (("fl", 0.0), ("hr", 0.0), ("fr", 0.5), ("hl", 0.5)):     # the diagonal pairs
        p.toes[leg] = step(ph - off, 0.42, 0.78, 0.26 if leg[0] == "f" else 0.20, leg[0] == "f")
    air = -cos(4 * pi * (ph - 0.21))
    p.lift = -0.055 + 0.045 * air
    p.rump = 0.012 * -cos(4 * pi * (ph - 0.25))
    p.pitch["neck"] = 0.02 + 0.035 * -cos(4 * pi * (ph - 0.3))
    p.pitch["neck.2"] = -0.05
    p.pitch["head"] = 0.07 - 0.03 * -cos(4 * pi * (ph - 0.33))
    for i, n in enumerate(["tail.1", "tail.2", "tail.3", "tail.4"]):
        p.pitch[n] = 0.10 - 0.01 * i + 0.05 * -cos(4 * pi * (ph - 0.36) - i * 0.8)    # streams and bounces
        p.roll[n] = 0.05 * sin(2 * pi * ph - i * 0.8)
    p.pitch["ear.l"] = p.pitch["ear.r"] = -0.08 + 0.07 * air
    return p


def eat(t, T):
    p = Pose()
    lift = bump(t, 6.3, 1.3, T)                # head comes part way up to chew, then down again
    d = 1.0 - 0.45 * lift
    tug = bump(t, 1.4, 0.3, T) + bump(t, 3.2, 0.3, T) + bump(t, 8.6, 0.3, T)   # pulls a mouthful
    chew = sin(2 * pi * t * 2.0)
    p.lift = -0.015 + 0.006 * sin(2 * pi * t / 3.0)
    p.pitch["spine.2"] = 0.11 * d
    p.pitch["neck"] = 1.12 * d - 0.05 * tug
    p.pitch["neck.2"] = 0.70 * d - 0.07 * tug
    p.pitch["head"] = -1.78 * d - 0.20 * tug + 0.035 * chew * (0.4 + lift)
    p.yaw["neck"] = 0.10 * sin(2 * pi * t / T) * d
    p.yaw["head"] = 0.10 * sin(2 * pi * t * 2 / T) + 0.025 * chew
    p.pitch["ear.l"] = 0.25 * bump(t, 2.0, 0.25, T) - 0.12
    p.pitch["ear.r"] = 0.35 * bump(t, 7.4, 0.25, T) - 0.12
    p.toes["fl"] = (0.30, 0.0, 0.0, 0.0)          # one fore leg set forward to get down there
    p.toes["fr"] = (-0.16, 0.0, 0.0, 0.0)
    for i, n in enumerate(["tail.1", "tail.2", "tail.3", "tail.4"]):
        p.roll[n] = 0.05 * sin(2 * pi * t * 2 / T - i * 0.7)
    swish(p, t, T, 4.0, 0.9, 0.55, -1.0)
    swish(p, t, T, 7.8, 0.8, 0.4)
    return p


arm.animation_data_create()
for name, fn, length in (("idle", idle, 12.0), ("walk", walk, 36 / FPS), ("trot", trot, 21 / FPS), ("eat", eat, 10.0)):
    act = bpy.data.actions.new(name)
    act.use_fake_user = True
    arm.animation_data.action = act
    for f in range(int(round(length * FPS)) + 1):
        fn((f / FPS) % length, length).apply(arm, f)
arm.animation_data.action = None
for pb in arm.pose.bones:
    pb.rotation_quaternion = (1, 0, 0, 0)
    pb.location = (0, 0, 0)

bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animation_mode="ACTIONS",
                          export_force_sampling=True, export_optimize_animation_size=True,
                          export_optimize_animation_keep_anim_armature=True)
print("built", OUT)
