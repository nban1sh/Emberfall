"""What the bosses hold: one small glTF each, handle along +Y, no rig."""
from forms import *

WOOD = (0.13, 0.08, 0.045)


def blade(P, pts, th, col, edge, kind="Iron", seed=0):
    """A flat blade from an outline of (spine x, edge x, height), thick in the middle, ground to an edge."""
    rows = []
    for a, b, h in pts:
        rows.append([V(lerp(a, b, u), s, h) for u, s in ((0, 0), (0.04, th), (0.45, th * 0.95), (0.8, th * 0.6), (1, 0), (0.8, -th * 0.6), (0.45, -th * 0.95), (0.04, -th))])
    g = np.array(rows)
    v = g.reshape(-1, 3)
    c = painted(col, rust=0.55, seed=seed)(v * V(1, 6, 1))
    ed = np.tile([0.1, 0, 0, 0.55, 1, 0.55, 0, 0], len(pts))
    c = lerp(c, np.array(edge) * (1 + 0.4 * noise(v, 60))[:, None], ed[:, None] * 0.85)
    grid(P, g, lambda q: c, kind, "Hips", True, out=(np.mean([p[0] for p in pts]) * 0.5 + np.mean([p[1] for p in pts]) * 0.5, 0, np.mean([p[2] for p in pts])))
    split_edges(P, 22)


def grip(P, z0, z1, r, col=LEATHER, wrap=True):
    n = int((z1 - z0) / 0.012)
    tube(P, [V(0, 0, z) for z in np.linspace(z0, z1, n)], [r * (1 + (0.09 if wrap and i % 2 else 0)) for i in range(n)], lambda v: np.array(col) * (1 + 0.4 * noise(v, 50))[:, None], "Cloth", "Hips", 9)


def cleaver():
    P = "gutmaw_cleaver"
    grip(P, 0.0, 0.3, 0.021)
    orb(P, (0, 0, -0.01), 0.032, IRON, "Iron", "Hips")
    blade(P, [(-0.025, 0.03, 0.29), (-0.035, 0.07, 0.34), (-0.05, 0.2, 0.4), (-0.052, 0.225, 0.52), (-0.052, 0.232, 0.66), (-0.05, 0.23, 0.8), (-0.03, 0.205, 0.88), (0.02, 0.17, 0.905)], 0.017, (0.15, 0.14, 0.135), (0.42, 0.4, 0.38))
    for z in (0.34, 0.42):
        orb(P, (0.0, 0, z), (0.014, 0.026, 0.014), BRASS, "Iron", "Hips", 8, 6)
    tube(P, [V(0.13 + 0.026 * math.cos(a), 0, 0.8 + 0.026 * math.sin(a)) for a in np.linspace(0, 6.3, 14)], 0.012, (0.05, 0.02, 0.02), "Iron", "Hips", 6, cap=False)


def bone_staff():
    P = "vurn_staff"
    k = 30
    z = np.linspace(0, 1.75, k)
    tube(P, [V(0.012 * math.sin(q * 5), 0.01 * math.cos(q * 4), q) for q in z], [0.02 + 0.007 * abs(math.sin(q * 9)) for q in z], lambda v: np.array(BONE) * 0.75 * (1 + 0.35 * fbm(v, 18))[:, None], "Bone", "Hips", 9)
    grip(P, 0.62, 0.95, 0.026)
    for h in (0.3, 1.2, 1.5):
        orb(P, (0, 0, h), (0.034, 0.034, 0.028), BONE, "Bone", "Hips", 10, 7, bump=0.2)
    skull(P, V(0, -0.015, 1.88), 0.125, "Hips")
    for x in (-1, 1):
        horn(P, [V(x * 0.03, 0, 1.72), V(x * 0.16, 0, 1.78), V(x * 0.2, -0.01, 1.98), V(x * 0.09, -0.02, 2.14)], 0.024, BONE, "Hips", n=16, ridges=0.05)
        orb(P, V(x * 0.036, -0.096, 1.877), (0.016, 0.014, 0.015), (0.45, 0.85, 1.0), "Eye", "Hips", 8, 6)
    for i in range(5):
        a = 2.4 * i
        p = V(math.cos(a) * 0.03, math.sin(a) * 0.03, 1.66)
        tube(P, [p, p + V(math.cos(a) * 0.05, math.sin(a) * 0.05, -0.1), p + V(math.cos(a) * 0.045, math.sin(a) * 0.045, -0.24 - 0.03 * i)], [0.016, 0.013, 0.002], np.array(HIDE) * (0.7 + 0.15 * i), "Cloth", "Hips", 5, 0.3)


def king_sword():
    """At its real size (2.9 m, data/boss_looks.json weapon_length): the king stands nearly 4 m tall."""
    P = "morcant_sword"
    grip(P, 0.05, 0.61, 0.026, (0.12, 0.03, 0.03))
    orb(P, (0, 0, 0.0), (0.074, 0.046, 0.074), GOLD, "Gold", "Hips", 16, 10)
    for y in (-1, 1):
        orb(P, (0, y * 0.036, 0.0), (0.032, 0.02, 0.032), (1.0, 0.16, 0.06), "Gold", "Hips", 10, 7, glow=0.9)
    for z in (0.07, 0.6):
        orb(P, (0, 0, z), (0.036, 0.036, 0.018), GOLD, "Gold", "Hips", 12, 6)
    for x in (-1, 1):
        tube(P, curve([V(0, 0, 0.63), V(x * 0.15, 0, 0.635), V(x * 0.29, 0, 0.68), V(x * 0.345, 0, 0.78)], 14), np.linspace(0.046, 0.017, 14), painted(GOLD, rust=0.35), "Gold", "Hips", 9, 0.75)
        orb(P, (x * 0.345, 0, 0.785), (0.028, 0.024, 0.032), GOLD, "Gold", "Hips", 10, 7)
    orb(P, (0, 0, 0.64), (0.09, 0.062, 0.07), GOLD, "Gold", "Hips", 14, 9)
    n = 26
    t = np.linspace(0, 1, n)
    for s in (1, -1):
        rows = []
        for u in t:
            w = 0.14 * (1 - 0.3 * u) * (1 if u < 0.86 else (1 - u) / 0.14 * 0.95 + 0.02)
            w += 0.05 * math.exp(-((u - 0.13) / 0.022) ** 2) - 0.03 * (u < 0.1)     # a waist above the guard, then two lugs
            w -= 0.02 * (0.2 < u < 0.84 and math.sin(u * 61 + s) > 0.86)            # nicks
            b, h, k = s * max(0.001, w), 0.655 + 2.171 * u, 1 - 0.35 * u
            rows.append([V(0, 0.016 * k, h), V(b * 0.2, 0.016 * k, h), V(b * 0.32, 0.027 * k, h), V(b * 0.68, 0.022 * k, h), V(b, 0, h),
                         V(b * 0.68, -0.022 * k, h), V(b * 0.32, -0.027 * k, h), V(b * 0.2, -0.016 * k, h), V(0, -0.016 * k, h)])
        v = np.array(rows).reshape(-1, 3)
        c = painted((0.2, 0.195, 0.2), rust=0.4, seed=3)(v * V(1, 4, 1))
        c = lerp(c, V(0.5, 0.49, 0.47), np.tile([0, 0, 0.35, 0.1, 0.9, 0.1, 0.35, 0, 0], n)[:, None])     # light on the edge and ridges
        c = c * np.tile([0.55, 0.6, 1, 1, 1, 1, 1, 0.6, 0.55], n)[:, None]                               # the groove down the middle
        grid(P, rows, lambda q, c=c: c, "Iron", "Hips", False, out=(0, 0, 1.7))
        split_edges(P, 14)


def gaol_blade():
    """Hollis's sword is a gaol key as tall as a man: a ring to turn it by, and the wards cut in the end of the blade."""
    P = "hollis_sword"
    bronze = painted((0.4, 0.25, 0.08), wear=(0.7, 0.5, 0.2), rust=0.3)
    iron = painted(IRON, rust=0.5)
    grip(P, 0.03, 0.5, 0.022)
    # the bow of the key: three rings
    for x, z, r in ((0, -0.075, 0.062), (-0.075, -0.015, 0.045), (0.075, -0.015, 0.045)):
        tube(P, [V(x + r * math.sin(a), 0, z + r * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 18)], 0.014, bronze, "Gold", "Hips", 7, cap=False)
    for z in (0.03, 0.27, 0.5):
        orb(P, (0, 0, z), (0.034, 0.034, 0.016), (0.4, 0.25, 0.08), "Gold", "Hips", 10, 6)
    # a guard like the bolt of a lock
    tube(P, [V(-0.2, 0, 0.53), V(0.2, 0, 0.53)], 0.032, iron, "Iron", "Hips", 6, 0.8)
    for x in (-0.2, 0.2):
        tube(P, [V(x - 0.016, 0, 0.53), V(x + 0.016, 0, 0.53)], 0.043, bronze, "Gold", "Hips", 8)
    orb(P, (0, 0, 0.53), (0.062, 0.05, 0.062), (0.4, 0.25, 0.08), "Gold", "Hips", 12, 8)
    top = 2.0
    hs = np.array([0.555, 0.62, 0.66, 0.9, 1.15, 1.4, 1.499, 1.5, 1.58, 1.581, 1.66, 1.661, 1.74, 1.741, 1.82, 1.821, 1.93, 1.96, top])
    for s in (1, -1):
        rows = []
        for i, h in enumerate(hs):
            w = 0.082 + 0.016 * (h - 0.55) if h > 0.64 else 0.062
            if s > 0 and h > 1.4995:          # the bit: teeth standing out past the edge, gaps between
                w = 0.2 if (1.4995 < h < 1.5805 or 1.6605 < h < 1.7405 or 1.8205 < h < 1.95) else 0.115
            if h > 1.95:
                w -= (h - 1.95) * (0.9 if s > 0 else 0.6)
            k = 1 - 0.2 * (h - 0.55)
            rows.append([V(0, 0.012 * k, h), V(s * w * 0.22, 0.012 * k, h), V(s * w * 0.34, 0.021 * k, h), V(s * w * 0.75, 0.017 * k, h), V(s * w, 0.002, h),
                         V(s * w, -0.002, h), V(s * w * 0.75, -0.017 * k, h), V(s * w * 0.34, -0.021 * k, h), V(s * w * 0.22, -0.012 * k, h), V(0, -0.012 * k, h)])
        v = np.array(rows).reshape(-1, 3)
        c = painted((0.21, 0.21, 0.22), rust=0.4, seed=s + 5)(v * V(1, 5, 1))
        c = lerp(c, V(0.5, 0.49, 0.47), np.tile([0, 0, 0.3, 0.1, 0.9, 0.9, 0.1, 0.3, 0, 0], len(hs))[:, None])
        c = c * np.tile([0.5, 0.55, 1, 1, 1, 1, 1, 1, 0.55, 0.5], len(hs))[:, None]
        grid(P, rows, lambda q, c=c: c, "Iron", "Hips", False, out=(0, 0, 1.3))
        split_edges(P, 14)
    # the slit through the bit, and the light in the groove
    for y in (-1, 1):
        for z in (0.78, 0.9, 1.02, 1.14, 1.26):
            orb(P, (0, y * 0.0125, z), (0.011, 0.0035, 0.034), (0.5, 1.0, 0.7), "Iron", "Hips", 8, 5, glow=0.75)


def hook():
    """Brannoc's hook: a cell door's worth of iron on a pole."""
    P = "brannoc_hook"
    tube(P, [V(0, 0, z) for z in np.linspace(0, 1.15, 16)], 0.024, lambda v: np.array(WOOD) * (1 + 0.5 * noise(v * V(1, 1, 0.15), 60))[:, None], "Cloth", "Hips", 9)
    grip(P, 0.08, 0.42, 0.027)
    for z in (0.02, 0.6, 0.98):
        tube(P, [V(0, 0, z), V(0, 0, z + 0.05)], 0.034, painted(IRON, rust=0.7), "Iron", "Hips", 10)
    p = curve([V(0, 0, 1.02), V(0.05, 0, 1.2), V(0.24, 0, 1.28), V(0.38, 0, 1.14), V(0.35, 0, 0.95), V(0.22, 0, 0.9)], 26)
    t = np.linspace(0, 1, 26)
    tube(P, p, 0.042 * (1 - t ** 3 * 0.93), painted((0.17, 0.16, 0.155), rust=0.6), "Iron", "Hips", 9, 0.5, up=(0, 1, 0))
    blade(P, [(0.03, -0.05, 1.02), (0.03, -0.16, 1.05), (0.02, -0.22, 1.13), (0.02, -0.2, 1.23), (0.03, -0.08, 1.27)], 0.016, (0.16, 0.15, 0.145), (0.42, 0.4, 0.38), seed=2)
    horn(P, [V(0.02, 0, 1.24), V(0.01, 0, 1.36), V(0.0, 0, 1.5)], 0.03, (0.17, 0.16, 0.155), "Hips", n=9, seg=6, ridges=0, kind="Iron", tip=(0.4, 0.38, 0.36))


def crozier():
    """The Abbot's staff of office, the crook grown round a coal."""
    P = "abbot_crozier"
    tube(P, [V(0, 0, z) for z in np.linspace(0, 1.55, 22)], 0.017, lambda v: V(0.06, 0.05, 0.048) * (1 + 0.5 * fbm(v, 20))[:, None], "Iron", "Hips", 9, glow=lambda v: smooth(0.5, 0.75, fbm(v, 16, 3)) * smooth(0.9, 1.5, v[:, 2]) * 0.8)
    grip(P, 0.6, 0.92, 0.023, (0.16, 0.05, 0.035))
    for z in (0.02, 0.55, 0.96, 1.5):
        orb(P, (0, 0, z), (0.034, 0.034, 0.024), GOLD, "Gold", "Hips", 12, 7)
    pts = [V(0.0, 0, 1.52)] + [V(0.13 + (0.15 - 0.075 * t) * math.cos(math.pi - t * 5.6), 0, 1.72 + (0.17 - 0.08 * t) * math.sin(math.pi - t * 5.6)) for t in np.linspace(0, 1, 12)]
    c = curve(pts, 40)
    tube(P, c, np.linspace(0.026, 0.012, 40), painted(GOLD, rust=0.4), "Gold", "Hips", 9, 0.8, up=(0, 1, 0))
    for i in range(5, 26, 4):
        d = c[i] - V(0.13, 0, 1.72); d /= np.linalg.norm(d)
        horn(P, [c[i], c[i] + d * 0.04, c[i] + d * 0.075 + V(0, 0, 0.02)], 0.013, (0.45, 0.26, 0.07), "Hips", n=7, seg=6, ridges=0, kind="Gold")
    orb(P, (0.13, 0, 1.72), 0.045, (1.0, 0.33, 0.06), "Gold", "Hips", 14, 10, bump=0.2, glow=1.0)


def great_cleaver():
    """Gorrak's: a slab off a cave door, saw-backed, on a thigh bone."""
    P = "gorrak_cleaver"
    tube(P, [V(0, 0, z) for z in np.linspace(-0.05, 0.62, 20)], [0.025 + 0.004 * math.sin(i * 1.3) for i in range(20)], lambda v: np.array(BONE) * 0.7 * (1 + 0.35 * fbm(v, 18))[:, None], "Bone", "Hips", 9)
    grip(P, 0.0, 0.36, 0.03)
    for x in (-0.02, 0.02):
        orb(P, (x, 0, -0.07), (0.034, 0.03, 0.036), BONE, "Bone", "Hips", 9, 7, bump=0.15)
    back = [(-0.05 - 0.035 * (i % 2), z) for i, z in enumerate(np.linspace(0.46, 1.24, 13))]
    blade(P, [(b, lerp(0.2, 0.33, min(1, (z - 0.46) / 0.5)) - (0.05 if abs(z - 0.92) < 0.04 else 0) - max(0, z - 1.12) * 0.9, z) for b, z in back], 0.021, (0.13, 0.125, 0.12), (0.4, 0.37, 0.34), seed=3)
    for z in (0.5, 0.58, 0.66):
        orb(P, (0.0, 0, z), (0.018, 0.034, 0.018), IRON, "Iron", "Hips", 8, 6)
    for z in (0.47, 0.6):
        tube(P, [V(0.045 * math.cos(a), 0.034 * math.sin(a), z + 0.01 * math.sin(a * 2)) for a in np.linspace(0, 6.3, 16)], 0.009, LEATHER, "Cloth", "Hips", 6, cap=False)


ALL = (great_cleaver, cleaver, bone_staff, king_sword, gaol_blade, hook, crozier)
