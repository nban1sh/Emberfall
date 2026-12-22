"""Turns the Dire Wolf Lite (Literock Studios) into Emberfall's wolf: lean, hunched, with brush-painted fur
instead of the photographed coat, a ragged mane, long fangs and glowing eyes.
    python build_wolf.py WOLF.json ../../assets/monsters/dire-wolf/Dire_Wolf_Lite_DireWolf_BaseColor.png OUTDIR
The model's licence lets us change it but not pass a changed copy on, so only how far each point moves is
written; the game applies that to the pack's own model when it loads.
"""
import sys
from beast import *

SRC, TEX, OUT = sys.argv[-3:]
os.makedirs(OUT, exist_ok=True)
w = Beast(SRC, TEX)
v = w.v0.copy()
EYES = (V(0.040, 1.151, 1.035), V(-0.093, 1.149, 1.043))
FACE_X = -0.026                                            # the pack's wolf looks a little to its right

# ------------------------------------------------------------------ shape
head, neck = w.B("head", "ear", "jaw", "mouth"), w.B("neck")
spine, legs = w.B("spine", "pelvis", "scapula"), w.B("arm", "hand", "finger", "thigh", "calf", "foot", "toe")
x, y, z = v.T.copy()
body = np.clip(spine + 0.6 * neck, 0, 1)
high = step(0.85, 1.1, y)
# a hump over the shoulders, a sagging back, sharp hips
v[:, 1] += body * high * (0.085 * bump(z, 0.42, 0.17) - 0.03 * bump(z, -0.08, 0.2) + 0.025 * bump(z, -0.45, 0.1))
# starved: the belly drawn up and the waist pulled in
low = step(0.85, 0.6, y) * (1 - legs)
v[:, 1] += body * low * 0.10 * bump(z, -0.2, 0.22)
v[:, 0] *= 1 - body * 0.2 * bump(z, -0.2, 0.2) * step(1.05, 0.8, y)
ribs = body * step(0.6, 0.7, y) * step(0.98, 0.88, y) * step(-0.25, -0.12, z) * step(0.3, 0.18, z)
v[:, 0] += np.sign(x) * ribs * 0.009 * np.sin((z + 0.25 * y) * 2 * np.pi / 0.085)
# thin legs on big paws
for sd in ("_L", "_R"):
    for a, b, k in (("forearm", "hand", 0.80), ("calf", "foot", 0.80), ("foot", "toe", 0.84), ("upperarm", "forearm", 0.9)):
        A, D = w.J[a + sd], w.J[b + sd] - w.J[a + sd]
        t = np.clip(((v - A) @ D) / (D @ D), 0, 1)
        v += (A + D * t[:, None] - v) * ((1 - lerp(1, k, np.sin(np.pi * np.clip(t, 0.05, 0.95)) ** 0.6)) * w.B(a + sd))[:, None]
    for a in ("finger", "toe"):
        c = w.J[a + sd] * V(1, 0, 1)
        v += (v - c) * V(0.22, 0.12, 0.26) * w.B(a + sd)[:, None]
# a thinner tail
for i in range(1, 5):
    A, D = w.J["tail_0%d" % i], w.J["tail_0%d" % (i + 1)] - w.J["tail_0%d" % i]
    v += (A + D * np.clip(((v - A) @ D) / (D @ D), 0, 1)[:, None] - v) * (0.3 * w.B("tail_0%d" % i))[:, None]
# the head: longer muzzle, heavier jaw and brow, ears laid back; all of it carried low
fx = x - FACE_X * step(0.8, 1.0, z)
out = head * step(0.95, 1.2, z)
v[:, 2] += out * 0.05
v[:, 0] += head * bump(z, 1.12, 0.07) * fx * 0.18
v[:, 1] -= w.B("jaw") * step(0.92, 1.1, z) * 0.018
for e in EYES:
    r = np.linalg.norm((w.v0 - e - V(0, 0.03, 0.0)) / V(0.05, 0.022, 0.05), axis=1)
    v += np.outer(head * np.exp(-r ** 2), V(0, -0.004, 0.016))
ear = w.B("ear") * step(1.2, 1.3, y)
tall = w.B("ear") * np.clip((y - 1.2) / 0.17, 0, 1.1)
v += np.outer(tall, V(0, 0.085, -0.045))                   # tall and sharp, tipped back
v[:, 0] += tall * np.sign(fx) * 0.022
v[:, 1] += ear * (nz(w.v0, 34, 2.0) - 0.1) * 0.02
v += np.outer(np.clip(head + 0.55 * neck, 0, 1), V(0, -0.105, 0.03))
w.finish_shape(v)
w.set_flow([("ear", (0, 0.8, -0.8)), ("head", (0, 0.25, -1)), ("mouth", (0, 0.1, -1)), ("jaw", (0, -0.3, -1)), ("neck", (0, -0.35, -1)), ("tail", (0, -0.15, -1)),
            ("scapula", (0, -0.6, -1)), ("arm", (0, -1, -0.25)), ("hand", (0, -1, 0)), ("finger", (0, -0.4, 1)), ("toe", (0, -0.4, 1)),
            ("thigh", (0, -1, -0.3)), ("calf", (0, -1, -0.4)), ("foot", (0, -1, 0))], (0, -0.3, -1))

# ------------------------------------------------------------------ paint
w.bake()
p, p0, ao, src = w.p, w.p0, w.ao, w.src
lum = src @ V(0.3, 0.59, 0.11)
a1, a2, a3 = vnoise(p, 6, 1), vnoise(p, 22, 2), vnoise(p, 110, 3)
size = lambda s: np.where(s[:, 2] > 0.86, 0.5, np.where(s[:, 1] < 0.45, 0.6, 1.0))
along, edge, tone = w.paint_tufts(9500, 0.105, 0.021, size)
fur = fur_shade(along, edge, tone, a3)
c = V(0.27, 0.255, 0.245) * (1 + 0.2 * a1)[:, None]
c = tint(c, V(0.115, 0.108, 0.115), step(0.86, 1.08, p[:, 1] + 0.05 * a2) * step(0.95, 0.75, p[:, 2]) * 0.9)       # black saddle of fur
c = tint(c, V(0.44, 0.41, 0.37), step(0.72, 0.55, p[:, 1]) * step(0.4, 0.52, p[:, 1]) * 0.75)                      # ash belly and chest
c = tint(c, V(0.42, 0.395, 0.36), step(0.3, 0.8, along) * step(0.0, 0.6, a1 * 0.6 + a2 * 0.5 + 0.1) * 0.45)          # grizzled tips
c = tint(c, V(0.10, 0.092, 0.09), step(0.42, 0.12, p[:, 1]) * 0.8)                                                  # dark legs
c = tint(c, V(0.45, 0.415, 0.37), step(0.9, 1.0, p0[:, 2]) * step(1.13, 1.05, p0[:, 1]) * 0.8)
for e in EYES:                                             # pale brows and the wedge below the eyes
    c = tint(c, V(0.4, 0.37, 0.33), 0.75 * np.exp(-(np.linalg.norm((p0 - e - V(0, 0.034, -0.01)) / V(0.022, 0.012, 0.03), axis=1)) ** 2))  # pale cheeks
c = tint(c, V(0.10, 0.09, 0.09), step(0.94, 1.0, p0[:, 2]) * bump(p0[:, 0], FACE_X, 0.035) * step(1.05, 1.1, p0[:, 1]) * 0.75)   # dark bridge of the nose
c = c * fur[:, None]
for sx, z0, y0, dz, dy, L in ((1, 0.02, 1.0, -0.45, -0.9, 0.26), (1, -0.05, 1.01, -0.45, -0.9, 0.3), (1, -0.12, 0.99, -0.45, -0.9, 0.22), (-1, 0.5, 1.0, -0.8, -0.6, 0.24)):
    u = (p[:, 2] - z0) * dz + (p[:, 1] - y0) * dy
    d = np.abs((p[:, 2] - z0) * dy - (p[:, 1] - y0) * dz + 0.008 * a2) / (0.0095 * np.sqrt(np.clip(np.sin(np.pi * np.clip(u / L, 0, 1)), 0.001, 1)))
    on = (u > 0) & (u < L) & (p[:, 0] * sx > 0.05)
    c = tint(c, V(0.19, 0.06, 0.05), on * step(2.1, 1.2, d) * 0.85)
    c = tint(c, V(0.44, 0.31, 0.26), on * step(1.0, 0.5, d) * 0.85)
c = tint(c, V(0.045, 0.035, 0.035), step(0.62, 0.2, ao) * 0.85)
# old blood round the mouth, black lips and nose, dark throat, and the eyes
muzzle = step(1.0, 1.12, p0[:, 2])
c = tint(c, V(0.17, 0.05, 0.04), muzzle * step(1.04, 0.98, p0[:, 1]) * step(-0.3, 0.4, a2 + 0.4 * a1) * 0.7)
inner = (p0[:, 2] > 0.88) & (p0[:, 1] < 1.045) & (lum < 0.3) & (ao < 0.62)
c = tint(c, V(0.075, 0.025, 0.025), inner * 1.0)
teeth = (p0[:, 2] > 0.9) & (p0[:, 1] < 1.03) & (lum > 0.6) & (ao < 0.45)
c = tint(c, V(0.46, 0.39, 0.27), teeth * 0.9)
nose = (p0[:, 2] > 1.17) & (lum < 0.2)
c = tint(c, V(0.05, 0.043, 0.045), nose * 1.0)
glow = np.zeros(len(p))
for e in EYES:
    q = p0 - e
    q[:, 1] -= 0.42 * (q[:, 0] * np.sign(e[0] - FACE_X)) - 0.12 * q[:, 2]            # slanted, inner corner low
    r = np.linalg.norm(q / V(0.019, 0.0095, 0.022), axis=1)
    c = tint(c, V(0.03, 0.022, 0.022), step(3.1, 1.4, r))
    glow = np.maximum(glow, step(1.0, 0.6, r))
c = tint(c, V(0.95, 0.62, 0.14), glow)
w.write_paint(os.path.join(OUT, "wolf_dark.png"), c, glow, os.path.join(OUT, "wolf_dark_glow.png"))

# ------------------------------------------------------------------ mane, fringes, fangs, claws
R, DARK, PALE = w.rng, V(0.06, 0.055, 0.06), V(0.34, 0.32, 0.3)
yy, zz = w.v[:, 1], w.v[:, 2]
hump = step(0.98, 1.12, yy) * step(-0.65, 0.0, zz) * step(0.8, 0.66, zz)
ruff = step(0.3, 0.5, zz) * step(0.88, 0.74, zz) * step(0.55, 0.7, yy)
s, sn, d = w.scatter(420, (hump + 0.75 * ruff) * (1 - legs) + 0.02 * body)
for q, nn, dd in zip(s, sn, d):
    up = float(step(0.95, 1.15, q[1]) * bump(q[2], 0.42, 0.35))
    w.tuft(q, dd + nn * 0.15 + V(0, -0.15 * (1 - up), 0), nn, R.uniform(0.10, 0.17) * (0.85 + 0.45 * up), R.uniform(0.013, 0.021), DARK, PALE * R.uniform(0.45, 1.1), lift=0.22 + 0.25 * up, curl=0.3, rows=2 if up < 0.4 else 3)
for i in range(46):                                         # a crest down the spine
    z_ = lerp(0.68, -0.55, (i + 0.5) / 46)
    q = w.surface((R.normal(0, 0.012), 0.95, z_), (0, 1, 0), 0.6, -0.01)
    w.tuft(q, V(R.normal(0, 0.15), 0.55, -1), V(0, 1, 0.5), (0.10 + 0.09 * bump(z_, 0.42, 0.25)) * R.uniform(0.8, 1.2), 0.016, DARK, PALE * R.uniform(0.4, 0.9), lift=0.2, curl=0.35)
for i in range(44):                                         # ragged tail
    a, z_ = R.uniform(0, 2 * math.pi), R.uniform(-1.2, -0.72)
    q = w.surface((0, float(np.interp(z_, [-1.2, -0.72], [0.85, 0.89])), z_), (math.cos(a), math.sin(a), 0), 0.3, -0.004)
    w.tuft(q, V(math.cos(a) * 0.35, math.sin(a) * 0.35 - 0.3, -1), V(math.cos(a), math.sin(a), 0), R.uniform(0.09, 0.16), 0.014, DARK, PALE * R.uniform(0.4, 0.9), lift=0.12, curl=0.2, rows=2)
for sd, sx in (("_L", 1), ("_R", -1)):                      # feathering behind the legs, claws
    for a, b in (("forearm", "hand"), ("thigh", "calf"), ("calf", "foot")):
        for k in range(7):
            c_ = lerp(w.J[a + sd], w.J[b + sd], 0.08 + 0.12 * k)
            q = w.surface(c_, (sx * 0.15, 0, -1), 0.25, -0.006)
            w.tuft(q, V(sx * 0.1, -0.85, -0.7), V(0, 0.3, -1), R.uniform(0.06, 0.1), 0.012, DARK, PALE * 0.6, lift=0.1, curl=0.15, rows=2)
    for bone in ("finger", "toe"):
        own = w.B(bone + sd) > 0.5
        front = w.v[own][:, 2].max()
        mid = w.v[own][w.v[own][:, 2] > front - 0.05][:, 0].mean()
        for k in (-1.5, -0.5, 0.5, 1.5):
            q = w.surface((mid + k * 0.026, 0.03, front - 0.12), (0, 0, 1), 0.3, -0.012)
            w.horn("gear", q, q + V(k * 0.003, -0.022, 0.05), 0.0085, (0.06, 0.05, 0.045), (0.2, 0.17, 0.14), (0, 0.009, 0), segs=5, rows=3, bone=bone + sd)
# fangs, set where a line straight up (or down) meets the upper (or lower) jaw
tipz = w.v[(head > 0.5)][:, 2].max()
jz = w.v[w.B("jaw") > 0.5][:, 2].max()
in_jaw = w.B("jaw")[w.F].mean(1) > 0.5
UPPER, LOWER = (BVHTree.FromPolygons([tuple(q) for q in w.v], [tuple(f) for f in w.F[m].tolist()]) for m in (~in_jaw & (head[w.F].min(1) > 0.5), in_jaw))
for sx in (1, -1):
    for back, L, rr, wide_ in ((0.062, 0.075, 0.0115, 0.027), (0.04, 0.02, 0.005, 0.012), (0.105, 0.028, 0.007, 0.036), (0.135, 0.032, 0.0085, 0.041), (0.165, 0.024, 0.0075, 0.045)):
        q = UPPER.ray_cast(Vector((FACE_X + sx * wide_, 0.5, tipz - back)), Vector((0, 1, 0)))[0]
        if q is not None:
            q = np.array(q) + V(0, 0.012, 0)
            w.horn("gear", q, q + V(sx * 0.003, -L, -0.008), rr, (0.46, 0.39, 0.26), (0.54, 0.48, 0.36), (0, 0, 0.008), segs=6, rows=4, bone="head", power=2)
    for back, L, rr, wide_ in ((0.028, 0.06, 0.0095, 0.022), (0.07, 0.022, 0.0065, 0.03), (0.1, 0.024, 0.007, 0.034), (0.13, 0.022, 0.007, 0.038)):
        q = LOWER.ray_cast(Vector((FACE_X + sx * wide_, 1.5, jz - back)), Vector((0, -1, 0)))[0]
        if q is not None:
            q = np.array(q) - V(0, 0.012, 0)
            w.horn("gear", q, q + V(sx * 0.005, L, 0.0), rr, (0.44, 0.37, 0.25), (0.53, 0.47, 0.35), (0, 0, 0.006), segs=6, rows=4, bone="jaw", power=2)
# the Alpha: a collar of black briar grown into its neck, thorns and all
for turn in range(3):
    pts = []
    for a in np.linspace(0, 2 * math.pi, 30, endpoint=False):
        zc = 0.56 + 0.05 * (turn - 1) + 0.035 * math.sin(a * 2 + turn * 2)
        pts.append(w.surface((0, 0.93, zc), (math.sin(a), math.cos(a), 0.05), 0.5, 0.012 + 0.012 * math.sin(a * 5 + turn)))
    pts = np.array(pts)
    for i in range(30):
        q, nxt = pts[i], pts[(i + 1) % 30]
        w.horn("briar", q, q + (nxt - q) * 1.12, 0.0115, (0.075, 0.055, 0.05), segs=5, rows=2, power=9)
        if i % 2 == turn % 2:
            o = unit(q - V(0, 0.93, q[2]))
            w.horn("briar", q, q + unit(o + 0.5 * R.normal(size=3)) * R.uniform(0.05, 0.09), 0.008, (0.09, 0.065, 0.055), (0.32, 0.12, 0.07), segs=5, rows=3)
w.write(os.path.join(OUT, "wolf_dark.json"), only_moves=True)
