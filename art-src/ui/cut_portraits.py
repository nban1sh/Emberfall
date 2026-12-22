"""Cuts Nick's painted portrait frames into assets/ui/portrait_normal.png, _elite.png and _boss.png.

    python3 cut_portraits.py <portraits.png> <assets/ui folder>

The sheet has the three round frames side by side on flat magenta, each filled with plain black. A
picture comes out SIZE pixels square with the round opening clear, in the exact middle and HOLE pixels
in radius, which is all scripts/target_portrait.gd counts on; whatever hangs into the opening (the
boss skull's teeth) stays. The sheet is in the project files, ui-frames/portraits.png.
Needs numpy, scipy and Pillow.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

SIZE, HOLE = 512, 128


def cutter():
    """The magenta keying of cut_frames.py, without running its main()."""
    ns = {"__name__": "cut_frames"}
    exec((Path(__file__).parent / "cut_frames.py").read_text().rsplit("\nmain()", 1)[0], ns)
    return ns


def circle(hole):
    """Middle and radius of the opening, not misled by what hangs into it."""
    ys, xs = np.nonzero(hole & ~ndimage.binary_erosion(hole))
    keep = np.ones(len(xs), bool)
    for _ in range(12):
        a = np.column_stack([xs[keep], ys[keep], np.ones(keep.sum())])
        p = np.linalg.lstsq(a, (xs[keep] ** 2 + ys[keep] ** 2).astype(float), rcond=None)[0]
        cx, cy = p[0] / 2, p[1] / 2
        r = np.sqrt(p[2] + cx * cx + cy * cy)
        keep = np.hypot(xs - cx, ys - cy) > r - 2.5
    return cx, cy, r


def main():
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    cf = cutter()
    for name, c in zip(("normal", "elite", "boss"), cf["pieces"](cf["key_out"](Image.open(sys.argv[1])), 3)):
        top = c[..., :3].max(-1)
        black = (top < 20) & (c[..., 3] > 200)
        lab, n = ndimage.label(ndimage.binary_opening(black, iterations=3))
        if n == 0:
            sys.exit("no black circle in the %s frame" % name)
        hole = lab == 1 + int(np.argmax(ndimage.sum(black, lab, range(1, n + 1))))
        cx, cy, r = circle(hole)
        near = ndimage.binary_dilation(hole, iterations=4)
        c[..., 3] = np.where(near, np.minimum(c[..., 3], ((top - 10) / 22).clip(0, 1) * 255), c[..., 3])
        k = HOLE / r
        big = cf["shrink"](c, round(c.shape[1] * k), round(c.shape[0] * k))
        im = Image.new("RGBA", (SIZE, SIZE))
        im.paste(big, (round(SIZE / 2 - (cx + 0.5) * k), round(SIZE / 2 - (cy + 0.5) * k)))
        im.save(Path(sys.argv[2]) / ("portrait_%s.png" % name))
        a = np.asarray(im)[..., 3]
        cutoff = a[[0, -1]].any() or a[:, [0, -1]].any()
        print(name, "opening at %.0f, %.0f, radius %.1f" % (cx, cy, r), "TOUCHES THE EDGE, part is cut off" if cutoff else "")


main()
