"""Models that dress the crypt floors: rubble, bones, urns, coffins, gaol straw and irons, cave
flowstone and mushrooms, vault basalt and embers. furnishings.py adds graves, furniture and gaol irons. Everything is made here from scratch.

    pip install bpy            (Blender as a Python module, 5.x)
    python build_decor.py      writes ../../assets/crypt/decor/crypt_decor.glb
    python paint_decor.py      writes the painted surfaces beside it (only when those change)

One object per model, standing on z = 0 in metres (hanging ones start at z = 0 and go down).
Vertex colour rgb is the paint with shade and worn edges baked in, alpha how strongly the painted surface
shows. The first UV map lays each piece on its surface, the second says which one (shapes.py KINDS); the game
puts them together in assets/shaders/crypt_props.gdshader. Faces with the "glow" material shine.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from shapes import *
import furnishings

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "crypt", "decor", "crypt_decor.glb")


# ---------------- the list ----------------
def build():
    for k, (n, rad, big) in {"a": (6, 0.55, 0.3), "b": (8, 0.75, 0.26), "c": (4, 0.4, 0.36)}.items():
        rubble(Model("rubble_" + k), n, rad, big, STONE).done()
    for k in "ab":
        m = Model("pebbles_" + k, 0.2)
        for _ in range(16):
            r = R.uniform(0.025, 0.08)
            m.add(stone(r, 1, 0.6, 4), R.choice(STONE), T(on_floor(0.85, r * 0.25)) @ spin(), 1.0)
        m.done()
    for k in "ab":
        m = Model("slabs_" + k, 0.35)
        for i in range(4):
            a = TAU * i / 4 + R.uniform(-0.3, 0.3)
            flag(m, R.uniform(0.3, 0.42), R.uniform(0.24, 0.34), R.choice(STONE), T((math.cos(a) * 0.45, math.sin(a) * 0.45, -0.035 + 0.02 * i)) @ RZ(a) @ RX(R.uniform(-0.14, 0.14)) @ RY(R.uniform(-0.14, 0.14)))
        for _ in range(7):
            r = R.uniform(0.03, 0.07)
            m.add(stone(r, 1, cuts=4), R.choice(STONE), T(on_floor(0.8, r * 0.3)) @ spin(), 1.0)
        m.done()

    # bones
    skull(Model("skull", 0.12), T((0, 0, 0.082)) @ RZ(-0.3) @ RX(-0.12), tris=700).done()
    for k in "ab":
        m = Model("bones_" + k, 0.2)
        for _ in range(7):
            p = on_floor(0.5, 0.035)
            a, L = R.uniform(0, TAU), R.uniform(0.2, 0.42)
            bone(m, p, p + Vector((math.cos(a) * L, math.sin(a) * L, R.uniform(0, 0.03))), R.uniform(0.014, 0.024), R.choice([BONE, "#a88f62", "#dccba4"]))
        skull(m, T((0.12, -0.2, 0.075)) @ RZ(R.uniform(0, 6)) @ RX(0.35))
        if k == "b":
            ribs(m, T((-0.25, 0.1, 0.0)) @ RZ(1.1), 5)
        m.done()
    m = Model("bone_heap", 0.4)
    mound(m, 0.72, 0.3, "#5d5344")
    for i in range(34):
        p = on_floor(0.68)
        z = 0.3 * (1 - (p.length / 0.72) ** 2) ** 1.6 + 0.02
        a, L = R.uniform(0, TAU), R.uniform(0.2, 0.42)
        bone(m, p + Vector((0, 0, z)), p + Vector((math.cos(a) * L, math.sin(a) * L, max(0.03, z + R.uniform(-0.14, 0.1)))), R.uniform(0.014, 0.025), R.choice([BONE, "#a88f62", "#dccba4"]))
    for i in range(6):
        p = on_floor(0.5)
        z = 0.3 * (1 - (p.length / 0.72) ** 2) ** 1.6 + 0.085
        skull(m, T((p.x, p.y, z)) @ RZ(R.uniform(0, 6)) @ RX(R.uniform(-0.5, 0.4)), tris=300)
    m.done()
    m = Model("remains", 0.25)                  # someone who sat down here and never got up
    ribs(m, T((0, -0.1, 0.03)), 7)
    skull(m, T((0.05, 0.69, 0.08)) @ RZ(2.6) @ RX(0.2))
    m.add(rough(block(0.24, 0.13, 0.09, 0.035, 2), 0.02, 8), BONE, T((0, -0.18, 0.05)), 0.35)
    for s in (-1, 1):
        bone(m, (s * 0.17, 0.4, 0.05), (s * 0.34, 0.14, 0.035), 0.02)
        bone(m, (s * 0.35, 0.12, 0.03), (s * 0.2 + 0.1, -0.1, 0.05), 0.015)
        bone(m, (s * 0.1, -0.22, 0.05), (s * 0.2, -0.62, 0.05), 0.026)
        bone(m, (s * 0.2, -0.65, 0.05), (s * 0.13 - 0.05, -1.02, 0.03), 0.02)
        for i in range(4):
            bone(m, (s * 0.12 + i * 0.02 - 0.08, -1.06, 0.02), (s * 0.12 + i * 0.03 - 0.09, -1.14, 0.02), 0.008)
    m.done()

    # light and grave goods
    for k, n in (("a", 5), ("b", 9)):
        m = Model("candles_" + k, 0.2)
        mound(m, 0.17 if k == "a" else 0.26, 0.025, "#c9b98e", 0.05, 14)
        for i in range(n):
            candle(m, on_floor(0.13 if k == "a" else 0.22, 0.004), R.uniform(0.06, 0.3), R.uniform(0.022, 0.036))
        m.done()
    urn("urn_a", "a", "#a8683f", "#d3b27a").done()
    urn("urn_b", "b", "#7c7466", "#4a5f66").done()
    urn("urn_c", "c", "#b58a5a", "#6b3324").done()
    m = Model("urn_broken", 0.3)
    cut = lambda a, z: z > 0.26 + 0.13 * math.sin(a * 2 + 1) + 0.05 * math.sin(a * 5)
    m.add(lathe([(0.13, 0), (0.15, 0.03), (0.2, 0.12), (0.235, 0.21), (0.26, 0.31), (0.24, 0.42), (0.22, 0.42), (0.235, 0.31), (0.21, 0.21), (0.17, 0.12), (0, 0.05)], 18, 0.02, cut), "#a8683f", grain=0.5)
    m.add(lathe([(0.15, 0), (0, 0.005)], 12), "#5a4a38", T((0, 0, 0.06)), 0.8)
    for _ in range(9):
        L = R.uniform(0.05, 0.12)
        m.add(block(L, L * 0.75, 0.016, 0.005), R.choice(["#a8683f", "#8f5a36"]), T(on_floor(0.5, 0.012)) @ spin(), 0.5)
    m.done()
    m = Model("sarcophagus", 0.6, moss=0.16)
    cof_body(m); cof_lid(m, T((0, 0, 0.72)))
    m.done()
    m = Model("sarcophagus_open", 0.6, moss=0.16)
    cof_body(m, hollow=True)
    cof_lid(m, T((0.42, 0.1, 0.72)) @ RZ(0.13) @ T((0.1, 0, 0)) @ RY(0.42))
    ribs(m, T((-0.1, 0.0, 0.22)), 6)             # who lay in it, and one arm over the side
    skull(m, T((-0.12, 0.68, 0.3)) @ RZ(2.7) @ RX(-0.5))
    bone(m, (-0.24, 0.35, 0.34), (-0.4, 0.2, 0.73), 0.018)
    bone(m, (-0.41, 0.18, 0.75), (-0.53, 0.02, 0.6), 0.015)
    for s in (-1, 1):
        bone(m, (-0.1 + s * 0.09, -0.1, 0.24), (-0.1 + s * 0.12, -0.5, 0.24), 0.023)
    m.done()
    m = Model("stele", 0.5, moss=0.3)                     # a leaning grave stone with a cut spiral
    bm = block(0.62, 0.2, 1.55, 0.05, 5, 0.035)
    for v in bm.verts:
        if v.co.z > 0.35:
            v.co.x *= 1 - 0.55 * (v.co.z - 0.35) ** 2 * 1.4
    lean = T((0, 0, 0.74)) @ RY(0.07) @ RX(-0.06)
    m.add(bm, "#8a8276", lean, 1.0)
    pts = [(0.035 + 0.016 * i) * Vector((math.cos(i * 0.62), 0, math.sin(i * 0.62))) + Vector((0, -0.115, 0.3)) for i in (k * 0.4 for k in range(40))]
    m.add(tube(pts, 0.012, 5), "#c3b9a4", lean, 0.6)
    for i in range(5):
        m.add(block(0.3 - 0.04 * (i % 2), 0.03, 0.024, 0.008), "#57514a", lean @ T((0, -0.105, 0.0 - i * 0.1)), 0.6)
    mound(m, 0.5, 0.09, "#6a5f50")
    m.done()
    m = Model("grave_goods", 0.4)               # a round shield and a notched sword against the wall
    sh = T((0, 0.05, 0.37)) @ RX(math.radians(72))
    m.add(lathe([(0.38, 0), (0.385, 0.02), (0.3, 0.05), (0.14, 0.075), (0, 0.08)], 22), "#7b2f20", sh, 0.4)
    m.add(lathe([(0.365, 0.01), (0.4, 0.0), (0.4, 0.035), (0.36, 0.045)], 22), "#9c7c42", sh, 0.3)
    m.add(lathe([(0.1, 0.07), (0.085, 0.12), (0.04, 0.15), (0, 0.155)], 14), "#9c7c42", sh, 0.3)
    for i in range(4):
        m.add(block(0.05, 0.3, 0.012, 0.005), "#9c7c42", sh @ RZ(i * TAU / 4) @ T((0, 0.22, 0.062)) @ RX(-0.13), 0.3)
    sw = T((0.42, 0.0, 0.02)) @ RX(math.radians(-15)) @ RY(-0.12)
    m.add(block(0.055, 0.014, 0.85, 0.006), "#9a9a98", sw @ T((0, 0, 0.42)), 0.4)
    m.add(block(0.22, 0.035, 0.035, 0.01), "#9c7c42", sw @ T((0, 0, 0.86)), 0.3)
    m.add(rod(0.017, 0.16, 7), "#3e2a1c", sw @ T((0, 0, 0.87)), 0.3)
    m.add(lathe([(0, 0), (0.032, 0.025), (0, 0.055)], 8), "#9c7c42", sw @ T((0, 0, 1.02)), 0.3)
    for _ in range(14):
        m.add(lathe([(0.017, 0), (0.017, 0.006), (0, 0.006)], 8), "#c79a3e", T(on_floor(0.42, 0.006)) @ RX(R.uniform(-0.3, 0.3)), 0.1)
    m.done()
    m = Model("candelabra", 0.3)
    m.add(lathe([(0.2, 0), (0.17, 0.03), (0.05, 0.06), (0.022, 0.12), (0.022, 0.55), (0.04, 0.6), (0.022, 0.65), (0.02, 1.25), (0.05, 1.28), (0, 1.29)], 12), IRON, grain=0.25)
    for i in range(3):
        a = TAU * i / 3
        d = Vector((math.cos(a), math.sin(a), 0))
        m.add(tube([Vector((0, 0, 1.0)), d * 0.14 + Vector((0, 0, 0.98)), d * 0.25 + Vector((0, 0, 1.06)), d * 0.25 + Vector((0, 0, 1.16))], 0.014, 6), IRON, grain=0.25)
        m.add(lathe([(0.02, 0), (0.065, 0.02), (0.06, 0.035), (0, 0.02)], 10), IRON, T(d * 0.25 + Vector((0, 0, 1.14))), 0.25)
        candle(m, d * 0.25 + Vector((0, 0, 1.16)), 0.16, 0.024)
    candle(m, (0, 0, 1.28), 0.2, 0.026)
    m.done()
    for k in "ab":                              # roots through the roof
        m = Model("roots_" + k, 0.2, False)
        for _ in range(7):
            p = on_floor(0.35)
            L = R.uniform(0.7, 2.0)
            pts, q = [], Vector((p.x, p.y, 0.15))
            for i in range(8):
                pts.append(q.copy())
                q += Vector((R.uniform(-0.1, 0.1), R.uniform(-0.1, 0.1), -L / 7))
            r = R.uniform(0.02, 0.045)
            m.add(tube(pts, [r * (1 - i / 8.5) + 0.004 for i in range(8)], 5), R.choice(["#5a4633", "#4a3929", "#6a5640"]), grain=0.4)
        m.done()

    # the gaol
    m = Model("straw_a", 0.12); straw(m, 95, 0.8, 0.05); m.done()
    m = Model("straw_b", 0.15); straw(m, 120, 0.6, 0.16); m.done()
    m = Model("bucket", 0.3)
    m.add(lathe([(0.12, 0), (0.165, 0.27), (0.145, 0.27), (0.11, 0.05), (0, 0.05)], 18), WOOD, grain=0.9, along=2)
    for z, r in ((0.05, 0.127), (0.21, 0.154)):
        m.add(lathe([(r, z - 0.014), (r + 0.01, z - 0.014), (r + 0.014, z + 0.014), (r + 0.004, z + 0.014), (r, z - 0.014)], 18), IRON, grain=0.8)
    m.add(tube([(-0.16, 0, 0.25), (-0.17, 0.08, 0.2), (0, 0.19, 0.16), (0.17, 0.08, 0.2), (0.16, 0, 0.25)], 0.008, 5), IRON, grain=0.2)
    m.done()
    m = Model("ball_chain", 0.25)
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=3, radius=0.14)
    m.add(rough(bm, 0.006, 9), IRON, T((0, 0, 0.135)), 0.4)
    q = Vector((0.13, 0, 0.09))
    for i in range(11):
        a = 0.5 * math.sin(i * 0.8)
        m.add(ring_link(0.035, 0.009), RUST if i % 3 else IRON, T(q) @ RZ(a) @ RY(math.pi / 2) @ RZ((i % 2) * 1.4), 0.3)
        q += Vector((math.cos(a) * 0.082, math.sin(a) * 0.082, 0)); q.z = max(0.02, q.z - 0.05)
    m.add(lathe([(0.06, -0.025), (0.072, -0.025), (0.072, 0.025), (0.06, 0.025), (0.06, -0.025)], 14), RUST, T(q + Vector((0.05, 0, 0.012))), 0.3)
    m.done()
    m = Model("cot", 0.35)                      # a plank bed with a rotten blanket
    for x in (-0.36, 0.36):
        for y in (-0.85, 0.85):
            m.add(block(0.08, 0.08, 0.34, 0.012), DARKWOOD, T((x, y, 0.17)), 0.5)
        m.add(block(0.07, 1.8, 0.08, 0.012), DARKWOOD, T((x, 0, 0.3)), 0.5)
    for i in range(7):
        if i != 4:
            m.add(block(0.8, 0.2, 0.03, 0.007), R.choice([WOOD, "#7a5c3c"]), T((0, (i - 3) * 0.245, 0.35)) @ RZ(R.uniform(-0.04, 0.04)), 0.5)
    bm = block(0.72, 1.0, 0.05, 0.02, 7)
    for v in bm.verts:
        v.co.z += 0.05 * noise.noise(Vector((v.co.x * 4, v.co.y * 4, 0))) - (0.17 if abs(v.co.x) > 0.34 else 0)
        v.co.x *= 1.2
    m.add(bm, "#6d6650", T((0, -0.35, 0.42)), 0.35)
    m.done()
    m = Model("chains_hang", 0.15, False)
    for i in range(4):
        n = R.randint(9, 20)
        p = on_floor(0.4, 0.05)
        chain(m, p, n, R.choice([IRON, RUST]))
        if i < 2:
            z = p.z - n * 0.105 - 0.02
            m.add(tube([(p.x, p.y, z), (p.x, p.y, z - 0.09), (p.x + 0.06, p.y, z - 0.17), (p.x + 0.12, p.y, z - 0.12), (p.x + 0.125, p.y, z - 0.05)], [0.013, 0.013, 0.013, 0.01, 0.003], 6), IRON, grain=0.3)
    m.done()
    m = Model("drain", 0.12)
    m.add(lathe([(0.52, 0), (0.52, 0.03), (0.49, 0.045), (0.4, 0.045), (0.385, 0.012), (0, 0.012)], 24), "#5b584f", grain=0.9, paint=lambda co, b: [c * (0.12 if co.length < 0.39 else 1) for c in b])
    for i in range(6):
        x = (i - 2.5) * 0.125
        m.add(block(0.032, 2 * math.sqrt(0.4 ** 2 - x * x), 0.02, 0.005), RUST, T((x, 0, 0.035)), 0.4)
    m.done()
    m = Model("moss", 0.1)
    for i in range(9):
        p = on_floor(0.55)
        r = R.uniform(0.1, 0.3)
        m.add(rough(lathe([(r, 0), (r * 0.85, 0.012), (r * 0.5, 0.026), (0, 0.03)], 13, 0.7), 0.012, 14), R.choice(["#2c3620", "#262f1c", "#343a22"]), T(p), 0.5, vary=0.2)
    m.done()
    m = Model("barrel", 0.4); barrel(m, Matrix()); m.done()
    m = Model("barrel_broken", 0.4)
    barrel(m, T((0, -0.4, 0.4)) @ RX(-math.pi / 2), True)
    for _ in range(5):
        m.add(block(0.1, R.uniform(0.3, 0.75), 0.025, 0.007), R.choice([WOOD, "#5e4735"]), T(on_floor(0.7, 0.02)) @ RZ(R.uniform(0, 6)), 0.5)
    m.done()
    m = Model("crate", 0.4); crate(m, Matrix()); m.done()
    m = Model("crates", 0.45)
    crate(m, T((-0.36, 0, 0)) @ RZ(0.1)); crate(m, T((0.4, 0.05, 0)) @ RZ(-0.2), 0.62); crate(m, T((-0.05, 0.02, 0.7)) @ RZ(0.5), 0.5)
    m.done()
    m = Model("sacks", 0.4)
    for p, sc in (((-0.3, 0, 0), 1), ((0.28, 0.06, 0), 0.92), ((0, -0.02, 0.33), 0.85)):
        bm = lathe(curve([(0.12, 0), (0.24, 0.03), (0.29, 0.14), (0.26, 0.28), (0.15, 0.38), (0.06, 0.43), (0.11, 0.5), (0, 0.46)], 0.065), 20, 0.2)
        tie = R.uniform(0, 6)
        for v in bm.verts:                      # gathered into folds at the neck
            k = max(0, min(1, (v.co.z - 0.2) / 0.2))
            f = 1 + 0.13 * k * math.sin(math.atan2(v.co.y, v.co.x) * 7 + tie)
            v.co.x *= f; v.co.y *= f
        lean = T(p) @ RX(R.uniform(-0.25, 0.25)) @ S(sc)
        m.add(bm, R.choice(["#96794a", "#84683e"]), lean, 0.9, along=2)
        m.add(lathe([(0.062, 0.415), (0.078, 0.425), (0.078, 0.44), (0.062, 0.45)], 12), "#5a3420", lean, 0.6)
    m.done()

    # the caves
    for k, n, h in (("a", 4, 1.5), ("b", 6, 0.95), ("c", 3, 2.3)):
        m = Model("flowstone_" + k, 0.6)
        mound(m, 0.62, 0.12, "#7a6d5b")
        for i in range(n):
            p = on_floor(0.42) if i else Vector((0, 0, 0))
            drip(m, p, h * (1 if i == 0 else R.uniform(0.25, 0.6)), 0.3 if i == 0 else R.uniform(0.12, 0.2))
        m.done()
    for k, n, h in (("a", 6, 1.6), ("b", 9, 0.9)):
        m = Model("stalactites_" + k, 0.5, False)
        for i in range(n):
            p = on_floor(0.55, 0.15)
            drip(m, p, h * R.uniform(0.35, 1), R.uniform(0.09, 0.2), down=True)
        m.done()
    CAVE = ["#7f7464", "#6e6456", "#8b7f6c"]
    for k, r, fl in (("a", 0.62, 0.8), ("b", 0.8, 0.6), ("c", 0.45, 1.1)):
        m = Model("boulder_" + k, 0.5)
        m.add(stone(r, 3, fl, 9), CAVE[0], T((0, 0, r * fl * 0.42)), 1.0)
        for _ in range(5):
            q = R.uniform(0.06, 0.17)
            a = R.uniform(0, TAU)
            m.add(stone(q, 1), R.choice(CAVE), T((math.cos(a) * r * 1.05, math.sin(a) * r * 1.05, q * 0.3)) @ spin(), 1.0)
        m.done()
    for k, n in (("a", 5), ("b", 8)):
        m = Model("shrooms_" + k, 0.25)
        for i in range(n):
            h = R.uniform(0.35, 0.62) if i < 2 else R.uniform(0.08, 0.3)
            shroom(m, on_floor(0.38), h, h * R.uniform(0.32, 0.45) + 0.03, R.choice(["#1f7f8a", "#2a6f8f", "#1c8a78"]))
        m.done()
    m = Model("crystals", 0.4)
    for i in range(9):
        a, d = R.uniform(0, TAU), R.uniform(0, 0.28)
        shard(m, (math.cos(a) * d, math.sin(a) * d, -0.03), R.uniform(0.2, 0.75) * (1 - d), R.uniform(0.05, 0.1), R.uniform(0.05, 0.75), R.choice(["#58b7c9", "#3f9ab8"]), i % 3 == 0)
    rubble(m, 4, 0.4, 0.14, CAVE, 4)
    m.done()
    m = Model("minecart", 0.5)
    for s in (-1, 1):
        m.add(block(1.15, 0.05, 0.5, 0.01), WOOD, T((0, s * 0.38, 0.62)) @ RX(-s * 0.16), 0.5)
        m.add(block(0.05, 0.74, 0.5, 0.01), "#5e4735", T((s * 0.56, 0, 0.62)) @ RY(s * 0.1), 0.5)
        m.add(block(1.3, 0.06, 0.08, 0.012), IRON, T((0, s * 0.26, 0.33)), 0.4)
        for z in (0.45, 0.82):
            m.add(block(1.2, 0.025, 0.055, 0.008), RUST, T((0, s * (0.37 + (z - 0.45) * 0.17), z)) @ RX(-s * 0.16), 0.4)
        for x in (-0.38, 0.38):
            m.add(lathe([(0.17, -0.03), (0.17, 0.02), (0.2, 0.025), (0.2, 0.045), (0.05, 0.05), (0, 0.05)], 16), RUST, T((x, s * 0.34, 0.2)) @ RX(s * -math.pi / 2), 0.4)
    m.add(block(1.1, 0.7, 0.05, 0.01), DARKWOOD, T((0, 0, 0.4)), 0.5)
    for _ in range(15):
        p = Vector((R.uniform(-0.42, 0.42), R.uniform(-0.26, 0.26), R.uniform(0.7, 0.86)))
        m.add(stone(R.uniform(0.1, 0.17), 1), R.choice(CAVE + ["#8a5a34"]), T(p) @ spin(), 1.0)
    m.done()
    m = Model("rails", 0.2)
    for i in range(4):
        m.add(block(0.95, 0.16, 0.06, 0.012, 1, 0.012), DARKWOOD, T((0, (i - 1.5) * 0.5, 0.02)) @ RZ(R.uniform(-0.07, 0.07)), 0.5)
    for s in (-1, 1):
        m.add(block(0.045, 2.0, 0.055, 0.008), RUST, T((s * 0.34, 0, 0.075)), 0.4)
    m.done()
    m = Model("barricade", 0.4)
    for i in range(5):
        x = (i - 2) * 0.3
        a, b = Vector((x, -0.3, 0)), Vector((x + R.uniform(-0.08, 0.08), 0.42, 1.05))
        L = (b - a).length
        m.add(lathe([(0.05, 0), (0.055, L * 0.5), (0.045, L * 0.82), (0, L)], 7, 0.1), R.choice([WOOD, DARKWOOD]), between(a, b), 0.5)
    m.add(lathe([(0.05, 0), (0.045, 1.6)], 7, 0.1), DARKWOOD, between((-0.8, 0.02, 0.46), (0.8, 0.02, 0.5)), 0.5)
    for i in range(5):
        m.add(lathe([(0.075, -0.04), (0.08, 0.04)], 8), "#96794a", T(((i - 2) * 0.3, 0.02, 0.48)) @ RX(-0.6), 0.3)
    skull(m, T((0.6, 0.42, 1.12)) @ RZ(math.pi))
    m.done()

    m = Model("tent", 0.7)                      # goblin hides thrown over a ridge pole, open at the front
    L, W, H, nu, nv = 2.7, 1.35, 1.85, 12, 9
    for side in (-1, 1):
        bm = bmesh.new(); g = []
        for i in range(nu + 1):
            u = i / nu; row = []
            for j in range(nv + 1):
                v = j / nv
                sag = 0.16 * math.sin(math.pi * u) * (1 - v) + 0.17 * math.sin(math.pi * v)
                x = side * (W * v ** 0.92 - sag * 0.55 * v)
                z = H * (1 - v) - sag * (1 - v * 0.6) + 0.05 * noise.noise(Vector((u * 5, v * 4, side * 3)))
                y = (u - 0.5) * L * (1 + 0.1 * v) + 0.1 * v * noise.noise(Vector((u * 9, side * 7, 1)))
                row.append(bm.verts.new((x, y, max(0.0, z) + (0.05 * abs(noise.noise(Vector((u * 11, side, 5)))) if j == nv else 0))))
            g.append(row)
        for i in range(nu):
            for j in range(nv):
                bm.faces.new((g[i][j], g[i + 1][j], g[i + 1][j + 1], g[i][j + 1]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        ret = bmesh.ops.solidify(bm, geom=bm.faces[:], thickness=0.035)

        def hide(co, base, side=side):
            k = noise.cell(Vector((math.floor(co.y * 1.15 + 9), math.floor(co.z * 1.5 + side * 5), 2)))
            seam = min(abs((co.y * 1.15) % 1 - 0.5), abs((co.z * 1.5) % 1 - 0.5))
            return [c * (0.78 + 0.5 * k) * (0.62 if seam > 0.47 else 1) for c in base]
        m.add(bm, "#7d6040", grain=0.35, paint=hide)
    bm = bmesh.new()                            # the back, closed off in shadow
    bm.faces.new([bm.verts.new(p) for p in ((-0.85, L * 0.46, 0), (0.85, L * 0.46, 0), (0.0, L * 0.46, H - 0.6))])
    m.add(bm, "#1d1510", grain=0)
    m.add(lathe([(0.045, 0), (0.04, 3.5)], 7, 0.1), DARKWOOD, between((0, -1.75, H + 0.02), (0, 1.7, H + 0.0)), 0.5)
    for y in (-1.33, 1.3):
        for s in (-1, 1):
            m.add(lathe([(0.045, 0), (0.035, 2.35)], 7, 0.1), DARKWOOD, between((s * 0.75, y, 0), (-s * 0.12, y, 2.2)), 0.5)
    skull(m, T((0, -1.8, H + 0.12)))
    for s in (-1, 1):
        m.add(tube([(s * 0.3, -1.42, 1.35), (s * 0.31, -1.44, 1.1), (s * 0.3, -1.43, 0.95)], [0.035, 0.06, 0.02], 6), "#7b2f20", grain=0.3)
    m.done()

    # the vault
    for k, n, h in (("a", 9, 1.5), ("b", 7, 0.7), ("c", 14, 2.4)):
        m = Model("basalt_" + k, 0.5); basalt(m, n, 0.42 if k != "c" else 0.62, h); m.done()
    for k in "ab":
        m = Model("obsidian_" + k, 0.35)
        for i in range(7):
            a, d = TAU * i / 7, R.uniform(0.05, 0.3)
            shard(m, (math.cos(a) * d, math.sin(a) * d, -0.03), R.uniform(0.25, 0.85), R.uniform(0.07, 0.14), R.uniform(0.1, 0.6), R.choice(["#1e1a20", "#2a2228"]))
        m.done()
    m = Model("ember_rocks", 0.35)
    VAULT = ["#3a3533", "#2e2a29", "#46403d"]
    mound(m, 0.5, 0.06, "#ff5a1a", 0)
    m.g = [True] * len(m.g)
    rubble(m, 9, 0.5, 0.22, VAULT, 6)
    m.done()
    m = Model("vault_rubble", 0.4); rubble(m, 8, 0.65, 0.3, VAULT, 9); m.done()
    m = Model("fallen_pillar", 0.6)
    x = -1.35
    for L, tilt in ((1.05, 0.0), (0.85, 0.1), (0.5, -0.28)):
        bm = bmesh.new(); seg = 24
        rings = []
        for t in (0, 0.03, 0.5, 0.97, 1):
            rr = [0.37 if s % 2 else 0.4 for s in range(seg)]
            k = 0.94 if t in (0, 1) else 1
            rings.append([bm.verts.new((t * L, math.cos(TAU * s / seg) * rr[s] * k, math.sin(TAU * s / seg) * rr[s] * k)) for s in range(seg)])
        for a, b in zip(rings, rings[1:]):
            for s in range(seg):
                bm.faces.new((a[s], b[s], b[(s + 1) % seg], a[(s + 1) % seg]))
        bm.faces.new(rings[0]); bm.faces.new(rings[-1][::-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        m.add(rough(bm, 0.02, 4), "#4a4542", T((x, 0, 0.37)) @ RZ(tilt), 1.0)
        x += L + 0.07
    m.add(block(0.95, 0.95, 0.24, 0.05, 2, 0.02), "#554f4b", T((-1.75, 0.12, 0.4)) @ RY(1.35) @ RX(0.2), 1.0)
    rubble(m, 7, 1.0, 0.2, VAULT, 8)
    m.done()
    m = Model("statue", 0.6)                    # a hooded guardian with a sword before it
    c = "#5a5451"
    m.add(block(1.0, 1.0, 0.3, 0.05, 2, 0.015), "#494441", T((0, 0, 0.15)), 1.0)
    m.add(block(0.8, 0.8, 0.14, 0.04, 2, 0.01), "#494441", T((0, 0, 0.37)), 1.0)
    robe = [(0.36, 0), (0.37, 0.05), (0.3, 0.5), (0.26, 0.95), (0.29, 1.25), (0.33, 1.42), (0.27, 1.56), (0.14, 1.63)]
    bm = lathe(robe, 28)
    for v in bm.verts:
        a = math.atan2(v.co.y, v.co.x)
        k = 1 + 0.07 * math.sin(a * 9) * max(0, 1 - v.co.z / 1.2)
        v.co.x *= k * (1.12 if v.co.z > 1.1 else 1); v.co.y *= k * 0.8
    m.add(bm, c, T((0, 0, 0.44)), 1.0)
    m.add(lathe([(0.16, 0), (0.185, 0.1), (0.175, 0.22), (0.11, 0.33), (0, 0.38)], 18), c, T((0, 0.02, 2.02)), 1.0)
    m.add(lathe([(0, 0), (0.1, 0.005), (0.115, 0.02)], 14), "#0c0a0a", T((0, -0.155, 2.16)) @ RX(math.pi / 2) @ S(1, 1.35, 1), 0)
    for s in (-1, 1):
        m.add(tube([(s * 0.36, 0, 1.82), (s * 0.4, -0.1, 1.55), (s * 0.24, -0.3, 1.42), (s * 0.04, -0.36, 1.45)], [0.11, 0.105, 0.09, 0.06], 10), c, grain=1.0)
        m.add(lathe([(0, 0), (0.012, 0.004), (0, 0.01)], 8), "#ff6a24", T((s * 0.04, -0.17, 2.19)) @ RX(math.pi / 2), 0, True)
    m.add(block(0.11, 0.035, 1.0, 0.012), "#6b6561", T((0, -0.38, 0.95)), 0.8)
    m.add(block(0.4, 0.06, 0.07, 0.015), "#6b6561", T((0, -0.38, 1.42)), 0.8)
    m.add(rod(0.03, 0.22, 8), "#6b6561", T((0, -0.38, 1.45)), 0.8)
    m.done()


build()
furnishings.build()
os.makedirs(os.path.dirname(OUT), exist_ok=True)
if "--blend" in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "crypt_decor.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
tot = 0
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    n = len(o.data.loop_triangles); tot += n
    print("%-18s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, n) + tuple(o.dimensions)))
print("total", tot, "bytes", os.path.getsize(OUT))
