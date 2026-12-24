"""Floor 15: Vhalgrath, the demon the kings chained under Aldmere, on the undead's rig.

A great horned brute with bat wings and a tail, his hide split by the fire inside him, the Ember
burning in his chest, and the broken irons of the kings' chain still on his wrists. He uses the
undead's clips; the wings are fixed to the upper back and the tail hangs on bones the game swings.
Everything random here draws on its own generator, so the other bosses come out as before."""
import math
import numpy as np
from forms import *

P = "vhalgrath"
SKIN = (0.085, 0.032, 0.026)
HORN, HORN_TIP = (0.05, 0.04, 0.035), (0.33, 0.26, 0.18)
FIRE, FIRE_HOT = V(1.0, 0.27, 0.04), V(1.0, 0.62, 0.2)


def demon():
    rng = np.random.default_rng(41)
    F = bd.sculpt(1.0)
    # bull shoulders, a deep chest, thick arms and thighs
    F.ball(J["LeftArm"] + V(0.04, 0.02, 0.06), (0.21, 0.17, 0.17), 0.07)
    F.ball(V(0.13, 0.13, 1.6), (0.24, 0.17, 0.2), 0.09)
    F.ball(V(0.13, -0.15, 1.45), (0.16, 0.1, 0.12), 0.05)
    F.ball(lerp(J["LeftArm"], J["LeftForeArm"], 0.5) + V(0, -0.02, 0.02), (0.14, 0.1, 0.1), 0.05)
    F.ball(lerp(J["LeftForeArm"], J["LeftHand"], 0.38), (0.17, 0.1, 0.11), 0.05)
    F.ball(lerp(J["LeftUpLeg"], J["LeftLeg"], 0.45) + V(0.02, 0, 0), (0.13, 0.14, 0.2), 0.06)
    F.ball(lerp(J["LeftLeg"], J["LeftFoot"], 0.3) + V(0, 0.05, 0), (0.085, 0.095, 0.14), 0.05)
    # a long, heavy head: a shelf of brow, flat slits of a nose, a jaw that juts
    F.cone(hd(0.0, -0.1, 0.04), hd(0.075, -0.07, 0.045), 0.03 * HK, 0.022 * HK, 0.02)
    F.ball(hd(0.0, -0.07, -0.1), (0.075 * HK, 0.078 * HK, 0.045 * HK), 0.03)
    F.cone(hd(0.07, -0.02, -0.03), hd(0.055, -0.085, -0.1), 0.03 * HK, 0.026 * HK, 0.02)
    F.ball(hd(0.0, -0.118, -0.02), (0.03 * HK, 0.025 * HK, 0.022 * HK), 0.015)
    np.clip(F.d, -0.5, 0.5, out=F.d)

    # the hide: thick leathery plates with fire in the splits, brightest round the Ember in his chest
    v0, _, _ = solid(F, 3000, both=True)
    pts = v0[rng.choice(len(v0), 700, replace=False)]
    keep = []
    for p in pts:
        gap = 0.075 if abs(p[0]) < 0.95 and p[2] > 0.25 else 0.045
        if all(np.linalg.norm(p - q) > gap for q in keep):
            keep.append(p)
    keep = np.array(keep)
    heart = V(0, -0.2, 1.38)
    state = {}

    def hide(v, n):
        w = v + 0.01 * np.stack([noise(v, 30, k + 4) for k in range(3)], 1)
        d1, d2, who = cells(w, keep)
        e = d2 - d1
        k = smooth(0.0, 0.016, e)
        state.update(e=e, who=who)
        return v + n * (k * 0.008 - 0.007 * (1 - k) + 0.004 * fbm(v, 26))[:, None]

    def paint(v, n, c, occ):
        e, who = state["e"], state["who"]
        tone = np.random.default_rng(42).uniform(0.7, 1.3, len(keep))[who]
        skin = V(*SKIN) * (tone * (1 + 0.4 * fbm(v, 14)))[:, None]
        skin = lerp(skin, V(0.2, 0.06, 0.04), (smooth(0.3, 0.9, n[:, 2]) * 0.25 * smooth(-0.2, 0.6, noise(v, 9, 7)))[:, None])
        skin = lerp(skin, V(0.012, 0.008, 0.008), (smooth(0.9, 0.45, occ) * 0.85)[:, None])
        # hooves and claws go black below the shin, and the hands darken toward the fingers
        skin = lerp(skin, V(0.02, 0.016, 0.016), smooth(0.2, 0.1, v[:, 2])[:, None])
        near = np.exp(-np.linalg.norm((v - heart) / V(1.0, 1.4, 1.0), axis=1) / 0.35)
        crack = smooth(0.0075, 0.0005, e) * np.clip(0.05 + 1.1 * near + 0.55 * smooth(0.25, 0.7, noise(v, 4, 11)), 0, 1)
        core = smooth(0.15, 0.06, np.linalg.norm((v - heart) / V(1, 1, 1.2), axis=1))
        g = np.maximum(crack, core * smooth(0.04, 0.0, e))
        c = lerp(skin, FIRE, smooth(0.05, 0.6, g)[:, None])
        c = lerp(c, FIRE_HOT, smooth(0.7, 1.0, g)[:, None])
        m = np.abs(v) * V(1, 0, 0) + v * V(0, 1, 1)
        mouth = np.clip(1.5 - np.linalg.norm(m - hd(0, -0.1, -0.07), axis=1) / (0.026 * HK), 0, 1)
        return lerp(c, V(1.0, 0.4, 0.08), mouth[:, None]), np.maximum(g, mouth * 0.9)
    flesh(P, F, 34000, SKIN, SKIN, (0.01, 0.008, 0.008), SKIN, shape=hide, extra=paint, soft=0.03, soot=0)

    for sd, x in SIDES:
        m = V(x, 1, 1)
        # eyes that burn, and two pairs of horns: great ram's horns curling round, and two straight up
        orb(P, hd(0.033, -0.088, 0.008) * m, (0.014 * HK, 0.01 * HK, 0.009 * HK), (1.0, 0.75, 0.3), "Eye", "Head", 10, 6, glow=1.0)
        ram = [hd(0.05, -0.03, 0.085), hd(0.12, 0.05, 0.16), hd(0.2, 0.11, 0.07), hd(0.21, 0.04, -0.04), hd(0.2, -0.06, -0.05), hd(0.25, -0.13, 0.01)]
        horn(P, [q * m for q in ram], 0.038 * HK, HORN, "Head", tip=HORN_TIP, n=30, seg=12, ridges=0.18, kind="Bone")
        up = [hd(0.03, -0.075, 0.095), hd(0.05, -0.06, 0.2), hd(0.06, -0.01, 0.31), hd(0.04, 0.06, 0.38)]
        horn(P, [q * m for q in up], 0.021 * HK, HORN, "Head", tip=HORN_TIP, n=18, seg=10, ridges=0.1, kind="Bone")
        horn(P, [hd(0.06, -0.06, -0.08) * m, hd(0.085, -0.07, -0.12) * m, hd(0.09, -0.1, -0.15) * m], 0.012 * HK, HORN, "Head", tip=HORN_TIP, n=8, seg=7, ridges=0)
        # fangs, top and bottom
        for i in range(4):
            px = 0.006 + i * 0.011
            py = -0.108 + (px / 0.045) ** 2 * 0.03
            for top in (True, False):
                L = (0.03 if i == 2 else 0.016) * rng.uniform(0.85, 1.15)
                a = hd(px, py, -0.052 if top else -0.09) * m
                horn(P, [a, a + V(0, 0.001, (-L if top else L) * HK * 0.6), a + V(0, 0.003, (-L if top else L) * HK)], 0.006 * HK, (0.55, 0.45, 0.3), "Head", tip=(0.7, 0.62, 0.45), n=5, seg=6, ridges=0)
        # long black claws on every finger and toe
        for fi in ("Index", "Middle", "Ring", "Thumb"):
            a, b = J["LeftHand%s3" % fi], J["LeftHand%s4" % fi]
            horn(P, [lerp(a, b, 0.4) * m, lerp(a, b, 0.85) * m + V(0, 0, 0.012), (b + (b - a) * 0.6) * m + V(0, 0, -0.03)], 0.018, HORN, sd + "Hand" + fi + "3", tip=HORN_TIP, n=8, seg=7, ridges=0)
        toe, ball = J["LeftToe_End"], J["LeftToeBase"]
        for o in (-0.03, 0.0, 0.03):
            a = lerp(ball, toe, 0.7) + V(o, 0, 0.02)
            horn(P, [a * m, (a + (toe - ball) * 0.4) * m, (a + (toe - ball) * 0.7 + V(0, 0, -0.03)) * m], 0.02, HORN, sd + "ToeBase", tip=HORN_TIP, n=7, seg=7, ridges=0)
        # spurs of bone at the elbows and along the forearms
        horn(P, [J["LeftForeArm"] * m + V(0, 0.05, 0), J["LeftForeArm"] * m + V(x * 0.03, 0.15, 0.02), J["LeftForeArm"] * m + V(x * 0.05, 0.24, 0.08)], 0.035, HORN, sd + "Arm", tip=HORN_TIP, n=10, seg=8, ridges=0.1)
        for t in (0.3, 0.55, 0.8):
            p = lerp(J["LeftForeArm"], J["LeftHand"], t) * m + V(0, 0.05, 0.06)
            horn(P, [p, p + V(-x * 0.02, 0.05, 0.05), p + V(-x * 0.03, 0.12, 0.11)], 0.02, HORN, sd + "ForeArm", tip=HORN_TIP, n=8, seg=7, ridges=0)
        # the kings' irons, broken off at the wrist, and what is left of the chain
        limb_plate(P, J["LeftForeArm"] * m, J["LeftHand"] * m, 0.14, 0.12, sd + "ForeArm", (0.055, 0.05, 0.047), (0.09, 0.05, 0.035), 0.72, 0.95, rust=0.85, face=(0, 0, 1))
        p = lerp(J["LeftForeArm"], J["LeftHand"], 0.84) * m + V(0, -0.02, -0.14)
        nm = chain("VhI" + sd[0], sd + "ForeArm", [p - V(0, 0, 0.1 * k) for k in range(5 if x > 0 else 3)], "heavy")
        links(P, [p, p - V(0, 0, 0.34 if x > 0 else 0.16)], 0.04, ("rigid", nm))
        wing(x, rng)

    # a ridge of bone down the spine
    for z, y, L in ((1.72, 0.19, 0.16), (1.6, 0.25, 0.22), (1.48, 0.27, 0.2), (1.36, 0.24, 0.16), (1.24, 0.21, 0.13), (1.12, 0.2, 0.1)):
        b = V(0, y, z)
        horn(P, [b, b + V(0, L * 0.45, L * 0.35), b + V(0, L, L * 0.45)], 0.035, HORN, "Spine2" if z > 1.3 else "Spine1", tip=HORN_TIP, n=9, seg=8, ridges=0.1)
    tail()
    return P


def tail():
    """A long tail on swinging bones, ending in a barbed spade."""
    pts = [V(0, 0.17, 0.98), V(0, 0.42, 0.84), V(0, 0.7, 0.64), V(0, 0.98, 0.46), V(0, 1.26, 0.33), V(0, 1.52, 0.26), V(0, 1.76, 0.24)]
    nm = chain("VhT", "Hips", pts, "flesh")
    line = curve(pts, 30)
    t = np.linspace(0, 1, 30)
    col = lambda q: lerp(V(*SKIN) * (1 + 0.4 * fbm(q, 14))[:, None], V(0.015, 0.01, 0.01), smooth(0.5, 1.0, np.linspace(0, 1, len(q)))[:, None] * 0.3)
    tube(P, line, 0.12 * (1 - t) ** 0.9 + 0.022, col, "Skin", ("chain", nm), seg=12, bump=0.004, cap=False)
    tip, back = pts[-1], pts[-1] - pts[-2]
    back = back / np.linalg.norm(back)
    for side in (1, -1):        # the spade
        horn(P, [tip, tip + back * 0.08 + V(side * 0.09, 0, 0.0), tip + back * 0.03 + V(side * 0.15, 0, -0.04)], 0.03, HORN, ("rigid", nm), tip=HORN_TIP, n=8, seg=7, ridges=0)
    horn(P, [tip, tip + back * 0.12, tip + back * 0.26 + V(0, 0, 0.02)], 0.035, HORN, ("rigid", nm), tip=HORN_TIP, n=9, seg=8, ridges=0)
    for i in range(1, 5):       # barbs along the top
        q = pts[i] + V(0, 0, 0.11 * (1 - i / 6) + 0.02)
        horn(P, [q, q + V(0, 0.04, 0.05), q + V(0, 0.1, 0.07)], 0.025 * (1 - i / 7), HORN, ("chain", nm), tip=HORN_TIP, n=7, seg=6, ridges=0)


def wing(x, rng):
    """A bat's wing on the upper back: an arm of bone, four fingers, skin stretched between them."""
    m = V(x, 1, 1)
    R, E, Wr = V(0.13, 0.17, 1.6) * m, V(0.48, 0.44, 1.95) * m, V(0.98, 0.56, 2.08) * m
    tips = [V(1.78, 0.64, 1.78) * m, V(1.58, 0.72, 1.2) * m, V(1.2, 0.66, 0.8) * m, V(0.7, 0.48, 0.78) * m]
    root = V(0.16, 0.24, 1.18) * m
    bone = lambda q: lerp(V(0.07, 0.04, 0.035), V(0.2, 0.12, 0.08), smooth(0.2, 0.9, noise(q, 12, 3))[:, None] * 0.6)
    tube(P, curve([R, E, Wr], 14), np.linspace(0.06, 0.035, 14), bone, "Bone", "Spine2", seg=10, bump=0.003)
    for T in tips:
        tube(P, curve([Wr, lerp(Wr, T, 0.5) + V(0, 0.04, 0.03), T], 12), np.linspace(0.03, 0.007, 12), bone, "Bone", "Spine2", seg=8)
    horn(P, [Wr, Wr + V(x * 0.06, -0.04, 0.08), Wr + V(x * 0.05, -0.12, 0.13)], 0.03, HORN, "Spine2", tip=HORN_TIP, n=8, seg=7, ridges=0)
    # the skin: rows from the bones in front to the scalloped trailing edge
    inner = curve([R, E, Wr, lerp(Wr, tips[0], 0.5) + V(0, 0.04, 0.03), tips[0]], 40)
    out = [root, tips[3], tips[2], tips[1], tips[0]]
    edge = []
    for a, b in zip(out, out[1:]):
        for t in np.linspace(0, 1, 10, endpoint=False):
            sag = math.sin(t * math.pi) * 0.16 * np.linalg.norm(b - a)
            q = lerp(a, b, t)
            edge.append(q + (Wr - q) / max(np.linalg.norm(Wr - q), 1e-6) * sag)
    edge.append(tips[0])
    edge = curve(edge, 40)
    rows = [[lerp(inner[i], edge[i], s) + V(0, 0.03 * math.sin(s * math.pi), 0) for i in range(40)] for s in np.linspace(0, 1, 14)]

    def membrane(q):
        c = V(0.07, 0.025, 0.02) * (1 + 0.45 * fbm(q, 10, 5))[:, None]
        vein = smooth(0.03, 0.0, np.abs(noise(q, 7, 9) + 0.3 * noise(q, 19, 2)))
        return lerp(c, V(0.35, 0.08, 0.03), (vein * 0.6)[:, None])
    grid(P, rows, membrane, "Skin", "Spine2", False, 0.008, glow=0.04)
