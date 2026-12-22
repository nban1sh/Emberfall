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
    P = "hollis"
    coat = cloth((0.085, 0.095, 0.085), 1.6, 0.15, 0.7, 4)
    cuirass(P, (0.12, 0.115, 0.11), RUST, z0=1.0, rust=0.75, off=0.012)
    # the long coat, open down the front, with a high collar
    skirt(P, "HoS", 1.1, 0.13, 0.13, coat, rag=0.12, folds=7, open_=0.85, nch=8, off=0.035, seed=5.0, back=0.05, depth=0.016)
    g = [[torso(z, a, 0.03 + 0.012 * math.sin(a * 5 + z * 9)) for a in np.linspace(0.42, 2 * math.pi - 0.42, 50)] for z in np.linspace(1.6, 1.07, 12)]
    grid(P, g, coat, "Cloth", 0.05, False, 0.006, (0.006, (0.05, 0.05, 0.045), "Cloth"), out=(0, 0, 1.3))
    for x in (-1, 1):
        g = []
        for t in np.linspace(0, 1, 10):
            r = 0.088 + 0.028 * t + 0.012 * math.sin(t * 5)
            c = J["LeftArm"] + (J["LeftHand"] - J["LeftArm"]) * lerp(-0.12, 0.86, t)
            g.append([(c + V(0, math.cos(w) * r * 0.85, math.sin(w) * r - 0.012 * t)) * V(x, 1, 1) for w in np.linspace(0, 2 * math.pi, 18, endpoint=False)])
        grid(P, g, coat, "Cloth", 0.05, True, 0.0, (0.008, (0.07, 0.06, 0.05), "Cloth"), out=lerp(J["LeftArm"], J["LeftHand"], 0.4) * V(x, 1, 1))
    g = [[V(math.sin(a) * lerp(0.105, 0.155, t), 0.0 - math.cos(a) * lerp(0.1, 0.15, t), lerp(1.63, 1.79 - 0.07 * math.cos(a), t)) for a in np.linspace(0.6, 2 * math.pi - 0.6, 34)] for t in np.linspace(0, 1, 6)]
    grid(P, g, coat, "Cloth", "Spine2", False, 0.007, (0.006, (0.05, 0.05, 0.045), "Cloth"), out=(0, 0, 1.7))
    # a shoulder cape
    g = [[V(math.sin(a) * lerp(0.13, 0.4, t ** 0.8), 0.03 - math.cos(a) * lerp(0.11, 0.235, t ** 0.8), lerp(1.66, 1.4 + bd.tatter(i, 60, 0.05, 3), t ** 1.5) + 0.05 * math.sin(a) ** 2 * math.sin(math.pi * min(1, t * 1.1))) for i, a in enumerate(np.linspace(0, 2 * math.pi, 60, endpoint=False))] for t in np.linspace(0, 1, 8)]
    grid(P, g, cloth((0.07, 0.08, 0.07), 1.7, 1.3, 0.5, 6), "Cloth", 0.06, True, out=(0, 0, 1.4))
    # the mask: a riveted iron face with one barred slit, under a wide-brimmed hat
    F = Full((-0.16, -0.2, -0.2), (0.16, 0.2, 0.17), 0.007)
    F.d[:] = 9
    F.ball((0, 0.012, 0.02), (0.1, 0.124, 0.125), 0.02)
    F.ball((0, -0.04, -0.075), (0.082, 0.1, 0.085), 0.03)
    F.cone((0, -0.128, 0.03), (0, -0.142, -0.05), 0.012, 0.016, 0.015)
    F.cone((-0.075, -0.13, 0.012), (0.075, -0.13, 0.012), 0.0125, 0.0125, 0.004, cut=True)
    for x in (-0.05, -0.025, 0.025, 0.05):
        F.cone((x, -0.16, -0.045), (x, -0.12, -0.1), 0.0065, 0.0065, 0.003, cut=True)
    v, f, n = solid(F, 4200)
    o = hollow(F, v, n, 0.01, 0.022)
    c = painted((0.17, 0.165, 0.16), rust=0.8, seed=3)(v * 1.6)
    c = lerp(c, V(0.012, 0.01, 0.01), smooth(0.9, 0.35, o)[:, None] * 0.96)
    add(P, v * HK + hd(0, 0, 0), f, c, "Iron", "Head")
    tube(P, [hd(x, -0.132 + 1.6 * x * x, 0.012) for x in np.linspace(-0.066, 0.066, 9)], 0.006, (0.5, 1.0, 0.7), "Eye", "Head", 6)
    for a in np.linspace(-1.2, 1.2, 9):
        for z in (0.052, -0.03):
            orb(P, hd(math.sin(a) * 0.1, 0.01 - math.cos(a) * 0.126, z), 0.0065, STEEL, "Iron", "Head", 6, 5)
    hat = lambda v: np.array((0.055, 0.045, 0.04)) * (1 + 0.5 * fbm(v, 10))[:, None]
    n = 48
    prof = ((0.0, 0.17), (0.055, 0.168), (0.082, 0.15), (0.1, 0.1), (0.112, 0.062), (0.17, 0.05), (0.235, 0.055))
    g = [[hd(math.sin(a) * r, 0.012 - math.cos(a) * r * 1.12, z + (r / 0.235) ** 4 * (0.035 * math.sin(a) ** 2 - 0.03 * math.cos(a) + 0.012 * math.sin(a * 5))) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)] for r, z in prof]
    grid(P, g, hat, "Cloth", "Head", True, 0.005, None, 0.004, out=hd(0, 0, -0.1))
    tube(P, [hd(math.sin(a) * 0.112, 0.012 - math.cos(a) * 0.126, 0.072) for a in np.linspace(0, 2 * math.pi, 40)], 0.011, (0.15, 0.1, 0.05), "Cloth", "Head", 6, 0.6, cap=False)
    # chains crossed over the chest, a belt, the ring of keys and a grave lantern
    for sx in (1, -1):
        pts = [torso(lerp(1.6, 1.06, t), sx * lerp(-0.75, 0.8, t), 0.05) for t in np.linspace(0, 1, 22)]
        links(P, pts, 0.026, 0.05)
    belt(P, 1.065, 0.026, LEATHER, off=0.045, buckle=IRON)
    p = torso(1.05, -0.95, 0.07)
    nm = chain("HoK", "Hips", [p - V(0, 0, 0.075 * k) for k in range(5)], "heavy")
    links(P, [p, p - V(0, 0, 0.1)], 0.02, ("rigid", nm))
    rc = p - V(0, 0, 0.185)
    tube(P, [rc + V(0.0, math.sin(a), math.cos(a)) * 0.085 for a in np.linspace(0, 2 * math.pi, 26)], 0.0075, (0.22, 0.2, 0.17), "Iron", nm + "2", 7, cap=False)
    for i, a in enumerate(np.linspace(2.0, 4.3, 7)):
        k0 = rc + V(0.006 * (-1) ** i, math.sin(a) * 0.085, math.cos(a) * 0.085)
        d = V(0.012 * (-1) ** i, math.sin(a) * 0.35, -1); d /= np.linalg.norm(d)
        L = 0.12 + 0.03 * (i % 3)
        c_ = BRASS if i % 3 == 0 else (0.2, 0.19, 0.18)
        s_ = np.cross(d, V(1, 0, 0))
        tube(P, [k0 + (d * math.cos(b) + s_ * math.sin(b)) * 0.018 + d * 0.012 for b in np.linspace(0, 2 * math.pi, 10)], 0.004, c_, "Iron", nm + "3", 5, cap=False)
        tube(P, [k0 + d * 0.03, k0 + d * L], 0.0055, c_, "Iron", nm + "3", 6)
        for q in (0.72, 0.88, 1.0):
            tube(P, [k0 + d * L * q, k0 + d * L * q + s_ * 0.026], 0.005, c_, "Iron", nm + "3", 5)
    p = torso(1.05, 1.15, 0.09)
    nm = chain("HoL", "Hips", [p - V(0, 0, 0.09 * k) for k in range(5)], "heavy")
    links(P, [p, p - V(0, 0, 0.12)], 0.02, ("rigid", nm))
    c = p - V(0, 0, 0.23)
    for z, r in ((0.09, 0.03), (0.07, 0.06), (0.062, 0.062), (-0.075, 0.058), (-0.095, 0.05)):
        tube(P, [c + V(0, 0, z), c + V(0, 0, z - 0.012)], r, IRON, "Iron", nm + "3", 12)
    for a in np.linspace(0, 2 * math.pi, 6, endpoint=False):
        tube(P, [c + V(math.cos(a) * 0.052, math.sin(a) * 0.052, 0.065), c + V(math.cos(a) * 0.052, math.sin(a) * 0.052, -0.08)], 0.005, IRON, "Iron", nm + "3", 5)
    tube(P, [c + V(0, 0, -0.07), c + V(0, 0, -0.03), c, c + V(0, 0, 0.045)], [0.03, 0.036, 0.024, 0.002], (0.45, 1.0, 0.65), "Eye", nm + "3", 9)
    pauldron(P, "Right", -1, 0.15, 3, (0.15, 0.14, 0.135), RUST, rust=0.7)
    limb_plate(P, J["LeftForeArm"] * V(-1, 1, 1), J["LeftHand"] * V(-1, 1, 1), 0.06, 0.045, "RightForeArm", (0.15, 0.14, 0.135), RUST, rust=0.7, face=(0, 0, 1))


# ------------------------------------------------------------------ floor 5: Mother Wrack
def wrack():
    P = "wrack"
    pale = cloth((0.33, 0.37, 0.34), 1.6, 0.05, 0.9, 8, (0.035, 0.06, 0.045))
    g = [[torso(z, a, 0.012 + 0.004 * math.sin(a * 19 + z * 50), 0.93) for a in np.linspace(0, 2 * math.pi, 64, endpoint=False)] for z in np.linspace(1.5, 1.0, 14)]
    grid(P, g, pale, "Cloth", 0.045, True, out=(0, 0, 1.3))
    g = [[V(math.sin(a) * lerp(0.1, 0.3, t), 0.02 - math.cos(a) * lerp(0.095, 0.17, t), lerp(1.63, 1.45, t ** 1.6) + 0.06 * math.sin(a) ** 2 * math.sin(math.pi * min(1, t * 1.05))) for a in np.linspace(0, 2 * math.pi, 60, endpoint=False)] for t in np.linspace(0, 1, 7)]
    grid(P, g, pale, "Cloth", 0.05, True, out=(0, 0, 1.4))
    skirt(P, "WrS", 1.08, 0.02, 0.17, pale, rag=0.16, folds=13, nch=10, off=0.015, back=0.34, seed=1.6, depth=0.026, n=110, rows=20)
    skirt(P, "WrO", 1.07, 0.34, 0.1, cloth((0.24, 0.28, 0.25), 1.07, 0.3, 0.9, 5, (0.03, 0.05, 0.04)), rag=0.5, folds=9, nch=6, off=0.032, open_=0.9, seed=4.0)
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
    strands(P, "WrH", 74, 0.85, 0.016, (0.09, 0.1, 0.09), arc=2.55, nch=6, seed=5, drop=0.05)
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
        for i, a in enumerate(np.linspace(-2.62, 2.62, n)):
            d = V(math.sin(a), math.cos(a), 0)
            if t < 0.3:
                s = t / 0.3
                p = hd(d[0] * 0.118 * math.sin(s * 1.57), 0.0 + d[1] * 0.138 * math.sin(s * 1.57), 0.03 + 0.12 * math.cos(s * 1.57))
            else:
                s = (t - 0.3) / 0.7
                L = 0.8 - bd.tatter(i, n, 0.28, 2.0)
                p = hd(d[0] * 0.118, d[1] * 0.138, 0.03) + d * (0.1 * s + 0.016 * math.sin(a * 9 + s * 3) * s) - V(0, 0, L * s)
            row.append(p); U.append((a + 2.4) / 4.8 * 6 - 0.5); S.append(np.clip((cen[2] + 0.05 - p[2]) / 0.24, 0, 3))
        g.append(row)
    S, U = np.array(S), np.clip(U, 0, 5)
    hold = smooth(0.5, 0.0, S)
    we = W(len(S)).put("Head", hold)
    for k in range(6):
        we.chain(chs[k], S, np.clip(1 - np.abs(U - k), 0, 1) * (1 - hold))
    grid(P, g, cloth((0.3, 0.34, 0.32), 1.95, 1.05, 0.75, 9, (0.04, 0.065, 0.05)), "Cloth", we.done(), out=cen - V(0, 0, 0.2))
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
        orb(P, p - V(0, 0, 0.31), (0.055, 0.05, 0.065), (0.16, 0.18, 0.16), "Bone", nm + "3", 12, 9, bump=0.25, bs=14, seed=i)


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
