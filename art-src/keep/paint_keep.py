"""Paints the stone, wood, plaster and roof textures of Fort Aldmere and the other outdoor buildings:
    python3 art-src/keep/paint_keep.py [name ...]        (needs numpy and opencv-python-headless)

Painted from scratch, tiling:
  assets/textures/keep_wall/    dressed stone for the fort's walls (albedo and normal), 4 m
  assets/textures/painted/      planks, shingles, cobbles, plaster for paint() in stylized.gd, straw for hay.gd
These hold variation round mid grey, not colour: the material or the vertex colour supplies that.

Painted over, from the originals (Quaternius, CC0), which are read out of the repository's history:
  assets/buildings/village/T_*  the village kit's textures. The layout must stay as it is, because
                                the kit's models are mapped onto it. The originals' normal maps (all but
                                the roof tiles') were made for DirectX, so Godot lit every stone from
                                below; they are turned over here.

The style, for anything new that should match: broad flat brush strokes, no grain or grit; shapes that
read from 20 m; a lit upper edge and a cool shaded lower one; quiet normal maps."""
import os
import subprocess
import sys
import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ASSETS = os.path.join(HERE, "..", "..", "assets")
TEX = os.path.join(ASSETS, "textures")
KIT = os.path.join(ASSETS, "buildings", "village")
KIT_FROM = "38c62df"           # the last commit with the kit's own textures


# ---------------- brushes and helpers ----------------
def noise(size, cells, seed, octaves=3):
    """Tiling smooth noise, 0..1. cells is a count or (across, down)."""
    r = np.random.default_rng(seed)
    cx, cy = cells if isinstance(cells, tuple) else (cells, cells)
    out = np.zeros((size, size), np.float32)
    for o in range(octaves):
        g = r.random((cy * 2 ** o, cx * 2 ** o), dtype=np.float32)
        pad = np.pad(g, 2, mode="wrap")
        t = np.arange(size, dtype=np.float32)
        mx = np.tile(t * g.shape[1] / size + 2, (size, 1))
        my = np.tile((t * g.shape[0] / size + 2)[:, None], (1, size))
        out += 0.5 ** o * cv2.remap(pad, mx, my, cv2.INTER_CUBIC)
    out -= out.min()
    return out / out.max()


def blur(a, s):
    """Gaussian blur that wraps round the edges."""
    if s > 24:                             # a wide blur looks the same done small
        n = a.shape[0]
        return cv2.resize(blur(cv2.resize(a, (n // 8, n // 8), interpolation=cv2.INTER_AREA), s / 8), (n, n), interpolation=cv2.INTER_CUBIC)
    p = int(s * 3) + 1
    b = cv2.copyMakeBorder(a, p, p, p, p, cv2.BORDER_WRAP)
    return cv2.GaussianBlur(b, (0, 0), s)[p:-p, p:-p]


def median(a, k):
    b = cv2.copyMakeBorder(a, k, k, k, k, cv2.BORDER_WRAP)
    return cv2.medianBlur(b, k)[k:-k, k:-k]


def strokes(guide, count, length, width, angle, seed, wobble=0.25, jitter=0.03, base=None):
    """Lays brush strokes over `guide` (float RGB 0..1), each the colour found under its middle.
    angle is one number or a field the size of the guide, in radians."""
    r = np.random.default_rng(seed)
    n = guide.shape[0]
    im = ((guide if base is None else base) * 255).clip(0, 255).astype(np.uint8).copy()
    xs = r.random(count) * n
    ys = r.random(count) * n
    for k in range(count):
        x, y = xs[k], ys[k]
        c = guide[int(y), int(x)] * (1.0 + r.normal(0, jitter))
        a = (angle if np.isscalar(angle) else angle[int(y), int(x)]) + r.normal(0, wobble)
        ln = length * r.uniform(0.6, 1.3) / 2
        w = width * r.uniform(0.6, 1.3) / 2
        u = np.array([np.cos(a), np.sin(a)])
        v = np.array([-u[1], u[0]])
        bend = r.normal(0, 0.12) * ln
        p = np.array([-u * ln - v * w * .4, -u * ln * .5 - v * w + v * bend, u * ln * .6 - v * w * .9 + v * bend, u * ln,
                      u * ln * .5 + v * w * .8 + v * bend, -u * ln * .6 + v * w + v * bend]) + (x, y)
        lo, hi = p.min(0), p.max(0)
        col = tuple(float(q) for q in (c * 255).clip(0, 255))
        for ox in ([0] + ([n] if lo[0] < 0 else []) + ([-n] if hi[0] > n else [])):
            for oy in ([0] + ([n] if lo[1] < 0 else []) + ([-n] if hi[1] > n else [])):
                cv2.fillConvexPoly(im, np.round((p + (ox, oy)) * 16).astype(np.int32), col, cv2.LINE_AA, 4)
    return im.astype(np.float32) / 255


def edge_distance(mask):
    """Pixels to the nearest gap, wrapping."""
    n = mask.shape[0]
    p = 160
    b = cv2.copyMakeBorder(mask, p, p, p, p, cv2.BORDER_WRAP)
    return cv2.distanceTransform(b, cv2.DIST_L2, 5)[p:p + n, p:p + n]


def slope(h):
    """Rise of a height field to the right and downward, wrapping."""
    return (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2


def normal_map(h):
    dx, dy = slope(h)
    n = np.dstack([-dx, dy, np.ones_like(h)])
    return n / np.linalg.norm(n, axis=2, keepdims=True) * 0.5 + 0.5


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def grey(v, warm=0.0):
    """A value as RGB, leaning warm (above 0) or cool (below)."""
    v = np.asarray(v, np.float32)
    return np.dstack([v + warm * 0.05, v + warm * 0.01, v - warm * 0.06]) if v.ndim else np.array([v + warm * .05, v + warm * .01, v - warm * .06])


def centred(a, mean=0.5):
    """Mean to mid grey, broad blotches mostly out: they'd show as a repeating pattern from far off."""
    big = blur(a, a.shape[0] / 7)
    a = a - (big - big.mean((0, 1))) * 0.7
    return a - a.mean((0, 1)) + mean


def save(path, rgb, alpha=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    a = (rgb * 255 + 0.5).clip(0, 255).astype(np.uint8)[..., ::-1]
    if alpha is not None:
        a = np.dstack([a, alpha])
    cv2.imwrite(path, a)
    print("painted", os.path.relpath(path, os.path.join(HERE, "..", "..")))


def load(name):
    f = subprocess.run(["git", "-C", HERE, "show", KIT_FROM + ":assets/buildings/village/" + name + ".png"], capture_output=True, check=True).stdout
    a = cv2.imdecode(np.frombuffer(f, np.uint8), cv2.IMREAD_UNCHANGED)
    alpha = a[..., 3] if a.shape[2] == 4 else None
    return a[..., :3][..., ::-1].copy(), alpha


def brushwork(n, count, length, width, angle, seed, amount, wobble=0.25):
    """Brush strokes as a factor round 1 to multiply a surface by. Laid over a flat colour this way,
    the paint is lively inside a stone or tile while its outline stays clean."""
    drift = noise(n, 12, seed + 50, 2) - 0.5
    g = strokes(grey(0.5 + drift * 0.30, drift * 1.6).astype(np.float32), count, length, width, angle, seed, wobble, 0.10)
    return 1 + (blur(g, 1.2) - 0.5) * 2 * amount


# ---------------- painted from scratch ----------------
def stones(n, polys, seed, gap, bevel, value=0.06, warm=0.4, mortar=0.27, light=0.20):
    """Colour and height of a wall or pavement whose stones are the given polygons (lists of points)."""
    r = np.random.default_rng(seed)
    ids = np.zeros((n, n), np.int32)
    for i, p in enumerate(polys):
        p = np.asarray(p, np.float32)
        for ox in (-n, 0, n):
            for oy in (-n, 0, n):
                cv2.fillPoly(ids, [np.round(p + (ox, oy)).astype(np.int32)], i + 1)
    mask = (ids > 0).astype(np.uint8)
    # Round the corners off, as if by hand.
    soft = blur(mask.astype(np.float32), gap * 0.45)
    mask = (soft > 0.62).astype(np.uint8)
    d = edge_distance(mask)
    k = len(polys) + 1
    val = r.normal(0.52, value, k).clip(0.34, 0.72)
    wm = r.normal(0.1, warm, k).clip(-0.9, 0.9)
    tilt = r.normal(0, 1, (k, 2))
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    cxs = np.array([[0, 0]] + [np.mean(p, 0) for p in polys])
    ex = (xx - cxs[ids, 0] + n / 2) % n - n / 2
    ey = (yy - cxs[ids, 1] + n / 2) % n - n / 2
    size = np.array([1e6] + [max(np.ptp(np.asarray(p), 0).max(), 1.0) for p in polys])[ids]
    # A stone's colour reaches a little past its edge, so the soft outline has no seam.
    lump = noise(n, 9, seed + 1, 2) - 0.5
    face = val[ids] - 0.10 * ey / size + 0.05 * tilt[ids, 0] * ex / size + 0.14 * lump
    guide = grey(face, wm[ids] + 0.8 * lump) * brushwork(n, int(n * n / 110), gap * 6, gap * 1.8, (noise(n, 5, seed + 3, 1) - 0.5) * 1.6, seed + 4, 0.42)
    height = smooth(0, bevel, d) + (0.10 * (tilt[ids, 0] * ex + tilt[ids, 1] * ey) / size + 0.12 * lump) * (mask > 0)
    # Light catches the upper edges; the lower ones turn away into cool shade.
    dx, dy = slope(blur(height.astype(np.float32), bevel * 0.22))
    lit = (0.35 * dx + dy) * bevel
    lit *= 0.55 + 0.9 * noise(n, 24, seed + 2, 2)      # the brush skips here and there
    guide = guide + grey(light * np.clip(lit, 0, 1), 0.0) * [1.05, 1.0, 0.85] + grey(light * 0.75 * np.clip(lit, -1, 0)) * [1.05, 1.0, 0.8]
    joint = strokes(grey(mortar + 0.09 * noise(n, 16, seed + 5, 2), 0.3).astype(np.float32), int(n * n / 700), gap * 5, gap * 2, 0.0, seed + 6, 1.5)
    # The joints fade in and out, as a painter would only draw some of them.
    m = blur(mask.astype(np.float32), 2.2)
    m = (1 - (1 - m) * (0.45 + 0.55 * smooth(0.3, 0.6, noise(n, 11, seed + 7, 2))))[..., None]
    return joint * (1 - m) + guide * m, height


def coursed(n, rows, seed, gap):
    """Blocks laid in uneven courses, broken by the odd stone two courses high."""
    r = np.random.default_rng(seed)
    hs = r.uniform(0.7, 1.35, rows)
    ys = np.concatenate([[0], np.cumsum(hs / hs.sum())]) * n
    polys = []
    g = gap / 2
    for j in range(rows):
        h = ys[j + 1] - ys[j]
        ws = []
        while sum(ws) < n - h * 0.9:
            ws.append(h * r.uniform(0.8, 2.7))
        ws = np.array(ws) / sum(ws) * n
        x = r.uniform(0, n)
        for w in ws:
            q = np.array([[x + g, ys[j] + g], [x + w / 2, ys[j] + g], [x + w - g, ys[j] + g], [x + w - g, ys[j + 1] - g],
                          [x + w / 2, ys[j + 1] - g], [x + g, ys[j + 1] - g]])
            polys.append(q + r.normal(0, gap * 0.2, q.shape))
            x += w
    return polys


def cells(n, across, seed, gap):
    """Rounded cobbles: the cells round jittered points, drawn in from their neighbours."""
    r = np.random.default_rng(seed)
    s = n / across
    pts = np.array([((i + 0.5 * (j % 2) + r.uniform(.12, .88)) * s % n, (j + r.uniform(.15, .85)) * s) for j in range(across) for i in range(across)])
    for _ in range(1):                     # even them out a little
        yy, xx = np.mgrid[0:n:8, 0:n:8]
        ddx = np.abs(xx[..., None] - pts[:, 0]); ddx = np.minimum(ddx, n - ddx)
        ddy = np.abs(yy[..., None] - pts[:, 1]); ddy = np.minimum(ddy, n - ddy)
        own = np.argmin(ddx ** 2 + ddy ** 2, -1)
        for i in range(len(pts)):
            m = own == i
            ox = (xx[m] - pts[i, 0] + n / 2) % n - n / 2
            oy = (yy[m] - pts[i, 1] + n / 2) % n - n / 2
            pts[i] = (pts[i] + 0.6 * np.array([ox.mean(), oy.mean()])) % n
    tiled = np.concatenate([pts + (ox, oy) for oy in (-n, 0, n) for ox in (-n, 0, n)]).astype(np.float32)
    keep = np.all((tiled > -n / 2) & (tiled < 1.5 * n), 1)
    sub = cv2.Subdiv2D((-n, -n, 3 * n, 3 * n))
    for p in tiled[keep]:
        sub.insert((float(p[0]), float(p[1])))
    facets, centres = sub.getVoronoiFacetList([])
    polys = []
    for f, c in zip(facets, centres):
        if 0 <= c[0] < n and 0 <= c[1] < n:
            v = f - c
            polys.append(c + v * (1 - gap * 0.62 / np.linalg.norm(v, axis=1, keepdims=True).clip(gap)))
    return polys


def keep_wall():
    n = 2048
    col, h = stones(n, coursed(n, 8, 41, 17), 41, 17, 38, 0.05, 0.45, 0.375, 0.115)
    save(os.path.join(TEX, "keep_wall", "keep_wall_albedo.png"), centred(col))
    save(os.path.join(TEX, "keep_wall", "keep_wall_normal.png"), normal_map(cv2.resize(blur(h.astype(np.float32), 3.0), (1024, 1024), interpolation=cv2.INTER_AREA) * 3))


def cobbles():
    n = 1024
    col, _ = stones(n, cells(n, 11, 52, 11), 52, 11, 20, 0.045, 0.35, 0.31, 0.16)
    save(os.path.join(TEX, "painted", "cobbles.png"), centred(col))


def planks():
    """Eight boards standing side by side, each broken once by a butt joint."""
    n = 1024
    r = np.random.default_rng(63)
    w = n // 8
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    bi = (xx // w).astype(int)
    cut = r.uniform(0, n, 8)
    val = r.normal(0.52, 0.055, 16); wm = r.normal(0, 0.35, 16)
    half = (((yy - cut[bi]) % n) > n / 2).astype(int) + bi * 2
    fx = (xx % w) / w
    grain = noise(n, (40, 2), 64, 2)
    v = val[half] + (grain - 0.5) * 0.15 + 0.03 * (0.5 - fx)
    paint = grey(v, wm[half] + (grain - 0.5)) * brushwork(n, 9000, 170, 8, np.pi / 2, 65, 0.4, 0.015)
    end = np.minimum((yy - cut[bi]) % n, (cut[bi] - yy) % n)
    end = np.minimum(end, np.minimum((yy - cut[bi] - n / 2) % n, (cut[bi] + n / 2 - yy) % n))
    wob = (noise(n, (8, 9), 66, 2) - 0.5) * 5
    side = np.minimum(fx, 1 - fx) * w + wob
    paint += grey(0.10 * (1 - smooth(3, 13, fx * w + wob)) * smooth(1, 4, side))
    gap = (1 - smooth(2.0, 5.5, side)) + (1 - smooth(1.5, 4.5, end)) * 0.8
    paint = paint * (1 - 0.55 * np.clip(gap, 0, 1))[..., None]
    save(os.path.join(TEX, "painted", "planks.png"), centred(blur(paint.astype(np.float32), 0.7)))


def shingles():
    """Twelve rows of eight split shingles, lighter toward the lower edge that catches the sun."""
    n = 1024
    r = np.random.default_rng(74)
    col = np.full((n, n, 3), 0.25, np.float32)
    rh = n / 12; w = n / 8
    yy, xx = np.mgrid[0:n, 0:n].astype(np.float32)
    streak = noise(n, (48, 5), 75, 2)
    for j in range(11, -2, -1):            # lower rows first, each row overlaps the one below
        for i in range(8):
            v = r.normal(0.50, 0.05); wm = r.normal(0, 0.35)
            x0 = (i + 0.5 * (j % 2)) * w + r.uniform(-4, 4)
            drop = r.uniform(-7, 9)
            y0 = j * rh; y1 = y0 + rh + drop
            for ox in (-n, 0, n):
                m = np.zeros((n, n), np.uint8); sh = np.zeros((n, n), np.uint8)
                p = np.array([[x0 + ox + 3, y0 - 6], [x0 + ox + w - 3, y0 - 6], [x0 + ox + w - 2, y1 - 9], [x0 + ox + w - 13, y1], [x0 + ox + 12, y1], [x0 + ox + 2, y1 - 9]])
                if p[:, 0].max() < 0 or p[:, 0].min() > n: continue
                cv2.fillPoly(m, [np.round(p * 16).astype(np.int32)], 255, cv2.LINE_AA, 4)
                cv2.fillPoly(sh, [np.round((p + (3, 9)) * 16).astype(np.int32)], 255, cv2.LINE_AA, 4)
                a = (cv2.GaussianBlur(sh, (0, 0), 4) / 255.0 * 0.45)[..., None]
                col = col * (1 - a) + col * 0.4 * a
                t = (yy - y0) / rh
                f = v - 0.07 + 0.13 * t + (streak - 0.5) * 0.12 + 0.10 * smooth(y1 - 9, y1 - 2, yy)
                a = (m / 255.0)[..., None]
                col = col * (1 - a) + grey(f, wm + (streak - .5)) * a
    # The top row's lower half is hidden behind nothing: wrap the last row's overhang round to it.
    paint = col * brushwork(n, 12000, 50, 9, np.pi / 2, 76, 0.4, 0.08)
    save(os.path.join(TEX, "painted", "shingles.png"), centred(paint.astype(np.float32)))


def plaster():
    n = 1024
    v = 0.5 + (noise(n, 4, 85, 3) - 0.5) * 0.10
    g = grey(v, (noise(n, 5, 86, 2) - 0.5) * 0.9) * brushwork(n, 3000, 150, 40, noise(n, 3, 87, 1) * 6.3, 88, 0.22, 0.5)
    save(os.path.join(TEX, "painted", "plaster.png"), centred(blur(g.astype(np.float32), 2.5)))


def straw():
    """Hay for scripts/hay.gd: long stalks lying along the texture, dark where they part, 1 m."""
    n = 1024
    bed = grey(0.36 + (noise(n, 10, 91, 3) - 0.5) * 0.22, 0.3).astype(np.float32)
    im = strokes(bed, 1500, 260, 26, 0.0, 92, 0.10, 0.20)
    r = np.random.default_rng(93)
    for count, length, width, lift, wob in [(2200, 230, 15, 0.12, 0.10), (1500, 190, 11, 0.24, 0.13), (420, 150, 8, 0.36, 0.22)]:
        tone = 0.38 + lift + (noise(n, 24, int(r.integers(1000)), 2) - 0.5) * 0.30
        im = strokes(grey(tone, 0.5).astype(np.float32), count, length, width, 0.0, int(r.integers(1000)), wob, 0.10, im)
    save(os.path.join(TEX, "painted", "straw.png"), centred(blur(im.astype(np.float32), 1.0)))


# ---------------- the village kit, painted over ----------------
def light_from(nrm, k):
    """Sun from above and a little to the left, read off a normal map: about -1 to 1."""
    n = nrm.astype(np.float32) / 127.5 - 1
    return np.clip(n[..., 1] * 0.85 - n[..., 0] * 0.35, -1, 1) * k


def over(name, flat, ln, wd, ang, seed, light, tone, nrm_med=9, nrm_soft=0.6, count=16000, wobble=0.25, amount=0.45, turn=True):
    """Repaints one kit texture: details finer than `flat` pixels go, `tone` sets the colours, then
    brushwork, then light from the texture's own relief."""
    src, alpha = load(name + "_BaseColor")
    nrm, _ = load(name + "_Normal")
    n = src.shape[0]
    if turn:
        nrm[..., 1] = 255 - nrm[..., 1]
    nm = median(nrm, nrm_med)
    g = tone(blur(median(src, flat).astype(np.float32) / 255, 1.5))
    p = g * brushwork(n, count, ln, wd, ang, seed, amount, wobble)
    p = p * (1 + blur(light_from(nm, light), 2.5) * (0.6 + 0.8 * noise(n, 24, seed + 9, 2)))[..., None]
    save(os.path.join(KIT, name + "_BaseColor.png"), p, alpha)
    f = blur(nm.astype(np.float32) / 255, 2.0) * 2 - 1
    f[..., :2] *= nrm_soft
    f /= np.linalg.norm(f, axis=2, keepdims=True)
    save(os.path.join(KIT, name + "_Normal.png"), f * 0.5 + 0.5)


def lum(a):
    return (a @ np.array([0.3, 0.59, 0.11], np.float32))[..., None]


def tone(sat=1.0, gain=1.0, tint=(1, 1, 1), contrast=1.0):
    def f(a):
        y = lum(a); m = y.mean()
        return ((y + (a - y) * sat - m) * contrast + m) * gain * np.array(tint, np.float32)
    return f


def patches(a, seed, amount):
    """Broad drifts of warmer and cooler colour, so a big surface isn't one flat tone."""
    d = (noise(a.shape[0], 5, seed, 2) - 0.5)[..., None] * amount
    return a * (1 + d * np.array([1.3, 1.0, 0.5], np.float32))


def brick():
    over("T_Brick", 25, 90, 24, 0.0, 101, 0.40, lambda a: patches(tone(1.05, 1.22, (1.03, 1.0, 0.95), 1.05)(a), 1, 0.25))


def rock_trim():
    over("T_RockTrim", 19, 80, 20, 0.0, 102, 0.36, tone(1.05, 1.18, (1.03, 1.0, 0.95), 1.05))


def uneven_brick():
    over("T_UnevenBrick", 27, 95, 26, noise(2048, 6, 9, 1) * 3 - 1.5, 103, 0.45, lambda a: patches(tone(0.95, 1.24, (1.03, 1.0, 0.96), 1.05)(a), 2, 0.25))


def kit_plaster():
    over("T_Plaster", 61, 240, 64, noise(2048, 4, 8, 1) * 6.3, 104, 0.08, lambda a: patches(tone(1.0, 1.26, (1.05, 1.0, 0.90), 0.6)(a), 3, 0.18), 9, 0.4, 5000, 0.5, 0.11)


def round_tiles():
    def t(a):
        # The bright green tufts become a dull moss that sits in the shade under each lip.
        green = smooth(-0.22, -0.02, a[..., 1] - a[..., 0])[..., None]
        clay = tone(0.88, 1.14, (1.0, 1.03, 1.03), 0.9)(a)
        a = clay * (1 - green) + np.array([0.34, 0.33, 0.19], np.float32) * green
        # Each tile was fired a little differently.
        n = a.shape[0]
        yy, xx = np.mgrid[0:n, 0:n]
        k = (xx * 6 // n) + 6 * (((yy + 0.48 * n / 4) // (n / 4)).astype(int) % 4)
        v = np.random.default_rng(5).normal(1.0, 0.075, 24)[k]
        return patches(a * blur(v.astype(np.float32), 5)[..., None], 4, 0.22)
    over("T_RoundTiles", 31, 110, 24, np.pi / 2, 105, 0.22, t, 61, 0.8, 12000, 0.12, 0.40, False)


def wood_trim():
    """Long streaks along the grain on the two boards; the beam ends and metal strips under them are
    painted over like the rest."""
    name = "T_WoodTrim"
    over(name, 13, 60, 14, 0.0, 106, 0.25, tone(0.92, 1.15, (1.0, 1.0, 1.0), 1.0), 9, 0.5)
    path = os.path.join(KIT, name + "_BaseColor.png")
    p = cv2.imread(path)[..., ::-1].astype(np.float32) / 255
    src, _ = load(name + "_BaseColor")
    n = src.shape[0]
    mean = tone(0.90, 1.22, (1.0, 1.0, 1.0), 1.0)(cv2.blur(src, (401, 25)).astype(np.float32) / 255)
    broad = noise(n, (3, 60), 12, 2)[..., None] - 0.5
    fine = smooth(0.55, 0.75, noise(n, (5, 170), 13, 1))[..., None]
    work = brushwork(n, 9000, 520, 9, 0.0, 107, 0.45, 0.008)
    long = mean * (1 + broad * 0.42) * (1 - 0.16 * fine) * work
    mid, end = int(n * 0.309), int(n * 0.619)      # where the light board and the dark one stop
    p[14:mid - 6] = long[14:mid - 6]
    p[mid + 6:end - 8] = long[mid + 6:end - 8]
    p[:14] = long[14:28]
    p[mid - 6:mid] = long[mid - 6:mid] * 0.8
    p[mid:mid + 6] = long[mid + 12:mid + 18] * 0.9
    save(path, p)


ALL = [keep_wall, cobbles, planks, shingles, plaster, straw, brick, rock_trim, uneven_brick, kit_plaster, round_tiles, wood_trim]
if __name__ == "__main__":
    for f in ALL:
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]:
            f()
