"""Draws the chapel's stained glass, one sheet for all its windows: assets/buildings/chapel/glass.png.
    python3 art-src/chapel/glass.py
Left to right: four lancets 256 wide, the great window 400 wide, and the rose 600 square.
scripts/chapel_builder.gd (GLASS) holds the same places. Big pieces, dark lead between them."""
import math, random, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops
S = 2
W, H = 2048, 1024
rnd = random.Random(4)
img = Image.new("RGB", (W * S, H * S), "#0c0a10")
d = ImageDraw.Draw(img)
sheet = img.copy()
LEAD = "#0f0c14"
BLUES = ["#1f49b8", "#2a5fd0", "#173a98", "#3a78dc"]
REDS = ["#b8202c", "#d23a34", "#8f1826"]
GOLD = ["#f7b733", "#ffcf58", "#ec9a22"]
FIRE = ["#ff6a1c", "#ff9a2a", "#ffd75e", "#fff3b8"]
GREEN = ["#2f8f4a", "#46a85a", "#1f6e3c"]
VIOLET = ["#6a3fb0", "#8456cc", "#50308c"]
PALE = ["#f4e6c0", "#fff2d2"]


def keep(x0, y0, x1, y1):
    """Puts a finished window by: what is drawn next may run over it."""
    box = (x0 * S, y0 * S, x1 * S, y1 * S)
    sheet.paste(img.crop(box), box)


def tone(c, a=0.12):
    f = 1 + rnd.uniform(-a, a)
    return tuple(min(255, int(int(c[i:i + 2], 16) * f)) for i in (1, 3, 5))


def piece(pts, col, w=5):
    p = [(x * S, y * S) for x, y in pts]
    d.polygon(p, fill=tone(col if isinstance(col, str) else rnd.choice(col)))
    if w:
        d.line(p + p[:2], fill=LEAD, width=w * S, joint="curve")


def disc(x, y, r, col, w=5):
    piece([(x + r * math.cos(a * math.tau / 40), y + r * math.sin(a * math.tau / 40)) for a in range(40)], col, w)


def ring(x, y, r0, r1, n, cols, w=5, off=0.0):
    for i in range(n):
        a0, a1 = [(i + k + off) * math.tau / n for k in (0, 1)]
        arc = [a0 + (a1 - a0) * k / 6 for k in range(7)]
        piece([(x + r1 * math.cos(a), y + r1 * math.sin(a)) for a in arc] +
              [(x + r0 * math.cos(a), y + r0 * math.sin(a)) for a in reversed(arc)], cols[i % len(cols)], w)


def flame(x, y, s, cols=FIRE):
    """A flame of height 2s standing round (x, y): tongues inside each other."""
    shape = [(0, -1.0), (.16, -.62), (.40, -.30), (.44, -.52), (.62, -.05), (.60, .35), (.38, .70), (0, .84),
             (-.38, .70), (-.62, .30), (-.56, -.12), (-.34, -.42), (-.24, -.16), (-.12, -.55)]
    for k, c in zip((1.0, .70, .44, .2), cols):
        piece([(x + px * s * k, y + (py * k + .8 * (1 - k)) * s) for px, py in shape], c, 4 if k > .3 else 0)


def leaf(x, y, s):
    piece([(x - s * .05, y + s), (x + s * .05, y + s), (x + s * .05, y - s * .5), (x - s * .05, y - s * .5)], "#8a6a30", 3)
    for k in range(3):
        for sx in (-1, 1):
            yy = y + s * (.65 - k * .5)
            piece([(x, yy), (x + sx * s * .5, yy - s * .08), (x + sx * s * .66, yy - s * .5), (x + sx * s * .16, yy - s * .36)], GREEN, 4)
    piece([(x, y - s * 1.02), (x + s * .22, y - s * .66), (x, y - s * .4), (x - s * .22, y - s * .66)], GREEN, 4)


def sun(x, y, s):
    for i in range(12):
        a = i * math.tau / 12
        r = s * (1.0 if i % 2 == 0 else .82)
        piece([(x + r * math.cos(a), y + r * math.sin(a)), (x + s * .5 * math.cos(a + .26), y + s * .5 * math.sin(a + .26)),
               (x + s * .5 * math.cos(a - .26), y + s * .5 * math.sin(a - .26))], GOLD, 4)
    disc(x, y, s * .5, FIRE[2])


def tower(x, y, s):
    piece([(x - s * .9, y + s * .85), (x - s * .5, y + s * .4), (x + s * .5, y + s * .4), (x + s * .9, y + s * .85)], GREEN, 4)
    piece([(x - s * .36, y + s * .45), (x - s * .36, y - s * .4), (x + s * .36, y - s * .4), (x + s * .36, y + s * .45)], "#d9b98a", 4)
    for k in (-1, 0, 1):
        piece([(x + (k * .3 - .11) * s, y - s * .4), (x + (k * .3 - .11) * s, y - s * .66), (x + (k * .3 + .11) * s, y - s * .66), (x + (k * .3 + .11) * s, y - s * .4)], "#ecd2a4", 3)
    piece([(x - s * .13, y + s * .45), (x - s * .13, y + s * .1), (x, y - s * .08), (x + s * .13, y + s * .1), (x + s * .13, y + s * .45)], FIRE[1], 3)


def ground(x0, x1, y0, y1, cols, nx):
    """Leaning squares, the plain part of a window."""
    w = (x1 - x0) / nx
    h = w * 1.5
    for j in range(-1, int((y1 - y0) / h * 2) + 2):
        for i in range(-1, nx + 1):
            cx, cy = x0 + (i + .5 + .5 * (j % 2)) * w, y0 + j * h / 2
            piece([(cx, cy - h / 2), (cx + w / 2, cy), (cx, cy + h / 2), (cx - w / 2, cy)], cols, 4)


def border(x0, x1, y0, y1, w, a, b):
    n = round((y1 - y0) / (w * 2.0))
    for i in range(n):
        ya, yb = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
        for l in (x0, x1 - w):
            piece([(l, ya), (l + w, ya), (l + w, yb), (l, yb)], a if i % 2 else b, 5)
    m = round((x1 - x0) / (w * 2))
    for i in range(m):
        xa, xb = x0 + (x1 - x0) * i / m, x0 + (x1 - x0) * (i + 1) / m
        piece([(xa, y1 - w), (xb, y1 - w), (xb, y1), (xa, y1)], a if i % 2 else b, 5)


THEMES = [(flame, BLUES, REDS, REDS[2]), (leaf, REDS, GOLD, PALE[0]), (sun, BLUES, VIOLET, BLUES[2]), (tower, VIOLET, BLUES, "#7fb4ec")]
for k, (motif, base, rim, back) in enumerate(THEMES):
    x0, x1 = k * 256, k * 256 + 256
    d.rectangle([x0 * S, 0, x1 * S, H * S], fill=LEAD)
    ground(x0, x1, 0, H, base, 4)
    border(x0, x1, 0, H, 26, GOLD, rim)
    # over the arch's curve the border follows it
    for sx in (0, 1):
        for i in range(8):
            def at(r, t):
                a = math.radians(60) * t / 8
                x = r * math.cos(a) - 128
                return (x0 + 128 + (x if sx else -x), 222 - r * math.sin(a))
            piece([at(256, i), at(256, i + 1), at(228, i + 1), at(228, i)], GOLD if i % 2 else rim, 5)
    for i, cy in enumerate((250, 540, 830)):
        cx = x0 + 128
        ring(cx, cy, 78, 98, 12, [GOLD, PALE], 5)
        disc(cx, cy, 78, back)
        (motif if i == 1 else (flame if i == 0 else motif))(cx, cy + 2, 62)
        if i < 2:
            piece([(cx, cy + 116), (cx + 26, cy + 145), (cx, cy + 174), (cx - 26, cy + 145)], FIRE[1])
    keep(x0, 0, x1, H)

# the great window: a flame in a ring of chain, over the fort's hill
x0, x1, cx, cy = 1024, 1424, 1224, 430
d.rectangle([x0 * S, 0, x1 * S, H * S], fill=LEAD)
for i in range(28):
    a0, a1 = i * math.tau / 28, (i + 1) * math.tau / 28
    for r0, r1, c in ((150, 330, BLUES if i % 2 else VIOLET), (330, 900, BLUES[2] if i % 2 else BLUES)):
        piece([(cx + r0 * math.cos(a0), cy + r0 * math.sin(a0)), (cx + r1 * math.cos(a0), cy + r1 * math.sin(a0)),
               (cx + r1 * math.cos(a1), cy + r1 * math.sin(a1)), (cx + r0 * math.cos(a1), cy + r0 * math.sin(a1))], c, 5)
for i in range(14):
    a = (i + .5) * math.tau / 14
    piece([(cx + 262 * math.cos(a), cy + 262 * math.sin(a)), (cx + 150 * math.cos(a + .11), cy + 150 * math.sin(a + .11)),
           (cx + 150 * math.cos(a - .11), cy + 150 * math.sin(a - .11))], GOLD, 5)
disc(cx, cy, 152, REDS[2])
ring(cx, cy, 120, 152, 16, [GOLD, "#8f8a96"], 6)
flame(cx, cy + 6, 112)
for pts, c in (([(1024, 800), (1110, 740), (1224, 715), (1340, 740), (1424, 800), (1424, 1024), (1024, 1024)], GREEN[2]),
               ([(1024, 890), (1130, 850), (1224, 880), (1224, 1024), (1024, 1024)], GREEN[0]),
               ([(1424, 880), (1320, 840), (1224, 880), (1224, 1024), (1424, 1024)], GREEN[1])):
    piece(pts, c, 6)
tower(cx, 742, 92)
border(x0, x1, 0, H, 28, GOLD, REDS)
for sx in (-1, 1):
    for i in range(10):
        def at(r, t):
            a = math.radians(60) * t / 10
            return (cx + sx * (r * math.cos(a) - 200), 346 - r * math.sin(a))
        piece([at(400, i), at(400, i + 1), at(370, i + 1), at(370, i)], GOLD if i % 2 else REDS, 5)
keep(x0, 0, x1, H)

# the rose
cx, cy = 1436 + 300, 300
d.rectangle([1436 * S, 0, 2036 * S, 600 * S], fill=LEAD)
ring(cx, cy, 252, 304, 24, [REDS, GOLD], 7)
ring(cx, cy, 100, 254, 12, [BLUES, BLUES], 10, .5)
for i in range(12):
    a = i * math.tau / 12
    u, v = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
    P = lambda r, t: (cx + u[0] * r + v[0] * t, cy + u[1] * r + v[1] * t)
    piece([P(104, 0), P(165, 34), P(212, 36), P(244, 0), P(212, -36), P(165, -34)], VIOLET if i % 2 else REDS, 8)
    q = P(196, 0)
    disc(q[0], q[1], 17, GOLD, 5)
ring(cx, cy, 80, 106, 12, [GOLD, PALE], 7)
disc(cx, cy, 80, BLUES[2])
flame(cx, cy + 4, 62)
keep(1436, 0, 2036, 600)

# old glass is never even: a slow mottle, and light bleeding a little over the lead
noise = Image.effect_noise((W // 24, H // 24), 45).resize((W, H), Image.BICUBIC).filter(ImageFilter.GaussianBlur(8))
img = sheet.resize((W, H), Image.LANCZOS)
mott = noise.point(lambda v: max(0, min(255, int(215 + (v - 128) * .8))))
img = ImageChops.multiply(img, Image.merge("RGB", (mott,) * 3))
soft = img.resize((W // 4, H // 4)).filter(ImageFilter.GaussianBlur(3)).resize((W, H), Image.BICUBIC)
img = ImageChops.screen(img, soft.point(lambda v: int(v * .28)))
out = os.path.join(os.path.dirname(__file__), "../../assets/buildings/chapel/glass.png")
img.save(out)
