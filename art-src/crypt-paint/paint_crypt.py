"""Paints the crypt's stone, rock, earth and ash:
    python3 art-src/crypt-paint/paint_crypt.py [name ...]     (needs numpy and opencv-python-headless)

  assets/textures/crypt_wall, crypt_floor   the Barrow's masonry and flagstones
  assets/crypt/textures/<name>.jpg, _n.jpg  the rest; which section uses what is in FLOORS and WALLS
                                            in scripts/crypt_builder.gd

Brushes and style are those of the keep (art-src/keep/paint_keep.py). Each texture keeps the average
colour of the photograph it replaced (MEAN, linear), so the tints in crypt_builder.gd still hold: a new
texture can pick any mean. The crypt's shaders read a stone's height off its brightness, so joints must be
clearly darker than the stones, or clearly lighter where the row says "light_joints" (bricks4).
The _n.jpg normal maps have green pointing down the picture; crypt_wall and crypt_floor have it up."""
import os
import sys
import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "keep"))
from paint_keep import blur, brushwork, cells, centred, coursed, grey, noise, normal_map, save, slope, smooth, stones, strokes  # noqa: E402

TEX = os.path.join(HERE, "..", "..", "assets", "textures")
DEEP = os.path.join(HERE, "..", "..", "assets", "crypt", "textures")
MEAN = {
    "bricks2": (0.303, 0.298, 0.298),
    "bricks4": (0.27, 0.272, 0.253),
    "dirt1": (0.28, 0.273, 0.249),
    "rocks2": (0.253, 0.251, 0.246),
    "ash": (0.073, 0.104, 0.123),
    "stone2": (0.258, 0.254, 0.239),
    "stone4": (0.304, 0.276, 0.235),
    "crypt_wall": (0.078, 0.057, 0.032),
    "crypt_floor": (0.299, 0.28, 0.255),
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
    n = 2048
    polys = coursed(n, 9, 211, 20)
    col, h = stones(n, polys, 211, 20, 40, 0.06, 0.4, 0.30, 0.15)
    col, h = cracks(col, h, 9, 212, 190)
    finish("crypt_wall", col, h, 9, "crypt_wall")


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
    polys = slabs(n, 6, [(1, 1), (1, 1), (1, 1), (2, 1), (1, 2), (2, 2)], 224, 4.0, 2.2)
    for q in polys:
        if r.random() < 0.3:
            k = r.integers(0, 4) * 2
            q[k] += (q.mean(0) - q[k]) * r.uniform(0.15, 0.35)
    col, h = stones(n, polys, 222, 8, 11, 0.05, 0.3, 0.27, 0.075)
    col, h = cracks(col, h, 22, 223, 170)
    finish("crypt_floor", col, h, 3, "crypt_floor")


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
    col, h = stones(n, polys, 232, 11, 20, 0.06, 0.45, 0.27, 0.15)
    col, h = cracks(col, h, 7, 233, 120)
    finish("bricks2", col, h, 7)


def bricks4():
    """Fitted slabs of many sizes with pale joints (the Gaol's and the Vault's paving, the Vault's walls)."""
    n = 1024
    polys = slabs(n, 8, [(3, 2), (2, 3), (2, 2), (2, 1), (1, 2), (3, 1)], 243, 5.0, 1.5)
    col, h = stones(n, polys, 242, 10, 18, 0.05, 0.35, 0.86, 0.10)
    finish("bricks4", col, h, 6)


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
    col, h = mixed(1024, 6, 13, 261, 8, 16, 0.06, 0.35, 0.24, 0.12, 6)
    col, h = cracks(col, h, 8, 266, 120)
    finish("rocks2", col, h, 5)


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
    val = 0.48 + blur(val, 1.6) + 0.11 * lit + (noise(n, 4, seed + 3, 2) - 0.5) * 0.10
    col = grey(val, (noise(n, 5, seed + 4, 2) - 0.5) * 1.6)
    col = col * brushwork(n, 9000, 80, 20, np.pi / 2 + (noise(n, 4, seed + 5, 1) - 0.5) * 1.8, seed + 6, 0.42)
    col, height = cracks(col, height, split, seed + 7, 260)
    finish(name, col, height, depth)


def stone2():
    rock("stone2", 301, 1.7, 13, 60, 4, 9)


def stone4():
    rock("stone4", 321, 2.3, 18, 80, 7, 10)


ALL = [crypt_wall, crypt_floor, bricks2, bricks4, dirt1, rocks2, ash, stone2, stone4]
if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]:
            f()
