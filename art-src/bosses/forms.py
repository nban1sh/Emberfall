"""Armour, cloth, hair and flesh shapes shared by the crypt bosses (built from kit.py)."""
import math
import kit
import numpy as np
from kit import *

SIDES = (("Left", 1), ("Right", -1))
IRON, STEEL, RUST = (0.13, 0.125, 0.125), (0.24, 0.24, 0.25), (0.2, 0.1, 0.055)
GOLD, BRASS = (0.5, 0.29, 0.07), (0.34, 0.2, 0.06)
LEATHER, HIDE = (0.12, 0.07, 0.04), (0.2, 0.14, 0.09)
BONE = (0.52, 0.45, 0.31)
TOP = J["LeftArm"][2]
G = bd.sculpt(0.0)


# ------------------------------------------------------------------ shared shapes
_T = np.array([  # z, half width, front, back, for the thin body
    (0.90, .185, .16, .15), (0.97, .180, .152, .145), (1.04, .160, .135, .125), (1.12, .143, .122, .112), (1.25, .168, .142, .13),
    (1.36, .195, .162, .15), (1.46, .205, .160, .155), (1.54, .190, .130, .145), (1.60, .145, .098, .115), (1.66, .092, .082, .080)])


def torso(z, a, off=0.0, big=1.0):
    """A point on the smooth outside of the chest. a = 0 is the front."""
    rx, fr, bk = (np.interp(z, _T[:, 0], _T[:, i]) for i in (1, 2, 3))
    s, c = math.sin(a), math.cos(a)
    return V(s * (rx * big + off), -c * ((fr if c > 0 else bk) * big + off) + 0.012, z)


def painted(base, dark=(0.03, 0.025, 0.02), wear=(0.4, 0.39, 0.37), rust=0.5, seed=0):
    """Old metal: dents of light and dark, rust in blotches."""
    base = np.array(base)

    def f(v):
        c = base * (1 + 0.35 * fbm(v, 9, seed))[:, None]
        c = lerp(c, np.array(wear), (smooth(0.45, 0.95, fbm(v, 30, seed + 2)) * 0.35)[:, None])
        c = lerp(c, np.array(RUST), (smooth(0.1, 0.7, fbm(v, 7, seed + 5)) * rust)[:, None])
        return lerp(c, np.array(dark), (smooth(0.2, 0.8, fbm(v, 5, seed + 9)) * 0.5)[:, None])
    return f


def cloth(base, z0, z1, dirt=0.75, seed=0, tint=(0.03, 0.025, 0.02)):
    """Old cloth, darker toward the hem at z1."""
    base = np.array(base)

    def f(v):
        k = np.clip((z0 - v[:, 2]) / (z0 - z1), 0, 1)
        c = base * (1 + 0.3 * fbm(v, 8, seed) + 0.15 * noise(v * V(1, 1, 0.25), 60, seed))[:, None]
        return lerp(c, np.array(tint), np.clip(k ** 2 * dirt + 0.45 * fbm(v, 5, seed + 3), 0, 0.88)[:, None])
    return f


def cuirass(part, col, rim, z0=0.99, z1=1.64, off=0.012, rust=0.4, ridge=0.012, big=1.0, muscle=0.0):
    """A breastplate and backplate in one, with a keel down the front."""
    rows = []
    for z in np.linspace(z1, z0, 22):
        row = []
        for a in np.linspace(-math.pi, math.pi, 48, endpoint=False):
            p = torso(z, a, off, big)
            k = max(0, math.cos(a)) ** 14 * ridge
            m = muscle * math.exp(-((z - 1.44) / 0.06) ** 2) * math.exp(-((abs(a) - 0.42) / 0.24) ** 2)
            p = p + V(0, -k - m, 0)
            p[2] -= 0.05 * max(0, math.cos(a)) ** 3 * smooth(1.2, 0.99, z)     # dips to a point at the belly
            p[2] -= 0.045 * max(0, math.cos(a)) ** 4 * smooth(1.5, 1.64, z)
            row.append(p)
        rows.append(row)
    return grid(part, rows, painted(col, rust=rust), "Iron", 0.045, True, 0.008, (0.009, rim, "Gold" if rim[0] > 0.3 else "Iron"), 0.003, out=(0, 0, 1.3))


def pauldron(part, sd, sx, R=0.135, lames=3, col=IRON, rim=GOLD, flare=0.0, rust=0.35, lift=0.0, bone=None):
    """Overlapping curved plates over the shoulder."""
    c = J["LeftArm"]        # the mirror below puts it on its own side
    for k in range(lames):
        rows = []
        x0 = -0.09 + k * 0.066
        for i, t in enumerate(np.linspace(0, 1, 7)):
            x = x0 + t * 0.105
            q = (x + 0.02) / (R * 1.75)
            r = R * math.sqrt(max(0.05, 1 - min(0.95, q * q))) * (1.06 - 0.05 * k) + 0.004 * t + flare * (1 - t) ** 3 * (k == 0)
            row = []
            for a in np.linspace(-1.95, 1.95, 21):
                row.append(c * V(sx, 1, 1) + V(sx * x, r * 0.95 * math.sin(a), r * math.cos(a) * 1.0 + 0.012 - 0.03 * k + lift))
            rows.append(row)
        w = W(7 * 21 * 1)
        how = bone or ({0: sd + "Shoulder"}.get(k, sd + "Arm") if lames > 1 else sd + "Arm")
        if k == 0:
            how = W(147).put(sd + "Shoulder", 0.3).put(sd + "Arm", 0.7).done()
        grid(part, rows, painted(col, rust=rust, seed=k), "Iron", how, False, 0.009, None, 0.003, out=c * V(sx, 1, 1), seed=k)
        rr = 0.0085
        tube(part, rows[-1], rr, lambda q: np.array(rim) * (1 + 0.3 * fbm(q, 25))[:, None], "Gold" if rim[0] > 0.3 else "Iron", sd + "Arm" if k else how and (sd + "Arm"), 6)


def spikes(part, at, dirs, L, r, col, how, kind="Iron", curl=0.0):
    for p, d in zip(at, dirs):
        d = np.array(d, float) / np.linalg.norm(d)
        q = [p, p + d * L * 0.5 + V(0, 0, curl * L * 0.3), p + d * L + V(0, 0, curl * L)]
        horn(part, q, r, col, how, tip=np.array(col) * 2.2, n=9, seg=8, ridges=0.0, kind=kind)


def limb_plate(part, a, b, ra, rb, how, col, rim, t0=0.08, t1=0.9, rust=0.4, fin=0.0, bulge=0.012, arc=math.pi, face=(0, -1, 0)):
    """A vambrace or greave: a plate round a limb. arc < pi leaves the back open."""
    a, b = np.array(a), np.array(b)
    ax = (b - a) / np.linalg.norm(b - a)
    s = np.array(face, float); s = s - ax * (s @ ax); s /= np.linalg.norm(s)
    t = np.cross(ax, s)
    rows = []
    closed = arc >= math.pi - 0.01
    for k in np.linspace(0, 1, 11):
        p = lerp(a, b, lerp(t0, t1, k))
        r = lerp(ra, rb, k) + bulge * math.sin(math.pi * k) + 0.012 * (1 - k) ** 4
        row = []
        for w in np.linspace(-arc, arc, 22, endpoint=not closed):
            e = fin * max(0, math.cos(w)) ** 10
            row.append(p + (s * math.cos(w) + t * math.sin(w)) * (r + e))
        rows.append(row)
    grid(part, rows, painted(col, rust=rust), "Iron", how, closed, 0.006, (0.0065, rim, "Gold" if rim[0] > 0.3 else "Iron"), 0.002, out=(a + b) / 2)


def skirt(part, name, z0, z1, wide, col, rag=0.12, folds=9, depth=0.02, n=80, rows=16, open_=0.0, off=0.02, nch=8, kind="cloth", seed=0.0, body=None, back=0.0, glow=None, rim=None, cut=0.0):
    """Heavy cloth from the waist down, hung on nch rows of swinging bones."""
    chs = []
    base = lambda a, z: torso(max(z, 0.92), a, off)
    if body is not None:
        base = lambda a, z: V(math.sin(a), -math.cos(a), 0) * (bd.reach(body, V(0, 0, max(z, 0.93)), V(math.sin(a), -math.cos(a), 0), 0.5, 0.05) + off) + V(0, 0, z)

    def at(a, t, zz1):
        z = lerp(z0, zz1, t)
        p = base(a, z)
        d = V(math.sin(a), -math.cos(a), 0)
        fl = wide * t ** 1.1 + back * max(0, -math.cos(a)) ** 1.5 * t ** 1.8
        return V(p[0], p[1], 0) + d * fl + V(0, 0, z)
    for k in range(nch):
        a = 2 * math.pi * (k + 0.5) / nch
        nm = "%s%s" % (name, "ABCDEFGHIJKL"[k])
        chs.append(chain(nm, "Hips", [at(a, t, z1) for t in (0.1, 0.4, 0.7, 1.0)], kind))
    lo, hi = open_ / 2, 2 * math.pi - open_ / 2
    closed = open_ == 0
    cols = np.linspace(lo, hi, n, endpoint=not closed)
    g, w = [], W(n * rows)
    ang = np.tile(cols, rows)
    tt = np.repeat(np.linspace(0, 1, rows), n)
    for t in np.linspace(0, 1, rows):
        row = []
        for i, a in enumerate(cols):
            zz = z1 + bd.tatter(i, n, rag, seed) + cut * (0.5 + 0.5 * math.cos(a)) ** 2
            p = at(a, t, zz)
            d = V(math.sin(a), -math.cos(a), 0)
            row.append(p + d * depth * min(1, t * 2.5) * (math.sin(a * folds + 0.8 * math.sin(a * 3 + seed)) + 0.4 * math.sin(a * folds * 2.3 + seed)))
        g.append(row)
    v = np.array(g).reshape(-1, 3)
    u = (ang / (2 * math.pi) * nch - 0.5) % nch
    k0 = np.floor(u).astype(int) % nch
    fr = u - np.floor(u)
    fr = fr * fr * (3 - 2 * fr)
    s = np.clip((z0 - v[:, 2]) / (z0 - z1), 0, 1)
    s = np.clip((s - 0.1) / 0.3, 0, 3)
    hold = smooth(0.16, 0.02, tt)
    w.put("Hips", hold)
    for k in range(nch):
        m = np.where(k0 == k, 1 - fr, 0) + np.where((k0 + 1) % nch == k, fr, 0)
        w.chain(chs[k], s, m * (1 - hold))
    grid(part, g, col, "Cloth", w.done(), closed, out=(0, 0, 0.6), glow=0.0 if glow is None else glow(v))
    if rim:
        tube(part, np.concatenate([g[0], g[0][:1]]) if closed else g[0], rim[0], rim[1], rim[2], "Hips", 7, cap=False)


def strips(part, name, z0, L, angs, w, col, body=None, off=0.03, kind="strap", mat="Cloth", thick=0.0, tip=None, seed=0):
    """Loose straps hanging from the belt, each on its own swinging bones."""
    for i, a in enumerate(angs):
        d = V(math.sin(a), -math.cos(a), 0)
        if body is None:
            p = torso(z0, a, off)
        else:
            p = d * (bd.reach(body, V(0, 0, z0), d, 0.5, 0.05) + off) + V(0, 0, z0)
        l = L * (1 + 0.18 * math.sin(i * 2.7 + seed))
        q = [p + d * 0.03 * t - V(0, 0, l * t) for t in (0, 0.34, 0.67, 1.0)]
        nm = chain("%s%s" % (name, chr(65 + i)), "Hips", q, kind)
        s = V(math.cos(a), math.sin(a), 0)
        rows = []
        for t in np.linspace(0, 1, 9):
            c = lerp(q[0], q[-1], t)
            ww = w * (1 - 0.15 * t) * (1 if t < 1 else 0.55)
            rows.append([c + s * ww * u + d * 0.006 * (1 - u * u) for u in (-1, -0.5, 0, 0.5, 1)])
        grid(part, rows, cloth(col, z0, z0 - L, 0.5, i + seed), mat, ("chain", nm), False, thick, out=(0, 0, z0 - L / 2))
        if tip:
            orb(part, q[-1] + d * 0.004, (w * 0.5, w * 0.4, w * 0.6), tip, "Iron", "%s3" % nm, 8, 6)


def cape(part, name, col, top=TOP + 0.09, z1=0.1, w0=0.21, w1=0.46, rag=0.2, ncol=41, nrow=22, folds=13, y0=0.12, seed=0.9, out=0.2):
    """A cloak off both shoulders on four rows of swinging bones."""
    us = (-0.8, -0.27, 0.27, 0.8)

    def at(u, t, zz):
        half = lerp(w0, w1, t ** 0.7)
        z = lerp(top - 0.07 * abs(u) ** 3, zz, t)
        y = lerp(y0 - 0.12 * u * u, y0 + out - 0.17 * u * u, min(1, t * 1.4) ** 0.8)
        return V(u * half, y, z)
    for k, u in enumerate(us):
        chain("%s%s" % (name, "ABCD"[k]), "Spine2", [at(u, t, z1) for t in (0.08, 0.27, 0.46, 0.65, 0.83, 1.0)], "cape")
    g = []
    uu = np.linspace(-1, 1, ncol)
    for t in np.linspace(0, 1, nrow):
        row = []
        for i, u in enumerate(uu):
            p = at(u, t, z1 + bd.tatter(i, ncol, rag, seed))
            row.append(p + V(0, 0.02 * min(1, t * 3 + 0.3) * (math.sin(u * folds + 1.2 * math.sin(t * 2)) + 0.35 * math.sin(u * folds * 2.1)), 0))
        g.append(row)
    v = np.array(g).reshape(-1, 3)
    U = np.tile(uu, nrow)
    s = np.clip((top - v[:, 2]) / (top - z1), 0, 1)
    s = np.interp(s, (0.08, 0.27, 0.46, 0.65, 0.83, 1.0), range(6))
    hold = smooth(0.14, 0.02, np.repeat(np.linspace(0, 1, nrow), ncol))
    w = W(len(v)).put("Spine2", hold * 0.7).put("LeftShoulder", hold * 0.3 * (U > 0)).put("RightShoulder", hold * 0.3 * (U <= 0))
    x = np.clip(np.interp(U, us, range(4)), 0, 3)
    for k in range(4):
        w.chain("%s%s" % (name, "ABCD"[k]), s, np.clip(1 - np.abs(x - k), 0, 1) * (1 - hold))
    grid(part, g, col, "Cloth", w.done(), out=(0, -1, 0.8))


def fur(part, pts, r, col, how, n=70, L=0.05, seed=0, spread=1.0):
    """A shaggy roll: tufts along a line."""
    P = curve(pts, 60)
    rng = np.random.default_rng(seed)
    tube(part, P, r * 0.72, np.array(col) * 0.5, "Cloth", how, 9)
    for i in range(n):
        k = rng.integers(1, 59)
        d = P[k + 1 if k < 59 else k] - P[k - 1]
        s, t = frame(d)
        a = rng.uniform(0, 2 * math.pi)
        o = s * math.cos(a) + t * math.sin(a)
        if o[2] < -0.75:
            continue
        b = P[k] + o * r * 0.55
        e = b + (o * 0.55 + V(0, 0, -0.75) * spread + rng.normal(0, 0.25, 3)) * L * rng.uniform(0.8, 1.5)
        tube(part, [b, lerp(b, e, 0.5) + o * L * 0.35, e], [r * 0.32, r * 0.2, 0.001], np.array(col) * rng.uniform(0.6, 1.5), "Cloth", how, 5)


def skull(part, c, s, how, col=BONE, turn=0.0, tilt=0.0, dark=True):
    """A small skull, face toward turn (0 = front)."""
    F = Full((-1.1, -1.3, -1.3), (1.1, 1.1, 1.0), 0.075)
    F.d[:] = 9
    F.ball((0, 0.12, 0.12), (0.72, 0.86, 0.74), 0.1)
    F.ball((0, -0.45, -0.32), (0.46, 0.42, 0.4), 0.2)
    for x in (-1, 1):
        F.ball((x * 0.3, -0.72, -0.03), (0.21, 0.3, 0.19), 0.06, cut=True)
        F.cone((x * 0.55, -0.5, -0.2), (x * 0.62, 0.0, -0.16), 0.09, 0.07, 0.1)
        F.ball((x * 0.62, 0.0, -0.6), (0.25, 0.42, 0.3), 0.1, cut=True)
    F.ball((0, -0.86, -0.3), (0.1, 0.16, 0.14), 0.04, cut=True)
    F.cone((-0.3, -0.62, -0.92), (0.3, -0.62, -0.92), 0.12, 0.12, 0.1)
    v, f, n = solid(F, 700)
    q = v.copy()
    sh = smooth(0.9, 0.3, np.linalg.norm((q - V(0, -0.72, -0.08)) / V(0.62, 0.5, 0.42), axis=1))
    cc = np.array(col) * (1 + 0.25 * noise(q, 3))[:, None]
    cc = lerp(cc, V(0.035, 0.025, 0.02), sh[:, None] * 0.93)
    ca, sa, ct, st = math.cos(turn), math.sin(turn), math.cos(tilt), math.sin(tilt)
    v = v @ np.array([[1, 0, 0], [0, ct, st], [0, -st, ct]])
    v = v @ np.array([[ca, sa, 0], [-sa, ca, 0], [0, 0, 1]])
    add(part, np.array(c) + v * s, f, cc, "Bone", how)


def strands(part, name, roots, L, w, col, kind="hair", parent="Head", nch=5, arc=2.3, seed=0, mid=0.0, drop=0.035, rag=0.35):
    """Lank hair from the scalp, on nch rows of swinging bones behind and beside the head."""
    rng = np.random.default_rng(seed)
    cen = hd(0, 0.012, 0)
    chs = []
    for k in range(nch):
        a = lerp(-arc, arc, (k + 0.5) / nch) if nch > 1 else 0.0
        d = V(math.sin(a), math.cos(a), 0)
        p0 = cen + V(d[0] * 0.105, d[1] * 0.12, 0.0) * HK
        chs.append(chain("%s%s" % (name, "ABCDEFG"[k]), parent, [p0 + d * drop * t - V(0, 0, L * t) for t in (0, 0.25, 0.5, 0.75, 1.0)], kind))
    for i in range(roots):
        a = lerp(-arc, arc, (i + 0.5) / roots) + rng.uniform(-0.05, 0.05)
        d = V(math.sin(a), math.cos(a), 0)
        side = V(d[1], -d[0], 0)
        l = L * rng.uniform(1 - rag, 1.05)
        ww = w * rng.uniform(0.7, 1.3)
        lay = rng.uniform(0.94, 1.09)
        rows = []
        part_y = rng.uniform(-0.03, 0.03)
        for t in np.linspace(0, 1, 13):
            if t < 0.28:
                s = t / 0.28
                p = hd(d[0] * 0.092 * math.sin(s * 1.55) * lay, 0.012 + part_y * (1 - s) + d[1] * 0.112 * math.sin(s * 1.55) * lay, 0.026 + 0.098 * math.cos(s * 1.45) * lay)
            else:
                s = (t - 0.28) / 0.72
                p = hd(d[0] * 0.094 * lay, 0.012 + d[1] * 0.114 * lay, 0.03) + V(d[0], d[1], 0) * (drop * s + 0.012 * math.sin(s * 7 + i)) + V(0, 0, -l * s) + side * 0.02 * math.sin(s * 5 + i * 1.7) * s
            x = ww * (1 - 0.8 * max(0, t - 0.45) / 0.55)
            rows.append([p - side * x, p + d * x * 0.6, p + side * x])
        g = np.array(rows); v = g.reshape(-1, 3)
        u = np.full(len(v), np.clip((a + arc) / (2 * arc) * nch - 0.5, 0, nch - 1))
        s = np.clip((J[chs[0] + "1"][2] - v[:, 2]) / L * 4, 0, 4)
        hold = smooth(0.12, 0.0, s / 4)
        we = W(len(v)).put(parent, hold)
        for k in range(nch):
            we.chain(chs[k], s, np.clip(1 - np.abs(u - k), 0, 1) * (1 - hold))
        sh = rng.uniform(0.5, 1.25)
        c = np.repeat(np.array(col)[None] * sh, len(v), 0)
        c.reshape(13, 3, 3)[:, [0, 2]] *= 0.45
        c *= np.repeat(np.linspace(1.15, 0.6, 13), 3)[:, None]
        grid(part, g, lambda q, c=c: c, "Cloth", we.done(), out=cen - V(0, 0, 0.3))


def belt(part, z, r, col, how="Hips", body=None, off=0.02, buckle=None, tall=1.6):
    pts = []
    for a in np.linspace(0, 2 * math.pi, 40, endpoint=False):
        d = V(math.sin(a), -math.cos(a), 0)
        pts.append(torso(z, a, off) if body is None else d * (bd.reach(body, V(0, 0, z), d, 0.5, 0.05) + off) + V(0, 0, z))
    pts = np.array(pts)
    if body is not None:
        for _ in range(4):
            pts = 0.5 * pts + 0.25 * (np.roll(pts, 1, 0) + np.roll(pts, -1, 0))
    g = [pts + V(0, 0, r * tall), pts * V(1.03, 1.03, 1) + V(0, 0, r * tall * 0.5), pts * V(1.03, 1.03, 1) - V(0, 0, r * tall * 0.5), pts - V(0, 0, r * tall)]
    grid(part, g, lambda v: np.array(col) * (1 + 0.4 * fbm(v, 12))[:, None], "Cloth", how, True, 0.006, (0.004, np.array(col) * 0.6, "Cloth"), out=(0, 0, z))
    if buckle:
        p = pts[0] + V(0, -0.018, 0)
        orb(part, p, (r * 2.1, 0.012, r * 2.1), buckle, "Gold" if buckle[0] > 0.3 else "Iron", how, 16, 8)
    return pts


# ------------------------------------------------------------------ painted bodies
def flesh(name, F, tris, skin, pale, deep, sore, shape=None, eyes=True, extra=None, soft=0.03, soot=0.7):
    v, f, n = solid(F, tris, both=True)
    if shape is not None:
        v = shape(v, n); n = normals(v, f)
    occ = hollow(F, v, n)
    bony = np.clip(-F.at(v - n * 0.03) / 0.03, 0, 1)
    n1, n2 = fbm(v, 6), noise(v, 26, 3)
    c = np.array(skin) * (1 + 0.25 * n1 + 0.1 * n2)[:, None]
    c = lerp(c, np.array(pale), np.clip(smooth(0.72, 1.0, occ) * (1.2 - 0.6 * bony), 0, 0.75)[:, None])
    c = lerp(c, np.array(sore), (smooth(0.12, 0.6, fbm(v, 9, 8)) * 0.65)[:, None])
    # veins: thin dark lines where two noises cross
    vein = smooth(0.05, 0.0, np.abs(noise(v, 13, 5) + 0.35 * noise(v, 29, 6)))
    c = lerp(c, np.array(deep) * 1.6, (vein * 0.4 * smooth(-0.2, 0.4, noise(v, 4, 2)))[:, None])
    c = lerp(c, np.array(deep), (smooth(0.93, 0.5, occ) * 0.92)[:, None])
    ends = np.maximum(smooth(0.85, 1.25, np.abs(v[:, 0])), smooth(0.28, 0.0, v[:, 2]))
    c = lerp(c, np.array(deep) * 1.4, (ends * soot)[:, None])
    glow = np.zeros(len(v))
    m = np.abs(v) * V(1, 0, 0) + v * V(0, 1, 1)
    for q, r, col in ((hd(0.031, -0.09, 0.004), 0.032, V(0.02, 0.014, 0.012)), (hd(0, -0.09, -0.068), 0.044, V(0.06, 0.012, 0.01))):
        c = lerp(c, col, (np.clip(1.5 - np.linalg.norm(m - q, axis=1) / (r * HK), 0, 1) * 0.95)[:, None])
    if extra is not None:
        c, glow = extra(v, n, c, occ)
    add(name, v, f, c, "Skin", soft, glow)
    return v, n


def face_bits(name, fat=1, eyes=True, teeth=(0.5, 0.42, 0.24), claw=(0.07, 0.055, 0.045), size=1.0):
    hg, jaw = 1.0 + 0.6 * fat, 0.004 if fat else 0.012
    for sd, sx in SIDES:
        m = V(sx, 1, 1)
        for fi in ("Index", "Middle", "Ring", "Thumb"):
            a, b = J["LeftHand%s3" % fi], J["LeftHand%s4" % fi]
            horn(name, [lerp(a, b, 0.4) * m, lerp(a, b, 0.8) * m + V(0, 0, 0.012), b * m + V(0, 0, -0.02)], 0.0145 * hg, claw, sd + "Hand" + fi + "3", tip=np.array(claw) * 1.6, n=7, seg=7, ridges=0)
        if eyes:
            orb(name, hd(0.031, -0.079, 0.004) * m, 0.0125 * HK, (1, 1, 1), "Eye", "Head", 10, 7)
        for i in range(4):
            x = 0.005 + i * 0.0095
            y = -0.101 + (x / 0.04) ** 2 * 0.03
            for top in (True, False):
                L = (0.018 if i == 2 else 0.011) * (1 + 0.35 * RNG.uniform(-1, 1)) * size
                a = hd(x, y + (0 if top else 0.006), -0.047 if top else -0.082 - jaw) * m
                horn(name, [a, a + V(0, 0.001, (-L if top else L) * HK * 0.6), a + V(0, 0.003, (-L if top else L) * HK)], 0.0048 * HK, teeth, "Head", tip=np.array(teeth) * 1.2, n=5, seg=6, ridges=0)

