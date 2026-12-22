"""The crypt's dead: withered bodies and grave clothes on the skeletons' rig, for scripts/dead_model.gd.

Run with `pip install bpy scikit-image`:
    python build_dead.py ../bones/ghoul_joints.json OUTDIR
Writes barrow_dead.glb: one rig and one mesh per part (body_gaunt, body_bulk, rags, wraps, shackles,
gown, robe, hood, hair, mantle, crown, apron). Which creature wears what is in data/enemies.json "dead".

Bodies are sculpted as distance fields (rounded cones blended together, with hollows carved out),
turned into a mesh, thinned, painted by vertex colour and weighted smoothly to the rig. Clothes are
sheets laid over the body's surface. Coordinates: Blender axes, metres, the body faces -Y, its left is +X.
"""
import json, math, os, sys
import numpy as np
try:
    import bpy
    from mathutils import Vector, noise
except ImportError:          # art-src/bosses only borrows the sculpting code, which needs neither
    bpy = None
from skimage.measure import marching_cubes

JFILE, OUT = sys.argv[-2], sys.argv[-1]
os.makedirs(OUT, exist_ok=True)
RAW = json.load(open(JFILE))
J = {n: np.array([d["p"][0], -d["p"][2], d["p"][1]]) for n, d in RAW.items() if "Chain" not in n}
PAR = {n: RAW[n]["parent"] for n in J}
RNG = np.random.default_rng(7)
V = lambda *a: np.array(a, float)


# ------------------------------------------------------------------ distance fields
class Field:
    """A grid over the left half of the body (mirrored later), filled one local box at a time."""

    def __init__(self, lo, hi, h):
        self.lo, self.h = np.array(lo, float), h
        self.n = np.ceil((np.array(hi) - self.lo) / h).astype(int) + 1
        self.d = np.full(self.n, 0.5, np.float32)

    def _box(self, lo, hi):
        a = np.clip(np.floor((lo - self.lo) / self.h).astype(int), 0, self.n)
        b = np.clip(np.ceil((hi - self.lo) / self.h).astype(int) + 1, 0, self.n)
        if (b <= a).any():
            return None, None
        ax = [np.arange(a[i], b[i], dtype=np.float32) * self.h + self.lo[i] for i in range(3)]
        return tuple(slice(a[i], b[i]) for i in range(3)), np.stack(np.meshgrid(*ax, indexing="ij"), -1)

    def put(self, lo, hi, fn, k, cut):
        s, p = self._box(lo - 0.09, hi + 0.09)
        if s is None:
            return
        e, o = fn(p).astype(np.float32), self.d[s]
        if cut:                      # smooth subtraction
            t = np.clip(0.5 - 0.5 * (o + e) / k, 0, 1)
            self.d[s] = o * (1 - t) - e * t + k * t * (1 - t)
        else:                        # smooth union
            t = np.clip(0.5 + 0.5 * (o - e) / k, 0, 1)
            self.d[s] = o * (1 - t) + e * t - k * t * (1 - t)

    def cone(self, a, b, ra, rb, k=0.02, cut=False, squash=None):
        """Rounded cone from a to b. squash=(axis, amount) flattens it along a unit axis."""
        a, b = np.array(a, float), np.array(b, float)
        r = max(ra, rb)

        def fn(p):
            ab, ap = b - a, p - a
            t = np.clip((ap @ ab) / max(ab @ ab, 1e-9), 0, 1)[..., None]
            q = ap - ab * t
            if squash is not None:
                ax = np.array(squash[0], float)
                q = q + ax * ((q @ ax)[..., None]) * (1 / squash[1] - 1)
            return np.linalg.norm(q, axis=-1) - (ra + (rb - ra) * t[..., 0])
        self.put(np.minimum(a, b) - r, np.maximum(a, b) + r, fn, k, cut)

    def ball(self, c, r, k=0.02, cut=False):
        c, r = np.array(c, float), np.array(r if np.ndim(r) else (r, r, r), float)

        def fn(p):
            q = (p - c) / r
            l = np.linalg.norm(q, axis=-1)
            return l * (l - 1.0) / np.maximum(np.linalg.norm(q / r, axis=-1), 1e-6)
        self.put(c - r, c + r, fn, k, cut)

    def at(self, p):
        """Trilinear distance at points (mirrored to the left half)."""
        q = np.array(p, float).reshape(-1, 3).copy()
        q[:, 0] = np.abs(q[:, 0])
        g = np.clip((q - self.lo) / self.h, 0, self.n - 1.001)
        i = g.astype(int)
        f = g - i
        out = 0
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                    out = out + w * self.d[i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz]
        return out

    def mesh(self):
        v, f, _, _ = marching_cubes(self.d, 0.0, spacing=(self.h,) * 3)
        return v + self.lo, f


def lerp(a, b, t):
    return a + (b - a) * t


HEAD, TOP = J["Head"], J["HeadTop_End"]
HC = lerp(HEAD, TOP, 0.55)            # the middle of the skull
HK = np.linalg.norm(TOP - HEAD) / 0.177


def hd(x, y, z):
    return HC + V(x, y, z) * HK


def sculpt(fat):
    """The left half of a body. fat 0 is the gaunt dead, 1 the bulky brutes."""
    F = Field((-0.03, -0.42, -0.03), (1.52, 0.36, 2.03), 0.0065)
    g = 1.0 + 1.05 * fat              # limb thickness
    hips, sp, sp1, sp2, neck = (J[n] for n in ("Hips", "Spine", "Spine1", "Spine2", "Neck"))
    bk = V(0, 1, 0)
    # torso: a rib barrel, a starved waist, a hip girdle
    chest = lerp(sp1, neck, 0.42)
    F.ball(chest + V(0, 0.005, 0), (0.155 + 0.07 * fat, 0.108 + 0.05 * fat, 0.2), 0.03)
    F.ball(chest + V(0.09, 0.03, 0.09), (0.095 + 0.04 * fat, 0.075 + 0.03 * fat, 0.09), 0.05)
    # the slope from neck to shoulder, and the flat upper chest under the collar bones
    F.cone(neck + V(0, 0.015, -0.05), J["LeftArm"] + V(-0.05, 0.005, 0.0), 0.058 + 0.03 * fat, 0.045 + 0.025 * fat, 0.045)
    F.cone(V(0.02, -0.035 - 0.05 * fat, neck[2] - 0.11), V(0.2, -0.015 - 0.03 * fat, J["LeftArm"][2] - 0.045), 0.05, 0.045 + 0.02 * fat, 0.045)
    F.cone(hips + V(0, 0.015, 0.02), chest, 0.075 + 0.1 * fat, 0.09 + 0.08 * fat, 0.05)
    F.ball(hips + V(0.045, 0.01, 0.0), (0.095 + 0.05 * fat, 0.085 + 0.05 * fat, 0.08), 0.04)
    if fat:
        F.ball(lerp(hips, sp1, 0.45) + V(0, -0.1, 0.0), (0.235, 0.2, 0.2), 0.07)      # the gut
        F.ball(chest + V(0.09, -0.115, -0.02), (0.1, 0.06, 0.075), 0.04)
    else:
        F.ball(lerp(hips, sp1, 0.55) + V(0, -0.135, 0.02), (0.12, 0.085, 0.12), 0.05, cut=True)   # hollow belly
        for i in range(7):                                                              # ribs
            z = chest[2] + 0.115 - i * 0.047
            w = 0.152 * math.sqrt(max(0.05, 1 - ((z - chest[2]) / 0.215) ** 2))
            pts = [V(w * math.sin(a), 0.005 - (w * 0.72) * math.cos(a), z - 0.035 * math.cos(a)) + V(0, chest[1], 0)
                   for a in np.linspace(0.28, 2.75, 9)]
            for a, b in zip(pts, pts[1:]):
                F.cone(a, b, 0.0085, 0.0085, 0.011)
        F.cone(hips + V(0.085, -0.055, 0.065), hips + V(0.125, 0.0, 0.085), 0.018, 0.02, 0.02)   # hip bone
    spine = [hips, sp, sp1, sp2, neck]                                                 # knobs of the spine
    for a, b in zip(spine, spine[1:]):
        for t in (0.0, 0.33, 0.66):
            p = lerp(a, b, t)
            F.ball(V(0, chest[1] + 0.108 + 0.065 * fat - 0.05 * abs(p[2] - chest[2]) / 0.4 * (1 - fat), p[2]), (0.014, 0.02, 0.016), 0.016)
    # neck and collar bones
    F.cone(neck + V(0, 0.02, -0.04), HEAD + V(0, 0.012, 0.03), 0.052 * g, 0.043 * g, 0.03)
    F.cone(neck + V(0.02, -0.055, -0.045), hd(0.045, 0.01, -0.06), 0.012, 0.012, 0.014)
    F.cone(neck + V(0.012, -0.07 - 0.05 * fat, -0.055), J["LeftArm"] + V(-0.03, -0.035, 0.035), 0.013 * g, 0.015 * g, 0.016)
    # skull: narrow face, heavy brow, high cheeks
    F.ball(hd(0, 0.012, 0.03), (0.076 * HK, 0.096 * HK, 0.083 * HK), 0.02)
    F.ball(hd(0, -0.035, -0.03), (0.057 * HK, 0.062 * HK, 0.065 * HK), 0.03)
    F.cone(hd(0.0, -0.088, 0.032), hd(0.056, -0.06, 0.03), 0.015 * HK, 0.013 * HK, 0.012)
    F.cone(hd(0.026, -0.082, -0.022), hd(0.066, -0.03, -0.008), 0.013 * HK, 0.012 * HK, 0.012)
    F.ball(hd(0.055, -0.035, -0.052), 0.022 * HK, 0.018, cut=True)                      # sunken cheek
    F.ball(hd(0.055, 0.03, 0.028), 0.02 * HK, 0.025, cut=True)                          # temple
    F.ball(hd(0.031, -0.096, 0.004), (0.021 * HK, 0.026 * HK, 0.017 * HK), 0.008, cut=True)     # eye socket
    F.cone(hd(0, -0.094, 0.012), hd(0, -0.105, -0.018), 0.008 * HK, 0.009 * HK, 0.008)  # bridge of a rotted nose
    F.ball(hd(0.0085, -0.112, -0.026), (0.0075 * HK, 0.012 * HK, 0.012 * HK), 0.005, cut=True)
    jaw = 0.012 if not fat else 0.004                                                   # a jaw that hangs open
    F.cone(hd(0.052, -0.005, -0.05), hd(0.042, -0.05, -0.088 - jaw), 0.016 * HK, 0.015 * HK, 0.014)
    F.cone(hd(0.042, -0.05, -0.088 - jaw), hd(0, -0.088, -0.1 - jaw), 0.015 * HK, 0.019 * HK, 0.012)
    F.ball(hd(0, -0.085, -0.064 - jaw * 0.5), (0.036 * HK, 0.042 * HK, 0.017 * HK), 0.007, cut=True)      # mouth
    F.cone(hd(0.073, 0.012, 0.0), hd(0.098, 0.04, 0.03), 0.013 * HK, 0.004, 0.01, squash=(V(1, 0.4, 0) / 1.077, 0.5))   # torn ear
    # arms
    sh, el, wr = J["LeftArm"], J["LeftForeArm"], J["LeftHand"]
    F.cone(J["LeftShoulder"] + V(0, 0.01, -0.03), sh, 0.05 * g, 0.048 * g, 0.05)
    F.ball(sh + V(0.01, 0, 0), 0.05 * g, 0.03)
    F.cone(J["LeftShoulder"] + V(0.03, 0.075 + 0.05 * fat, -0.01), J["LeftShoulder"] + V(-0.03, 0.118 + 0.05 * fat, -0.15), 0.026, 0.016, 0.03)   # shoulder blade
    F.cone(sh, el, 0.034 * g, 0.026 * g, 0.03)
    F.cone(lerp(sh, el, 0.2) + V(0, -0.014 * g, 0), lerp(sh, el, 0.75) + V(0, -0.012 * g, 0), 0.024 * g, 0.014 * g, 0.025)
    F.ball(el + V(0, 0.012, 0), 0.032 * g, 0.018)
    F.cone(el + V(0.03, 0, 0), lerp(el, wr, 0.4), 0.032 * g, 0.034 * g, 0.03)
    F.cone(lerp(el, wr, 0.35), wr, 0.03 * g, 0.021 * g, 0.02)
    F.cone(lerp(el, wr, 0.1) + V(0, 0.018, 0.006), wr + V(0, 0.012, 0.004), 0.013 * g, 0.012 * g, 0.012)
    F.ball(wr + V(0, 0.01, 0.012), 0.022 * g, 0.014)
    # hands: long bony fingers ending in claws
    hg = 1.0 + 0.6 * fat
    for f in ("Index", "Middle", "Ring"):
        p = [J["LeftHand%s%d" % (f, i)] for i in (1, 2, 3, 4)]
        F.cone(lerp(wr, p[0], 0.08), p[0], 0.019 * hg, 0.019 * hg, 0.022, squash=(V(0, 0, 1), 0.85))
        for i in range(3):
            F.ball(p[i], 0.0195 * hg, 0.01)
            F.cone(p[i], p[i + 1] if i < 2 else lerp(p[2], p[3], 0.45), 0.0155 * hg, 0.0135 * hg, 0.008)
    p = [J["LeftHandThumb%d" % i] for i in (1, 2, 3, 4)]
    F.cone(wr + V(0.02, -0.01, -0.01), p[0], 0.021 * hg, 0.021 * hg, 0.02)
    for i in range(3):
        F.ball(p[i], 0.019 * hg, 0.01)
        F.cone(p[i], p[i + 1] if i < 2 else lerp(p[2], p[3], 0.45), 0.016 * hg, 0.0135 * hg, 0.008)
    # legs
    th, kn, an, ball = J["LeftUpLeg"], J["LeftLeg"], J["LeftFoot"], J["LeftToeBase"]
    F.cone(th + V(0, 0.01, 0.0), lerp(th, kn, 0.55), 0.068 * g, 0.045 * g, 0.045)
    F.cone(lerp(th, kn, 0.5), kn, 0.045 * g, 0.034 * g, 0.03)
    F.cone(lerp(th, kn, 0.1) + V(0.03, -0.03, 0), kn + V(0.012, -0.03, 0.05), 0.026 * g, 0.014 * g, 0.03)
    F.ball(kn + V(0, -0.026, 0.0), (0.034 * g, 0.026 * g, 0.038 * g), 0.018)
    F.cone(kn, an, 0.034 * g, 0.023 * g, 0.03)
    F.cone(lerp(kn, an, 0.12) + V(0, 0.028, 0), lerp(kn, an, 0.6) + V(0, 0.014, 0), 0.03 * g, 0.014 * g, 0.03)
    F.cone(lerp(kn, an, 0.05) + V(0, -0.024, 0), an + V(0, -0.014, 0.02), 0.012, 0.011, 0.012)
    F.ball(an + V(0.018, 0.002, 0), 0.026 * hg, 0.014)
    F.ball(an + V(0, 0.05, -0.085), (0.034 * hg, 0.042 * hg, 0.032), 0.03)
    F.cone(an + V(0, 0.02, -0.06), ball + V(0, 0.0, 0.032), 0.036 * hg, 0.027 * hg, 0.03)
    d = (J["LeftToe_End"] - ball) / np.linalg.norm(J["LeftToe_End"] - ball)
    sd = V(-d[1], d[0], 0)
    for i in range(5):
        o = (i - 2) * 0.021 * hg
        a = ball + sd * o * 0.95 + V(0, 0, 0.026) + d * (0.0 - abs(i - 1.5) * 0.006)
        b = a + d * (0.085 - abs(i - 1.3) * 0.012) + sd * o * 0.25 + V(0, 0, -0.008)
        F.cone(a, b, 0.0145 * hg, 0.0115 * hg, 0.012)
    np.clip(F.d, -0.5, 0.5, out=F.d)
    return F


# ------------------------------------------------------------------ meshes
PARTS = {}      # name -> list of (verts, faces, colours, material, bone or None, weight softness)


def add(part, v, f, c, mat, bone=None, soft=0.03, hang=0.0):
    PARTS.setdefault(part, []).append((np.asarray(v, float), [tuple(int(i) for i in q) for q in f], np.asarray(c, float), mat, bone, soft, hang))


def nz(p, s):
    return np.array([noise.noise(Vector(q) * s) for q in p])


def thin(v, f, tris):
    """Decimate a dense triangle mesh with Blender."""
    me = bpy.data.meshes.new("t")
    me.from_pydata(v.tolist(), [], f.tolist())
    ob = bpy.data.objects.new("t", me)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    m = ob.modifiers.new("s", "SMOOTH"); m.factor = 0.5; m.iterations = 2
    m = ob.modifiers.new("d", "DECIMATE"); m.ratio = min(1.0, tris / len(f))
    me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    v2 = np.array([x.co for x in me2.vertices])
    f2 = np.array([[i for i in p.vertices] for p in me2.polygons if len(p.vertices) == 3])
    bpy.data.objects.remove(ob)
    return v2, f2


def normals(v, f):
    n = np.zeros_like(v)
    fn = np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    for i in range(3):
        np.add.at(n, f[:, i], fn)
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def spike(a, b, r, segs=6, bend=V(0, 0, 0)):
    """A curved cone from a to b."""
    ax = (b - a) / np.linalg.norm(b - a)
    s = np.cross(ax, V(0, 0, 1) if abs(ax[2]) < 0.9 else V(1, 0, 0)); s /= np.linalg.norm(s)
    t = np.cross(ax, s)
    v, f = [], []
    for k in range(3):
        c = lerp(a, b, k / 3) + bend * math.sin(math.pi * k / 3)
        for i in range(segs):
            w = 2 * math.pi * i / segs
            v.append(c + (s * math.cos(w) + t * math.sin(w)) * r * (1 - k / 3.4))
    v.append(b)
    for k in range(2):
        for i in range(segs):
            j = (i + 1) % segs
            f += [(k * segs + i, k * segs + j, (k + 1) * segs + j), (k * segs + i, (k + 1) * segs + j, (k + 1) * segs + i)]
    f += [(2 * segs + i, 2 * segs + (i + 1) % segs, 3 * segs) for i in range(segs)]
    return np.array(v), f


def orb(c, r, u=10, w=7):
    r = np.array(r if np.ndim(r) else (r, r, r), float)
    v = [c + r * V(math.sin(math.pi * j / w) * math.cos(2 * math.pi * i / u), math.sin(math.pi * j / w) * math.sin(2 * math.pi * i / u), math.cos(math.pi * j / w))
         for j in range(w + 1) for i in range(u)]
    f = [(j * u + i, (j + 1) * u + i, (j + 1) * u + (i + 1) % u, j * u + (i + 1) % u) for j in range(w) for i in range(u)]
    return np.array(v), f


def body(name, F, tris, fat):
    v, f = F.mesh()
    # keep the left half, close it on the middle plane, mirror
    v[:, 0] = np.maximum(v[:, 0], 0.0)
    keep = ~((v[f][:, :, 0] <= 1e-6).all(1))
    v, f = thin(v, f[keep], tris // 2)
    v[np.abs(v[:, 0]) < 0.004, 0] = 0.0
    n0 = len(v)
    v = np.concatenate([v, v * V(-1, 1, 1)])
    f = np.concatenate([f, f[:, ::-1] + n0])
    mid = np.where(np.abs(v[:n0, 0]) < 1e-9)[0]
    remap = np.arange(len(v)); remap[mid + n0] = mid
    f = remap[f]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    f = f[np.unique(np.sort(f, 1), axis=0, return_index=True)[1]]        # no face twice on the middle plane
    assert np.einsum("ij,ij->", v[f[:, 0]], np.cross(v[f[:, 1]], v[f[:, 2]])) > 0, "body is inside out"
    n = normals(v, f)
    # paint: pale stretched skin on the high points, dark in the hollows, stained hands and feet
    occ = np.clip(F.at(v + n * 0.03) / 0.03, 0, 1) * 0.6 + np.clip(F.at(v + n * 0.075) / 0.075, 0, 1) * 0.4
    thinskin = np.clip(-F.at(v - n * 0.03) / 0.03, 0, 1)
    skin, pale, deep, sore = V(0.29, 0.32, 0.21), V(0.6, 0.58, 0.42), V(0.05, 0.045, 0.04), V(0.24, 0.085, 0.07)
    n1, n2 = nz(v, 7.0), nz(v + 5.0, 24.0)
    c = np.repeat(skin[None], len(v), 0) * (1 + 0.16 * n1 + 0.1 * n2)[:, None]
    up = np.clip((occ - 0.8) / 0.2, 0, 1) ** 1.5 * (1.25 - 0.6 * thinskin)
    c = lerp(c, pale, np.clip(up, 0, 0.8)[:, None])
    c = lerp(c, deep, (np.clip((0.86 - occ) / 0.5, 0, 1) * 0.95)[:, None])
    c = lerp(c, sore, (np.clip((n1 * 0.7 + n2 * 0.6 - 0.36) * 3.0, 0, 0.6))[:, None])
    ends = np.maximum(np.clip((np.abs(v[:, 0]) - 0.9) / 0.35, 0, 1), np.clip((0.22 - v[:, 2]) / 0.22, 0, 1))
    c = lerp(c, V(0.13, 0.11, 0.1), (ends * 0.72)[:, None])
    for q, r, col in ((hd(0.031, -0.09, 0.004), 0.034, V(0.03, 0.022, 0.02)), (hd(0, -0.09, -0.068), 0.044, V(0.07, 0.02, 0.018)), (hd(0.006, -0.11, -0.024), 0.016, V(0.04, 0.02, 0.02))):
        m = v * V(1, 1, 1); m[:, 0] = np.abs(m[:, 0])
        c = lerp(c, col, (np.clip(1.5 - np.linalg.norm(m - q, axis=1) / (r * HK), 0, 1) * 0.95)[:, None])
    add(name, v, f, np.clip(c, 0, 1), "Skin")
    hg = 1.0 + 0.6 * fat
    claw = V(0.09, 0.075, 0.06)
    jaw = 0.012 if not fat else 0.004
    for sx in (1, -1):
        m = V(sx, 1, 1)
        for fi in ("Index", "Middle", "Ring", "Thumb"):
            a, b = J["LeftHand%s3" % fi], J["LeftHand%s4" % fi]
            vv, ff = spike(lerp(a, b, 0.4), b + V(0, 0, -0.02), 0.0145 * hg, bend=V(0, 0, 0.012))
            add(name, vv * m, ff if sx > 0 else [q[::-1] for q in ff], np.repeat(claw[None], len(vv), 0), "Skin", ("Left" if sx > 0 else "Right") + "Hand" + fi + "3")
        ey, ef = orb(hd(0.031, -0.079, 0.004) * m, 0.0125 * HK)
        add(name, ey, ef, np.ones((len(ey), 3)), "Eye", "Head")
        for i in range(4):                                          # teeth, long and uneven
            x = 0.005 + i * 0.0095
            y = -0.101 + (x / 0.04) ** 2 * 0.03
            for top in (True, False):
                L = (0.016 if i == 2 else 0.011) * (1 + 0.35 * RNG.uniform(-1, 1))
                z0 = -0.047 if top else -0.082 - jaw
                a = hd(x, y + (0 if top else 0.006), z0) * m
                vv, ff = spike(a, a + V(0, 0, -L if top else L) * HK, 0.0047 * HK, 5)
                add(name, vv, ff, np.repeat(V(0.52, 0.45, 0.28)[None], len(vv), 0), "Skin", "Head")


def reach(F, c, d, far=0.45, start=0.0):
    """How far the body's surface lies from c along unit direction d (outermost hit)."""
    t = np.linspace(far, start, 90)
    s = F.at(c + d * t[:, None])
    hit = np.where(s < 0)[0]
    return t[hit[0]] if len(hit) else start


def sheet(part, rows, closed, mat, base, soft=0.07, bone=None, dirty=0.6, hang=0.0):
    """A cloth sheet from rows of points. Colour darkens in folds and toward the hem (last row)."""
    g = np.array(rows)
    nr, nc = g.shape[:2]
    v = g.reshape(-1, 3)
    f = []
    for r in range(nr - 1):
        for i in range(nc if closed else nc - 1):
            j = (i + 1) % nc
            f.append((r * nc + i, r * nc + j, (r + 1) * nc + j, (r + 1) * nc + i))
    # folds: how far a point stands out from its neighbours in the row
    pv, nx = np.roll(g, 1, 1), np.roll(g, -1, 1)
    out = np.linalg.norm(g[..., :2], axis=-1) - 0.5 * (np.linalg.norm(pv[..., :2], axis=-1) + np.linalg.norm(nx[..., :2], axis=-1))
    fold = np.clip(out / 0.006, -1, 1).reshape(-1)
    down = np.repeat(np.linspace(0, 1, nr), nc)
    c = np.repeat(np.array(base)[None], len(v), 0) * (1 + 0.28 * fold + 0.2 * nz(v, 9) + 0.12 * nz(v, 31))[:, None]
    c = lerp(c, V(0.07, 0.055, 0.045), (np.clip(down ** 2.2 * dirty + 0.35 * nz(v + 3, 6), 0, 0.85))[:, None])
    add(part, v, f, np.clip(c, 0.01, 1), mat, bone, soft, hang)


def tatter(i, n, amt, seed=0.0):
    """A ragged hem: how much higher the cloth ends at column i."""
    a = i / n
    return amt * (0.55 * abs(math.sin(a * 23 + seed)) + 0.45 * abs(math.sin(a * 57 + seed * 2.1)) ** 2)


def skirt(part, F, z0, z1, flare, base, folds=11, depth=0.018, rag=0.12, off=0.012, open_=None, n=72, rows=12, seed=0.0, mat="Cloth"):
    out = []
    for r in range(rows):
        t = r / (rows - 1)
        row = []
        cols = np.linspace(0, 2 * math.pi, n, endpoint=False) if open_ is None else np.linspace(open_[0], open_[1], n)
        for i, a in enumerate(cols):
            zb = z1 + tatter(i, n, rag, seed)
            z = lerp(z0, zb, t)
            d = V(math.sin(a), -math.cos(a), 0)
            c = V(0, J["Hips"][1] * 0.6, 0)
            zz = max(z, J["LeftUpLeg"][2] - 0.02)
            rr = reach(F, V(c[0], c[1], zz), d, 0.42, 0.05) + off
            rr = rr + flare * t ** 1.2 + depth * min(1, t * 2.2) * math.sin(a * folds + 0.7 * math.sin(a * 3 + seed))
            row.append(c + d * rr + V(0, 0, z))
        out.append(row)
    # even the waist out so the cloth hangs instead of shrink-wrapping
    g = np.array(out)
    for _ in range(3):
        g[1:] = 0.5 * g[1:] + 0.25 * (np.roll(g, 1, 1)[1:] + np.roll(g, -1, 1)[1:]) if open_ is None else g[1:]
    sheet(part, g, open_ is None, mat, base, soft=0.09, hang=0.0 if z1 < 0.3 else 0.0)


def torso_wrap(part, F, z0, z1, base, off=0.012, depth=0.004, n=72, rows=10, mat="Cloth", loose=False):
    """A bodice from z0 (armpits) down to z1."""
    out = []
    for r in range(rows):
        z = lerp(z0, z1, r / (rows - 1))
        c = V(0, 0.005, z)
        row = []
        for a in np.linspace(0, 2 * math.pi, n, endpoint=False):
            d = V(math.sin(a), -math.cos(a), 0)
            rr = min(reach(F, c, d, 0.36, 0.05), 0.2)
            if loose:                # hangs clear of the ribs, so bare bones fit inside it too
                w = 1 - 0.36 * (r / (rows - 1)) ** 1.6
                rr = max(rr, w / math.hypot(d[0] / 0.2, d[1] / 0.17))
            row.append(c + d * (rr + off + depth * math.sin(a * 17 + z * 60)))
        out.append(row)
    g = np.array(out)
    for _ in range(2):
        g = 0.5 * g + 0.25 * (np.roll(g, 1, 1) + np.roll(g, -1, 1))
    sheet(part, g, True, mat, base, soft=0.05, dirty=0.2)


def sleeve(part, F, base, x1, wide, rag, seed=0.0, mat="Cloth"):
    for sx in (1, -1):
        rows = []
        a0, a1 = J["LeftArm"], J["LeftHand"]
        for r in range(11):
            t = r / 10
            row = []
            for i in range(20):
                w = 2 * math.pi * i / 20
                x = lerp(a0[0] - 0.13, x1 - tatter(i, 20, rag, seed), t)
                c = V(x, lerp(a0[1], a1[1], t), a0[2])
                d = V(0, math.cos(w), math.sin(w))
                rr = 0.06 + 0.05 * max(0, 1 - t * 3.2) + 0.008 + wide * t ** 1.5 * (1.0 + 0.9 * max(0, -math.sin(w)))
                rr += 0.006 * math.sin(w * 5 + t * 4)
                row.append((c + d * rr) * V(sx, 1, 1))
            rows.append(row if sx > 0 else row[::-1])
        sheet(part, rows, True, mat, base, soft=0.05, dirty=0.55)


def ribbon(part, F, a, b, turns, width, base, off=0.005, slack=0.1, seed=0.0, mat="Cloth", mirror=True, far=0.075):
    """A bandage wound round the limb from a to b, lying on the skin."""
    ax = (b - a) / np.linalg.norm(b - a)
    s = np.cross(ax, V(0, 1, 0) if abs(ax[1]) < 0.9 else V(1, 0, 0)); s /= np.linalg.norm(s)
    t = np.cross(ax, s)
    N = int(turns * 16)
    for sx in ((1, -1) if mirror else (1,)):
        rows = [[], [], []]
        for i in range(N + 1):
            k = i / N
            w = 2 * math.pi * turns * k + seed
            wob = slack * 0.02 * math.sin(k * 31 + seed)
            for e in range(3):
                p = lerp(a, b, k) + ax * ((e - 1) * width * 0.5 + wob)
                d = s * math.cos(w) + t * math.sin(w)
                rows[e].append((p + d * (reach(F, p, d, far, 0.012) + off + (0.003 if e == 1 else 0.0))) * V(sx, 1, 1))
        rows = [np.array(r) for r in rows]
        g = np.array(rows if sx < 0 else rows[::-1])
        v = g.reshape(-1, 3); nc = g.shape[1]
        f = [(r * nc + i, r * nc + i + 1, (r + 1) * nc + i + 1, (r + 1) * nc + i) for r in range(2) for i in range(nc - 1)]
        c = np.array(base) * (1 + 0.3 * nz(v, 11) + 0.18 * nz(v, 37))[:, None]
        c.reshape(3, nc, 3)[[0, 2]] *= 0.55
        c = lerp(c, V(0.2, 0.09, 0.06), np.clip(nz(v + 9, 8) * 1.6 - 0.35, 0, 0.6)[:, None])
        add(part, v, f, np.clip(c, 0.01, 1), mat, None, 0.03)


def ring(part, c, ax, r, tube, col, mat, bone, u=18, w=7, squash=1.0):
    ax = ax / np.linalg.norm(ax)
    s = np.cross(ax, V(0, 1, 0) if abs(ax[1]) < 0.9 else V(1, 0, 0)); s /= np.linalg.norm(s)
    t = np.cross(ax, s)
    v = [c + (s * math.cos(a) * squash + t * math.sin(a)) * (r + tube * math.cos(b)) + ax * tube * 1.5 * math.sin(b)
         for a in np.linspace(0, 2 * math.pi, u, endpoint=False) for b in np.linspace(0, 2 * math.pi, w, endpoint=False)]
    f = [(i * w + j, ((i + 1) % u) * w + j, ((i + 1) % u) * w + (j + 1) % w, i * w + (j + 1) % w) for i in range(u) for j in range(w)]
    v = np.array(v)
    cc = np.array(col) * (1 + 0.25 * nz(v, 30))[:, None]
    cc = lerp(cc, V(0.26, 0.13, 0.07), np.clip(nz(v + 2, 14) * 1.5, 0, 0.7)[:, None]) if mat == "Iron" else cc
    add(part, v, f, np.clip(cc, 0, 1), mat, bone)


def chain(part, p, n, bone, size=0.02):
    for i in range(n):
        ring(part, p + V(0, 0, -i * size * 1.45), V(1, 0, 0) if i % 2 else V(0, 1, 0), size * 0.75, size * 0.2, (0.3, 0.29, 0.28), "Iron", bone, 10, 5)


def wear():
    G, B = GAUNT, BULK
    hips, kn = J["Hips"], J["LeftLeg"]
    LINEN, SHROUD, ROBE = (0.44, 0.38, 0.28), (0.55, 0.53, 0.48), (0.4, 0.38, 0.38)
    # loincloth rags, on either body
    for nm, F in (("rags", G), ("rags_bulk", B)):
        skirt(nm, F, hips[2] + 0.06, kn[2] + 0.1, 0.05, (0.3, 0.23, 0.16), folds=7, depth=0.012, rag=0.26, rows=9, n=64, seed=1.3)
        ring(nm, V(0, hips[1] * 0.6, hips[2] + 0.055), V(0, 0.0, 1), reach(F, V(0, 0, hips[2] + 0.055), V(1, 0, 0)) + 0.012, 0.012, (0.24, 0.17, 0.1), "Cloth", "Hips", 28, 6)
    # burial bandages coming loose
    ribbon("wraps", G, lerp(J["LeftArm"], J["LeftForeArm"], 0.25), lerp(J["LeftForeArm"], J["LeftHand"], 0.92), 8.5, 0.05, LINEN)
    ribbon("wraps", G, lerp(J["LeftUpLeg"], kn, 0.35), lerp(kn, J["LeftFoot"], 0.95), 9.5, 0.058, LINEN, seed=0.8)
    ribbon("wraps", G, V(0, 0, hips[2] + 0.1), V(0, 0.01, J["LeftArm"][2] - 0.13), 6.2, 0.052, LINEN, off=0.007, seed=2.0, mirror=False, far=0.26)
    ribbon("wraps", G, hd(0, 0, 0.022), hd(0, 0, 0.085), 2.2, 0.034, LINEN, off=0.004, seed=0.4, mirror=False, far=0.16)
    for sx, z, L in ((1, 0.0, 0.3), (-1, 0.03, 0.22)):       # loose ends trailing from the wrists
        p = lerp(J["LeftForeArm"], J["LeftHand"], 0.86) * V(sx, 1, 1)
        rows = [[p + V((i - 1) * 0.022 + 0.01 * math.sin(k * 0.9), -0.02 + 0.012 * math.sin(k * 1.3), -0.03 - L * k / 7) for i in range(3)] for k in range(8)]
        sheet("wraps", rows, False, "Cloth", LINEN, bone=("Left" if sx > 0 else "Right") + "ForeArm")
    # shackles with broken chains
    for sd, sx in (("Left", 1), ("Right", -1)):
        m = V(sx, 1, 1)
        wr = lerp(J["LeftForeArm"], J["LeftHand"], 0.93) * m
        ring("shackles", wr, V(1, 0, 0), 0.043, 0.0095, (0.3, 0.29, 0.28), "Iron", sd + "ForeArm")
        chain("shackles", wr + V(0, 0, -0.06), 7 if sx > 0 else 4, sd + "ForeArm")
        an = lerp(kn, J["LeftFoot"], 0.9) * m
        ring("shackles", an, V(0, 0, 1), 0.047, 0.0095, (0.3, 0.29, 0.28), "Iron", sd + "Leg")
    ring("shackles", J["Neck"] + V(0, 0.005, -0.012), V(0, 0.35, 1), 0.075, 0.011, (0.3, 0.29, 0.28), "Iron", "Neck", 22, 7)
    # the grave gown: fitted, torn, trailing
    top = J["LeftArm"][2]
    torso_wrap("gown", G, top - 0.055, hips[2] + 0.05, SHROUD)
    skirt("gown", G, hips[2] + 0.07, 0.07, 0.12, SHROUD, folds=13, depth=0.02, rag=0.2, off=0.05, seed=0.6, rows=14)
    sleeve("gown", G, SHROUD, J["LeftForeArm"][0] + 0.18, 0.045, 0.14, 0.3)
    collar("gown", G, SHROUD)
    # a priest's robe, heavier, with a rope belt
    torso_wrap("robe", G, top - 0.055, hips[2] + 0.05, ROBE, off=0.016, depth=0.006, loose=True)
    skirt("robe", G, hips[2] + 0.07, 0.05, 0.1, ROBE, folds=9, depth=0.02, rag=0.09, off=0.062, seed=2.2, rows=14)
    sleeve("robe", G, ROBE, J["LeftHand"][0] - 0.04, 0.075, 0.05, 1.1)
    collar("robe", G, ROBE)
    ring("robe", V(0, hips[1] * 0.6, hips[2] + 0.075), V(0, 0, 1), 0.128, 0.011, (0.34, 0.26, 0.15), "Cloth", "Hips", 28, 6)
    hood()
    hair()
    # the king's mantle: a torn cloak off both shoulders with a fur roll
    rows = []
    for r in range(15):
        t = r / 14
        row = []
        for i in range(33):
            u = (i / 32 - 0.5) * 2
            half = lerp(0.25, 0.44, t ** 0.7)
            z = lerp(top + 0.085 - 0.1 * abs(u) ** 3, 0.1 + tatter(i, 32, 0.22, 0.9), t)
            y = lerp(0.115 - 0.13 * u * u, 0.24 - 0.17 * u * u, min(1, t * 1.6)) + 0.022 * math.sin(u * 13 + t * 2) * min(1, t * 2)
            row.append(V(u * half, y, z))
        rows.append(row[::-1])
    sheet("mantle", rows, False, "Cloth", (0.36, 0.3, 0.34), soft=0.1, dirty=0.75)
    for sx in (1, -1):
        for i in range(9):
            t = i / 8
            p = V(sx * lerp(0.035, 0.29, t), lerp(-0.085, 0.03, t ** 0.7), lerp(J["Neck"][2] - 0.075, top + 0.05, min(1, t * 1.6)))
            vv, ff = orb(p, (0.045, 0.045, 0.034), 9, 6)
            vv = vv + (vv - p) * (0.35 * nz(vv, 45))[:, None]
            add("mantle", vv, ff, np.array((0.2, 0.17, 0.14)) * (1 + 0.6 * nz(vv, 50))[:, None], "Cloth", None, 0.05)
        vv, ff = orb(V(sx * 0.05, -0.115, J["Neck"][2] - 0.1), (0.022, 0.012, 0.022), 10, 6)
        add("mantle", vv, ff, np.repeat(V(0.5, 0.29, 0.06)[None], len(vv), 0), "Gold", "Spine2")
    # an iron-and-gold crown, some points broken
    ring("crown", hd(0, 0.01, 0.062), V(0, -0.12, 1), 0.097 * HK, 0.0085, (0.5, 0.29, 0.06), "Gold", "Head", 28, 6, squash=0.86)
    for i in range(9):
        a = 2 * math.pi * i / 9
        b = hd(0.0855 * math.sin(a), 0.01 - 0.099 * math.cos(a), 0.062 - 0.012 * math.cos(a) * -1)
        L = (0.085 if i % 2 == 0 else 0.055) * (0.35 if i in (4, 7) else 1)
        vv, ff = spike(b, b + V(0.014 * math.sin(a), -0.014 * math.cos(a), L * HK), 0.0125 * HK, 5)
        add("crown", vv, ff, np.repeat(V(0.5, 0.29, 0.06)[None], len(vv), 0) * (1 + 0.3 * nz(vv, 30))[:, None], "Gold", "Head")
    # a leather butcher's apron for the bulky dead
    out = []
    for r in range(16):
        z = lerp(top - 0.12, kn[2] - 0.02, r / 15)
        row = []
        for i in range(23):
            u = (i / 22 - 0.5) * 2
            wd = lerp(0.62, 1.15, min(1, r / 5))
            zz = max(z + (0.0 if r < 14 else tatter(i, 22, 0.05)), kn[2] - 0.05)
            d = V(math.sin(u * wd), -math.cos(u * wd), 0)
            q = V(0, 0.0, max(zz, hips[2] - 0.04))
            row.append(V(q[0], q[1], zz) + d * (reach(B, q, d, 0.42, 0.05) + 0.014))
        out.append(row)
    g = np.array(out)
    for r in range(8, 16):          # hang straight from the widest part of the belly
        for i in range(23):
            g[r, i, 1] = min(g[r, i, 1], g[7, i, 1] + (r - 7) * 0.012)
    sheet("apron", g, False, "Cloth", (0.34, 0.2, 0.12), soft=0.08, dirty=0.8)
    for sx in (1, -1):
        rows = []
        for k in range(8):
            t = k / 7
            a = math.pi * t
            c = V(sx * lerp(0.11, 0.14, t), 0, lerp(J["Spine2"][2], top, math.sin(a)) + 0.0)
            d = V(0, -math.cos(a), math.sin(a) * 1.0)
            r_ = reach(B, c, d, 0.4, 0.03) + 0.012
            rows.append([c + d * r_ + V(-0.022, 0, 0), c + d * r_ + V(0.022, 0, 0)])
        sheet("apron", rows, False, "Cloth", (0.22, 0.13, 0.08), dirty=0.1)


def collar(part, F, base):
    """Cloth from the neck over the shoulders to the armpits."""
    top = J["LeftArm"][2]
    rows = []
    for r in range(7):
        t = r / 6
        row = []
        for i in range(72):
            a = 2 * math.pi * i / 72
            d = V(math.sin(a), -math.cos(a), 0)
            rx, ry = lerp(0.075, 0.262, t ** 0.8), lerp(0.075, 0.15, t ** 0.7)
            z = lerp(J["Neck"][2] - 0.02 + 0.02 * -d[1] * -1, top - 0.12, t ** 1.7) + 0.045 * abs(d[0]) ** 2 * math.sin(math.pi * min(1, t * 1.05)) + 0.105 * abs(d[0]) ** 3 * t
            p = V(d[0] * rx, 0.012 + d[1] * ry, z)
            for _ in range(8):                    # push out of the skin
                s = F.at(p)[0]
                if s > 0.014:
                    break
                p = p + V(d[0] * 0.4, d[1], 0.8) * (0.016 - s) * 0.7
            row.append(p)
        rows.append(row)
    g = np.array(rows)
    for _ in range(2):
        g = 0.5 * g + 0.25 * (np.roll(g, 1, 1) + np.roll(g, -1, 1))
    sheet(part, g, True, "Cloth", base, soft=0.05, dirty=0.1)


def hood():
    rows = []
    for r in range(15):              # from the face opening back over the skull
        t = r / 14
        row = []
        for i in range(29):
            a = (i / 28 - 0.5) * 2 * 2.62             # 0 is the crown of the head
            k = math.sin(math.pi * (0.5 + 0.5 * t)) ** 0.6 if t < 1 else 0.0
            rx, rz = 0.106 * k + 0.0, 0.128 * k
            y = lerp(-0.125, 0.135, t) + 0.035 * abs(a / 2.62) ** 2 * (1 - t) - 0.02 * math.cos(a) * (1 - t)
            low = 0.075 * max(0, abs(a) - 1.5) * (1 - 0.35 * t)
            row.append(hd(rx * math.sin(a) * (1 + 0.25 * low / 0.08), y, 0.012 + rz * math.cos(a) - low + 0.05 * t * (1 - t)))
        rows.append(row)
    sheet("hood", rows, False, "Cloth", (0.4, 0.38, 0.38), bone="Head", dirty=0.15)
    rows = []
    for r in range(6):               # the cowl round the neck
        t = r / 5
        row = []
        for i in range(40):
            a = 2 * math.pi * i / 40
            row.append(V(math.sin(a) * lerp(0.1, 0.235, t), 0.02 - math.cos(a) * lerp(0.1, 0.165, t) + 0.0, lerp(HEAD[2] - 0.005, J["LeftArm"][2] + 0.05, t) + 0.006 * math.sin(a * 9)))
        rows.append(row)
    sheet("hood", rows, True, "Cloth", (0.38, 0.36, 0.36), soft=0.06, dirty=0.2)


def hair():
    """Lank grave hair: strands from the scalp down past the shoulders."""
    for i in range(46):
        a = lerp(-2.45, 2.45, (i + 0.5) / 46) + RNG.uniform(-0.05, 0.05)      # 0 is the back of the head
        d = V(math.sin(a), math.cos(a), 0)
        L = RNG.uniform(0.32, 0.6) * (0.8 if abs(a) > 1.7 else 1.0)
        w = RNG.uniform(0.012, 0.02)
        side = V(d[1], -d[0], 0)
        rows = []
        for k in range(9):
            t = k / 8
            if t < 0.35:
                s = t / 0.35
                p = hd(d[0] * 0.088 * math.sin(s * 1.5), 0.012 + d[1] * 0.108 * math.sin(s * 1.5), 0.03 + 0.09 * math.cos(s * 1.45))
            else:
                s = (t - 0.35) / 0.65
                p = hd(d[0] * 0.09, 0.012 + d[1] * 0.11, 0.035) + V(d[0] * 0.05 * s, d[1] * 0.06 * s, -L * s) + side * 0.012 * math.sin(s * 5 + i)
            ww = w * (1 - 0.75 * max(0, t - 0.4))
            rows.append([p - side * ww, p + d * 0.006, p + side * ww])
        g = np.array(rows)
        v = g.reshape(-1, 3)
        f = [(r * 3 + j, r * 3 + j + 1, (r + 1) * 3 + j + 1, (r + 1) * 3 + j) for r in range(8) for j in range(2)]
        c = np.repeat(V(0.42, 0.4, 0.36)[None] * RNG.uniform(0.55, 1.1), len(v), 0)
        c.reshape(9, 3, 3)[:, [0, 2]] *= 0.6
        add("hair", v, f, c, "Cloth", None, 0.07)


# ------------------------------------------------------------------ weights, rig, export
NEXT = {"Hips": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Spine2": "Neck", "Neck": "Head", "Head": "HeadTop_End"}
for sd in ("Left", "Right"):
    ch = ["Shoulder", "Arm", "ForeArm", "Hand", "HandMiddle1"]
    NEXT.update({sd + a: sd + b for a, b in zip(ch, ch[1:])})
    ch = ["UpLeg", "Leg", "Foot", "ToeBase", "Toe_End"]
    NEXT.update({sd + a: sd + b for a, b in zip(ch, ch[1:])})
    for fi in ("Thumb", "Index", "Middle", "Ring"):
        NEXT.update({sd + "Hand%s%d" % (fi, i): sd + "Hand%s%d" % (fi, i + 1) for i in (1, 2, 3)})
BONES = [b for b in NEXT if b in J and NEXT[b] in J]
NEAR = {b: {b, PAR.get(b)} | {c for c in BONES if PAR.get(c) == b} for b in BONES}


def weigh(v, soft, hang=0.0):
    """hang: share of a long skirt that swings with the hips instead of splaying with the legs."""
    D = np.stack([np.linalg.norm(v - J[b] - (J[NEXT[b]] - J[b]) * np.clip(((v - J[b]) @ (J[NEXT[b]] - J[b])) / max((J[NEXT[b]] - J[b]) @ (J[NEXT[b]] - J[b]), 1e-9), 0, 1)[:, None], axis=1) for b in BONES], 1)
    side = np.array([1 if b.startswith("Left") else (-1 if b.startswith("Right") else 0) for b in BONES])
    leg = np.array(["Leg" in b or "Foot" in b or "Toe" in b for b in BONES])
    # nothing on one side follows the other side's limbs, except cloth near the middle
    D = D + np.where(side[None] * v[:, :1] < -0.002, 0.03 + np.abs(v[:, :1]) * 3, 0)
    near = D.argmin(1)
    ok = np.array([[b in NEAR[BONES[i]] for b in BONES] for i in range(len(BONES))])
    if soft >= 0.07:
        ok = ok | (leg[None] | np.array([b == "Hips" for b in BONES])[None]) & (leg[:, None] | np.array([b == "Hips" for b in BONES])[:, None])
    W = np.where(ok[near], np.exp(-(D - D.min(1, keepdims=True)) / soft), 0)
    if hang:
        h = BONES.index("Hips")
        W = W / W.sum(1, keepdims=True) * (1 - hang)
        W[:, h] += hang
    idx = np.argsort(-W, 1)[:, :4]
    W4 = np.take_along_axis(W, idx, 1)
    W4[W4 < 0.02] = 0
    return idx, W4 / W4.sum(1, keepdims=True)


def export():
    scn = bpy.context.scene
    ad = bpy.data.armatures.new("DeadRig")
    arm = bpy.data.objects.new("DeadRig", ad)
    scn.collection.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode="EDIT")
    todo, made = [n for n in J if PAR[n] not in J], {}
    while todo:
        n = todo.pop(0)
        b = ad.edit_bones.new(n)
        b.head = J[n]
        nx = NEXT.get(n)
        b.tail = J[nx] if nx in J and np.linalg.norm(J[nx] - J[n]) > 1e-3 else J[n] + V(0, 0, 0.05)
        if PAR[n] in made:
            b.parent = made[PAR[n]]
        made[n] = b
        todo += [c for c in J if PAR[c] == n]
    bpy.ops.object.mode_set(mode="OBJECT")
    mats = {}
    for m in ("Skin", "Eye", "Cloth", "Iron", "Gold"):
        mt = bpy.data.materials.new(m)
        mt.use_nodes = True
        bs = mt.node_tree.nodes["Principled BSDF"]
        vc = mt.node_tree.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"
        mt.node_tree.links.new(vc.outputs["Color"], bs.inputs["Base Color"])
        bs.inputs["Roughness"].default_value = {"Iron": 0.6, "Gold": 0.45}.get(m, 0.85)
        mats[m] = mt
    for name, items in PARTS.items():
        vs, fs, cs, ms, wi, off = [], [], [], [], [], 0
        used = []
        for v, f, c, mat, bone, soft, hang in items:
            if mat not in used:
                used.append(mat)
            fs += [tuple(i + off for i in q) for q in f]
            ms += [used.index(mat)] * len(f)
            vs.append(v); cs.append(c); off += len(v)
            if bone:
                wi.append((np.full((len(v), 4), BONES.index(bone)), np.tile([1.0, 0, 0, 0], (len(v), 1))))
            else:
                wi.append(weigh(v, soft, hang))
        v, c = np.concatenate(vs), np.concatenate(cs)
        idx, w = np.concatenate([a for a, _ in wi]), np.concatenate([b for _, b in wi])
        me = bpy.data.meshes.new(name)
        me.from_pydata(v.tolist(), [], fs)
        for m in used:
            me.materials.append(mats[m])
        me.polygons.foreach_set("material_index", ms)
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        me.update()
        ca = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
        ca.data.foreach_set("color", np.concatenate([c, np.ones((len(c), 1))], 1).astype(np.float32).ravel())
        me.color_attributes.active_color = ca
        me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(name, me)
        scn.collection.objects.link(ob)
        for bi, b in enumerate(BONES):
            m = ((idx == bi) * w).sum(1)
            g = None
            for i in np.where(m > 0)[0]:
                g = g or ob.vertex_groups.new(name=b)
                g.add([int(i)], float(m[i]), "REPLACE")
        ob.modifiers.new("rig", "ARMATURE").object = arm
        ob.parent = arm
        print("%-10s %6d tris" % (name, sum(len(p.vertices) - 2 for p in me.polygons)))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "barrow_dead.blend"), compress=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "barrow_dead.glb"), export_format="GLB", export_animations=False,
                              export_vertex_color="ACTIVE", export_skins=True, export_morph=False, export_yup=True)


if __name__ == "__main__":
    bpy.ops.wm.read_factory_settings(use_empty=True)
    GAUNT, BULK = sculpt(0.0), sculpt(1.0)
    body("body_gaunt", GAUNT, 12500, 0)
    body("body_bulk", BULK, 11000, 1)
    wear()
    export()
