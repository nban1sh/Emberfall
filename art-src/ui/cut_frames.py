"""Cuts the painted interface sheets into the pictures in assets/ui.

    python3 cut_frames.py <window.png> <buttons.png> <pieces.png> <assets/ui folder>

The sheets are painted on flat magenta. Everything that isn't magenta is a piece; pieces are named in
reading order. If a frame's shape changes, its
measurements in scripts/ui_skin.gd (FRAMES) have to follow; this prints the new sizes.
The sheets are in the project files, ui-frames/. Needs numpy, scipy and Pillow.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

# (name, size it is saved at) of the pieces of each sheet
SHEETS = [
    [("window", 1.0)],
    [("button", 0.5), ("button_hover", 0.5), ("button_pressed", 0.5)],
    [("tip", 1.0), ("slot", 0.5), ("close", 0.45), ("left", 0.45), ("right", 0.45), ("plate", 1.0)],
]
# These frames are the same on both sides, so their right corners are the left ones turned round: this
# many sheet pixels. The sheets have a mark lying over the bottom right corner.
TURN = {"window": 250, "button": 110, "button_hover": 110, "button_pressed": 110}


def key_out(img):
    """RGBA floats with the magenta gone, also from the soft edges it had mixed into."""
    rgb = np.asarray(img.convert("RGB")).astype(np.float32)
    border = np.concatenate([rgb[:8].reshape(-1, 3), rgb[-8:].reshape(-1, 3), rgb[:, :8].reshape(-1, 3), rgb[:, -8:].reshape(-1, 3)])
    back = np.median(border, axis=0)
    pink = (np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]) / (min(back[0], back[2]) - back[1])
    # only pink that touches the background: a purple gem inside a frame stays
    areas, _ = ndimage.label(pink > 0.12)
    sure = np.unique(areas[pink > 0.5])
    outside = np.isin(areas, sure[sure > 0])
    alpha = np.where(outside, 1.0 - np.clip((pink - 0.05) / 0.85, 0.0, 1.0), 1.0)
    a = np.maximum(alpha, 0.05)[..., None]
    clean = np.where(outside[..., None], (rgb - (1.0 - a) * back) / a, rgb)
    # the last few pixels of a piece still glow pink: bronze and iron are never bluer than they are green
    rim = ndimage.binary_dilation(outside, iterations=5)
    clean = np.clip(clean, 0, 255)
    clean[..., 2] = np.where(rim, np.minimum(clean[..., 2], clean[..., 1] + 4), clean[..., 2])
    clean[..., 1] = np.where(rim, np.minimum(clean[..., 1], clean[..., 0]), clean[..., 1])   # nor greener than red
    clean[..., 0] = np.where(rim, np.minimum(clean[..., 0], clean[..., 1] * 1.7 + 6), clean[..., 0])
    return np.dstack([np.clip(clean, 0, 255), alpha * 255.0])


def pieces(rgba, n):
    """The n biggest separate things, cropped, in reading order."""
    solid = ndimage.binary_dilation(rgba[..., 3] > 100, iterations=4)
    areas, count = ndimage.label(solid)
    boxes = ndimage.find_objects(areas)
    size = ndimage.sum(solid, areas, range(1, count + 1))
    big = sorted(np.argsort(size)[::-1][:n], key=lambda i: boxes[i][0].start)
    if len(big) < n:
        sys.exit("expected %d pieces, found %d" % (n, len(big)))
    rows = []
    for i in big:   # a piece belongs to the row whose middle it covers
        mid = (boxes[i][0].start + boxes[i][0].stop) / 2
        for row in rows:
            b = boxes[row[0]][0]
            if b.start < mid < b.stop:
                row.append(i)
                break
        else:
            rows.append([i])
    out = []
    for row in rows:
        for i in sorted(row, key=lambda i: boxes[i][1].start):
            cut = rgba[boxes[i]].copy()
            cut[..., 3][areas[boxes[i]] != i + 1] = 0
            ys, xs = np.where(cut[..., 3] > 20)
            out.append(cut[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
    return out


def shrink(cut, w, h):
    """Resized with the colour weighted by alpha, so no dark or pink rim creeps in."""
    a = cut[..., 3:] / 255.0
    pre = np.dstack([cut[..., :3] * a, cut[..., 3]])
    small = np.dstack([np.asarray(Image.fromarray(pre[..., c].astype(np.float32)).resize((w, h), Image.LANCZOS)) for c in range(4)])
    sa = np.clip(small[..., 3:], 0, 255)
    col = np.where(sa > 1, small[..., :3] / np.maximum(sa / 255.0, 0.004), 0)
    return Image.fromarray(np.dstack([np.clip(col, 0, 255), sa]).round().astype(np.uint8), "RGBA")


def main():
    if len(sys.argv) != 5:
        sys.exit(__doc__)
    out = Path(sys.argv[4])
    out.mkdir(parents=True, exist_ok=True)
    for path, names in zip(sys.argv[1:4], SHEETS):
        cuts = pieces(key_out(Image.open(path)), len(names))
        for (name, k), cut in zip(names, cuts):
            if name in TURN:
                n = TURN[name]
                cut[:, -n:] = cut[:, :n][:, ::-1]
            like = cuts[0] if name.startswith("button") else cut   # the three states must match
            im = shrink(cut, round(like.shape[1] * k), round(like.shape[0] * k))
            im.save(out / (name + ".png"))
            print(name, im.size)


main()
