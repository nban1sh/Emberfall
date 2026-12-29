"""Paints the crypt's stone, rock, earth and ash:
    python3 art-src/crypt-paint/paint_crypt.py [name ...]     (needs numpy and opencv-python-headless)

  assets/textures/crypt_wall, crypt_floor   the Barrow's masonry and flagstones
  assets/crypt/textures/<name>.jpg, _n.jpg  the rest; which section uses what is in FLOORS and WALLS
                                            in scripts/crypt_builder.gd

The stone is in the style of Nick's three pictures (2026-12-25): chunky(), fat blocks in plum and slate with pale
chipped edges and deep joints, the light already in the paint. It keeps its own colours, so the tints in
crypt_builder.gd stay near white and only lean a section one way. Earth and ash use the keep's quieter brushes
(art-src/keep/paint_keep.py) and hold to an average colour (MEAN, linear). The crypt's shaders read a stone's height off its brightness, so joints must be
clearly darker than the stones, or clearly lighter where the row says "light_joints" (bricks4).
The _n.jpg normal maps have green pointing down the picture; crypt_wall and crypt_floor have it up."""
import os
import sys
import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "keep"))
from paint_keep import blur, brushwork, cells, centred, coursed, edge_distance, grey, noise, normal_map, save, slope, smooth, stones, strokes  # noqa: E402

TEX = os.path.join(HERE, "..", "..", "assets", "textures")
DEEP = os.path.join(HERE, "..", "..", "assets", "crypt", "textures")
MEAN = {
    "dirt1": (0.28, 0.273, 0.249),
    "ash": (0.073, 0.104, 0.123),
}


def linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((np.maximum(c, 0) + 0.055) / 1.055) ** 2.4)


def finish(name, col, height, depth, folder=None):
    """Gives the painting its average colour and saves it with its normal map."""
    col = centred(col).astype(np.float32).clip(0.02, 1)
    y = (col @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]
    col = y + (col - y) * 0.6                   # quieter colours than outdoors; the section's tint leads
    want = np.array(MEAN[name])
    for _ in range(6):
        k = want / linear(col).mean((0, 1))
        col = (col * k ** (1 / 2.3)).clip(0, 1).astype(np.float32)
    n = normal_map(blur(height.astype(np.float32), 2.0) * depth)
    if folder:
        save(os.path.join(TEX, folder, folder + "_albedo.png"), col)
        save(os.path.join(TEX, folder, folder + "_normal.png"), n if n.shape[0] <= 1024 else cv2.resize(n, (1024, 1024), interpolation=cv2.INTER_AREA))
        return
    n[..., 1] = 1 - n[..., 1]
    save(os.path.join(DEEP, name + ".jpg"), col)
    save(os.path.join(DEEP, name + "_n.jpg"), n)


# The crypt's palette (sRGB): plum to slate stone, pale where an edge is chipped, near-black violet in the joints.
SHADE = np.array([0.200, 0.180, 0.255], np.float32)
MIDDLE = np.array([0.470, 0.440, 0.520], np.float32)
PALE = np.array([0.800, 0.765, 0.800], np.float32)
JOINT = np.array([0.090, 0.080, 0.125], np.float32)


def ramp(v):
    """A value from 0 to 1 as stone: shade, middle, pale."""
    v = np.clip(v, 0, 1)[..., None]
    return np.where(v < 0.5, SHADE + (MIDDLE - SHADE) * v * 2, MIDDLE + (PALE - MIDDLE) * (v * 2 - 1))


def scuffs(n, count, long, seed, mask=None):
    """Short bent nicks, each a pale lip over a dark one: what a painter puts on a face to say "cut stone"."""
    r = np.random.default_rng(seed)
    up, down = np.zeros((n, n), np.uint8), np.zeros((n, n), np.uint8)
    for _ in range(count):
        p = r.random(2) * n
        if mask is not None and not mask[int(p[1]), int(p[0])]:
            continue
        a, w = r.uniform(-0.9, 0.9), long * r.uniform(0.35, 1.0)
        u = np.array([np.cos(a), np.sin(a)])
        q = np.array([p - u * w / 2, p + np.array([-u[1], u[0]]) * w * r.uniform(-0.25, 0.25), p + u * w / 2])
        t = max(1, int(round(w * r.uniform(0.04, 0.10))))
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                for m, off in ((up, 0), (down, -t)):
                    cv2.polylines(m, [np.round((q + (ox, oy + off)) * 16).astype(np.int32)], False, 255, t, cv2.LINE_AA, 4)
    return blur(up.astype(np.float32) / 255, 0.8), blur(down.astype(np.float32) / 255, 0.8)


def chunky(n, polys, seed, gap, bevel, spread=0.07, rim=0.34, joint=1.0, nicks=1.0, warm=0.0, tones=None):
    """Hand-cut blocks with fat rounded edges. Every stone has a pale, broken line where its edge has been
    knocked about, brightest along the top; its face falls from light to dark, and the joints are deep.
    The light is in the paint, so the stones read as solid even where no lamp reaches them."""
    r = np.random.default_rng(seed)
    ids = np.zeros((n, n), np.int32)
    for i, p in enumerate(polys):
        p = np.asarray(p, np.float32)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                cv2.fillPoly(ids, [np.round(p + (ox, oy)).astype(np.int32)], i + 1)
    # corners rounded off, and outlines that wander like a hand-drawn line
    soft = blur((ids > 0).astype(np.float32), gap * 0.6) + 0.20 * (noise(n, 26, seed + 1, 2) - 0.5)
    mask = (soft > 0.62).astype(np.uint8)
    d = edge_distance(mask)
    # bites out of the edge: flat facets that catch the light
    bite = smooth(0.62, 0.70, noise(n, 17, seed + 2, 2)) * smooth(bevel * 2.6, bevel * 0.7, d)
    k = len(polys) + 1
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    mid = np.array([[0, 0]] + [np.mean(p, 0) for p in polys], np.float32)
    size = np.array([[1e6, 1e6]] + [np.ptp(np.asarray(p), 0).clip(1) for p in polys], np.float32)
    ex = ((xx - mid[ids, 0] + n / 2) % n - n / 2) / size[ids, 0]
    ey = ((yy - mid[ids, 1] + n / 2) % n - n / 2) / size[ids, 1]
    tone, lean = r.normal(0, spread, k), r.normal(0, 1, (k, 2))
    if tones is not None:                                               # one for each stone, on top of its own
        tone[1:] += tones
    lump = noise(n, 7, seed + 3, 2) - 0.5
    v = 0.45 + tone[ids] - 0.15 * ey + 0.05 * lean[ids, 0] * ex + 0.22 * lump
    v -= 0.16 * smooth(bevel * 1.9, 0, d)                               # turns away toward the joint
    height = smooth(0, bevel, d) * (1 - 0.35 * bite) + (mask > 0) * (0.07 * (lean[ids, 0] * ex + lean[ids, 1] * ey) + 0.10 * lump)
    height = height.astype(np.float32)
    dx, dy = slope(blur(height, bevel * 0.2))
    lit = np.clip((0.35 * dx + dy) * bevel, -1, 1)
    skip = noise(n, 22, seed + 4, 2)                                    # the brush lifts here and there
    line = smooth(bevel * 0.10, bevel * 0.40, d) * smooth(bevel * 1.05, bevel * 0.55, d)
    line *= smooth(0.30, 0.58, skip) * (0.62 - 0.75 * ey).clip(0.22, 1.0)
    v = v + rim * line + 0.15 * np.clip(lit, 0, 1) - 0.16 * np.clip(-lit, 0, 1) + 0.13 * bite
    up, down = scuffs(n, int(nicks * n * n / 3600), bevel * 1.7, seed + 5, d > bevel * 1.3)
    v = v + 0.15 * up - 0.13 * down
    col = ramp(v)
    # each stone leans its own way between plum, slate and teal
    hue = np.array([(0.055, -0.012, 0.012), (-0.012, 0.004, 0.022), (-0.040, 0.018, 0.012), (0.034, 0.010, -0.024)], np.float32)
    mix = r.dirichlet((0.6, 0.9, 0.5, 0.35 + warm), k).astype(np.float32)
    drift = noise(n, 5, seed + 6, 2)[..., None] - 0.5
    col = col + (mix @ hue)[ids] * 0.9 + drift * [0.05, -0.01, -0.03]
    col = col * brushwork(n, int(n * n / 150), bevel * 3.2, bevel * 0.95, (noise(n, 5, seed + 7, 1) - 0.5) * 1.8, seed + 8, 0.34)
    m = blur(mask.astype(np.float32), 1.6)[..., None]
    groove = JOINT * (0.75 + 0.6 * noise(n, 14, seed + 9, 2)[..., None])
    col = (groove * joint + col * (1 - joint)) * (1 - m) + col * m
    return col.astype(np.float32), height


def painted(name, col, height, depth, mean, folder=None):
    """Saves a painting as it is, only its brightness set: mean is linear and grey, the colour stays the painter's."""
    big = blur(col, col.shape[0] / 7)
    col = col - (big - big.mean((0, 1))) * 0.6
    for _ in range(6):
        col = (col.clip(0, 1) * (mean / linear(col.clip(0, 1)).mean()) ** (1 / 2.3)).astype(np.float32)
    n = normal_map(blur(height.astype(np.float32), 2.0) * depth)
    if folder:
        save(os.path.join(TEX, folder, folder + "_albedo.png"), col)
        save(os.path.join(TEX, folder, folder + "_normal.png"), n if n.shape[0] <= 1024 else cv2.resize(n, (1024, 1024), interpolation=cv2.INTER_AREA))
        return
    n[..., 1] = 1 - n[..., 1]
    save(os.path.join(DEEP, name + ".jpg"), col)
    save(os.path.join(DEEP, name + "_n.jpg"), n)


def cracks(col, height, count, seed, reach):
    """Dark hairline breaks that wander across a stone and fork."""
    n = col.shape[0]
    r = np.random.default_rng(seed)
    m = np.zeros((n, n), np.uint8)
    for _ in range(count):
        todo = [(r.random(2) * n, r.uniform(0, 2 * np.pi), reach * r.uniform(0.4, 0.9), 2.4)]
        while todo:
            p, a, left, w = todo.pop()
            while left > 0:
                step = r.uniform(8, 20)
                q = p + step * np.array([np.cos(a), np.sin(a)])
                for ox in (-n, 0, n):
                    for oy in (-n, 0, n):
                        cv2.line(m, tuple(np.round((p + (ox, oy)) * 16).astype(int).tolist()), tuple(np.round((q + (ox, oy)) * 16).astype(int).tolist()), 255, max(1, int(round(w))), cv2.LINE_AA, 4)
                p = q; a += r.normal(0, 0.5); left -= step; w = max(1.0, w - 0.12)
                if r.random() < 0.14 and left > 30:
                    todo.append((p, a + r.choice([-1, 1]) * r.uniform(0.6, 1.1), left * 0.6, w * 0.8))
    k = blur(m.astype(np.float32) / 255, 0.9)
    lip = np.roll(k, 3, 0) * (1 - k)            # the lower lip of a crack catches the light
    return col * (1 - 0.45 * k[..., None]) + grey(0.10 * lip), height - 0.5 * k


def crypt_wall():
    """The Barrow: fat blocks in uneven courses, some of them split in two."""
    n = 2048
    polys = coursed(n, 7, 215, 24)
    col, h = chunky(n, polys, 211, 24, 30)
    col, h = cracks(col, h, 8, 212, 210)
    painted("crypt_wall", col, h, 11, 0.175, "crypt_wall")


def slabs(n, c, sizes, seed, g, wob):
    """Fills a c by c grid with slabs of mixed sizes (across, down), wrapping at the edges."""
    r = np.random.default_rng(seed)
    own = -np.ones((c, c), int)
    s = n / c
    polys = []
    for j in range(c):
        for i in range(c):
            if own[j, i] >= 0:
                continue
            for w, h in sorted(sizes, key=lambda _: r.random()) + [(1, 1)]:
                at = [((j + b) % c, (i + a) % c) for a in range(w) for b in range(h)]
                if all(own[q] < 0 for q in at):
                    break
            for q in at:
                own[q] = len(polys)
            x, y, X, Y = i * s + g, j * s + g, (i + w) * s - g, (j + h) * s - g
            p = np.array([[x, y], [(x + X) / 2, y], [X, y], [X, (y + Y) / 2], [X, Y], [(x + X) / 2, Y], [x, Y], [x, (y + Y) / 2]])
            polys.append(p + r.normal(0, wob, p.shape))
    return polys


def crypt_floor():
    """Worn flagstones, mostly square, some of them double and some with a corner gone."""
    n = 1024
    r = np.random.default_rng(221)
    polys = slabs(n, 6, [(1, 1), (1, 1), (1, 1), (2, 1), (1, 2), (2, 2)], 224, 6.0, 2.6)
    for q in polys:
        if r.random() < 0.3:
            k = r.integers(0, 4) * 2
            q[k] += (q.mean(0) - q[k]) * r.uniform(0.15, 0.35)
    col, h = chunky(n, polys, 222, 10, 10, 0.06, 0.30)
    col, h = cracks(col, h, 14, 223, 150)
    painted("crypt_floor", col, h, 3.5, 0.185, "crypt_floor")


def bricks2():
    """The Gaol: long low blocks, tightly laid."""
    n = 1024
    r = np.random.default_rng(231)
    ys = np.concatenate([[0], np.cumsum(r.uniform(0.85, 1.15, 7))]); ys = ys / ys[-1] * n
    polys = []
    g = 5.5
    for j in range(7):
        ws = r.uniform(0.7, 1.3, 3); ws = ws / ws.sum() * n
        x = r.uniform(0, n)
        for w in ws:
            q = np.array([[x + g, ys[j] + g], [x + w / 2, ys[j] + g], [x + w - g, ys[j] + g], [x + w - g, ys[j + 1] - g], [x + w / 2, ys[j + 1] - g], [x + g, ys[j + 1] - g]])
            polys.append(q + r.normal(0, 1.8, q.shape)); x += w
    col, h = chunky(n, polys, 232, 12, 16)
    col, h = cracks(col, h, 6, 233, 120)
    painted("bricks2", col, h, 7, 0.18)


def bricks4():
    """Fitted slabs of many sizes (the Gaol's and the Vault's paving, the Vault's walls)."""
    n = 1024
    polys = slabs(n, 8, [(3, 2), (2, 3), (2, 2), (2, 1), (1, 2), (3, 1)], 243, 6.0, 2.0)
    col, h = chunky(n, polys, 242, 11, 13, 0.07, 0.32)
    col, h = cracks(col, h, 7, 244, 130)
    painted("bricks4", col, h, 6, 0.18)


def dirt1():
    n = 1024
    v = 0.46 + (noise(n, 7, 251, 4) - 0.5) * 0.20
    col = grey(v, (noise(n, 6, 252, 2) - 0.5) * 1.2) * brushwork(n, 5200, 70, 20, 0.5, 253, 0.35, 0.8)
    r = np.random.default_rng(254)
    h = noise(n, 9, 255, 3) * 0.8
    col = blur(col.astype(np.float32), 1.4)
    for _ in range(150):                        # half-sunk pebbles: shade, body, lit top
        c = r.random(2) * n
        R = 4 + r.gamma(2.5, 2.6)
        a = np.sort(r.random(8) * 0.35 + np.arange(8)) / 8 * 2 * np.pi
        p = np.dstack([np.cos(a), np.sin(a) * r.uniform(0.7, 1)])[0] * (R * r.uniform(0.85, 1.1, 8))[:, None]
        val = r.uniform(0.50, 0.62)
        for off, k, tone in (((0.10, 0.28), 1.12, val - 0.24), ((0, 0), 1.0, val - 0.04), ((-0.08, -0.16), 0.66, val + 0.08)):
            m = np.zeros((n, n), np.uint8)
            q = c + p * k + np.array(off) * R
            for ox in (-n, 0, n):
                for oy in (-n, 0, n):
                    cv2.fillPoly(m, [np.round((q + (ox, oy)) * 16).astype(np.int32)], 255, cv2.LINE_AA, 4)
            x = np.where(m.any(0))[0]; y = np.where(m.any(1))[0]
            w = np.s_[y[0]:y[-1] + 1, x[0]:x[-1] + 1]
            k2 = (m[w] / 255.0)[..., None]
            col[w] = col[w] * (1 - k2) + grey(np.full(m[w].shape, tone, np.float32), 0.1) * k2
            h[w] += (m[w] / 255.0) * 0.25
    finish("dirt1", col, h, 5)


def mixed(n, few, many, seed, gap, bevel, value, warm, mortar, light, patches):
    """Big stones and small ones in drifts."""
    a, ha = stones(n, cells(n, many, seed, gap), seed + 1, gap, bevel, value, warm, mortar, light)
    b, hb = stones(n, cells(n, few, seed + 2, gap * 1.6), seed + 3, gap * 1.6, bevel * 1.3, value, warm, mortar, light * 0.85)
    m = smooth(0.50, 0.55, noise(n, patches, seed + 4, 2))
    return a * (1 - m[..., None]) + b * m[..., None], ha * (1 - m) + hb * m


def rocks2():
    """The Broken Deep's floor: broken rock trodden flat, large and small."""
    n = 1024
    col, h = chunky(n, cells(n, 7, 261, 11), 262, 11, 13, 0.08, 0.32)
    col, h = cracks(col, h, 6, 266, 120)
    painted("rocks2", col, h, 5, 0.18)


def ash():
    """Charred flakes among cinders."""
    col, h = mixed(1024, 8, 19, 271, 6, 12, 0.10, 0.25, 0.20, 0.18, 9)
    finish("ash", col, h, 6)


def rock(name, seed, tall, big, fine, split, depth):
    """A bare rock face cut in broad slanting planes, like the cliffs in a painted landscape."""
    n = 1024
    r = np.random.default_rng(seed)
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    wx = (noise(n, 5, seed + 1, 3) - 0.5) * 150
    wy = (noise(n, 5, seed + 2, 3) - 0.5) * 150
    height = np.zeros((n, n), np.float32)
    val = np.zeros((n, n), np.float32)
    for count, amp in ((big, 1.0), (fine, 0.42)):
        pts = r.random((count, 2)) * n
        best = np.full((n, n), 1e9, np.float32); second = best.copy(); own = np.zeros((n, n), np.int32)
        for i, p in enumerate(pts):
            ex = (xx + wx - p[0] + n / 2) % n - n / 2
            ey = ((yy + wy - p[1] + n / 2) % n - n / 2) / tall
            d = np.sqrt(ex * ex + ey * ey) + 0.35 * np.abs(ex + ey)
            near = d < best
            second = np.where(near, best, np.minimum(second, d))
            own = np.where(near, i, own); best = np.where(near, d, best)
        size = n / np.sqrt(count)
        t = r.normal(0, 1, (count, 2)); t[:, 1] -= 0.5
        ex = (xx + wx - pts[own, 0] + n / 2) % n - n / 2
        ey = (yy + wy - pts[own, 1] + n / 2) % n - n / 2
        plane = (t[own, 0] * ex + t[own, 1] * ey) / size
        edge = smooth(0, size * 0.16, second - best)
        height += amp * (0.45 * plane + 0.5 * edge)
        val += amp * (0.075 * -t[own, 1] + 0.04 * -t[own, 0] + 0.10 * (edge - 0.8) + r.normal(0, 0.03, count)[own])
    height = blur(height, 2.5)
    dx, dy = slope(height)
    lit = np.clip((0.4 * dx + dy) * 22, -1, 1)
    # planes that face up are pale, and where two meet the ridge is picked out in a broken line
    ridge = np.clip(blur(height, 3) - blur(height, 14), 0, None)
    ridge = smooth(0.25, 0.8, ridge / np.percentile(ridge, 98)) * smooth(0.35, 0.6, noise(n, 18, seed + 8, 2))
    val = 0.42 + blur(val, 1.6) * 1.25 + 0.15 * lit + 0.20 * ridge + (noise(n, 4, seed + 3, 2) - 0.5) * 0.12
    drift = noise(n, 5, seed + 4, 2)[..., None] - 0.5
    col = (ramp(val) + drift * np.array([0.09, -0.02, -0.05], np.float32)).astype(np.float32)
    col = col * brushwork(n, 9000, 80, 20, np.pi / 2 + (noise(n, 4, seed + 5, 1) - 0.5) * 1.8, seed + 6, 0.42)
    col, height = cracks(col, height, split, seed + 7, 260)
    painted(name, col, height, depth, 0.17)


def stone2():
    rock("stone2", 301, 1.7, 13, 60, 4, 9)


def stone4():
    rock("stone4", 321, 2.3, 18, 80, 7, 10)


# The Court is an ivory palace (Elisabeth's pick, 2026-12-29), so that it no longer looks like the Barrow: the two
# paintings below are recoloured afterwards, keeping their brushwork.
def _lum(a):
    return a @ np.array([0.3, 0.59, 0.11], np.float32)


def _recolour(a, rgb):
    """The same painted detail in another colour."""
    l = _lum(a)
    return np.array(rgb, np.float32) / 255 * (l / np.median(l))[..., None]


def _read(name):
    return cv2.imread(os.path.join(DEEP, name + ".jpg"))[..., ::-1].astype(np.float32) / 255


def _write(name, a):
    cv2.imwrite(os.path.join(DEEP, name + ".jpg"), (np.clip(a, 0, 1) * 255).round().astype(np.uint8)[..., ::-1],
                [cv2.IMWRITE_JPEG_QUALITY, 92])


def courtwall():
    """The Buried Court: big palace blocks of pale limestone."""
    n = 1024
    col, h = chunky(n, coursed(n, 5, 281, 11), 282, 11, 14, 0.06, 0.36, nicks=0.5, warm=0.4)
    painted("courtwall", col, h, 6, 0.19)
    a = _read("courtwall")
    _write("courtwall", np.where((_lum(a) < 0.18)[..., None], a * 0.9, _recolour(a, (166, 154, 132))))


def courtmarble():
    """The Court's floor: a checker of ivory and dark marble with old gold in the joints."""
    n = 1024
    polys = slabs(n, 4, [(1, 1)], 291, 5.0, 2.0)
    turn = [0.13 if (i + i // 4) % 2 else -0.13 for i in range(16)]
    col, h = chunky(n, polys, 292, 9, 11, 0.03, 0.30, nicks=0.5, warm=0.4, tones=turn)
    col, h = cracks(col, h, 5, 294, 140)
    painted("courtmarble", col, h, 3, 0.19)
    a = _read("courtmarble")
    joint = np.clip((0.22 - _lum(a)) / 0.08, 0, 1)[..., None]
    mid = np.median(_lum(a))
    for i in range(4):   # even out each flag first, so that the checker reads
        for j in range(4):
            flag = a[j * 256:(j + 1) * 256, i * 256:(i + 1) * 256]
            flag *= mid / np.median(_lum(flag))
    yy, xx = np.mgrid[0:1024, 0:1024]
    light = ((xx // 256 + yy // 256) % 2 == 1)[..., None]
    f = np.where(light, _recolour(a, (196, 186, 164)), _recolour(a, (78, 76, 74)))
    _write("courtmarble", f * (1 - joint) + np.array((176, 134, 58), np.float32) / 255 * 0.75 * joint)


ALL = [crypt_wall, crypt_floor, bricks2, bricks4, dirt1, rocks2, ash, stone2, stone4, courtwall, courtmarble]
if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]:
            f()
