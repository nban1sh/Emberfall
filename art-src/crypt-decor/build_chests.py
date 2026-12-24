"""The crypt's treasure chests: one for each part of the crypt, a gilded one for the hidden rooms and a black,
bone-hung one for the cursed rooms. Made here from scratch with the same brushes as build_decor.py.

    pip install bpy            (Blender as a Python module, 5.x)
    python build_chests.py     writes ../../assets/crypt/decor/chests.glb

Each chest is two models: "chest_<kind>" (the box, standing on z = 0, hollow so that it can be looked
into) and "chest_<kind>_lid" (the lid, its hinge line on the x axis at the origin, closed, reaching out
toward -y). Fronts look down -y here, which is +z in the game. The game stands the lid at
(0, HEIGHT, -DEPTH / 2) on the box and swings it open about its x axis.
"chest_coins" is what lies in any of them until the player takes it.
Every box is 1.12 m wide, 0.72 m deep and 0.42 m high to the lid, so the cursed room's chains fit them all.
"""
import math, os, sys
import bpy, bmesh
from mathutils import Matrix, Vector, noise
from shapes import *
from furnishings import outline_slab, plank, rivet, script, BRONZE, BLOOD

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "crypt", "decor", "chests.glb")
W, D, H = 1.12, 0.72, 0.42       # the box: wide, deep, high to the lid
WALL = 0.05
PI = math.pi
BRASS, GILT = "#c79a3e", "#9c7c42"
EMBER = "#ff6a24"
CURSE = "#e0301e"
INSIDE = "#1d1612"
LACQUER = ["#54221a", "#4a1c16", "#4f1f18"]


# ---------------- the box ----------------
def box(m, boards, rows=3, corner=None, band=None, feet=False, wear=0.004):
    """Four walls of horizontal boards and a floor, hollow inside, dark within."""
    h = (H - 0.04) / rows
    for r in range(rows):
        z = 0.04 + h * (r + 0.5)
        for s in (-1, 1):
            plank(m, (W, WALL, h - 0.006), T((0, s * (D - WALL) / 2, z)) @ RX(R.uniform(-0.01, 0.01)), R.choice(boards), wear)
            plank(m, (WALL, D - WALL * 2, h - 0.006), T((s * (W - WALL) / 2, 0, z)), R.choice(boards), wear)
    plank(m, (W - WALL, D - WALL, 0.05), T((0, 0, 0.03)), R.choice(boards), wear)
    # the dark inside, a hand below the rim
    m.add(block(W - WALL * 2.2, D - WALL * 2.2, 0.01, 0), INSIDE, T((0, 0, 0.065)), 0.3)
    if corner:
        for sx in (-1, 1):
            for sy in (-1, 1):
                for z in (0.035, H - 0.035):
                    p = T((sx * (W / 2 - 0.035), sy * (D / 2 - 0.035), z))
                    m.add(block(0.085, 0.085, 0.07, 0.01), corner, p, 0.3)
    if band:
        for x in (-W * 0.3, W * 0.3):
            for s in (-1, 1):
                m.add(block(0.07, 0.012, H - 0.01, 0.004), band, T((x, s * (D / 2 + 0.004), H / 2)), 0.3)
            m.add(block(0.07, D + 0.02, 0.012, 0.004), band, T((x, 0, 0.004)), 0.3)
            for z in (0.1, H - 0.08):
                rivet(m, Vector((x, -D / 2 - 0.01, z)), 0.012, band)
    if feet:
        for sx in (-1, 1):
            for sy in (-1, 1):
                m.add(block(0.1, 0.1, 0.05, 0.015), DARKWOOD, T((sx * (W / 2 - 0.06), sy * (D / 2 - 0.06), -0.01)), 0.4)


def handles(m, col):
    """An iron ring hanging from a plate on each end."""
    for s in (-1, 1):
        m.add(block(0.012, 0.1, 0.08, 0.003), col, T((s * (W / 2 + 0.006), 0, H * 0.68)), 0.3)
        m.add(lathe([(0.06, -0.008), (0.068, 0), (0.06, 0.008), (0.052, 0), (0.06, -0.008)], 12),
              col, T((s * (W / 2 + 0.03), 0, H * 0.62)) @ RY(PI / 2) @ RX(0.3), 0.3)


def lock(m, col, z=H - 0.06, big=1.0):
    """A lock plate on the front, and its keyhole."""
    m.add(block(0.14 * big, 0.016, 0.12 * big, 0.005), col, T((0, -D / 2 - 0.01, z)), 0.3)
    m.add(block(0.014, 0.02, 0.04, 0), "#0d0b0a", T((0, -D / 2 - 0.016, z - 0.01)), 0)


def coins(m, n=60, col=BRASS, top=0.2):
    """A heap of coin inside the box, highest in the middle."""
    for _ in range(n):
        x, y = R.uniform(-0.42, 0.42), R.uniform(-0.24, 0.24)
        z = 0.08 + top * max(0.1, 1 - (x / 0.48) ** 2 - (y / 0.3) ** 2)
        m.add(lathe([(0.032, 0), (0.032, 0.008)], 8), col, T((x, y, z)) @ RX(R.uniform(-0.6, 0.6)) @ RY(R.uniform(-0.6, 0.6)), 0.2)


# ---------------- the lid ----------------
def arch_pts(rise, n):
    """Points across the lid from the front (y = -D) to the hinge (y = 0)."""
    return [(-D * (1 - i / n), rise * math.sin(PI * i / n)) for i in range(n + 1)]


def arch_lid(m, rise, boards, n=7, band=None, studs=None, wear=0.004):
    """A rounded lid of boards running across, with end pieces cut to the curve."""
    pts = arch_pts(rise, n)
    for i in range(n):
        (y0, z0), (y1, z1) = pts[i], pts[i + 1]
        mid = Vector((0, (y0 + y1) / 2, (z0 + z1) / 2))
        L = math.hypot(y1 - y0, z1 - z0)
        a = math.atan2(z1 - z0, y1 - y0)
        plank(m, (W + 0.02, L + 0.012, 0.035), T(mid) @ RX(a) @ T((0, 0, 0.012)), R.choice(boards), wear)
        if band:
            for x in (-W * 0.3, W * 0.3):
                m.add(block(0.075, L + 0.014, 0.012, 0.003), band, T(mid) @ RX(a) @ T((x, 0, 0.034)), 0.3)
                if studs and i % 2 == 0:
                    rivet(m, T(mid) @ RX(a) @ Vector((x, 0, 0.04)), 0.012, studs, (0, 0, 1))
    for s in (-1, 1):
        slab = outline_slab([(y, max(z, 0.0)) for y, z in pts], WALL, 0.008, 0.003)
        m.add(slab, R.choice(boards), T((s * (W - WALL) / 2, 0, 0)) @ RZ(PI / 2), 0.5)
    # the rim that sits on the box
    m.add(block(W + 0.03, 0.05, 0.04, 0.008), DARKWOOD, T((0, -D + 0.02, 0.012)), 0.4)
    m.add(block(W + 0.03, 0.05, 0.04, 0.008), DARKWOOD, T((0, -0.02, 0.012)), 0.4)
    return pts


def flat_lid(m, boards, n=4, top=0.07, band=None, wear=0.004):
    """A flat lid of boards running across, on a frame."""
    w = D / n
    for i in range(n):
        plank(m, (W + 0.03, w - 0.004, 0.04), T((0, -D + w * (i + 0.5), top - 0.02)), R.choice(boards), wear)
    for s in (-1, 1):
        plank(m, (0.05, D, top - 0.03), T((s * (W - 0.05) / 2, -D / 2, (top - 0.03) / 2)), DARKWOOD, wear)
    plank(m, (W, 0.05, top - 0.03), T((0, -D + 0.025, (top - 0.03) / 2)), DARKWOOD, wear)
    plank(m, (W, 0.05, top - 0.03), T((0, -0.025, (top - 0.03) / 2)), DARKWOOD, wear)
    if band:
        for x in (-W * 0.3, W * 0.3):
            m.add(block(0.075, D + 0.03, 0.012, 0.003), band, T((x, -D / 2, top + 0.004)), 0.3)
            m.add(block(0.075, 0.012, top, 0.003), band, T((x, -D - 0.016, top / 2)), 0.3)


def hasp(m, col, top):
    """The strap from the lid down over the lock."""
    m.add(block(0.06, 0.012, 0.12, 0.004), col, T((0, -D - 0.022, top - 0.05)), 0.3)


# ---------------- the chests ----------------
def build():
    # The Barrow: old oak, a rounded lid, two iron bands and rings to lift it by
    m = Model("chest_barrow", 0.45)
    box(m, BOARDS, 3, band=IRON, feet=True)
    handles(m, IRON); lock(m, IRON)
    m.done()
    m = Model("chest_barrow_lid", 0.35, False)
    arch_lid(m, 0.16, BOARDS, 7, IRON, IRON); hasp(m, IRON, 0.08)
    m.done()

    # The Gaol of Oaths: rough planks under heavy rusted straps, and a padlock
    rough_boards = ["#5e4735", "#4a3929", "#685341"]
    m = Model("chest_gaol", 0.45)
    box(m, rough_boards, 2, corner=RUST, band=RUST, wear=0.01)
    handles(m, RUST)
    m.add(block(0.16, 0.02, 0.12, 0.006), RUST, T((0, -D / 2 - 0.01, H - 0.07)), 0.3)
    m.add(block(0.11, 0.04, 0.1, 0.012), IRON, T((0, -D / 2 - 0.05, H - 0.1)), 0.3)          # the padlock
    m.add(lathe([(0.03, 0), (0.036, 0.005), (0.03, 0.01), (0.024, 0.005), (0.03, 0)], 10), IRON, T((0, -D / 2 - 0.05, H - 0.05)) @ RX(PI / 2), 0.3)
    m.done()
    m = Model("chest_gaol_lid", 0.35, False)
    flat_lid(m, rough_boards, 3, 0.08, RUST, 0.01)
    m.add(block(0.06, 0.012, 0.1, 0.004), RUST, T((0, -D - 0.022, 0.03)), 0.3)
    m.done()

    # The Broken Deep: a miner's strongbox, iron clad and riveted, dented by the fall
    m = Model("chest_deep", 0.45)
    box(m, ["#4a3929", "#3e2a1c"], 2, corner=IRON)
    for s in (-1, 1):
        m.add(block(W + 0.02, 0.012, H - 0.06, 0.006, 2, 0.006), "#5e5c58", T((0, s * (D / 2 + 0.005), H / 2)), 0.4)
        m.add(block(0.012, D + 0.02, H - 0.06, 0.006, 2, 0.006), "#5e5c58", T((s * (W / 2 + 0.005), 0, H / 2)), 0.4)
        for i in range(6):
            x = -W / 2 + 0.08 + i * (W - 0.16) / 5
            for z in (0.06, H - 0.06):
                rivet(m, Vector((x, s * (D / 2 + 0.012), z)), 0.011, IRON, (0, s, 0))
    handles(m, IRON); lock(m, "#8a867e", H - 0.08, 1.2)
    m.done()
    m = Model("chest_deep_lid", 0.35, False)
    flat_lid(m, ["#4a3929"], 3, 0.07)
    m.add(block(W + 0.04, D + 0.02, 0.014, 0.006, 2, 0.004), "#5e5c58", T((0, -D / 2, 0.075)), 0.4)
    m.add(tube([(-0.16, -D / 2, 0.08), (-0.12, -D / 2, 0.14), (0.12, -D / 2, 0.14), (0.16, -D / 2, 0.08)], 0.014, 6), IRON, grain=0.3)
    for i in range(5):
        for y in (-D + 0.04, -0.04):
            rivet(m, Vector((-W / 2 + 0.1 + i * (W - 0.2) / 4, y, 0.085)), 0.011, IRON, (0, 0, 1))
    m.done()

    # The Ember Vault: black wood and brass, with a coal burning in the lock
    dark = ["#3e2a1c", "#1d1612", "#4a3423"]
    m = Model("chest_vault", 0.45)
    box(m, dark, 3, corner=BRASS, band=GILT)
    handles(m, GILT)
    lock(m, BRASS, H - 0.07, 1.3)
    m.add(lathe([(0.016, 0), (0.016, 0.006)], 8), EMBER, T((0, -D / 2 - 0.02, H - 0.05)) @ RX(PI / 2), 0, True)
    m.done()
    m = Model("chest_vault_lid", 0.35, False)
    arch_lid(m, 0.12, dark, 6, GILT, BRASS); hasp(m, BRASS, 0.06)
    m.done()

    # The Buried Court: carved wine-dark wood under brass, crusted with candle wax
    court = ["#4e1622", "#3c2c30", "#5a3126"]
    m = Model("chest_court", 0.45)
    box(m, court, 3, corner=BRASS, feet=True)
    handles(m, BRASS); lock(m, BRASS, H - 0.07, 1.2)
    script(m, T((0, -D / 2 - 0.01, 0.17)), W * 0.75, 2, 0.08, BRASS, size=0.026, deep=0.006)
    m.done()
    m = Model("chest_court_lid", 0.35, False)
    pts = arch_lid(m, 0.14, court, 7, BRASS, BRASS)
    for _ in range(9):                           # wax run down from candles once stood on it
        i = R.randint(2, 5)
        x = R.uniform(-W * 0.45, W * 0.45)
        y, z = pts[i]
        m.add(lathe(curve([(0.05, 0), (0.045, 0.012), (0.02, 0.02), (0, 0.022)], 0.01), 10, 0.2), "#d9caa0",
              T((x, y, z + 0.04)) @ S(1, 1.4, 1), 0.4, WAXY)
    hasp(m, BRASS, 0.07)
    m.done()

    # A hidden room's chest: gilded, studded, its lid barrel round
    m = Model("chest_treasure", 0.45)
    box(m, LACQUER, 3, corner=BRASS, band=BRASS, feet=True)
    handles(m, BRASS); lock(m, BRASS, H - 0.07, 1.4)
    m.done()
    m = Model("chest_treasure_lid", 0.35, False)
    arch_lid(m, 0.22, LACQUER, 8, BRASS, BRASS); hasp(m, BRASS, 0.1)
    m.done()

    # A cursed room's chest: black wood strapped in bone, a skull on its lock and signs burning red
    m = Model("chest_cursed", 0.45)
    box(m, ["#1d1612", "#2a2228", "#1e1a20"], 3, corner=OLDBONE, band=RUST)
    for s in (-1, 1):
        for i in range(4):                       # ribs along the ends
            z = 0.07 + i * 0.09
            m.add(tube([(s * (W / 2 + 0.01), -D / 2 + 0.08, z), (s * (W / 2 + 0.03), 0, z + 0.02), (s * (W / 2 + 0.01), D / 2 - 0.08, z)], 0.012, 6), OLDBONE, grain=0.6)
    skull(m, T((0, -D / 2 - 0.05, H - 0.13)) @ S(1.15))
    script(m, T((0, -D / 2 - 0.012, 0.1)), W * 0.8, 1, 0.06, CURSE, True, 0.03, 0.005)
    m.done()
    m = Model("chest_cursed_lid", 0.35, False)
    arch_lid(m, 0.14, ["#1d1612", "#2a2228"], 7, RUST, OLDBONE)
    for x in (-0.3, 0.0, 0.3):
        bone(m, (x - 0.12, -D * 0.55, 0.17), (x + 0.12, -D * 0.4, 0.17), 0.016)
    m.done()

    # What lies in any of them until it is taken: a heap of coin
    m = Model("chest_coins", 0.3)
    coins(m, 60)
    m.done()


build()
os.makedirs(os.path.dirname(OUT), exist_ok=True)
if "--blend" in sys.argv:
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.dirname(OUT), "chests.blend"))
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                          export_active_vertex_color_when_no_material=True, export_texcoords=True, export_animations=False, export_yup=True)
tot = 0
for o in bpy.context.scene.objects:
    o.data.calc_loop_triangles()
    n = len(o.data.loop_triangles); tot += n
    print("%-20s %5d tris  %.2f x %.2f x %.2f m" % ((o.name, n) + tuple(o.dimensions)))
print("total", tot, "bytes", os.path.getsize(OUT))
