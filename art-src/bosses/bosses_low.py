"""Bosses of floors 1 to 6: Vurn, Gutmaw, Morcant, Keeper Hollis, Mother Wrack and Brannoc."""
import kit
from forms import *

B = bd.sculpt(1.0)


# ------------------------------------------------------------------ floor 1: Vurn the Bonecaller
def bonecaller():
    P = "vurn"
    hide = cloth((0.17, 0.115, 0.075), TOP + 0.1, 0.4, 0.8, 2)
    # a cowl of hides round the shoulders, ragged, over a second longer one
    for off, z1, sd in ((0.035, 1.26, 1.0), (0.055, 1.4, 4.0)):
        g = []
        for t in np.linspace(0, 1, 9):
            row = []
            for i, a in enumerate(np.linspace(0, 2 * math.pi, 60, endpoint=False)):
                rx = lerp(0.085, 0.31, t ** 0.75) + off * 0.5
                ry = lerp(0.085, 0.2, t ** 0.7) + off * 0.5
                z = lerp(J["Neck"][2] + 0.02, z1 + bd.tatter(i, 60, 0.13, sd), t ** 1.4) + 0.05 * abs(math.sin(a)) ** 2 * math.sin(math.pi * min(1, t * 1.1))
                row.append(V(math.sin(a) * rx, 0.02 - math.cos(a) * ry, z) * (1 + 0.012 * math.sin(a * 11 + sd)))
            g.append(row)
        grid(P, g, hide, "Cloth", 0.06, True, out=(0, 0, 1.4))
    skirt(P, "VuS", 1.05, 0.22, 0.09, cloth((0.2, 0.15, 0.1), 1.05, 0.2, 0.85, 3), rag=0.42, folds=8, open_=0.5, nch=6, seed=2.0)
    strips(P, "VuT", 1.05, 0.62, (-0.55, 0.0, 0.5), 0.05, (0.24, 0.17, 0.11))
    belt(P, 1.055, 0.02, LEATHER, off=0.035)
    # the great skull he wears over his own: a stag's, with broken antlers
    c = hd(0, -0.02, 0.085)
    F = Full((-0.2, -0.42, -0.2), (0.2, 0.2, 0.2), 0.009)
    F.d[:] = 9
    F.ball((0, 0.04, 0.03), (0.105, 0.12, 0.075), 0.02)
    F.cone((0, -0.03, 0.02), (0, -0.27, -0.055), 0.075, 0.034, 0.03)
    F.cone((0, -0.27, -0.055), (0, -0.33, -0.075), 0.034, 0.028, 0.02)
    for x in (-1, 1):
        F.ball((x * 0.082, -0.05, 0.03), (0.036, 0.042, 0.032), 0.014, cut=True)
        F.cone((x * 0.045, -0.02, 0.065), (x * 0.095, -0.075, 0.062), 0.017, 0.014, 0.02)
        F.cone((x * 0.02, -0.34, -0.05), (x * 0.016, -0.25, -0.022), 0.012, 0.01, 0.01, cut=True)
        F.cone((x * 0.075, 0.08, 0.07), (x * 0.09, 0.09, 0.1), 0.03, 0.025, 0.02)
    F.ball((0, 0.04, -0.075), (0.092, 0.13, 0.085), 0.02, cut=True)
    v, f, n = solid(F, 2600)
    o = hollow(F, v, n, 0.012, 0.03)
    col = np.array(BONE) * (1.0 + 0.3 * fbm(v, 16))[:, None]
    col = lerp(col, V(0.05, 0.035, 0.025), smooth(0.95, 0.45, o)[:, None] * 0.93)
    add(P, v * HK + c, f, col, "Bone", "Head")
    for x in (-1, 1):
        r = c + V(x * 0.09, 0.09, 0.1) * HK
        main = [r, r + V(x * 0.13, 0.08, 0.13), r + V(x * 0.3, 0.05, 0.26), r + V(x * 0.36, -0.06, 0.46)]
        if x < 0:
            main = main[:3] + [r + V(x * 0.33, 0.0, 0.32)]
        horn(P, main, 0.027, (0.25, 0.17, 0.1), "Head", n=20, ridges=0.08, tip=(0.55, 0.48, 0.34))
        for q, e in ((main[1], V(x * 0.0, -0.13, 0.12)), (main[2], V(x * 0.12, 0.02, 0.15)), (main[2], V(-x * 0.02, -0.12, 0.11))):
            horn(P, [q, q + e * 0.6 + V(0, 0, -0.01), q + e], 0.017, (0.27, 0.19, 0.11), "Head", n=9, ridges=0.05, tip=(0.55, 0.48, 0.34))
        # teeth and charms strung from the antlers
        nm = chain("VuA" + ("L" if x > 0 else "R"), "Head", [main[2] + V(0, 0, -0.03 - 0.08 * k) for k in range(4)], "charm")
        tube(P, [main[2] + V(0, 0, -0.27 * t) for t in np.linspace(0, 1, 10)], 0.0035, LEATHER, "Cloth", ("chain", nm), 5)
        skull(P, main[2] + V(0, 0, -0.27), 0.032, nm + "3")
        for k, z in enumerate((-0.09, -0.14, -0.19)):
            horn(P, [main[2] + V(0.0, 0, z), main[2] + V(0.012 * (-1) ** k, -0.004, z - 0.025), main[2] + V(0.022 * (-1) ** k, -0.004, z - 0.045)], 0.007, BONE, nm + str(min(3, k + 1)), n=6, seg=6)
    # ribs of something larger, rising from his back like a fan
    for x in (-1, 1):
        for k in range(4):
            b = V(x * 0.035, 0.13, 1.6 - 0.085 * k)
            s = 1.0 - 0.13 * k
            horn(P, [b, b + V(x * 0.15, 0.17, 0.1) * s, b + V(x * 0.36, 0.13, 0.24) * s, b + V(x * 0.43, -0.03, 0.42) * s],
                 0.022 * s, BONE, "Spine2", n=18, ridges=0.04, tip=(0.6, 0.53, 0.38))
    tube(P, [V(0, 0.13, z) for z in np.linspace(1.67, 1.26, 9)], [0.03, 0.036] * 4 + [0.03], np.array(BONE) * 0.7, "Bone", "Spine2", 8)
    # skulls: one on each shoulder, a string of small ones over the chest and at the belt
    for sd, x in SIDES:
        skull(P, J["LeftArm"] * V(x, 1, 1) + V(-0.03 * x, -0.02, 0.105), 0.095, sd + "Shoulder", turn=x * 0.5)
    for i, a in enumerate(np.linspace(-0.8, 0.8, 7)):
        p = torso(1.52 - 0.13 * math.cos(a * 1.7), a * 0.85, 0.075)
        skull(P, p, 0.036 if i % 2 else 0.046, "Spine2", turn=a * 0.8)
    for i, a in enumerate((-1.2, -0.8, 0.85, 1.3)):
        p = torso(1.03, a, 0.055)
        nm = chain("VuB%s" % "ABCD"[i], "Hips", [p - V(0, 0, 0.07 * k) for k in range(4)], "charm")
        tube(P, [p - V(0, 0, 0.21 * t) for t in np.linspace(0, 1, 8)], 0.0035, LEATHER, "Cloth", ("chain", nm), 5)
        skull(P, p - V(0, 0, 0.23), 0.045, nm + "3", turn=a)


# ------------------------------------------------------------------ floor 2: Gutmaw
def gutmaw():
    P = "gutmaw"
    F = bd.sculpt(1.0)
    c = V(0, -0.17, 1.13)
    # a belly that hangs, a hunch, and the mouth that opened in it
    F.ball(c + V(0, 0.06, 0.0), (0.33, 0.29, 0.27), 0.08)
    F.ball(V(0.19, -0.02, 1.0), (0.17, 0.19, 0.13), 0.07)
    F.ball(V(0.1, 0.19, 1.58), (0.2, 0.13, 0.17), 0.09)
    F.ball(V(0.13, -0.17, 1.42), (0.13, 0.09, 0.09), 0.05)
    F.ball(J["LeftArm"] + V(0.06, 0.0, 0.01), (0.15, 0.12, 0.125), 0.06)
    F.ball(lerp(J["LeftForeArm"], J["LeftHand"], 0.3), (0.16, 0.085, 0.09), 0.05)
    F.ball(hd(0.0, -0.05, -0.13), (0.085, 0.07, 0.05), 0.04)
    q = V(0, -0.405, 1.12)
    F.ball(q + V(0, 0.02, 0), (0.262, 0.1, 0.135), 0.03)                 # swollen lips
    F.ball(q + V(0, -0.01, 0), (0.212, 0.2, 0.075), 0.035, cut=True)
    F.ball(q + V(0, 0.1, 0), (0.17, 0.16, 0.1), 0.03, cut=True)
    np.clip(F.d, -0.5, 0.5, out=F.d)

    def paint(v, n, c, occ):
        e = np.linalg.norm((v - q - V(0, 0.03, 0)) / V(0.262, 0.17, 0.135), axis=1)
        c = lerp(c, V(0.3, 0.05, 0.035) * (1 + 0.3 * noise(v, 40))[:, None], smooth(1.3, 0.85, e)[:, None] * 0.9)
        deep = smooth(0.8, 0.5, np.linalg.norm((v - q - V(0, 0.08, 0)) / V(0.24, 0.24, 0.12), axis=1))
        c = lerp(c, V(0.055, 0.006, 0.006), deep[:, None])
        # stitched seams up the belly to the throat
        seam = smooth(0.012, 0.004, np.abs(v[:, 0] + 0.02 * np.sin(v[:, 2] * 40))) * smooth(1.24, 1.27, v[:, 2]) * smooth(-0.05, -0.1, v[:, 1])
        return lerp(c, V(0.1, 0.02, 0.02), seam[:, None] * 0.9), 0.0
    flesh(P, F, 17000, (0.3, 0.27, 0.17), (0.55, 0.47, 0.31), (0.06, 0.035, 0.03), (0.3, 0.09, 0.07), extra=paint, soft=0.045)
    face_bits(P, 1, size=1.6)
    # teeth, two uneven rows, long as fingers
    rng = np.random.default_rng(4)
    for up in (1, -1):
        for i in range(13):
            a = lerp(-1.28, 1.28, i / 12) + rng.uniform(-0.04, 0.04)
            x = 0.215 * math.sin(a)
            b = V(x, q[1] + 0.02 + 0.06 * (1 - math.cos(a)) - 0.022, q[2] + up * (0.092 * math.cos(a) + 0.004))
            L = rng.uniform(0.055, 0.1) * (0.6 + 0.5 * math.cos(a))
            horn(P, [b, b + V(-x * 0.06, -0.022, -up * L * 0.55), b + V(-x * 0.15, 0.004, -up * L)], 0.0145, (0.5, 0.4, 0.22), "Spine", n=8, seg=7, ridges=0.03, tip=(0.62, 0.55, 0.38))
    # a tongue that lolls out on its own bones
    t0 = q + V(0.02, 0.05, -0.045)
    pts = [t0, t0 + V(0.01, -0.12, -0.025), t0 + V(0.03, -0.17, -0.1), t0 + V(0.03, -0.165, -0.2), t0 + V(0.035, -0.15, -0.3)]
    nm = chain("GuT", "Spine", pts, "tongue")
    k = curve(pts, 18)
    tube(P, k, 0.05 * (1 - np.linspace(0, 1, 18) ** 2.5 * 0.8), lambda v: V(0.33, 0.06, 0.06) * (1 + 0.35 * noise(v, 30))[:, None], "Skin", ("chain", nm), 10, 0.4, up=(1, 0, 0))
    # iron staples over the seam
    for z in np.linspace(1.3, 1.5, 5):
        y = -bd.reach(F, V(0, 0, z), V(0, -1, 0), 0.6, 0.05)
        tube(P, [V(-0.035, y + 0.004, z), V(-0.034, y - 0.012, z), V(0.034, y - 0.012, z + 0.006), V(0.035, y + 0.004, z + 0.006)], 0.0055, IRON, "Iron", "Spine1", 6)
    # a torn harness, a kilt of hide strips, and hooks with what he is saving for later
    pts = belt(P, 0.985, 0.03, LEATHER, body=F, off=0.012, buckle=None)
    skirt(P, "GuS", 0.99, 0.42, 0.04, cloth((0.2, 0.11, 0.07), 1.0, 0.4, 0.9, 5), rag=0.3, folds=7, nch=6, seed=3.0, body=F, off=0.02, rows=12)
    strips(P, "GuK", 0.985, 0.4, (0.6, 0.95, -0.6, -1.0, 2.6, 3.6), 0.055, (0.17, 0.09, 0.055), body=F, off=0.035, thick=0.006)
    for sx in (1, -1):
        g = []
        for t in np.linspace(0, 1, 26):
            a = lerp(-0.35, math.pi + 0.35, t)
            x = sx * lerp(0.26, 0.17, math.sin(max(0, min(math.pi, a))))
            d = V(0, -math.cos(a), math.sin(a)); d /= np.linalg.norm(d)
            cc = V(x, 0.02, 1.4)
            r = bd.reach(F, cc, d, 0.55, 0.05) + 0.012
            g.append([cc + d * r + V(w, 0, 0) for w in (-0.035, 0, 0.035)])
        g = np.array(g)
        for _ in range(3):
            g[1:-1] = 0.5 * g[1:-1] + 0.25 * (g[2:] + g[:-2])
        grid(P, g, lambda v: np.array(LEATHER) * (1 + 0.4 * fbm(v, 14))[:, None], "Cloth", 0.05, False, 0.007, out=(0, 0, 1.4))
    for i, a in enumerate((-1.35, 1.25, 1.7)):
        d = V(math.sin(a), -math.cos(a), 0)
        p = d * (bd.reach(F, V(0, 0, 0.98), d, 0.6, 0.05) + 0.045) + V(0, 0, 0.98)
        nm = chain("GuH%s" % "ABC"[i], "Hips", [p - V(0, 0, 0.09 * k) for k in range(5)], "heavy")
        links(P, [p, p - V(0, 0, 0.25)], 0.026, ("rigid", nm))
        h = p - V(0, 0, 0.27)
        tube(P, curve([h + V(0, 0, 0.03), h - V(0, 0, 0.05), h + V(0.035, 0, -0.1), h + V(0.07, 0, -0.06), h + V(0.065, 0, -0.02)], 12), np.linspace(0.009, 0.003, 12), IRON, "Iron", nm + "4", 7)
        if i < 2:
            m = h + V(0.03, 0, -0.17)
            tube(P, [m + V(0, 0, 0.1), m + V(0.01, 0, 0.05), m, m - V(0, 0, 0.07)], [0.03, 0.055, 0.06, 0.03], lambda v: lerp(V(0.35, 0.07, 0.055), V(0.55, 0.42, 0.33), smooth(0.1, 0.5, fbm(v, 14))[:, None]), "Skin", nm + "4", 10, 0.7, bump=0.2)
            tube(P, [m - V(0, 0, 0.05), m - V(0, 0, 0.15)], [0.013, 0.013], BONE, "Bone", nm + "4", 7)
            orb(P, m - V(0, 0, 0.155), 0.022, BONE, "Bone", nm + "4", 8, 6)
    # one shoulder armoured with a pot lid and spikes
    pauldron(P, "Right", -1, 0.2, 2, IRON, RUST, rust=0.8, lift=0.0)
    a = J["LeftArm"] * V(-1, 1, 1)
    spikes(P, [a + V(-0.05, y, 0.17) for y in (-0.09, 0.0, 0.09)], [V(-0.35, y * 3, 1) for y in (-0.09, 0, 0.09)], 0.12, 0.022, IRON, "RightShoulder")


# ------------------------------------------------------------------ floor 3: Morcant the Hollow King
def king():
    P = "morcant"
    col, rim = (0.16, 0.155, 0.17), GOLD
    cuirass(P, col, rim, muscle=0.012, rust=0.35, off=0.014)
    # gilded barrow-work on the chest: a sun of spirals
    for k in range(3):
        r = 0.028 + 0.022 * k
        pts = [torso(1.42 + r * math.sin(a) * 1.05, r * math.cos(a) / 0.19, 0.034) + V(0, -0.012 * (1 - k * 0.4), 0) for a in np.linspace(0, 2 * math.pi, 26)]
        tube(P, pts, 0.0052, GOLD, "Gold", "Spine2", 6, cap=False)
    for k in range(12):
        a = 2 * math.pi * k / 12
        q = [torso(1.42 + r * math.sin(a) * 1.05, r * math.cos(a) / 0.19, 0.026) for r in (0.08, 0.125 if k % 2 else 0.105)]
        tube(P, q, [0.007, 0.002], GOLD, "Gold", "Spine2", 6)
    orb(P, torso(1.42, 0, 0.042), (0.021, 0.014, 0.021), (1.0, 0.16, 0.06), "Gold", "Spine2", glow=0.9)
    for sd, x in SIDES:
        pauldron(P, sd, x, 0.15, 4, col, rim, flare=0.05)
        m = V(x, 1, 1)
        orb(P, J["LeftArm"] * m + V(x * 0.045, 0, 0.165), (0.04, 0.045, 0.025), GOLD, "Gold", sd + "Arm", 12, 7)
        spikes(P, [J["LeftArm"] * m + V(x * 0.045, 0, 0.18)], [V(x * 0.35, 0.0, 1)], 0.16, 0.024, (0.42, 0.25, 0.07), sd + "Arm", "Gold", 0.12)
        limb_plate(P, J["LeftForeArm"] * m, J["LeftHand"] * m, 0.05, 0.036, sd + "ForeArm", col, rim, fin=0.02, face=(0, 0, 1))
        limb_plate(P, J["LeftUpLeg"] * m, J["LeftLeg"] * m, 0.082, 0.06, sd + "UpLeg", col, rim, 0.18, 0.93, arc=2.4)
        limb_plate(P, J["LeftLeg"] * m, J["LeftFoot"] * m, 0.056, 0.046, sd + "Leg", col, rim, -0.08, 0.98, fin=0.02)
        orb(P, J["LeftLeg"] * m + V(0, -0.055, 0.0), (0.05, 0.03, 0.058), painted(col)(np.zeros((1, 3)))[0], "Iron", sd + "Leg", 12, 8)
        f, t = J["LeftFoot"] * m, J["LeftToeBase"] * m          # sabatons
        d = J["LeftToe_End"] * m - t
        for k, (c, r) in enumerate(((lerp(f, t, 0.35), 0.06), (lerp(f, t, 0.7), 0.055), (t + d * 0.15, 0.05), (t + d * 0.6, 0.04))):
            orb(P, c + V(0, 0, 0.022), (r, r * 1.3, r * 0.75), np.array(col) * (1 + 0.1 * k), "Iron", sd + ("Foot" if k < 2 else "ToeBase"), 12, 7)
        # tassets on straps
        nm = chain("MoT" + sd[0], "Hips", [torso(1.0, x * 0.62, 0.05) + V(x * 0.02 * k, -0.012 * k, -0.12 * k) for k in range(4)], "plate")
        for k in range(3):
            g = [[torso(1.02, x * (0.62 + w), 0.05 - 0.004 * k) + V(x * 0.02 * (k + t), -0.012 * (k + t) - 0.014 * (1 - (w / 0.42) ** 2), -0.115 * (k + t) - 0.02 * (w / 0.42) ** 2 * t) for w in np.linspace(-0.42, 0.42, 9)] for t in np.linspace(0, 1.1, 5)]
            grid(P, g, painted(col, seed=k), "Iron", nm + str(k + 1), False, 0.007, (0.006, rim, "Gold"), 0.002, out=(0, 0, 0.9))
    skirt(P, "MoS", 1.03, 0.2, 0.07, cloth((0.17, 0.03, 0.035), 1.03, 0.2, 0.85, 1), rag=0.3, folds=9, nch=8, off=0.02, seed=1.0)
    # the front cloth with his device
    strips(P, "MoF", 1.03, 0.62, (0.0,), 0.095, (0.2, 0.035, 0.04), off=0.055)
    belt(P, 1.03, 0.024, (0.16, 0.1, 0.05), off=0.05, buckle=GOLD)
    cape(P, "MoC", cloth((0.13, 0.022, 0.03), TOP + 0.1, 0.05, 0.85, 7, (0.025, 0.012, 0.012)), top=TOP + 0.12, z1=0.03, w0=0.24, w1=0.52, y0=0.17, rag=0.26, out=0.26)
    fur(P, [V(-0.34, -0.02, TOP + 0.1), V(-0.22, 0.1, TOP + 0.13), V(0, 0.15, TOP + 0.145), V(0.22, 0.1, TOP + 0.13), V(0.34, -0.02, TOP + 0.1)], 0.055, (0.1, 0.075, 0.055), 0.07, 150, 0.075, 2)
    for x in (-1, 1):
        fur(P, [V(0.34 * x, -0.02, TOP + 0.1), V(0.25 * x, -0.13, TOP + 0.055), V(0.13 * x, -0.165, TOP - 0.0)], 0.042, (0.1, 0.075, 0.055), 0.06, 55, 0.06, 4)
        orb(P, V(0.13 * x, -0.185, TOP - 0.01), (0.032, 0.016, 0.032), GOLD, "Gold", "Spine2", 14, 7)
    links(P, [V(0.13 * u, -0.2 - 0.012 * (1 - u * u), TOP - 0.012 - 0.05 * (1 - u * u)) for u in np.linspace(-1, 1, 14)], 0.018, "Spine2", col=(0.42, 0.25, 0.07), kind="Gold")
    # the crown: a tall broken ring of blades on a jewelled band
    cen = hd(0, 0.01, 0.055)
    n = 44
    band = [[cen + V(math.sin(a) * (0.093 + e), -math.cos(a) * (0.112 + e), z + 0.012 * math.cos(a)) * V(HK, HK, HK) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)] for z, e in ((0.042, 0.004), (0.02, 0.008), (-0.004, 0.006))]
    band = [[cen + (p - cen * V(HK, HK, HK)) for p in r] for r in band]
    grid(P, band, painted(GOLD, wear=(0.7, 0.5, 0.2), rust=0.25), "Gold", "Head", True, 0.006, (0.0065, GOLD, "Gold"), out=cen)
    for i in range(12):
        a = 2 * math.pi * i / 12
        d = V(math.sin(a), -math.cos(a), 0)
        b = cen + V(d[0] * 0.1, d[1] * 0.12, 0.036 + 0.012 * math.cos(a)) * HK
        L = (0.2 if i % 2 == 0 else 0.115) * (1.12 if i == 0 else 1) * (0.35 if i in (4, 9) else 1)
        s = V(d[1], -d[0], 0) * -1
        rows = [[b + V(0, 0, L * t) + d * (0.035 * t * t * (L / 0.2)) + s * w * 0.021 * (1 - t ** 1.7 * 0.93) * (1 + 0.45 * math.sin(math.pi * t)) + d * 0.006 * (1 - abs(w)) for w in (-1, -0.4, 0, 0.4, 1)] for t in np.linspace(0, 1, 7)]
        grid(P, rows, painted(GOLD, wear=(0.7, 0.5, 0.2), rust=0.3, seed=i), "Gold", "Head", False, 0.006, out=cen)
        if i % 2 == 0:
            orb(P, cen + V(d[0] * 0.104, d[1] * 0.123, 0.014 + 0.012 * math.cos(a)) * HK, (0.012, 0.012, 0.015), (0.9, 0.12, 0.05), "Gold", "Head", 8, 6, glow=0.8)
    # what is left of his hair and beard
    strands(P, "MoH", 34, 0.42, 0.013, (0.36, 0.34, 0.31), arc=2.0, nch=4, seed=2)
    nm = chain("MoB", "Head", [hd(0, -0.075, -0.1), hd(0, -0.1, -0.2), hd(0, -0.1, -0.3), hd(0, -0.09, -0.4)], "hair")
    for i in range(17):
        u = lerp(-1, 1, i / 16)
        r = hd(0.052 * u, -0.098 + 0.055 * u * u, -0.088 + 0.03 * u * u)
        L = (0.31 - 0.12 * abs(u)) * RNG.uniform(0.75, 1.1)
        pts = curve([r, r + V(0.01 * u, -0.028, -0.3 * L), r + V(-0.02 * u, -0.022, -0.65 * L), r + V(-0.035 * u, 0.0, -L)], 9)
        tube(P, pts, 0.0125 * (1 - np.linspace(0, 1, 9) ** 2 * 0.95), np.array((0.4, 0.38, 0.34)) * RNG.uniform(0.6, 1.2), "Cloth", ("chain", nm), 5, 0.55)


# ------------------------------------------------------------------ floor 4: Keeper Hollis
def hollis():
    """The gaol's warden, plated like one of its doors: a barred helm under an iron brim, a barred window in the
    breastplate with the light of those he keeps behind it, shackles for cuffs, and the keys and lantern."""
    P = "hollis"
    plate, dark, rim = (0.2, 0.205, 0.215), (0.1, 0.1, 0.108), (0.38, 0.235, 0.075)
    soul = (0.5, 1.0, 0.7)
    rivet = (0.4, 0.4, 0.4)
    bar = painted((0.3, 0.3, 0.305), rust=0.35, seed=4)
    coat = cloth((0.075, 0.1, 0.1), 1.1, 0.15, 0.7, 4)

    def stud(p, how, r=0.0085, col=rivet):
        orb(P, p, (r, r * 0.8, r), col, "Iron", how, 6, 4)

    cuirass(P, plate, rim, z0=1.0, rust=0.3, off=0.022, ridge=0.004)
    # straps of iron round the plate, studded like a cell door's
    for z in (1.125, 1.215):
        tube(P, [torso(z, a, 0.032) for a in np.linspace(-math.pi, math.pi, 44)], 0.024, painted(dark, rust=0.5), "Iron", 0.045, 7, 0.4, cap=False, up=(0, 0, 1))
        for a in np.linspace(-1.35, 1.35, 9):
            stud(torso(z, a, 0.044), "Spine1", 0.0105)
    # the window: an arch cut in the breast, lit from behind, barred
    lo, hi, half = 1.27, 1.5, 0.52
    top = lambda u: hi - 0.075 * abs(u) ** 2.4
    g = [[torso(lerp(lo, top(u), t), u * half, 0.047) for u in np.linspace(-1, 1, 17)] for t in np.linspace(0, 1, 9)]
    back = lambda v: lerp(V(0.03, 0.05, 0.045), V(*soul), (smooth(1.5, 1.3, v[:, 2]) * (0.45 + 0.45 * fbm(v, 14)))[:, None])
    gv = np.array(g).reshape(-1, 3)
    grid(P, g, back, "Iron", "Spine2", out=(0, 0, 1.4), glow=np.clip(smooth(1.52, 1.28, gv[:, 2]) * (0.42 + 0.75 * fbm(gv, 11)), 0, 1) * 0.8)
    for u in np.linspace(-0.72, 0.72, 5):
        tube(P, [torso(lerp(lo - 0.01, top(u) + 0.008, t), u * half, 0.062) for t in np.linspace(0, 1, 6)], 0.0105, bar, "Iron", "Spine2", 7)
    tube(P, [torso(1.375, u * half, 0.069) for u in np.linspace(-1, 1, 12)], 0.0085, bar, "Iron", "Spine2", 6, 0.6, up=(0, 0, 1))
    frame_ = [torso(lo, u * half, 0.056) for u in np.linspace(1, -1, 11)] + [torso(lerp(lo, top(1), t), -half, 0.056) for t in (0.33, 0.66)] \
        + [torso(top(u), u * half, 0.056) for u in np.linspace(-1, 1, 15)] + [torso(lerp(top(1), lo, t), half, 0.056) for t in (0.33, 0.66, 1.0)]
    tube(P, frame_, 0.0165, painted(rim, wear=(0.7, 0.5, 0.2), rust=0.3), "Gold", "Spine2", 7, cap=False)
    for u, z in [(u, lo) for u in (-0.95, -0.32, 0.32, 0.95)] + [(u, top(u)) for u in (-0.95, -0.5, 0, 0.5, 0.95)]:
        stud(torso(z, u * half, 0.075), "Spine2", 0.0095)
    # a high collar of plate
    g = [[V(math.sin(a) * lerp(0.13, 0.168, t), 0.008 - math.cos(a) * lerp(0.125, 0.16, t), lerp(1.6, 1.725 - 0.075 * math.cos(a), t)) for a in np.linspace(0.42, 2 * math.pi - 0.42, 34)] for t in np.linspace(0, 1, 6)]
    grid(P, g, painted(plate, rust=0.3, seed=7), "Iron", "Spine2", False, 0.009, (0.009, rim, "Gold"), out=(0, 0, 1.6))

    # the helm: a bucket of riveted iron, its face a barred gate, under a wide iron brim
    F = Full((-0.18, -0.22, -0.24), (0.18, 0.21, 0.2), 0.007)
    F.d[:] = 9
    F.ball((0, 0.008, 0.03), (0.112, 0.134, 0.125), 0.02)
    F.cone((0, -0.006, 0.02), (0, -0.018, -0.125), 0.118, 0.098, 0.03)
    for z, w in ((0.026, 0.062), (-0.005, 0.06), (-0.035, 0.056), (-0.065, 0.05), (-0.09, 0.044)):       # the gateway of the face
        F.cone((-w, -0.142, z), (w, -0.142, z), 0.028, 0.028, 0.006, cut=True)
    v, f, n = solid(F, 4200)
    o = hollow(F, v, n, 0.01, 0.022)
    c = painted(plate, rust=0.35, seed=3)(v * 1.6)
    gate = smooth(0.094, 0.082, np.abs(v[:, 0])) * smooth(0.062, 0.05, v[:, 2]) * smooth(-0.13, -0.115, v[:, 2]) * (v[:, 1] < 0) * smooth(0.004, -0.004, F.at(v * V(1, 1.06, 1)) - 0.012)
    gate = np.maximum(gate, smooth(0.9, 0.35, o))
    c = lerp(c, V(0.01, 0.013, 0.012), gate[:, None] * 0.97)
    add(P, v * HK + hd(0, 0, 0), f, c, "Iron", "Head")
    for x in (-1, 1):       # two eyes far back in the dark
        orb(P, hd(x * 0.036, -0.122, -0.012), (0.021, 0.014, 0.0115), soul, "Eye", "Head", 10, 6)
    for x in (-0.066, -0.033, 0.0, 0.033, 0.066):
        k = 1 - (x / 0.13) ** 2
        tube(P, [hd(x, -0.146 * k, 0.052), hd(x * 0.97, -0.156 * k, 0.0), hd(x * 0.9, -0.153 * k, -0.06), hd(x * 0.8, -0.14 * k, -0.115)], 0.0062, bar, "Iron", "Head", 6)
    for z, w, y in ((-0.028, 0.09, 0.15), (-0.108, 0.07, 0.143)):
        tube(P, [hd(w * u, -y + 0.05 * u * u, z) for u in np.linspace(-1, 1, 9)], 0.0085, painted(rim, rust=0.3), "Gold", "Head", 6, 0.6, up=(0, 0, 1))
    for a in np.linspace(-2.6, 2.6, 13):
        stud(hd(math.sin(a) * 0.121, 0.006 - math.cos(a) * 0.14, 0.05), "Head", 0.0075)
    k = 48          # crown and brim in one, dipping before and behind
    prof = ((0.0, 0.17), (0.045, 0.165), (0.082, 0.147), (0.108, 0.112), (0.12, 0.074), (0.15, 0.062), (0.2, 0.052), (0.25, 0.034))
    g = [[hd(math.sin(a) * r, 0.006 - math.cos(a) * r * 1.13, z + (r / 0.25) ** 3 * (0.026 * math.sin(a) ** 2 - 0.016 * math.cos(a))) for a in np.linspace(0, 2 * math.pi, k, endpoint=False)] for r, z in prof]
    grid(P, g, painted((0.17, 0.172, 0.18), rust=0.4, seed=9), "Iron", "Head", True, 0.007, None, 0.003, out=hd(0, 0, -0.1))
    tube(P, g[-1] + g[-1][:1], 0.0095, painted(rim, wear=(0.7, 0.5, 0.2), rust=0.3), "Gold", "Head", 6, cap=False)
    tube(P, [hd(math.sin(a) * 0.123, 0.006 - math.cos(a) * 0.139, 0.082) for a in np.linspace(0, 2 * math.pi, 40)], 0.0125, painted(dark, rust=0.4), "Iron", "Head", 6, 0.6, cap=False, up=(0, 0, 1))
    for q in (0, math.pi / 2):          # two straps over the crown
        tube(P, [hd(math.sin(q) * r * s, 0.006 - math.cos(q) * r * s * 1.13, z + 0.006) for r, z, s in [(r, z, -1) for r, z in prof[4:0:-1]] + [(0, 0.17, 1)] + [(r, z, 1) for r, z in prof[1:5]]],
             0.011, painted(dark, rust=0.4), "Iron", "Head", 6, 0.55, up=(0, 0, 1))
    for a in np.linspace(0, 2 * math.pi, 14, endpoint=False):
        stud(hd(math.sin(a) * 0.205, 0.006 - math.cos(a) * 0.205 * 1.13, 0.06 + 0.55 * (0.026 * math.sin(a) ** 2 - 0.016 * math.cos(a))), "Head", 0.008)

    # plate on every limb, shackles for cuffs
    for sd, x in SIDES:
        m = V(x, 1, 1)
        pauldron(P, sd, x, 0.185 if x > 0 else 0.165, 4, plate, rim, flare=0.05, rust=0.3)
        a = J["LeftArm"] * m
        for y in (-0.1, -0.035, 0.035, 0.1):
            stud(a + V(x * 0.0, y * 1.1, math.sqrt(max(0.0, 0.178 ** 2 - y * y)) + 0.012 + (0.02 if x > 0 else 0)), sd + "Arm", 0.013)
        limb_plate(P, J["LeftArm"] * m, J["LeftForeArm"] * m, 0.07, 0.056, sd + "Arm", plate, rim, 0.35, 0.95, rust=0.3, face=(0, 0, 1))
        orb(P, J["LeftForeArm"] * m, (0.066, 0.066, 0.066), painted(dark)(np.zeros((1, 3)))[0] * 1.6, "Iron", sd + "ForeArm", 12, 8)
        limb_plate(P, J["LeftForeArm"] * m, J["LeftHand"] * m, 0.066, 0.05, sd + "ForeArm", plate, rim, 0.1, 0.78, rust=0.3, face=(0, 0, 1))
        w0, w1 = lerp(J["LeftForeArm"], J["LeftHand"], 0.8) * m, lerp(J["LeftForeArm"], J["LeftHand"], 1.0) * m
        tube(P, [w0, lerp(w0, w1, 0.12), lerp(w0, w1, 0.88), w1], [0.062, 0.07, 0.068, 0.06], painted(dark, rust=0.45), "Iron", sd + "ForeArm", 14)
        for t in (0.06, 0.94):
            tube(P, [lerp(w0, w1, t - 0.05), lerp(w0, w1, t + 0.05)], 0.075, painted(rim, rust=0.35), "Gold", sd + "ForeArm", 14)
        p = lerp(w0, w1, 0.5) - V(0, 0, 0.075)
        nm = chain("HoM" + sd[0], sd + "ForeArm", [p - V(0, 0, 0.085 * i) for i in range(4)], "charm")
        links(P, [p + V(0, 0, 0.02), p - V(0, 0, 0.25)], 0.024, ("rigid", nm))
        h, k1 = J["LeftHand"] * m, J["LeftHandMiddle1"] * m
        orb(P, lerp(h, k1, 0.55) + V(0, 0, 0.016), (0.052, 0.05, 0.024), plate, "Iron", sd + "Hand", 12, 7)
        limb_plate(P, J["LeftUpLeg"] * m, J["LeftLeg"] * m, 0.098, 0.074, sd + "UpLeg", plate, rim, 0.2, 0.93, rust=0.3, arc=2.4)
        limb_plate(P, J["LeftLeg"] * m, J["LeftFoot"] * m, 0.07, 0.06, sd + "Leg", plate, rim, -0.06, 0.98, rust=0.3, fin=0.018)
        orb(P, J["LeftLeg"] * m + V(0, -0.07, 0.0), (0.058, 0.032, 0.066), dark, "Iron", sd + "Leg", 12, 8)
        stud(J["LeftLeg"] * m + V(0, -0.104, 0.0), sd + "Leg", 0.018, rim)
        f_, t_ = J["LeftFoot"] * m, J["LeftToeBase"] * m
        d = J["LeftToe_End"] * m - t_
        for i, (c_, r) in enumerate(((lerp(f_, t_, 0.3), 0.066), (lerp(f_, t_, 0.7), 0.06), (t_ + d * 0.15, 0.054), (t_ + d * 0.6, 0.044))):
            orb(P, c_ + V(0, 0, 0.024), (r, r * 1.35, r * 0.72), np.array(plate) * (0.8 + 0.1 * i), "Iron", sd + ("Foot" if i < 2 else "ToeBase"), 12, 7)
        nm = chain("HoT" + sd[0], "Hips", [torso(1.0, x * 0.62, 0.05) + V(x * 0.02 * i, -0.012 * i, -0.12 * i) for i in range(4)], "plate")
        for i in range(3):
            g = [[torso(1.02, x * (0.62 + w), 0.055 - 0.004 * i) + V(x * 0.02 * (i + t), -0.012 * (i + t) - 0.014 * (1 - (w / 0.42) ** 2), -0.115 * (i + t)) for w in np.linspace(-0.42, 0.42, 9)] for t in np.linspace(0, 1.1, 5)]
            grid(P, g, painted(plate, rust=0.3, seed=i), "Iron", nm + str(i + 1), False, 0.008, (0.007, rim, "Gold"), 0.002, out=(0, 0, 0.9))
            for w in (-0.3, 0.3):
                stud(g[3][4 + int(np.sign(w)) * 3] + V(0, -0.009, 0), nm + str(i + 1), 0.0095)

    # the long coat under it, open down the front, and what is left of a cape
    skirt(P, "HoS", 1.06, 0.13, 0.13, coat, rag=0.14, folds=7, open_=0.95, nch=8, off=0.03, seed=5.0, back=0.05, depth=0.016)
    cape(P, "HoC", cloth((0.06, 0.095, 0.095), TOP + 0.08, 0.3, 0.7, 6), top=TOP + 0.08, z1=0.42, w0=0.19, w1=0.36, rag=0.3, ncol=31, nrow=16, folds=9, y0=0.165, seed=2.0, out=0.17)

    # belt with a lock for a buckle, a loop of chain slung under it, the ring of keys, the lantern
    belt(P, 1.055, 0.03, LEATHER, off=0.048)
    b0 = torso(1.045, 0, 0.075)
    grid(P, [[b0 + V(x_, -0.004 * (1 - abs(x_) / 0.06), z_) for x_ in np.linspace(-w_, w_, 7)] for z_, w_ in ((0.062, 0.035), (0.045, 0.056), (-0.03, 0.06), (-0.065, 0.04), (-0.085, 0.012))],
         painted(rim, wear=(0.7, 0.5, 0.2), rust=0.25), "Gold", "Hips", False, 0.022, (0.006, dark, "Iron"), out=(0, 0.1, 1.04))
    orb(P, b0 + V(0, -0.0175, 0.012), (0.0145, 0.005, 0.0145), (0.01, 0.01, 0.01), "Iron", "Hips", 10, 5)
    tube(P, [b0 + V(0, -0.0175, 0.006), b0 + V(0, -0.0175, -0.036)], [0.006, 0.0095], (0.01, 0.01, 0.01), "Iron", "Hips", 6, 0.5, up=(0, 1, 0))
    links(P, [torso(1.03, a, 0.1) - V(0, 0, 0.14 * (1 - (a / 0.85) ** 2)) for a in np.linspace(-0.85, 0.85, 18)], 0.027, "Hips", col=(0.27, 0.265, 0.265))
    p = torso(1.05, -1.0, 0.1)
    nm = chain("HoK", "Hips", [p - V(0, 0, 0.09 * i) for i in range(5)], "heavy")
    links(P, [p, p - V(0, 0, 0.09)], 0.022, ("rigid", nm))
    R = 0.115
    rc = p - V(0, 0, 0.09 + R)
    tube(P, [rc + V(0.0, math.sin(a), math.cos(a)) * R for a in np.linspace(0, 2 * math.pi, 30)], 0.0105, painted((0.3, 0.29, 0.27), rust=0.4), "Iron", nm + "2", 7, cap=False)
    for i, a in enumerate(np.linspace(1.9, 4.4, 6)):
        k0 = rc + V(0.009 * (-1) ** i, math.sin(a) * R, math.cos(a) * R)
        d = V(0.03 * (-1) ** i, math.sin(a) * 0.35, -1); d /= np.linalg.norm(d)
        L = 0.17 + 0.045 * (i % 3)
        c_ = (0.5, 0.31, 0.1) if i % 2 == 0 else (0.33, 0.32, 0.31)
        kd = "Gold" if i % 2 == 0 else "Iron"
        s_ = np.cross(d, V(1, 0, 0))
        tube(P, [k0 + (d * math.cos(b) + s_ * math.sin(b)) * 0.027 + d * 0.018 for b in np.linspace(0, 2 * math.pi, 12)], 0.0065, c_, kd, nm + "3", 5, cap=False)
        tube(P, [k0 + d * 0.044, k0 + d * L], 0.008, c_, kd, nm + "3", 6)
        for q in (0.72, 0.86, 0.98):
            tube(P, [k0 + d * L * q, k0 + d * L * q + s_ * (0.042 if q != 0.86 else 0.03)], 0.0075, c_, kd, nm + "3", 5)
    p = torso(1.05, 1.15, 0.115)
    nm = chain("HoL", "Hips", [p - V(0, 0, 0.09 * i) for i in range(5)], "heavy")
    links(P, [p, p - V(0, 0, 0.12)], 0.022, ("rigid", nm))
    c = p - V(0, 0, 0.245)
    for z, r in ((0.105, 0.03), (0.085, 0.062), (0.07, 0.076), (-0.085, 0.072), (-0.105, 0.06)):
        tube(P, [c + V(0, 0, z), c + V(0, 0, z - 0.015)], r, painted(rim if r > 0.07 else dark, rust=0.3), "Gold" if r > 0.07 else "Iron", nm + "3", 8)
    for a in np.linspace(0, 2 * math.pi, 6, endpoint=False):
        tube(P, [c + V(math.cos(a) * 0.064, math.sin(a) * 0.064, 0.07), c + V(math.cos(a) * 0.064, math.sin(a) * 0.064, -0.09)], 0.0065, bar, "Iron", nm + "3", 5)
    tube(P, [c + V(0, 0, -0.08), c + V(0, 0, -0.035), c, c + V(0, 0, 0.055)], [0.036, 0.044, 0.03, 0.002], soul, "Eye", nm + "3", 9)


# ------------------------------------------------------------------ floor 5: Mother Wrack
def drowned_face(P):
    """A mouth fallen open far too wide, light running from her eyes like tears, and long black nails."""
    # lips of drawn skin round a black pit, longer than any jaw should allow
    ring = [(math.sin(a) * (0.026 + 0.004 * math.cos(a)), -0.062 - 0.05 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 26)]
    tube(P, [hd(x, -0.101 + abs(x) * 0.55 + max(0, -z - 0.07) * 0.22, z) for x, z in ring], 0.0075, (0.2, 0.25, 0.23), "Skin", "Head", 7, bump=0.3, cap=False)
    orb(P, hd(0, -0.083, -0.064), (0.027 * HK, 0.02 * HK, 0.05 * HK), (0.004, 0.006, 0.006), "Skin", "Head", 14, 10)
    for i in range(7):
        x = (i - 3) * 0.0066
        top = hd(x, -0.1 + abs(x) * 0.6, -0.02 - abs(x) * 0.5)
        horn(P, [top, top - V(0, 0, 0.012), top - V(0, -0.002, 0.021 + 0.008 * (i % 2))], 0.0036, (0.4, 0.38, 0.27), "Head", n=5, seg=5, ridges=0)
        low = hd(x * 0.8, -0.092 + abs(x) * 0.6, -0.108 + abs(x) * 0.5)
        horn(P, [low, low + V(0, 0, 0.009), low + V(0, 0.002, 0.016 + 0.007 * ((i + 1) % 2))], 0.0034, (0.36, 0.34, 0.24), "Head", n=5, seg=5, ridges=0)
    for sd, x in SIDES:
        # black hollows round the eyes and the tears that have worn their way down from them
        for j, (dx, L) in enumerate(((0.0, 0.085), (0.011, 0.055), (-0.009, 0.045))):
            q = [hd((0.031 + dx + 0.004 * math.sin(t * 7 + j)) * x, -0.099 + 0.012 * abs(dx) / 0.01 + 0.014 * t, -0.006 - L * t) for t in np.linspace(0, 1, 9)]
            tube(P, q, 0.003 * np.linspace(1.0, 0.35, 9), (0.3, 0.5, 0.42), "Skin", "Head", 6, 0.5, glow=0.42 - 0.1 * j)
        for fi in ("Index", "Middle", "Ring", "Thumb"):
            a, b = J["LeftHand%s3" % fi], J["LeftHand%s4" % fi]
            d = (b - a) / np.linalg.norm(b - a)
            m = V(x, 1, 1)
            ln = 0.06 if fi == "Thumb" else 0.115
            horn(P, [lerp(a, b, 0.5) * m, (b + d * ln * 0.45 + V(0, 0, 0.008)) * m, (b + d * ln - V(0, 0, 0.03)) * m], 0.0095, (0.02, 0.022, 0.02), sd + "Hand" + fi + "3", tip=(0.09, 0.11, 0.09), n=8, seg=6, ridges=0)


def wrack():
    P = "wrack"
    # Nick, Dec 25: the pale gown read as one soft lump. Grave-dark now, so face, hands and glow stand out.
    pale = cloth((0.06, 0.082, 0.08), 1.6, 0.2, 0.95, 8, (0.012, 0.022, 0.02))
    g = [[torso(z, a, 0.012 + 0.004 * math.sin(a * 19 + z * 50), 0.93) for a in np.linspace(0, 2 * math.pi, 64, endpoint=False)] for z in np.linspace(1.5, 1.0, 14)]
    grid(P, g, pale, "Cloth", 0.045, True, out=(0, 0, 1.3))
    g = [[V(math.sin(a) * lerp(0.1, 0.3, t), 0.02 - math.cos(a) * lerp(0.095, 0.17, t), lerp(1.63, 1.45, t ** 1.6) + 0.06 * math.sin(a) ** 2 * math.sin(math.pi * min(1, t * 1.05))) for a in np.linspace(0, 2 * math.pi, 60, endpoint=False)] for t in np.linspace(0, 1, 7)]
    grid(P, g, pale, "Cloth", 0.05, True, out=(0, 0, 1.4))
    # she floats: the gown runs on past her feet and thins out to rags
    skirt(P, "WrS", 1.08, -0.28, 0.1, pale, rag=0.62, folds=13, nch=10, off=0.015, back=0.3, seed=1.6, depth=0.026, n=110, rows=20)
    skirt(P, "WrO", 1.07, 0.34, 0.1, cloth((0.036, 0.05, 0.048), 1.07, 0.3, 0.9, 5, (0.01, 0.018, 0.016)), rag=0.5, folds=9, nch=6, off=0.032, open_=0.9, seed=4.0)
    # long torn sleeves that trail below the hands
    for sd, x in SIDES:
        g, ww = [], []
        a0, a1 = J["LeftArm"], J["LeftHand"]
        nm = chain("WrL" + sd[0], sd + "ForeArm", [(lerp(J["LeftForeArm"], a1, 0.75) + V(0, 0.0, -0.05 - 0.15 * k)) * V(x, 1, 1) for k in range(4)], "cloth")
        for t in np.linspace(0, 1, 12):
            row = []
            for i, w in enumerate(np.linspace(0, 2 * math.pi, 22, endpoint=False)):
                r = 0.06 + 0.035 * max(0, 1 - t * 3) + 0.035 * t
                dn = max(0, -math.sin(w))
                c = V(lerp(a0[0] - 0.12, a1[0] - 0.03 - bd.tatter(i, 22, 0.09, x), t), lerp(a0[1], a1[1], t), a0[2])
                row.append((c + V(0, math.cos(w) * r * (1 - 0.4 * dn * t), math.sin(w) * r - dn ** 1.5 * t ** 2.2 * (0.42 - bd.tatter(i, 22, 0.15, 2)))) * V(x, 1, 1))
            g.append(row)
        v = np.array(g).reshape(-1, 3)
        dn = np.clip((a0[2] - 0.07 - v[:, 2]) / 0.12, 0, 1)
        bi, bw = bd.weigh(v, 0.05)
        we = W(len(v))
        for k in range(4):
            for b in np.unique(bi[:, k]):
                we.put(kit.NAMES[b], np.where(bi[:, k] == b, bw[:, k], 0) * (1 - dn))
        we.chain(nm, np.clip((a0[2] - 0.05 - v[:, 2]) / 0.15, 0, 3), dn)
        grid(P, g, pale, "Cloth", we.done(), True, out=lerp(a0, a1, 0.5) * V(x, 1, 1))
        # drowned weed wound on the wrists, hanging
        for k in range(3):
            p = (lerp(J["LeftForeArm"], a1, 0.35 + 0.22 * k) + V(0, -0.03, -0.05)) * V(x, 1, 1)
            wn = chain("WrW%s%s" % (sd[0], "ABC"[k]), sd + "ForeArm", [p - V(0, 0, 0.11 * j) for j in range(4)], "hair")
            for j in range(2):
                q = [p + V(0.012 * j, 0.01 * j, 0) - V(0, 0, 0.36 * t) + V(0.02 * math.sin(t * 9 + k + j), 0.01 * math.cos(t * 7), 0) for t in np.linspace(0, 1, 11)]
                tube(P, q, 0.014 * np.sin(np.linspace(0.5, 3.1, 11)), lambda v: V(0.05, 0.1, 0.045) * (1 + 0.5 * noise(v, 30))[:, None], "Cloth", ("chain", wn), 6, 0.25)
    strands(P, "WrH", 84, 1.15, 0.017, (0.035, 0.042, 0.04), arc=2.4, nch=6, seed=5, drop=0.05)
    drowned_face(P)
    # the veil: thin, torn, held by a ring of drift-bone, falling past her face and down her back
    cen = hd(0, 0.01, 0.0)
    n, rows = 56, 16
    chs = []
    for k in range(6):
        a = lerp(-2.4, 2.4, (k + 0.5) / 6)
        d = V(math.sin(a), math.cos(a), 0)
        chs.append(chain("WrV" + "ABCDEF"[k], "Head", [cen + V(d[0] * 0.125, d[1] * 0.14, 0.05) + d * 0.07 * t - V(0, 0, 0.72 * t) for t in (0, 0.33, 0.66, 1.0)], "veil"))
    g, S, U = [], [], []
    for t in np.linspace(0, 1, rows):
        row = []
        for i, a in enumerate(np.linspace(-2.1, 2.1, n)):
            d = V(math.sin(a), math.cos(a), 0)
            if t < 0.3:
                s = t / 0.3
                p = hd(d[0] * 0.118 * math.sin(s * 1.57), 0.0 + d[1] * 0.138 * math.sin(s * 1.57), 0.03 + 0.12 * math.cos(s * 1.57))
            else:
                s = (t - 0.3) / 0.7
                L = 0.62 - bd.tatter(i, n, 0.42, 2.0)
                p = hd(d[0] * 0.118, d[1] * 0.138, 0.03) + d * (0.1 * s + 0.016 * math.sin(a * 9 + s * 3) * s) - V(0, 0, L * s)
            row.append(p); U.append((a + 2.4) / 4.8 * 6 - 0.5); S.append(np.clip((cen[2] + 0.05 - p[2]) / 0.24, 0, 3))
        g.append(row)
    S, U = np.array(S), np.clip(U, 0, 5)
    hold = smooth(0.5, 0.0, S)
    we = W(len(S)).put("Head", hold)
    for k in range(6):
        we.chain(chs[k], S, np.clip(1 - np.abs(U - k), 0, 1) * (1 - hold))
    grid(P, g, cloth((0.085, 0.11, 0.104), 1.95, 1.05, 0.85, 9, (0.02, 0.035, 0.03)), "Cloth", we.done(), out=cen - V(0, 0, 0.2))
    tube(P, [hd(math.sin(a) * 0.121, -math.cos(a) * 0.141, 0.045 + 0.014 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 34)], 0.011, BONE, "Bone", "Head", 7, bump=0.25, cap=False)
    for i, a in enumerate(np.linspace(-1.1, 1.1, 9)):
        b = hd(math.sin(a) * 0.124, -math.cos(a) * 0.144, 0.05)
        horn(P, [b, b + V(math.sin(a) * 0.02, -math.cos(a) * 0.02, 0.05), b + V(math.sin(a) * 0.03, -math.cos(a) * 0.015, 0.075 + 0.05 * (i % 2))], 0.0095, BONE, "Head", n=8, seg=6)
    belt(P, 1.075, 0.012, (0.16, 0.13, 0.08), off=0.03)
    # stones she was drowned with, tied at the waist
    for i, a in enumerate((-0.7, 0.75)):
        p = torso(1.06, a, 0.06)
        nm = chain("WrR%s" % "AB"[i], "Hips", [p - V(0, 0, 0.11 * k) for k in range(4)], "heavy")
        tube(P, [p - V(0, 0, 0.27 * t) for t in np.linspace(0, 1, 9)], 0.006, (0.2, 0.16, 0.1), "Cloth", ("chain", nm), 6)
        orb(P, p - V(0, 0, 0.31), (0.055, 0.05, 0.065), (0.07, 0.08, 0.075), "Bone", nm + "3", 12, 9, bump=0.25, bs=14, seed=i)


# ------------------------------------------------------------------ floor 6: Brannoc the Gaoler
def gaoler():
    P = "brannoc"
    F = bd.sculpt(1.0)
    F.ball(J["LeftArm"] + V(0.05, 0.0, 0.012), (0.16, 0.13, 0.135), 0.06)
    F.ball(lerp(J["LeftArm"], J["LeftForeArm"], 0.5) + V(0, -0.02, 0.02), (0.13, 0.09, 0.085), 0.05)
    F.ball(lerp(J["LeftForeArm"], J["LeftHand"], 0.28), (0.17, 0.09, 0.095), 0.05)
    F.ball(V(0.13, -0.15, 1.45), (0.14, 0.085, 0.095), 0.04)
    F.ball(V(0.1, 0.16, 1.6), (0.18, 0.11, 0.14), 0.08)
    F.ball(lerp(J["LeftUpLeg"], J["LeftLeg"], 0.35), (0.12, 0.12, 0.18), 0.06)
    np.clip(F.d, -0.5, 0.5, out=F.d)

    def paint(v, n, c, occ):
        # old lash scars across the back and chest
        s = noise(v * V(1, 1, 1), 5, 7)
        lash = smooth(0.03, 0.0, np.abs(np.sin((v[:, 2] * 1.0 + v[:, 0] * 0.8 + 0.05 * s) * 26)) - 0.02) * smooth(0.1, 0.4, noise(v, 6, 4)) * smooth(1.0, 1.1, v[:, 2])
        return lerp(c, V(0.38, 0.27, 0.22), lash[:, None] * 0.6), 0.0
    flesh(P, F, 15000, (0.2, 0.235, 0.175), (0.43, 0.44, 0.32), (0.035, 0.04, 0.035), (0.18, 0.09, 0.07), extra=paint, soft=0.04)
    face_bits(P, 1, eyes=False)
    # the helm: an iron pail with a cell window in it, bolted to a collar
    n = 40
    cen = hd(0, 0.0, 0.0)
    prof = ((0.17, 0.02), (0.168, 0.075), (0.15, 0.125), (0.1, 0.142), (-0.06, 0.15), (-0.17, 0.162))
    g = []
    for z, r in prof:
        row = []
        for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
            w = 1 / max(abs(math.sin(a)) ** 2.6 + abs(math.cos(a)) ** 2.6, 1e-3) ** (1 / 2.6)
            row.append(cen + V(math.sin(a) * r * w, 0.0 - math.cos(a) * r * 1.08 * w, z))
        g.append(row)
    grid(P, g, painted((0.14, 0.14, 0.14), rust=0.75, seed=6), "Iron", "Head", True, 0.008, None, 0.004, out=cen)
    y = cen[1] - 0.172
    grid(P, [[V(x, y - 0.004, cen[2] + z) for x in np.linspace(-0.088, 0.088, 5)] for z in (0.055, 0.0, -0.045)], (0.006, 0.006, 0.006), "Iron", "Head", out=cen)
    fr = [V(-0.095, y - 0.012, cen[2] + 0.062), V(0.095, y - 0.012, cen[2] + 0.062), V(0.095, y - 0.012, cen[2] - 0.052), V(-0.095, y - 0.012, cen[2] - 0.052)]
    for a, b in zip(fr, fr[1:] + fr[:1]):
        tube(P, [a, b], 0.012, (0.18, 0.17, 0.165), "Iron", "Head", 6)
    for x in (-0.06, -0.02, 0.02, 0.06):
        tube(P, [V(x, y - 0.016, cen[2] + 0.06), V(x, y - 0.016, cen[2] - 0.05)], 0.0075, (0.18, 0.17, 0.165), "Iron", "Head", 6)
    for x in (-0.04, 0.04):
        orb(P, V(x, y - 0.006, cen[2] + 0.012), (0.014, 0.006, 0.011), (0.5, 1.0, 0.7), "Eye", "Head", 8, 6)
    for z in (0.088, -0.09, -0.155):
        tube(P, [cen + V(math.sin(a), -math.cos(a) * 1.08, 0) * 0.158 / max(abs(math.sin(a)) ** 2.6 + abs(math.cos(a)) ** 2.6, 1e-3) ** (1 / 2.6) + V(0, 0, z) for a in np.linspace(0, 2 * math.pi, 40)], 0.0115, (0.17, 0.16, 0.155), "Iron", "Head", 6, 0.6, cap=False)
        for a in np.linspace(0, 2 * math.pi, 14, endpoint=False):
            w = 0.166 / max(abs(math.sin(a)) ** 2.6 + abs(math.cos(a)) ** 2.6, 1e-3) ** (1 / 2.6)
            orb(P, cen + V(math.sin(a) * w, -math.cos(a) * 1.08 * w, z), 0.009, STEEL, "Iron", "Head", 6, 5)
    spikes(P, [cen + V(0, 0.02 + 0.06 * k, 0.165 - 0.012 * k * k) for k in range(-1, 3)], [V(0, 0.18 * k, 1) for k in range(-1, 3)], 0.1, 0.017, IRON, "Head")
    # a stock across the shoulders: heavy collar, spiked pauldrons
    g = [[V(math.sin(a) * r, 0.0 - math.cos(a) * r * 0.86, z + 0.02 * math.sin(a) ** 2) for a in np.linspace(0, 2 * math.pi, 40, endpoint=False)] for r, z in ((0.17, 1.72), (0.2, 1.69), (0.26, 1.655), (0.3, 1.61))]
    grid(P, g, painted((0.14, 0.14, 0.14), rust=0.7), "Iron", "Spine2", True, 0.01, (0.011, (0.16, 0.12, 0.1), "Iron"), 0.004, out=(0, 0, 1.55))
    for sd, x in SIDES:
        pauldron(P, sd, x, 0.205, 3, (0.14, 0.14, 0.14), (0.17, 0.11, 0.08), rust=0.65, flare=0.03)
        c = J["LeftArm"] * V(x, 1, 1)
        for k in range(2):
            ys = (-0.12, 0.0, 0.12)
            spikes(P, [c + V(x * (0.0 + 0.075 * k), yy, 0.205 - 0.03 * k - abs(yy) * 0.5) for yy in ys], [V(x * (0.35 + 0.3 * k), yy * 3.5, 1) for yy in ys], 0.12 - 0.02 * k, 0.021, (0.17, 0.165, 0.16), sd + ("Shoulder" if k == 0 else "Arm"))
        # shackles with the chain he swings
        wr = lerp(J["LeftForeArm"], J["LeftHand"], 0.85) * V(x, 1, 1)
        limb_plate(P, J["LeftForeArm"] * V(x, 1, 1), J["LeftHand"] * V(x, 1, 1), 0.085, 0.072, sd + "ForeArm", (0.15, 0.145, 0.14), RUST, 0.5, 0.95, rust=0.7, face=(0, 0, 1))
        p = wr + V(0, -0.02, -0.08)
        nn = 7 if x > 0 else 5
        nm = chain("BrA" + sd[0], sd + "ForeArm", [p - V(0, 0, 0.12 * k) for k in range(nn)], "heavy")
        links(P, [p, p - V(0, 0, 0.12 * (nn - 1) - 0.03)], 0.042, ("rigid", nm))
        if x > 0:
            e = p - V(0, 0, 0.12 * (nn - 1) + 0.05)
            orb(P, e, 0.075, (0.13, 0.125, 0.12), "Iron", nm + "6", 14, 10, bump=0.08)
            dd = [V(1, 0, 0), V(-1, 0, 0), V(0, 1, 0), V(0, -1, 0), V(0, 0, -1), V(.7, .7, -.3), V(-.7, .7, -.3), V(.7, -.7, -.3), V(-.7, -.7, -.3)]
            spikes(P, [e + d / np.linalg.norm(d) * 0.065 for d in dd], dd, 0.055, 0.016, STEEL, nm + "6")
    # chains wound over the chest, not lying flat: each sits on the skin
    for sx in (1, -1):
        for dz in (0, 0.055):
            pts = []
            for t in np.linspace(0, 1, 44):
                a = sx * lerp(-1.0, 2 * math.pi - 1.0, t)
                z = 1.36 + dz + 0.17 * math.cos(a + sx * 0.95)
                c0 = V(0, 0.0, z)
                d = V(math.sin(a), -math.cos(a), 0)
                pts.append(c0 + d * (min(bd.reach(F, c0, d, 0.6, 0.05), 0.3) + 0.018))
            pts = np.array(pts)
            for _ in range(2):
                pts[1:-1] = 0.5 * pts[1:-1] + 0.25 * (pts[2:] + pts[:-2])
            links(P, pts, 0.036, 0.05)
    belt(P, 0.99, 0.036, LEATHER, body=F, off=0.016, buckle=(0.2, 0.19, 0.18))
    skirt(P, "BrS", 1.0, 0.5, 0.05, cloth((0.12, 0.11, 0.085), 1.0, 0.45, 0.85, 3), rag=0.22, folds=7, nch=6, body=F, off=0.02, rows=12, seed=2.5)
    strips(P, "BrK", 0.985, 0.46, (-0.62, -0.3, 0.0, 0.3, 0.62, 2.5, 2.9, 3.4, 3.8), 0.06, (0.11, 0.065, 0.04), body=F, off=0.04, thick=0.008, tip=(0.2, 0.19, 0.18))
    for i, a in enumerate((-1.25, 1.3)):
        d = V(math.sin(a), -math.cos(a), 0)
        p = d * (bd.reach(F, V(0, 0, 0.98), d, 0.6, 0.05) + 0.05) + V(0, 0, 0.98)
        nm = chain("BrQ%s" % "AB"[i], "Hips", [p - V(0, 0, 0.08 * k) for k in range(5)], "heavy")
        links(P, [p, p - V(0, 0, 0.1)], 0.026, ("rigid", nm))
        r = p - V(0, 0, 0.19)
        s_ = V(math.cos(a), math.sin(a), 0)
        tube(P, [r + (s_ * math.sin(b) + V(0, 0, 1) * math.cos(b)) * 0.08 for b in np.linspace(0, 2 * math.pi, 24)], 0.009, BRASS, "Iron", nm + "2", 7, cap=False)
        for j, b in enumerate(np.linspace(2.1, 4.2, 5)):
            k0 = r + (s_ * math.sin(b) + V(0, 0, 1) * math.cos(b)) * 0.08
            L = 0.14 + 0.03 * (j % 2)
            tube(P, [k0, k0 - V(0, 0, L)], 0.0065, (0.22, 0.2, 0.18), "Iron", nm + "3", 6)
            for q in (0.75, 0.95):
                tube(P, [k0 - V(0, 0, L * q), k0 - V(0, 0, L * q) + s_ * 0.032], 0.0065, (0.22, 0.2, 0.18), "Iron", nm + "3", 5)
