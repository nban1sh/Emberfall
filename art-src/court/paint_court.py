"""Paints the Buried Court's wax: broad brushed planes with lit edges and no photo grain, held
round mid grey so the tables in scripts/crypt_builder.gd give the colour.

    python3 art-src/court/paint_court.py [OUTDIR]        (numpy, scipy, Pillow)

Writes <name>.jpg and <name>_n.jpg (green points down the picture) for:
    courtwax      wax that has run over the floor and set
It tiles. The Court's walls and floor are painted by art-src/crypt-paint/paint_crypt.py."""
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


def courtwax():
    """Wax that has run and set, layer over layer."""
    run = field(91, 200, (1.5, 0.6))
    edge = step(0.46, 0.52, field(92, 90, (1.4, 0.7))) * 0.6 + step(0.60, 0.64, field(93, 60)) * 0.4
    dints = step(0.68, 0.82, field(94, 22))
    t = 0.56 + 0.12 * (run - 0.5) + 0.10 * (edge - 0.4) - 0.06 * dints + 0.03 * brush(65)
    h = run * 6 + blur(edge, 3) * 5.0 - dints * 1.5
    save("courtwax", blur(t, 1.0), cool(0.04, 85), blur(h, 2.0), 0.5)


courtwax()
