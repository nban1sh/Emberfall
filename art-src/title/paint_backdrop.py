"""Paints the title screen's backdrop from the picture taken by take_backdrop.gd:
    python3 paint_backdrop.py title_shot.png ../../assets/ui/title/backdrop.jpg
Flattens detail into brush-like patches (a Kuwahara filter), pushes the colours toward plum and ember,
and darkens the edges where the name, the buttons and the news lie. Needs numpy and Pillow."""
import sys
import numpy as np
from PIL import Image, ImageFilter


def box(a, r):
    """Mean over (r+1)x(r+1) windows whose top left corner is each pixel."""
    p = np.pad(a, ((1, r), (1, r)) + ((0, 0),) * (a.ndim - 2), mode="edge").astype(np.float32)
    p[0] = 0
    p[:, 0] = 0
    c = p.cumsum(0, dtype=np.float64).cumsum(1)
    n = r + 1
    return ((c[n:, n:] - c[:-n, n:] - c[n:, :-n] + c[:-n, :-n]) / (n * n)).astype(np.float32)


def kuwahara(a, r):
    h, w = a.shape[:2]
    pad = np.pad(a, ((r, 0), (r, 0), (0, 0)), mode="edge")
    lum = pad.mean(2)
    mean, var = box(pad, r), box(lum * lum, r) - box(lum, r) ** 2
    best, out = None, None
    for oy in (0, r):
        for ox in (0, r):
            m, v = mean[oy:oy + h, ox:ox + w], var[oy:oy + h, ox:ox + w]
            if best is None:
                best, out = v.copy(), m.copy()
            else:
                k = v < best
                best[k] = v[k]
                out[k] = m[k]
    return out


src = Image.open(sys.argv[1]).convert("RGB").resize((1920, 1080), Image.LANCZOS)
a = np.asarray(src, np.float32) / 255
p = kuwahara(kuwahara(a, 4), 2)
fine = a - np.asarray(src.filter(ImageFilter.GaussianBlur(2)), np.float32) / 255
p = np.clip(p + fine * 0.35, 0, 1)
lum = p.mean(2, keepdims=True)
p = lum + (p - lum) * 1.15
p = p * (np.array([0.86, 0.74, 1.0]) * (1 - lum) + np.array([1.12, 0.98, 0.86]) * lum)   # plum shadows, warm lights
glow = np.asarray(Image.fromarray((np.clip(p - 0.45, 0, 1) * 255).astype("uint8")).resize((480, 270)).filter(ImageFilter.GaussianBlur(9)).resize((1920, 1080), Image.BILINEAR), np.float32) / 255
p = p + glow * 0.7
y, x = np.mgrid[0:1080, 0:1920].astype(np.float32)
u, v = (x - 960) / 960, (y - 560) / 560
shade = 1 - 0.62 * np.clip(np.hypot(u * 0.95, v * 0.85) - 0.35, 0, 1) ** 1.2
shade *= 1 - 0.45 * np.clip(1 - y / 270, 0, 1)   # behind the name
p = np.clip(p * shade[..., None], 0, 1)
Image.fromarray((p * 255 + 0.5).astype("uint8")).save(sys.argv[2], quality=92, subsampling=0)
