"""The bosses' fine surface grain, one tile with a kind of surface in each channel:
red skin (wrinkles, pores), green bone and rock (cracks, pits), blue cloth (weave, wear), alpha metal (hammer marks, scratches).

    python paint_grain.py ../../assets/undead/boss_grain.png        (numpy, pillow)
"""
import sys
import numpy as np
from PIL import Image

N = 512
rng = np.random.default_rng(6)
Y, X = np.mgrid[0:N, 0:N] / N


def band(lo, hi, ax=1.0, ay=1.0):
    """Tiling noise with detail between lo and hi cycles a tile."""
    f = np.fft.fftfreq(N) * N
    r = np.hypot(f[None] * ax, f[:, None] * ay)
    g = np.exp(-((np.log(np.maximum(r, 1e-3)) - np.log((lo * hi) ** 0.5)) / (0.5 * np.log(hi / lo) + 0.2)) ** 2)
    a = np.fft.ifft2(np.fft.fft2(rng.standard_normal((N, N))) * g).real
    return a / a.std()


def cells(k, seed):
    """Distance to the nearest and second nearest of k scattered points, tiling."""
    p = np.random.default_rng(seed).random((k, 2))
    d1, d2 = np.full((N, N), 9.0), np.full((N, N), 9.0)
    for x, y in p:
        dx, dy = np.abs(X - x), np.abs(Y - y)
        d = np.hypot(np.minimum(dx, 1 - dx), np.minimum(dy, 1 - dy))
        d2 = np.where(d < d1, d1, np.minimum(d2, d)); d1 = np.minimum(d1, d)
    return d1, d2


sm = lambda a, b, x: (lambda t: t * t * (3 - 2 * t))(np.clip((x - a) / (b - a), 0, 1))
d1, d2 = cells(900, 1)
wr = 1 - np.abs(np.tanh(band(5, 14, 1.0, 0.45)))
skin = 0.55 + 0.09 * band(6, 30) - 0.3 * wr ** 4 - 0.22 * sm(0.007, 0.0, d2 - d1) + 0.05 * band(60, 140)
c1, c2 = cells(60, 2)
warp = np.roll(c2 - c1, 7, 0)
bone = 0.6 + 0.08 * band(5, 25) - 0.45 * sm(0.008, 0.0, warp) * sm(-0.3, 0.6, band(3, 6)) - 0.3 * sm(1.5, 2.6, band(25, 60)) + 0.07 * band(50, 140, 1, 0.35)
t = 2 * np.pi
weave = np.maximum(np.sin(X * 64 * t) * np.sign(np.sin(Y * 32 * t)), np.sin(Y * 64 * t) * np.sign(np.sin(X * 32 * t)))
cloth = 0.5 + 0.13 * weave + 0.1 * band(4, 18) + 0.05 * band(60, 150) - 0.35 * sm(1.8, 2.6, band(9, 24))
h1, h2 = cells(110, 3)
scr = np.maximum(sm(2.2, 3.4, band(40, 120, 1.0, 0.06)), sm(2.2, 3.4, band(40, 120, 0.06, 1.0)))
metal = 0.6 - 0.2 * np.clip(1 - h1 / 0.05, 0, 1) ** 2 + 0.05 * band(5, 20) - 0.28 * scr - 0.25 * sm(1.7, 2.7, band(20, 60))
img = np.stack([np.clip(c, 0.03, 1) for c in (skin, bone, cloth, metal)], -1)
Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(sys.argv[-1])
