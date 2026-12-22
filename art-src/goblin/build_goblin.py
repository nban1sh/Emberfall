"""Turns the pack's Goblin Skirmisher into Emberfall's dark one: reshapes its mesh, repaints its
colour map and makes grim gear for it. Needs `pip install bpy pillow`:
    python build_goblin.py GOB.json ../../assets/monsters/goblin-skirmisher/goblin_albedo_tuned.png OUTDIR
GOB.json comes from dump_goblin.gd. Writes goblin_dark.png (colour map), goblin_dark_glow.png (eyes) and
goblin_dark.json, which save_goblin.gd turns into the .res files the game loads.
Vertices, triangles, UVs and weights keep the pack's order, so its clips and grip shape still work.
Coordinates: Godot axes, metres (Y up, the goblin faces +Z, its left is +X).
"""
import json, math, os, sys
import numpy as np
from PIL import Image, ImageFilter
import bpy  # noqa: F401  (brings in mathutils)
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree

SRC, TEX, OUT = sys.argv[-3:]
os.makedirs(OUT, exist_ok=True)
G = json.load(open(SRC))
v0 = np.array(G["v"]).reshape(-1, 3)
grip0 = np.array(G["grip"]).reshape(-1, 3)
uv = np.array(G["uv"]).reshape(-1, 2)
F = np.array(G["idx"], int).reshape(-1, 3)
BI = np.array(G["bones"]).reshape(-1, 4).astype(int)
BW = np.array(G["weights"]).reshape(-1, 4)
NAMES, J = G["names"], {k: np.array(p) for k, p in G["rest"].items()}
W = np.zeros((len(v0), len(NAMES)))
for k in range(4):
    np.add.at(W, (np.arange(len(v0)), BI[:, k]), BW[:, k])
rng = np.random.default_rng(5)
T = np.asarray(Image.open(TEX).convert("RGB"), np.float32) / 255
S = T.shape[0]


def B(n):
    return W[:, NAMES.index(n)]


def V(*a):
    return np.array(a, float)


def lerp(a, b, t):
    return a + (b - a) * t


def nz(p, s, o=0.0):
    return np.array([noise.noise(Vector((q[0] * s + o, q[1] * s, q[2] * s))) for q in p])


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)


def classes(c):
    """What the pack painted at a colour: skin, cloth (the wine trousers), else brown."""
    r, g, b = c[..., 0], c[..., 1], c[..., 2]
    return (g > r * 1.03) & (g > b * 1.15) & (g > 0.2), (r > g * 1.75) & (b > g * 1.05) & (r > 0.2)


# ------------------------------------------------------------------ what each vertex is
mid_uv = np.clip((uv[F].mean(1) * S).astype(int), 0, S - 1)
tri_c = T[mid_uv[:, 1], mid_uv[:, 0]]
tskin, tcloth = classes(tri_c)
fc = v0[F].mean(1)
hair_t = (B("Head")[F].mean(1) > 0.5) & ~tskin & ~tcloth & (tri_c.max(1) < 0.42) & ((fc[:, 1] > 1.2) | (fc[:, 2] < 0.0))
key = np.unique(np.round(v0, 4), axis=0, return_inverse=True)[1].ravel()      # one point across UV seams
nk = key.max() + 1


def spread(mask, all_=False):
    """Per vertex: is any (or every) triangle round it in the mask?"""
    cnt, tot = np.zeros(nk), np.zeros(nk)
    for i in range(3):
        np.add.at(cnt, key[F[:, i]], mask.astype(float))
        np.add.at(tot, key[F[:, i]], 1)
    r = cnt / np.maximum(tot, 1)
    return (r > 0.99 if all_ else r > 0)[key]


hair, cloth = spread(hair_t) & ((np.abs(v0[:, 0]) < 0.118) | spread(hair_t, True)), spread(tcloth)
bald_t = hair[F].all(1) | hair_t
print("hair", hair.sum(), "cloth", cloth.sum(), "of", len(v0))

# ------------------------------------------------------------------ reshape
CR, CRR = V(0, 1.19, 0.0), V(0.082, 0.1, 0.112)             # the skull under the hair


def skull(d):
    """The scalp seen from the skull's middle along d: a full forehead, a flat back, a ridge on top."""
    d = unit(np.atleast_2d(d) / CRR)
    q = d * CRR
    q[:, 2] *= np.where(d[:, 2] > 0, 1.1, 0.94)
    q[:, 1] += 0.003 * np.exp(-(q[:, 0] / 0.018) ** 2) * (d[:, 1] > 0) * d[:, 1]
    return CR + q


def on_bone(p, a, b):
    d = J[b] - J[a]
    return J[a] + d * np.clip(((p - J[a]) @ d) / (d @ d), 0, 1)[:, None]


def stoop(p, w):
    """The head hangs forward off the hump. w: how much of it each point follows."""
    return p + np.outer(w, V(0, -0.03, 0.034))


def reshape(p):
    p = p.copy()
    # the haircut collapses onto a bare skull
    p = np.where(hair[:, None], skull(p - CR), p)
    # starved limbs: pulled in round their bones, knobbly at the joints
    for a, b, k in (("Arm", "ForeArm", 0.74), ("ForeArm", "Hand", 0.76), ("Leg", "Foot", 0.8), ("UpLeg", "Leg", 0.9)):
        for sd in ("Left", "Right"):
            ax = on_bone(p, sd + a, sd + b)
            t = np.linalg.norm(ax - J[sd + a], axis=1) / np.linalg.norm(J[sd + b] - J[sd + a])
            thin = lerp(1.0, k, np.sin(np.pi * np.clip(t, 0.04, 0.96)) ** 0.6)
            keep = step(0.2, 0.26, p[:, 1]) if a == "Leg" else 1.0       # not the boots
            p += (ax - p) * ((1 - thin) * B(sd + a) * keep)[:, None]
    # hands grow into claws
    for sd, sx in (("Left", 1), ("Right", -1)):
        w, h = B(sd + "Hand"), J[sd + "Hand"]
        p += (p - h) * (0.2 * w)[:, None]
        p += V(sx * 0.004, -0.03, 0.0) * (step(0.55, 0.62, (h[1] - p[:, 1]) / 0.33) * w)[:, None]
    # hump and sunken chest
    torso = sum(B(n) for n in ("Spine", "Spine01", "Spine02", "LeftShoulder", "RightShoulder")) + B("neck") * 0.6
    y, z = p[:, 1].copy(), p[:, 2].copy()
    back = step(0.02, -0.06, z)
    p[:, 2] -= torso * 0.05 * np.exp(-((y - 0.985) / 0.075) ** 2) * back
    p[:, 1] += torso * 0.02 * np.exp(-((y - 1.0) / 0.06) ** 2) * back
    p[:, 2] -= torso * 0.018 * np.exp(-((y - 0.93) / 0.05) ** 2) * step(0.0, 0.05, z)
    # head: a longer hooked nose, heavy jaw, sunken cheeks, long ears that droop outward
    hw = B("Head")
    x, y, z = p[:, 0].copy(), p[:, 1].copy(), p[:, 2].copy()
    ax = np.abs(x)
    nose = hw * ~hair * step(0.108, 0.155, z) * np.exp(-(x / 0.03) ** 2)
    p[:, 2] += nose * -0.004
    p[:, 1] -= nose * 0.034
    jaw = hw * step(1.13, 1.085, y) * step(-0.02, 0.05, z)
    p[:, 2] += jaw * 0.014
    p[:, 1] -= jaw * 0.014
    p[:, 0] += jaw * np.sign(x) * 0.007 * step(0.01, 0.04, ax)
    p[:, 0] -= hw * np.sign(x) * 0.011 * np.exp(-((y - 1.135) / 0.022) ** 2) * np.exp(-((ax - 0.062) / 0.022) ** 2)
    e = np.clip((ax - 0.088) / 0.125, 0, 1) * hw * step(0.088, 0.13, ax) * ~hair
    p[:, 0] += np.sign(x) * e * 0.052
    p[:, 1] -= e ** 1.5 * 0.075
    p[:, 2] -= e * 0.03
    return stoop(p, hw + 0.45 * B("neck"))


v = reshape(v0)
grip = reshape(grip0)
hem = cloth & (v0[:, 1] < 0.37)                             # trouser hems hang uneven
ear = B("Head") * step(0.12, 0.15, np.abs(v0[:, 0])) * ~hair      # ears have bites out of them
for a in (v, grip):
    a[:, 1] += np.where(hem, -0.03 * np.clip(nz(v0, 46, 3.0) + 0.25, -0.5, 1.0), 0) + ear * nz(v0, 38, 1.0) * 0.022
    a[:, [0, 2]] += np.where(hem[:, None], nz(v0, 30, 9.0)[:, None] * 0.012, 0)


def normals(p):
    """Smooth across seams and facets, weighted by corner angle."""
    out = np.zeros((nk, 3))
    fn = unit(np.cross(p[F[:, 1]] - p[F[:, 0]], p[F[:, 2]] - p[F[:, 0]]))
    for i in range(3):
        a, b = unit(p[F[:, (i + 1) % 3]] - p[F[:, i]]), unit(p[F[:, (i + 2) % 3]] - p[F[:, i]])
        np.add.at(out, key[F[:, i]], fn * np.arccos(np.clip((a * b).sum(1), -1, 1))[:, None])
    return unit(out)[key]


volume = np.einsum("ij,ij->", v0[F[:, 0]], np.cross(v0[F[:, 1]], v0[F[:, 2]]))
FLIP = -1.0 if volume < 0 else 1.0                          # Godot winds triangles the other way round
n = np.where(hair[:, None], unit((v - stoop(CR[None], [1.0])) / CRR ** 2), normals(v) * FLIP)
ng = np.where(hair[:, None], n, normals(grip) * FLIP)

# ------------------------------------------------------------------ occlusion, then paint each texel
bvh = BVHTree.FromPolygons([tuple(p) for p in v], [tuple(f) for f in F.tolist()])
DIRS = []
for i in range(40):
    y = 1 - (i + 0.5) / 40
    r = math.sqrt(1 - y * y)
    DIRS.append(Vector((r * math.cos(i * 2.399963), y, r * math.sin(i * 2.399963))))
occ = np.zeros(nk)
for k, i in enumerate(np.unique(key, return_index=True)[1]):
    nn = Vector(n[i])
    q = nn.to_track_quat("Y", "X")
    occ[k] = sum(bvh.ray_cast(Vector(v[i]) + nn * 0.004, q @ d, 0.13)[0] is None for d in DIRS) / len(DIRS)
occ = occ[key]


def bake(A):
    """Vertex values spread over the texture, and which triangle each texel belongs to."""
    out, who = np.zeros((S, S, A.shape[1]), np.float32), np.full((S, S), -1, np.int32)
    P = uv * S - 0.5
    for t, (a, b, c) in enumerate(F):
        pa, pb, pc = P[a], P[b], P[c]
        lo = np.maximum(np.floor(np.minimum(np.minimum(pa, pb), pc)).astype(int) - 1, 0)
        hi = np.minimum(np.ceil(np.maximum(np.maximum(pa, pb), pc)).astype(int) + 2, S)
        den = (pb[1] - pc[1]) * (pa[0] - pc[0]) + (pc[0] - pb[0]) * (pa[1] - pc[1])
        if abs(den) < 1e-9 or (hi <= lo).any():
            continue
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0]), np.arange(lo[1], hi[1]))
        w0 = ((pb[1] - pc[1]) * (xs - pc[0]) + (pc[0] - pb[0]) * (ys - pc[1])) / den
        w1 = ((pc[1] - pa[1]) * (xs - pc[0]) + (pa[0] - pc[0]) * (ys - pc[1])) / den
        w2 = 1 - w0 - w1
        pad = 1.2 / max(math.sqrt(abs(den)), 1.0)
        low = np.minimum(np.minimum(w0, w1), w2)
        m = (low >= 0) | ((low > -pad) & (who[ys, xs] < 0))
        if m.any():
            yy, xx = ys[m], xs[m]
            out[yy, xx] = w0[m][:, None] * A[a] + w1[m][:, None] * A[b] + w2[m][:, None] * A[c]
            who[yy, xx] = t
    return out, who


M, who = bake(np.column_stack([v0, v, n, occ, B("Head"), B("LeftHand") + B("RightHand")]).astype(np.float32))
ok = who >= 0
Q = M[ok]
p0, p1, nn, ao, wh, whand = Q[:, 0:3], Q[:, 3:6], Q[:, 6:9], Q[:, 9], Q[:, 10], Q[:, 11]
src = T[ok]


def vnoise(p, s, seed):
    """Smooth noise for a few million points at once."""
    L = np.random.default_rng(seed).uniform(-1, 1, (32, 32, 32)).astype(np.float32)
    q = p * s + 100
    i = np.floor(q).astype(int)
    f = (q - i).astype(np.float32)
    f = f * f * (3 - 2 * f)
    r = 0
    for c in np.ndindex(2, 2, 2):
        w = np.prod([f[:, k] if c[k] else 1 - f[:, k] for k in range(3)], axis=0)
        r = r + w * L[(i[:, 0] + c[0]) % 32, (i[:, 1] + c[1]) % 32, (i[:, 2] + c[2]) % 32]
    return r


a1, a2, a3 = vnoise(p1, 13, 1), vnoise(p1, 42, 2), vnoise(p1, 130, 3)
veins = np.clip(1 - np.abs(vnoise(p1, 24, 4) + 0.35 * a2) / 0.085, 0, 1)
skin, wine = classes(src)
bald = bald_t[who[ok]]
skin = skin | bald
lum = src @ V(0.3, 0.59, 0.11)
face = (wh > 0.5) & (p0[:, 2] > 0.04) & ~bald
eye = face & (np.abs(p0[:, 0]) < 0.07) & ~skin & (p0[:, 1] > 1.135) & (p0[:, 1] < 1.18) & (src[:, 0] > 0.45) & (src[:, 1] > src[:, 2] * 1.6) & (src[:, 0] > src[:, 1] * 1.08)
tusk = (wh > 0.5) & (src[:, 0] > 0.6) & (src[:, 2] > 0.38) & (src[:, 0] > src[:, 1] * 1.02) & (p0[:, 1] < 1.17)


def tint(c, col, amount):
    return lerp(c, col, np.clip(amount, 0, 1)[:, None])


# skin: grey-olive hide, pale over the bones, dark in the hollows, raw ears and nose, burnt hands
RAW, SOOT = V(0.36, 0.15, 0.11), V(0.1, 0.085, 0.075)
detail = np.where(bald, 1.0, np.clip(lum / 0.66, 0.45, 1.25))
c = V(0.34, 0.335, 0.245) * ((1 + 0.2 * a1 + 0.13 * a2 + 0.08 * a3) * lerp(1.0, detail, 0.75))[:, None]
c = tint(c, V(0.5, 0.47, 0.36), step(0.8, 1.0, ao) * step(-0.1, 0.8, nn[:, 1]) * 0.5)
c = tint(c, RAW, np.clip(a1 * 0.8 + a2 * 0.5 - 0.3, 0, 0.5))
ears, nose = wh * step(0.11, 0.2, np.abs(p1[:, 0])), wh * step(0.15, 0.19, p1[:, 2] - 0.03)
c = tint(c, RAW * 1.1, np.minimum(ears * 0.45 + nose * 0.55, 0.7))
c = tint(c, V(0.16, 0.14, 0.13), veins * (0.2 + 0.35 * ears + 0.25 * bald))
c = tint(c, V(0.1, 0.085, 0.07), step(0.72, 0.25, ao) * 0.9)
socket = wh * np.exp(-(((np.abs(p0[:, 0]) - 0.037) / 0.024) ** 2 + ((p0[:, 1] - 1.158) / 0.017) ** 2)) * step(0.05, 0.08, p0[:, 2])
c = tint(c, V(0.05, 0.03, 0.03), np.minimum(socket * 1.1, 0.92))
c = tint(c, SOOT, np.maximum(whand * step(0.6, 0.5, p0[:, 1] + 0.03 * a1), 0.35 * whand) * 0.92)
c = tint(c, V(0.13, 0.11, 0.09), step(0.42, 0.24, p0[:, 1]) * (1 - wh) * (0.6 + 0.3 * a1))
# trousers: rotten grey-brown cloth, soaked at the hem; leather: near black with scuffs
cl = V(0.2, 0.165, 0.135) * (np.clip(lum / 0.24, 0.5, 1.5) * (1 + 0.3 * a1 + 0.22 * a2 + 0.16 * a3))[:, None]
cl = tint(cl, V(0.07, 0.05, 0.045), np.minimum(step(0.5, 0.33, p1[:, 1]) * 0.75 + np.clip(a1 - 0.25, 0, 1), 0.85))
le = V(0.15, 0.115, 0.09) * (np.clip(lum / 0.27, 0.35, 2.1) * (1 + 0.28 * a1 + 0.2 * a2 + 0.2 * a3))[:, None]
le = tint(le, V(0.3, 0.27, 0.23), np.clip(a3 * 0.7 + a2 * 0.5 - 0.35, 0, 0.45) * step(0.6, 0.95, ao))
shade = (0.35 + 0.65 * step(0.15, 0.85, ao))[:, None]
out = np.where(skin[:, None], c * 0.8, np.where(wine[:, None], cl, le) * shade)
out = np.where((face & ~skin & ~tusk)[:, None], V(0.045, 0.025, 0.025), out)         # eye rims, mouth line
out = np.where(tusk[:, None], V(0.42, 0.35, 0.21) * (0.75 + 0.35 * lum + 0.2 * a2)[:, None], out)
ball = np.exp(-(((np.abs(p0[:, 0]) - 0.041) / 0.0085) ** 2 + ((p0[:, 1] - 1.1585) / 0.0065) ** 2) ** 2)
glow = np.maximum(np.where(eye, 0.75, 0), ball * (face & ~skin))
out = tint(out, V(1.0, 0.62, 0.12), glow)

img, E = np.zeros_like(T), np.zeros((S, S), np.float32)
img[ok], E[ok] = np.clip(out, 0.012, 1), glow
# bleed colours past the edges of each piece, so distant copies don't show seams
pim, mask = Image.fromarray((img * 255).astype(np.uint8)), Image.fromarray((ok * 255).astype(np.uint8))
for r in (2, 6, 18, 60):
    bl = np.asarray(pim.filter(ImageFilter.GaussianBlur(r)), np.float32)
    bm = np.asarray(mask.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255
    cur, have = np.asarray(pim).copy(), np.asarray(mask) > 0
    m = ~have & (bm > 0.02)
    cur[m] = np.clip(bl[m] / bm[m][:, None], 0, 255)
    pim, mask = Image.fromarray(cur), Image.fromarray(((have | m) * 255).astype(np.uint8))
pim.save(os.path.join(OUT, "goblin_dark.png"))
Image.fromarray((E * 255).astype(np.uint8)).resize((1024, 1024), Image.BOX).save(os.path.join(OUT, "goblin_dark_glow.png"))

# ------------------------------------------------------------------ gear
GEAR = {}
SHELL = F[~(hair[F].all(1) & (np.einsum("ij,ij->i", np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]]) * FLIP, v[F].mean(1) - stoop(CR[None], [1.0])) <= 0))]
print("dropped", len(F) - len(SHELL), "folded scalp triangles")
LIMBS = [("Hips", "Spine02"), ("Spine02", "Spine01"), ("Spine01", "Spine"), ("Spine", "neck"), ("neck", "Head"), ("Head", "head_end")]
for sd in ("Left", "Right"):
    LIMBS += [(sd + a, sd + b) for a, b in (("Shoulder", "Arm"), ("Arm", "ForeArm"), ("ForeArm", "Hand"), ("UpLeg", "Leg"), ("Leg", "Foot"))]


def weigh(p, bones, soft):
    use = [s for s in LIMBS if s[0] in bones]
    D = np.stack([np.linalg.norm(p - on_bone(p, a, b), axis=1) for a, b in use], 1)
    w = np.exp(-(D - D.min(1, keepdims=True)) / soft)
    o = np.argsort(-w, 1)[:, :4]
    ww = np.take_along_axis(w, o, 1)
    ww[ww < 0.05] = 0
    ids = np.array([NAMES.index(a) for a, _ in use])[o]
    pad = ((0, 0), (0, 4 - ww.shape[1]))
    return np.pad(ids, pad), np.pad(ww / ww.sum(1, keepdims=True), pad)


def add(part, p, f, col, bones, soft=0.03):
    """A piece of gear that follows the named bones."""
    p = np.asarray(p, float)
    tri = []
    for q in f:
        tri += [q] if len(q) == 3 else [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
    tri = np.array(tri, int)
    ids, w = weigh(p, bones, soft)
    if bones == ("Head",):
        p = stoop(p, np.ones(len(p)))
    nrm = np.zeros_like(p)
    fn = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    for i in range(3):
        np.add.at(nrm, tri[:, i], fn)
    GEAR.setdefault(part, []).append((p, unit(nrm), np.clip(np.broadcast_to(col, p.shape), 0.01, 1), tri, ids, w))


def tone(p, base, a=0.25, s=40):
    return np.array(base) * (1 + a * nz(p, s) + a * 0.6 * nz(p, s * 3))[:, None]


def rust(p, base=(0.2, 0.19, 0.185)):
    return tint(tone(p, base, 0.2), V(0.27, 0.12, 0.055), np.minimum(nz(p, 26, 2) * 1.8 + 0.25, 0.9))


def orb(c_, r, u=12, w=9):
    p = [V(*c_) + V(*r) * V(math.sin(math.pi * j / w) * math.sin(2 * math.pi * i / u), math.cos(math.pi * j / w), math.sin(math.pi * j / w) * math.cos(2 * math.pi * i / u))
         for j in range(w + 1) for i in range(u)]
    return np.array(p), [(j * u + i, (j + 1) * u + i, (j + 1) * u + (i + 1) % u, j * u + (i + 1) % u) for j in range(w) for i in range(u)]


def horn(a, b, r, bend=(0, 0, 0), segs=7, rows=5):
    ax = unit(b - a)
    s = unit(np.cross(ax, V(0, 1, 0) if abs(ax[1]) < 0.9 else V(1, 0, 0)))
    t = np.cross(ax, s)
    p = [lerp(a, b, k / rows) + V(*bend) * math.sin(math.pi * k / rows) + (s * math.cos(q) + t * math.sin(q)) * r * (1 - (k / rows) ** 1.3)
         for k in range(rows) for q in np.linspace(0, 2 * math.pi, segs, endpoint=False)] + [b]
    f = [(k * segs + i, k * segs + (i + 1) % segs, (k + 1) * segs + (i + 1) % segs, (k + 1) * segs + i) for k in range(rows - 1) for i in range(segs)]
    return np.array(p), f + [((rows - 1) * segs + i, (rows - 1) * segs + (i + 1) % segs, rows * segs) for i in range(segs)]


ARMS = sum(B(sd + n) for sd in ("Left", "Right") for n in ("Arm", "ForeArm", "Hand"))[F].mean(1) > 0.5
SKULL = B("Head")[F].mean(1) > 0.4
TRUNK, NECKLESS = (BVHTree.FromPolygons([tuple(p) for p in v], [tuple(f) for f in F[~m].tolist()]) for m in (ARMS, SKULL))


def surface(c_, d, far, off, on=TRUNK):
    """The body's outside, found by looking back along d from far away, pushed out by off."""
    d = Vector(d).normalized()
    h = on.ray_cast(Vector(c_) + d * far, -d, far)[0]
    return np.array(h if h is not None else c_) + np.array(d) * off


def loop(y, z, u, off, tilt=0.0, sag=0.0, wob=0.0):
    """A line lying on the body all the way round at height y."""
    pts = []
    for a in np.linspace(0, 2 * math.pi, u, endpoint=False):
        up = tilt * math.cos(a) - sag * max(0, math.cos(a)) ** 2 + wob * math.sin(a * 5)
        pts.append(surface((0, y + up, z), (math.sin(a), 0, math.cos(a)), 0.3, off))
    pts = np.array(pts)
    for _ in range(2):
        pts = 0.5 * pts + 0.25 * (np.roll(pts, 1, 0) + np.roll(pts, -1, 0))
    return pts


def cord(part, pts, r, base, bones, w=6):
    u, p = len(pts), []
    for i in range(u):
        t = unit(pts[(i + 1) % u] - pts[i - 1])
        s = unit(np.cross(t, V(0, 1, 0)))
        q = np.cross(s, t)
        p += [pts[i] + (s * math.cos(a) + q * math.sin(a)) * r for a in np.linspace(0, 2 * math.pi, w, endpoint=False)]
    f = [(i * w + j, ((i + 1) % u) * w + j, ((i + 1) % u) * w + (j + 1) % w, i * w + (j + 1) % w) for i in range(u) for j in range(w)]
    add(part, p, f, tone(p, base, 0.4, 60), bones)


HIDE, IVORY = (0.13, 0.095, 0.07), (0.5, 0.44, 0.31)
CHEST, SHOULDER = ("Spine", "Spine01", "Spine02"), ("LeftShoulder", "LeftArm")
# a necklace of teeth and finger bones
ring = loop(0.995, 0.0, 30, 0.003, tilt=-0.035, sag=0.03)
cord("gear", ring, 0.0042, HIDE, CHEST)
for i in range(0, 30, 2):
    if math.cos(2 * math.pi * i / 30) > 0.25:
        L = 0.034 + 0.016 * rng.uniform() + (0.014 if i == 0 else 0)
        p, f = horn(ring[i] + V(0, 0, 0.004), ring[i] + V(rng.uniform(-0.006, 0.006), -L, 0.014), 0.0072, (0, 0, 0.006))
        add("gear", p, f, tone(p, IVORY, 0.3, 80), CHEST)
# a rusted plate with spikes, strapped on the left shoulder
sh = J["LeftArm"] + V(0.012, 0.018, -0.012)
p = []
for r in range(9):
    for i in range(15):
        a, b = lerp(-1.75, 1.75, i / 14), lerp(0.0, 1.35, r / 8)
        d = V(math.sin(b) * math.cos(a) * 0.95 + 0.25 * math.cos(b), math.cos(b) - 0.25 * math.sin(b) * math.cos(a), math.sin(b) * math.sin(a))
        p.append((sh + d * 0.074 * V(1.0, 0.8, 1.05), surface(sh, d, 0.12, 0.012, NECKLESS)))
far = np.array([np.clip(np.linalg.norm(q - sh), 0.055, 0.082) for _, q in p]).reshape(9, 15)
for _ in range(6):                                          # a beaten plate is smooth, whatever is under it
    e = np.pad(far, 1, "edge")
    far = np.maximum(far, 0.2 * (e[1:-1, 1:-1] + e[2:, 1:-1] + e[:-2, 1:-1] + e[1:-1, 2:] + e[1:-1, :-2]))
far[7:] += 0.006                                            # rolled, bitten edge
far += 0.002 * np.sin(np.arange(15) * 2.1 + np.arange(9)[:, None])
p = np.array([sh + unit(q - sh) * f_ for (q, _), f_ in zip(p, far.ravel())])
plate = p
add("gear", p, [(r * 15 + i, r * 15 + i + 1, (r + 1) * 15 + i + 1, (r + 1) * 15 + i) for r in range(8) for i in range(14)], rust(p), SHOULDER, 0.05)
for a, b, L in ((0.0, 0.35, 0.06), (-0.75, 0.7, 0.045), (0.75, 0.7, 0.05)):
    d = unit(V(math.sin(b) * math.cos(a) + 0.2, math.cos(b), math.sin(b) * math.sin(a)))
    at = plate[np.argmax(unit(plate - sh) @ d)] - d * 0.004
    p, f = horn(at, at + d * L, 0.013, (0, 0.006, 0))
    add("gear", p, f, rust(p, (0.24, 0.22, 0.2)), SHOULDER, 0.05)
strap = []
for t in np.linspace(0, 1, 44, endpoint=False):
    a = 0.85 - 2 * math.pi * t
    strap.append(surface((0, 0.985 - 0.13 * (0.5 - 0.5 * math.cos(2 * math.pi * t)), -0.02), (math.sin(a), 0, math.cos(a)), 0.3, 0.007))
cord("gear", np.array(strap), 0.0075, HIDE, CHEST)
# a rope belt with torn hides over the trousers, and somebody's skull
cord("gear", loop(0.715, -0.03, 34, 0.0075, wob=0.004), 0.0125, (0.16, 0.12, 0.085), ("Hips",))
for a0, a1, L, ph in ((-0.62, 0.55, 0.235, 0.0), (2.45, 3.85, 0.25, 2.0), (1.2, 1.75, 0.15, 4.0), (-1.8, -1.2, 0.17, 1.0)):
    nc, nr, p = 13, 8, []
    for r in range(nr):
        t = r / (nr - 1)
        for i in range(nc):
            s = i / (nc - 1)
            a = lerp(a0, a1, s)
            y = 0.715 - (L - 0.055 * abs(math.sin(s * 9 + ph)) - 0.035 * abs(math.sin(s * 23 + ph))) * t
            d = V(math.sin(a), 0, math.cos(a))
            q = surface((0, max(y, 0.62), -0.03), d, 0.3, 0.016)
            p.append(V(q[0], y, q[2]) + d * (0.02 * t + 0.007 * math.sin(s * 14 + t * 3 + ph)))
    p = np.array(p)
    col = tint(tone(p, (0.17, 0.13, 0.1), 0.45, 34), V(0.05, 0.035, 0.03), np.repeat(np.linspace(0, 1, nr), nc) ** 1.5 * 0.7)
    add("gear", p, [(r * nc + i, (r + 1) * nc + i, (r + 1) * nc + i + 1, r * nc + i + 1) for r in range(nr - 1) for i in range(nc - 1)], col, ("Hips", "LeftUpLeg", "RightUpLeg"), 0.09)
out_, across = V(0.5, 0, 0.86), V(0.86, 0, -0.5)
at = surface((0.055, 0.7, -0.03), out_, 0.3, 0.03)
p, f = orb(at, (0.027, 0.031, 0.03), 26, 18)
q = p - at
q = np.where((q[:, 1] < -0.008)[:, None], q * V(0.72, 1.15, 0.8), q)
fx, fy = q @ across, q[:, 1]
holes = np.exp(-(((np.abs(fx) - 0.0105) / 0.0075) ** 2 + ((fy - 0.001) / 0.0085) ** 2)) + np.exp(-((fx / 0.004) ** 2 + ((fy + 0.013) / 0.006) ** 2))
holes = np.clip(holes, 0, 1) * (q @ out_ > 0.005)
p = at + q - np.outer(holes * 0.007, out_)
add("gear", p, f, tint(tone(p, IVORY, 0.2, 60), V(0.03, 0.02, 0.02), holes), ("Hips",))
# rags wound round the forearms
for sd, start, turns in (("Left", 0.18, 4.6), ("Right", 0.42, 3.2)):
    a, b, N = J[sd + "ForeArm"], J[sd + "Hand"], 74
    ax = unit(b - a)
    s = unit(np.cross(ax, V(0, 0, 1)))
    t, p = np.cross(ax, s), []
    for e in range(2):
        for k in np.linspace(0, 1, N):
            an = 2 * math.pi * turns * k
            p.append(surface(lerp(a, b, lerp(start, 0.93, k)) + ax * (e - 0.5) * 0.024, s * math.cos(an) + t * math.sin(an), 0.09, 0.0035 + 0.002 * e, bvh))
    p = np.array(p)
    add("gear", p, [(i, i + 1, N + i + 1, N + i) for i in range(N - 1)], tone(p, (0.25, 0.2, 0.145), 0.45, 50), (sd + "ForeArm",))
# crooked tusks and teeth out of the lower jaw (these are measured on the finished face)
for x, L, rr, lean in ((-0.034, 0.036, 0.0066, -0.004), (0.031, 0.028, 0.006, 0.006), (-0.016, 0.014, 0.0038, 0.002), (0.013, 0.017, 0.004, -0.003), (0.045, 0.013, 0.0036, 0.003)):
    q = surface((x, 1.046, 0.06), (x * 5, 0, 1), 0.3, -0.002) - V(0, -0.03, 0.034)
    p, f = horn(q, q + V(lean, L, 0.007), rr, (0, 0, 0.004))
    add("gear", p, f, tint(tone(p, (0.5, 0.42, 0.26), 0.3, 90), V(0.16, 0.1, 0.06), 1 - (p[:, 1] - q[1]) / L * 1.6), ("Head",))
# bare scalp just under the flattened one, so no gap shows
p, f = orb((0, 0, 0), (1, 1, 1), 20, 14)
p = CR + (skull(p) - CR) * 0.985
keep = [q for q in f if p[list(q)][:, 1].mean() > 1.185]
add("gear", p, keep, tone(p, (0.265, 0.257, 0.19), 0.16, 30), ("Head",))
# the lank hair left on a bald head
for i in range(26):
    a = lerp(1.75, 2 * math.pi - 1.75, (i + 0.5) / 26) + rng.uniform(-0.08, 0.08)
    d = V(math.sin(a), 0, math.cos(a))
    L, wd, p = rng.uniform(0.07, 0.15), rng.uniform(0.0045, 0.008), []
    side, top = V(d[2], 0, -d[0]), rng.uniform(0.02, 0.055)
    for k in range(6):
        t = k / 5
        q = skull(V(d[0] * 0.082, top, d[2] * 0.105))[0] * V(1.03, 1, 1.03) - V(0, L * t, 0) + d * 0.02 * math.sin(t * 2.2) + side * 0.006 * math.sin(t * 6 + i)
        half = wd * (0.25 if k == 0 else 1 - 0.85 * t)
        p += [q - side * half, q + side * half]
    add("gear", p, [(k * 2, k * 2 + 1, k * 2 + 3, k * 2 + 2) for k in range(5)], tone(p, (0.07, 0.06, 0.055), 0.3, 50), ("Head",))
# Skrag's crown: iron thorns with ember-hot tips
for i in range(9):
    a = 2 * math.pi * i / 9
    d = V(math.sin(a), 0, math.cos(a))
    q = CR + V(d[0] * 0.088, 0.052, d[2] * 0.104)
    p, f = horn(q, q + d * 0.022 + V(0, 0.075 if i % 2 == 0 else 0.05, 0), 0.0115, d * 0.012)
    add("crown", p, f, tint(rust(p, (0.12, 0.1, 0.1)), V(1.0, 0.36, 0.05), np.clip((p[:, 1] - q[1]) / 0.06, 0, 1) ** 1.5), ("Head",))
cord("crown", np.array([CR + V(math.sin(a) * 0.088, 0.05, math.cos(a) * 0.104) for a in np.linspace(0, 2 * math.pi, 26, endpoint=False)]), 0.0085, (0.11, 0.09, 0.09), ("Head",))


# ------------------------------------------------------------------ write
def R(a, k=5):
    return np.round(np.asarray(a, float).ravel(), k).tolist()


data = {"idx": SHELL.ravel().tolist(), "v": R(v), "n": R(n, 4), "grip": R(grip), "grip_n": R(ng, 4), "gear": {}}
for part, items in GEAR.items():
    off, o = 0, {k: [] for k in "vncibw"}
    for p, nrm, col, tri, ids, w in items:
        o["v"] += R(p)
        o["n"] += R(nrm, 4)
        o["c"] += R(np.column_stack([col, np.ones(len(col))]), 4)
        o["i"] += (tri + off).ravel().tolist()
        o["b"] += ids.ravel().tolist()
        o["w"] += R(w, 4)
        off += len(p)
    data["gear"][part] = o
    print(part, len(o["i"]) // 3, "tris")
json.dump(data, open(os.path.join(OUT, "goblin_dark.json"), "w"))
