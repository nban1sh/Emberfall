"""Paints the surfaces of the crypt's props:
    python3 art-src/crypt-decor/paint_decor.py           (needs numpy and opencv-python-headless)

Writes assets/crypt/decor/crypt_decor_paint.png: seven squares one above the other, loaded by Godot as a
texture array. shapes.py KINDS names them in the same order, and maps every piece of a model onto one.
Each is variation round mid grey; the models' vertex colours give the colour. Grain and scratches run
up and down the picture, which is along the length of the piece. Style and brushes: art-src/keep."""
import os
import sys
import cv2
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "keep"))
from paint_keep import blur, brushwork, centred, grey, noise, save, slope, smooth, strokes  # noqa: E402

N = 512
UP = np.pi / 2


def lit(h, k):
    """Light on a height field from above and a little to the left."""
    dx, dy = slope(blur(h.astype(np.float32), 1.2))
    return grey((0.5 * dx + dy) * k)


def dents(count, lo, hi, seed, long=1.0):
    """Shallow chips and hollows, 0 to 1 deep."""
    r = np.random.default_rng(seed)
    out = np.zeros((N, N), np.float32)
    for _ in range(count):
        x, y, s, a = r.uniform(0, N), r.uniform(0, N), r.uniform(lo, hi), r.uniform(-20, 20)
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                cv2.ellipse(out, (int(x + ox), int(y + oy)), (max(1, int(s)), max(1, int(s * long))), a, 0, 360, float(r.uniform(0.4, 1)), -1, cv2.LINE_AA)
    return blur(out, 1.4)


def stone():
    """Tooled stone: broad flats of the chisel, a few chips along them."""
    v = 0.5 + 0.22 * (noise(N, 4, 1, 2) - 0.5) + 0.08 * (noise(N, 14, 2, 2) - 0.5)
    a = grey(v, (noise(N, 3, 3, 2) - 0.5) * 1.6) * brushwork(N, 1500, 70, 17, (noise(N, 3, 4, 1) - 0.5) * 2.4 + 0.5, 5, 0.42)
    d = dents(34, 3, 11, 6, 0.7)
    return a - grey(0.10 * d) + lit(-d, 0.5)


def wood():
    """Long grain that parts round a few knots."""
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    x = xx + 26 * (noise(N, (3, 2), 11, 2) - 0.5)
    knots = np.zeros((N, N), np.float32)
    for kx, ky, s in ((120, 150, 13), (370, 400, 16)):
        dx, dy = (xx - kx + N / 2) % N - N / 2, ((yy - ky + N / 2) % N - N / 2) / 2.6
        d = np.sqrt(dx * dx + dy * dy)
        x += np.tanh(dx / (s * 0.8)) * -s * 1.3 * np.exp(-(d / (s * 2.4)) ** 2)
        knots = np.maximum(knots, np.exp(-(d / s) ** 2))
    lines = noise(N, (34, 1), 12, 2)
    lines = cv2.remap(np.tile(lines[:1], (N, 1)), x % N, yy, cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)
    v = 0.5 + 0.30 * (lines - 0.5) + 0.14 * (noise(N, (6, 2), 13, 2) - 0.5) - 0.2 * knots
    crack = smooth(0.80, 0.90, lines) * smooth(0.5, 0.7, noise(N, (12, 3), 14, 2))
    a = grey(v, (noise(N, (5, 2), 15, 2) - 0.5) * 2.2) * brushwork(N, 2600, 120, 6, UP, 16, 0.42, 0.03)
    return a - grey(0.20 * crack) + lit(-crack, 0.35)


def iron():
    """Hammered iron: soft flats, bright worn spots, rust creeping in warm patches."""
    d = blur(dents(150, 10, 26, 21), 7)
    v = 0.48 + 0.16 * (noise(N, 5, 22, 2) - 0.5)
    a = grey(v, -0.5) * brushwork(N, 1700, 46, 12, (noise(N, 4, 23, 1) - 0.5) * 3, 24, 0.40) + lit(-d, 3.0)
    rust = smooth(0.55, 0.72, noise(N, 5, 25, 4))[..., None]
    a = a * (1 - rust) + (a * 0.55 + np.array([0.33, 0.20, 0.10], np.float32)) * rust
    wear = smooth(0.72, 0.85, noise(N, (16, 5), 26, 3))[..., None]
    return a + 0.13 * wear * (1 - rust)


def bone():
    """Old bone: pale, streaked along its length, stained brown in the hollows and pitted."""
    v = 0.52 + 0.10 * (noise(N, (18, 2), 31, 2) - 0.5)
    stain = 0.8 * smooth(0.5, 0.95, noise(N, (5, 3), 32, 3))
    a = grey(v, 0.2) * brushwork(N, 1700, 80, 8, UP, 33, 0.24, 0.08)
    a = a * (1 - stain[..., None] * np.array([0.22, 0.34, 0.50], np.float32))
    r = np.random.default_rng(34)
    line = np.zeros((N, N), np.float32)
    for _ in range(16):                         # hairline cracks
        p = np.array([r.uniform(0, N), r.uniform(0, N)])
        for _ in range(r.integers(4, 9)):
            q = p + (r.normal(0, 5), r.uniform(9, 20))
            for ox in (-N, 0, N):
                for oy in (-N, 0, N):
                    cv2.line(line, tuple(int(c) for c in p + (ox, oy)), tuple(int(c) for c in q + (ox, oy)), 1.0, 1, cv2.LINE_AA)
            p = q
    pits = dents(70, 1, 4, 35)
    return a - grey(0.16 * blur(line, 0.8) + 0.12 * pits, 0.6)


def clay():
    """Thrown clay: the potter's fingers left rings round it (across the picture)."""
    rings = noise(N, (1, 26), 41, 2)
    v = 0.5 + 0.10 * (rings - 0.5) + 0.14 * (noise(N, 5, 42, 2) - 0.5)
    a = grey(v, (noise(N, 4, 43, 2) - 0.5) * 1.6) * brushwork(N, 1700, 80, 11, 0.0, 44, 0.32, 0.06) + lit(rings, 0.8)
    d = dents(26, 2, 8, 45, 0.8)
    return a - grey(0.12 * d) + lit(-d, 0.4)


def cloth():
    """Coarse sacking and hide: a loose weave under soft folds."""
    yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
    weave = np.sin(xx * 2 * np.pi * 44 / N) * np.sin(yy * 2 * np.pi * 44 / N)
    fold = noise(N, (7, 2), 51, 2)
    v = 0.5 + 0.045 * weave * (0.4 + noise(N, 8, 52, 2)) + 0.18 * (fold - 0.5)
    return grey(v, (noise(N, 4, 53, 2) - 0.5) * 1.4) * brushwork(N, 1500, 70, 12, UP, 54, 0.32, 0.2) + lit(fold, 1.5)


def plain():
    """Wax, paper, earth, moss: just the brush."""
    v = 0.5 + 0.12 * (noise(N, 5, 61, 2) - 0.5)
    return grey(v, (noise(N, 4, 62, 2) - 0.5)) * brushwork(N, 1500, 40, 12, (noise(N, 4, 63, 1) - 0.5) * 6, 64, 0.30)


sheet = [centred(blur(f().astype(np.float32), 0.6)) for f in (stone, wood, iron, bone, clay, cloth, plain)]
save(os.path.join(HERE, "..", "..", "assets", "crypt", "decor", "crypt_decor_paint.png"), np.vstack(sheet))
