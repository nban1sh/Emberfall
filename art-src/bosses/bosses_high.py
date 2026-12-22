"""Bosses of floors 10 and 11: the Ashen Abbot and Cinderhulk."""
import kit
from forms import *

EMBER = (1.0, 0.3, 0.05)


# ------------------------------------------------------------------ floor 10: the Ashen Abbot
def embers(z0, z1, amount=1.0, seed=0):
    """Glow for cloth that is still burning along its hem."""
    def f(v):
        k = smooth(lerp(z0, z1, 0.55), z1 - 0.02, v[:, 2])
        edge = smooth(0.1, 0.0, np.abs(fbm(v, 11, seed) + 0.35 - 0.75 * k))
        return edge * smooth(0.1, 0.5, k) * amount
    return f


def abbot():
    P = "abbot"
    robe = cloth((0.17, 0.045, 0.035), 1.6, 0.05, 0.95, 2, (0.012, 0.01, 0.01))
    char = cloth((0.07, 0.055, 0.05), 1.6, 0.2, 0.8, 5, (0.012, 0.01, 0.01))
    g = [[torso(z, a, 0.022 + 0.005 * math.sin(a * 13 + z * 30)) for a in np.linspace(0, 2 * math.pi, 60, endpoint=False)] for z in np.linspace(1.54, 1.0, 12)]
    grid(P, g, robe, "Cloth", 0.045, True, out=(0, 0, 1.3))
    skirt(P, "AbS", 1.08, 0.03, 0.14, robe, rag=0.12, folds=11, nch=9, off=0.028, back=0.16, seed=0.7, n=100, rows=18, depth=0.022, glow=embers(1.08, 0.03))
    for sd, x in SIDES:
        g = []
        a0, a1 = J["LeftArm"], J["LeftHand"]
        nm = chain("AbL" + sd[0], sd + "ForeArm", [(lerp(J["LeftForeArm"], a1, 0.75) + V(0, 0, -0.06 - 0.12 * k)) * V(x, 1, 1) for k in range(4)], "cloth")
        for t in np.linspace(0, 1, 12):
            row = []
            for i, w in enumerate(np.linspace(0, 2 * math.pi, 22, endpoint=False)):
                r = 0.075 + 0.03 * max(0, 1 - t * 3) + 0.05 * t
                dn = max(0, -math.sin(w))
                c = V(lerp(a0[0] - 0.13, a1[0] - 0.05 - bd.tatter(i, 22, 0.05, x), t), lerp(a0[1], a1[1], t), a0[2])
                row.append((c + V(0, math.cos(w) * r, math.sin(w) * r - dn ** 1.5 * t ** 2 * (0.3 - bd.tatter(i, 22, 0.08, 2)))) * V(x, 1, 1))
            g.append(row)
        v = np.array(g).reshape(-1, 3)
        dn = np.clip((a0[2] - 0.09 - v[:, 2]) / 0.12, 0, 1)
        bi, bw = bd.weigh(v, 0.05)
        we = W(len(v))
        for k in range(4):
            for b in np.unique(bi[:, k]):
                we.put(kit.NAMES[b], np.where(bi[:, k] == b, bw[:, k], 0) * (1 - dn))
        we.chain(nm, np.clip((a0[2] - 0.06 - v[:, 2]) / 0.12, 0, 3), dn)
        grid(P, g, robe, "Cloth", we.done(), True, out=lerp(a0, a1, 0.5) * V(x, 1, 1), glow=embers(1.6, 1.1, 0.9, 3)(v) * dn)
    # the cope: a short stiff cape with a gilded border, and an iron yoke under the hood
    g = [[V(math.sin(a) * lerp(0.12, 0.42, t ** 0.8), 0.03 - math.cos(a) * lerp(0.1, 0.25, t ** 0.8), lerp(1.68, 1.3 + 0.1 * abs(math.sin(a)) ** 2, t ** 1.4) + 0.055 * math.sin(a) ** 2 * math.sin(math.pi * min(1, t * 1.1))) for a in np.linspace(0, 2 * math.pi, 64, endpoint=False)] for t in np.linspace(0, 1, 9)]
    grid(P, g, char, "Cloth", 0.06, True, 0.006, (0.012, GOLD, "Gold"), out=(0, 0, 1.4))
    # the stole: two long panels down the front with burning script
    for x in (-1, 1):
        q = [torso(z, x * 0.3, 0.075) + V(0, y, 0) for z, y in ((1.02, 0.0), (0.8, -0.03), (0.58, -0.05), (0.36, -0.06), (0.15, -0.06))]
        nm = chain("AbT" + ("L" if x > 0 else "R"), "Hips", q, "cloth")
        up = [torso(z, x * lerp(0.55, 0.3, t), 0.06 + (0.06 if z > 1.3 else 0.02)) for t, z in zip(np.linspace(0, 1, 7), np.linspace(1.6, 1.04, 7))]
        line = curve(up + q, 34)
        g = [[p + V(w * 0.055, -0.004 * (1 - w * w), 0) for w in np.linspace(-1, 1, 9)] for p in line]
        v = np.array(g).reshape(-1, 3)
        low = np.clip((1.06 - v[:, 2]) / 0.1, 0, 1)
        bi, bw = bd.weigh(v, 0.05)
        we = W(len(v))
        for k in range(4):
            for b in np.unique(bi[:, k]):
                we.put(kit.NAMES[b], np.where(bi[:, k] == b, bw[:, k], 0) * (1 - low))
        we.chain(nm, np.clip((1.02 - v[:, 2]) / 0.22, 0, 4), low)
        u = np.tile(np.linspace(-1, 1, 9), 34)
        s = np.repeat(np.linspace(0, 1, 34), 9)
        c = np.where((np.abs(u) > 0.8)[:, None], np.array(GOLD), np.array((0.05, 0.035, 0.03)))
        c = c * (1 + 0.3 * fbm(v, 14))[:, None]
        grid(P, g, lambda q, c=c: c, "Cloth", we.done(), False, 0.005, out=(0, 0.3, 1.0))
        for k in range(9):          # letters nobody reads any more
            t = 0.12 + 0.095 * k
            p = line[int(t * 33)] + V(0, -0.014, 0)
            how = nm + str(int(np.clip((1.02 - p[2]) / 0.22 + 1, 1, 4))) if p[2] < 1.0 else "Spine1"
            for j in range(3):
                r = np.random.default_rng(k * 7 + j)
                a, b = r.uniform(-0.03, 0.03, 2)
                tube(P, [p + V(a, 0, 0.022 - 0.018 * j), p + V(b, -0.002, 0.008 - 0.018 * j)], 0.0034, EMBER, "Cloth", how, 5, glow=1.0)
        orb(P, q[-1] + V(0, 0, -0.01), (0.03, 0.012, 0.03), GOLD, "Gold", nm + "4", 10, 6)
    # a deep hood, and behind it a wheel of iron rays with embers at the tips
    rows = []
    for r in range(17):
        t = r / 16
        row = []
        for i in range(33):
            a = (i / 32 - 0.5) * 2 * 2.62
            k = math.sin(math.pi * (0.5 + 0.5 * t)) ** 0.6 if t < 1 else 0.0
            y = lerp(-0.165, 0.15, t) + 0.04 * abs(a / 2.62) ** 2 * (1 - t) - 0.03 * math.cos(a) * (1 - t)
            low = 0.09 * max(0, abs(a) - 1.5) * (1 - 0.35 * t)
            row.append(hd(0.118 * k * math.sin(a) * (1 + 0.25 * low / 0.08), y, 0.018 + 0.145 * k * math.cos(a) + 0.03 * max(0, math.cos(a)) ** 6 * k - low + 0.05 * t * (1 - t)))
        rows.append(row)
    grid(P, rows, char, "Cloth", "Head", False, 0.005, (0.008, GOLD, "Gold"), out=hd(0, 0.05, 0))
    c = hd(0, 0.13, 0.05)
    for R, r in ((0.235, 0.011), (0.19, 0.006)):
        tube(P, [c + V(math.sin(a) * R, 0.01, math.cos(a) * R) for a in np.linspace(0, 2 * math.pi, 48)], r, painted((0.3, 0.17, 0.06), rust=0.5), "Gold", "Head", 7, cap=False)
    for k in range(18):
        a = 2 * math.pi * (k + 0.5) / 18
        d = V(math.sin(a), 0.0, math.cos(a))
        if d[2] < -0.8:
            continue
        L = 0.17 if k % 2 else 0.1
        horn(P, [c + d * 0.235, c + d * (0.235 + L * 0.5), c + d * (0.235 + L)], 0.0125, (0.28, 0.16, 0.06), "Head", n=8, seg=6, ridges=0, kind="Gold", tip=(0.5, 0.2, 0.05))
        tube(P, [c + d * 0.13, c + d * 0.235], 0.006, IRON, "Iron", "Head", 5)
        if k % 2:
            orb(P, c + d * (0.235 + L), 0.013, EMBER, "Gold", "Head", 8, 6, glow=1.0)
    belt(P, 1.07, 0.02, (0.3, 0.2, 0.1), off=0.045)
    # the censer, still smoking, on three chains from his left hand
    h = J["LeftHandMiddle1"] + V(-0.06, 0, -0.03)
    nm = chain("AbC", "LeftHand", [h - V(0, 0, 0.11 * k) for k in range(7)], "censer")
    links(P, [h, h - V(0, 0, 0.36)], 0.021, ("rigid", nm), col=(0.3, 0.19, 0.08), kind="Gold")
    e = h - V(0, 0, 0.52)
    for a in np.linspace(0, 2 * math.pi, 3, endpoint=False):
        tube(P, [h - V(0, 0, 0.36), e + V(math.cos(a) * 0.078, math.sin(a) * 0.078, 0.03)], 0.005, GOLD, "Gold", nm + "4", 5)
    prof = ((0.012, 0.1), (0.03, 0.085), (0.055, 0.06), (0.076, 0.035), (0.083, 0.012))
    for up in (1, -1):
        g = [[e + V(math.sin(a) * r, math.cos(a) * r, z * up * (1 if up > 0 else 0.85)) for a in np.linspace(0, 2 * math.pi, 20, endpoint=False)] for r, z in prof]
        grid(P, g, painted(GOLD, rust=0.6), "Gold", nm + "5", True, 0.005, None, out=e)
    tube(P, [e + V(0, 0, -0.012), e + V(0, 0, 0.012)], 0.079, EMBER, "Gold", nm + "5", 20, glow=1.0)
    for a in np.linspace(0, 2 * math.pi, 8, endpoint=False):
        orb(P, e + V(math.sin(a) * 0.066, math.cos(a) * 0.066, 0.052), (0.011, 0.011, 0.014), EMBER, "Gold", nm + "5", 6, 5, glow=1.0)


# ------------------------------------------------------------------ floor 11: Cinderhulk
def cinderhulk():
    P = "cinderhulk"
    F = bd.sculpt(1.0)
    F.ball(J["LeftArm"] + V(0.05, 0.02, 0.05), (0.22, 0.18, 0.17), 0.07)
    F.ball(V(0.12, 0.13, 1.62), (0.24, 0.17, 0.2), 0.09)
    F.ball(V(0.14, -0.12, 1.45), (0.17, 0.1, 0.12), 0.05)
    F.ball(lerp(J["LeftForeArm"], J["LeftHand"], 0.45), (0.21, 0.12, 0.125), 0.06)
    F.ball(lerp(J["LeftArm"], J["LeftForeArm"], 0.55), (0.15, 0.1, 0.1), 0.05)
    F.ball(J["LeftHandMiddle1"] + V(-0.08, 0, 0.01), (0.11, 0.11, 0.07), 0.04)
    F.ball(lerp(J["LeftUpLeg"], J["LeftLeg"], 0.45) + V(0.02, 0, 0), (0.135, 0.14, 0.2), 0.06)
    F.ball(lerp(J["LeftLeg"], J["LeftFoot"], 0.5), (0.095, 0.1, 0.17), 0.05)
    F.ball(hd(0, -0.03, -0.12), (0.1, 0.09, 0.05), 0.04)
    F.cone(hd(-0.0, -0.1, 0.045), hd(0.07, -0.055, 0.05), 0.028, 0.024, 0.02)
    np.clip(F.d, -0.5, 0.5, out=F.d)
    # crust: every plate is a cell, lifted, with the fire showing in the joins between
    v0, f0, _ = solid(F, 3000, both=True)
    rng = np.random.default_rng(5)
    pts = v0[rng.choice(len(v0), 520, replace=False)]
    keep = []
    for p in pts:                    # even them out: smaller plates on hands and face
        gap = 0.085 if abs(p[0]) < 0.95 and not (p[2] > 1.72 and abs(p[0]) < 0.15) else 0.05
        if all(np.linalg.norm(p - q) > gap for q in keep):
            keep.append(p)
    keep = np.array(keep)
    hot = V(0, -0.2, 1.36)
    state = {}

    def crust(v, n):
        w = v + 0.012 * np.stack([noise(v, 28, k) for k in range(3)], 1)
        d1, d2, who = cells(w, keep)
        e = d2 - d1
        lift = np.random.default_rng(8).uniform(0.005, 0.026, len(keep))[who]
        k = smooth(0.0, 0.02, e)
        state.update(e=e, who=who)
        return v + n * (k * lift - 0.012 * (1 - k) + 0.004 * fbm(v, 30))[:, None]

    def paint(v, n, c, occ):
        e, who = state["e"], state["who"]
        tone = np.random.default_rng(9).uniform(0.55, 1.35, len(keep))[who]
        rock = V(0.075, 0.062, 0.058) * (tone * (1 + 0.45 * fbm(v, 18)))[:, None]
        ash = smooth(0.25, 0.9, n[:, 2]) * smooth(-0.2, 0.5, noise(v, 12, 4))
        rock = lerp(rock, V(0.24, 0.215, 0.2), ash[:, None] * 0.6)
        near = np.exp(-np.linalg.norm((v - hot) / V(1.0, 1.4, 1.0), axis=1) / 0.4)
        crack = smooth(0.0085, 0.0005, e) * np.clip(0.1 + 1.0 * near + 0.7 * noise(v, 5, 2), 0, 1)
        core = smooth(0.17, 0.08, np.linalg.norm((v - hot) / V(1, 1, 1.15), axis=1))
        g = np.maximum(crack, core * smooth(0.05, 0.0, e)) * smooth(1.86, 1.72, v[:, 2] * (np.abs(v[:, 0]) < 0.13) * (v[:, 1] < 0.02))
        c = lerp(rock, V(1.0, 0.27, 0.04), smooth(0.05, 0.6, g)[:, None])
        c = lerp(c, V(1.0, 0.62, 0.2), smooth(0.7, 1.0, g)[:, None])
        m = np.abs(v) * V(1, 0, 0) + v * V(0, 1, 1)
        mouth = np.clip(1.5 - np.linalg.norm(m - hd(0, -0.09, -0.07), axis=1) / (0.021 * HK), 0, 1)
        g = np.maximum(g, mouth * 0.9)
        return lerp(c, V(1.0, 0.35, 0.06), mouth[:, None]), g
    flesh(P, F, 34000, (0.1, 0.1, 0.1), (0.1, 0.1, 0.1), (0.03, 0.03, 0.03), (0.1, 0.05, 0.05), shape=crust, extra=paint, soft=0.03, soot=0)
    # obsidian shards along the spine, shoulders and forearms
    rng = np.random.default_rng(12)

    def shard(p, d, L, r, how):
        d = np.array(d, float); d /= np.linalg.norm(d)
        s, t = frame(d, (0.2, 1, 0.1))
        k = 5
        ang = np.linspace(0, 2 * math.pi, k, endpoint=False) + rng.uniform(-0.3, 0.3, k)
        rows = [[p + d * L * q + (s * math.cos(a) + t * math.sin(a) * 0.6) * r * w * rng.uniform(0.85, 1.15) for a in ang] for q, w in ((-0.15, 0.95), (0.35, 1.0), (0.72, 0.66))]
        v = np.array(rows).reshape(-1, 3)
        v = np.concatenate([v, [p + d * L + s * r * 0.2]])
        f = [(i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j) for i in range(2) for j in range(k)] + [(2 * k + j, 2 * k + (j + 1) % k, 3 * k) for j in range(k)]
        h = np.concatenate([np.repeat([0.0, 0.45, 0.75], k), [1]])
        col = lerp(V(0.6, 0.14, 0.02), V(0.05, 0.045, 0.05), smooth(0.0, 0.5, h)[:, None])
        nn = normals(v, np.array([q[:3] for q in f]))
        fl = np.mean(np.einsum("ij,ij->i", nn, v - v.mean(0))) < 0
        add(P, v, f, col, "Skin", how, glow=smooth(0.42, 0.0, h) * 0.8, flip=fl)
        split_edges(P, 25)
    for z, y, L in ((1.78, 0.2, 0.2), (1.66, 0.28, 0.27), (1.52, 0.29, 0.25), (1.38, 0.25, 0.19), (1.24, 0.22, 0.14)):
        shard(V(0, y, z), (0, 0.8, 0.75), L, 0.05, "Spine2" if z > 1.3 else "Spine1")
        for x in (-1, 1):
            shard(V(x * 0.13, y - 0.02, z - 0.02), (x * 0.55, 0.75, 0.7), L * rng.uniform(0.6, 0.9), 0.038, "Spine2" if z > 1.3 else "Spine1")
    for sd, x in SIDES:
        c = J["LeftArm"] * V(x, 1, 1)
        for ox, oy, L in ((0.02, 0.06, 0.29), (0.1, 0.0, 0.22), (-0.05, -0.05, 0.2), (0.14, 0.1, 0.16), (0.05, -0.1, 0.13)):
            shard(c + V(x * ox, oy, 0.17), (x * (0.35 + ox * 2), oy * 2, 1), L, 0.046, sd + ("Arm" if ox > 0.04 else "Shoulder"))
        for t, L in ((0.25, 0.13), (0.5, 0.17), (0.75, 0.12)):
            shard(lerp(J["LeftForeArm"], J["LeftHand"], t) * V(x, 1, 1) + V(0, 0.03, 0.1), (-x * 0.5, 0.35, 1), L, 0.034, sd + "ForeArm")
        shard(J["LeftLeg"] * V(x, 1, 1) + V(0, -0.06, 0.02), (0, -0.7, 0.8), 0.11, 0.036, sd + "Leg")
        horn(P, [hd(x * 0.075, -0.02, 0.09), hd(x * 0.17, 0.0, 0.15), hd(x * 0.2, -0.05, 0.27)], 0.034, (0.07, 0.06, 0.06), "Head", n=12, ridges=0.12, tip=(0.02, 0.018, 0.02), kind="Skin")
        orb(P, hd(x * 0.033, -0.085, 0.006), (0.017, 0.012, 0.011), (1, 1, 1), "Eye", "Head", 10, 6)
        # what is left of his irons, half melted
        limb_plate(P, J["LeftForeArm"] * V(x, 1, 1), J["LeftHand"] * V(x, 1, 1), 0.135, 0.115, sd + "ForeArm", (0.1, 0.095, 0.09), (0.12, 0.07, 0.05), 0.7, 0.95, rust=0.5, face=(0, 0, 1))
        p = lerp(J["LeftForeArm"], J["LeftHand"], 0.83) * V(x, 1, 1) + V(0, -0.02, -0.13)
        nm = chain("CiA" + sd[0], sd + "ForeArm", [p - V(0, 0, 0.1 * k) for k in range(4 if x > 0 else 6)], "heavy")
        links(P, [p, p - V(0, 0, 0.25 if x > 0 else 0.44)], 0.038, ("rigid", nm))


# ------------------------------------------------------------------ floor 7: Gorrak the Cave-Butcher
def gorrak():
    P = "gorrak"
    F = bd.sculpt(1.0)
    F.ball(J["LeftArm"] + V(0.06, 0.0, 0.02), (0.17, 0.14, 0.145), 0.06)
    F.ball(lerp(J["LeftArm"], J["LeftForeArm"], 0.5) + V(0, -0.03, 0.03), (0.13, 0.085, 0.085), 0.04)
    F.ball(lerp(J["LeftArm"], J["LeftForeArm"], 0.5) + V(0, 0.05, -0.02), (0.13, 0.065, 0.075), 0.04)
    F.ball(lerp(J["LeftForeArm"], J["LeftHand"], 0.27), (0.17, 0.095, 0.095), 0.05)
    F.ball(V(0.125, -0.165, 1.45), (0.145, 0.08, 0.1), 0.035)
    F.ball(V(0.1, 0.17, 1.58), (0.2, 0.12, 0.16), 0.08)
    F.ball(lerp(J["LeftUpLeg"], J["LeftLeg"], 0.38) + V(0.01, -0.02, 0), (0.125, 0.13, 0.2), 0.06)
    F.ball(lerp(J["LeftLeg"], J["LeftFoot"], 0.3) + V(0.01, 0.05, 0), (0.08, 0.08, 0.13), 0.04)
    # an orc's head: a shelf of brow, a wide flat nose, an underjaw to carry the tusks
    F.cone(hd(0.0, -0.105, 0.035), hd(0.07, -0.07, 0.032), 0.026 * HK, 0.022 * HK, 0.02)
    F.ball(hd(0.0, -0.118, -0.03), (0.034 * HK, 0.03 * HK, 0.024 * HK), 0.015)
    F.ball(hd(0.024, -0.112, -0.036), (0.018 * HK, 0.02 * HK, 0.015 * HK), 0.01)
    F.ball(hd(0.0, -0.06, -0.105), (0.088 * HK, 0.07 * HK, 0.042 * HK), 0.03)
    F.cone(hd(0.085, 0.01, 0.0), hd(0.175, 0.05, 0.055), 0.026 * HK, 0.006, 0.015, squash=((0, 1, 0), 0.5))
    np.clip(F.d, -0.5, 0.5, out=F.d)

    def paint(v, n, c, occ):
        # white clay handprints and stripes, half worn off
        x = np.abs(v[:, 0])
        bars = smooth(0.012, 0.005, np.abs((v[:, 2] + 0.5 * x) % 0.075 - 0.0375)) * smooth(0.05, 0.09, x) * smooth(0.22, 0.18, x) * smooth(1.33, 1.37, v[:, 2]) * smooth(1.57, 1.53, v[:, 2]) * smooth(0, -0.1, v[:, 1])
        face = smooth(0.02 * HK, 0.012 * HK, np.abs(v[:, 0])) * smooth(hd(0, 0, 0.0)[2], hd(0, 0, 0.03)[2], v[:, 2])
        c = lerp(c, V(0.42, 0.4, 0.33), (np.maximum(bars, face) * smooth(-0.35, 0.3, noise(v, 24)) * 0.8)[:, None])
        # the butcher's arms are red to the elbow
        gore = smooth(0.72, 0.95, x + 0.12 * fbm(v, 9)) * smooth(0.6, 0.65, v[:, 2])
        return lerp(c, V(0.15, 0.018, 0.012), gore[:, None] * 0.75), 0.0
    flesh(P, F, 19000, (0.15, 0.185, 0.095), (0.33, 0.35, 0.19), (0.03, 0.035, 0.022), (0.17, 0.1, 0.06), extra=paint, soft=0.04, soot=0.4)
    face_bits(P, 1, size=1.2, claw=(0.05, 0.04, 0.035))
    for sd, x in SIDES:
        horn(P, [hd(x * 0.042, -0.108, -0.1), hd(x * 0.06, -0.15, -0.075), hd(x * 0.066, -0.155, -0.02), hd(x * 0.058, -0.14, 0.03 if x > 0 else -0.005)], 0.019 * HK, (0.4, 0.31, 0.17), "Head", ridges=0.05, tip=(0.62, 0.56, 0.42))
        e = hd(x * 0.15, 0.04, 0.03)
        tube(P, [e + V(0, math.sin(a) * 0.03, math.cos(a) * 0.03 - 0.03) for a in np.linspace(0, 6.3, 14)], 0.0055, BRASS, "Gold", "Head", 6, cap=False)
    strands(P, "GoH", 26, 0.42, 0.014, (0.045, 0.03, 0.022), nch=3, arc=0.6, seed=3)
    tube(P, [hd(0, 0.03, 0.12) + V(math.sin(a) * 0.035, math.cos(a) * 0.035, 0) for a in np.linspace(0, 6.3, 14)], 0.014, BONE, "Bone", "Head", 7, cap=False)
    # a butcher's apron of hide over the belly, black with use, and a kilt behind
    belt(P, 0.99, 0.034, LEATHER, body=F, off=0.014)
    skirt(P, "GoS", 1.0, 0.52, 0.05, cloth((0.17, 0.115, 0.07), 1.0, 0.45, 0.85, 4), rag=0.24, folds=7, nch=6, body=F, off=0.02, rows=12, seed=1.3)
    g = []
    for t in np.linspace(0, 1, 14):
        z = lerp(1.4, 1.0, t); w = lerp(0.6, 1.05, t ** 0.6)
        row = []
        for a in np.linspace(-w, w, 17):
            d = V(math.sin(a), -math.cos(a), 0)
            row.append(d * (bd.reach(F, V(0, 0, z), d, 0.6, 0.05) + 0.012) + V(0, 0, z))
        g.append(row)
    g = np.array(g)
    for _ in range(3):
        g[:, 1:-1] = 0.5 * g[:, 1:-1] + 0.25 * (g[:, 2:] + g[:, :-2])

    def stained(v):
        c = np.array((0.16, 0.095, 0.055)) * (1 + 0.4 * fbm(v, 10))[:, None]
        return lerp(c, V(0.09, 0.012, 0.01), (smooth(-0.1, 0.5, fbm(v, 7, 5)) * 0.85)[:, None])
    grid(P, g, stained, "Cloth", 0.05, False, 0.007, (0.008, (0.09, 0.05, 0.03), "Cloth"), out=(0, 0.1, 1.2))
    strips(P, "GoA", 0.985, 0.52, (-0.34, 0.0, 0.34), 0.105, (0.13, 0.065, 0.04), body=F, off=0.042, thick=0.007, seed=2)
    # chest straps, the skulls he keeps count with, and a cave-bear jaw for a shoulder
    for sx in (1, -1):
        s = []
        for t in np.linspace(0, 1, 26):
            a = lerp(-0.3, math.pi + 0.3, t)
            x = sx * lerp(0.25, 0.15, math.sin(max(0, min(math.pi, a))))
            d = V(0, -math.cos(a), math.sin(a)); d /= np.linalg.norm(d)
            cc = V(x, 0.02, 1.38)
            s.append([cc + d * (bd.reach(F, cc, d, 0.55, 0.05) + 0.014) + V(w, 0, 0) for w in (-0.03, 0, 0.03)])
        s = np.array(s)
        for _ in range(3):
            s[1:-1] = 0.5 * s[1:-1] + 0.25 * (s[2:] + s[:-2])
        grid(P, s, lambda v: np.array(LEATHER) * (1 + 0.4 * fbm(v, 14))[:, None], "Cloth", 0.05, False, 0.007, out=(0, 0, 1.38))
    pts = []
    for a in np.linspace(-1.35, 1.35, 9):
        z = 1.575 - 0.12 * math.cos(a)
        d = V(math.sin(a), -math.cos(a), 0)
        pts.append(d * (min(bd.reach(F, V(0, 0, z), d, 0.5, 0.05), 0.3) + 0.03) + V(0, 0, z))
    tube(P, curve(pts, 30), 0.008, LEATHER, "Cloth", "Spine2", 6)
    for i, p in enumerate(pts):
        if i % 2 == 0:
            skull(P, p - V(0, 0.012, 0.035), 0.042, "Spine2", turn=math.atan2(p[0], -p[1]) * 0.8)
        else:
            horn(P, [p, p - V(0, 0.015, 0.035), p - V(0, 0.01, 0.085)], 0.012, BONE, "Spine2", n=8, seg=6)
    pauldron(P, "Right", -1, 0.2, 3, (0.14, 0.13, 0.125), RUST, rust=0.8, flare=0.03)
    a = J["LeftArm"] * V(-1, 1, 1)
    for k, y in enumerate((-0.13, -0.05, 0.04, 0.13)):
        b = a + V(-0.03, y, 0.185 - abs(y) * 0.5)
        horn(P, [b, b + V(-0.05, y * 0.4, 0.09), b + V(-0.03, y * 0.8, 0.2 - 0.03 * (k % 2))], 0.03, (0.42, 0.34, 0.2), "RightArm", ridges=0.1)
    a = J["LeftArm"]
    fur(P, [a + V(-0.12, 0.17, 0.09), a + V(0.03, 0.1, 0.15), a + V(0.05, -0.06, 0.15), a + V(-0.05, -0.17, 0.07)], 0.065, (0.09, 0.06, 0.04), "LeftArm", 90, 0.06, 5)
    skull(P, a + V(0.06, -0.03, 0.2), 0.1, "LeftArm", turn=0.4, tilt=0.2)
    for sd, x in SIDES:
        limb_plate(P, J["LeftForeArm"] * V(x, 1, 1), J["LeftHand"] * V(x, 1, 1), 0.09, 0.075, sd + "ForeArm", (0.13, 0.08, 0.05), (0.1, 0.06, 0.035), 0.35, 0.92, rust=0.2, face=(0, 0, 1))
        for t in (0.45, 0.6, 0.75):
            p = lerp(J["LeftForeArm"], J["LeftHand"], t) * V(x, 1, 1)
            spikes(P, [p + V(0, 0, 0.085)], [V(0, 0, 1)], 0.06, 0.013, IRON, sd + "ForeArm")
        limb_plate(P, J["LeftLeg"] * V(x, 1, 1), J["LeftFoot"] * V(x, 1, 1), 0.085, 0.065, sd + "Leg", (0.14, 0.13, 0.125), RUST, 0.02, 0.85, rust=0.8, arc=1.9)
    # hooks and a flayer's knife at the belt
    for i, a in enumerate((-1.4, 1.35, 2.0)):
        d = V(math.sin(a), -math.cos(a), 0)
        p = d * (bd.reach(F, V(0, 0, 0.98), d, 0.6, 0.05) + 0.05) + V(0, 0, 0.98)
        nm = chain("GoC%s" % "ABC"[i], "Hips", [p - V(0, 0, 0.09 * k) for k in range(5)], "heavy")
        links(P, [p, p - V(0, 0, 0.25)], 0.027, ("rigid", nm))
        h = p - V(0, 0, 0.27)
        if i == 1:
            skull(P, h - V(0, 0, 0.06), 0.075, nm + "4", turn=1.3)
        else:
            tube(P, curve([h + V(0, 0, 0.03), h - V(0, 0, 0.06), h + V(0, -0.04, -0.12), h + V(0, -0.08, -0.07), h + V(0, -0.075, -0.02)], 12), np.linspace(0.011, 0.003, 12), IRON, "Iron", nm + "4", 7)
