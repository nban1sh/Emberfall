#!/usr/bin/env python3
"""One sheet of a folder's pictures with their names, or of two folders side by side (before, after), and how much
each pair differs. Needs Pillow.   tools/sheet.py <sheet.jpg> <folder> [<folder to compare with it>]"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFont, ImageStat

MOST = 24        # pictures on a sheet; more get too small to see
WIDE = 2400


def pictures(d):
    return {f: os.path.join(d, f) for f in sorted(os.listdir(d))
            if f.lower().endswith((".png", ".jpg")) and f != "sheet.jpg"}


def main():
    out, dirs = sys.argv[1], sys.argv[2:4]
    sets = [pictures(d) for d in dirs]
    names = sorted(set().union(*sets))
    if not names:
        sys.exit("No pictures were made")
    cells = []
    for n in names:
        ims = [Image.open(s[n]).convert("RGB") if n in s else None for s in sets]
        if len(sets) == 2:
            note = "only before" if ims[1] is None else "only after"
            if all(ims):
                note = "other size"
                if ims[0].size == ims[1].size:
                    diff = ImageStat.Stat(ImageChops.difference(*ims)).mean
                    note = "differs by %.1f of 255" % (sum(diff) / 3)
            print("%s: %s" % (n, note))
            cells += [(ims[0], n + "  before"), (ims[1], n + "  after, " + note)]
        else:
            cells.append((ims[0], n))
    if len(cells) > MOST:
        print("The sheet shows the first %d of %d pictures" % (MOST, len(cells)))
        cells = cells[:MOST]
    big = [c for c, _ in cells if c]
    ratio = max(c.height / c.width for c in big)
    cols = 2 if len(sets) == 2 else min(len(cells), max(1, round(math.sqrt(len(cells) * ratio * 1.4))))
    w = min(max(c.width for c in big), WIDE // cols)
    h = round(w * ratio)
    bar = 26
    font = ImageFont.load_default(16)
    sheet = Image.new("RGB", (cols * w, math.ceil(len(cells) / cols) * (h + bar)), (24, 24, 28))
    draw = ImageDraw.Draw(sheet)
    for i, (im, label) in enumerate(cells):
        x, y = i % cols * w, i // cols * (h + bar)
        draw.text((x + 6, y + 3), label, font=font, fill=(235, 235, 235))
        if im:
            im.thumbnail((w, h))
            sheet.paste(im, (x, y + bar))
    sheet.save(out, quality=88)
    print("%s (%dx%d)" % (out, *sheet.size))


main()
