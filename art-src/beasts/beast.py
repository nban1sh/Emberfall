"""Shared tools for build_boar.py and build_wolf.py: loads an animal dumped by dump_beast.gd, paints
fur over it as overlapping brush-like tufts, grows real tufts, horns and claws as extra gear, and
writes what save_beast.gd turns into game files. Needs `pip install bpy pillow scipy`.
Coordinates: Godot axes in the mesh's own space (Y up, the animal faces +Z, its left is +X).
"""
import json, math, os
import numpy as np
from PIL import Image, ImageFilter
from scipy.spatial import cKDTree
import bpy  # noqa: F401  (brings in mathutils)
from mathutils import Vector, noise
from mathutils.bvhtree import BVHTree


def V(*a):
    return np.array(a, float)


def lerp(a, b, t):
    return a + (b - a) * t


def step(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def bump(x, at, wide):
    return np.exp(-((x - at) / wide) ** 2)


def unit(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)


def tint(c, col, amount):
    return lerp(c, col, np.clip(amount, 0, 1)[:, None])


def nz(p, s, o=0.0):
    return np.array([noise.noise(Vector((q[0] * s + o, q[1] * s, q[2] * s))) for q in np.atleast_2d(p)])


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


class Beast:
    def __init__(self, src, tex, size=2048):
        g = json.load(open(src))
        self.v0 = np.array(g["v"]).reshape(-1, 3)
        self.uv = np.array(g["uv"]).reshape(-1, 2)
        self.F = np.array(g["idx"], int).reshape(-1, 3)
        self.names, self.J = g["names"], {k: np.array(p) for k, p in g["rest"].items()}
        self.BI = np.array(g["bones"]).reshape(-1, 4).astype(int)
        self.BW = np.array(g["weights"]).reshape(-1, 4)
        self.W = np.zeros((len(self.v0), len(self.names)))
        for k in range(4):
            np.add.at(self.W, (np.arange(len(self.v0)), self.BI[:, k]), self.BW[:, k])
        self.T = np.asarray(Image.open(tex).convert("RGB").resize((size, size)), np.float32) / 255
        self.S = size
        self.key = np.unique(np.round(self.v0, 4), axis=0, return_inverse=True)[1].ravel()    # one point across UV seams
        self.nk = self.key.max() + 1
        v, F = self.v0, self.F
        self.flip = -1.0 if np.einsum("ij,ij->", v[F[:, 0]], np.cross(v[F[:, 1]], v[F[:, 2]])) < 0 else 1.0
        self.v, self.gear, self.rng = v.copy(), {}, np.random.default_rng(4)

    def B(self, *names):
        """How much each vertex follows any bone whose name contains one of these."""
        return self.W[:, [i for i, n in enumerate(self.names) if any(k in n for k in names)]].sum(1)

    def normals(self, p):
        F, out = self.F, np.zeros((self.nk, 3))
        fn = unit(np.cross(p[F[:, 1]] - p[F[:, 0]], p[F[:, 2]] - p[F[:, 0]]))
        for i in range(3):
            a, b = unit(p[F[:, (i + 1) % 3]] - p[F[:, i]]), unit(p[F[:, (i + 2) % 3]] - p[F[:, i]])
            np.add.at(out, self.key[F[:, i]], fn * np.arccos(np.clip((a * b).sum(1), -1, 1))[:, None])
        return unit(out)[self.key] * self.flip

    def smooth(self, x, rounds=1):
        """Averages a per-vertex value with its neighbours."""
        k = self.key[self.F]
        cnt = np.bincount(self.key, minlength=self.nk)
        q = np.zeros((self.nk,) + x.shape[1:])
        np.add.at(q, self.key, x)
        q = (q.T / cnt).T
        for _ in range(rounds):
            s, c = q.copy(), np.ones(self.nk)
            for a, b in ((0, 1), (1, 2), (2, 0)):
                np.add.at(s, k[:, a], q[k[:, b]])
                np.add.at(s, k[:, b], q[k[:, a]])
                np.add.at(c, k[:, a], 1)
                np.add.at(c, k[:, b], 1)
            q = (s.T / c).T
        return q[self.key]

    def finish_shape(self, v, n=None):
        """Call once the points are where they should be: works out normals, occlusion and lookups."""
        self.v, self.n = v, self.normals(v) if n is None else n
        self.bvh = BVHTree.FromPolygons([tuple(p) for p in v], [tuple(f) for f in self.F.tolist()])
        self.tree = cKDTree(v)
        size = np.ptp(v, axis=0).max()
        dirs = []
        for i in range(32):
            y = 1 - (i + 0.5) / 32
            r = math.sqrt(1 - y * y)
            dirs.append(Vector((r * math.cos(i * 2.399963), y, r * math.sin(i * 2.399963))))
        occ = np.zeros(self.nk)
        for k, i in enumerate(np.unique(self.key, return_index=True)[1]):
            nn = Vector(self.n[i])
            q = nn.to_track_quat("Y", "X")
            occ[k] = sum(self.bvh.ray_cast(Vector(v[i]) + nn * size * 0.004, q @ d, size * 0.1)[0] is None for d in dirs) / len(dirs)
        self.occ = self.smooth(occ[self.key])

    def set_flow(self, table, default):
        """Which way fur lies, from a direction per bone (matched by part of its name), blended by weight."""
        d = np.zeros((len(self.names), 3))
        for i, nme in enumerate(self.names):
            d[i] = next((V(*q) for k, q in table if k in nme), V(*default))
        f = self.smooth(self.W @ d, 3)
        self.flow = unit(f - self.n * (f * self.n).sum(1, keepdims=True))

    # -------------------------------------------------------------- paint
    def bake(self):
        """Each texel's old position, new position, normal, occlusion and flow."""
        A = np.column_stack([self.v0, self.v, self.n, self.occ]).astype(np.float32)
        S, P = self.S, self.uv * self.S - 0.5
        out, who = np.zeros((S, S, A.shape[1]), np.float32), np.full((S, S), -1, np.int32)
        for t, (a, b, c) in enumerate(self.F):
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
            low = np.minimum(np.minimum(w0, w1), w2)
            m = (low >= 0) | ((low > -1.2 / max(math.sqrt(abs(den)), 1.0)) & (who[ys, xs] < 0))
            if m.any():
                yy, xx = ys[m], xs[m]
                out[yy, xx] = w0[m][:, None] * A[a] + w1[m][:, None] * A[b] + w2[m][:, None] * A[c]
                who[yy, xx] = t
        self.ok = who >= 0
        Q = out[self.ok]
        self.p0, self.p, self.pn, self.ao, self.who = Q[:, 0:3], Q[:, 3:6], unit(Q[:, 6:9]), Q[:, 9], who[self.ok]
        self.src = self.T[self.ok]

    def scatter(self, count, density=None):
        """Points spread evenly over the skin, with their normal and flow."""
        v, F = self.v, self.F
        ar = np.linalg.norm(np.cross(v[F[:, 1]] - v[F[:, 0]], v[F[:, 2]] - v[F[:, 0]]), axis=1)
        if density is not None:
            ar = ar * density[F].mean(1)
        t = self.rng.choice(len(F), count, p=ar / ar.sum())
        r = self.rng.dirichlet((1, 1, 1), count)
        mix = lambda a: (a[F[t]] * r[:, :, None]).sum(1)
        return mix(v), unit(mix(self.n)), unit(mix(self.flow))

    def paint_tufts(self, count, long, wide, length_at=None):
        """Overlapping tufts, each lying over the roots of the ones behind it. Gives per texel:
        how far along its tuft (0 root, 1 tip), how close to the tuft's edge, and the tuft's own random tone."""
        s, sn, d = self.scatter(count)
        side = np.cross(sn, d)
        turn = self.rng.normal(0, 0.22, count)[:, None]
        d, side = d * np.cos(turn) + side * np.sin(turn), side * np.cos(turn) - d * np.sin(turn)
        L = long * self.rng.uniform(0.75, 1.3, count) * (1 if length_at is None else length_at(s))
        Wd = wide * L / long * self.rng.uniform(0.8, 1.2, count)
        tone = self.rng.uniform(-1, 1, count)
        tree = cKDTree(s + d * (L * 0.45)[:, None])
        N = len(self.p)
        along, edge, tn = np.zeros(N, np.float32), np.ones(N, np.float32), np.zeros(N, np.float32)
        for i in range(0, N, 300000):
            q = self.p[i:i + 300000]
            k = tree.query(q, k=14, workers=-1)[1]
            r = q[:, None] - s[k]
            a = (r * d[k]).sum(2) / L[k]
            b = np.abs((r * side[k]).sum(2)) / Wd[k]
            half = np.clip(np.minimum(1.0, 4 * a + 0.3), 0, 1) * np.clip(1 - a, 0, 1) ** 0.6
            inside = (a > 0) & (a < 1) & (b < half) & ((self.pn[i:i + 300000][:, None] * sn[k]).sum(2) > 0.2)
            score = np.where(inside, a, -1)
            j = score.argmax(1)
            g = np.arange(len(q))
            hit = score[g, j] >= 0
            along[i:i + 300000] = np.where(hit, a[g, j], 0)
            edge[i:i + 300000] = np.where(hit, b[g, j] / np.maximum(half[g, j], 1e-3), 1)
            tn[i:i + 300000] = np.where(hit, tone[k[g, j]], 0)
        return along, edge, tn

    def write_paint(self, path, colour, glow=None, glow_path=None):
        img = np.zeros_like(self.T)
        img[self.ok] = np.clip(colour, 0.012, 1)
        pim, mask = Image.fromarray((img * 255).astype(np.uint8)), Image.fromarray((self.ok * 255).astype(np.uint8))
        for r in (2, 6, 18, 60):          # bleed past the edges of each piece, so far copies don't show seams
            bl = np.asarray(pim.filter(ImageFilter.GaussianBlur(r)), np.float32)
            bm = np.asarray(mask.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255
            cur, have = np.asarray(pim).copy(), np.asarray(mask) > 0
            m = ~have & (bm > 0.02)
            cur[m] = np.clip(bl[m] / bm[m][:, None], 0, 255)
            pim, mask = Image.fromarray(cur), Image.fromarray(((have | m) * 255).astype(np.uint8))
        pim.save(path)
        if glow is not None:
            e = np.zeros((self.S, self.S), np.uint8)
            e[self.ok] = np.clip(glow, 0, 1) * 255
            Image.fromarray(e).resize((self.S // 2, self.S // 2), Image.BOX).save(glow_path)

    # -------------------------------------------------------------- gear
    def surface(self, c, d, far, off=0.0):
        """The body's outside, found by looking back along d from far away, pushed out by off."""
        d = Vector(d).normalized()
        h = self.bvh.ray_cast(Vector(c) + d * far, -d, far)[0]
        return np.array(h if h is not None else c) + np.array(d) * off

    def add(self, part, p, f, col, bone=None, at=None):
        """A piece of gear. It follows `bone`, or the skin where it is rooted (`at`), or the skin nearest each point."""
        p = np.asarray(p, float)
        tri = []
        for q in f:
            tri += [q] if len(q) == 3 else [(q[0], q[1], q[2]), (q[0], q[2], q[3])]
        tri = np.array(tri, int)
        if bone is not None:
            ids, w = np.tile([self.names.index(bone), 0, 0, 0], (len(p), 1)), np.tile([1.0, 0, 0, 0], (len(p), 1))
        else:
            j = self.tree.query(p if at is None else np.atleast_2d(at))[1]
            j = np.broadcast_to(j, len(p))
            ids, w = self.BI[j], self.BW[j] / np.maximum(self.BW[j].sum(1, keepdims=True), 1e-6)
        nrm, fn = np.zeros_like(p), np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
        for i in range(3):
            np.add.at(nrm, tri[:, i], fn)
        self.gear.setdefault(part, []).append((p, unit(nrm), np.clip(np.broadcast_to(col, p.shape), 0.01, 1), tri, ids, w))

    def tuft(self, root, d, up, L, wd, dark, light, part="gear", lift=0.45, curl=0.5, rows=3):
        """One lock of hair: a flat-bottomed spike that leaves the skin along d, lifts and curls back down."""
        d, up = unit(d), unit(up)
        side, p, col = np.cross(up, d), [], []
        for k in range(rows):
            t = k / rows
            c = root + d * L * t + up * L * (lift * t - curl * t * t) - up * wd * 0.3
            w = wd * (1 - t) ** 0.7 * (0.75 if k == 0 else 1)
            p += [c - side * w, c + up * w * 0.55, c + side * w]
            col += [lerp(V(*dark), V(*light), t ** 1.2 * 0.8)] * 3
        p.append(root + d * L + up * L * (lift - curl))
        col.append(V(*light))
        f = [(k * 3 + i, k * 3 + i + 1, k * 3 + i + 4, k * 3 + i + 3) for k in range(rows - 1) for i in range(2)]
        f += [((rows - 1) * 3 + i, (rows - 1) * 3 + i + 1, rows * 3) for i in range(2)]
        self.add(part, p, f, np.array(col), at=root)

    def horn(self, part, a, b, r, col, tip=None, bend=(0, 0, 0), segs=7, rows=5, bone=None, at=None, power=1.3):
        a, b = np.array(a, float), np.array(b, float)
        ax = unit(b - a)
        s = unit(np.cross(ax, V(0, 1, 0) if abs(ax[1]) < 0.9 else V(1, 0, 0)))
        t = np.cross(ax, s)
        p = [lerp(a, b, k / rows) + V(*bend) * math.sin(math.pi * k / rows) + (s * math.cos(q) + t * math.sin(q)) * r * (1 - (k / rows) ** power)
             for k in range(rows) for q in np.linspace(0, 2 * math.pi, segs, endpoint=False)] + [b]
        f = [(k * segs + i, k * segs + (i + 1) % segs, (k + 1) * segs + (i + 1) % segs, (k + 1) * segs + i) for k in range(rows - 1) for i in range(segs)]
        f += [((rows - 1) * segs + i, (rows - 1) * segs + (i + 1) % segs, rows * segs) for i in range(segs)]
        p = np.array(p)
        h = np.append(np.repeat(np.arange(rows) / rows, segs), 1.0)
        c = tint(np.tile(V(*col), (len(p), 1)), V(*(tip or col)), h) * (1 + 0.2 * nz(p, 9 / max(r * 20, 0.05)))[:, None]
        self.add(part, p, f, c, bone=bone, at=a if at is None else at)

    # -------------------------------------------------------------- write
    def write(self, path, tris=None, only_moves=False):
        """only_moves: store how far each point moves instead of the mesh, for models that may not be passed on."""
        R = lambda a, k=5: np.round(np.asarray(a, float).ravel(), k).tolist()
        F = self.F if tris is None else tris
        data = {"n": R(self.n, 4), "idx": F.ravel().tolist(), "v": R(self.v), "only_moves": only_moves, "gear": {}}
        for part, items in self.gear.items():
            off, o = 0, {k: [] for k in "vncibw"}
            for p, nrm, col, tri, ids, w in items:
                o["v"] += R(p)
                o["n"] += R(nrm, 4)
                o["c"] += R(np.column_stack([col, np.ones(len(col))]), 4)
                o["i"] += (tri + off).ravel().tolist()
                o["b"] += np.asarray(ids).ravel().tolist()
                o["w"] += R(w, 4)
                off += len(p)
            data["gear"][part] = o
            print(part, len(o["i"]) // 3, "tris")
        json.dump(data, open(path, "w"))


def fur_shade(along, edge, tone, strands):
    """Light and dark over a coat of tufts: dark roots, pale tips, a dark line where one tuft ends."""
    return (0.62 + 0.5 * along ** 1.3) * (1 - 0.32 * step(0.72, 1.0, edge)) * (1 + 0.13 * tone) * (1 + 0.1 * strands)
