"""Paints the outdoor ground textures from scratch (no photos): python3 art-src/ground/paint_ground.py
  assets/textures/meadow/meadow_albedo.png  short brushed grass, tiles
  assets/textures/dirt/dirt_albedo.png      trodden earth with a few sunk stones, tiles
  assets/textures/ground_noise.png          soft tiling noise (R broad, G medium, B wind)
The first two hold variation round mid grey, not colour: the ground shader (stylized.gd) multiplies
them by the painted meadow and path colours."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "assets", "textures")
N = 1024
SS = 2            # drawn at twice the size, then shrunk, for soft edges
rng = np.random.default_rng(1212)


def noise(size, cells, seed, octaves=3):
    """Tiling smooth noise, 0..1."""
    r = np.random.default_rng(seed)
    out = np.zeros((size, size), np.float32)
    amp = 1.0
    for o in range(octaves):
        c = cells * 2 ** o
        g = r.random((c, c), dtype=np.float32)
        t = np.arange(size) * c / size
        i = t.astype(int)
        f = (t - i).astype(np.float32)
        f = f * f * f * (f * (f * 6 - 15) + 10)
        a = g[i % c][:, i % c]; b = g[i % c][:, (i + 1) % c]
        d = g[(i + 1) % c][:, i % c]; e = g[(i + 1) % c][:, (i + 1) % c]
        fx = f[None, :]; fy = f[:, None]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (d * (1 - fx) + e * fx) * fy)
        amp *= 0.5
    out -= out.min()
    return out / out.max()


def wrapped(draw, pts, col, size):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    for ox in (-size, 0, size):
        if max(xs) + ox < 0 or min(xs) + ox > size: continue
        for oy in (-size, 0, size):
            if max(ys) + oy < 0 or min(ys) + oy > size: continue
            draw.polygon([(x + ox, y + oy) for x, y in pts], fill=col)


def centre(img, spread):
    """Mean to mid grey on every channel, spread set to a fixed amount, big blotches taken out
    (they would show as a repeating pattern from far off)."""
    a = np.asarray(img, np.float32) / 255
    small = Image.fromarray(np.tile((a * 255).astype(np.uint8)[::4, ::4], (3, 3, 1))).filter(ImageFilter.GaussianBlur(22))
    q = N // 4
    big = np.asarray(small.crop((q, q, 2 * q, 2 * q)).resize((N, N), Image.BICUBIC), np.float32) / 255
    a = a - big * 0.8
    a -= a.mean((0, 1))
    a *= spread / a.std()
    return Image.fromarray((np.clip(a + 0.5, 0, 1) * 255).astype(np.uint8))


def tint(v, warm):
    """Light strokes lean yellow, dark ones lean blue-green."""
    return tuple(int(np.clip(x, 0, 1) * 255) for x in (v + warm * 0.09, v + warm * 0.02, v - warm * 0.10))


def meadow():
    S = N * SS
    im = Image.new("RGB", (S, S), tint(0.36, -0.6))
    d = ImageDraw.Draw(im)
    flow = noise(256, 3, 5, 2) * 2 * np.pi * 1.5
    clump = noise(256, 14, 6, 2)
    count = 15000
    for k in range(count):
        t = k / count                      # later strokes lie on top and catch more light
        x, y = rng.random(2) * S
        gi, gj = int(y / S * 256), int(x / S * 256)
        ang = flow[gi, gj] + rng.normal(0, 0.55)
        ln = rng.uniform(34, 84) * SS / 1.4
        w = rng.uniform(3.4, 6.5) * SS / 1.4
        bend = rng.normal(0, 0.35)
        v = 0.36 + 0.24 * t + (clump[gi, gj] - 0.5) * 0.22 + rng.normal(0, 0.035)
        ux, uy = np.cos(ang), np.sin(ang)
        vx, vy = np.cos(ang + bend), np.sin(ang + bend)
        mx, my = x + ux * ln * 0.55, y + uy * ln * 0.55
        ex, ey = mx + vx * ln * 0.45, my + vy * ln * 0.45
        a = [(x - uy * w * .8, y + ux * w * .8), (mx - uy * w, my + ux * w), (ex, ey), (mx + uy * w, my - ux * w), (x + uy * w * .8, y - ux * w * .8)]
        wrapped(d, a, tint(v, (v - 0.45) * 3), S)
        b = [(mx - uy * w * .5, my + ux * w * .5), (ex, ey), (mx + uy * w * .6, my - ux * w * .6)]
        wrapped(d, b, tint(v + 0.05, (v - 0.40) * 3), S)
    im = im.resize((N, N), Image.LANCZOS).filter(ImageFilter.GaussianBlur(0.7))
    centre(im, 0.085).save(os.path.join(OUT, "meadow", "meadow_albedo.png"))


def dirt():
    S = N * SS
    base = 0.46 + (noise(N, 7, 11, 4) - 0.5) * 0.22
    im = Image.fromarray((np.stack([base + .01, base, base - .015], -1).clip(0, 1) * 255).astype(np.uint8)).resize((S, S), Image.BICUBIC)
    d = ImageDraw.Draw(im)
    for k in range(2600):                  # soft brushed scuffs
        x, y = rng.random(2) * S
        a = rng.normal(0.5, 0.7); ln = rng.uniform(20, 70) * SS; w = rng.uniform(3, 9) * SS
        j = base[int(y / SS) % N, int(x / SS) % N] + rng.normal(0, 0.035)
        ux, uy = np.cos(a), np.sin(a)
        wrapped(d, [(x, y), (x + ux * ln * .5 - uy * w, y + uy * ln * .5 + ux * w), (x + ux * ln, y + uy * ln), (x + ux * ln * .5 + uy * w, y + uy * ln * .5 - ux * w)], tint(j, (j - .46) * 1.5), S)
    im = im.filter(ImageFilter.GaussianBlur(3 * SS))
    d = ImageDraw.Draw(im)
    for k in range(120):                   # sunk stones: shade, body, lit top
        x, y = rng.random(2) * S
        r = rng.gamma(3.0, 3.2) * SS + 5 * SS
        n = 9
        an = np.sort(rng.random(n) * 0.35 + np.arange(n)) / n * 2 * np.pi
        rad = r * rng.uniform(0.82, 1.08, n)
        sq = rng.uniform(0.7, 1.0)
        def blob(s, ox, oy):
            return [(x + ox * r + np.cos(q) * R * s, y + oy * r + np.sin(q) * R * s * sq) for q, R in zip(an, rad)]
        v = rng.uniform(0.48, 0.55)
        wrapped(d, blob(1.12, .08, .12), tint(0.38, 0.2), S)
        wrapped(d, blob(1.0, 0, 0), tint(v - .05, -0.1), S)
        wrapped(d, blob(0.72, -.1, -.13), tint(v + .05, 0.1), S)
    im = im.resize((N, N), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1.1))
    centre(im, 0.07).save(os.path.join(OUT, "dirt", "dirt_albedo.png"))


meadow()
dirt()
n = np.stack([noise(256, 5, 21, 3), noise(256, 9, 22, 3), noise(256, 4, 23, 2)], -1)
big = Image.fromarray(np.tile((n * 255).astype(np.uint8), (3, 3, 1))).filter(ImageFilter.GaussianBlur(4))
big.crop((256, 256, 512, 512)).save(os.path.join(OUT, "ground_noise.png"))
