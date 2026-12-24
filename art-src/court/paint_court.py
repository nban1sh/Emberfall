"""Paints the Buried Court's marble and wax: broad brushed planes with lit edges and no photo grain, held
round mid grey so the tables in scripts/crypt_builder.gd give the colour.

    python3 art-src/court/paint_court.py [OUTDIR]        (numpy, scipy, Pillow)

Writes <name>.jpg and <name>_n.jpg (green points down the picture) for:
    courtmarble   square palace flags with pale veins, light and dark in turn
    courtwall     big courses of veined masonry under candle soot
    courtwax      wax that has run over the floor and set
All of them tile."""
import os
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

N = 1024
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "crypt", "textures")
Y, X = np.mgrid[0:N, 0:N].astype(np.float32) / N


def blur(a, s):
    return nd.gaussian_filter(a, s, mode="wrap")


def field(seed, size, stretch=(1, 1)):
    """Smooth noise from 0 to 1 with blobs about size pixels across."""
    r = np.random.default_rng(seed).standard_normal((N, N)).astype(np.float32)
    a = nd.gaussian_filter(r, (size * stretch[0] / 2.5, size * stretch[1] / 2.5), mode="wrap")
    a = (a - a.mean()) / a.std()
    return np.clip(0.5 + a * 0.22, 0, 1)


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def stones(points, warp, sx=1.0, sy=1.0):
    """Which stone each pixel belongs to and how far it is from the joint (in tiles of the picture)."""
    wx = X + (field(warp, 90) - 0.5) * 0.05 + (field(warp + 1, 26) - 0.5) * 0.012
    wy = Y + (field(warp + 2, 90) - 0.5) * 0.05 + (field(warp + 3, 26) - 0.5) * 0.012
    d1 = np.full((N, N), 9.0, np.float32)
    d2 = d1.copy()
    who = np.zeros((N, N), np.int32)
    for k, (px, py) in enumerate(points):
        dx = np.abs(((wx - px) + 0.5) % 1 - 0.5) * sx
        dy = np.abs(((wy - py) + 0.5) % 1 - 0.5) * sy
        d = np.sqrt(dx * dx + dy * dy)
        near = d < d1
        d2 = np.where(near, d1, np.minimum(d2, d))
        who = np.where(near, k, who)
        d1 = np.where(near, d, d1)
    return who, (d2 - d1) * 0.5


def planes(who, n, seed):
    """Each stone tilts its own way: a slope across it, and its own tone."""
    r = np.random.default_rng(seed)
    tone, ax, ay = r.uniform(-1, 1, n)[who], r.uniform(-1, 1, n)[who], r.uniform(-1, 1, n)[who]
    fx = (field(seed + 5, 150) - 0.5)
    fy = (field(seed + 6, 150) - 0.5)
    return tone.astype(np.float32), (ax * fx + ay * fy).astype(np.float32) * 2


def brush(seed):
    """Broad flat strokes: noise cut into a few levels with soft edges."""
    a = field(seed, 60, (0.6, 1.5)) * 5
    f = np.floor(a)
    return (f + step(0.35, 0.65, a - f)) / 5 - 0.5


def save(name, tone, tint, height, strength):
    gx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * strength
    gy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * strength
    # light painted on from above: edges that face up the picture catch it
    lit = np.clip(blur(gy, 1.2) * 0.35, -0.10, 0.12)
    c = np.clip(tone + lit, 0.03, 1)[..., None] * (1 + tint)
    Image.fromarray((np.clip(c, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, name + ".jpg"), quality=92)
    n = np.stack([-gx, -gy, np.ones_like(gx)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(os.path.join(OUT, name + "_n.jpg"), quality=94)
    print(name, "mean %.2f" % tone.mean())


def cool(amount, seed):
    """Colour variation in place of grain: patches a little bluer or a little greener."""
    a = field(seed, 130) * amount
    b = (field(seed + 1, 70) - 0.5) * amount * 0.5
    return np.stack([-a * 0.7, b * 0.6 - a * 0.1, a * 0.5], -1)


def scatter(n, seed):
    """Points spread evenly over a tile, by trying many and keeping the loneliest."""
    r = np.random.default_rng(seed)
    out = [r.random(2)]
    while len(out) < n:
        c = r.random((60, 2))
        d = np.min([np.hypot(*(np.abs(((c - p) + 0.5) % 1 - 0.5)).T) for p in out], 0)
        out.append(c[np.argmax(d)])
    return out


def veins(seed, wide=0.006):
    """Marble's veins: a few long wandering lines and a net of fine ones between them, from 0 to 1."""
    out = np.zeros((N, N), np.float32)
    for n, size, w, k in ((0, 230, 1.0, 1.0), (1, 120, 0.6, 0.7), (2, 60, 0.5, 0.4)):
        a = np.abs(field(seed + n, size) - 0.5 + (field(seed + n + 7, 40) - 0.5) * 0.12)
        out = np.maximum(out, (1 - step(wide * w * 0.4, wide * w * 2.2, a)) * k * step(0.40, 0.62, field(seed + n + 13, 150)))
    return out


def courtmarble():
    # square palace flags, four by four, light and dark in turn, every one cut from its own piece
    k = 4
    wx = X + (field(11, 50) - 0.5) * 0.006
    wy = Y + (field(12, 50) - 0.5) * 0.006
    cx, cy = np.floor(wx * k).astype(int) % k, np.floor(wy * k).astype(int) % k
    who = cy * k + cx
    fx, fy = wx * k - np.floor(wx * k), wy * k - np.floor(wy * k)
    e = np.minimum(np.minimum(fx, 1 - fx), np.minimum(fy, 1 - fy)) / k
    chip = step(0.62, 0.8, field(15, 34)) * 0.016 * step(0.5, 0.62, field(16, 150))       # knocked edges
    e = e - chip
    tone, tilt = planes(who, k * k, 21)
    joint = 1 - step(0.0015, 0.0055, e)
    worn = step(0.0, 0.03, e)
    crack = np.abs(field(41, 130) - 0.5)
    crack = (1 - step(0.0015, 0.006, crack)) * step(0.56, 0.63, field(42, 200)) * (1 - joint)
    light = ((cx + cy) % 2).astype(np.float32)
    v = np.zeros((N, N), np.float32)
    for g in range(3):                                  # the veins stop at the joints: neighbours are other stones
        m = (who * 7 // 3) % 3 == g
        v[m] = veins(300 + g * 40)[m]
    t = 0.30 + 0.24 * light + 0.05 * tone + 0.09 * tilt + 0.07 * brush(61)
    t = t + v * (0.34 - 0.12 * light)
    t = t * (0.82 + 0.18 * worn) - 0.12 * crack
    t = t * (1 - 0.6 * joint)
    h = worn * 4 + tilt * 2.5 - crack * 2.5 - joint * 2
    warm = np.stack([v * 0.10 + light * 0.05, v * 0.04, -v * 0.06 + light * 0.02], -1)
    save("courtmarble", blur(t, 0.7), cool(0.08, 81) + warm, blur(h, 1.4), 0.5)


def courtwall():
    # five courses, each with its own run of blocks: cut stone, so the lines are straight and only worn
    rows, r = 5, np.random.default_rng(7)
    wx = X + (field(12, 40) - 0.5) * 0.012
    wy = (Y + (field(13, 60) - 0.5) * 0.014) % 1
    row = np.floor(wy * rows).astype(int) % rows
    fy = wy * rows - np.floor(wy * rows)
    who = np.zeros((N, N), int)
    ex = np.zeros((N, N), np.float32)
    k = 0
    for j in range(rows):
        cuts = np.cumsum(r.uniform(0.8, 1.35, 4))
        cuts = cuts / cuts[-1]
        at = (wx + r.random()) % 1
        b = np.searchsorted(cuts, at).clip(0, 3)
        lo = np.concatenate([[0], cuts[:-1]])[b]
        d = np.minimum(at - lo, cuts[b] - at)
        m = row == j
        who[m] = (k + b)[m]
        ex[m] = d[m]
        k += 4
    ey = np.minimum(fy, 1 - fy) / rows
    e = np.minimum(ex, ey)
    tone, tilt = planes(who, k, 23)
    joint = 1 - step(0.002, 0.009, e)
    worn = step(0.0, 0.035, e)
    vein = veins(340, 0.005) * (1 - joint)
    smoke = step(0.56, 0.80, field(53, 150))                       # soot from the candles
    t = 0.45 + 0.07 * tone + 0.12 * tilt + 0.10 * brush(63)
    t = t * (0.72 + 0.28 * worn)
    t = t + vein * 0.26 - smoke * 0.10
    t = t * (1 - 0.72 * joint)
    h = worn * 8 + tilt * 6 + blur(brush(63), 3) * 3
    save("courtwall", blur(t, 0.7), cool(0.08, 83), blur(h, 1.4), 0.6)


def courtwax():
    """Wax that has run and set, layer over layer."""
    run = field(91, 200, (1.5, 0.6))
    edge = step(0.46, 0.52, field(92, 90, (1.4, 0.7))) * 0.6 + step(0.60, 0.64, field(93, 60)) * 0.4
    dints = step(0.68, 0.82, field(94, 22))
    t = 0.56 + 0.12 * (run - 0.5) + 0.10 * (edge - 0.4) - 0.06 * dints + 0.03 * brush(65)
    h = run * 6 + blur(edge, 3) * 5.0 - dints * 1.5
    save("courtwax", blur(t, 1.0), cool(0.04, 85), blur(h, 2.0), 0.5)


courtmarble()
courtwall()
courtwax()
