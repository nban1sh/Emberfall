"""Barrels, crates and chests: one family for the fort, the woods and the houses, and the crypt's own.

    pip install bpy                     (Blender as a Python module, 5.x)
    python build_stores.py              writes ../../assets/props/stores/*.glb and ../../assets/crypt/decor/stores.glb

Above ground: honey oak and dark iron, terracotta and deep blue on the better pieces, one model a file.
In the crypt: the same shapes in old brown wood. The names there (barrel, barrel_broken, crate, crates) take
the place of the models of the same name in crypt_decor.glb, at the same size. The crypt's treasure chests are
made by ../crypt-decor/build_chests.py with the same brushes."""
from chunky import *
import chest as C

HERE = os.path.dirname(os.path.abspath(__file__))
ABOVE = os.path.join(HERE, "..", "..", "assets", "props", "stores")
BELOW = os.path.join(HERE, "..", "..", "assets", "crypt", "decor", "stores.glb")
OAK = ["#a9743f", "#b98248", "#9a6737", "#c08c52"]
OAK_FRAME = "#7d5230"
PALE = ["#c39a63", "#b58a55", "#cda770"]
DARK_IRON, NAIL = "#4d4c50", "#a5a3a0"
BLUE = ["#2f4a78", "#294269", "#345285"]
GILT = "#c79a3e"
OLD = ["#70543b", "#5e4735", "#7f644a", "#685341"]
OLD_FRAME, OLD_IRON, RUST = "#54402c", "#5a5856", "#7a4d36"


def loose(m, spots, woods):
    """Boards knocked out, lying about: [x, y, turn, length, lean]."""
    for x, y, a, l, lean in spots:
        board(m, 0.13, l, 0.03, R.choice(woods), T((x, y, 0.018 + abs(lean) * l * 0.42)) @ RZ(a) @ RX(lean), 0.010, 0.012, along=1)


def broken_barrel(name, woods, band, nail, tall):
    m = Box(name, tall=tall)
    f = T((0.05, 0.02, 0.385)) @ RZ(0.5) @ RX(PI / 2) @ RZ(0.35) @ T((0, 0, -0.45))       # on its side, stove in
    barrel(m, f, 0.92, 0.30, 0.085, woods, band, 12, skip=(1, 2, 3, 11), lid=False, floor=True, rows=5, nail=nail)
    loose(m, [(-0.42, -0.36, 0.7, 0.62, 0.0), (0.42, -0.40, -0.5, 0.5, 0.0), (-0.42, 0.26, 1.9, 0.42, 0.1)], woods)
    m.done()


def broken_crate(name, woods, frame, nail, s=0.72):
    m = Box(name, tall=s)
    crate(m, RZ(0.15), s, woods, frame, None, nail, True, False, (1, 2))
    t = s * 0.13                                                # what is left of the two smashed sides
    for x, h in ((-0.2, 0.3), (-0.05, 0.46), (0.17, 0.2)):
        board(m, 0.14, 0.03, h, R.choice(woods), RZ(0.15) @ T((x, -s / 2 + 0.045, h / 2)) @ RY(R.uniform(-0.08, 0.08)), 0.010, 0.012, along=2)
    board(m, s, t * 0.9, t, frame, RZ(0.15) @ T((0, -s / 2 + t * 0.45, t / 2)), 0.014, along=0)
    board(m, s * 0.95, t * 0.9, t, frame, T((0.02, -0.52, t / 2)) @ RZ(0.35), 0.014, along=0)
    loose(m, [(-0.44, -0.30, 0.9, 0.6, 0.0), (0.46, -0.28, -0.7, 0.52, 0.0), (0.02, 0.0, 0.5, 0.5, 0.12)], woods)
    m.done()


def above():
    def one(name, make):
        clear()
        make(name)
        export(os.path.join(ABOVE, name + ".glb"))

    def b1(n):
        m = Box(n, tall=0.95); barrel(m, Matrix(), 0.95, 0.295, 0.085, OAK, DARK_IRON, 12, nail=NAIL); m.done()

    def b2(n):                                                  # squatter, darker wood, three broad hoops and a tap
        m = Box(n, tall=0.95)
        barrel(m, Matrix(), 0.95, 0.305, 0.075, ["#8d5a33", "#7d4e2b", "#9a6539"], "#6b5a45", 12, (0.12, 0.5, 0.88), 0.085, nail=GILT)
        y = -belly(0.24, 0.305, 0.075)
        m.add(lathe([(0.026, 0), (0.02, 0.11)], 6), "#c08c52", T((0, y + 0.01, 0.235)) @ RX(PI / 2), edge=0)
        board(m, 0.024, 0.034, 0.085, "#c08c52", T((0, y - 0.075, 0.265)), 0.006)
        m.done()

    def c1(n):
        m = Box(n, tall=0.72); crate(m, Matrix(), 0.72, OAK, OAK_FRAME, DARK_IRON, NAIL); m.done()

    def c2(n):                                                  # pale deal, open, straw in it
        m = Box(n, tall=0.72)
        crate(m, Matrix(), 0.72, PALE, "#9a7143", None, NAIL, False, False, planks=3)
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=5, y_segments=5, size=0.31)
        for v in bm.verts:
            v.co.z = 0.05 * noise.noise(v.co * 9) + 0.07 * (1 - (v.co.length / 0.42) ** 2)
        m.add(bm, "#c9a04e", T((0, 0, 0.56)), kind="cloth", grain=0.9)
        for _ in range(16):
            a, q = R.uniform(0, TAU), 0.24 * math.sqrt(R.random())
            m.add(slab(0.012, 0.20, 0.008, 0), R.choice(["#d9b25e", "#b98f42", "#e0c078"]), T((q * math.cos(a), q * math.sin(a), 0.625)) @ RZ(R.uniform(0, 6)) @ RX(R.uniform(-0.35, 0.35)), kind="plain")
        m.done()

    def chests(name, w, d, h, woods, band, lid, rim, feet, corner=None, nail=NAIL, metal=None, rise=0.2, opened=False):
        """Shut and in one piece: nobody opens these."""
        def make(n):
            m = Box(n, tall=h + rise)
            C.box(m, w, d, h, woods, band, rim=rim, feet=feet, corner=corner, nail=nail, floor=False)
            board(m, w - 0.12, d - 0.12, h - 0.05 + (rise * 0.4 if lid == "round" else 0), "#1d1612", T((0, 0, 0.05 + (h - 0.05 + (rise * 0.4 if lid == "round" else 0)) / 2)), 0, 0, vary=0)   # the dark behind the gaps
            C.handles(m, w, h, metal or band)
            C.lock(m, d, h, metal or band, 1.0)
            tv = len(m.v)
            if lid == "round":
                C.round_lid(m, w, d, rise, woods, band, rim=rim, nail=nail, hasp=metal or band, caps=corner)
            else:
                C.flat_lid(m, w, d, rise, woods, band, rim=rim, nail=nail, hasp=metal or band)
            for i in range(tv, len(m.v)):
                m.v[i] = m.v[i] + Vector((0, d / 2, h))
            m.done()
        one(name, make)

    one("barrel", b1); one("barrel_ale", b2)
    one("barrel_broken", lambda n: broken_barrel(n, OAK, DARK_IRON, NAIL, 0.8))
    one("crate", c1); one("crate_open", c2)
    one("crate_broken", lambda n: broken_crate(n, OAK, OAK_FRAME, NAIL))
    chests("chest", 1.15, 0.68, 0.42, OAK, DARK_IRON, "round", OAK_FRAME, OAK_FRAME, rise=0.23)
    chests("chest_small", 0.86, 0.52, 0.34, PALE, DARK_IRON, "flat", "#9a7143", None, rise=0.09)
    chests("chest_fine", 1.2, 0.70, 0.44, BLUE, GILT, "round", "#6b4527", "#6b4527", corner=GILT, nail="#ecd08a", rise=0.25)


def below():
    clear()
    m = Box("barrel", tall=0.93)
    barrel(m, Matrix(), 0.93, 0.305, 0.082, OLD, OLD_IRON, 12)
    m.done()
    broken_barrel("barrel_broken", OLD, RUST, "#8e8c88", 0.8)
    m = Box("crate", tall=0.72)
    crate(m, Matrix(), 0.72, OLD, OLD_FRAME, RUST)
    m.done()
    m = Box("crates", tall=1.0)
    crate(m, T((-0.38, 0.0, 0)) @ RZ(0.08), 0.70, OLD, OLD_FRAME, RUST)
    crate(m, T((0.39, 0.02, 0)) @ RZ(-0.14), 0.62, OLD, OLD_FRAME)
    crate(m, T((-0.12, 0.02, 0.70)) @ RZ(0.5), 0.52, OLD, OLD_FRAME)
    m.done()
    export(BELOW)


if __name__ == "__main__":
    above()
    below()
