"""The Ember Forge in Fort Aldmere's oldest ward: a ring hearth under a leaning stone hood, four
standing stones that each cradle an ember, and the smith's anvil, bellows and trough.

    pip install bpy            (Blender as a Python module, 5.x)
    python build_forge.py      writes ../../assets/props/ember-forge/ember_forge.glb
                               (--blend also saves the .blend beside this file)

Metres, z up, the front toward -y. Objects: forge and yard (never change), coals (the fire bed),
ember_1 to ember_4 (the crystal and carved lines of each standing stone, lit by the quests).
Brushes and vertex paint come from ../crypt-decor/shapes.py. scripts/ember_forge.gd places it.
"""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "crypt-decor"))
import bpy, bmesh
from mathutils import Vector, noise
from shapes import *

OUT = os.path.join(HERE, "..", "..", "assets", "props", "ember-forge", "ember_forge.glb")
DARK = ["#5d5a54", "#53514c", "#66625a", "#4b4a46"]
MOSS = "#4e5a30"
BRASS = "#8a6a38"
HEARTH = Vector((0, 0.35, 0))
STONES = [(-2.75, -0.1, 0.35), (-1.95, 2.15, 0.2), (1.95, 2.15, -0.2), (2.75, -0.1, -0.35)]   # x, y, turn


def mossy(col, up=0.55, low=0.0):
    """Paint: stone that has gone green where it faces up or stands in the damp."""
    g = lin(MOSS)
    off = Vector((R.uniform(0, 50),) * 3)

    def paint(co, base):
        n = noise.noise(co * 2.6 + off) + 0.35 * noise.noise(co * 9 + off)
        k = max(0.0, min(1.0, (n - 0.12) * 2.6)) * (up if co.z > 0 else low)
        return [b * (1 - k) + m * k for b, m in zip(base, g)]
    return paint


def course(m, rad, z, h, n, deep, a0=0.0, a1=TAU, wear=0.018, soot=0.0, taper=0.0):
    """One ring of worn blocks round the hearth's middle."""
    step = (a1 - a0) / n
    shift = R.uniform(0, 0.5) * step if a1 - a0 > 6 else 0
    for i in range(n):
        a = a0 + shift + (i + 0.5) * step
        w = 2 * rad * math.sin(step / 2) * R.uniform(0.95, 0.985)
        hh = h * R.uniform(0.94, 1.0)
        bm = block(w, deep * R.uniform(0.92, 1.05), hh, 0.035, 0, wear)
        for v in bm.verts:                     # wedge: narrower toward the middle
            v.co.x *= 1 + v.co.y / rad
        col = R.choice(DARK)
        if soot:
            col = "#%02x%02x%02x" % tuple(int(int(col[j:j + 2], 16) * (1 - soot)) for j in (1, 3, 5))
        at = HEARTH + Vector((math.cos(a) * rad, math.sin(a) * rad, z + hh / 2))
        m.add(bm, col, T(at) @ RZ(a - math.pi / 2) @ RX(taper + R.uniform(-0.012, 0.012)) @ RZ(R.uniform(-0.02, 0.02)), 1.0, paint=mossy(col, 0.7 if not soot else 0.2))


def forge():
    m = Model("forge", 0.7)
    # the hearth: three courses and a worn lip, sooty inside
    course(m, 1.22, -0.05, 0.36, 13, 0.44)
    course(m, 1.18, 0.3, 0.32, 12, 0.42)
    course(m, 1.16, 0.61, 0.26, 13, 0.46, soot=0.12)
    m.add(lathe([(0.98, 0.0), (0.98, 0.74), (0.7, 0.66), (0.0, 0.62)], 28, 0.03), "#26221f", T(HEARTH), 0.9)
    # the back wall climbs round the fire and leans in to the flue
    a0, a1 = math.radians(18), math.radians(162)
    z, rad = 0.86, 1.3
    for i in range(6):
        t = i / 5
        course(m, rad, z, 0.36, 7 - (i > 3), 0.46, a0 + 0.1 * t, a1 - 0.1 * t, soot=0.1 + 0.22 * t, taper=0.05 + 0.16 * t)
        z += 0.345
        rad -= 0.035 + 0.05 * t
    # two pillars carry the hood's front
    for s in (-1, 1):
        x, y = s * 1.27, 0.12
        zz = 0.0
        for k, h in enumerate((0.5, 0.46, 0.5, 0.44, 0.48, 0.42)):
            w = 0.52 - 0.02 * k
            col = R.choice(DARK)
            m.add(block(w, w, h * 0.985, 0.045, 0, 0.02), col, T((x + R.uniform(-0.015, 0.015), y + R.uniform(-0.015, 0.015), zz + h / 2)) @ RZ(R.uniform(-0.05, 0.05)), 1.0, paint=mossy(col))
            zz += h
        m.add(block(0.68, 0.7, 0.2, 0.05, 2, 0.015), DARK[2], T((x, y, zz + 0.1)), 1.0, paint=mossy(DARK[2]))
    # an arch of wedge stones between them
    n = 9
    for i in range(n):
        a = math.pi * (i + 0.5) / n
        c, s = math.cos(a), math.sin(a)
        col = R.choice(DARK)
        big = 1.16 if i == n // 2 else 1.0
        bm = block(0.45 * big, 0.62 * big, 0.5 * big, 0.04, 0, 0.015)
        for v in bm.verts:
            v.co.x *= 1 + 0.32 * v.co.z / 0.5
        m.add(bm, col, T((c * 1.16, 0.12, 2.98 + s * 0.8)) @ RY(math.pi / 2 - a), 1.0, paint=mossy(col))
    # the hood: rough shell drawn in to a crooked chimney
    prof = [(1.5, 2.92), (1.52, 3.15), (1.42, 3.55), (1.18, 3.95), (0.9, 4.25), (0.68, 4.5)]
    bm = lathe(prof, 26, 0.07, gap=lambda a, h: h < 3.75 and math.radians(207) < a < math.radians(333))
    for v in bm.verts:                         # flat in front, so that it sits on the arch
        v.co.y *= 0.86 if v.co.y > 0 else 0.5 if v.co.z < 4.1 else 0.7
    m.add(rough(bm, 0.05, 3.2), "#4a4843", T((0, 0.42, 0)), 1.0, paint=mossy("#4a4843", 0.9))
    for lay in range(4):                       # stones set into the hood's skin
        for i in range(11):
            a = TAU * (i + 0.5 * (lay % 2)) / 11 + R.uniform(-0.1, 0.1)
            if lay < 2 and math.radians(200) < a % TAU < math.radians(340):
                continue
            h = 3.2 + lay * 0.33
            r = [1.5, 1.38, 1.14, 0.88][lay]
            col = R.choice(DARK)
            m.add(stone(R.uniform(0.24, 0.32), 2, 0.62, 5), col, T((math.cos(a) * r, 0.42 + math.sin(a) * r * (0.86 if math.sin(a) > 0 else 0.5 if lay < 3 else 0.7), h)) @ RZ(a) @ RY(math.pi / 2 - 0.45 - lay * 0.12), 1.0, paint=mossy(col))
    # its sooty inside, which closes the gap above the back wall
    bm = lathe([(1.24, 2.5), (1.24, 3.2), (1.12, 3.6), (0.85, 4.0), (0.45, 4.4), (0, 4.45)], 20, 0.05, gap=lambda a, h: h < 3.75 and math.radians(207) < a < math.radians(333))
    for v in bm.verts:
        v.co.y *= 0.86 if v.co.y > 0 else 0.42
    bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    m.add(rough(bm, 0.04, 4.0), "#221e1b", T((0, 0.42, 0)), 1.0)
    # and a dark skin inside the back wall, so that no daylight shows between its blocks
    bm = lathe([(1.3, 0.7), (1.28, 1.5), (1.2, 2.2), (1.12, 2.9), (1.1, 3.2)], 20, gap=lambda a, h: math.radians(195) < a < math.radians(345))
    bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
    m.add(bm, "#1c1917", T(HEARTH), 0)
    x, z = 0.0, 4.42
    for i in range(6):                         # the chimney, a little out of true
        x += (0.0, 0.03, 0.05, 0.02, -0.03, -0.02)[i]
        for q in range(6):
            a = TAU * (q + 0.5 * (i % 2)) / 6
            col = R.choice(DARK)
            r = 0.5 - i * 0.02
            m.add(block(0.56 - i * 0.02, 0.3, 0.33, 0.04, 0, 0.02), col, T((x + math.cos(a) * r, 0.42 + math.sin(a) * r, z + 0.165)) @ RZ(a + math.pi / 2), 1.0, paint=mossy(col))
        z += 0.32
    m.add(lathe([(0.5, 0), (0.72, 0.04), (0.74, 0.17), (0.6, 0.22), (0.4, 0.2), (0.36, -0.1), (0.0, -0.1)], 18, 0.06), DARK[1], T((x, 0.42, z)), 1.0, paint=mossy(DARK[1], 0.9))
    m.add(lathe([(0.35, 0), (0.0, 0.01)], 14), "#0c0b0a", T((x, 0.42, z + 0.02)), 0)
    # four iron ribs and a hoop of carved brass round the hearth's lip
    m.add(lathe([(1.4, 0.8), (1.45, 0.8), (1.45, 0.89), (1.4, 0.89), (1.4, 0.8)], 40), IRON, T(HEARTH), 0.25)
    for i in range(14):
        a = TAU * i / 14
        m.add(lathe([(0.045, 0), (0.04, 0.02), (0, 0.035)], 8), BRASS, T(HEARTH + Vector((math.cos(a) * 1.45, math.sin(a) * 1.45, 0.845))) @ RZ(a) @ RY(math.pi / 2), 0.1)
    # chain and pot hook in the arch
    chain(m, (0.55, 0.2, 3.35), 9, IRON, 1.6)
    m.add(tube([(0.55, 0.2, 1.88), (0.55, 0.2, 1.76), (0.6, 0.2, 1.68), (0.67, 0.2, 1.72), (0.68, 0.2, 1.79)], 0.018, 7), IRON, grain=0.2)
    # the standing stones, rough and older than all of it
    for i, (sx, sy, turn) in enumerate(STONES):
        h = (2.0, 2.45, 2.55, 1.9)[i]
        col = DARK[(i + 1) % 4]
        prof = [(0.44, -0.1), (0.46, 0.1), (0.43, h * 0.3), (0.4, h * 0.62), (0.31, h * 0.88), (0.17, h * 0.98), (0.0, h)]
        fine = []
        for (r0, h0), (r1, h1) in zip(prof, prof[1:]):
            fine += [(r0 + (r1 - r0) * k / 3, h0 + (h1 - h0) * k / 3) for k in range(3)]
        bm = lathe(fine + [prof[-1]], 20, 0.26)
        for v in bm.verts:                     # flatter, with a hollow in front for the ember
            v.co.y *= 0.68
            d = math.hypot(v.co.x / 0.2, (v.co.z - h * 0.66) / 0.27)
            if v.co.y < 0 and d < 1.25:
                v.co.y += 0.17 * max(0, 1 - (d / 1.25) ** 2)
        m.add(rough(bm, 0.045, 3.0), col, T((sx, sy, 0)) @ RZ(turn) @ RY((-0.05, 0.03, -0.03, 0.06)[i]), 1.0, paint=mossy(col, 0.9))
        for _ in range(4):
            p = on_floor(0.35)
            m.add(stone(R.uniform(0.1, 0.19), 1, cuts=5), R.choice(DARK), T((sx + p.x * 1.6, sy + p.y * 1.3, 0.03)) @ spin(), 1.0, paint=mossy(DARK[0], 0.9))
        # brass claws that hold the ember
        for s in (-1, 1):
            m.add(tube([Vector((s * 0.17, -0.2, h * 0.66 - 0.18)), Vector((s * 0.15, -0.3, h * 0.66 - 0.1)), Vector((s * 0.09, -0.32, h * 0.66 + 0.02))], [0.026, 0.022, 0.008], 7), BRASS, T((sx, sy, 0)) @ RZ(turn), 0.15)
    m.done()


def yard():
    m = Model("yard", 0.4)
    # the anvil on its stump
    at = T((0.55, -1.75, 0)) @ RZ(0.35)
    bark = lathe([(0.36, 0), (0.33, 0.1), (0.31, 0.45), (0.32, 0.52), (0.29, 0.54), (0, 0.54)], 20, 0.12)
    m.add(bark, "#4a3a2b", at, 0.3)
    m.add(lathe([(0.335, 0.4), (0.35, 0.41), (0.35, 0.46), (0.335, 0.47), (0.335, 0.4)], 20, 0.12), IRON, at, 0.2)
    A = "#4a4c50"
    m.add(block(0.4, 0.26, 0.09, 0.03, 1), A, at @ T((0, 0, 0.585)), 0.2)
    m.add(block(0.2, 0.15, 0.16, 0.05, 1), A, at @ T((0, 0, 0.69)), 0.2)
    m.add(block(0.5, 0.18, 0.13, 0.02, 1), "#6d7076", at @ T((-0.03, 0, 0.82)), 0.15)
    m.add(tube([(0.2, 0, 0.83), (0.33, 0, 0.84), (0.44, 0, 0.855), (0.53, 0, 0.875)], [0.075, 0.06, 0.035, 0.008], 10), "#6d7076", at, 0.15)
    # hammer resting on it
    m.add(rod(0.018, 0.42, 8), WOOD, at @ T((-0.2, -0.02, 0.92)) @ RZ(0.6) @ RY(math.pi / 2), 0.2)
    m.add(block(0.09, 0.18, 0.08, 0.015), IRON, at @ T((-0.2, -0.02, 0.925)) @ RZ(0.6), 0.2)
    # quench trough of hollowed stone
    tr = T((2.0, -1.55, 0)) @ RZ(-0.5)
    for s in (-1, 1):
        m.add(block(1.25, 0.14, 0.52, 0.045, 2, 0.015), DARK[0], tr @ T((0, s * 0.27, 0.26)), 1.0, paint=mossy(DARK[0], 0.8))
        m.add(block(0.14, 0.46, 0.5, 0.045, 2, 0.015), DARK[1], tr @ T((s * 0.56, 0, 0.25)), 1.0, paint=mossy(DARK[1], 0.8))
    m.add(block(1.06, 0.46, 0.3, 0), "#1d2b2e", tr @ T((0, 0, 0.27)), 0)
    # bellows on a frame, nozzle into the hearth
    be = T((-1.9, 0.3, 0.72)) @ RZ(0.05) @ RY(0.06)
    folds = []
    for k in range(9):
        folds.append((0.4 - 0.05 * (k % 2), -0.17 + k * 0.0425))
    bm = lathe(folds, 22)
    for v in bm.verts:
        t = max(0.0, (v.co.x + 0.4) / 0.8)
        v.co.y *= 0.95 * (1 - 0.72 * t ** 1.5)
        v.co.z *= 1 - 0.55 * t
    m.add(bm, "#4d2f22", be, 0.25)
    for s in (-1, 1):
        bm = lathe([(0.43, 0), (0.43, 0.035), (0, 0.035)], 22)
        for v in bm.verts:
            t = max(0.0, (v.co.x + 0.43) / 0.86)
            v.co.y *= 0.95 * (1 - 0.72 * t ** 1.5)
        m.add(bm, WOOD, be @ T((0, 0, s * 0.145 - 0.017)) @ RY(s * 0.13), 0.35)
    m.add(tube([(0.36, 0, 0), (0.55, 0, 0), (0.72, 0.0, -0.02)], [0.075, 0.05, 0.035], 10), IRON, be, 0.2)
    m.add(rod(0.025, 0.6, 8), WOOD, be @ T((-0.38, 0, 0.17)) @ RY(-1.25), 0.3)
    for x in (-0.28, 0.28):
        for y in (-0.24, 0.24):
            m.add(block(0.09, 0.09, 0.62, 0.015, 0), DARKWOOD, T((-1.9 + x, 0.3 + y, 0.3)), 0.35)
        m.add(block(0.08, 0.62, 0.07, 0.015), DARKWOOD, T((-1.9 + x, 0.3, 0.5)), 0.35)
    # a rack of long tongs and irons
    for x in (-2.75, -2.05):
        m.add(block(0.09, 0.09, 1.35, 0.02), DARKWOOD, T((x, -1.55, 0.67)) @ RZ(0.3), 0.35)
    m.add(block(0.95, 0.07, 0.08, 0.015), WOOD, T((-2.4, -1.55, 1.2)), 0.35)
    m.add(block(0.95, 0.07, 0.08, 0.015), WOOD, T((-2.4, -1.55, 0.5)), 0.35)
    for i, x in enumerate((-2.62, -2.45, -2.28, -2.14)):
        L = (1.05, 0.95, 1.1, 0.85)[i]
        m.add(tube([(x, -1.62, 1.28), (x + 0.01, -1.63, 1.28 - L * 0.5), (x - 0.01, -1.62, 1.3 - L)], 0.015, 6), IRON, grain=0.2)
        if i % 2 == 0:
            m.add(ring_link(0.05, 0.012, 1.6), IRON, T((x, -1.62, 1.3)), 0.2)
        else:
            m.add(block(0.16, 0.05, 0.07, 0.012), IRON, T((x, -1.62, 1.3 - L)), 0.2)
    # rubble and flags that have sunk at the edges
    for a in (0.7, 1.4, 2.0, 2.6, 5.7, 3.5):
        p = Vector((math.cos(a) * 3.2, math.sin(a) * 2.6 + 0.2, 0))
        m.add(stone(R.uniform(0.12, 0.24), 2, 0.6), R.choice(DARK), T(p + Vector((0, 0, 0.04))) @ spin(), 1.0, paint=mossy(DARK[0], 1.0))
    m.done()


def coals():
    """The fire bed. Bright paint only: the game gives it the color of the forge's stage."""
    m = Model("coals", 0.25, False)
    m.add(lathe([(0.96, 0.7), (0.8, 0.74), (0.5, 0.8), (0.0, 0.84)], 26, 0.05), "#5a5a5a", T(HEARTH), 0, True)
    for i in range(46):
        p = on_floor(0.86)
        r = R.uniform(0.06, 0.13)
        z = 0.72 + 0.1 * (1 - (p.length / 0.95) ** 2)
        g = R.choice(["#ffffff", "#b0b0b0", "#707070", "#383838", "#202020"])
        m.add(stone(r, 1, 0.8, 5), g, T(HEARTH + p + Vector((0, 0, z + r * 0.3))) @ spin(), 0, True)
    m.done()


def embers():
    for i, (sx, sy, turn) in enumerate(STONES):
        h = (2.0, 2.45, 2.55, 1.9)[i] * 0.66
        m = Model("ember_%d" % (i + 1), 0.2, False)
        at = T((sx, sy, 0)) @ RZ(turn)
        for k in range(3):
            H, r = ((0.3, 0.085), (0.2, 0.055), (0.17, 0.05))[k]
            bm = lathe([(0, -H * 0.5), (r * 0.8, -H * 0.2), (r, H * 0.1), (0, H * 0.5)], 6, 0.2)
            m.add(bm, ("#ffffff", "#c8c8c8", "#a8a8a8")[k], at @ T(((0, 0.06, -0.06)[k], -0.24 + 0.03 * k, h + (0, -0.04, -0.05)[k])) @ RY((0.08, 0.5, -0.5)[k]), 0, True)
        m.done()


forge(); yard(); coals(); embers()
os.makedirs(os.path.dirname(OUT), exist_ok=True)
if "--blend" in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(HERE, "ember_forge.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=False, export_animations=False, export_yup=True)
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    print("%-10s %6d tris  %.2f x %.2f x %.2f m" % ((o.name, len(o.data.loop_triangles)) + tuple(o.dimensions)))
