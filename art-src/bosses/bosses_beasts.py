"""Bosses on rigs of their own: the Brood Queen (floor 8), Skrag (floor 9) and Vhalgrath (floor 12).
The queen and the dragon are sculpted anew over the joints of Mesh2Motion's CC0 spider and dragon
(assets/crypt/deep), so those models' clips move them. Skrag keeps the goblin's body and gets things to wear."""
import json, os
from scipy.spatial import cKDTree
import beast
from forms import *

DEEP = os.path.join(kit.HERE, "..", "..", "assets", "crypt", "deep")
M = V(-1, 1, 1)


def rig(name, rounds=1):
    """Takes over a creature's rig. Returns its own mesh and a rule that weighs new points like the old
    ones nearest to them."""
    v, f, w, names, joints, par = beast.read(os.path.join(DEEP, name + ".glb"))
    beast.take_rig(names, joints, par)
    for _ in range(rounds):
        v, f, w = beast.finer(v, f, w)
    tree = cKDTree(v)

    def stick(p):
        d, i = tree.query(p, k=10)
        k = 1 / (d + 0.015) ** 3
        return beast.finished((w[i] * (k / k.sum(1, keepdims=True))[..., None]).sum(1))
    return v, f, w, names, stick


def scatter(v, n, gap, seed=5, vary=None):
    """Points spread over a surface, no two nearer than gap (times vary at the point)."""
    rng = np.random.default_rng(seed)
    out = np.zeros((0, 3))
    for p in v[rng.permutation(len(v))[:n]]:
        g = gap * (vary(p) if vary else 1)
        if len(out) == 0 or np.min(np.linalg.norm(out - p, axis=1)) > g:
            out = np.concatenate([out, p[None]])
    return out


def two(p):
    return [np.array(q) for q in p], [np.array(q) * M for q in p]


# ------------------------------------------------------------------ floor 8: the Brood Queen
def queen():
    P = "brood_queen"
    _, _, _, names, stick = rig("spider")
    F = bd.Field((-0.03, -1.6, -0.06), (1.72, 1.2, 1.12), 0.0105)
    ab = V(0, 0.62, 0.42)
    F.ball(ab, (0.38, 0.46, 0.36), 0.05)
    F.ball(ab + V(0.12, 0.08, 0.16), (0.24, 0.3, 0.22), 0.06)
    F.ball(ab + V(0, 0.34, -0.12), (0.2, 0.2, 0.18), 0.06)
    F.cone(ab + V(0, 0.45, -0.18), ab + V(0, 0.62, -0.3), 0.08, 0.03, 0.04)          # spinnerets
    F.cone(ab + V(0.07, 0.42, -0.2), ab + V(0.1, 0.58, -0.32), 0.05, 0.015, 0.03)
    F.cone(V(0, 0.2, 0.2), V(0, 0.02, 0.17), 0.1, 0.1, 0.04)
    F.ball(V(0, -0.06, 0.19), (0.19, 0.22, 0.14), 0.04)                               # the shield over the legs
    F.ball(V(0.07, -0.02, 0.28), (0.09, 0.15, 0.055), 0.03)
    F.ball(V(0, -0.29, 0.2), (0.135, 0.14, 0.115), 0.03)
    F.cone(V(0.02, -0.33, 0.29), V(0.11, -0.3, 0.27), 0.035, 0.03, 0.02)              # brow
    F.cone(V(0.055, -0.36, 0.17), V(0.075, -0.45, 0.13), 0.062, 0.05, 0.02)           # jaws
    legs = {}
    for k in "abcd":
        a, b, c, e = (J["leg_%s_%s_l" % (k, s)] for s in ("1", "2", "3", "tip"))
        legs[k] = (a, b, c, e)
        F.ball(a, 0.075, 0.03)
        F.cone(a, lerp(a, b, 0.45) + V(0, 0, 0.01), 0.05, 0.066, 0.02); F.cone(lerp(a, b, 0.45) + V(0, 0, 0.01), b, 0.066, 0.042, 0.02)
        F.ball(b, 0.054, 0.012)
        F.cone(b, lerp(b, c, 0.4), 0.036, 0.047, 0.015); F.cone(lerp(b, c, 0.4), c, 0.047, 0.03, 0.015)
        F.ball(c, 0.04, 0.012)
        F.cone(c, e, 0.031, 0.011, 0.012)
    np.clip(F.d, -0.5, 0.5, out=F.d)
    v, f, _ = solid(F, 26000, both=True)
    n = normals(v, f)
    belly = smooth(0.24, 0.36, v[:, 1]) * (np.abs(v[:, 0]) < 0.6) * (np.linalg.norm((v - ab) / V(0.5, 0.62, 0.52), axis=1) < 1.15)
    pts = scatter(v[belly > 0.5], 1500, 0.1, 3)
    d1, d2, who = cells(v + 0.02 * np.stack([noise(v, 14, k) for k in range(3)], 1), pts)
    ridge = smooth(0.035, 0.0, d2 - d1)
    top = smooth(-0.1, 0.45, n[:, 2])
    bump = belly * (0.016 * smooth(0, 0.05, d2 - d1) - 0.012) + 0.004 * fbm(v, 26) + (1 - belly) * 0.006 * noise(v, 17)
    v = v + n * bump[:, None]
    n = normals(v, f)
    occ = hollow(F, v, n, 0.03, 0.09)
    c = V(0.05, 0.038, 0.034) * (1 + 0.5 * fbm(v, 9) + 0.25 * noise(v, 38))[:, None]
    c = lerp(c, V(0.2, 0.13, 0.09), (smooth(0.75, 1.0, occ) * smooth(0.1, 0.7, noise(v, 7, 2)) * 0.6)[:, None])
    # leg joints rubbed pale, rings of bristle dark
    x = np.abs(v[:, 0])
    for k in "abcd":
        for j in legs[k][1:3]:
            c = lerp(c, V(0.24, 0.13, 0.075), (smooth(0.075, 0.03, np.linalg.norm(v * V(1, 1, 1) * V(1, 1, 1) - np.where(v[:, :1] < 0, j * M, j), axis=1)) * 0.65)[:, None])
    # the brood shows through the skin of the sac
    sac = belly * smooth(0.0, 0.05, d2 - d1)
    pale = smooth(0.35, -0.35, n[:, 2]) * smooth(-0.35, 0.25, noise(v, 4, 6))
    c = lerp(c, V(0.26, 0.19, 0.1), (sac * pale * 0.85)[:, None])
    red = belly * ridge * (1 - pale * 0.6)
    c = lerp(c, V(0.19, 0.03, 0.02), (red * 0.8)[:, None])
    yolk = np.exp(-(d1 / 0.032) ** 2) * sac * pale
    glow = 0.55 * yolk + 0.09 * sac * pale
    c = lerp(c, V(0.75, 0.4, 0.08), yolk[:, None] * 0.7)
    c = lerp(c, V(0.02, 0.014, 0.012), (smooth(0.8, 0.35, occ) * 0.8)[:, None])
    add(P, v, f, c, "Skin", stick, glow)
    tail = lambda q: "tail_3" if q[1] > 0.66 else "tail_2"
    # egg sacs, clustered on her back and slung underneath, each hung on a bone that quivers
    rng = np.random.default_rng(6)
    k = 0
    for q, r in ((V(0.0, 0.62, 0.86), 0.12), (V(0.16, 0.52, 0.82), 0.095), (V(-0.15, 0.7, 0.83), 0.105), (V(0.13, 0.78, 0.8), 0.09), (V(-0.11, 0.48, 0.83), 0.075), (V(0.0, 0.86, 0.79), 0.08),
                 (V(0.27, 0.66, 0.71), 0.075), (V(-0.27, 0.6, 0.72), 0.07), (V(0.02, 0.4, 0.77), 0.06), (V(-0.24, 0.8, 0.68), 0.065)):
        d = (q - ab) / np.linalg.norm(q - ab)
        t = bd.reach(F, ab, d, 0.7, 0.1)
        b = ab + d * (t + r * 0.45)
        nm = chain("BqE%s" % "ABCDEFGHIJ"[k], tail(b), [ab + d * t, b + d * r * 0.8], "flesh")

        orb(P, b, (r, r, r * 1.12), lambda v, k=k: lerp(V(0.36, 0.25, 0.13), V(0.2, 0.06, 0.03), smooth(-0.2, 0.5, noise(v, 24, k))[:, None]), "Skin", nm + "1", 16, 12, bump=0.1, glow=lambda v, b=b, d=d, r=r: 0.02 + 0.2 * smooth(0.5, -0.9, (v - b) @ d / r) , bs=16, seed=k)
        for a in np.linspace(0, 2 * math.pi, 7, endpoint=False):       # silk that ties it down
            s, u = frame(d)
            o = s * math.cos(a) + u * math.sin(a)
            tube(P, [b + (o * 0.75 + d * 0.68) * r, b + o * r * 1.03, b + o * r * 1.5 - d * r * 0.75], [0.003, 0.0065, 0.002], (0.42, 0.4, 0.35), "Cloth", nm + "1", 5)
        k += 1
    # spines: down her back, and thorns along every leg
    for y, L in ((-0.14, 0.13), (-0.02, 0.17), (0.1, 0.14)):
        for x in (-1, 1):
            b = V(x * 0.09, y, 0.31)
            horn(P, [b, b + V(x * 0.03, 0.03, L * 0.6), b + V(x * 0.07, 0.1, L)], 0.022, (0.05, 0.035, 0.03), "spine_1", tip=(0.36, 0.22, 0.12), kind="Bone", ridges=0.04)
    for k2 in "abcd":
        a, b, c_, e = legs[k2]
        for x in (1, -1):
            m, sd = V(x, 1, 1), "l" if x > 0 else "r"
            for s, t0, L, nm in [(0, t, 0.07 + 0.05 * t, "1") for t in (0.35, 0.55, 0.78)] + [(1, t, 0.075, "2") for t in (0.2, 0.42, 0.64, 0.85)] + [(2, t, 0.045, "3") for t in (0.2, 0.42)]:
                q0, q1 = legs[k2][s], legs[k2][s + 1]
                ax = (q1 - q0) / np.linalg.norm(q1 - q0)
                up = V(0, 0, 1) - ax * ax[2]; up /= np.linalg.norm(up)
                for side in (-0.7, 0.7):
                    sdv = np.cross(ax, up) * side
                    d = up + sdv + ax * 0.5; d /= np.linalg.norm(d)
                    p = lerp(q0, q1, t0) + d * (0.045 if s == 0 else 0.032 if s == 1 else 0.018)
                    horn(P, [p * m, (p + d * L * 0.6) * m, (p + d * L + ax * L * 0.3) * m], 0.0095, (0.04, 0.03, 0.026), "leg_%s_%s_%s" % (k2, nm, sd), n=6, seg=5, ridges=0, tip=(0.34, 0.2, 0.11))
            horn(P, [(b + V(0, 0, 0.03)) * m, (b + V(0.01, 0, 0.1)) * m, (b + (b - a) * V(0.18, 0.18, 0) + V(0, 0, 0.18)) * m], 0.028, (0.05, 0.035, 0.03), "leg_%s_2_%s" % (k2, sd), tip=(0.4, 0.24, 0.13), ridges=0.04)
            horn(P, [lerp(c_, e, 0.55) * m, lerp(c_, e, 0.8) * m, e * m], 0.02, (0.03, 0.022, 0.02), "leg_%s_3_%s" % (k2, sd), tip=(0.3, 0.17, 0.09), ridges=0, n=8, seg=6)
    # fangs like sickles, feelers, and eight eyes that shine
    for x, sd in ((1, "l"), (-1, "r")):
        m = V(x, 1, 1)
        horn(P, [V(0.075, -0.45, 0.15) * m, V(0.09, -0.53, 0.1) * m, V(0.07, -0.55, 0.01) * m, V(0.035, -0.5, -0.045) * m], 0.034, (0.03, 0.02, 0.018), "teeth_" + sd, tip=(0.5, 0.12, 0.05), ridges=0.03, n=16, seg=10)
        tube(P, curve([V(0.12, -0.33, 0.16) * m, V(0.2, -0.47, 0.24) * m, V(0.2, -0.6, 0.12) * m, V(0.16, -0.66, 0.02) * m], 12), np.linspace(0.028, 0.012, 12), (0.06, 0.042, 0.035), "Skin", "head", 8, bump=0.15)
        for px, pz, r, py in ((0.034, 0.235, 0.03, -0.425), (0.088, 0.25, 0.022, -0.395), (0.047, 0.292, 0.016, -0.385), (0.115, 0.215, 0.015, -0.375)):
            orb(P, V(px * x, py, pz), r, (1, 1, 1), "Eye", "head", 12, 8)
    # what she has caught, still hanging from her
    for i, (q, L) in enumerate(((V(0.27, 0.72, 0.2), 0.2), (V(-0.25, 0.84, 0.22), 0.24), (V(-0.3, 0.52, 0.2), 0.15))):
        nm = chain("BqW%s" % "ABC"[i], tail(q), [q - V(0, 0, L / 3 * j) for j in range(4)], "charm")
        tube(P, [q + V(0, 0, 0.05) - V(0, 0, L * t) for t in np.linspace(0, 1, 7)], 0.0055, (0.42, 0.4, 0.35), "Cloth", ("chain", nm), 5)
        skull(P, q - V(0, 0, L + 0.03), 0.045, nm + "3", turn=i * 2.0)
    # torn silk trailing behind
    for i, a in enumerate((-0.6, 0.0, 0.6)):
        q = ab + V(0.22 * math.sin(a), 0.42 * math.cos(a), -0.02)
        d = V(math.sin(a), math.cos(a), 0)
        nm = chain("BqS%s" % "ABC"[i], "tail_3", [q + d * 0.13 * j - V(0, 0, 0.12 * j) for j in range(4)], "veil")
        rows = [[q + d * (0.39 * t + 0.01) - V(0, 0, 0.36 * t) + V(d[1], -d[0], 0) * u * (0.13 - 0.07 * t) * (1 + 0.3 * math.sin(9 * t + u * 7)) + V(0, 0, 0.02 * math.sin(u * 9)) for u in np.linspace(-1, 1, 9)] for t in np.linspace(0, 1, 12)]
        rows = np.array(rows)
        rows[-3:, ::2] = 0.4 * rows[-3:, ::2] + 0.6 * rows[-5:-2, ::2]
        grid(P, rows, lambda v: V(0.36, 0.34, 0.3) * (1 + 0.4 * fbm(v, 20))[:, None], "Cloth", ("chain", nm))
    return P


# ------------------------------------------------------------------ floor 12: Vhalgrath the Emberfall
def dragon():
    P = "vhalgrath"
    v0, f0, w0, names, stick = rig("dragon")
    F = bd.Field((-0.03, -2.2, -0.05), (0.95, 3.95, 1.45), 0.0125)
    F.ball(V(0, -0.36, 0.7), (0.34, 0.46, 0.33), 0.08)
    F.ball(V(0.13, -0.42, 0.62), (0.2, 0.28, 0.22), 0.07)
    F.ball(V(0, 0.05, 0.72), (0.27, 0.45, 0.26), 0.08)
    F.ball(V(0, 0.4, 0.75), (0.27, 0.32, 0.24), 0.08)
    F.cone(V(0.05, -0.1, 0.92), V(0.07, -0.5, 0.92), 0.1, 0.12, 0.06)
    neck = [V(0, -0.6, 0.78), J["spine_3"] + V(0, 0, 0.03), J["spine_4"] + V(0, 0, 0.03), J["head"]]
    for a, b, ra, rb in zip(neck, neck[1:], (0.27, 0.195, 0.16), (0.195, 0.16, 0.135)):
        F.cone(a, b, ra, rb, 0.05)
    tl = [V(0, 0.5, 0.76)] + [J["tail_%d" % k] for k in range(2, 7)] + [V(0, 3.75, 0.83)]
    for a, b, ra, rb in zip(tl, tl[1:], (0.225, 0.165, 0.125, 0.095, 0.075, 0.07), (0.165, 0.125, 0.095, 0.075, 0.07, 0.035)):
        F.cone(a, b, ra, rb, 0.04)
    F.ball(V(0, 3.45, 0.82), (0.11, 0.2, 0.1), 0.05)                                  # the club
    # the head: a wedge of skull, heavy brow, cheeks, a hooked snout
    F.ball(V(0, -1.6, 0.89), (0.15, 0.2, 0.115), 0.04)
    F.cone(V(0.045, -1.66, 0.87), V(0.035, -1.95, 0.765), 0.082, 0.05, 0.03)
    F.cone(V(0.0, -1.68, 0.92), V(0, -1.97, 0.79), 0.05, 0.045, 0.03)
    F.ball(V(0.03, -1.98, 0.765), (0.05, 0.06, 0.05), 0.02)
    F.ball(V(0.045, -2.035, 0.79), 0.013, 0.01, cut=True)
    F.cone(V(0.055, -1.8, 0.935), V(0.125, -1.58, 0.99), 0.03, 0.036, 0.02)           # brow
    F.ball(V(0.108, -1.71, 0.905), (0.034, 0.05, 0.03), 0.015, cut=True)
    F.cone(V(0.115, -1.7, 0.84), V(0.15, -1.52, 0.83), 0.034, 0.05, 0.03)             # cheek
    F.cone(V(0.05, -1.5, 0.74), V(0.075, -1.6, 0.72), 0.06, 0.05, 0.04)
    # legs
    def leg(pts, rr, toe, claw):
        for a, b, ra, rb in zip(pts, pts[1:], rr, rr[1:]):
            F.cone(a, b, ra, rb, 0.03)
        for dx in (-0.075, 0.0, 0.075):
            F.cone(toe + V(dx * 0.5, 0.06, 0.02), toe + V(dx, -0.09, -0.0), 0.05, 0.033, 0.02)
            claw.append((toe + V(dx, -0.11, 0.012), dx))
    cl_b, cl_f = [], []
    leg([V(0.15, 0.36, 0.66), V(0.3, 0.31, 0.5), V(0.29, 0.47, 0.37), V(0.27, 0.52, 0.17), V(0.28, 0.4, 0.07)], (0.19, 0.135, 0.085, 0.062, 0.068), V(0.285, 0.3, 0.045), cl_b)
    leg([V(0.16, -0.5, 0.62), V(0.3, -0.43, 0.52), V(0.29, -0.27, 0.36), V(0.26, -0.3, 0.17), V(0.255, -0.4, 0.07)], (0.18, 0.115, 0.08, 0.06, 0.066), V(0.25, -0.5, 0.045), cl_f)
    F.ball(V(0.29, 0.42, 0.42), (0.085, 0.1, 0.13), 0.04)
    F.ball(V(0.29, -0.3, 0.4), (0.075, 0.09, 0.11), 0.04)
    F.cone(V(0.08, -0.35, 0.86), J["wing_1_l"], 0.15, 0.085, 0.07)                    # shoulders of the wings
    np.clip(F.d, -0.5, 0.5, out=F.d)
    v, f, _ = solid(F, 46000, both=True)
    n = normals(v, f)
    under = smooth(-0.55, -0.8, n[:, 2]) * smooth(0.17, 0.1, np.abs(v[:, 0])) * (v[:, 1] < 2.4) * smooth(0.28, 0.4, v[:, 2]) * (v[:, 1] > -1.5)
    # scales: small on face and feet, wide on back and flanks
    size = lambda p: 0.5 if p[1] < -1.5 or p[2] < 0.2 else (0.62 if p[1] > 1.6 else 1.0)
    pts = scatter(v, 14000, 0.068, 4, size)
    d1, d2, who = cells(v + 0.008 * np.stack([noise(v, 20, k) for k in range(3)], 1), pts)
    e = d2 - d1
    back = v[:, 1] - pts[who][:, 1]                                                  # each scale lifts toward the tail
    scale = smooth(0, 0.018, e) * (0.009 + 0.16 * np.clip(back, -0.04, 0.05)) - 0.006
    band = np.abs((v[:, 1] * 9.5 + 0.35) % 1.0 - 0.5) * 2                             # wide plates below
    v = v + n * (scale * (1 - under) + under * (0.016 * smooth(0.0, 0.35, 1 - band) - 0.006))[:, None]
    n = normals(v, f)
    occ = hollow(F, v, n, 0.03, 0.09)
    tone = np.random.default_rng(2).uniform(0.6, 1.45, len(pts))[who]
    c = V(0.05, 0.04, 0.04) * (tone * (1 + 0.35 * fbm(v, 7)))[:, None]
    c = lerp(c, V(0.13, 0.035, 0.022), (smooth(-0.1, 0.6, fbm(v, 2.6, 4)) * 0.7)[:, None])
    c = lerp(c, V(0.21, 0.17, 0.15), (smooth(0.0, 0.05, back) * smooth(0, 0.02, e) * smooth(0.2, 0.8, n[:, 2]) * 0.4)[:, None])    # ash caught on the rims
    c = lerp(c, V(0.17, 0.1, 0.07) * (1 + 0.3 * noise(v, 18))[:, None], (under * smooth(0.95, 0.6, band))[:, None])
    c = lerp(c, V(0.014, 0.01, 0.01), (np.maximum(smooth(0.8, 0.35, occ), smooth(0.012, 0.0, e) * 0.7 * (1 - under)))[:, None])
    # the Ember in his breast: it shines between the plates, up the throat, and in cracks over the ribs
    heart = np.exp(-np.linalg.norm((v - V(0, -0.62, 0.55)) / V(1, 1.25, 1), axis=1) / 0.3)
    throat = smooth(-0.6, -1.0, v[:, 1]) * smooth(-1.62, -1.45, v[:, 1])
    g = under * smooth(0.8, 0.98, band) * np.clip(1.3 * heart + 0.55 * throat, 0, 1)
    g = np.maximum(g, smooth(0.006, 0.0005, e) * (1 - under) * np.clip(1.5 * heart * (0.35 + noise(v, 5, 3)) + 0.5 * smooth(0.5, 0.75, noise(v, 3.2, 8)), 0, 1))
    mouth = smooth(-0.35, -0.7, n[:, 2]) * (v[:, 1] < -1.62) * smooth(0.11, 0.07, np.abs(v[:, 0]))
    g = np.maximum(g, mouth * 0.12)
    c = lerp(c, V(1.0, 0.3, 0.05), np.clip(g * 1.4, 0, 1)[:, None])
    add(P, v, f, c, "Skin", stick, g)
    # the lower jaw, on its own bone
    Q = bd.Field((-0.03, -1.95, 0.35), (0.25, -1.4, 0.9), 0.008)
    hinge, chin = V(0.095, -1.53, 0.77), V(0.03, -1.81, 0.535)
    Q.cone(hinge, chin, 0.05, 0.034, 0.02); Q.cone(V(0, -1.6, 0.68), chin * V(0, 1, 1), 0.04, 0.036, 0.03)
    Q.ball(chin * V(0, 1, 1) + V(0, -0.012, -0.012), (0.05, 0.04, 0.036), 0.02)
    vq, fq, nq = solid(Q, 2600, both=True)
    up = normals(vq, fq) @ V(0, -0.64, 0.77)
    vq = vq + nq * (0.004 * noise(vq, 40))[:, None]
    inn = smooth(0.4, 0.8, up) * smooth(0.075, 0.05, np.abs(vq[:, 0]))
    cq = lerp(V(0.055, 0.04, 0.038) * (1 + 0.5 * noise(vq, 22))[:, None], V(0.3, 0.06, 0.03), inn[:, None])
    add(P, vq, fq, cq, "Skin", "mouth_lower", inn * 0.16)
    tongue = curve([V(0, -1.58, 0.72), V(0, -1.68, 0.665), V(0.005, -1.78, 0.6), V(0.01, -1.84, 0.6)], 10)
    tube(P, tongue, np.linspace(0.034, 0.008, 10), (0.4, 0.07, 0.03), "Skin", "mouth_lower", 8, 0.4, glow=0.08)
    IV, IVT = (0.3, 0.24, 0.16), (0.6, 0.53, 0.4)
    BK, BKT = (0.045, 0.035, 0.033), (0.22, 0.13, 0.09)
    rng = np.random.default_rng(3)
    for x in (1, -1):
        m = V(x, 1, 1)
        for i in range(8):
            t = i / 7
            y = lerp(-1.99, -1.66, t); L = (0.085 if i in (1, 4) else 0.045) * rng.uniform(0.85, 1.15)
            b = V(lerp(0.035, 0.1, t ** 0.7), y, lerp(0.735, 0.8, t))
            horn(P, [b * m, (b - V(0, 0.0, L * 0.5)) * m, (b + V(-0.004, 0.02, -L)) * m], 0.0125, IV, "mouth_upper", n=7, seg=7, ridges=0, tip=IVT)
            b = lerp(chin, hinge, t * 0.72) + V(0.004, -0.012, 0.028)
            L = (0.08 if i in (0, 3) else 0.04) * rng.uniform(0.85, 1.15)
            d = V(0, -0.45, 0.89)
            horn(P, [b * m, (b + d * L * 0.5) * m, (b + d * L + V(0, 0.012, 0)) * m], 0.0115, IV, "mouth_lower", n=7, seg=7, ridges=0, tip=IVT)
        orb(P, V(0.112 * x, -1.715, 0.905), (0.018, 0.029, 0.021), (1, 1, 1), "Eye", "head", 12, 8)
        # a crown of horns: two great ones, then smaller, down to the jaw
        for b, p, q, e_, r, nm in (((0.085, -1.52, 0.98), (0.17, -1.32, 1.12), (0.25, -1.02, 1.16), (0.24, -0.78, 1.32), 0.062, "head"),
                                   ((0.045, -1.5, 1.0), (0.07, -1.38, 1.12), (0.1, -1.2, 1.2), (0.1, -1.08, 1.32), 0.036, "head"),
                                   ((0.135, -1.52, 0.9), (0.24, -1.43, 0.96), (0.34, -1.26, 0.97), (0.4, -1.12, 1.03), 0.04, "head"),
                                   ((0.14, -1.53, 0.82), (0.22, -1.44, 0.82), (0.29, -1.33, 0.79), (0.33, -1.22, 0.79), 0.03, "head"),
                                   ((0.1, -1.55, 0.735), (0.15, -1.48, 0.68), (0.18, -1.39, 0.64), (0.19, -1.31, 0.62), 0.023, "mouth_lower"),
                                   ((0.035, -1.84, 0.5), (0.04, -1.86, 0.45), (0.045, -1.84, 0.4), (0.04, -1.8, 0.36), 0.014, "mouth_lower"),
                                   ((0.075, -1.75, 0.98), (0.09, -1.7, 1.02), (0.1, -1.62, 1.045), (0.1, -1.55, 1.05), 0.017, "head")):
            horn(P, [V(*q0) * m for q0 in (b, p, q, e_)], r, BK, nm, tip=BKT, n=22, seg=10, ridges=0.1)
        for cl, nm in ((cl_b, "back_toes_"), (cl_f, "front_toes_")):
            for b, dx in cl:
                horn(P, [b * m, (b + V(dx * 0.3, -0.06, 0.018)) * m, (b + V(dx * 0.4, -0.125, -0.045)) * m], 0.026, BK, nm + ("l" if x > 0 else "r"), n=9, seg=8, tip=BKT, ridges=0.03)
        horn(P, [V(0.29, 0.5, 0.42) * m, V(0.32, 0.6, 0.46) * m, V(0.33, 0.7, 0.52) * m], 0.032, BK, "back_ankle_" + ("l" if x > 0 else "r"), tip=BKT)
        horn(P, [V(0.3, -0.22, 0.4) * m, V(0.34, -0.12, 0.44) * m, V(0.36, -0.03, 0.5) * m], 0.028, BK, "front_ankle_" + ("l" if x > 0 else "r"), tip=BKT)
    # blades down the spine, tall at the shoulders, and a bristling club of a tail
    def top(y):
        return V(0, y, 1.4) - V(0, 0, 1) * (1.45 - bd.reach(F, V(0, y, -0.05), V(0, 0, 1), 1.45, 0.0))
    y, i = -1.4, 0
    while y < 3.3:
        L = 0.13 + 0.17 * math.exp(-((y + 0.35) / 0.55) ** 2) + 0.05 * math.exp(-((y - 0.9) / 0.6) ** 2) - 0.05 * smooth(1.5, 3.2, y)
        p = V(0, y, bd.reach(F, V(0, y, 0.3), V(0, 0, 1), 1.1, 0.0) + 0.3 - 0.02)
        for x in ((0,) if -1.0 < y < 1.9 or i % 2 else (0,)):
            pp = [p, p + V(0, L * 0.25, L * 0.62), p + V(0, L * 0.8, L * 1.05)]
            P_ = curve(pp, 9); t = np.linspace(0, 1, 9)
            tube(P, P_, L * 0.3 * (1 - t) ** 0.8 + 0.002, lambda q, p=p, L=L: lerp(V(0.04, 0.032, 0.03), V(0.24, 0.13, 0.085), np.clip(np.linalg.norm(q - p, axis=1) / L, 0, 1)[:, None] ** 1.5) * (1 + 0.3 * noise(q, 30))[:, None], "Bone", lambda q, p=p: stick(np.repeat(p[None], len(q), 0)), 8, 0.28, up=(1, 0, 0) if False else (0, 1, 0))
        if -1.2 < y < 1.4 and i % 2 == 0:
            for x in (1, -1):
                d = V(x * 0.8, 0, 0.6)
                r = bd.reach(F, V(0, y, 0.76), V(abs(d[0]), 0, d[2]), 0.6, 0.02)
                b = V(0, y, 0.76) + d * (r - 0.015); l = L * 0.55
                horn(P, [b, b + d * l * 0.5 + V(0, l * 0.3, 0), b + d * l * 0.75 + V(0, l, 0)], 0.028, BK, lambda q, b=b: stick(np.repeat(b[None], len(q), 0)), tip=BKT, n=9, seg=7)
        y += 0.075 + L * 0.42; i += 1
    for k in range(3):
        for a in np.linspace(0, 2 * math.pi, 6, endpoint=False) + k * 0.5:
            d = V(math.cos(a), 0.15 + 0.25 * k, math.sin(a)); d /= np.linalg.norm(d)
            b = V(0, 3.33 + 0.12 * k, 0.82) + d * V(0.09, 0.09, 0.08) * (1 - 0.15 * k)
            horn(P, [b, b + d * 0.09, b + d * 0.2 + V(0, 0.05, 0)], 0.034 - 0.005 * k, BK, "tail_6", tip=BKT, n=9, seg=7)
    wings(P, v0, f0, w0, names, stick)
    # the collar his keepers put on him, and what is left of its chains
    c0, ax = V(0, -0.98, 0.79), V(0, 1, -0.1)
    s, u = frame(ax)
    ring = [c0 + (s * math.cos(a) + u * math.sin(a)) * 0.225 for a in np.linspace(0, 2 * math.pi, 34, endpoint=False)]
    g = [[p + (p - c0) * o + ax * q for p in ring] for q, o in ((-0.05, 0.0), (-0.04, 0.07), (0.04, 0.07), (0.05, 0.0))]
    grid(P, g, painted((0.13, 0.12, 0.12), rust=0.8), "Iron", "spine_3", True, 0.012, (0.011, (0.17, 0.12, 0.1), "Iron"), 0.004, out=c0)
    for i, (a, L) in enumerate(((-0.55, 7), (0.5, 5), (0.0, 9))):
        p = c0 + V(math.sin(a), 0, -math.cos(a)) * 0.265
        nm = chain("VhC%s" % "ABC"[i], "spine_3", [p - V(0, 0, 0.075 * k) for k in range(L if i < 2 else 7)], "heavy")
        links(P, [p, p - V(0, 0, 0.075 * (min(L, 7) - 1))], 0.045, ("rigid", nm))
    return P


def wings(P, v0, f0, w0, names, stick):
    wing = np.array(["wing_" in q for q in names])
    own = w0[:, wing].sum(1) > 0.5
    f = f0[own[f0].all(1)]
    used = np.unique(f); re = np.zeros(len(v0), int); re[used] = np.arange(len(used))
    v, w, f = v0[used], w0[used], re[f]
    v, f, w = beast.finer(v, f, w)
    ax = np.abs(v[:, 0])
    # how near a point is to a finger of the wing
    lines = [[J["wing_1_l"], J["wing_2_l"], J["wing_3_l"], J["wing_4_l"], J["wing_5_l"], J["wing_tip_l"]]] + [
        [J["wing_feather_%d_0_l" % k], J["wing_feather_%d_1_l" % k], J["wing_feather_%d_tip_l" % k]] for k in range(1, 6)]
    q = np.stack([ax, v[:, 1]], 1)

    def near(line):
        d = np.full(len(v), 9.0)
        for a, b in zip(line, line[1:]):
            a, b = a[:2], b[:2]
            t = np.clip(((q - a) @ (b - a)) / max((b - a) @ (b - a), 1e-9), 0, 1)
            d = np.minimum(d, np.linalg.norm(q - a - (b - a) * t[:, None], axis=1))
        return d
    D = np.stack([near(l) for l in lines], 1)
    bone = D.min(1)
    # thin the old, thick sheet between the fingers and let it sag
    mid = np.zeros(len(v))
    tree = cKDTree(q)
    for i, j in enumerate(tree.query(q, k=12)[1]):
        mid[i] = 0.5 * (v[j, 2].min() + v[j, 2].max())
    v[:, 2] = lerp(v[:, 2], mid, 0.8) - 0.05 * smooth(0.0, 0.22, bone)
    # old wounds: holes and a ragged hem, their edges still burning
    hem = D[:, 0]
    p2 = np.stack([ax, v[:, 1], np.sign(v[:, 0]) * 0.7], 1)
    tear = noise(p2, 6.5, 2) * 0.62 + noise(p2, 15, 5) * 0.34 + 0.55 * smooth(0.45, 1.05, hem) - 0.75 * smooth(0.06, 0.015, bone)
    keep = tear[f].min(1) < 0.66
    f = f[keep]
    vein = smooth(0.05, 0.0, np.abs(noise(p2, 5, 7) + 0.5 * noise(p2, 12, 8))) * smooth(0.02, 0.1, bone)
    c = V(0.115, 0.03, 0.022) * (1 + 0.5 * fbm(p2, 5))[:, None]
    c = lerp(c, V(0.045, 0.03, 0.03), smooth(0.09, 0.02, bone)[:, None] * 0.9)
    c = lerp(c, V(0.2, 0.07, 0.04), (vein * 0.6)[:, None])
    c = lerp(c, V(0.02, 0.012, 0.012), smooth(0.25, 0.6, tear)[:, None] * 0.85)
    g = smooth(0.52, 0.68, tear) * 0.8
    c = lerp(c, V(1.0, 0.3, 0.05), g[:, None])
    add(P, v, f, c, "Hide", beast.finished(w), g)
    BK = (0.055, 0.042, 0.04)
    for x, sd in ((1, "l"), (-1, "r")):
        m = V(x, 1, 1)
        for li, l in enumerate(lines):
            pts = curve([p * m + V(0, 0, 0.012) for p in l], 28 if li == 0 else 14)
            t = np.linspace(0, 1, len(pts))
            r = lerp(0.092, 0.012, t ** 0.75) if li == 0 else lerp(0.032, 0.007, t)
            r = r * (1 + 0.14 * np.cos(t * 6.28 * (5 if li == 0 else 2)))
            tube(P, pts, r, lambda v: np.array(BK) * (1 + 0.5 * fbm(v, 11))[:, None], "Skin", stick, 10 if li == 0 else 7, 0.85, bump=0.12)
        for j, L in ((1, 0.16), (2, 0.24), (3, 0.17), (4, 0.12)):
            b = lines[0][j]
            d = V(0.15, -1, 0.35) if j in (2, 1) else V(0.1, -0.8, 0.4)
            horn(P, [b * m, (b + d * L * 0.6) * m, (b + d * L + V(0.05, 0.03, -0.05)) * m], 0.04 - 0.005 * j, BK, "wing_%d_%s" % (j + 1, sd), tip=(0.26, 0.15, 0.1), n=11, seg=8, ridges=0.05)


# ------------------------------------------------------------------ floor 9: Skrag the Ember-Eater
def skrag():
    """What Skrag wears over the goblin's own body: joints only, in metres, from the pack's rig."""
    P = "skrag"
    rj = json.load(open(os.path.join(kit.HERE, "goblin_joints.json")))
    beast.take_rig(list(rj), {n: V(*rj[n]["at"]) for n in rj}, {n: rj[n]["parent"] for n in rj})
    rng = np.random.default_rng(4)
    # the belly of a thing that eats coals: swollen, and lit from inside
    b = V(0, -0.06, 0.775)
    F = bd.Field((-0.012, -0.26, 0.6), (0.2, 0.15, 0.98), 0.0045)
    F.ball(b, (0.135, 0.125, 0.115), 0.03)
    F.ball(b + V(0, 0.03, 0.09), (0.115, 0.09, 0.08), 0.04)
    F.ball(b + V(0, -0.128, -0.015), 0.013, 0.012, cut=True)
    v, f, _ = solid(F, 7000, both=True)
    n = normals(v, f)
    d1, d2, _ = cells(v + 0.006 * np.stack([noise(v, 45, k) for k in range(3)], 1), scatter(v, 900, 0.042, 2))
    front = smooth(0.1, 0.75, -n[:, 1])
    g = smooth(0.0055, 0.0005, d2 - d1) * front * smooth(-0.35, 0.25, noise(v, 18, 3) + 0.4)
    v = v - n * (0.004 * smooth(0.006, 0, d2 - d1) * front)[:, None]
    warm = front * smooth(0.13, 0.03, np.linalg.norm(v - b - V(0, -0.1, 0), axis=1))
    c = V(0.115, 0.115, 0.055) * (1 + 0.4 * fbm(v, 22))[:, None]
    c = lerp(c, V(0.2, 0.06, 0.02), warm[:, None] * 0.6)
    c = lerp(c, V(0.03, 0.02, 0.014), (smooth(0.012, 0.004, d2 - d1) * front * 0.8)[:, None])
    c = lerp(c, V(1.0, 0.4, 0.08), g[:, None])
    belly = lambda q: W(len(q)).put("Spine02", smooth(0.86, 0.74, q[:, 2])).put("Spine01", smooth(0.74, 0.86, q[:, 2])).put("Hips", smooth(0.74, 0.66, q[:, 2])).done()
    add(P, v, f, c, "Skin", belly, np.maximum(g, warm * 0.12))
    # straps that hold the brazier on his back
    for x in (1, -1):
        pts = curve([V(0.07 * x, 0.085, 0.98), V(0.085 * x, 0.03, 1.025), V(0.09 * x, -0.06, 0.995), V(0.105 * x, -0.12, 0.88), V(0.135 * x, -0.03, 0.8), V(0.09 * x, 0.08, 0.8)], 24)
        tube(P, pts, 0.014, lambda v: np.array(LEATHER) * (1 + 0.4 * fbm(v, 30))[:, None], "Cloth", lambda q: W(len(q)).put("Spine", smooth(0.86, 0.96, q[:, 2])).put("Spine01", smooth(0.96, 0.86, q[:, 2])).done(), 7, 0.4)
    # the brazier: an iron basket of live coals, as tall as he can carry
    c0 = V(0, 0.2, 0.93)
    for z, r in ((-0.13, 0.075), (-0.04, 0.115), (0.07, 0.125), (0.16, 0.14)):
        tube(P, [c0 + V(math.sin(a) * r, math.cos(a) * r * 0.85, z) for a in np.linspace(0, 2 * math.pi, 26)], 0.0085, painted(IRON, rust=0.8), "Iron", "Spine", 6, cap=False)
    for a in np.linspace(0, 2 * math.pi, 9, endpoint=False):
        q = [c0 + V(math.sin(a) * r, math.cos(a) * r * 0.85, z) for z, r in ((-0.15, 0.05), (-0.13, 0.075), (-0.04, 0.117), (0.07, 0.128), (0.16, 0.143), (0.22, 0.165))]
        tube(P, curve(q, 14), np.linspace(0.009, 0.004, 14), painted(IRON, rust=0.7), "Iron", "Spine", 6)
    orb(P, c0 + V(0, 0, -0.145), (0.065, 0.055, 0.02), IRON, "Iron", "Spine", 12, 6)
    for i in range(38):
        a, h = rng.uniform(0, 6.28), rng.uniform(-0.1, 0.16) if i < 24 else rng.uniform(0.13, 0.19)
        r = lerp(0.06, 0.12, (h + 0.12) / 0.3) * rng.uniform(0.2, 0.85) ** 0.5
        p = c0 + V(math.sin(a) * r, math.cos(a) * r * 0.85, h)
        orb(P, p, rng.uniform(0.022, 0.042, 3), lambda v, i=i: lerp(V(0.05, 0.03, 0.025), V(1.0, 0.33, 0.05), smooth(-0.35, 0.35, noise(v, 40, i))[:, None]), "Skin", "Spine", 8, 6, bump=0.3, glow=rng.uniform(0.35, 1.0), seed=i)
    # a string of coals and fangs at his throat
    ring = [V(math.sin(a) * 0.098, 0.005 - math.cos(a) * (0.105 if math.cos(a) > 0 else 0.07), 1.0 - 0.045 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 30)]
    tube(P, ring, 0.006, LEATHER, "Cloth", "Spine", 6, cap=False)
    for i, a in enumerate(np.linspace(-1.15, 1.15, 7)):
        p = V(math.sin(a) * 0.1, 0.0 - math.cos(a) * 0.112, 0.99 - 0.045 * math.cos(a))
        if i % 2:
            orb(P, p - V(0, 0.004, 0.018), (0.016, 0.014, 0.019), (1.0, 0.34, 0.06), "Gold", "Spine", 9, 7, bump=0.25, glow=0.9, seed=i)
        else:
            horn(P, [p, p - V(0, 0.008, 0.02), p - V(0, 0.002, 0.05)], 0.009, BONE, "Spine", n=7, seg=6, ridges=0)
    # a skull for one shoulder, broken blades for the other
    skull(P, J["LeftArm"] + V(0.012, 0, 0.055), 0.062, "LeftArm", turn=0.5, tilt=0.15)
    a = J["RightArm"]
    g = [[a + V(-x + 0.02, r * math.sin(w), r * math.cos(w)) for w in np.linspace(-1.7, 1.7, 13)] for x, r in ((0.0, 0.045), (0.03, 0.062), (0.06, 0.064), (0.085, 0.056))]
    grid(P, g, painted(IRON, rust=0.8), "Iron", "RightArm", False, 0.005, (0.006, RUST, "Iron"), 0.003, out=a)
    spikes(P, [a + V(-0.015 - 0.022 * k, 0.01 * k, 0.062) for k in range(3)], [V(-0.25 * k, 0.35 * (k - 1), 1) for k in range(3)], 0.085, 0.012, STEEL, "RightArm")
    # rag flaps and trinkets at the belt
    tube(P, [V(math.sin(t) * 0.125, 0.0 - math.cos(t) * 0.11, 0.69) for t in np.linspace(0, 2 * math.pi, 30)], 0.015, lambda v: np.array(LEATHER) * (1 + 0.4 * fbm(v, 30))[:, None], "Cloth", "Hips", 7, cap=False)
    for i, (t, w, L) in enumerate(((0.0, 0.07, 0.27), (2.75, 0.075, 0.25), (3.6, 0.07, 0.22))):
        d, s = V(math.sin(t), -math.cos(t), 0), V(math.cos(t), math.sin(t), 0)
        p = V(d[0] * 0.13, d[1] * 0.118, 0.695)
        nm = chain("SkF%s" % "ABC"[i], "Hips", [p - V(0, 0, L / 3 * k) for k in range(4)], "strap")
        rows = [[p + s * u * w * (1 - 0.25 * t2) + d * (0.006 * math.sin(u * 5 + i)) - V(0, 0, L * t2 * (1 - 0.18 * (t2 > 0.95) * abs(math.sin(u * 6 + i)))) for u in np.linspace(-1, 1, 9)] for t2 in np.linspace(0, 1, 10)]
        grid(P, rows, cloth((0.2, 0.075, 0.035), 0.7, 0.42, 0.9, i), "Cloth", ("chain", nm), out=(0, 0, 0.6))
    for i, t in enumerate((-1.2, 1.15, 1.7)):
        p = V(math.sin(t) * 0.142, -math.cos(t) * 0.125, 0.685)
        nm = chain("SkC%s" % "ABC"[i], "Hips", [p - V(0, 0, 0.045 * k) for k in range(4)], "heavy")
        links(P, [p, p - V(0, 0, 0.1)], 0.016, ("rigid", nm))
        e = p - V(0, 0, 0.13)
        if i == 1:
            skull(P, e, 0.036, nm + "3", turn=1.2)
        else:
            orb(P, e, (0.026, 0.026, 0.032), (1.0, 0.36, 0.06), "Gold", nm + "3", 10, 8, bump=0.25, glow=1.0, seed=i)
            for w in (0, 1.57):
                tube(P, [e + V(math.cos(w) * math.sin(u), math.sin(w) * math.sin(u), math.cos(u) * 1.15) * 0.034 for u in np.linspace(0, 6.3, 18)], 0.0035, IRON, "Iron", nm + "3", 5, cap=False)
    return P


ALL = (queen, dragon, skrag)
