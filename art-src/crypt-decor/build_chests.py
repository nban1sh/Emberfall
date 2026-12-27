"""The crypt's treasure chests: one for each part of the crypt, a gilded one for the hidden rooms and a black,
bone-hung one for the cursed rooms. Built from the chunky, painted pieces in ../stores.

    pip install bpy            (Blender as a Python module, 5.x)
    python build_chests.py     writes ../../assets/crypt/decor/chests.glb

Each chest is two models: "chest_<kind>" (the box, standing on z = 0, hollow so that it can be looked
into) and "chest_<kind>_lid" (the lid, its hinge line on the x axis at the origin, closed, reaching out
toward -y). Fronts look down -y here, which is +z in the game. The game stands the lid at
(0, HEIGHT, -DEPTH / 2) on the box and swings it open about its x axis.
"chest_coins" is what lies in any of them until the player takes it.
Every box is 1.12 m wide, 0.72 m deep and 0.42 m high to the lid, so the cursed room's chains fit them all.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "stores"))
from chunky import *  # noqa: E402
import chest as C  # noqa: E402
from shapes import WAXY, bone, curve, skull  # noqa: E402
from furnishings import script  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "assets", "crypt", "decor", "chests.glb")
W, D, H = 1.12, 0.72, 0.42       # the box: wide, deep, high to the lid
BRASS, GILT, PALE_GILT = "#c79a3e", "#9c7c42", "#ecd08a"
IRON, RUST, OLDBONE = "#5a5856", "#7a4d36", "#b89f70"
EMBER, CURSE = "#ff6a24", "#e0301e"


def pair(kind, woods, band, rise, rows=2, flat=False, metal=None, big=1.0, nail="#c9c6be", rim="#493829", feet="#493829", corner=None, glow=None,
         on_box=None, on_lid=None, bands=(-0.3, 0.3)):
    metal = metal or band
    m = Box("chest_" + kind, tall=0.6)
    C.box(m, W, D, H, woods, band, rows, rim=rim, feet=feet, corner=corner, nail=nail, bands=bands)
    C.handles(m, W, H, metal)
    if big:
        C.lock(m, D, H, metal, big, glow=glow)
    if on_box:
        on_box(m)
    m.done()
    m = Box("chest_%s_lid" % kind, ground=False)
    if flat:
        C.flat_lid(m, W, D, rise, woods, band, rim=rim, nail=nail, hasp=metal, bands=bands)
    else:
        C.round_lid(m, W, D, rise, woods, band, rim=rim, nail=nail, hasp=metal, caps=corner, bands=bands)
    if on_lid:
        on_lid(m)
    m.done()


def build():
    # The Barrow: old oak, a rounded lid and two iron straps
    pair("barrow", ["#7f644a", "#70543b", "#685341"], IRON, 0.20)

    # The Gaol of Oaths: rough planks under rusted straps, three of them, and a padlock
    def padlock(m):
        iron(m, 0.20, 0.022, 0.13, RUST, T((0, -D / 2 - 0.008, H - 0.09)), 0.008)
        ring(m, 0.042, 0.013, T((0, -D / 2 - 0.05, H - 0.10)) @ RX(PI / 2), "#8e8c88", 8)
        iron(m, 0.15, 0.055, 0.12, "#6f6d69", T((0, -D / 2 - 0.05, H - 0.185)), 0.016)
        board(m, 0.018, 0.01, 0.045, "#0d0b0a", T((0, -D / 2 - 0.076, H - 0.19)), 0, 0, kind="plain", grain=0)
    pair("gaol", ["#5e4735", "#4a3929", "#685341"], RUST, 0.10, flat=True, big=0, on_box=padlock, rim="#3e2a1c", bands=(-0.36, 0.36))

    # The Broken Deep: a miner's strongbox, iron plates in a heavy riveted frame
    def rivets(m):
        for i in range(5):
            stud(m, (-0.40 + i * 0.2, -D / 2 - 0.005, 0.075), r=0.019, col="#a5a3a0")
    def grip(m):
        m.add(tube([(-0.18, -D / 2, 0.11), (-0.13, -D / 2, 0.195), (0.13, -D / 2, 0.195), (0.18, -D / 2, 0.11)], 0.018, 5), "#7c7a75", kind="iron", grain=0.2, edge=0)
    def plated(name, make):                       # the boards are sheets of iron here
        old = Box.add
        Box.add = lambda self, bm, col, m=Matrix(), kind="wood", **kw: old(self, bm, col, m, "iron" if kind == "wood" else kind, **kw)
        make()
        Box.add = old
    plated("deep", lambda: pair("deep", ["#6d6f73", "#63656a", "#75767a"], "#46454a", 0.12, rows=1, flat=True, metal="#8a867e", big=1.25, rim="#3a3937",
                                feet="#3a3937", corner="#46454a", nail="#a5a3a0", on_box=rivets, on_lid=grip))

    # The Ember Vault: black wood and brass, with a coal burning in the lock
    pair("vault", ["#3e2a1c", "#2c211b", "#4a3423"], GILT, 0.17, metal=BRASS, big=1.35, nail=PALE_GILT, rim="#241a15", feet=None, corner=BRASS, glow=EMBER)

    # The Buried Court: wine-dark wood under brass, crusted with candle wax
    def letters(m):
        script(Smooth(m), T((0, -D / 2 + 0.012, 0.105)) @ RX(0.07), W * 0.46, 1, 0.08, BRASS, size=0.05, deep=0.014)
    def wax(m):
        for x, y, k in ((-0.44, -0.30, 1.2), (-0.36, -0.42, 0.8), (0.02, -0.36, 1.35), (0.12, -0.27, 0.8), (0.46, -0.40, 1.0)):
            z = 0.03 + 0.15 * math.sin(math.acos(max(-1, min(1, (y + D / 2) / (D / 2 + 0.02))))) ** 0.8
            m.add(lathe(curve([(0.075, -0.02), (0.07, 0.012), (0.034, 0.024), (0.03, 0.055 * k), (0, 0.06 * k)], 0.03), 8, 0.15), "#d9caa0",
                  T((x, y, z)) @ S(k), kind="plain", grain=0.4, glow=WAXY, smooth=True)
    pair("court", ["#5e1f2a", "#4c2a33", "#6a2c2c"], BRASS, 0.18, big=1.2, nail=PALE_GILT, rim="#33191c", feet="#33191c", on_box=letters, on_lid=wax)

    # A hidden room's chest: lacquer and gilt, iron-bound at every edge, its lid barrel round
    pair("treasure", ["#7a2a20", "#6b221a", "#85322a"], BRASS, 0.25, big=1.45, nail=PALE_GILT, rim="#5a3a1c", feet="#5a3a1c", corner=BRASS)

    # A cursed room's chest: black wood strapped in rust, ribs round its ends, a skull on its lock and signs burning red
    def bones(m):
        for s in (-1, 1):
            for i in range(3):
                z = 0.10 + i * 0.105
                m.add(tube([(s * (W / 2 - 0.02), -D / 2 + 0.05, z), (s * (W / 2 + 0.035), -0.12, z + 0.02), (s * (W / 2 + 0.035), 0.12, z + 0.02), (s * (W / 2 - 0.02), D / 2 - 0.05, z)],
                           [0.013, 0.021, 0.021, 0.013], 5), OLDBONE, kind="bone", grain=0.5, edge=0, smooth=True)
        skull(Smooth(m), T((0, -D / 2 - 0.05, H - 0.15)) @ S(1.5))
        script(Smooth(m), T((0, -D / 2 + 0.004, 0.095)) @ RX(0.07), W * 0.5, 1, 0.06, CURSE, True, 0.05, 0.014)
    def lid_bones(m):
        for x in (-0.13, 0.13):
            bone(Smooth(m), (x - 0.10, -D * 0.52, 0.185), (x + 0.10, -D * 0.44, 0.185), 0.022)
    pair("cursed", ["#2a2023", "#332830", "#241c20"], RUST, 0.17, rows=2, big=0, rim="#17110f", feet=None, corner=OLDBONE, nail=OLDBONE, on_box=bones, on_lid=lid_bones)

    # What lies in any of them until it is taken: a heap of coin, a mound with coins on it
    m = Box("chest_coins", ground=False)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=9, y_segments=6, size=1)
    top = lambda x, y: 0.15 + 0.13 * max(0, 1 - (x / 0.5) ** 2 - (y / 0.32) ** 2)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.47, v.co.y * 0.28, 0))
        v.co.z = top(v.co.x, v.co.y) - 0.015 + 0.02 * noise.noise(v.co * 11)
    m.add(bm, "#a87a2a", kind="iron", grain=0.5, vary=0)
    for i in range(46):
        x, y = R.uniform(-0.42, 0.42), R.uniform(-0.23, 0.23)
        m.add(lathe([(0.042, 0), (0.042, 0.010)], 7), R.choice([BRASS, "#e0b64e", "#b98a34"]), T((x, y, top(x, y))) @ RX(R.uniform(-0.5, 0.5)) @ RY(R.uniform(-0.5, 0.5)),
              kind="iron", grain=0.1, edge=0.011)
    m.done()


if __name__ == "__main__":
    clear()
    build()
    export(OUT)
