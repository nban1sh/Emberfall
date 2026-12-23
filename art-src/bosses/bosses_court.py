"""The Buried Court's bosses (floors 10 to 12): Halvard, the Pale Huntsman and Ysmere."""
from forms import *

WAX, OLD_WAX = (0.5, 0.42, 0.28), (0.3, 0.22, 0.12)
SILVER, JET = (0.46, 0.44, 0.42), (0.1, 0.09, 0.1)
BLACKED = (0.13, 0.125, 0.135)                      # the palace guard's black plate
WINE, FLAME = (0.17, 0.035, 0.06), (1.0, 0.62, 0.2)


def waxen(v):
    """Candle wax: honey where it lies thick, pale where it is new."""
    k = smooth(-0.5, 0.7, fbm(v, 11, 4))
    return lerp(np.array(OLD_WAX), np.array(WAX), k[:, None]) * (1 + 0.12 * noise(v, 40, 2))[:, None]


def dusty(col, seed=0, much=0.5):
    """Cloth or fur that wax and dust have been falling on for a very long time."""
    col = np.array(col)

    def f(v):
        c = col * (1 + 0.3 * fbm(v, 9, seed))[:, None]
        return lerp(c, np.array(WAX) * 0.75, (smooth(0.15, 0.8, fbm(v, 6, seed + 4)) * much)[:, None])
    return f


def spike(part, p, d, L, r, how, col=SILVER, seg=6, twist=0.0):
    """One point of a crown or a collar: a slim faceted blade of metal."""
    d = np.array(d, float); d /= np.linalg.norm(d)
    s, t = frame(d)
    rows = []
    for k, q in ((-0.12, 0.8), (0.0, 1.0), (0.45, 0.7), (1.0, 0.03)):
        rows.append([np.array(p) + d * L * k + (s * math.cos(a) + t * math.sin(a)) * r * q for a in np.linspace(twist, twist + 2 * math.pi, seg, endpoint=False)])
    grid(part, rows, painted(col, rust=0.1), "Iron", how, True, out=np.array(p) + d * L * 0.4)
    split_edges(part, 25)


def candle(part, p, L, r, how, lean=(0, 0, 0), seed=0):
    """A candle stuck where it stands by its own wax, still lit."""
    p, d = np.array(p, float), V(0, 0, 1) + np.array(lean, float)
    d /= np.linalg.norm(d)
    s, t = frame(d)
    rows = []
    for k, q in ((-0.1, 2.0), (0.04, 1.35), (0.15, 1.05), (0.9, 0.97), (1.0, 1.08), (0.96, 0.5)):
        rows.append([p + d * (L * k + (0.25 * r * math.sin(a + seed) if k > 0.8 else 0)) + (s * math.cos(a) + t * math.sin(a)) * r * q * (1 + (0.3 * math.sin(a * 3 + seed) if q > 1.2 else 0)) for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)])
    grid(part, rows, waxen, "Bone", how, True, out=p + d * L * 0.5)
    for i in range(2):
        a = seed * 2.1 + i * 2.7
        e = (s * math.cos(a) + t * math.sin(a)) * r
        tube(part, [p + d * L * 0.98 + e * 0.9, p + d * L * 0.8 + e * 1.05, p + d * L * (0.35 + 0.2 * i) + e * 1.05], [r * 0.25, r * 0.3, r * 0.36], waxen, "Bone", how, 5)
    f = max(0.011, r * 0.55)
    tip = p + d * L * 0.97 + V(0, 0, f * 1.3)
    orb(part, tip, (f * 0.75, f * 0.75, f * 1.6), FLAME, "Eye", how, 7, 6)


def candles(part, p, n, L, r, how, wide=0.07, seed=0):
    """A few of them together on a lump of wax."""
    rng = np.random.default_rng(seed)
    p = np.array(p, float)
    orb(part, p + V(0, 0, -0.012), (wide * 1.25, wide * 1.15, 0.042), waxen, "Bone", how, 14, 8)
    for i in range(n):
        a = i * 2.4
        o = V(math.cos(a), math.sin(a), 0) * wide * (0 if i == 0 else rng.uniform(0.55, 0.95))
        candle(part, p + o + V(0, 0, 0.012), L * (1 if i == 0 else rng.uniform(0.4, 0.85)), r * rng.uniform(0.85, 1.15), how, seed=seed + i)


def drips(part, pts, L, r, how, seed=0):
    """Wax that ran over an edge and set as it hung: thin, with a fat drop at the end."""
    rng = np.random.default_rng(seed)
    for p in pts:
        l = L * rng.uniform(0.4, 1.15)
        tube(part, [np.array(p) + V(0, 0, 0.012), np.array(p) - V(0, 0, l * 0.3), np.array(p) - V(0, 0, l * 0.85), np.array(p) - V(0, 0, l)], [r * 1.5, r * 0.8, r * 0.95, r * 0.2], waxen, "Bone", how, 6)


def harness(P, col, rim, fin=0.02):
    """Arm and leg plates."""
    for sd, x in SIDES:
        m = V(x, 1, 1)
        limb_plate(P, J["LeftForeArm"] * m, J["LeftHand"] * m, 0.05, 0.036, sd + "ForeArm", col, rim, fin=fin, face=(0, 0, 1))
        limb_plate(P, J["LeftUpLeg"] * m, J["LeftLeg"] * m, 0.082, 0.06, sd + "UpLeg", col, rim, 0.18, 0.93, arc=2.4)
        limb_plate(P, J["LeftLeg"] * m, J["LeftFoot"] * m, 0.056, 0.046, sd + "Leg", col, rim, -0.08, 0.98, fin=fin)
        orb(P, J["LeftLeg"] * m + V(0, -0.055, 0), (0.05, 0.03, 0.058), np.array(col), "Iron", sd + "Leg", 12, 8)
        f, t = J["LeftFoot"] * m, J["LeftToeBase"] * m
        d = J["LeftToe_End"] * m - t
        for k, (c, r) in enumerate(((lerp(f, t, 0.35), 0.06), (lerp(f, t, 0.7), 0.055), (t + d * 0.15, 0.05), (t + d * 0.6, 0.04))):
            orb(P, c + V(0, 0, 0.022), (r, r * 1.3, r * 0.75), np.array(col) * (1 + 0.1 * k), "Iron", sd + ("Foot" if k < 2 else "ToeBase"), 12, 7)


# ------------------------------------------------------------------ floor 10: Halvard of the Last Watch
def halvard():
    P = "halvard"
    col, rim = BLACKED, SILVER
    cuirass(P, col, rim, muscle=0.008, rust=0.15, off=0.016, ridge=0.02)
    for sd, x in SIDES:
        pauldron(P, sd, x, 0.155, 4, col, rim, flare=0.045, rust=0.15)
    harness(P, col, rim)
    # he has stood under the same candles so long that they have moved onto him
    a = J["LeftArm"]
    candles(P, a + V(0.0, 0.03, 0.175), 5, 0.17, 0.021, "LeftArm", 0.07, 3)
    candles(P, a * V(-1, 1, 1) + V(0.0, 0.03, 0.175), 3, 0.12, 0.02, "RightArm", 0.055, 7)
    drips(P, [a * V(x, 1, 1) + V(x * 0.115 * math.sin(w), 0.02 - 0.125 * math.cos(w), 0.085) for x in (-1, 1) for w in np.linspace(-0.6, 1.9, 7)], 0.17, 0.0095, 0.05, 6)
    skirt(P, "HvS", 1.03, 0.28, 0.08, dusty(WINE, 2, 0.4), rag=0.22, folds=9, nch=8, off=0.024, seed=2.0)
    strips(P, "HvF", 1.03, 0.56, (0.0,), 0.095, (0.24, 0.05, 0.08), off=0.06)
    belt(P, 1.03, 0.026, (0.1, 0.08, 0.07), off=0.05, buckle=SILVER)
    drips(P, [torso(1.0, w, 0.07) for w in np.linspace(-1.5, 1.5, 11) if abs(w) > 0.3], 0.1, 0.009, "Hips", 1)
    cape(P, "HvC", dusty((0.13, 0.028, 0.05), 7, 0.45), top=TOP + 0.12, z1=0.12, w0=0.24, w1=0.46, y0=0.17, rag=0.34, out=0.2)
    fur(P, [V(-0.34, -0.02, TOP + 0.1), V(-0.22, 0.1, TOP + 0.13), V(0, 0.15, TOP + 0.145), V(0.22, 0.1, TOP + 0.13), V(0.34, -0.02, TOP + 0.1)], 0.06, (0.42, 0.39, 0.34), 0.07, 150, 0.08, 2)
    for x in (-1, 1):
        fur(P, [V(0.34 * x, -0.02, TOP + 0.1), V(0.25 * x, -0.13, TOP + 0.055), V(0.13 * x, -0.165, TOP)], 0.044, (0.42, 0.39, 0.34), 0.06, 50, 0.065, 4)
    # the helm: a guardsman's kettle, open at the face, with a row of candles for a crest
    c = hd(0, 0.0, 0.0)
    rows = []
    for t in np.linspace(0, 1, 9):
        z, r = 0.02 + 0.135 * math.sin(t * 1.57), 0.125 * math.cos(t * 1.5) + 0.004
        rows.append([c + V(math.sin(w) * r, -math.cos(w) * r * 1.16 + 0.012, z) for w in np.linspace(0, 2 * math.pi, 40, endpoint=False)])
    grid(P, rows, painted(col, rust=0.15), "Iron", "Head", True, 0.007, (0.009, rim, "Iron"), 0.003, out=c)
    brim = [[c + V(math.sin(w) * (0.118 + e), -math.cos(w) * (0.137 + e) + 0.012, 0.03 - d) for w in np.linspace(0, 2 * math.pi, 40, endpoint=False)] for e, d in ((0.0, 0.0), (0.035, 0.012), (0.062, 0.034))]
    grid(P, brim, painted(np.array(col) * 1.15, rust=0.15), "Iron", "Head", True, 0.006, (0.007, rim, "Iron"), out=c)
    for s in (-1, 1):
        g = [[c + V(s * (0.112 + 0.012 * math.sin(t * 3)) * math.cos(u), 0.02 - 0.115 * math.sin(u), 0.015 - 0.155 * t) for u in np.linspace(-0.9, 0.75 - 0.12 * math.sin(t * 3), 9)] for t in np.linspace(0, 1, 7)]
        grid(P, g, painted(col, rust=0.15, seed=s + 3), "Iron", "Head", False, 0.006, (0.006, rim, "Iron"), 0.002, out=c)
    tube(P, [c + V(0, -0.142, 0.045), c + V(0, -0.156, 0.0), c + V(0, -0.15, -0.045)], [0.012, 0.013, 0.007], painted(rim, rust=0.1), "Iron", "Head", 7, 0.7)
    for i in range(6):
        w = lerp(-0.8, 0.9, i / 5)
        candle(P, c + V(0.012 * (-1) ** i, 0.012 + math.sin(w) * 0.105, 0.012 + math.cos(w) * 0.13), 0.08 + 0.075 * math.sin((i + 0.6) / 5.6 * 3.1), 0.018, "Head", (0, math.sin(w) * 0.25, 0), i)
    # what ran off the brim
    drips(P, [c + V(math.sin(w) * 0.176, -math.cos(w) * 0.196 + 0.012, -0.004) for w in np.linspace(0.75, 5.5, 15)], 0.13, 0.0095, "Head", 9)


# ------------------------------------------------------------------ floor 11: the Pale Huntsman
def huntsman():
    P = "huntsman"
    hide = dusty((0.1, 0.075, 0.055), 3, 0.15)
    # a long split coat of hide, belted, with fur at every edge
    g = [[torso(z, a, 0.016 + 0.004 * math.sin(a * 11 + z * 30), 0.98) for a in np.linspace(0, 2 * math.pi, 60, endpoint=False)] for z in np.linspace(1.6, 0.98, 15)]
    grid(P, g, hide, "Cloth", 0.045, True, out=(0, 0, 1.3))
    skirt(P, "HuS", 1.05, 0.2, 0.15, hide, rag=0.12, folds=7, open_=0.7, nch=8, off=0.03, back=0.08, seed=3.0, depth=0.018)
    belt(P, 1.05, 0.022, (0.07, 0.05, 0.04), off=0.036, buckle=SILVER)
    # straps across the chest, and what hangs from the belt: hooks, a horn, small skulls
    for s in (-1, 1):
        q = [torso(lerp(1.56, 1.08, t), s * lerp(0.95, -0.75, t), 0.03) for t in np.linspace(0, 1, 14)]
        grid(P, [[p + V(0, 0, 0.02), p - V(0, 0.004, 0), p - V(0, 0, 0.02)] for p in q], (0.08, 0.055, 0.04), "Cloth", 0.045, False, 0.006, out=(0, 0, 1.3))
    for i, a in enumerate((-1.25, -0.8, 1.2)):
        p = torso(1.03, a, 0.075)
        nm = chain("HuT%s" % "ABCD"[i], "Hips", [p - V(0, 0, 0.08 * k) for k in range(4)], "strap")
        tube(P, [p - V(0, 0, 0.2 * t) for t in np.linspace(0, 1, 7)], 0.005, (0.2, 0.16, 0.1), "Cloth", ("chain", nm), 5)
        skull(P, p - V(0, 0, 0.25), 0.042 + 0.008 * (i % 2), nm + "3", turn=a)
    h = torso(1.0, 0.45, 0.09)
    horn(P, [h + V(-0.04, 0, 0.04), h + V(0.04, -0.03, -0.05), h + V(0.14, -0.01, -0.06), h + V(0.2, 0.0, 0.03)], 0.034, BONE, "Hips", n=16, ridges=0.05)
    # arms: hide sleeves bound with cord, one bracer of plate for the bowstring he no longer needs
    for sd, x in SIDES:
        m = V(x, 1, 1)
        limb_plate(P, J["LeftForeArm"] * m, J["LeftHand"] * m, 0.05, 0.038, sd + "ForeArm", (0.11, 0.08, 0.06) if x > 0 else BLACKED, SILVER, rust=0.1, face=(0, 0, 1))
        limb_plate(P, J["LeftLeg"] * m, J["LeftFoot"] * m, 0.06, 0.05, sd + "Leg", (0.1, 0.075, 0.06), (0.2, 0.15, 0.1), -0.05, 0.98, rust=0.0)
        fur(P, [J["LeftLeg"] * m + V(math.cos(w) * 0.062, math.sin(w) * 0.062, -0.0) for w in np.linspace(0, 6.28, 9)], 0.026, (0.14, 0.115, 0.1), sd + "Leg", 18, 0.05, 5)
        f, t = J["LeftFoot"] * m, J["LeftToeBase"] * m
        for c, r in ((lerp(f, t, 0.4), 0.058), (t, 0.05), (lerp(t, J["LeftToe_End"] * m, 0.55), 0.04)):
            orb(P, c + V(0, 0, 0.02), (r, r * 1.35, r * 0.8), (0.085, 0.06, 0.05), "Cloth", sd + ("Foot" if r > 0.055 else "ToeBase"), 12, 7)
    # a black hound's pelt over the shoulders
    for k, (dz, r, n) in enumerate(((0.12, 0.078, 105), (0.055, 0.073, 95))):
        w = 0.33 + 0.05 * k
        fur(P, [V(-w, -0.03, TOP + dz - 0.05 * k), V(-0.22, 0.12, TOP + dz + 0.02), V(0, 0.17 + 0.02 * k, TOP + dz + 0.02), V(0.22, 0.12, TOP + dz + 0.02), V(w, -0.03, TOP + dz - 0.05 * k)], r, (0.12, 0.1, 0.09), 0.07, n, 0.1, 6 + k)
    for x in (-1, 1):
        fur(P, [V(0.35 * x, -0.03, TOP + 0.08), V(0.26 * x, -0.14, TOP + 0.02), V(0.12 * x, -0.18, TOP - 0.07)], 0.054, (0.12, 0.1, 0.09), 0.06, 36, 0.09, 9)
    cape(P, "HuC", dusty((0.09, 0.07, 0.055), 5, 0.12), top=TOP + 0.1, z1=0.5, w0=0.25, w1=0.38, y0=0.19, rag=0.4, out=0.14, folds=9)
    # spears for later, slung across his back
    for i in range(3):
        a, b = V(-0.24 - 0.05 * i, 0.27, 0.92 + 0.03 * i), V(0.3 + 0.07 * i, 0.26, 1.98 - 0.05 * i)
        tube(P, [lerp(a, b, t) for t in np.linspace(0, 1, 8)], 0.012, (0.16, 0.11, 0.075), "Cloth", "Spine2", 7)
        d = (b - a) / np.linalg.norm(b - a)
        horn(P, [b - d * 0.02, b + d * 0.08, b + d * 0.2], 0.026, (0.3, 0.29, 0.28), "Spine2", n=7, seg=4, ridges=0, kind="Iron", tip=(0.62, 0.6, 0.56))
    # his face is a stag's skull, and the antlers are still on it
    F = Full((-0.8, -2.5, -1.4), (0.8, 1.2, 1.0), 0.07)
    F.d[:] = 9
    F.ball((0, 0.1, 0.18), (0.62, 0.82, 0.62), 0.1)
    F.cone((0, -0.5, 0.05), (0, -2.0, -0.62), 0.42, 0.2, 0.2)
    F.cone((0, -0.4, -0.35), (0, -1.75, -0.8), 0.26, 0.13, 0.15)
    for x in (-1, 1):
        F.ball((x * 0.45, -0.55, 0.14), (0.2, 0.27, 0.2), 0.06, cut=True)
        F.cone((x * 0.42, -0.45, 0.42), (x * 0.5, -0.05, 0.36), 0.12, 0.1, 0.12)
        F.ball((x * 0.13, -1.95, -0.5), (0.09, 0.28, 0.11), 0.04, cut=True)
    v, f, n = solid(F, 2300)
    dark = np.zeros(len(v))
    for x in (-1, 1):
        dark = np.maximum(dark, smooth(1.35, 0.8, np.linalg.norm((v - V(x * 0.47, -0.55, 0.14)) / V(0.24, 0.3, 0.23), axis=1)))
        dark = np.maximum(dark, smooth(1.4, 0.8, np.linalg.norm((v - V(x * 0.13, -1.95, -0.5)) / V(0.11, 0.3, 0.13), axis=1)))
    cc = np.array((0.6, 0.57, 0.49)) * (1 + 0.22 * fbm(v, 3, 2))[:, None]
    cc = lerp(lerp(cc, V(0.24, 0.2, 0.16), (smooth(0.1, 0.7, fbm(v, 2, 9)) * 0.5)[:, None]), V(0.02, 0.018, 0.02), dark[:, None] * 0.95)
    s = 0.165 * HK
    at = hd(0, -0.03, 0.045)
    add(P, at + v * s, f, cc, "Bone", "Head")
    for x in (-1, 1):
        orb(P, at + V(x * 0.4, -0.5, 0.13) * s, 0.016, (1.0, 0.8, 0.45), "Eye", "Head", 8, 6)
        root = at + V(x * 0.34, 0.1, 0.62) * s
        beam = [root, root + V(x * 0.1, 0.05, 0.1), root + V(x * 0.25, 0.07, 0.25), root + V(x * 0.29, 0.0, 0.45), root + V(x * 0.2, -0.07, 0.62)]
        horn(P, beam, 0.026, (0.42, 0.36, 0.27), "Head", n=22, seg=8, ridges=0.05, tip=(0.72, 0.7, 0.63))
        for t, d, L in ((0.12, (0.25, -1, 0.7), 0.17), (0.38, (0.75, -0.55, 0.75), 0.2), (0.6, (1, 0.1, 0.75), 0.22), (0.8, (0.8, 0.35, 1), 0.17)):
            p = curve(beam, 41)[int(t * 40)]
            d = np.array(d) * V(x, 1, 1); d = d / np.linalg.norm(d)
            horn(P, [p, p + d * L * 0.55 + V(0, 0, 0.012), p + d * L + V(0, 0, 0.06)], 0.018 * (1.1 - 0.4 * t), (0.42, 0.36, 0.27), "Head", n=10, seg=7, ridges=0.04, tip=(0.75, 0.73, 0.66))
    fur(P, [hd(math.sin(a) * 0.12, 0.02 + math.cos(a) * 0.11, -0.06) for a in np.linspace(-2.2, 2.2, 13)], 0.05, (0.13, 0.11, 0.095), "Head", 48, 0.11, 12)


# ------------------------------------------------------------------ floor 12: Ysmere, the Last Queen
def ysmere():
    P = "ysmere"

    def silk(z0, z1, seed=0):
        def f(v):
            k = np.clip((z0 - v[:, 2]) / (z0 - z1), 0, 1)
            c = lerp(V(0.045, 0.035, 0.045), V(0.24, 0.035, 0.07), k[:, None] ** 0.9) * (1 + 0.14 * noise(v * V(1, 1, 0.2), 45, seed))[:, None]
            # wax has climbed the hem
            return lerp(c, np.array(WAX), (smooth(0.84, 1.05, k + 0.2 * fbm(v, 9, seed)) * 0.8)[:, None])
        return f
    gown = silk(1.6, 0.02, 1)
    g = [[torso(z, a, 0.013 + 0.003 * math.sin(a * 24), 0.93) for a in np.linspace(0, 2 * math.pi, 64, endpoint=False)] for z in np.linspace(1.54, 1.0, 15)]
    grid(P, g, gown, "Cloth", 0.045, True, out=(0, 0, 1.3))
    skirt(P, "YsS", 1.08, 0.015, 0.2, silk(1.08, 0.02, 2), rag=0.07, folds=15, nch=10, off=0.016, back=0.42, seed=1.1, depth=0.024, n=120, rows=20)
    skirt(P, "YsO", 1.075, 0.36, 0.17, silk(1.2, 0.3, 6), rag=0.16, folds=11, nch=8, off=0.034, open_=1.25, back=0.22, seed=2.2, depth=0.02)
    # a bodice of silver scales, and a girdle that comes to a point
    for r in range(8):
        z = 1.47 - 0.052 * r
        for i in range(16 - (r % 2)):
            a = lerp(-1.25, 1.25, (i + 0.5 * (r % 2)) / 15)
            p, q = torso(z, a, 0.021, 0.93), torso(z - 0.066, a, 0.027, 0.93)
            s = V(math.cos(a), math.sin(a), 0) * 0.021
            grid(P, [[p - s, p + V(0, 0, 0.004), p + s], [lerp(p, q, 0.6) - s, lerp(p, q, 0.6) * V(1.03, 1.03, 1), lerp(p, q, 0.6) + s], [q - s * 0.1, q, q + s * 0.1]],
                 np.array(SILVER) * (0.75 + 0.5 * ((i * 7 + r * 3) % 5) / 4), "Iron", 0.045, out=(0, 0, 1.3))
    belt(P, 1.06, 0.013, SILVER, off=0.03, buckle=None)
    for i, a in enumerate(np.linspace(-0.6, 0.6, 7)):
        spike(P, torso(1.05, a, 0.035), (math.sin(a) * 0.2, -0.25, -1), 0.2 - 0.17 * abs(a), 0.015, "Hips")
    # sleeves that open wide and trail, over bare grey hands
    for sd, x in SIDES:
        g = []
        a0, a1 = J["LeftArm"], J["LeftHand"]
        nm = chain("YsL" + sd[0], sd + "ForeArm", [(lerp(J["LeftForeArm"], a1, 0.72) + V(0, 0, -0.05 - 0.17 * k)) * V(x, 1, 1) for k in range(4)], "cloth")
        for t in np.linspace(0, 1, 13):
            row = []
            for i, w in enumerate(np.linspace(0, 2 * math.pi, 24, endpoint=False)):
                r = 0.058 + 0.03 * max(0, 1 - t * 3) + 0.05 * t * t
                dn = max(0, -math.sin(w))
                c = V(lerp(a0[0] - 0.12, a1[0] - 0.05, t), lerp(a0[1], a1[1], t), a0[2])
                row.append((c + V(0, math.cos(w) * r * (1 - 0.4 * dn * t), math.sin(w) * r - dn ** 1.5 * t ** 2.4 * (0.56 - bd.tatter(i, 24, 0.08, 2)))) * V(x, 1, 1))
            g.append(row)
        v = np.array(g).reshape(-1, 3)
        dn = np.clip((a0[2] - 0.07 - v[:, 2]) / 0.12, 0, 1)
        bi, bw = bd.weigh(v, 0.05)
        we = W(len(v))
        for k in range(4):
            for b in np.unique(bi[:, k]):
                we.put(kit.NAMES[b], np.where(bi[:, k] == b, bw[:, k], 0) * (1 - dn))
        we.chain(nm, np.clip((a0[2] - 0.05 - v[:, 2]) / 0.17, 0, 3), dn)
        grid(P, g, silk(1.7, 0.95, 4), "Cloth", we.done(), True, out=lerp(a0, a1, 0.5) * V(x, 1, 1))
        for i in range(5):                          # the kings' own spikes on her shoulders
            spike(P, a0 * V(x, 1, 1) + V(x * (0.05 - 0.035 * i), 0.02, 0.075 + 0.012 * min(i, 2)), (x * (0.9 - 0.25 * i), 0.15, 1), 0.2 - 0.028 * abs(i - 1), 0.016, sd + "Shoulder", JET)
    # the mantle, waxed stiff at the hem, dragging behind her
    cape(P, "YsC", silk(1.75, 0.0, 9), top=TOP + 0.1, z1=0.0, w0=0.2, w1=0.62, y0=0.15, rag=0.05, out=0.5, folds=15)
    # a collar of black blades, standing up behind her head
    for i, a in enumerate(np.linspace(-1.75, 1.75, 17)):
        d = V(math.sin(a), math.cos(a) * 0.75, 0)
        p = V(d[0] * 0.15, 0.03 + d[1] * 0.14, TOP + 0.08)
        k = math.cos(a * 0.62)
        spike(P, p, d * 0.75 + V(0, 0.1, 1.05), 0.14 + 0.25 * k * (1 if i % 2 == 0 else 0.68), 0.021, "Spine2", JET if i % 2 == 0 else SILVER, twist=i)
    # hair the colour of old bone, down to her waist
    strands(P, "YsH", 78, 0.78, 0.017, (0.5, 0.46, 0.38), arc=2.35, nch=6, seed=15, drop=0.045, rag=0.2)
    # her crown: silver points, and between them the candles she told not to burn down
    c = hd(0, 0.005, 0.055)
    tube(P, [c + V(math.sin(a) * 0.113, -math.cos(a) * 0.133, 0.012 * math.cos(a)) * HK for a in np.linspace(0, 2 * math.pi, 34)], 0.013, SILVER, "Iron", "Head", 7, bump=0.2, cap=False)
    for i in range(14):
        a = 2 * math.pi * i / 14
        d = V(math.sin(a), -math.cos(a), 0)
        fr = 0.5 + 0.5 * math.cos(a)
        at = c + V(d[0] * 0.114, d[1] * 0.134, 0.012 + 0.012 * math.cos(a)) * HK
        if i % 2 == 0:
            spike(P, at, d * 0.2 + V(0, 0, 1), 0.12 + 0.16 * fr ** 1.5, 0.017, "Head", twist=i)
        else:
            candle(P, at, 0.1 + 0.07 * fr, 0.0125, "Head", d * 0.12, i)
            drips(P, [at + d * 0.012 + V(0, 0, 0.006)], 0.09, 0.006, "Head", i)
    orb(P, c + V(0, -0.148, 0.02) * HK, (0.017, 0.012, 0.022), (0.9, 0.12, 0.2), "Eye", "Head", 8, 6)


# ------------------------------------------------------------------ what they carry
def watch_axe():
    """Halvard's long axe: a guard's poleaxe with a candle on its back spike."""
    import weapons as wp
    P = "halvard_axe"
    tube(P, [V(0, 0, z) for z in np.linspace(-0.25, 1.5, 22)], 0.021, lambda v: np.array(wp.WOOD) * 0.8 * (1 + 0.5 * noise(v * V(1, 1, 0.15), 60))[:, None], "Cloth", "Hips", 9)
    wp.grip(P, -0.02, 0.36, 0.025, (0.16, 0.035, 0.055))
    for z in (-0.26, 0.5, 1.02, 1.42):
        tube(P, [V(0, 0, z), V(0, 0, z + 0.045)], 0.031, painted(SILVER, rust=0.15), "Iron", "Hips", 10)
    wp.blade(P, [(0.015, 0.05, 1.06), (0.01, 0.2, 1.0), (0.0, 0.31, 1.03), (0.0, 0.345, 1.17), (0.0, 0.33, 1.32), (0.01, 0.22, 1.41), (0.015, 0.05, 1.37)], 0.02, BLACKED, (0.52, 0.5, 0.47))
    wp.blade(P, [(-0.015, -0.05, 1.12), (-0.01, -0.15, 1.17), (0.0, -0.24, 1.22), (-0.01, -0.13, 1.27), (-0.015, -0.05, 1.32)], 0.018, BLACKED, (0.52, 0.5, 0.47), seed=3)
    horn(P, [V(0, 0, 1.44), V(0, 0, 1.6), V(0, 0, 1.78)], 0.027, SILVER, "Hips", n=9, seg=6, ridges=0, kind="Iron", tip=(0.68, 0.66, 0.62))
    candle(P, V(-0.13, 0, 1.255), 0.1, 0.017, "Hips", seed=2)
    candle(P, V(-0.075, 0.004, 1.29), 0.06, 0.014, "Hips", seed=4)
    drips(P, [V(x, 0.006, z) for x, z in ((-0.2, 1.2), (-0.15, 1.17), (-0.1, 1.15), (-0.055, 1.13))], 0.13, 0.007, "Hips", 31)


def boar_spear():
    """The Huntsman's: a broad leaf blade, two lugs below it, and a rag of fur."""
    import weapons as wp
    P = "huntsman_spear"
    tube(P, [V(0.004 * math.sin(z * 5), 0, z) for z in np.linspace(-0.75, 1.15, 26)], 0.018, lambda v: V(0.2, 0.15, 0.1) * (1 + 0.5 * noise(v * V(1, 1, 0.12), 55))[:, None], "Cloth", "Hips", 8)
    wp.grip(P, -0.12, 0.2, 0.0215, (0.09, 0.06, 0.045))
    tube(P, [V(0, 0, 1.06), V(0, 0, 1.24)], [0.028, 0.02], painted(SILVER, rust=0.2), "Iron", "Hips", 9)
    for s in (1, -1):
        wp.blade(P, [(0, s * 0.012, 1.2), (0, s * 0.055, 1.29), (0, s * 0.062, 1.36), (0, s * 0.045, 1.5), (0, s * 0.002, 1.68)], 0.012, (0.3, 0.29, 0.28), (0.64, 0.62, 0.58), seed=s + 2)
        horn(P, [V(0, 0, 1.13), V(s * 0.07, 0, 1.15), V(s * 0.115, 0, 1.19)], 0.014, SILVER, "Hips", n=8, seg=6, ridges=0, kind="Iron", tip=(0.62, 0.6, 0.56))
    fur(P, [V(0.03 * math.cos(a), 0.03 * math.sin(a), 1.04) for a in np.linspace(0, 6.28, 7)], 0.022, (0.12, 0.1, 0.09), "Hips", 40, 0.09, 4)


ALL = (halvard, huntsman, ysmere)
WEAPONS = (watch_axe, boar_spear)
