"""Turns the War Boar (Almighty, CC0) into a wild one: the saddle and harness are pressed back into a bare
barrel of a body, which gets a painted hide, a wall of bristles, scars and broken arrows.
    python build_boar.py BOAR.json ../../assets/animals/war-boar/war-boar_Color_*.jpg OUTDIR
"""
import sys
from beast import *

SRC, TEX, OUT = sys.argv[-3:]
os.makedirs(OUT, exist_ok=True)
b = Beast(SRC, TEX)
v = b.v0.copy()

# ------------------------------------------------------------------ the bare body under the saddle, nose to tail
Z = V(-0.40, -0.34, -0.30, -0.24, -0.15, -0.06, 0.04, 0.13, 0.20, 0.26)
HALF = V(0.085, 0.100, 0.113, 0.123, 0.122, 0.121, 0.129, 0.132, 0.119, 0.104)
TOP = V(0.375, 0.392, 0.404, 0.420, 0.425, 0.438, 0.462, 0.466, 0.440, 0.412)
MID, LOW = 0.30, V(0.20, 0.18, 0.17, 0.165, 0.150, 0.138, 0.140, 0.150, 0.165, 0.175)


def barrel(p):
    """Each point pushed straight out from the body's middle line onto the bare body, and the normal there."""
    h, t, l = (np.interp(p[:, 2], Z, a) for a in (HALF, TOP, LOW))
    up = np.where(p[:, 1] > MID, t - MID, MID - l)
    a, c = p[:, 0] / h, (p[:, 1] - MID) / up
    k = np.maximum((np.abs(a) ** 2.3 + np.abs(c) ** 2.3) ** (1 / 2.3), 1e-3)
    q = np.column_stack([p[:, 0] / k, MID + (p[:, 1] - MID) / k, p[:, 2]])
    a, c = a / k, c / k
    n = np.column_stack([np.sign(a) * np.abs(a) ** 1.3 / h, np.sign(c) * np.abs(c) ** 1.3 / up, np.zeros(len(p))])
    return q, unit(n)


onto, body_n = barrel(v)
x, y, z = v.T
top = np.interp(z, Z, TOP)
mane = (np.abs(x) < 0.036) & (y > top - 0.012)
limbs = b.B("Limb")
region = step(-0.37, -0.31, z) * step(0.262, 0.225, z) * step(0.175, 0.225, y) * ~mane
region = np.maximum(region, step(-0.2, -0.17, z) * step(0.13, 0.1, z) * step(0.12, 0.15, y) * (np.abs(x) < 0.2) * (limbs < 0.5) * ~mane)
region = region * (1 - (b.B("Tail") > 0.3))
v = lerp(v, onto, region[:, None])
# muscle: heavy shoulders, a dip behind them, haunches
grow = 0.012 * bump(z, 0.12, 0.06) * bump(y, 0.33, 0.09) - 0.008 * bump(z, -0.03, 0.05) * bump(y, 0.27, 0.08) + 0.007 * bump(z, -0.24, 0.05) * bump(y, 0.31, 0.07)
v += body_n * (grow * region)[:, None]
# taller, wilder mane; a leaner rump; heavier head
v[:, 1] += mane * (z < 0.24) * (y - top + 0.012) * 0.25
head = b.B("Head_1", "Head_2", "Head_3", "bone_6")
v[:, 1] -= head * 0.008

n = b.normals(v)
n = unit(lerp(n, body_n, (region * 0.9)[:, None]))
b.finish_shape(v, n)
# triangles of the saddle that ended up folded inside out are left away
F = b.F
fn = np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]]) * b.flip
flat = region[F].min(1) > 0.9
keep = ~(flat & ((fn * body_n[F].mean(1)).sum(1) <= 0))
print("dropped", (~keep).sum(), "folded saddle triangles of", len(F))

b.set_flow([("Limb", (0, -1, -0.15)), ("Head", (0, 0.35, -1)), ("Tail", (0, -1, 0)), ("bone_9", (0, 1, 0)), ("bone_10", (0, 1, 0)), ("bone_6", (0, 0.35, -1))], (0, -0.45, -1))

# ------------------------------------------------------------------ paint
b.bake()
p, p0, ao, src = b.p, b.p0, b.ao, b.src
lum = src @ V(0.3, 0.59, 0.11)
a1, a2, a3 = vnoise(p, 16, 1), vnoise(p, 55, 2), vnoise(p, 260, 3)
hd = (p[:, 2] > 0.24) & (p[:, 1] < 0.47)
along, edge, tone = b.paint_tufts(9000, 0.042, 0.0085, lambda s: np.where(s[:, 2] > 0.27, 0.6, 1.0) * np.where(s[:, 1] < 0.18, 0.7, 1.0))
fur = fur_shade(along, edge, tone, a3)
c = V(0.215, 0.165, 0.125) * (1 + 0.22 * a1)[:, None]
c = tint(c, V(0.35, 0.28, 0.21), step(0.2, 0.75, along) * step(-0.1, 0.5, a1 + 0.5 * a2) * 0.65)          # grizzled tips
c = tint(c, V(0.085, 0.07, 0.065), step(0.38, 0.46, p[:, 1]) * 0.75)                                         # black along the spine
c = tint(c, V(0.07, 0.055, 0.05), step(0.2, 0.06, p[:, 1]) * 0.85)                                          # and down the legs
c = tint(c, V(0.27, 0.215, 0.17), step(0.3, 0.42, p[:, 2]) * step(0.42, 0.3, p[:, 1]) * 0.6)                # paler face
c = c * fur[:, None]
is_mane = (np.abs(p0[:, 0]) < 0.036) & (p0[:, 1] > np.interp(p0[:, 2], Z, TOP) - 0.004) & (p0[:, 2] < 0.36)
c = np.where(is_mane[:, None], V(0.07, 0.06, 0.057) * (0.8 + 2.2 * step(0.45, 0.6, p[:, 1]) * (0.6 + 0.4 * a2))[:, None], c)
# old scars: pale ridges with a raw edge, raked across the flank and shoulder
for sx, z0, y0, dz, dy, L in ((1, 0.10, 0.36, -0.75, -0.66, 0.13), (1, 0.075, 0.37, -0.75, -0.66, 0.15), (1, 0.05, 0.375, -0.75, -0.66, 0.11), (-1, -0.16, 0.36, 0.5, -0.86, 0.12), (-1, 0.16, 0.34, -0.9, -0.43, 0.10)):
    u = (p[:, 2] - z0) * dz + (p[:, 1] - y0) * dy
    w = np.abs((p[:, 2] - z0) * dy - (p[:, 1] - y0) * dz + 0.004 * a2) / (0.0045 * np.sqrt(np.clip(np.sin(np.pi * np.clip(u / L, 0, 1)), 0.001, 1)))
    on = (u > 0) & (u < L) & (p[:, 0] * sx > 0.03)
    c = tint(c, V(0.2, 0.06, 0.05), on * step(2.1, 1.2, w) * 0.85)
    c = tint(c, V(0.46, 0.33, 0.27), on * step(1.0, 0.5, w) * 0.9)
c = tint(c, V(0.05, 0.035, 0.03), step(0.65, 0.2, ao) * 0.85)
# snout, tusks, eyes and hooves keep their places from the first paint, in new colours
snout = step(0.438, 0.456, p0[:, 2] + 0.006 * a2) * step(0.25, 0.235, p0[:, 1])
tusk = (p0[:, 2] > 0.36) & (np.abs(p0[:, 0]) > 0.045) & (src[:, 0] > 0.6) & (src[:, 1] > 0.48) & (src[:, 0] - src[:, 2] > 0.12)
c = tint(c, V(0.145, 0.095, 0.09) * (0.5 + 0.8 * np.clip(lum / 0.4, 0.2, 1.2) + 0.15 * a2)[:, None], snout)
ivory = tint(tint(np.tile(V(0.47, 0.4, 0.28), (len(p), 1)), V(0.2, 0.13, 0.08), step(0.0, 0.7, a2 * 0.7 + a1 * 0.4)), V(0.2, 0.11, 0.07), step(0.235, 0.185, p[:, 1]))
c = np.where(tusk[:, None], ivory * (0.9 + 0.2 * a3)[:, None], c)
eye_at = V(0.066, 0.311, 0.353)
r = np.linalg.norm((p0 * V(1, 1, 1) - eye_at * np.where(p0[:, :1] > 0, 1, V(-1, 1, 1))) / V(0.02, 0.0095, 0.0095), axis=1)
c = tint(c, V(0.035, 0.02, 0.02), step(2.2, 1.3, r))
eye = step(0.85, 0.45, r)
c = tint(c, V(0.62, 0.2, 0.05), eye)
c = tint(c, V(0.04, 0.035, 0.035), step(0.045, 0.03, p[:, 1]) * 0.9)
b.write_paint(os.path.join(OUT, "boar_wild.png"), c, eye, os.path.join(OUT, "boar_wild_glow.png"))

# ------------------------------------------------------------------ bristles, tusks, broken arrows
R, DARK, PALE = b.rng, (0.05, 0.042, 0.04), (0.3, 0.25, 0.2)
s, sn, d = b.scatter(780, (region > 0.5) * step(0.27, 0.4, v[:, 1]) + 0.12 * (region > 0.5) + 0.5 * (mane & (v[:, 2] < 0.2)))
for q, nn, dd in zip(s, sn, d):                         # shaggy back, thinning down the flanks
    high = float(step(0.28, 0.42, q[1]))
    if R.uniform() < 0.35 + 0.65 * high:
        b.tuft(q, dd + nn * 0.1, nn, R.uniform(0.032, 0.055) * (0.75 + 0.6 * high), R.uniform(0.0045, 0.008), DARK, lerp(V(*PALE) * 0.7, V(*PALE) * R.uniform(0.5, 1.1), 0.6), lift=0.3 + 0.25 * high, curl=0.35, rows=2)
for i in range(120):                                    # the bristleback itself
    zz = lerp(0.2, -0.36, (i + 0.5) / 120) + R.uniform(-0.004, 0.004)
    t = np.interp(zz, Z, TOP)
    xx = R.normal(0, 0.014)
    L = (0.055 + 0.075 * bump(zz, 0.08, 0.13)) * R.uniform(0.7, 1.2)
    b.tuft(V(xx, t - 0.006, zz), V(xx * 9, 0.75, -0.8), V(xx * 6, 0.8, 0.75), L, R.uniform(0.005, 0.008), DARK, V(*PALE) * R.uniform(0.5, 1.25), lift=0.18, curl=0.3)
for sx in (1, -1):                                      # beard along the jaw
    for i in range(13):
        zz = lerp(0.22, 0.38, i / 12)
        q = b.surface((sx * 0.03, 0.26, zz), (sx * 0.55, -1, 0), 0.25)
        b.tuft(q, V(sx * 0.2, -0.8, -0.7), V(sx, -0.5, 0), R.uniform(0.03, 0.05), 0.007, DARK, V(*PALE) * 0.7, lift=0.1, curl=0.1)
    q = b.surface((sx * 0.02, 0.185, 0.41), (sx, -0.1, 0.1), 0.2, -0.004)            # second, broken tusk behind the first
    b.horn("gear", q, q + V(sx * 0.028, 0.034, 0.006), 0.0075, (0.2, 0.13, 0.08), (0.42, 0.35, 0.24), (sx * 0.008, -0.004, 0), power=3.0)
for c_, dr, L in (((0.06, 0.36, 0.02), (0.75, 0.75, -0.5), 0.10), ((-0.05, 0.37, -0.12), (-0.5, 0.9, -0.35), 0.075), ((0.05, 0.36, -0.2), (0.6, 0.7, -0.7), 0.06)):
    q, dr = b.surface(c_, dr, 0.3, -0.012), unit(V(*dr))
    b.horn("gear", q, q + dr * L, 0.0042, (0.16, 0.11, 0.07), (0.3, 0.22, 0.14), segs=6, rows=3, power=14)
    if L > 0.09:                                        # one still has its feathers
        sd = unit(np.cross(dr, V(0, 1, 0)))
        for e in (sd, -sd, np.cross(sd, dr)):
            b.add("gear", [q + dr * L * 0.55, q + dr * L * 0.6 + e * 0.013, q + dr * L * 0.95 + e * 0.012, q + dr * L * 0.92], [(0, 1, 2, 3)], V(0.25, 0.2, 0.17), at=q)
b.write(os.path.join(OUT, "boar_wild.json"), F[keep])
