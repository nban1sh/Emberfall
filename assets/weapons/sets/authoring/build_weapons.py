"""Models the crypt set weapons and shields, one family per armour set, in the armour's own colours.
  python3 assets/weapons/sets/authoring/build_weapons.py assets/weapons/sets [name ...]
Needs bpy (pip install bpy). data/items.json names the files in look.weapon_model and look.shield_model."""
import os
import sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from weapon_kit import *

OUT = sys.argv[1]
ONLY = sys.argv[2:]
MADE = {}


def model(fn):
    MADE[fn.__name__] = fn
    return fn


def tube_guard(m, pts, r, mat, flat=0.8, n=15, ends=None, taper=0.0):
    """A cross-guard bent through pts (x, y)."""
    P = curve([(x, y, 0) for x, y in pts], n)
    t = np.linspace(-1, 1, n)
    m.tube(P, [r * (1 - taper * abs(q)) for q in t], mat, 8, flat=flat, side=Y)
    if ends:
        for p in (P[0], P[-1]):
            m.turned([(0.002, -ends), (ends * 0.75, -ends * 0.7), (ends, 0), (ends * 0.75, ends * 0.7), (0.002, ends)], mat, 9, xf=shift(p))


def pommel(m, y, r, mat, flat=0.7, seg=12):
    m.turned([(r * 0.45, y + r * 0.95), (r * 0.9, y + r * 0.55), (r, y), (r * 0.8, y - r * 0.6), (r * 0.35, y - r * 0.95)], mat, seg, flat)


def collar(m, y, r, mat, h=0.010, flat=0.86, seg=12):
    m.turned([(r * 0.9, y - h / 2), (r, y - h * 0.2), (r, y + h * 0.2), (r * 0.9, y + h / 2)], mat, seg, flat)


def leaf(n0, n1, w):
    """Width of a strip that starts and ends in a point."""
    return [w * math.sin(math.pi * lerp(n0, n1, t)) ** 0.8 for t in np.linspace(0, 1, 13)]


def star(points, r0, r1, twist=0.0):
    return [((r0 if i % 2 else r1) * math.sin(TAU * i / (2 * points) + twist), (r0 if i % 2 else r1) * math.cos(TAU * i / (2 * points) + twist)) for i in range(2 * points)]


def circle(r, n=20):
    return [(r * math.sin(a), r * math.cos(a)) for a in np.linspace(0, TAU, n, endpoint=False)]


def superround(w, h, p=2.0):
    """reach() of a rounded shape: p 2 is an ellipse, higher is squarer."""
    return lambda a: (abs(math.sin(a) / w) ** p + abs(math.cos(a) / h) ** p) ** (-1 / p)


def reach_of(outline):
    """reach() of any outline seen from the middle, given as (x, y) corners."""
    P = np.asarray(outline, float)
    def f(a):
        d = np.array([math.sin(a), math.cos(a)])
        best = 0.0
        for i in range(len(P)):
            u, v = P[i], P[(i + 1) % len(P)]
            e = v - u
            D = d[0] * e[1] - d[1] * e[0]
            if abs(D) < 1e-9:
                continue
            r = (u[0] * e[1] - u[1] * e[0]) / D
            q = (u[0] * d[1] - u[1] * d[0]) / D
            if r > 0 and -1e-6 <= q <= 1 + 1e-6:
                best = max(best, r)
        return best
    return f


# ================================================================ Warrior 1: Thanesworn (militia)
IRON, DIM, EDGE = steel('#878d94'), steel('#5d636b'), steel('#c3c9cf')
BROWN, HIDE, BLUE, CREAM = leather('#7a4a30'), leather('#4b2f22'), paint('#4f7da6'), paint('#c9bb9c')


@model
def thanesworn_longsword(m):
    m.blade([(0.07, 0.027, 0.027), (0.30, 0.026, 0.026), (0.62, 0.022, 0.022), (0.78, 0.016, 0.016), (0.86, 0.0, 0.0)], 0.012, IRON, EDGE, DIM, 0.32, 0.30, 0.66)
    tube_guard(m, [(-0.105, 0.078), (-0.05, 0.063), (0, 0.060), (0.05, 0.063), (0.105, 0.078)], 0.0105, DIM, ends=0.0145)
    m.turned([(0.018, 0.048), (0.024, 0.055), (0.024, 0.070), (0.014, 0.080)], IRON, 10, 0.62)
    m.grip(-0.062, 0.050, 0.0145, BROWN, HIDE)
    collar(m, -0.060, 0.0175, DIM)
    m.turned([(0.006, -0.012), (0.024, -0.010), (0.027, 0), (0.024, 0.010), (0.006, 0.012)], IRON, 14, xf=lambda p: np.array([p[0], p[2] - 0.088, p[1]]))
    for z in (1, -1):
        m.turned([(0.012, 0), (0.012, 0.0025), (0.006, 0.005)], BLUE, 10, xf=lambda p, z=z: np.array([p[0], p[2] - 0.088, z * (0.011 + p[1])]))


@model
def thanesworn_greatsword(m):
    m.blade([(0.30, 0.030, 0.030), (0.46, 0.029, 0.029), (0.90, 0.027, 0.027), (1.14, 0.020, 0.020), (1.27, 0.0, 0.0)], 0.014, IRON, EDGE, DIM, 0.30, 0.28, 0.72, 0.16, rows=26)
    m.tube([(0, 0.305, 0), (0, 0.41, 0)], [0.028, 0.027], HIDE, 8, flat=0.42, side=X)
    for y in (0.33, 0.36, 0.39):
        m.tube([(0, y - 0.004, 0), (0, y + 0.004, 0)], 0.0295, BROWN, 8, flat=0.45, side=X)
    for k in (1, -1):   # lugs over the leather
        m.plate([(k * 0.020, 0.415), (k * 0.052, 0.452), (k * 0.030, 0.448), (k * 0.020, 0.462)], 0.011, DIM, 0.002)
    tube_guard(m, [(-0.155, 0.318), (-0.07, 0.296), (0, 0.290), (0.07, 0.296), (0.155, 0.318)], 0.0125, DIM, ends=0.0175, n=17)
    m.turned([(0.019, 0.272), (0.028, 0.282), (0.028, 0.302), (0.016, 0.314)], IRON, 10, 0.62)
    m.grip(-0.060, 0.275, 0.0150, BROWN, HIDE, turns=13)
    collar(m, 0.110, 0.0185, DIM, 0.012)
    collar(m, -0.060, 0.0185, DIM)
    pommel(m, -0.088, 0.028, IRON)
    m.gem((0, -0.088, 0.019), Z, 0.011, 0.011, 0.004, BLUE)
    m.gem((0, -0.088, -0.019), -Z, 0.011, 0.011, 0.004, BLUE)


@model
def thanesworn_shield(m):
    dome = lambda x, y: 0.075 - 0.26 * (x * x + y * y)
    m.shell(lambda a: 0.42, dome, lambda q, a: BLUE if int(a / (math.pi / 2)) % 2 == 0 else CREAM, HIDE, DIM, 0.017, rings=6, seg=44)
    for x in (-1, 1):   # iron straps over the painted boards
        m.band([(x * t, 0) for t in np.linspace(0.07, 0.405, 8)], [0.020 - 0.008 * t for t in np.linspace(0, 1, 8)], dome, IRON)
        m.band([(0, x * t) for t in np.linspace(0.07, 0.405, 8)], [0.020 - 0.008 * t for t in np.linspace(0, 1, 8)], dome, IRON)
        for t in (0.17, 0.27, 0.36):
            m.dot(x * t, 0, lambda a, b: dome(a, b) + 0.005, 0.0075, EDGE)
            m.dot(0, x * t, lambda a, b: dome(a, b) + 0.005, 0.0075, EDGE)
    m.turned([(0.105, 0.0), (0.105, 0.008), (0.078, 0.012), (0.068, 0.035), (0.045, 0.054), (0.012, 0.062)], [DIM, IRON, IRON, IRON, IRON], 20, xf=lambda p: np.array([p[0], p[2], 0.068 + p[1]]))
    for i in range(8):
        a = TAU * (i + 0.5) / 8
        m.dot(0.091 * math.sin(a), 0.091 * math.cos(a), lambda x, y: 0.077, 0.006, EDGE)
    m.straps(dome, BROWN, DIM)


# ================================================================ Warrior 2: Oathchain (the Gaoler)
COAL, ASH, COALE = steel('#474a51'), steel('#73777f'), steel('#a3a8b0')
RED, REDM, WINE, BLACK = leather('#8c2226'), steel('#8f2327'), leather('#4a1a1c'), leather('#1f1e21')


def thorn_guard(m, y, w, r):
    tube_guard(m, [(-w, y + 0.035), (-w * 0.55, y + 0.004), (0, y), (w * 0.55, y + 0.004), (w, y + 0.035)], r, COAL, taper=0.35, n=17)
    for k in (1, -1):
        m.spike((k * w * 0.97, y + 0.030, 0), (k * w * 1.12, y + 0.082, 0), r * 0.85, REDM, (k * 0.007, -0.004, 0))
        m.spike((k * w * 0.60, y + 0.004, 0), (k * w * 0.72, y - 0.038, 0), r * 0.72, REDM, (k * 0.004, 0, 0))


@model
def oathchain_longsword(m):
    m.blade([(0.07, 0.030, 0.030), (0.12, 0.024, 0.024), (0.60, 0.027, 0.027), (0.72, 0.024, 0.024), (0.86, 0.0, 0.0)], 0.013, COAL, COALE, RED, 0.30, 0.20, 0.80, rows=24, smooth=False)
    for k in (1, -1):
        m.spike((k * 0.024, 0.135, 0), (k * 0.050, 0.175, 0), 0.007, REDM, (k * 0.004, -0.004, 0))
    thorn_guard(m, 0.062, 0.100, 0.0115)
    m.gem((0, 0.064, 0.011), Z, 0.015, 0.015, 0.007, REDM, diamond=True)
    m.gem((0, 0.064, -0.011), -Z, 0.015, 0.015, 0.007, REDM, diamond=True)
    m.grip(-0.062, 0.052, 0.0145, RED, BLACK)
    collar(m, -0.060, 0.0180, ASH)
    m.ring((0, -0.090, 0), Z, 0.022, 0.0065, COAL, 14)      # a shackle for a pommel, with a bit of its chain
    m.chain([(0.0, -0.108, 0.0), (0.004, -0.135, 0.0), (0.0, -0.165, 0.004)], ASH, 0.019, 0.0028)


@model
def oathchain_greatsword(m):
    # a headsman's sword: broad, square ended, with a cell door's bars let into the blade
    m.blade([(0.30, 0.036, 0.036), (0.40, 0.031, 0.031), (0.95, 0.040, 0.040), (1.16, 0.044, 0.044), (1.22, 0.026, 0.026), (1.235, 0.004, 0.004)], 0.015, COAL, COALE, None, 0.24, rows=24, smooth=False, tip_thick=0.6)
    for z in (1, -1):
        m.plate([(-0.021, 0.93), (0.021, 0.93), (0.023, 1.12), (0, 1.145), (-0.023, 1.12)], 0.002, BLACK, 0.0005, xf=shift((0, 0, z * 0.0060)))
        for x in (-0.0125, 0, 0.0125):
            m.tube([(x, 0.93, z * 0.0072), (x, 1.128, z * 0.0062)], 0.0026, REDM, 5)
        for y in (0.93, 1.03, 1.12):
            m.tube([(-0.023, y, z * 0.0076), (0.023, y, z * 0.0076)], 0.0032, ASH, 5)
        m.band([(0, y) for y in np.linspace(0.40, 0.88, 6)], leaf(0.12, 0.9, 0.0065)[::2][:6], lambda x, y, z=z: 0.0066, REDM, 0.0012) if z > 0 else m.tube([(0, 0.42, -0.0070), (0, 0.65, -0.0068), (0, 0.86, -0.0066)], [0.002, 0.006, 0.001], REDM, 6, flat=0.25, side=X)
    thorn_guard(m, 0.292, 0.145, 0.0140)
    m.turned([(0.019, 0.272), (0.030, 0.284), (0.030, 0.302), (0.018, 0.316)], COAL, 8, 0.65)
    m.grip(-0.060, 0.275, 0.0150, RED, BLACK, turns=13)
    s = [(0.021 * math.cos(a), 0.118 + 0.020 * a / TAU, 0.0185 * math.sin(a)) for a in np.linspace(0, 2 * TAU, 34)]
    m.chain(s, ASH, 0.017, 0.0023, 8)
    collar(m, -0.060, 0.0185, ASH)
    pommel(m, -0.086, 0.026, COAL, 0.8, 8)
    m.spike((0, -0.106, 0), (0, -0.150, 0), 0.010, REDM)


@model
def oathchain_shield(m):
    # a cell door: iron plate, a barred window and thorns along the rim
    out = [(-0.27, 0.36), (-0.13, 0.415), (0, 0.44), (0.13, 0.415), (0.27, 0.36), (0.295, 0.10), (0.25, -0.17), (0.14, -0.38), (0, -0.50), (-0.14, -0.38), (-0.25, -0.17), (-0.295, 0.10)]
    dome = lambda x, y: 0.070 - 0.75 * x * x - 0.10 * y * y
    r = reach_of(out)
    m.shell(r, dome, lambda q, a: COAL if q < 0.80 else RED, BLACK, ASH, 0.014, rings=7, seg=48)
    win = lambda x, y: dome(x, y) + 0.001
    for i in range(7):   # the window's dark back
        x = -0.12 + 0.04 * i
        m.band([(x, y) for y in np.linspace(0.02, 0.27, 5)], 0.0205, win, BLACK, 0.002)
    for x in (-0.105, -0.0525, 0, 0.0525, 0.105):
        m.band([(x, y) for y in np.linspace(0.01, 0.28, 6)], 0.0095, dome, ASH, 0.017)
    for y in (0.005, 0.285):
        m.band([(x, y) for x in np.linspace(-0.155, 0.155, 9)], 0.017, dome, COAL, 0.021, ASH)
    for x in (-0.150, 0.150):
        m.band([(x, y) for y in np.linspace(-0.008, 0.298, 6)], 0.015, dome, COAL, 0.019, ASH)
    m.band([(x, 0.145) for x in np.linspace(-0.145, 0.145, 9)], 0.010, dome, COAL, 0.020)
    # the lock
    m.turned([(0.070, 0), (0.070, 0.012), (0.060, 0.020), (0.012, 0.024)], [ASH, REDM, REDM], 8, xf=lambda p: np.array([p[0], p[2] - 0.145, 0.060 + p[1]]))
    m.plate(circle(0.016, 12), 0.006, BLACK, 0.001, xf=shift((0, -0.132, 0.084)))
    m.plate([(-0.008, -0.135), (0.008, -0.135), (0.015, -0.178), (-0.015, -0.178)], 0.006, BLACK, 0.001, xf=shift((0, 0, 0.084)))
    for k in (1, -1):
        for a in (0.62, 1.22, 1.85, 2.45):
            d = np.array([k * math.sin(a), math.cos(a)]) * r(a)
            m.spike((d[0], d[1], dome(*d)), (d[0] * 1.19, d[1] * 1.13, dome(*d) + 0.030), 0.014, REDM, (0, 0, -0.004), 6)
        for y in (-0.28, -0.36):
            m.dot(k * 0.055, y, dome, 0.010, ASH)
    m.chain([(-0.215, -0.05, 0.042), (-0.12, -0.115, 0.066), (-0.06, -0.135, 0.080)], ASH, 0.030, 0.0046)
    m.chain([(0.215, -0.05, 0.042), (0.12, -0.115, 0.066), (0.06, -0.135, 0.080)], ASH, 0.030, 0.0046)
    m.straps(dome, WINE, ASH)


# ================================================================ Warrior 3: Deepstone (the Deepdelver)
STONE, STONEE, BRASS, BRASSL = steel('#544d45'), steel('#a59a86'), steel('#a27d3d'), steel('#c49a52')
HORN, HORNT, RUST, DBROWN, GREEN = paint('#8a5a34', 0, .6), paint('#c79a62', 0, .55), leather('#6d452b'), leather('#3a2a20'), paint('#2f5a50')


def horn_guard(m, y, w, r, up=0.05):
    for k in (1, -1):
        P = curve([(0, y, 0), (k * w * 0.55, y - 0.012, 0), (k * w, y + up * 0.35, 0), (k * w * 1.06, y + up, 0)], 11)
        t = np.linspace(0, 1, 11)
        m.tube(P, [r * (1 - 0.92 * q ** 1.6) + 0.0006 for q in t], lambda i, j: HORNT if i > 6 else HORN, 8, side=Z)
        m.tube(P[3:5], [r * 1.08, r * 1.02], BRASSL, 8, side=Z)


@model
def deepstone_longsword(m):
    # broad and heavy towards the point, like a pick's blade
    m.blade([(0.07, 0.026, 0.026), (0.25, 0.024, 0.024), (0.58, 0.033, 0.033), (0.70, 0.032, 0.032), (0.84, 0.0, 0.0)], 0.014, STONE, STONEE, BRASS, 0.27, 0.17, 0.70, rows=24)
    for z in (1, -1):
        for y in (0.13, 0.15):
            m.plate([(-0.018, y), (0, y + 0.014), (0.018, y), (0, y + 0.007)], 0.003, BRASSL, 0.0008, xf=shift((0, 0, z * 0.0068)))
    horn_guard(m, 0.064, 0.092, 0.0155)
    m.turned([(0.019, 0.044), (0.027, 0.054), (0.027, 0.074), (0.020, 0.086)], BRASS, 8, 0.66)
    m.grip(-0.062, 0.048, 0.0145, RUST, DBROWN, turns=6)
    collar(m, -0.060, 0.0185, BRASSL)
    m.turned([(0.012, -0.066), (0.024, -0.076), (0.027, -0.090), (0.018, -0.106), (0.006, -0.110)], [BRASS, STONE, STONE, BRASS], 8, 0.8)


@model
def deepstone_greatsword(m):
    m.blade([(0.30, 0.036, 0.036), (0.42, 0.032, 0.032), (0.85, 0.046, 0.046), (1.05, 0.050, 0.050), (1.14, 0.040, 0.040), (1.25, 0.0, 0.0)], 0.017, STONE, STONEE, BRASS, 0.24, 0.13, 0.80, rows=26, smooth=False)
    for z in (1, -1):
        for y in (0.42, 0.60, 0.78, 0.96):   # brass bands riveted over the groove
            w = np.interp(y, [0.42, 0.85, 1.05], [0.022, 0.032, 0.035])
            m.plate([(-w, y - 0.004), (0, y + 0.012), (w, y - 0.004), (w, y + 0.010), (0, y + 0.028), (-w, y + 0.010)], 0.0036, BRASSL, 0.001, xf=shift((0, 0, z * 0.0078)))
    horn_guard(m, 0.292, 0.150, 0.0210, 0.085)
    m.turned([(0.020, 0.268), (0.032, 0.280), (0.032, 0.306), (0.022, 0.324)], BRASS, 8, 0.68)
    m.gem((0, 0.293, 0.021), Z, 0.012, 0.014, 0.006, GREEN)
    m.gem((0, 0.293, -0.021), -Z, 0.012, 0.014, 0.006, GREEN)
    m.grip(-0.060, 0.272, 0.0152, RUST, DBROWN, turns=12)
    collar(m, 0.110, 0.0190, BRASSL, 0.012)
    collar(m, -0.060, 0.0190, BRASSL)
    m.turned([(0.013, -0.066), (0.028, -0.078), (0.031, -0.094), (0.020, -0.114), (0.006, -0.118)], [BRASS, STONE, STONE, BRASS], 8, 0.8)


@model
def deepstone_shield(m):
    dome = lambda x, y: 0.085 - 0.30 * (x * x + y * y)
    m.shell(lambda a: 0.42, dome, lambda q, a: STONE if q > 0.80 else (RUST if int((a / TAU) * 16) % 2 else leather('#5f3b26')), DBROWN, BRASS, 0.017, rings=7, seg=48)
    m.band([(0.335 * math.sin(a), 0.335 * math.cos(a)) for a in np.linspace(0, TAU, 45)], 0.0085, dome, BRASSL, 0.007)
    for i in range(8):
        a = TAU * i / 8
        d = np.array([math.sin(a), math.cos(a)])
        m.band([d * t for t in np.linspace(0.10, 0.33, 7)], [0.016 - 0.006 * t for t in np.linspace(0, 1, 7)], dome, BRASS, 0.008)
        e = np.array([math.sin(a + TAU / 16), math.cos(a + TAU / 16)])
        m.dot(*(e * 0.375), dome, 0.012, BRASSL)
        m.dot(*(d * 0.375), dome, 0.012, BRASSL)
        m.dot(*(e * 0.23), dome, 0.009, STONEE)
    m.turned([(0.115, 0.0), (0.115, 0.012), (0.090, 0.018), (0.078, 0.045), (0.045, 0.062)], [BRASSL, STONE, STONE, STONE], 16, xf=lambda p: np.array([p[0], p[2], 0.074 + p[1]]))
    m.turned([(0.034, 0), (0.034, 0.012), (0.026, 0.016)], BRASSL, 12, xf=lambda p: np.array([p[0], p[2], 0.132 + p[1]]))
    m.spike((0, 0, 0.140), (0, 0.020, 0.225), 0.024, HORN, (0, -0.010, 0), 8, 7)
    for i in range(4):
        a = TAU * (i + 0.5) / 4
        d = np.array([math.sin(a), math.cos(a)])
        m.spike((d[0] * 0.085, d[1] * 0.085, 0.100), (d[0] * 0.130, d[1] * 0.130, 0.165), 0.013, HORNT, (d[0] * 0.012, d[1] * 0.012, 0), 7)
    m.straps(dome, RUST, BRASS)


# ================================================================ Warrior 4: Emberforged (the Vault Warden)
NIGHT, NIGHTE, GOLD, GOLDL = steel('#33363d'), steel('#6f747d'), steel('#b98a34'), steel('#e0b04a')
EMBER, FLAME, CRIM, DARK = light('#f2560f', 1.4), light('#ff9a20', 1.4), paint('#8e1c23'), leather('#1c1c21')


def wing_guard(m, y, w, h, thick, mat=None, trim=None):
    for k in (1, -1):
        m.plate([(0, y - h * 0.32), (k * w * 0.55, y - h * 0.18), (k * w, y + h * 0.62), (k * w * 0.80, y + h * 0.42), (k * w * 0.78, y + h * 0.80), (k * w * 0.55, y + h * 0.42), (k * w * 0.42, y + h * 0.60), (k * w * 0.25, y + h * 0.30), (0, y + h * 0.34)], thick, mat or GOLD, 0.0028, trim or GOLDL)


@model
def emberforged_longsword(m):
    m.blade([(0.07, 0.032, 0.032), (0.13, 0.026, 0.026), (0.60, 0.027, 0.027), (0.75, 0.023, 0.023), (0.88, 0.0, 0.0)], 0.014, NIGHT, GOLDL, EMBER, 0.22, 0.17, 0.74, rows=26, smooth=False)
    wing_guard(m, 0.066, 0.112, 0.062, 0.020)
    m.gem((0, 0.070, 0.010), Z, 0.014, 0.018, 0.008, CRIM)
    m.gem((0, 0.070, -0.010), -Z, 0.014, 0.018, 0.008, CRIM)
    m.grip(-0.062, 0.050, 0.0145, DARK, GOLD, turns=6)
    collar(m, -0.060, 0.0185, GOLDL)
    pommel(m, -0.087, 0.025, NIGHT, 0.75, 10)
    m.ring((0, -0.087, 0), Y, 0.0255, 0.0035, GOLDL, 14, 5, xf=lambda p: np.array([p[0], p[1], p[2] * 0.75]))
    m.spike((0, -0.106, 0), (0, -0.130, 0), 0.008, GOLDL)


@model
def emberforged_greatsword(m):
    # a flame-bladed sword, black with gold edges and embers down the middle
    ys = np.linspace(0.30, 1.30, 41)
    def side(y, ph):
        t = (y - 0.30) / 1.0
        w = np.interp(t, [0, 0.08, 0.75, 0.90, 1.0], [0.040, 0.034, 0.036, 0.024, 0.0])
        return w + 0.0085 * math.sin(t * TAU * 5.0 + ph) * ease(t / 0.15) * (1 - ease((t - 0.82) / 0.18))
    m.blade([(y, side(y, 0), side(y, 0)) for y in ys], 0.016, NIGHT, GOLDL, EMBER, 0.22, 0.15, 0.80, rows=41, smooth=False)
    for z in (1, -1):
        for y in (0.44, 0.62, 0.80, 0.98):
            m.plate([(-0.011, y), (0, y + 0.020), (0.011, y), (0, y - 0.020)], 0.003, GOLDL, 0.0008, xf=shift((0, 0, z * 0.0072)))
    wing_guard(m, 0.298, 0.175, 0.095, 0.024)
    m.gem((0, 0.306, 0.012), Z, 0.018, 0.025, 0.010, CRIM)
    m.gem((0, 0.306, -0.012), -Z, 0.018, 0.025, 0.010, CRIM)
    m.grip(-0.060, 0.270, 0.0150, DARK, GOLD, turns=11)
    collar(m, 0.110, 0.0190, GOLDL, 0.012)
    collar(m, -0.060, 0.0190, GOLDL)
    pommel(m, -0.090, 0.029, NIGHT, 0.75, 10)
    m.ring((0, -0.090, 0), Y, 0.0295, 0.004, GOLDL, 14, 5, xf=lambda p: np.array([p[0], p[1], p[2] * 0.75]))
    m.spike((0, -0.112, 0), (0, -0.142, 0), 0.010, GOLDL)


@model
def emberforged_shield(m):
    out = [(-0.29, 0.34), (-0.15, 0.36), (0, 0.45), (0.15, 0.36), (0.29, 0.34), (0.305, 0.08), (0.25, -0.18), (0.13, -0.38), (0, -0.52), (-0.13, -0.38), (-0.25, -0.18), (-0.305, 0.08)]
    r = reach_of(out)
    dome = lambda x, y: 0.080 - 0.42 * abs(x) ** 1.5 - 0.10 * y * y
    m.shell(r, dome, lambda q, a: NIGHT if q > 0.70 or abs(math.sin(a)) * q * r(a) < 0.0 else CRIM, DARK, GOLDL, 0.015, rings=8, seg=48)
    m.band([(math.sin(a) * r(a) * 0.72, math.cos(a) * r(a) * 0.72) for a in np.linspace(0, TAU, 49)], 0.0075, dome, GOLD, 0.008)
    # the vault's keyhole, with the fire behind it
    m.turned([(0.118, 0), (0.118, 0.014), (0.100, 0.022), (0.060, 0.024)], [GOLDL, NIGHT, NIGHT], 20, xf=lambda p: np.array([p[0], p[2] + 0.06, 0.066 + p[1]]))
    m.plate(circle(0.034, 14), 0.006, FLAME, 0.001, xf=shift((0, 0.078, 0.090)))
    m.plate([(-0.016, 0.066), (0.016, 0.066), (0.030, -0.012), (-0.030, -0.012)], 0.006, EMBER, 0.001, xf=shift((0, 0, 0.090)))
    m.ring((0, 0.06, 0.089), Z, 0.080, 0.006, GOLDL, 24, 5)
    for i in range(8):   # flames round the lock
        a = TAU * i / 8 + TAU / 16
        d = np.array([math.sin(a), math.cos(a)])
        s = np.array([d[1], -d[0]])
        L = 0.115 if i not in (3, 4) else 0.155
        m.band([d * (0.122 + L * t) + s * 0.016 * math.sin(t * 5) + (0, 0.06) for t in np.linspace(0, 1, 9)], [0.017 * (1 - t) ** 0.8 for t in np.linspace(0, 1, 9)], dome, GOLD, 0.008, GOLDL)
    for k in (1, -1):
        for x, y in ((0.235, 0.285), (0.262, 0.08), (0.215, -0.16), (0.11, -0.345)):
            m.dot(k * x, y, dome, 0.011, GOLDL)
    m.dot(0, 0.385, dome, 0.012, GOLDL)
    m.straps(dome, DARK, GOLD)


# ================================================================ Stalker 1: Gravewind dagger, Gravelink leafblade
MOSS, OLDB, OLDBL, WOOD = leather('#57683f'), steel('#9a7a47'), steel('#bd9a5e'), paint('#5a4632', 0, .85)


@model
def gravewind_dagger(m):
    m.blade([(0.052, 0.016, 0.013), (0.10, 0.021, 0.014), (0.20, 0.023, 0.014), (0.29, 0.012, 0.010), (0.33, 0.0, 0.0)], 0.009, IRON, EDGE, None, 0.45, spine=True, rows=16, bend=lambda y: 0.03 * max(0, (y - 0.16) / 0.17) ** 2)
    m.plate([(-0.040, 0.036), (0.030, 0.042), (0.034, 0.053), (0, 0.056), (-0.034, 0.053), (-0.050, 0.047)], 0.018, DIM, 0.003)
    m.grip(-0.050, 0.042, 0.0135, MOSS, HIDE, turns=5)
    m.turned([(0.012, -0.050), (0.018, -0.056), (0.019, -0.068), (0.010, -0.080)], [DIM, WOOD, WOOD], 10, 0.8)
    for z in (1, -1):
        m.turned([(0.005, 0), (0.005, 0.002), (0.002, 0.003)], EDGE, 6, xf=lambda p, z=z: np.array([p[0], p[2] - 0.066, z * (0.0145 + p[1])]))


@model
def gravelink_leafblade(m):
    m.blade([(0.065, 0.027, 0.027), (0.18, 0.021, 0.021), (0.42, 0.036, 0.036), (0.54, 0.032, 0.032), (0.70, 0.0, 0.0)], 0.013, IRON, EDGE, OLDB, 0.30, 0.15, 0.86, rows=26)
    m.plate([(-0.052, 0.046), (0.052, 0.046), (0.062, 0.060), (0.045, 0.072), (0.022, 0.066), (0, 0.078), (-0.022, 0.066), (-0.045, 0.072), (-0.062, 0.060)], 0.024, OLDB, 0.0035, OLDBL)
    m.gem((0, 0.060, 0.012), Z, 0.008, 0.008, 0.004, IRON)
    m.gem((0, 0.060, -0.012), -Z, 0.008, 0.008, 0.004, IRON)
    m.grip(-0.058, 0.048, 0.0142, MOSS, BROWN, turns=6)
    collar(m, -0.056, 0.0175, OLDBL)
    pommel(m, -0.082, 0.024, OLDB, 0.85, 12)
    m.ring((0, -0.082, 0), Y, 0.0242, 0.003, IRON, 14, 5, xf=lambda p: np.array([p[0], p[1], p[2] * 0.85]))


# ================================================================ Stalker 2: Gaolbreaker dagger, Ironlash scimitar
SHADE, SHADEE, VIO, VIOD, VIOG = steel('#2f2c38'), steel('#8d7fc0'), steel('#6e60a0'), leather('#453668'), light('#a98cff', 0.9)
IDARK, IBRASS, IBRASSL, ORANGE, IVORY = steel('#4a4d55'), steel('#c39343'), steel('#e2b45c'), paint('#c45a20'), paint('#e0d2b0')


@model
def gaolbreaker_dagger(m):
    m.blade([(0.050, 0.017, 0.012), (0.10, 0.018, 0.010), (0.22, 0.016, 0.009), (0.31, 0.010, 0.006), (0.37, 0.0, 0.0)], 0.009, SHADE, SHADEE, None, 0.36, spine=True, rows=18, bend=lambda y: -0.055 * (max(0, y - 0.05) / 0.32) ** 2 + 0.012 * math.sin((y - 0.05) / 0.32 * math.pi))
    for y, L in ((0.105, 0.020), (0.135, 0.017)):   # barbs on the back
        m.spike((0.012, y, 0), (0.012 + L, y - 0.014, 0), 0.0055, VIO, seg=5)
    for k, t in ((1, (0.052, 0.040)), (-1, (0.046, 0.082))):
        P = curve([(0, 0.045, 0), (k * 0.026, 0.046, 0), (k * t[0], t[1], 0)], 8)
        m.tube(P, [0.0082 * (1 - 0.85 * q) + 0.0006 for q in np.linspace(0, 1, 8)], VIO, 7, side=Z, flat=0.9)
    m.turned([(0.012, 0.034), (0.017, 0.040), (0.017, 0.050), (0.011, 0.058)], SHADE, 8, 0.7)
    m.gem((0, 0.046, 0.011), Z, 0.007, 0.009, 0.004, VIOG, diamond=True)
    m.gem((0, 0.046, -0.011), -Z, 0.007, 0.009, 0.004, VIOG, diamond=True)
    m.grip(-0.050, 0.038, 0.0132, VIOD, SHADE, turns=6)
    collar(m, -0.050, 0.0160, VIO, 0.008)
    m.spike((0, -0.052, 0), (0, -0.090, 0), 0.012, SHADE, seg=6)


@model
def ironlash_scimitar(m):
    b = lambda y: 0.105 * (max(0, y - 0.20) / 0.62) ** 1.9 - 0.012 * math.sin(min(max(y - 0.07, 0) / 0.4, 1) * math.pi)
    m.blade([(0.07, 0.022, 0.016), (0.30, 0.024, 0.016), (0.55, 0.036, 0.018), (0.66, 0.034, 0.016), (0.80, 0.0, 0.0)], 0.011, IDARK, steel('#b6bac2'), None, 0.42, spine=True, rows=26, bend=b)
    for z in (1, -1):   # brass inlay along the back
        P = [(0.004 + b(y), y, z * 0.0052) for y in np.linspace(0.12, 0.58, 12)]
        m.tube(P, [0.0036 * (1 - 0.9 * t ** 2) for t in np.linspace(0, 1, 12)], IBRASS, 5, flat=0.4, side=X)
    P = curve([(-0.052, 0.052, 0), (-0.03, 0.060, 0), (0, 0.062, 0), (0.05, 0.060, 0), (0.078, 0.078, 0)], 12)
    m.tube(P, [0.009] * 10 + [0.006, 0.002], IBRASS, 8, side=Z)
    m.tube(curve([(-0.050, 0.053, 0), (-0.066, 0.02, 0), (-0.056, -0.045, 0), (-0.020, -0.072, 0)], 12), 0.0058, IBRASSL, 7, side=Z)   # knuckle bow
    m.turned([(0.016, 0.046), (0.022, 0.054), (0.022, 0.068), (0.014, 0.080)], IBRASSL, 10, 0.62)
    m.grip(-0.056, 0.048, 0.0142, leather('#54362a'), IDARK, turns=6)
    m.turned([(0.016, -0.056), (0.022, -0.066), (0.021, -0.080), (0.008, -0.090)], [IBRASSL, IBRASS, IBRASS], 10, 0.85, xf=lambda p: p + np.array([0.004 * (-p[1] - 0.05) / 0.04, 0, 0]))
    m.turned([(0.0035, 0.0), (0.0075, -0.008), (0.0095, -0.050), (0.0070, -0.078)], [IVORY, ORANGE, ORANGE], 8, xf=shift((0.004, -0.092, 0)))   # tassel


# ================================================================ Stalker 3: Chitinhide dagger, Riftscale sabre
BRONZE, BRONZEE, PATINA, OLIVE = steel('#8a6640'), steel('#c19a62'), paint('#55806a', 0.2, 0.8), leather('#4c382a')
SEA, SEAL, FIN, FINL, PGOLD, SILVER = steel('#1f6e6c'), steel('#5fb0a2'), paint('#2c6496', 0, .7), paint('#5d9cc4', 0, .7), steel('#c9a65a'), steel('#8b9aa6')


@model
def chitinhide_dagger(m):
    # a warden's broad bronze dagger, green in the grooves
    m.blade([(0.050, 0.030, 0.030), (0.14, 0.025, 0.025), (0.26, 0.015, 0.015), (0.35, 0.0, 0.0)], 0.011, BRONZE, BRONZEE, PATINA, 0.26, 0.30, 0.80, rows=16)
    m.plate([(-0.048, 0.026), (-0.030, 0.040), (0.030, 0.040), (0.048, 0.026), (0.052, 0.036), (0.034, 0.056), (0, 0.062), (-0.034, 0.056), (-0.052, 0.036)], 0.020, BRONZE, 0.003, BRONZEE)
    m.grip(-0.050, 0.040, 0.0135, OLIVE, BRONZE, turns=5)
    m.turned([(0.014, -0.048), (0.024, -0.054), (0.026, -0.062), (0.020, -0.072), (0.006, -0.077)], [BRONZEE, BRONZE, PATINA, BRONZE], 12, 0.85)
    for z in (1, -1):
        for x in (-0.026, 0.026):
            m.gem((x, 0.046, z * 0.010), Z * z, 0.005, 0.005, 0.0035, PATINA, seg=7)


@model
def riftscale_sabre(m):
    b = lambda y: 0.060 * (max(0, y - 0.15) / 0.68) ** 2
    m.blade([(0.07, 0.023, 0.017), (0.30, 0.024, 0.017), (0.60, 0.022, 0.015), (0.74, 0.016, 0.010), (0.84, 0.0, 0.0)], 0.011, SEA, SILVER, None, 0.42, spine=True, rows=24, bend=b)
    # a fish's fin along the back
    n = 8
    root = [(b(y) + 0.008, y) for y in np.linspace(0.12, 0.47, n)]
    tips = [(x + 0.004 + 0.046 * math.sin(math.pi * (i + 1.3) / (n + 1.0)), y + 0.040) for i, (x, y) in enumerate(root)]
    edge = []
    for i in range(n):
        edge.append(tips[i])
        if i < n - 1:   # the skin sags between the spines
            edge.append((lerp((tips[i][0] + tips[i + 1][0]) / 2, root[i + 1][0], 0.28), (tips[i][1] + tips[i + 1][1]) / 2 - 0.004))
    m.plate([root[0]] + edge + [(root[-1][0], root[-1][1] + 0.03)] + root[:0:-1], 0.0045, FIN, 0.0012, FINL)
    for (x, y), t in zip(root, tips):
        m.tube([(x, y, 0), ((x + t[0]) / 2 + 0.002, (y + t[1]) / 2 - 0.003, 0), (t[0] + 0.003, t[1] + 0.004, 0)], [0.0042, 0.0034, 0.0010], PGOLD, 5)
    for z in (1, -1):   # scales near the guard
        for i in range(5):
            for x in ((-0.008, 0.006) if i % 2 else (-0.0015,)):
                y = 0.095 + 0.017 * i
                m.gem((x + b(y), y, z * 0.0050), Z * z, 0.0075, 0.0105, 0.0022, SEAL if (i + (x > 0)) % 2 else SEA, seg=7)
    m.plate([(0.0, 0.048), (0.040, 0.044), (0.078, 0.066), (0.050, 0.066), (0.030, 0.074), (0, 0.076), (-0.030, 0.074), (-0.056, 0.060), (-0.040, 0.046)], 0.022, SEA, 0.003, PGOLD)
    P = curve([(-0.046, 0.056, 0), (-0.068, 0.015, 0), (-0.056, -0.046, 0), (-0.018, -0.072, 0)], 12)
    m.tube(P, 0.0055, PGOLD, 7, side=Z)
    for i in range(3):
        a, c = P[2 + 2 * i], P[4 + 2 * i]
        m.plate([(a[0], a[1]), ((a[0] + c[0]) / 2 - 0.024, (a[1] + c[1]) / 2 - 0.012), (c[0], c[1])], 0.004, FIN, 0.001)
    m.grip(-0.056, 0.048, 0.0142, leather('#2a3438'), PGOLD, turns=6)
    m.turned([(0.016, -0.056), (0.021, -0.066), (0.019, -0.080), (0.006, -0.090)], [PGOLD, SEA, SEA], 10, 0.85)
    for k in (-1, 0, 1):
        m.spike((k * 0.007, -0.080, 0), (k * 0.026, -0.112 + abs(k) * 0.008, 0), 0.0055, FIN, seg=5)


# ================================================================ Stalker 4: Ashstalker dagger, Pyreborn crossblade
BLOOD, BLOODD, AGOLD, AGOLDL = steel('#84222a'), steel('#4e1519'), steel('#c8922f'), steel('#eab84c')
PBLACK, PGREY = steel('#37333a'), steel('#5a555d')


@model
def ashstalker_dagger(m):
    # a fang: crimson, gold along the cutting edge, with gold thorns on its back
    b = lambda y: -0.040 * (max(0, y - 0.05) / 0.33) ** 2 + 0.014 * math.sin((y - 0.05) / 0.33 * math.pi)
    m.blade([(0.050, 0.018, 0.014), (0.12, 0.024, 0.013), (0.20, 0.022, 0.011), (0.30, 0.013, 0.007), (0.38, 0.0, 0.0)], 0.011, BLOOD, AGOLDL, EMBER, 0.30, 0.16, 0.66, spine=True, rows=20, bend=b)
    for y, L in ((0.10, 0.026), (0.145, 0.022), (0.19, 0.018)):
        m.spike((b(y) + 0.009, y, 0), (b(y) + 0.011 + L, y + 0.024, 0), 0.0065, AGOLDL, (0.003, -0.003, 0), 6)
    for k in (1, -1):
        m.spike((0, 0.050, 0), (k * 0.062, 0.080, 0), 0.0105, AGOLD, (k * 0.006, -0.012, 0), 8, 8)
    m.turned([(0.012, 0.032), (0.019, 0.040), (0.019, 0.050), (0.012, 0.060)], BLOODD, 8, 0.75)
    m.gem((0, 0.045, 0.013), Z, 0.008, 0.010, 0.005, FLAME, diamond=True)
    m.gem((0, 0.045, -0.013), -Z, 0.008, 0.010, 0.005, FLAME, diamond=True)
    m.grip(-0.050, 0.036, 0.0134, DARK, BLOOD, turns=6)
    collar(m, -0.050, 0.0165, AGOLDL, 0.008)
    for k in (1, -1):
        m.spike((k * 0.004, -0.050, 0), (k * 0.016, -0.090, 0), 0.0085, AGOLD, (k * 0.007, 0, 0), 6)


@model
def pyreborn_crossblade(m):
    m.blade([(0.07, 0.030, 0.030), (0.14, 0.024, 0.024), (0.52, 0.029, 0.029), (0.64, 0.027, 0.027), (0.78, 0.0, 0.0)], 0.013, PBLACK, AGOLDL, EMBER, 0.22, 0.20, 0.80, rows=24, smooth=False)
    # the sun from the breastplate, for a guard
    for z in (1, -1):
        m.plate(star(10, 0.021, 0.036), 0.006, AGOLDL, 0.0015, xf=shift((0, 0.066, z * 0.012)))
        m.gem((0, 0.066, z * 0.014), Z * z, 0.014, 0.014, 0.007, AGOLD, seg=12)
    tube_guard(m, [(-0.100, 0.066), (-0.05, 0.066), (0, 0.066), (0.05, 0.066), (0.100, 0.066)], 0.0110, PBLACK)
    for k in (1, -1):
        m.turned([(0.012, -0.004), (0.0145, 0.0), (0.012, 0.004)], AGOLDL, 10, xf=lambda p, k=k: np.array([k * 0.062 + p[1], 0.066 + p[0], p[2]]))
        for dy, L in ((0.018, 0.024), (0, 0.030), (-0.018, 0.024)):
            m.spike((k * 0.094, 0.066 + dy * 0.3, 0), (k * (0.100 + L), 0.066 + dy * 1.5, 0), 0.0070, light('#ff9a30', 0.7), seg=6)
    m.grip(-0.060, 0.056, 0.0145, DARK, AGOLD, turns=6)
    collar(m, -0.058, 0.0185, AGOLDL)
    pommel(m, -0.083, 0.023, PBLACK, 0.8, 10)
    m.gem((0, -0.083, 0.017), Z, 0.011, 0.011, 0.005, EMBER)
    m.gem((0, -0.083, -0.017), -Z, 0.011, 0.011, 0.005, EMBER)


# ================================================================ Arcanist staves
PALE, INDIGO, LILAC, TIMBER, TIMBERL, ROPE, RUNES = light('#62b8f0', 1.1), paint('#454a70'), paint('#9a9cc6'), paint('#6b4e38', 0, .85), paint('#8a6a4c', 0, .85), paint('#9a7a4e', 0, .9), paint('#8b919a', 0, .8)


def shaft(m, y0, y1, r, mat, wob=0.0, mat2=None, n=33, seg=8):
    """A staff's pole, a little crooked, but straight and thinner where the wound grip covers it."""
    P, R = [], []
    for y in np.linspace(y0, y1, n):
        away = ease((abs(y) - 0.10) / 0.12)
        P.append((wob * away * math.sin(y * 6), y, wob * away * math.cos(y * 5)))
        R.append(r * (0.86 + 0.14 * away) * (1 - 0.10 * abs(y)) * (1 + (0.06 * away * math.sin(y * 27) if wob else 0)))
    m.tube(P, R, (lambda i, j: mat2 if j % 4 == 0 else mat) if mat2 else mat, seg)
    return np.array(P)


@model
def cairnlight_staff(m):
    P = shaft(m, -0.72, 0.72, 0.0165, TIMBER, 0.006, TIMBERL)
    e = P[-1]
    # a crook that carries a grave light
    C = curve([e - (0, 0.02, 0), e + (0.030, 0.10, 0), e + (0.020, 0.235, 0), e + (-0.075, 0.300, 0), e + (-0.155, 0.225, 0), e + (-0.140, 0.140, 0)], 24)
    m.tube(C, [0.0165 * (1 - 0.72 * t ** 1.5) for t in np.linspace(0, 1, 24)], lambda i, j: TIMBERL if j % 4 == 0 else TIMBER, 8, side=Z)
    c = e + (-0.062, 0.170, 0)
    m.turned([(0.004, -0.056), (0.030, -0.026), (0.039, 0.004), (0.028, 0.034), (0.004, 0.058)], PALE, 6, xf=shift(c))
    for a in (0, TAU / 3, 2 * TAU / 3):
        q = lambda p, a=a: turn_y(a)(p) + c
        m.tube(curve([(0.006, -0.075, 0), (0.044, -0.030, 0), (0.049, 0.020, 0), (0.030, 0.052, 0)], 9), [0.0065, 0.006, 0.0055, 0.005, 0.0045, 0.004, 0.0035, 0.0028, 0.001], TIMBER, 6, xf=q)
    m.tube(curve([e + (0.026, 0.085, 0), e + (-0.02, 0.078, 0), c + (0, -0.070, 0)], 7), 0.009, TIMBER, 7)
    for y in (0.60, 0.635, 0.67):
        m.turned([(0.0185, -0.011), (0.0215, 0), (0.0185, 0.011)], LILAC if y != 0.635 else INDIGO, 9, xf=shift((P[-2][0], y, P[-2][2])))
    for k, (x, y, L) in enumerate(((0.030, 0.60, 0.10), (-0.026, 0.60, 0.14), (0.004, 0.60, 0.17))):   # rune stones on cords
        z = 0.018 if k == 2 else 0.0
        m.tube([(x * 0.7, y, z), (x, y - L * 0.5, z + 0.004), (x, y - L, z + 0.004)], 0.0020, ROPE, 5)
        m.plate([(q[0] * 0.8, q[1]) for q in circle(0.019, 9)], 0.010, RUNES, 0.003, xf=shift((x, y - L - 0.015, z + 0.004)))
        for s in (1, -1):
            m.plate([(-0.0015, -0.010), (0.0015, -0.010), (0.0015, 0.000), (0.007, 0.008), (0.005, 0.010), (0, 0.004), (-0.005, 0.010), (-0.007, 0.008), (-0.0015, 0.000)], 0.002, PALE, 0.0004, xf=shift((x, y - L - 0.015, z + 0.004 + s * 0.0055)))
    m.grip(-0.090, 0.090, 0.0168, INDIGO, LILAC, turns=8, flat=1.0, swell=0.04)
    m.turned([(0.017, -0.70), (0.020, -0.71), (0.019, -0.75), (0.006, -0.775)], RUNES, 8, xf=shift((P[0][0], 0, P[0][2])))


PIRON, PIRONL, PRED, PPAPER, PVIO, WAX = steel('#4d5058'), steel('#7d818a'), paint('#7a2430'), paint('#d8caa6'), light('#9462f0', 1.2), paint('#e4d8ba', 0, .7)


@model
def penitent_staff(m):
    m.tube([(0, -0.74, 0), (0, 0.76, 0)], 0.0125, PIRON, 8)
    for y in (-0.60, -0.36, 0.30, 0.52):
        m.turned([(0.0135, -0.014), (0.0195, -0.006), (0.0195, 0.006), (0.0135, 0.014)], PIRONL, 8, xf=shift((0, y, 0)))
    m.grip(-0.11, 0.11, 0.0150, PRED, PIRON, turns=10, flat=1.0, swell=0.03)
    # a thorned halo with a soul light in a cage
    c = np.array([0, 0.915, 0])
    m.ring(c, Z, 0.150, 0.0095, PIRONL, 32, 7)
    m.ring(c, Z, 0.128, 0.0045, PRED, 28, 5)
    for i in range(9):
        a = math.radians(-120 + 30 * i)
        d = np.array([math.sin(a), math.cos(a), 0])
        m.spike(c + d * 0.150, c + d * (0.215 if i % 2 == 0 else 0.190), 0.0095, PIRON, seg=6)
    m.turned([(0.0135, 0.70), (0.026, 0.725), (0.026, 0.745), (0.016, 0.775)], PIRONL, 8)
    m.turned([(0.004, 0.850), (0.030, 0.880), (0.038, 0.915), (0.028, 0.950), (0.004, 0.980)], PVIO, 8)
    for i in range(6):
        m.tube(curve([(0.010, 0.795, 0), (0.046, 0.860, 0), (0.052, 0.915, 0), (0.040, 0.970, 0), (0.006, 1.015, 0)], 11), 0.0040, PIRON, 5, xf=turn_y(TAU * i / 6))
    m.ring((0, 0.915, 0), Y, 0.052, 0.0045, PIRONL, 18, 5)
    m.turned([(0.012, 0.770), (0.020, 0.790), (0.012, 0.806)], PIRONL, 8)
    m.tube([(0, 1.005, 0), (0, 1.068, 0)], 0.0055, PIRON, 6)
    for k in (1, -1):   # candles and prayer strips
        x = k * 0.082
        m.turned([(0.006, 0.735), (0.022, 0.742), (0.022, 0.750), (0.013, 0.752)], PIRONL, 8, xf=shift((x, 0, 0)))
        m.tube(curve([(0, 0.715, 0), (k * 0.05, 0.712, 0), (x, 0.738, 0)], 7), 0.0055, PIRON, 6)
        m.turned([(0.0115, 0.750), (0.0120, 0.775 + 0.012 * k), (0.0095, 0.782 + 0.012 * k)], WAX, 8, xf=shift((x, 0, 0)))
        m.turned([(0.002, 0.783 + 0.012 * k), (0.0055, 0.793 + 0.012 * k), (0.001, 0.812 + 0.012 * k)], light('#ffc56a', 1.4), 6, xf=shift((x, 0, 0)))
    for x, y, L, z in ((0.014, 0.51, 0.17, 0.012), (-0.016, 0.51, 0.13, 0.010), (0.0, 0.51, 0.21, -0.018)):
        P = [(x * (1 + t), y - L * t, z + 0.010 * math.sin(t * 5)) for t in np.linspace(0, 1, 7)]
        m.tube(P, 0.0125, PPAPER, square=True, flat=0.10, side=X)
        m.plate(circle(0.0075, 8), 0.006, PRED, 0.0015, xf=shift((x * 1.12, y - L * 0.12, z + 0.0055)))
    m.spike((0, -0.735, 0), (0, -0.80, 0), 0.0125, PIRONL)


TEAL, TEALL, TEALD, GLOWT, BARK, BARKL, GILL = paint('#1f6468', 0, .8), paint('#3f8f86', 0, .8), paint('#123a44', 0, .85), light('#30d8c0', 1.0), paint('#4f3a2a', 0, .88), paint('#6d523a', 0, .88), paint('#b9d6c0', 0, .8)


@model
def deepglow_staff(m):
    P = shaft(m, -0.72, 0.74, 0.0180, BARK, 0.007, BARKL)
    e = P[-1]
    def cap(c, r, h, tilt=0.0, spots=7, seed=0):
        """A glowing mushroom."""
        ca, sa = math.cos(tilt), math.sin(tilt)
        X_ = lambda p: np.array([p[0] * ca - p[1] * sa, p[0] * sa + p[1] * ca, p[2]]) + c
        m.turned([(r * 0.18, -h * 0.12), (r * 0.80, -h * 0.20), (r, -h * 0.06), (r * 0.97, h * 0.10), (r * 0.80, h * 0.50), (r * 0.50, h * 0.84), (r * 0.18, h)], [GILL, GLOWT, TEALL, TEAL, TEAL, TEAL], 18 if r > 0.06 else 10, xf=X_)
        for i in range(spots):
            a, q = i * 2.4 + seed, 0.35 + 0.55 * ((i * 0.618 + 0.4) % 1)
            y = np.interp(q, [0.18, 0.50, 0.80, 0.97], [1, 0.84, 0.50, 0.10]) * h
            n = unit((math.cos(a) * 1.5 * q * q, 1.15 - q, math.sin(a) * 1.5 * q * q))
            s = r * (0.13 if i % 2 else 0.09)
            m.gem(np.array([math.cos(a) * r * q, y, math.sin(a) * r * q]) + n * r * 0.02, n, s, s, s * 0.45, GLOWT, up=(0.3, 0.2, 0.9), seg=7, xf=X_)
    top = e + (0, 0.20, 0)
    m.tube(curve([e - (0, 0.03, 0), e + (0.012, 0.08, 0), top], 8), [0.019, 0.018, 0.017, 0.017, 0.018, 0.020, 0.022, 0.024], paint('#a9b79a', 0, .85), 9)
    cap(top, 0.130, 0.120, 0.08, 14, 0.5)
    m.turned([(0.030, 0.10), (0.044, 0.085), (0.026, 0.115)], GILL, 12, xf=shift(e))
    for (x, y, z, r, h, t, s) in ((-0.075, 0.075, 0.015, 0.050, 0.045, 0.45, 1), (0.066, 0.020, -0.012, 0.040, 0.038, -0.45, 3)):
        m.tube(curve([e + (0, y - 0.09, 0), e + (x * 0.7, y - 0.06, z), e + (x, y, z)], 7), 0.0085, paint('#a9b79a', 0, .85), 7)
        cap(e + (x, y, z), r, h, t, 5, s)
    for i, (y, a, L) in enumerate(((0.58, 0.4, 0.060), (0.55, 2.6, 0.048), (0.61, 4.4, 0.052), (-0.62, 1.2, 0.045), (-0.60, 3.8, 0.040))):   # crystals growing out of the wood
        d = np.array([math.cos(a), 0.9, math.sin(a)])
        q = P[np.argmin(abs(P[:, 1] - y))]
        m.tube([q, q + unit(d) * L * 0.65, q + unit(d) * L], [0.0085, 0.0090, 0.0008], GLOWT if i % 2 == 0 else TEALL, 5)
    R = [(0.0215 * math.cos(a), lerp(0.16, 0.50, a / (3 * TAU)), 0.0215 * math.sin(a)) for a in np.linspace(0, 3 * TAU, 40)]   # a root wound round the shaft
    m.tube(np.array(R) + np.array([[np.interp(p[1], P[:, 1], P[:, 0]), 0, np.interp(p[1], P[:, 1], P[:, 2])] for p in R]), 0.0060, TEALD, 6)
    m.grip(-0.095, 0.095, 0.0175, TEALD, TEALL, turns=8, flat=1.0, swell=0.03)
    m.turned([(0.018, -0.69), (0.021, -0.71), (0.018, -0.75), (0.005, -0.775)], BARKL, 8, xf=shift((P[0][0], 0, P[0][2])))


CHAR, CHARL, CGOLD, CGOLDL = paint('#2c272b', 0, .85), paint('#453d42', 0, .85), steel('#c8902f'), steel('#eab650')


@model
def cinderweave_staff(m):
    P = shaft(m, -0.72, 0.74, 0.0160, CHAR, 0.004, CHARL)
    for i, t in enumerate(np.linspace(0.06, 0.94, 9)):      # fire in the cracks of the charred wood
        if 0.42 < t < 0.60:
            continue
        a = i * 2.2
        q = [P[int(t * 32)] + (math.cos(a + 5 * s) * 0.0155, 0.055 * s, math.sin(a + 5 * s) * 0.0155) for s in np.linspace(-0.5, 0.5, 6)]
        m.tube(q, [0.0008, 0.0030, 0.0038, 0.0034, 0.0026, 0.0008], EMBER, 5)
    m.turned([(0.017, 0.66), (0.024, 0.675), (0.020, 0.690), (0.020, 0.715), (0.036, 0.742), (0.040, 0.760), (0.022, 0.772)], [CGOLD, CGOLD, CGOLDL, CGOLD, CGOLDL, CGOLD], 12)
    # a crown of gold flames round a burning heart
    c = np.array([0, 0.885, 0])
    m.turned([(0.004, -0.085), (0.036, -0.045), (0.050, 0.000), (0.036, 0.048), (0.016, 0.090), (0.002, 0.125)], [EMBER, EMBER, FLAME, FLAME, FLAME], 7, xf=shift(c))
    for i in range(6):
        big = i % 2 == 0
        h = 0.265 if big else 0.185
        C = curve([(0.030, 0.750, 0), (0.078, 0.800, 0), (0.092, 0.750 + h * 0.55, 0), (0.060 if big else 0.080, 0.750 + h * 0.80, 0), (0.078 if big else 0.108, 0.750 + h, 0)], 13)
        w = [0.0145 * (1 - t) ** 0.7 + 0.0008 for t in np.linspace(0, 1, 13)]
        m.tube(C, w, CGOLDL if big else CGOLD, 7, flat=0.55, side=None, xf=turn_y(TAU * i / 6))
    m.ring((0, 0.805, 0), Y, 0.079, 0.0060, CGOLD, 24, 6)
    for i in range(6):
        m.gem(turn_y(TAU * (i + 0.5) / 6)((0.083, 0.805, 0)), turn_y(TAU * (i + 0.5) / 6)(X), 0.0085, 0.0085, 0.006, EMBER, diamond=True)
    m.grip(-0.095, 0.095, 0.0165, paint('#6e2018', 0, .85), CGOLD, turns=7, flat=1.0, swell=0.03)
    for y in (-0.105, 0.105):
        collar(m, y, 0.0215, CGOLDL, 0.012, 1.0)
    m.turned([(0.017, -0.66), (0.024, -0.675), (0.022, -0.72), (0.004, -0.79)], [CGOLDL, CGOLD, CGOLD], 8)


# ================================================================ Cleric maces
def haft(m, y0, y1, r, mat, cap_mat):
    m.tube([(0, y0, 0), (0, y1, 0)], r, mat, 9)
    collar(m, 0.075, r * 1.45, cap_mat, 0.012, 1.0)


@model
def cairnlight_mace(m):
    CAIRN, CAIRNL, BRZ = paint('#767b86', 0, .85), paint('#9aa0ab', 0, .85), steel('#a8925c')
    haft(m, -0.10, 0.44, 0.0135, TIMBER, BRZ)
    # a carved stone from the barrow, bound to the haft
    A = lambda r, y, s=0.0: [(r * (1 + 0.05 * math.sin(3 * a + y * 40)) * math.cos(a + s), y, r * (1 + 0.05 * math.sin(3 * a + y * 40)) * math.sin(a + s)) for a in np.linspace(0, TAU, 9, endpoint=False)]
    m.loft([A(0.034, 0.445), A(0.058, 0.468), A(0.064, 0.515), A(0.060, 0.560), A(0.036, 0.590)], CAIRN)
    for y, r in ((0.466, 0.061), (0.566, 0.060)):
        m.ring((0, y, 0), Y, r, 0.0065, BRZ, 20, 6)
    for i in range(4):
        q = turn_y(TAU * i / 4)
        m.tube([(0.061, 0.462, 0), (0.0685, 0.515, 0), (0.060, 0.572, 0)], 0.0062, BRZ, 5, xf=q)
        t = turn_y(TAU * (i + 0.5) / 4)
        rune = [(-0.003, -0.026), (0.003, -0.026), (0.003, -0.002), (0.018, 0.016), (0.013, 0.021), (0, 0.007), (-0.013, 0.021), (-0.018, 0.016), (-0.003, -0.002)]
        m.plate(rune, 0.006, PALE, 0.001, xf=lambda p, t=t: t((p[0], p[1] + 0.515, 0.0635 + p[2])))
    m.turned([(0.030, 0.585), (0.024, 0.602), (0.010, 0.610)], BRZ, 9)
    m.turned([(0.015, 0.405), (0.024, 0.418), (0.024, 0.436), (0.036, 0.448)], BRZ, 9)
    m.grip(-0.080, 0.068, 0.0142, INDIGO, LILAC, turns=8, flat=1.0, swell=0.06)
    m.turned([(0.015, -0.080), (0.022, -0.090), (0.022, -0.104), (0.010, -0.116)], BRZ, 9)


@model
def oathbound_mace(m):
    SILV, SILVE, OGOLD, OGOLDL, OBLUE = steel('#98a1ad'), steel('#cdd4dc'), steel('#c8963a'), steel('#e8bd58'), paint('#24508f')
    haft(m, -0.10, 0.44, 0.0125, SILV, OGOLDL)
    fl = [(0.010, 0.425), (0.034, 0.440), (0.066, 0.490), (0.072, 0.512), (0.060, 0.532), (0.040, 0.566), (0.010, 0.585)]
    for i in range(7):   # seven flanges
        q = turn_y(TAU * i / 7)
        m.plate(fl, 0.0095, SILV, 0.0032, SILVE, xf=q)
    m.turned([(0.020, 0.420), (0.028, 0.430), (0.026, 0.505), (0.028, 0.580), (0.018, 0.592)], OBLUE, 14)
    for y in (0.426, 0.585):
        m.ring((0, y, 0), Y, 0.028, 0.0055, OGOLDL, 18, 6)
    # the crescent and orb of the breastplate on top
    c = np.array([0, 0.655, 0])
    m.turned([(0.016, 0.590), (0.011, 0.604), (0.012, 0.612)], OGOLD, 10)
    n = 17
    T = np.linspace(-0.40 * TAU, 0.40 * TAU, n)
    m.tube([c + (0.044 * math.sin(t), -0.044 * math.cos(t), 0) for t in T], [0.0125 * math.cos(t / 0.40 / TAU * math.pi / 2) ** 0.8 + 0.0008 for t in T], OGOLDL, 8, side=Z, flat=1.1)
    m.turned([(0.002, -0.018), (0.013, -0.012), (0.018, 0), (0.013, 0.012), (0.002, 0.018)], OGOLDL, 10, xf=shift(c + (0, 0.004, 0)))
    m.grip(-0.080, 0.068, 0.0140, OBLUE, OGOLD, turns=8, flat=1.0, swell=0.06)
    m.turned([(0.014, -0.080), (0.022, -0.088), (0.024, -0.102), (0.014, -0.116), (0.005, -0.122)], [OGOLDL, SILV, SILV, OGOLDL], 10)


@model
def skullshaman_mace(m):
    BONE, BONED, SHORN, STEALC, SRED, FUR, SOCK = paint('#d9cba4', 0, .75), paint('#a8946c', 0, .8), paint('#5b3c28', 0, .6), light('#3fb0a8', 0.6), paint('#8a2822'), paint('#2b1f18'), paint('#17120f')
    P = [(0.004 * math.sin(t * 5) * ease((t - 0.35) * 4), lerp(-0.10, 0.45, t), 0) for t in np.linspace(0, 1, 14)]
    m.tube(P, [0.0130, 0.0130, 0.0130, 0.0130, 0.013, 0.013, 0.013, 0.013, 0.013, 0.0132, 0.0138, 0.0145, 0.016, 0.019], BONED, 9)
    # a horned beast's skull looks out over the striking side
    top = np.array([0, 0.505, 0])
    def head(p):   # a skull shaped from a ball: heavy brow, muzzle towards -X
        x, y, z = p
        f = max(0.0, -x)
        return top + np.array([x * 0.060 - 0.050 * f ** 1.5, y * 0.055 - 0.022 * f * f + 0.010 * (1 - f), z * 0.048 * (1 - 0.42 * f ** 1.5)])
    A = np.linspace(0, TAU, 16, endpoint=False)
    m.loft([[head((math.sin(e) * math.cos(a), -math.cos(e), math.sin(e) * math.sin(a))) for a in A] for e in np.linspace(0.12, math.pi - 0.12, 11)], BONE)
    for k in (1, -1):
        m.gem(head((-0.52, 0.30, k * 0.80)) + (0, 0, k * 0.001), (-0.55, 0.15, k), 0.0155, 0.0150, 0.0045, SOCK, seg=10)
        m.gem(head((-0.52, 0.30, k * 0.80)) + (-0.002, 0, k * 0.004), (-0.55, 0.15, k), 0.0062, 0.0062, 0.0035, STEALC, seg=7)
        m.gem(head((-0.985, -0.02, k * 0.17)), (-1, 0.2, k * 0.6), 0.0055, 0.0075, 0.002, SOCK, seg=6)
        m.tube(curve([top + (0.010, 0.035, k * 0.030), top + (0.022, 0.066, k * 0.072), top + (0.004, 0.115, k * 0.092), top + (-0.030, 0.150, k * 0.078)], 12), [0.0150 * (1 - t) ** 0.75 + 0.0008 for t in np.linspace(0, 1, 12)], lambda i, j: BONE if i > 8 else SHORN, 8)
        m.tube([head((-0.35, 0.62, k * 0.62)), head((-0.72, 0.52, k * 0.50))], [0.009, 0.006], BONE, 7)   # brow
        for i, f in enumerate((0.95, 0.78, 0.60, 0.42)):
            b = head((-f, -0.42, k * 0.36))
            m.spike(b + (0, 0.006, 0), b + (-0.003, -0.026 if i == 0 else -0.017, 0), 0.0058, BONE, seg=5, n=4)
    for i in range(3):   # spikes down the back of the skull
        b = head((0.55 + 0.35 * (i > 0), 0.70 - 0.62 * i, 0))
        m.spike(b, b + (0.034, 0.012 - 0.010 * i, 0), 0.0095, STEALC if i == 1 else BONED, seg=6)
    m.turned([(0.020, 0.425), (0.034, 0.438), (0.032, 0.452), (0.022, 0.462)], FUR, 12)
    for i in range(12):
        q = turn_y(TAU * i / 12)
        m.spike((0.024, 0.446, 0), (0.047, 0.405 - 0.010 * (i % 2), 0), 0.009, FUR, (0.006, 0.004, 0), 5, 4, xf=q)
    for i, (x, z, L) in enumerate(((0.020, 0.010, 0.13), (-0.014, 0.018, 0.10), (0.006, -0.022, 0.12))):   # red cloth and beads
        m.tube([(x * (1 + t), 0.425 - L * t, z * (1 + t) + 0.006 * math.sin(6 * t)) for t in np.linspace(0, 1, 6)], [0.011, 0.012, 0.012, 0.011, 0.009, 0.004], SRED, square=True, flat=0.12, side=unit((z, 0, -x)))
    for y in (0.16, 0.18, 0.20):
        m.turned([(0.0140, -0.008), (0.0185, 0), (0.0140, 0.008)], (SRED, BONE, SRED)[round((y - 0.16) / 0.02)], 9, xf=shift((0.002, y, 0)))
    m.grip(-0.080, 0.078, 0.0142, SHORN, FUR, turns=8, flat=1.0, swell=0.06)
    m.turned([(0.015, -0.080), (0.023, -0.092), (0.021, -0.108), (0.008, -0.118)], BONE, 9)


@model
def templar_mace(m):
    TGOLD, TGOLDL, TDARK, TRED, RUBY = steel('#c08c30'), steel('#efc868'), steel('#8a6422'), paint('#a81e24'), light('#d8202c', 0.45)
    haft(m, -0.10, 0.44, 0.0130, TDARK, TGOLDL)
    fl = [(0.012, 0.415), (0.040, 0.428), (0.050, 0.462), (0.082, 0.500), (0.060, 0.520), (0.058, 0.556), (0.038, 0.578), (0.012, 0.590)]
    for i in range(6):
        m.plate(fl, 0.0110, TGOLD, 0.0034, TGOLDL, xf=turn_y(TAU * i / 6))
    m.turned([(0.020, 0.410), (0.032, 0.424), (0.028, 0.440), (0.030, 0.500), (0.028, 0.565), (0.032, 0.580), (0.024, 0.594)], [TGOLDL, TGOLD, TRED, TRED, TGOLD, TGOLDL], 12)
    for i in range(6):
        n = turn_y(TAU * (i + 0.5) / 6)
        m.gem(n((0.030, 0.500, 0)), n(X), 0.0085, 0.0150, 0.007, RUBY, diamond=True)
    # a crown with a ruby in it
    m.turned([(0.026, 0.590), (0.034, 0.600), (0.034, 0.614), (0.028, 0.618)], [TGOLDL, TGOLD, TGOLDL], 12)
    for i in range(6):
        m.spike((0.031, 0.610, 0), (0.040, 0.655 if i % 2 else 0.642, 0), 0.0078, TGOLDL, (-0.001, 0, 0), 6, 4, xf=turn_y(TAU * i / 6))
    m.turned([(0.012, 0.610), (0.023, 0.622), (0.022, 0.636), (0.008, 0.656)], RUBY, 8)
    for y in (0.20, 0.30):
        m.turned([(0.0135, -0.012), (0.0195, -0.004), (0.0195, 0.004), (0.0135, 0.012)], TGOLDL, 10, xf=shift((0, y, 0)))
    m.grip(-0.080, 0.068, 0.0142, TRED, TGOLDL, turns=7, flat=1.0, swell=0.06)
    m.turned([(0.015, -0.080), (0.025, -0.090), (0.026, -0.102), (0.014, -0.116)], [TGOLDL, TGOLD, TGOLD], 10)
    m.gem((0, -0.114, 0), -Y, 0.011, 0.011, 0.008, RUBY, up=Z)


# ================================================================ The Buried Court (section 4), one family for every class
RSTEEL, RSTEELE, RBLACK, RWINE = steel('#4a484c'), steel('#c8c2b8'), steel('#242226'), leather('#4c1822')
BONEP, BONEL, CANDLE, ERMINE = paint('#c4b698', 0.05, 0.5), paint('#e6dcc4', 0.05, 0.4), light('#ffb050', 1.0), paint('#e4ddd0', 0, .95)


def crown(m, c, z, R, r, mat):
    """The kings' mark in wire, lying in the X-Y plane at height z in front of c."""
    at = lambda x, y: np.array([c[0] + x * R, c[1] + y * R, z])
    for y in (-0.62, -0.40):
        m.tube([at(x, y - 0.10 * (1 - x * x)) for x in (-0.74, 0, 0.74)], r, mat, 5)
    T = ((-0.95, 0.38), (-0.36, -0.02), (-0.52, 0.66), (-0.17, 0.02), (0, 0.95), (0.17, 0.02), (0.52, 0.66), (0.36, -0.02), (0.95, 0.38))
    m.tube([at(-0.74, -0.40), *[at(x, y) for x, y in T], at(0.74, -0.40)], r * 0.9, mat, 5)


def shard(m, base, d, r, L, mat, xf=None, seg=5):
    """A cut thorn of metal or bone pointing along d."""
    base, d = np.asarray(base, float), unit(d)
    a = unit(np.cross(d, (0.31, 0.52, 0.79)))
    b = np.cross(d, a)
    m.loft([[base + d * L * k + (a * math.cos(q) + b * math.sin(q)) * r * w for q in np.linspace(0, TAU, seg, endpoint=False)]
            for k, w in ((-0.08, 0.7), (0.0, 0.85), (0.55, 1.0), (1.0, 0.03))], mat, xf)


def thorn_guard(m, y, w, r, up):
    """A cross-guard whose arms sweep up into silver thorns."""
    for k in (1, -1):
        P = curve([(0, y, 0), (k * w * 0.5, y - 0.006, 0), (k * w, y + up * 0.45, 0)], 9)
        m.tube(P, [r * (1 - 0.35 * t) for t in np.linspace(0, 1, 9)], RSTEEL, 8, flat=0.85, side=Z)
        shard(m, P[-1], (k * 0.55, 1, 0), r * 0.85, up * 1.15, RSTEELE)
        shard(m, P[5], (k * 0.20, 1, 0), r * 0.60, up * 0.70, RSTEELE)


@model
def throneguard_longsword(m):
    # the queen's own guard: a dark straight blade with silver edges and a line of candlelight down the middle
    m.blade([(0.07, 0.031, 0.031), (0.12, 0.026, 0.026), (0.62, 0.029, 0.029), (0.74, 0.025, 0.025), (0.89, 0.0, 0.0)], 0.013, RSTEEL, RSTEELE, CANDLE, 0.20, 0.17, 0.74, rows=26, smooth=False)
    thorn_guard(m, 0.062, 0.098, 0.0120, 0.055)
    m.turned([(0.020, 0.046), (0.027, 0.054), (0.027, 0.074), (0.020, 0.086)], RBLACK, 8, 0.66)
    for z in (1, -1):
        crown(m, (0, 0.064), z * 0.0190, 0.0155, 0.0014, RSTEELE)
    m.grip(-0.062, 0.050, 0.0145, RWINE, RSTEELE, turns=6)
    collar(m, -0.060, 0.0185, RSTEELE)
    m.turned([(0.010, -0.066), (0.024, -0.078), (0.026, -0.090), (0.016, -0.106), (0.004, -0.120)], [RBLACK, RSTEEL, RSTEEL, RSTEELE], 6, 0.8)


@model
def throneguard_greatsword(m):
    # a slab of a sword, a hand and a half wide, cut off aslant: one long edge, a thorned back with pieces broken
    # out of it, and candlelight burning down the middle
    back = [(0.33, 0.128), (0.62, 0.132), (0.635, 0.104), (0.68, 0.134), (0.93, 0.140), (0.945, 0.108), (1.00, 0.142), (1.30, 0.150), (1.60, 0.156)]
    edge = [(0.33, -0.120), (0.40, -0.146), (0.76, -0.150), (0.775, -0.128), (0.80, -0.152), (1.22, -0.166), (1.34, -0.120), (1.60, 0.154)]
    side = lambda P, y: float(np.interp(y, [q[0] for q in P], [q[1] for q in P]))
    ys = sorted({q[0] for q in back + edge})
    mid = lambda y: (side(back, y) + side(edge, y)) / 2
    half = lambda y: (side(back, y) - side(edge, y)) / 2
    m.blade([(y, half(y), half(y)) for y in ys], 0.030, RSTEEL, RSTEELE, CANDLE, 0.24, 0.13, 0.66, bend=mid, rows=16, smooth=False, tip_thick=0.6)
    for y in (0.50, 0.79, 1.10, 1.27):   # thorns down the back
        shard(m, (side(back, y) - 0.012, y, 0), (1, 0.75, 0), 0.0130, 0.075, RSTEELE)
    for z in (1, -1):
        for y in (0.58, 0.72, 0.86, 1.00):   # bars over the light, like a lantern's
            m.plate([(mid(y) - 0.034, y), (mid(y), y + 0.026), (mid(y) + 0.034, y), (mid(y), y + 0.008)], 0.0050, RSTEELE, 0.0012, xf=shift((0, 0, z * 0.0145)))
        crown(m, (0.004, 0.415), z * 0.0170, 0.0380, 0.0030, RSTEELE)
    # the block that holds the blade, and its arms
    m.plate([(-0.135, 0.330), (-0.100, 0.375), (0.100, 0.375), (0.140, 0.330), (0.100, 0.292), (-0.100, 0.292)], 0.046, RBLACK, 0.007, RSTEEL)
    thorn_guard(m, 0.300, 0.205, 0.0200, 0.105)
    for z in (1, -1):
        for x in (-0.062, 0.0, 0.062):
            shard(m, (x, 0.333, z * 0.020), (0, 0.1, z), 0.0100, 0.030, RSTEELE)
    m.turned([(0.021, 0.262), (0.033, 0.274), (0.033, 0.296), (0.024, 0.306)], RBLACK, 8, 0.68)
    m.grip(-0.060, 0.268, 0.0152, RWINE, RSTEELE, turns=12)
    for i in range(12):   # a twist of fur where the hands part
        a = TAU * i / 12
        m.spike((0.014 * math.cos(a), 0.116, 0.014 * math.sin(a)), (0.027 * math.cos(a), 0.088, 0.025 * math.sin(a)), 0.0062, ERMINE, seg=5)
    collar(m, 0.118, 0.0195, RSTEELE, 0.010)
    collar(m, -0.060, 0.0190, RSTEELE)
    m.turned([(0.013, -0.066), (0.031, -0.080), (0.035, -0.096), (0.021, -0.118), (0.010, -0.128), (0.001, -0.175)], [RBLACK, RSTEEL, RSTEEL, RBLACK, RSTEELE], 6, 0.8)


@model
def throneguard_shield(m):
    out = [(-0.28, 0.33), (-0.14, 0.37), (0, 0.46), (0.14, 0.37), (0.28, 0.33), (0.30, 0.08), (0.24, -0.20), (0.12, -0.40), (0, -0.54), (-0.12, -0.40), (-0.24, -0.20), (-0.30, 0.08)]
    r = reach_of(out)
    dome = lambda x, y: 0.080 - 0.42 * abs(x) ** 1.5 - 0.10 * y * y
    m.shell(r, dome, lambda q, a: RSTEEL if q > 0.74 else paint('#4c1420', 0.2, 0.6), RWINE, RSTEELE, 0.015, rings=7, seg=44)
    m.band([(math.sin(a) * r(a) * 0.75, math.cos(a) * r(a) * 0.75) for a in np.linspace(0, TAU, 49)], 0.0070, dome, RSTEELE, 0.008)
    c = np.array([0, 0.03])
    pts = [(-0.150, 0.075), (-0.205, 0.235), (-0.085, 0.140), (0, 0.300), (0.085, 0.140), (0.205, 0.235), (0.150, 0.075)]   # the crown, over the empty seat
    for p, q in zip(pts, pts[1:]):
        m.band([np.array(p) + (np.array(q) - np.array(p)) * t for t in np.linspace(0, 1, 6)], 0.0105, dome, RSTEELE, 0.010)
    for y in (0.062, 0.036):
        m.band([(x, y - 0.014 * (1 - (x / 0.15) ** 2)) for x in np.linspace(-0.155, 0.155, 11)], 0.0085, dome, RSTEELE, 0.010)
    for x, y in pts[1::2]:
        m.dot(x, y, dome, 0.0165, RSTEELE)
    m.band([(0, y) for y in np.linspace(-0.09, -0.40, 9)], [0.0135 * (1 - 0.7 * t) for t in np.linspace(0, 1, 9)], dome, RSTEELE, 0.010)   # a sword under it, point down
    m.band([(x, -0.135) for x in np.linspace(-0.065, 0.065, 5)], 0.0085, dome, RSTEELE, 0.010)
    m.turned([(0.066, 0), (0.066, 0.012), (0.052, 0.020), (0.046, 0.022)], [RSTEELE, RSTEEL, RSTEELE], 6, xf=lambda p: np.array([p[0], p[2] - 0.045, 0.074 + p[1]]))
    m.turned([(0.046, 0.018), (0.038, 0.034), (0.004, 0.050)], [RSTEELE, CANDLE], 6, xf=lambda p: np.array([p[0], p[2] - 0.045, 0.074 + p[1]]))
    for k in (1, -1):
        for x, y in ((0.235, 0.285), (0.262, 0.08), (0.210, -0.18), (0.10, -0.365)):
            m.dot(k * x, y, dome, 0.011, RSTEELE)
        for x, y, L in ((0.255, 0.320, 0.085), (0.150, 0.368, 0.065)):   # silver thorns along the upper rim
            shard(m, (k * x, y, dome(x, y)), (k * 0.35, 1, 0.1), 0.0125, L, RSTEELE)
    shard(m, (0, 0.445, dome(0, 0.445)), (0, 1, 0.1), 0.0150, 0.095, RSTEELE)
    m.straps(dome, RWINE, RSTEEL)


@model
def nighthound_dagger(m):
    # a hound's fang as long as a forearm, set in dark iron and bound with fur
    TOOTH, TOOTHE, HGREY = paint('#c8bca0', 0.05, 0.45), paint('#ece2ca', 0.05, 0.35), steel('#4a4442')
    bend = lambda y: -0.060 * (max(0, y - 0.05) / 0.34) ** 1.8 + 0.010 * math.sin(min(max(y - 0.05, 0) / 0.34, 1) * math.pi)
    m.blade([(0.050, 0.024, 0.018), (0.10, 0.025, 0.017), (0.22, 0.019, 0.013), (0.32, 0.010, 0.007), (0.39, 0.0, 0.0)], 0.014, TOOTH, TOOTHE, None, 0.34, spine=True, rows=20, bend=bend)
    for z in (1, -1):   # a crack of candlelight along the fang
        q = np.linspace(0.085, 0.27, 9)
        m.tube([(bend(y) + 0.003 * math.sin(y * 95), y, z * (0.0068 - 0.010 * (y - 0.085))) for y in q], [0.0006, 0.0017, 0.0022, 0.0020, 0.0022, 0.0018, 0.0015, 0.0011, 0.0004], CANDLE, 5, flat=0.5, side=X)
    for k, L in ((1, 0.055), (-1, 0.042)):   # two smaller teeth make the guard
        P = curve([(0, 0.048, 0), (k * L * 0.7, 0.047, 0), (k * L, 0.047 + L * 0.75, 0)], 8)
        m.tube(P, [0.0085 * (1 - 0.9 * t ** 1.4) + 0.0005 for t in np.linspace(0, 1, 8)], TOOTH, 7, side=Z)
    m.turned([(0.013, 0.035), (0.021, 0.040), (0.022, 0.054), (0.016, 0.064)], HGREY, 8, 0.72)
    m.grip(-0.050, 0.034, 0.0135, leather('#4c1822'), HGREY, turns=6)
    collar(m, -0.050, 0.0165, HGREY, 0.008)
    m.turned([(0.012, -0.054), (0.018, -0.062), (0.016, -0.074), (0.005, -0.080)], HGREY, 8, 0.85)
    for i in range(10):
        a = TAU * i / 10
        m.spike((0.009 * math.cos(a), -0.072, 0.008 * math.sin(a)), (0.021 * math.cos(a), -0.112 - 0.012 * (i % 2), 0.018 * math.sin(a)), 0.0062, leather('#2a2422') if i % 3 else leather('#4e4038'), seg=5)


@model
def blackscale_thornblade(m):
    # a black blade with a row of bone thorns set down its back
    b = lambda y: 0.030 * (max(0, y - 0.15) / 0.68) ** 2
    m.blade([(0.07, 0.024, 0.018), (0.30, 0.025, 0.018), (0.58, 0.027, 0.017), (0.72, 0.020, 0.012), (0.85, 0.0, 0.0)], 0.012, RBLACK, RSTEELE, CANDLE, 0.20, 0.16, 0.66, spine=True, rows=24, bend=b)
    for i, (y, L) in enumerate(((0.150, 0.050), (0.215, 0.064), (0.285, 0.072), (0.360, 0.070), (0.435, 0.062), (0.510, 0.050), (0.585, 0.038))):
        shard(m, (b(y) + 0.008, y, 0), (0.62, 1, 0.10 * (-1) ** i), 0.0088 - 0.0004 * i, L, BONEP if i % 2 else BONEL)
    m.plate([(0.0, 0.046), (0.046, 0.044), (0.084, 0.076), (0.050, 0.070), (0.030, 0.078), (0, 0.082), (-0.030, 0.074), (-0.060, 0.050), (-0.040, 0.044)], 0.022, RSTEEL, 0.003, RSTEELE)
    P = curve([(-0.050, 0.052, 0), (-0.070, 0.012, 0), (-0.058, -0.048, 0), (-0.018, -0.072, 0)], 12)
    m.tube(P, 0.0058, RSTEEL, 7, side=Z)
    for i in (3, 5, 7):
        shard(m, P[i], (-1, 0.25, 0), 0.0055, 0.028, BONEP)
    for z in (1, -1):
        m.gem((0.004, 0.062, z * 0.011), Z * z, 0.0095, 0.0120, 0.006, CANDLE, diamond=True)
    m.grip(-0.056, 0.048, 0.0142, leather('#4c1822'), RSTEELE, turns=6)
    m.turned([(0.016, -0.056), (0.021, -0.066), (0.018, -0.082), (0.004, -0.098)], [RSTEELE, RSTEEL, RSTEELE], 6, 0.85)


@model
def candlewake_staff(m):
    WOOD, GOLDW, GOLDL, WAX, FLAME = leather('#3a2620'), steel('#b88c48'), steel('#ecd090'), paint('#e4d8bc', 0, .55), light('#ffb850', 1.5)

    def candle(x, y, z, r, L):
        m.turned([(r * 0.6, -0.014), (r * 1.7, -0.004), (r * 1.8, 0.004), (r * 1.0, 0.006)], GOLDW, 10, xf=shift((x, y, z)))
        m.turned([(r * 1.05, 0.004), (r * 0.92, L * 0.5), (r * 1.04, L * 0.93), (r * 0.6, L), (r * 0.1, L * 0.97)], WAX, 9, xf=shift((x, y, z)))
        for q in (0.4, 2.5, 4.4):   # wax that ran down
            m.tube([(x + math.cos(q) * r * 0.95, y + L * k, z + math.sin(q) * r * 0.95) for k in (0.95, 0.75, 0.45 + 0.1 * math.sin(q * 3))], [r * 0.20, r * 0.24, r * 0.30], WAX, 5)
        m.turned([(r * 0.10, L), (r * 0.52, L + r * 0.9), (r * 0.40, L + r * 1.9), (0.0004, L + r * 3.6)], FLAME, 7, xf=shift((x, y, z)))

    P = shaft(m, -0.72, 0.70, 0.0155, WOOD, 0.003)
    m.turned([(0.017, 0.630), (0.024, 0.645), (0.021, 0.660), (0.021, 0.685), (0.034, 0.706), (0.020, 0.728), (0.020, 0.752), (0.012, 0.764)], GOLDW, 10)
    # a branched candlestick: one tall candle, four on arms, and a gold ring behind them like a crown
    candle(0, 0.782, 0, 0.0170, 0.110)
    for k in (1, -1):
        for w, y, L in ((0.082, 0.790, 0.074), (0.148, 0.836, 0.056)):
            Q = curve([(0, 0.735 - 0.02 * (w > 0.1), 0), (k * w * 0.6, 0.722 - 0.02 * (w > 0.1), 0), (k * w, y - 0.045, 0), (k * w, y - 0.010, 0)], 9)
            m.tube(Q, [0.0085 - 0.0004 * i for i in range(9)], GOLDW, 7, side=Z)
            candle(k * w, y, 0, 0.0130 if w < 0.1 else 0.0115, L)
    c = np.array([0, 0.868, -0.012])
    T = np.linspace(math.radians(-150), math.radians(150), 33)
    m.tube([c + (0.112 * math.sin(a), 0.128 * math.cos(a), 0) for a in T], 0.0048, GOLDL, 6, side=Z)
    for a in np.linspace(-1.2, 1.2, 5):
        d = np.array([math.sin(a), math.cos(a) * 1.1, 0])
        shard(m, c + d * 0.114, d, 0.0075, 0.046 if abs(a) > 0.1 else 0.064, GOLDL)
    m.grip(-0.095, 0.095, 0.0162, paint('#5c1a28', 0, .85), GOLDL, turns=8, flat=1.0, swell=0.03)
    for y in (-0.105, 0.105):
        collar(m, y, 0.0210, GOLDW, 0.012, 1.0)
    for y in (0.30, 0.46):
        m.turned([(0.0165, -0.012), (0.0215, 0), (0.0165, 0.012)], GOLDW, 9, xf=shift((P[24 if y < 0.4 else 27][0], y, P[24 if y < 0.4 else 27][2])))
    m.turned([(0.016, -0.68), (0.022, -0.695), (0.018, -0.735), (0.003, -0.800)], GOLDW, 6)


@model
def lampkeeper_mace(m):
    # a hearth on a haft: an iron cage of white arches with the fire kept in
    WGOLD, WGOLDL, IVORYW, FIRE, FIREL = steel('#c89a48'), steel('#f2d28c'), paint('#e6dfd0', 0.2, 0.5), light('#ff8420', 1.4), light('#ffc050', 1.5)
    haft(m, -0.10, 0.43, 0.0132, leather('#6c4834'), WGOLDL)
    m.turned([(0.014, 0.400), (0.026, 0.414), (0.022, 0.428), (0.044, 0.446), (0.052, 0.456), (0.044, 0.466)], [WGOLDL, WGOLD, WGOLD, WGOLDL, WGOLD], 12)
    m.turned([(0.004, 0.462), (0.028, 0.478), (0.034, 0.505), (0.024, 0.545), (0.010, 0.575), (0.002, 0.592)], [FIRE, FIRE, FIREL, FIREL, FIREL], 8)
    arch = [(0.038, 0.452), (0.062, 0.470), (0.079, 0.512), (0.064, 0.560), (0.030, 0.592), (0.012, 0.600), (0.012, 0.588), (0.030, 0.576), (0.050, 0.548), (0.057, 0.512), (0.048, 0.480), (0.034, 0.466)]
    for i in range(6):
        q = turn_y(TAU * i / 6)
        m.plate(arch, 0.0125, IVORYW, 0.0030, WGOLDL, xf=q)
        m.spike((0.074, 0.512, 0), (0.096, 0.516, 0), 0.0085, WGOLDL, seg=6, xf=q)
        t = turn_y(TAU * (i + 0.5) / 6)
        m.tube([t((0.046, 0.462, 0)), t((0.030, 0.500, 0)), t((0.018, 0.545, 0))], [0.0075, 0.0060, 0.0008], FIRE, 6)
    m.ring((0, 0.512, 0), Y, 0.0600, 0.0050, WGOLD, 24, 6)
    m.turned([(0.014, 0.590), (0.026, 0.598), (0.024, 0.610), (0.010, 0.618)], WGOLDL, 10)
    m.turned([(0.006, 0.614), (0.013, 0.630), (0.009, 0.652), (0.001, 0.678)], [FIRE, FIREL, FIREL], 7)
    for y in (0.20, 0.30):
        m.turned([(0.0135, -0.010), (0.0190, 0), (0.0135, 0.010)], WGOLDL, 10, xf=shift((0, y, 0)))
    m.grip(-0.080, 0.068, 0.0142, paint('#7c2c1c', 0, .85), WGOLDL, turns=7, flat=1.0, swell=0.06)
    m.turned([(0.015, -0.080), (0.025, -0.090), (0.026, -0.102), (0.014, -0.116)], [WGOLDL, WGOLD, WGOLD], 10)
    m.gem((0, -0.114, 0), -Y, 0.011, 0.011, 0.008, FIRE, up=Z)


# ================================================================ the fort's guards (armour: characters/authoring/build_uniforms.py)
FBLUE, FRED, FGOLD, FSTEEL, FDARK = paint('#20386a'), paint('#5a212a'), steel('#b38b3e'), steel('#7d868e'), steel('#4d545b')
ASHWOOD, OAK, OAKD = leather('#6b4a30'), paint('#7d5836'), paint('#5a3d26')


def fort_star(m, dome, r, x0=0.0, y0=0.0, mat=FGOLD, w=0.30):
    """The four-pointed star of Fort Aldmere, raised in the middle, on a shield's face."""
    P = [((r if i % 2 == 0 else r * w) * math.sin(TAU * i / 8), (r if i % 2 == 0 else r * w) * math.cos(TAU * i / 8)) for i in range(8)]
    m.loft([[(x0 + x * k, y0 + y * k, dome(x0 + x * k, y0 + y * k) + h) for x, y in P] for k, h in ((1.0, -0.004), (1.0, 0.004), (0.04, 0.012))], mat)


@model
def watch_halberd(m):
    m.turned([(0.006, -0.66), (0.015, -0.645), (0.0165, -0.60), (0.0150, -0.595), (0.0150, 0.98)], [FDARK, FDARK, FDARK, ASHWOOD], 8)
    m.grip(-0.10, 0.10, 0.0172, HIDE, OAKD, turns=6, flat=1.0, swell=0.03, seg=8)
    m.turned([(0.0165, 0.90), (0.0215, 0.91), (0.0215, 1.17), (0.0165, 1.19), (0.012, 1.20)], [FGOLD, FDARK, FGOLD, FDARK], 8)
    for z in (-1, 1):   # langets down the shaft
        m.plate([(-0.008, 0.72), (0.008, 0.72), (0.010, 0.92), (-0.010, 0.92)], 0.005, FDARK, 0.001, xf=shift((0, 0, z * 0.0165)))
    # the axe: a crescent with a cut in its back, the hook behind it, and a long four-sided point
    axe = [(-0.012, 1.150), (-0.055, 1.140), (-0.105, 1.190), (-0.150, 1.240), (-0.176, 1.165), (-0.184, 1.080), (-0.172, 0.990), (-0.138, 0.900), (-0.105, 0.965), (-0.055, 1.005), (-0.012, 0.995)]
    m.plate(axe, 0.013, FSTEEL, 0.005, EDGE)
    m.plate([(0.012, 1.120), (0.055, 1.112), (0.098, 1.070), (0.122, 1.010), (0.088, 1.038), (0.050, 1.050), (0.012, 1.040)], 0.012, FSTEEL, 0.004, EDGE)
    m.turned([(0.010, 1.18), (0.017, 1.22), (0.021, 1.28), (0.010, 1.40), (0.0015, 1.50)], [FDARK, FSTEEL, FSTEEL, EDGE], 4, 0.8)
    m.turned([(0.0172, 0.835), (0.026, 0.850), (0.027, 0.885), (0.0172, 0.90)], FBLUE, 8)
    for i in range(6):   # a short blue tassel under the head
        n = turn_y(TAU * i / 6)
        m.spike(n((0.021, 0.855, 0)), n((0.030, 0.765 - 0.012 * (i % 2), 0)), 0.0085, FBLUE, tuple(n((0.006, 0, 0))), 5, 4)


@model
def watch_shield(m):
    dome = lambda x, y: 0.060 - 0.30 * (x * x + y * y)
    m.shell(lambda a: 0.33, dome, lambda q, a: OAK if q < 0.78 else FBLUE, OAKD, FSTEEL, 0.015, rings=5, seg=28)
    for x in (-0.19, -0.115, 0.115, 0.19):   # seams between the boards
        h = math.sqrt(0.252 ** 2 - x * x)
        m.band([(x, y) for y in np.linspace(-h, h, 6)], 0.004, dome, OAKD, 0.0015)
    m.band([(0.255 * math.sin(t), 0.255 * math.cos(t)) for t in np.linspace(0, TAU, 33)], 0.009, dome, FGOLD, 0.004)
    fort_star(m, lambda x, y: dome(x, y) + 0.003, 0.215, w=0.36)
    m.turned([(0.080, 0.0), (0.080, 0.007), (0.062, 0.011), (0.054, 0.030), (0.034, 0.045), (0.008, 0.051)], [FDARK, FSTEEL, FSTEEL, FSTEEL, FSTEEL], 16, xf=lambda p: np.array([p[0], p[2], 0.058 + p[1]]))
    for i in range(8):
        a = TAU * (i + 0.5) / 8
        m.dot(0.292 * math.sin(a), 0.292 * math.cos(a), dome, 0.0075, FGOLD, seg=6)
    m.straps(dome, BROWN, FDARK)


@model
def veteran_shield(m):
    out = [(-0.255, 0.315), (-0.13, 0.330), (0, 0.345), (0.13, 0.330), (0.255, 0.315), (0.262, 0.12), (0.238, -0.08), (0.165, -0.27), (0.075, -0.40), (0, -0.465), (-0.075, -0.40), (-0.165, -0.27), (-0.238, -0.08), (-0.262, 0.12)]
    dome = lambda x, y: 0.072 - 0.85 * x * x - 0.10 * y * y
    r = reach_of(out)
    m.shell(r, dome, lambda q, a: FBLUE if (math.sin(a) > 0) == (math.cos(a) > 0) else FRED, HIDE, FSTEEL, 0.014, rings=4, seg=32)
    m.band([(0, y) for y in np.linspace(-0.44, 0.33, 12)], 0.011, dome, FGOLD, 0.004)
    m.band([(x, 0) for x in np.linspace(-0.245, 0.245, 11)], 0.011, dome, FGOLD, 0.004)
    fort_star(m, lambda x, y: dome(x, y) + 0.004, 0.165)
    for a in np.linspace(0, TAU, 12, endpoint=False) + 0.26:
        m.dot(0.90 * r(a) * math.sin(a), 0.90 * r(a) * math.cos(a), dome, 0.0070, FGOLD, seg=6)
    m.straps(dome, BROWN, FDARK)


# ================================================================ Spears and pikes of the shops and the wild
# The fist sits a quarter of the way up; scripts/polearm_modifier.gd slides the shaft through it.
PINE, DRIFT = paint('#b48a58'), paint('#8c7d6a')
BRONZE, IRON, COLD = paint('#a67c3e', 0.6, 0.45), paint('#59616b', 0.65, 0.55), paint('#9fb3bf', 0.65, 0.4)
GLASSD, GLASSM, GLASSL = light('#2f8f96', 0.25), light('#63c9c6', 0.35), light('#d6fbf4', 0.5)
NAVY, SILVER = paint('#26324a', 0.0, 0.6), paint('#b9c4cc', 0.7, 0.35)


def shaft(m, top, wood, wrap, cord, butt, r=0.0168, foot=-0.46):
    """A straight shaft from its shod foot up to `top`, bound where the hands go."""
    m.turned([(0.003, foot - 0.045), (0.011, foot - 0.02), (r + 0.0025, foot), (r + 0.0025, foot + 0.05), (r, foot + 0.056), (r, foot + 0.4), (r, top)], [butt, butt, butt, butt, wood, wood], 10)
    m.grip(-0.09, 0.09, r + 0.0016, wrap, cord, turns=7, flat=1.0, swell=0.03, seg=10)
    m.grip(0.40, 0.56, r + 0.0014, wrap, cord, turns=6, flat=1.0, swell=0.02, seg=10)


def socket(m, y, steel, trim, r=0.0168, h=0.11):
    """The head's socket over the top of the shaft, with a pin through it."""
    m.turned([(r, y - 0.004), (r + 0.006, y), (r + 0.006, y + 0.012), (r + 0.003, y + 0.016), (r, y + h), (0.009, y + h + 0.03)], [trim, trim, trim, steel, steel], 10)
    m.turned([(0.001, -0.024), (0.005, -0.021), (0.005, 0.021), (0.001, 0.024)], trim, 6, xf=lambda p: np.array([p[0], y + 0.045 + p[2], p[1]]))


@model
def plain_spear(m):
    shaft(m, 1.12, PINE, HIDE, OAKD, IRON)
    socket(m, 1.06, IRON, IRON)
    m.blade([(1.17, 0.014, 0.014), (1.20, 0.034, 0.034), (1.25, 0.048, 0.048), (1.33, 0.034, 0.034), (1.41, 0.0005, 0.0005)], 0.015, FSTEEL, EDGE, bevel=0.45, rows=14)


@model
def leaf_spear(m):
    shaft(m, 1.08, ASHWOOD, BROWN, HIDE, BRONZE)
    socket(m, 1.02, BRONZE, OAKD)
    m.blade([(1.13, 0.014, 0.014), (1.18, 0.042, 0.042), (1.25, 0.064, 0.064), (1.32, 0.056, 0.056), (1.40, 0.028, 0.028), (1.47, 0.0005, 0.0005)], 0.018, BRONZE, EDGE, core=OAKD, fuller=0.16, fuller_end=0.75, bevel=0.35, rows=18)
    m.turned([(0.0175, 0.93), (0.0235, 0.94), (0.0235, 0.97), (0.0175, 0.98)], FRED, 10)


@model
def lugged_spear(m):
    shaft(m, 1.08, ASHWOOD, HIDE, FDARK, FDARK)
    socket(m, 1.00, FSTEEL, FGOLD, h=0.15)
    for sx in (-1, 1):   # the lugs that stop a boar, swept a little forward
        m.plate([(sx * 0.012, 1.085), (sx * 0.052, 1.094), (sx * 0.096, 1.140), (sx * 0.090, 1.100), (sx * 0.056, 1.056), (sx * 0.012, 1.052)], 0.010, FSTEEL, 0.003, EDGE)
    m.blade([(1.16, 0.017, 0.017), (1.20, 0.048, 0.048), (1.24, 0.056, 0.056), (1.36, 0.039, 0.039), (1.45, 0.022, 0.022), (1.51, 0.0005, 0.0005)], 0.017, FSTEEL, EDGE, core=FDARK, fuller=0.2, fuller_end=0.7, bevel=0.35, rows=20)


@model
def bodkin_spear(m):
    shaft(m, 1.10, DRIFT, OAKD, HIDE, IRON)
    socket(m, 1.04, IRON, FDARK)
    m.turned([(0.013, 1.15), (0.018, 1.18), (0.031, 1.22), (0.024, 1.28), (0.012, 1.40), (0.001, 1.52)], [IRON, IRON, FSTEEL, FSTEEL, EDGE], 4)
    for i in range(5):   # rawhide lashed under the head
        m.ring((0, 1.005 - i * 0.012, 0), Y, 0.0185, 0.0046, HIDE, 12, 5)


@model
def awl_pike(m):
    shaft(m, 1.02, OAK, FRED, OAKD, FDARK)
    socket(m, 0.96, FDARK, FGOLD)
    m.turned([(0.014, 1.075), (0.060, 1.082), (0.064, 1.087), (0.060, 1.092), (0.014, 1.102)], [FDARK, FSTEEL, FSTEEL, FDARK], 18)   # the round guard
    m.turned([(0.017, 1.10), (0.020, 1.13), (0.015, 1.35), (0.001, 1.66)], [FDARK, FSTEEL, EDGE], 4)


# ================================================================ The best of the ordinary two-handers, made to frighten
# Drawn at full size: data/art.json weapons two_hand_size "as_is" lists them, so the game doesn't widen them again.
DREAD, DREADE, DIRON = steel('#3a3d44'), steel('#aab0b6'), steel('#565b63')
DRED, DHIDE, DWOOD = leather('#6a1d1c'), leather('#4a3324'), paint('#4b3323')
DGOLD, DGOLDE, MIDN, MIDNE = steel('#a8813a'), steel('#e0bd68'), steel('#262c44'), steel('#a9b4d0')
RUNE, STAR = light('#ff7a1c', 1.3), light('#cfdcff', 0.9)
BRINE, BRINEE, KELP = steel('#2f5a58'), steel('#9fc4b4'), leather('#3f5a2c')


def great_shaft(m, top, foot=-0.50, r=0.0170, butt=DIRON, tip=DREADE, wrap=DRED, cord=DHIDE):
    """A dark shaft with a spiked foot, bound where the hands go."""
    m.turned([(0.001, foot - 0.10), (0.012, foot - 0.04), (r + 0.005, foot), (r + 0.004, foot + 0.06), (r, foot + 0.066), (r, top)], [tip, butt, butt, butt, DWOOD], 10)
    m.grip(-0.10, 0.10, r + 0.0015, wrap, cord, turns=8, flat=1.0, swell=0.03)
    m.grip(0.34, 0.56, r + 0.0014, cord, wrap, turns=7, flat=1.0, swell=0.02)


def tassel(m, y, mat, n=6, L=0.15, r=0.022):
    for i in range(n):
        q = turn_y(TAU * i / n)
        m.spike(q((r, y, 0)), q((r + 0.014, y - L - 0.03 * (i % 2), 0)), 0.010, mat, tuple(q((0.008, 0, 0))), 5, 4)


def both(m, outline, thick, mat, bevel, rim, sides=(-1, 1)):
    """The same plate on both sides of the shaft."""
    for k in sides:
        m.plate([(k * x, y) for x, y in outline], thick, mat, bevel, rim)


def head_sleeve(m, y0, y1, mat, trim, r=0.027):
    m.turned([(0.018, y0 - 0.01), (r, y0), (r + 0.003, y0 + 0.02), (r, y0 + 0.03), (r, y1 - 0.03), (r + 0.003, y1 - 0.02), (r, y1), (0.014, y1 + 0.03)], [trim, trim, trim, mat, trim, trim, trim], 8)


@model
def runed_greatsword(m):
    # a slab, widest near the point, with pieces torn from both edges and runes burning in the groove
    k = 1.36
    o = [(0.31, .062, .062), (0.40, .070, .070), (0.70, .076, .076), (0.715, .060, .076), (0.75, .080, .078), (0.96, .087, .084), (0.975, .087, .066), (1.01, .090, .088), (1.18, .098, .098), (1.26, .090, .090), (1.46, 0, 0)]
    m.blade([(y, l * k, r * k) for y, l, r in o], 0.028, DREAD, DREADE, DIRON, .24, .30, .80, rows=20, smooth=False)
    marks = [[(-.020, 0), (.020, .034)], [(0, -.004), (0, .056)], [(.020, .018), (-.020, .052)], [(-.018, .050), (.018, .050)]]
    for z in (1, -1):
        for i in range(6):   # each rune is an upright and two strokes
            y = 0.44 + i * 0.105
            for (x0, y0), (x1, y1) in (marks[1], marks[(0, 2, 3)[i % 3]], marks[(3, 0, 2)[i % 3]]):
                m.tube([(x0, y + y0, z * 0.0105), (x1, y + y1, z * 0.0105)], 0.0042, RUNE, 4)
    for q in (-1, 1):
        m.plate([(q * .065, .335), (q * .165, .430), (q * .150, .360), (q * .100, .318), (q * .065, .312)], .018, DREAD, .005, DREADE)
        P = curve([(0, .292, 0), (q * .095, .288, 0), (q * .190, .272, 0), (q * .255, .335, 0)], 10)
        m.tube(P, [.022, .022, .021, .020, .019, .018, .016, .012, .007, .001], DIRON, 6, flat=.8, side=Y)
        m.spike((q * .165, .268, 0), (q * .195, .200, 0), .013, DIRON, seg=6)
    m.turned([(.022, .262), (.036, .276), (.036, .308), (.024, .326)], DIRON, 8, .72)
    for z in (1, -1):
        m.spike((0, .292, z * .02), (0, .292, z * .052), .013, DREADE, seg=6)
    m.grip(-.075, .268, .0152, DRED, DHIDE, turns=13)
    collar(m, .105, .0192, DIRON, .012)
    m.turned([(.013, -.075), (.030, -.088), (.034, -.106), (.022, -.126), (.010, -.135), (.001, -.175)], [DIRON, DREAD, DREAD, DIRON, DREADE], 6, .85)


@model
def starlit_greatblade(m):
    # night-blue steel that flares into two backswept horns below the point, with stars set down the middle
    o = [(0.31, .070, .070), (0.42, .084, .084), (0.80, .092, .092), (1.02, .100, .100), (1.12, .150, .150), (1.17, .112, .112), (1.28, .104, .104), (1.58, 0, 0)]
    m.blade(o, 0.026, MIDN, MIDNE, None, .22, rows=18, smooth=False)
    for q in (-1, 1):
        m.plate([(q * .092, 1.115), (q * .180, 1.045), (q * .205, .930), (q * .160, 1.000), (q * .092, 1.030)], .016, MIDN, .006, MIDNE)
        m.plate([(q * .070, .345), (q * .150, .415), (q * .195, .520), (q * .185, .400), (q * .130, .325), (q * .070, .312)], .018, DGOLD, .005, DGOLDE)
        P = curve([(0, .292, 0), (q * .100, .284, 0), (q * .190, .300, 0), (q * .260, .240, 0)], 10)
        m.tube(P, [.021, .021, .020, .019, .018, .017, .015, .011, .006, .001], DGOLD, 6, flat=.8, side=Y)
    for z in (1, -1):
        for i, y in enumerate((.46, .60, .73, .85, .96, 1.12)):
            r = (.050, .024, .036, .022, .030, .058)[i]
            P = [((r if j % 2 == 0 else r * .26) * (.62 if j % 4 == 2 else 1) * math.sin(TAU * j / 8), y + (r if j % 2 == 0 else r * .26) * math.cos(TAU * j / 8)) for j in range(8)]
            m.plate(P, .005, STAR, .001, xf=shift((0, 0, z * .0125)))
        m.gem((0, .294, z * .024), (0, 0, z), .020, .020, .012, STAR)
    m.turned([(.022, .260), (.038, .276), (.038, .310), (.024, .328)], DGOLD, 8, .72)
    m.grip(-.075, .268, .0152, leather('#2a2f4c'), DGOLDE, turns=13)
    collar(m, .105, .0192, DGOLD, .012)
    m.turned([(.013, -.075), (.028, -.088), (.032, -.104), (.020, -.124), (.001, -.170)], [DGOLD, MIDN, MIDN, DGOLDE], 6, .85)


@model
def great_double_axe(m):
    # two bearded slabs of black iron, their edges chipped, with a spike between
    great_shaft(m, 1.10, -0.42)
    head_sleeve(m, .72, 1.12, DREAD, DIRON, .029)
    both(m, [(.015, 1.045), (.090, 1.035), (.190, 1.120), (.300, 1.245), (.345, 1.120), (.362, 1.010), (.338, .985), (.364, .950), (.356, .830), (.318, .700), (.250, .560), (.225, .700), (.165, .790), (.085, .835), (.015, .830)], .030, DREAD, .015, DREADE)
    for q in (-1, 1):
        for y in (.90, .98):
            m.plate([(q * .150, y - .020), (q * .110, y), (q * .150, y + .020), (q * .240, y)], .036, DIRON, .004)
        m.spike((q * .02, 1.085, 0), (q * .105, 1.185, 0), .014, DIRON, seg=6)
    m.turned([(.020, 1.13), (.032, 1.16), (.020, 1.27), (.001, 1.42)], [DIRON, DREAD, DREADE], 4)
    tassel(m, .705, DRED)


@model
def kingsguard_double_axe(m):
    # gilded: a crown of blades on top, a great edge in front and a smaller hooked one behind
    great_shaft(m, 1.10, -0.42, butt=DGOLD, tip=DGOLDE, wrap=FBLUE)
    head_sleeve(m, .74, 1.12, DREAD, DGOLD, .029)
    m.plate([(-.015, 1.050), (-.090, 1.045), (-.180, 1.150), (-.265, 1.310), (-.345, 1.200), (-.385, 1.050), (-.385, .890), (-.340, .740), (-.255, .600), (-.215, .740), (-.140, .820), (-.015, .840)], .030, DREAD, .013, DGOLDE)
    m.plate([(.015, 1.045), (.090, 1.040), (.165, 1.110), (.250, 1.190), (.285, 1.060), (.280, .930), (.320, .770), (.225, .800), (.160, .850), (.085, .860), (.015, .850)], .028, DREAD, .012, DGOLDE)
    for z in (1, -1):
        crown(m, (-.225, .965), z * .0170, .085, .0050, DGOLDE)
        m.gem((0, .93, z * .026), (0, 0, z), .020, .030, .014, light('#ff5a2a', .8))
    for q, L in ((-1, .20), (0, .30), (1, .20)):   # the crown
        m.plate([(q * .050 - .022, 1.120), (q * .050 + .022, 1.120), (q * .075 + .026, 1.170), (q * .110, 1.120 + L), (q * .075 - .026, 1.170)], .018, DGOLD, .006, DGOLDE)
    tassel(m, .725, FBLUE)


@model
def twin_moon_halberd(m):
    # two moons back to back round a long point, a spike on each
    great_shaft(m, 1.18, -0.46, wrap=leather('#3a3450'))
    head_sleeve(m, .80, 1.18, DREAD, DIRON)
    A = np.linspace(-1.25, 1.25, 15)
    moon = [(.105 + .245 * math.cos(a), .985 + .360 * math.sin(a)) for a in A]
    inner = [(.105 + .030 * math.cos(a), .985 + .215 * math.sin(a)) for a in A[::-1]][1:-1]
    both(m, moon + inner, .024, DREAD, .010, DREADE)
    for q in (-1, 1):
        for d in (-1, 1):   # the arms that hold them
            m.plate([(q * .015, .985 + d * .030), (q * .240, .985 + d * .070), (q * .240, .985 + d * .025), (q * .015, .985)], .020, DIRON, .004)
        m.spike((q * .335, .985, 0), (q * .425, .985, 0), .018, DREADE, seg=6)
    m.blade([(1.19, .022, .022), (1.27, .056, .056), (1.33, .050, .050), (1.66, .0005, .0005)], .030, DREAD, DREADE, bevel=.5, rows=10, smooth=False)
    tassel(m, .785, leather('#3a3450'))


@model
def royal_moon_halberd(m):
    # a great notched axe with a beak behind and a sword's point above, edged in gold
    great_shaft(m, 1.12, -0.46, butt=DGOLD, tip=DGOLDE)
    head_sleeve(m, .83, 1.20, DREAD, DGOLD)
    k = 1.22
    axe = [(.015, 1.165), (.075, 1.150), (.140, 1.205), (.215, 1.335), (.262, 1.215), (.282, 1.110), (.262, 1.085), (.284, 1.055), (.276, .940), (.240, .820), (.185, .690), (.165, .830), (.120, .925), (.070, .965), (.015, .960)]
    both(m, [(x * k, y) for x, y in axe], .026, DREAD, .012, DGOLDE, (-1,))
    m.plate([(.015, 1.150), (.090, 1.140), (.175, 1.090), (.245, .985), (.225, .900), (.182, 1.010), (.115, 1.050), (.015, 1.045)], .022, DREAD, .009, DGOLDE)
    m.spike((.02, 1.175, 0), (.140, 1.260, 0), .014, DGOLD, seg=6)
    m.spike((.02, 1.015, 0), (.115, .945, 0), .012, DGOLD, seg=6)
    for z in (1, -1):
        m.plate([(-.225 + .062 * math.cos(a), 1.055 + .062 * math.sin(a)) for a in np.linspace(.9, TAU - .9, 11)] + [(-.205 + .043 * math.cos(a), 1.055 + .046 * math.sin(a)) for a in np.linspace(TAU - 1.0, 1.0, 9)], .005, DGOLDE, .001, xf=shift((0, 0, z * .0145)))
    m.blade([(1.20, .022, .022), (1.26, .050, .050), (1.32, .056, .056), (1.66, .0005, .0005)], .032, DREAD, DGOLDE, bevel=.5, rows=10, smooth=False)
    tassel(m, .815, DRED)


@model
def needle_lance(m):
    # a needle as long as an arm, with rows of barbs that would not come out again
    great_shaft(m, 1.06, -0.46)
    head_sleeve(m, .96, 1.10, DREAD, DIRON, .026)
    m.turned([(.022, 1.10), (.040, 1.16), (.030, 1.34), (.001, 1.92)], [DIRON, DREAD, DREADE], 4)
    for y, L in ((1.15, 1.25), (1.27, 1.0), (1.38, .78), (1.48, .55)):
        both(m, [(.018, y + .050 * L), (.075 * L, y + .010 * L), (.120 * L, y - .110 * L), (.068 * L, y - .045 * L), (.018, y - .020 * L)], .016, DREAD, .006, DREADE)
    for z in (1, -1):
        m.spike((0, 1.17, z * .022), (0, 1.07, z * .100), .014, DIRON, seg=6)
    tassel(m, .955, DRED, 7)


@model
def glass_spear(m):
    # a long splinter of glass with smaller ones round it, in silver claws
    great_shaft(m, 1.06, -0.46, butt=SILVER, tip=SILVER, wrap=SILVER, cord=NAVY)
    socket(m, 1.00, SILVER, COLD, r=.0185)
    for i in range(4):
        n = turn_y(TAU * i / 4)
        m.tube([n(p) for p in curve([(.012, 1.08, 0), (.062, 1.125, 0), (.070, 1.19, 0), (.040, 1.27, 0)], 8)], [.009, .009, .008, .007, .006, .005, .004, .0012], SILVER, 6)
    m.blade([(1.11, .024, .024), (1.19, .078, .070), (1.25, .092, .084), (1.27, .074, .084), (1.42, .068, .060), (1.44, .068, .044), (1.80, .0005, .0005)], .040, GLASSM, GLASSL, core=GLASSD, bevel=.36, fuller=.28, fuller_end=.85, rows=14, smooth=False)
    for q in (-1, 1):
        shard(m, (q * .045, 1.15, 0), (q * .55, 1, 0), .024, .230, GLASSL)
        shard(m, (q * .035, 1.12, 0), (q * 1.4, .55, 0), .017, .150, GLASSM)
    for y in (.72, .80, .88):
        collar(m, y, .0225, SILVER, .012, 1.0)


@model
def tidecaller_trident(m):
    # sea-green bronze: three barbed tines, the outer two bent like a wave
    great_shaft(m, 1.04, -0.46, butt=BRINE, tip=BRINEE, wrap=KELP)
    head_sleeve(m, .90, 1.12, BRINE, DGOLD, .028)
    for q in (-1, 1):
        P = curve([(0, 1.07, 0), (q * .095, 1.065, 0), (q * .180, 1.135, 0), (q * .165, 1.27, 0), (q * .190, 1.36, 0)], 13)
        m.tube(P, [.024] * 8 + [.023, .021, .019, .017, .015], BRINE, 7, flat=.75, side=Z)
        m.plate([(q * .165, 1.335), (q * .110, 1.300), (q * .140, 1.400), (q * .215, 1.620), (q * .245, 1.420), (q * .275, 1.270), (q * .215, 1.335)], .022, BRINE, .009, BRINEE)
        m.spike((q * .165, 1.090, 0), (q * .265, 1.030, 0), .016, DGOLD, seg=6)
        m.gem((0, 1.065, q * .024), (0, 0, q), .024, .024, .014, light('#5fe0c8', .8))
    m.plate([(-.018, 1.10), (-.020, 1.38), (-.085, 1.310), (-.060, 1.450), (0, 1.780), (.060, 1.450), (.085, 1.310), (.020, 1.38), (.018, 1.10)], .028, BRINE, .011, BRINEE)
    tassel(m, .895, KELP, 7, .19)


for name, fn in MADE.items():
    if ONLY and name not in ONLY:
        continue
    bpy.ops.wm.read_factory_settings(use_empty=True)
    m = Model()
    fn(m)
    if name.endswith('_shield'):
        m.forward(0.03)   # clear of the shoulder plates
    m.write(os.path.join(OUT, name + '.glb'), 1.0)
