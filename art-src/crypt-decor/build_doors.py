"""The doorways between the crypt's floors: a round arch on heavy piers, the stair behind it going down or up, the
portcullis that fits the arch, and what bars a stair until its boss has fallen.

    pip install bpy              (Blender as a Python module, 5.x)
    python build_doors.py        writes ../../assets/crypt/decor/crypt_doors.glb

The blocks are cut and coloured as in the entrance outdoors (art-src/crypt-entrance/build_entrance.py). x = 0, y = 0
is the middle of the doorway on the wall's face; the room is toward -y (+z in the game) and the stair runs into the
rock. scripts/crypt_cave.gd leaves the rock and the floor out behind the arch (in_door), so whatever it leaves out must
be covered here. scripts/crypt_builder.gd places the pieces."""
import math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, "..", "crypt-entrance")]
import bpy, bmesh
from mathutils import Matrix, Vector
import build_entrance as be
from build_entrance import PLUM, SLATE, TRIM, box, chipped, courses, head, hexa, pick, ring
from shapes import *

OUT = os.path.join(HERE, "..", "..", "assets", "crypt", "decor", "crypt_doors.glb")
PI = math.pi
SPRING = 2.18                    # height the arch springs from
W = 1.22                         # half the width of the way through
BACK = 0.45                      # where the arch ends and the stair's own walls begin
STEP, STEPS = 0.42, 9
UP, DOWN = 0.27, 0.11           # one step; the way down is shallow, or the camera would never see its treads
SEG, SEGS = 1.27, 3              # the lengths of vault over the stair
SINK = 0.55                      # how much lower each is than the one before on the way down, more than the steps: it is what tells the eye
TORCH = (W - 0.24, 1.9, 1.15)    # the torch on a stair going down (crypt_builder.gd DOOR_TORCH, with y and z turned)
BAR, STRAP = "#1f2125", "#18191d"        # the bars and the flat iron over them
RUST = "#684634"


def arch():
    m = Model("door_arch", 0.6)
    ring(m, SPRING, 1.50, 2.10, -0.52, 0.30, 11, PLUM, uneven=0.09, bev=0.06, key=0.30)
    ring(m, SPRING, W, 1.54, -0.22, BACK, 13, SLATE, bev=0.035)
    for i in range(18):                          # dark mortar, or the light on the stair shines through the joints
        a, b = PI * i / 18, PI * (i + 1) / 18
        c = [(q * math.cos(t), y, SPRING + q * math.sin(t)) for y in (-0.47, 0.32) for q, t in ((1.53, a), (2.03, a), (2.03, b), (1.53, b))]
        m.add(hexa(c, 0), be.DARK, grain=0.6)
    head(m, 0, SPRING + 1.86, -0.70, 2.9)
    for s in (-1, 1):
        def span(a, b, *r, **k):
            box(m, *((a, b) if s > 0 else (-b, -a)), *r, **k)
        span(1.40, 2.26, -0.68, 0.40, 0, 0.27, pick(TRIM), bev=0.06)
        z = 0.27
        for h in (0.60, 0.50, 0.58):
            span(1.50, 2.08 + R.uniform(-0.03, 0.03), -0.50, 0.30, z + 0.01, z + h - 0.01, pick(PLUM), bev=0.06)
            span(W, 1.54, -0.20, BACK, z + 0.01 - (0.27 if z < 0.3 else 0), z + h - 0.01, pick(SLATE), bev=0.035)
            z += h
        span(W - 0.05, 2.22, -0.62, 0.38, z, SPRING, pick(TRIM), bev=0.055)
    box(m, -1.42, 0.2, -0.66, 0.05, -0.25, 0.05, pick(SLATE), 0.035)          # the threshold
    box(m, 0.22, 1.42, -0.66, 0.05, -0.25, 0.05, pick(SLATE), 0.035)
    m.done()


def stair(name, way):
    """way: -1 goes down, 1 goes up. Only its inside is ever seen."""
    m = Model(name, 0.6, False)
    be.SMOOTH[0] = 1
    rise = UP if way > 0 else -DOWN
    slope = rise / STEP
    tread = {}                                   # the points of the steps, and where each step begins
    for i in range(STEPS):
        y = 0.05 + STEP * i
        first = len(m.v)
        z = rise * (i + 1)
        box(m, -W - 0.06, W + 0.06, y, y + STEP + 0.06, z - 0.32, z, pick(SLATE), 0.035)
        tread.update((j, y) for j in range(first, len(m.v)))
    end = BACK + SEG * SEGS
    for i in range(SEGS):
        y0, y1 = BACK + SEG * i, BACK + SEG * (i + 1)
        cz = SPRING + (slope * SEG if way > 0 else -SINK) * i
        ring(m, cz, W, W + 0.28, y0 + 0.01, y1 - 0.01, 9, PLUM, bev=0.03)
        if i and way < 0:                        # the step from the higher vault to this one, walled up
            for k in range(10):
                a, b = PI * k / 10, PI * (k + 1) / 10
                c = [(r * math.cos(t), y, cz + r * math.sin(t)) for y in (y0 - 0.02, y0 + 0.1) for r, t in ((W + 0.15, a), (W + 1.0, a), (W + 1.0, b), (W + 0.15, b))]
                m.add(hexa(c, 0), pick(PLUM), grain=0.9)
        foot = min(slope * (y0 - 0.05), slope * (y1 - 0.05)) - 0.35
        for s in (-1, 1):
            courses(m, *((W, W + 0.4) if s > 0 else (-W - 0.4, -W)), y0, y1, foot, cz, high=0.52, long=0.95)
    if way > 0:
        last = SPRING + slope * SEG * (SEGS - 1)
        courses(m, -W - 0.3, W + 0.3, end, end + 0.35, rise * STEPS - 0.5, last + W + 0.3, high=0.52, long=0.9)
    else:                                        # the last arch opens on the dark, with the shine of a fire far down
        sill, spring, r = rise * STEPS - 0.1, SPRING - SINK * (SEGS - 1), W + 0.02
        glow = bmesh.new()
        rim = [(r * math.cos(PI * i / 10), spring + r * math.sin(PI * i / 10)) for i in range(11)]
        for (xa, za), (xb, zb) in zip(rim, rim[1:]):
            rows = [[(x, end - 0.02, sill + (z - sill) * k) for k in (0, 0.2, 0.4, 0.7, 1)] for x, z in ((xa, za), (xb, zb))]
            for lo, hi in zip(range(4), range(1, 5)):
                glow.faces.new([glow.verts.new(p) for p in (rows[1][lo], rows[0][lo], rows[0][hi], rows[1][hi])])

        def shine(co, base):
            k = max(0.0, 1 - (co.z - sill) / 1.7) ** 2 * (1 - 0.6 * abs(co.x) / r)
            return [0.003 + 0.085 * k, 0.002 + 0.019 * k, 0.003 + 0.004 * k]
        m.add(glow, "#ffffff", Matrix(), 0, True, paint=shine, vary=0)
        # the bracket of the torch on the stair
        x, y, z = TORCH
        m.add(block(0.07, 0.16, 0.34, 0.02), STRAP, T((W - 0.01, y, z - 0.2)), 0.5, kind="iron")
        m.add(tube([(W, y, z - 0.3), (x, y, z - 0.18)], 0.025, 5), STRAP, grain=0.5, kind="iron")
        m.add(lathe([(0.0, -0.24), (0.035, -0.2), (0.05, -0.06), (0.1, -0.02), (0.105, 0.03), (0.0, 0.03)], 9), BAR, T(TORCH), 0.5, kind="iron")
    # light painted on: a stair down sinks into the dark and warms toward the fire below, a stair up pales
    lit = {i for f, g in zip(m.f, m.g) if g for i in f}
    for i, p in enumerate(m.v):
        r, g, b, a = m.c[i]
        if i in lit:
            continue
        t = max(0.0, min(1.0, p.y / end))
        k = 1.0 - 0.62 * t if way < 0 else 0.75 + 0.85 * t
        tone = (1 + 0.55 * t, 1 + 0.05 * t, 1 - 0.3 * t) if way < 0 else (1 - 0.06 * t, 1.0, 1 + 0.06 * t)
        if i in tread and way < 0:               # each tread pale at its lip and dark at the back, so that they can be told apart
            k *= 1.8 - 1.4 * min(1.0, (p.y - tread[i]) / STEP)
        m.c[i] = [c * k * q for c, q in zip((r, g, b), tone)] + [a * 0.6]
    be.SMOOTH[0] = 2
    m.done()


def top(x):
    """How high the arch is at x, a little inside its stones."""
    return SPRING + math.sqrt(max(0.0, (W + 0.04) ** 2 - x * x))


def portcullis(name, low, lock):
    """An iron grate that fills the arch from height low up: pointed bars behind flat riveted straps."""
    m = Model(name, 0.25, False)
    y = 0.02
    n = 7
    for i in range(n):
        x = (i / (n - 1) * 2 - 1) * (W - 0.13)
        m.add(block(0.075, 0.075, top(x) - low - 0.2, 0.014), BAR, T((x, y, (top(x) + low + 0.2) / 2)), 0.7, kind="iron")
        m.add(lathe([(0.062, 0.24), (0.056, 0.19), (0.0, 0.0)], 4), STRAP, T((x, y, low)) @ RZ(PI / 4), 0.6, kind="iron")
    z = low + 0.42
    while z < SPRING + W - 0.2:
        half = min(W + 0.02, math.sqrt((W + 0.04) ** 2 - max(0.0, z + 0.05 - SPRING) ** 2))
        m.add(block(2 * half, 0.045, 0.115, 0.012), STRAP, T((0, y - 0.055, z)), 0.7, kind="iron")
        for i in range(n):
            x = (i / (n - 1) * 2 - 1) * (W - 0.13)
            if abs(x) < half - 0.03:
                m.add(lathe([(0.034, 0.0), (0.026, 0.022), (0.0, 0.032)], 6), RUST, T((x, y - 0.077, z)) @ RX(PI / 2), 0.4, kind="iron")
        z += 0.56
    if lock:
        for a, b in (((-1.3, 0.75), (1.3, 2.3)), ((-1.3, 2.25), (1.3, 0.8))):       # chains from wall to wall
            a, b = Vector((a[0], y - 0.17, a[1])), Vector((b[0], y - 0.17, b[1]))
            count = 24
            tilt = math.atan2(b.x - a.x, b.z - a.z)
            for i in range(count):
                t = (i + 0.5) / count
                p = a.lerp(b, t) - Vector((0, 0, 0.16 * math.sin(PI * t)))
                m.add(ring_link(0.062, 0.02, 1.5), BAR, T(p) @ RY(tilt) @ RZ(PI / 2 * (i % 2)), 0.5, kind="iron")
        at = Vector((0, y - 0.24, 1.36))
        m.add(block(0.40, 0.16, 0.42, 0.04), RUST, T(at), 0.8, kind="iron")
        m.add(tube([(0.13 * math.cos(PI * i / 8), at.y, at.z + 0.2 + 0.17 * math.sin(PI * i / 8)) for i in range(9)], 0.034, 6), BAR, grain=0.5, kind="iron")
        m.add(block(0.05, 0.02, 0.13, 0), "#0c0a0a", T(at + Vector((0, -0.085, -0.02))), 0)
    m.done()


def slab():
    """The way walled shut, a great carved disc in the middle; its runes are a model of their own, so they can glow."""
    m = Model("door_seal", 0.5)
    y0, y1 = -0.12, 0.2
    z = 0.05
    for i, h in enumerate((0.74, 0.68, 0.71)):
        x = -W - 0.05
        for w in ((0.9, 1.0, 0.64) if i % 2 else (1.3, 1.24)):
            box(m, x + 0.012, x + w - 0.012, y0 + R.uniform(-0.03, 0.03), y1, z + 0.012, z + h - 0.012, pick(SLATE), 0.05)
            x += w
        z += h
    for i in range(5):                           # the head of the arch
        a, b = PI * i / 5 + 0.01, PI * (i + 1) / 5 - 0.01
        r = W + 0.05
        c = [(q * math.cos(t), y, z + q * math.sin(t)) for y in (y0 + R.uniform(-0.03, 0.03), y1) for q, t in ((0.16, a), (r, a), (r, b), (0.16, b))]
        chipped(m, hexa(c, 0.045), pick(SLATE))
    face = T((0, y0 - 0.02, 1.72)) @ RX(PI / 2)
    m.add(lathe([(0.92, -0.1), (0.92, 0.10), (0.87, 0.14), (0.74, 0.14), (0.72, 0.09), (0.62, 0.09), (0.60, 0.13), (0.0, 0.15)], 24), TRIM[1], face, 0.9)
    m.done()
    g = Model("door_runes", 0.1, False)
    g.add(lathe([(0.715, 0.092), (0.70, 0.105), (0.64, 0.105), (0.625, 0.092)], 24), "#ffffff", face, 0, True)
    # the mark on the disc: a flame between two lids
    for s in (-1, 1):
        pts = [(s * 0.0, -0.40), (s * 0.22, -0.20), (s * 0.24, 0.04), (s * 0.08, 0.24), (s * 0.03, 0.46)]
        for (xa, za), (xb, zb) in zip(pts, pts[1:]):
            d = Vector((xb - xa, zb - za))
            q = Vector((-d.y, d.x)).normalized() * 0.026
            c = [(x, z, yy) for yy in (0.13, 0.168) for x, z in ((xa - q.x, za - q.y), (xb - q.x, zb - q.y), (xb + q.x, zb + q.y), (xa + q.x, za + q.y))]
            g.add(hexa(c, 0), "#ffffff", face, 0, True)
    c = [(x, z, yy) for yy in (0.13, 0.168) for x, z in ((0, -0.2), (0.07, -0.06), (0, 0.12), (-0.07, -0.06))]
    g.add(hexa(c, 0), "#ffffff", face, 0, True)
    g.done()


def bones():
    """Bones grown over a sealed stair like ivy."""
    m = Model("door_seal_bones", 0.4)
    for s in (-1, 1):
        for k in range(2):                       # two stems a side, climbing and leaning in
            p = Vector((s * (1.12 - 0.34 * k), -0.30 - 0.05 * k, 0.05))
            lean = R.uniform(0.0, 0.15)
            for _ in range(6 - 2 * k):
                lean += R.uniform(-0.25, 0.33)
                d = Vector((-s * math.sin(lean), R.uniform(-0.12, 0.10), math.cos(lean)))
                q = p + d * R.uniform(0.38, 0.52)
                q.y = min(-0.26, max(-0.46, q.y))
                bone(m, p, q, R.uniform(0.026, 0.034))
                if R.random() < 0.55:            # a shorter one branching off
                    e = q + Vector((s * R.uniform(-0.3, 0.3), -0.05, R.uniform(0.12, 0.28)))
                    bone(m, q, e, 0.02)
                p = q
    for x, z, y in ((-0.95, 0.2, -0.48), (0.7, 0.18, -0.52), (1.08, 0.24, -0.4), (-0.62, 0.16, -0.56)):
        head(m, x, z, y, 2.2, R.uniform(-0.5, 0.5), R.uniform(-0.15, 0.15))
    m.done()


def rocks():
    """The way blocked with boulders and stakes."""
    m = Model("door_seal_rocks", 0.6)
    for x, z, r in ((-0.85, 0.35, 0.62), (0.05, 0.4, 0.66), (0.9, 0.35, 0.6), (-0.45, 1.05, 0.62), (0.5, 1.1, 0.64), (-1.0, 1.4, 0.5),
                    (1.0, 1.5, 0.5), (0.0, 1.8, 0.62), (-0.7, 2.1, 0.56), (0.72, 2.2, 0.56), (0.05, 2.65, 0.58), (-0.6, 2.8, 0.42), (0.62, 2.85, 0.42),
                    (-0.3, 0.12, 0.3), (0.62, 0.1, 0.26)):
        low = z < 0.15
        m.add(stone(r, 2, 0.85, 9), pick(SLATE), T((x, -0.6 if low else 0.1 + R.uniform(-0.08, 0.08), z)) @ RZ(R.uniform(0, 6)) @ RX(R.uniform(0, 6)), 1.0)
    for x, lean in ((-0.95, 0.35), (-0.3, -0.12), (0.4, 0.2), (1.0, -0.3)):
        tilt = T((x, -0.42, 0)) @ RY(lean) @ RX(0.32)
        m.add(rod(0.062, 1.5, 7, 0.05), DARKWOOD, tilt, 0.8, kind="wood")
        m.add(lathe([(0.05, 0), (0.0, 0.26)], 7), "#7f644a", tilt @ T((0, 0, 1.5)), 0.6, kind="wood")
    m.done()


arch()
stair("door_stair_down", -1)
stair("door_stair_up", 1)
portcullis("door_gate_up", 2.42, False)
portcullis("door_gate_down", 0.06, True)
slab()
bones()
rocks()
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    print("%-20s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
