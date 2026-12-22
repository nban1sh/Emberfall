"""Modelling helpers for the crypt bosses: noise, plates, tubes, chain links, cloth on swinging bones,
sculpted fields, and a small glTF writer. Only numpy, scikit-image and fast-simplification are needed.

Coordinates as in ../dead/build_dead.py: metres, the body faces -Y, its left is +X, Z is up.
Every vertex carries a colour whose alpha is how much it glows (0 to 1).
"""
import json, math, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "dead"))
import build_dead as bd
import fast_simplification

J, V, lerp, hd, HK = bd.J, bd.V, bd.lerp, bd.hd, bd.HK
NAMES = list(bd.BONES)              # rig bones, then the swinging ones as they are added
PARENT = {n: bd.PAR.get(n) for n in NAMES}
CHAINS = {}                         # chain name -> parent, joints, kind (read by scripts/boss_model.gd)
PARTS = {}                          # part name -> list of pieces
RNG = np.random.default_rng(11)


# ------------------------------------------------------------------ noise
_P = np.random.default_rng(3).random((32, 32, 32)).astype(np.float32)


def noise(p, s, seed=0.0):
    """Smooth value noise, about -1 to 1."""
    q = np.asarray(p, float) * s + seed * 7.13 + 100.0
    i = np.floor(q).astype(int)
    f = q - i
    f = f * f * (3 - 2 * f)
    out = 0.0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (f[..., 0] if a else 1 - f[..., 0]) * (f[..., 1] if b else 1 - f[..., 1]) * (f[..., 2] if c else 1 - f[..., 2])
                out = out + w * _P[(i[..., 0] + a) % 32, (i[..., 1] + b) % 32, (i[..., 2] + c) % 32]
    return out * 2 - 1


def fbm(p, s, seed=0.0, n=3):
    return sum(noise(p, s * 2.1 ** k, seed + k) * 0.55 ** k for k in range(n)) / 1.5


def cells(p, pts):
    """Distance to the nearest and second nearest of pts, and which is nearest."""
    d1 = np.full(len(p), 9.0); d2 = d1.copy(); who = np.zeros(len(p), int)
    for k in range(0, len(p), 20000):
        d = np.linalg.norm(p[k:k + 20000, None] - pts[None], axis=2)
        o = np.argpartition(d, 1, axis=1)[:, :2]
        a, b = np.take_along_axis(d, o[:, :1], 1)[:, 0], np.take_along_axis(d, o[:, 1:], 1)[:, 0]
        sw = a > b
        d1[k:k + 20000] = np.minimum(a, b); d2[k:k + 20000] = np.maximum(a, b)
        who[k:k + 20000] = np.where(sw, o[:, 1], o[:, 0])
    return d1, d2, who


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ swinging bones
def chain(name, parent, pts, kind):
    """A row of bones along pts that nothing animates: the game swings them (scripts/boss_model.gd).
    The last point is only where the last bone ends. kind picks weight and stiffness there."""
    pts = [np.array(p, float) for p in pts]
    for i, p in enumerate(pts):
        n = "%s%d" % (name, i + 1)
        J[n] = p
        NAMES.append(n)
        PARENT[n] = parent if i == 0 else "%s%d" % (name, i)
    CHAINS[name] = {"parent": parent, "n": len(pts), "kind": kind}
    return name


def on_chain(v, name):
    """How far along a chain each point lies, in joints (0 at the first)."""
    n = CHAINS[name]["n"]
    P = np.array([J["%s%d" % (name, i + 1)] for i in range(n)])
    best, s = np.full(len(v), 9e9), np.zeros(len(v))
    for i in range(n - 1):
        ab = P[i + 1] - P[i]
        t = np.clip(((v - P[i]) @ ab) / (ab @ ab), 0, 1)
        d = np.linalg.norm(v - P[i] - ab * t[:, None], axis=1)
        m = d < best - 1e-9
        best[m], s[m] = d[m], (i + t)[m]
    return s


class W:
    """Vertex weights being put together: columns are NAMES."""

    def __init__(self, n):
        self.n, self.d = n, {}

    def put(self, bone, w):
        self.d[bone] = self.d.get(bone, 0) + np.broadcast_to(np.asarray(w, float), (self.n,))
        return self

    def chain(self, name, s, w=1.0, rigid=False):
        n = CHAINS[name]["n"] - 1
        if rigid:
            i = np.clip(np.floor(s), 0, n - 1)
            for k in range(n):
                self.put("%s%d" % (name, k + 1), (i == k) * w)
            return self
        u = np.clip(s - 0.5, 0, n - 1)
        for k in range(n):
            self.put("%s%d" % (name, k + 1), np.clip(1 - np.abs(u - k), 0, 1) * w)
        return self

    def done(self):
        names = [k for k in self.d if np.any(self.d[k] > 0)]
        m = np.stack([self.d[k] for k in names], 1)
        if m.shape[1] < 4:
            m = np.concatenate([m, np.zeros((self.n, 4 - m.shape[1]))], 1)
            names += [names[0]] * (4 - len(names))
        o = np.argsort(-m, 1)[:, :4]
        w = np.take_along_axis(m, o, 1)
        idx = np.array([NAMES.index(k) for k in names])[o]
        return idx, w / np.maximum(w.sum(1, keepdims=True), 1e-9)


def named(how):
    """Whether a binding is a rule rather than finished weights."""
    return callable(how) or isinstance(how, (str, int, float)) or isinstance(how[0], str)


def bind(v, how):
    """how: a bone name, ("chain", name), ("rigid", name), a finished pair, a softness for the body's own bones,
    or a function of the points."""
    if isinstance(how, str):
        return W(len(v)).put(how, 1.0).done()
    if isinstance(how, (int, float)):
        return bd.weigh(v, how)
    if callable(how):
        return how(v)
    if not named(how):
        return how
    if how[0] == "chain":
        return W(len(v)).chain(how[1], on_chain(v, how[1])).done()
    s = np.full(len(v), on_chain(v.mean(0)[None], how[1])[0])       # "rigid"
    return W(len(v)).chain(how[1], s, rigid=True).done()


# ------------------------------------------------------------------ pieces
def add(part, v, f, col, kind, how=0.04, glow=0.0, flip=False):
    """f: triangles or quads. col: one colour or one per vertex."""
    v = np.asarray(v, float)
    tri = []
    for q in f:
        tri.append((q[0], q[1], q[2]))
        if len(q) == 4 and q[2] != q[3]:
            tri.append((q[0], q[2], q[3]))
    t = np.array(tri, int)
    if flip:
        t = t[:, ::-1]
    keep = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])
    t = t[keep]
    c = np.clip(np.broadcast_to(np.asarray(col, float), (len(v), 3)), 0, 1)
    g = np.clip(np.broadcast_to(np.asarray(glow, float), (len(v),)), 0, 1)
    idx, w = bind(v, how)
    assert np.isfinite(v).all() and np.isfinite(c).all() and np.isfinite(g).all() and np.isfinite(w).all(), "bad numbers in " + part
    PARTS.setdefault(part, []).append({"v": v, "t": t, "c": np.concatenate([c, g[:, None]], 1), "k": kind, "i": idx, "w": w, "n": normals(v, t)})


def normals(v, t):
    # seams that share a place share a normal
    key = np.unique(np.round(v, 5), axis=0, return_inverse=True)[1].reshape(-1)
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    n = np.zeros((key.max() + 1, 3))
    for i in range(3):
        np.add.at(n, key[t[:, i]], fn)
    n = n[key]
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)


def split_edges(part, angle=40):
    """Hard edges for the last piece added: corners sharper than angle get their own vertices."""
    p = PARTS[part][-1]
    v, t = p["v"], p["t"]
    fn = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]])
    fl = fn / np.maximum(np.linalg.norm(fn, axis=1, keepdims=True), 1e-12)
    at = {}
    for fi, tr in enumerate(t):
        for a in tr:
            at.setdefault(a, []).append(fi)
    cs = math.cos(math.radians(angle))
    src, nn, nt = [], [], np.zeros_like(t)
    for fi, tr in enumerate(t):
        for k, a in enumerate(tr):
            near = [g for g in at[a] if fl[g] @ fl[fi] > cs]
            m = fn[near].sum(0)
            nt[fi, k] = len(src)
            src.append(a); nn.append(m / max(np.linalg.norm(m), 1e-12))
    key = np.concatenate([np.array(src)[:, None], np.round(np.array(nn) * 50)], 1)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
    s = np.array(src)[first]
    p.update(v=v[s], c=p["c"][s], i=p["i"][s], w=p["w"][s], n=np.array(nn)[first], t=inv.reshape(-1)[nt])


def frame(ax, up=(0, 0, 1)):
    ax = np.asarray(ax, float)
    if np.linalg.norm(ax) < 1e-9:       # a line that turns straight back on itself
        ax = V(0.3, 0.2, 1)
    ax = ax / np.linalg.norm(ax)
    up = np.asarray(up, float)
    if abs(ax @ up) > 0.95:
        up = V(0, 1, 0) if abs(ax[1]) < 0.9 else V(1, 0, 0)
    s = np.cross(up, ax); s /= np.linalg.norm(s)
    return s, np.cross(ax, s)


def tube(part, pts, r, col, kind, how=0.04, seg=8, flat=1.0, glow=0.0, bump=0.0, cap=True, up=(0, 0, 1), seed=0):
    """A round (or flattened) rod along pts with a radius per point."""
    P = np.array(pts, float)
    r = np.broadcast_to(np.asarray(r, float), (len(P),))
    ok = np.concatenate([[True], np.linalg.norm(np.diff(P, axis=0), axis=1) > 1e-5])      # a point twice has no direction
    P, r = P[ok], r[ok]
    n = len(P)
    d = np.gradient(P, axis=0)
    v = []
    for i in range(n):
        s, t = frame(d[i], up)
        a = np.linspace(0, 2 * math.pi, seg, endpoint=False)
        v.append(P[i] + (s * np.cos(a)[:, None] + t * np.sin(a)[:, None] * flat) * r[i])
    v = np.concatenate(v)
    if bump:
        c = np.repeat(P, seg, 0)
        v = c + (v - c) * (1 + bump * noise(v, 40, seed))[:, None]
    f = [(i * seg + k, i * seg + (k + 1) % seg, (i + 1) * seg + (k + 1) % seg, (i + 1) * seg + k) for i in range(n - 1) for k in range(seg)]
    if cap:
        v = np.concatenate([v, P[:1], P[-1:]])
        a, b = n * seg, n * seg + 1
        f += [(a, (k + 1) % seg, k) for k in range(seg)] + [(b, (n - 1) * seg + k, (n - 1) * seg + (k + 1) % seg) for k in range(seg)]
    if callable(col):
        col = col(v)
    add(part, v, f, col, kind, how, glow(v) if callable(glow) else glow)


def curve(pts, n=16):
    """A smooth line through pts."""
    P = np.array(pts, float)
    P = np.concatenate([2 * P[:1] - P[1:2], P, 2 * P[-1:] - P[-2:-1]])
    out = []
    m = len(P) - 3
    for x in np.linspace(0, m - 1e-6, n):
        i = int(x); t = x - i
        a, b, c, d = P[i:i + 4]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out)


def horn(part, pts, r, col, how, tip=(0.6, 0.55, 0.45), n=14, seg=9, ridges=0.12, kind="Bone", glow=0.0):
    P = curve(pts, n)
    t = np.linspace(0, 1, n)
    rr = r * (1 - t) ** 0.75 * (1 + ridges * np.sin(t * n * 2.4)) + r * 0.03
    col, tip = np.array(col), np.array(tip)

    def paint(v):
        k = np.linalg.norm(v - P[0], axis=1) / np.linalg.norm(P[-1] - P[0])
        return lerp(col, tip, np.clip(k, 0, 1)[:, None] ** 1.5) * (1 + 0.3 * noise(v, 45))[:, None]
    tube(part, P, rr, paint, kind, how, seg, glow=glow)


def grid(part, g, col, kind, how=0.05, closed=False, thick=0.0, rim=None, dent=0.0, out=None, seed=0, glow=0.0):
    """A sheet from rows of points. thick gives it a back and edges (armour); rim=(radius, colour, kind)
    lays a rolled border round it. out: a point the sheet faces away from, to get its outside right."""
    g = np.array(g, float)
    nr, nc = g.shape[:2]
    v = g.reshape(-1, 3)
    f = [(r * nc + i, r * nc + (i + 1) % nc, (r + 1) * nc + (i + 1) % nc, (r + 1) * nc + i) for r in range(nr - 1) for i in range(nc if closed else nc - 1)]
    f = np.array(f)
    n = normals(v, np.concatenate([f[:, :3], f[:, [0, 2, 3]]]))
    if out is not None and np.mean(np.einsum("ij,ij->i", n, v - np.asarray(out, float))) < 0:
        f = f[:, ::-1]; n = -n
    if dent:
        v = v + n * (dent * fbm(v, 14, seed, 2))[:, None]
    if callable(col):
        c = col(v)
    else:
        c = np.array(col) * (1 + 0.22 * fbm(v, 12, seed))[:, None]
    if thick:
        m = len(v)
        edge = []
        if not closed:
            edge += [((r + 1) * nc, r * nc) for r in range(nr - 1)] + [(r * nc + nc - 1, (r + 1) * nc + nc - 1) for r in range(nr - 1)]
        for i in range(nc if closed else nc - 1):
            j = (i + 1) % nc
            edge += [(i, j), ((nr - 1) * nc + j, (nr - 1) * nc + i)]
        vv = np.concatenate([v + n * thick, v])
        side = np.array([(a, a + m, b + m, b) for a, b in edge])
        ff = np.concatenate([f, f[:, ::-1] + m, side, ])
        # the sides may face either way depending on the sheet's winding: check one
        a, b = edge[0]
        mid = f[np.any(f == a, 1) & np.any(f == b, 1)][0]
        cen = v[mid].mean(0)
        nn = np.cross(vv[a + m] - vv[a], vv[b + m] - vv[a])
        if nn @ (v[a] - cen) < 0:
            ff = np.concatenate([f, f[:, ::-1] + m, side[:, ::-1]])
        h = how if named(how) else (np.tile(how[0], (2, 1)), np.tile(how[1], (2, 1)))
        add(part, vv, ff, np.concatenate([c, c * 0.45]), kind, h, glow=glow if np.ndim(glow) == 0 else np.tile(glow, 2))
        split_edges(part, 50)
    else:
        add(part, v, f, c, kind, how, glow=glow)
    if rim:
        rad, rc, rk = rim
        top = (v + n * (thick * 0.5)).reshape(nr, nc, 3)
        loops = [top[0], top[-1]] if closed else [np.concatenate([top[0], top[1:, -1], top[-1, ::-1][1:], top[::-1, 0][1:-1]])]
        for lp in loops:
            P = np.concatenate([lp, lp[:1]])
            h = how if named(how) else 0.03
            tube(part, P, rad, lambda q: np.array(rc) * (1 + 0.3 * fbm(q, 25, 3))[:, None], rk, h, 6, cap=False)
    return v.reshape(nr, nc, 3), n.reshape(nr, nc, 3)


def orb(part, c, r, col, kind, how, u=12, w=8, bump=0.0, glow=0.0, bs=30, seed=0):
    v, f = bd.orb(np.array(c, float), r, u, w)
    if bump:
        v = np.array(c) + (v - c) * (1 + bump * noise(v, bs, seed))[:, None]
    f = [q[::-1] for q in f]
    n = normals(v, np.array([q[:3] for q in f]))
    if np.mean(np.einsum("ij,ij->i", n, v - np.array(c))) < 0:
        f = [q[::-1] for q in f]
    cc = (col(v) if callable(col) else np.array(col)) * (1 + 0.25 * noise(v, 35, seed))[:, None]
    add(part, v, f, cc, kind, how, glow=glow(v) if callable(glow) else glow)


def link(part, c, along, side, size, how, col=(0.2, 0.19, 0.19), kind="Iron", thick=0.24, u=12, w=6):
    """One long chain link centred on c."""
    al = np.asarray(along, float) / np.linalg.norm(along)
    sd = np.asarray(side, float); sd = sd - al * (sd @ al); sd /= np.linalg.norm(sd)
    P = [c + al * size * (0.62 * math.cos(a) + 0.28 * np.sign(math.cos(a)) * min(1, abs(math.cos(a)) * 3)) + sd * size * 0.52 * math.sin(a)
         for a in np.linspace(0, 2 * math.pi, u, endpoint=False)]
    P = np.array(P + P[:1])
    nrm = np.cross(al, sd)
    v = []
    for i in range(u):
        d = P[(i + 1) % u] - P[i - 1]; d /= np.linalg.norm(d)
        o = np.cross(nrm, d)
        for b in np.linspace(0, 2 * math.pi, w, endpoint=False):
            v.append(P[i] + (o * math.cos(b) + nrm * math.sin(b)) * size * thick)
    v = np.array(v)
    f = [(i * w + j, i * w + (j + 1) % w, ((i + 1) % u) * w + (j + 1) % w, ((i + 1) % u) * w + j) for i in range(u) for j in range(w)]
    n = normals(v, np.array([q[:3] for q in f]))
    if np.mean(np.einsum("ij,ij->i", n, v - np.repeat(P[:-1], w, 0))) < 0:
        f = [q[::-1] for q in f]
    c_ = np.array(col) * (1 + 0.35 * noise(v, 60))[:, None]
    c_ = lerp(c_, V(0.23, 0.1, 0.045), smooth(0.05, 0.7, noise(v, 22, 4))[:, None] * 0.8)
    add(part, v, f, c_, kind, how)


def links(part, pts, size, how, **kw):
    """Chain links along a line. how ("rigid", chain) hangs each link on the bone it lies by."""
    P = np.array(pts, float)
    seg = np.linalg.norm(np.diff(P, axis=0), axis=1)
    L = np.concatenate([[0], np.cumsum(seg)])
    n = max(2, int(round(L[-1] / (size * 1.42))))
    for i in range(n):
        s = (i + 0.5) / n * L[-1]
        c = np.array([np.interp(s, L, P[:, k]) for k in range(3)])
        e = np.array([np.interp(min(s + 0.01, L[-1]), L, P[:, k]) - np.interp(max(s - 0.01, 0), L, P[:, k]) for k in range(3)])
        a, b = frame(e, (0, 1, 0))
        link(part, c, e, a if i % 2 else b, size, how, **kw)


# ------------------------------------------------------------------ sculpted fields
class Full(bd.Field):
    """A field over both sides, for things that are not mirrored."""

    def at(self, p):
        q = np.array(p, float).reshape(-1, 3)
        g = np.clip((q - self.lo) / self.h, 0, self.n - 1.001)
        i = g.astype(int); f = g - i
        out = 0
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = (f[:, 0] if dx else 1 - f[:, 0]) * (f[:, 1] if dy else 1 - f[:, 1]) * (f[:, 2] if dz else 1 - f[:, 2])
                    out = out + w * self.d[i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz]
        return out


def thin(v, f, tris):
    if len(f) <= tris:
        return v, f
    a, b = fast_simplification.simplify(v.astype(np.float32), f.astype(np.int32), 1 - tris / len(f), agg=4)
    return a.astype(float), b.astype(int)


def solid(F, tris, both=False, shape=None):
    """The field's surface as (vertices, triangles, normals). both: F is a left half, mirror it."""
    v, f = F.mesh()
    if both:
        v[:, 0] = np.maximum(v[:, 0], 0.0)
        f = f[~((v[f][:, :, 0] <= 1e-6).all(1))]
        v, f = thin(v, f, tris // 2)
        v[np.abs(v[:, 0]) < 0.004, 0] = 0.0
        n0 = len(v)
        v = np.concatenate([v, v * V(-1, 1, 1)])
        f = np.concatenate([f, f[:, ::-1] + n0])
        mid = np.where(np.abs(v[:n0, 0]) < 1e-9)[0]
        re = np.arange(len(v)); re[mid + n0] = mid
        f = re[f]
        f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
        f = f[np.unique(np.sort(f, 1), axis=0, return_index=True)[1]]
        used = np.unique(f); re = np.zeros(len(v), int); re[used] = np.arange(len(used))
        v, f = v[used], re[f]
    else:
        v, f = thin(v, f, tris)
    if np.einsum("ij,ij->", v[f[:, 0]] - v.mean(0), np.cross(v[f[:, 1]] - v.mean(0), v[f[:, 2]] - v.mean(0))) < 0:
        f = f[:, ::-1]
    return v, f, normals(v, f)


def hollow(F, v, n, near=0.03, far=0.075):
    """1 on open surfaces, toward 0 in creases."""
    return np.clip(F.at(v + n * near) / near, 0, 1) * 0.6 + np.clip(F.at(v + n * far) / far, 0, 1) * 0.4


# ------------------------------------------------------------------ staying cheap to draw
def slim(part, total, big=None):
    """Thins every piece of a part until it has about total triangles. The largest piece (a body) goes to
    big triangles; the rest share what is left. Colours and weights come from the nearest old point."""
    from scipy.spatial import cKDTree
    items = PARTS[part]
    size = [len(p["t"]) for p in items]
    first = int(np.argmax(size)) if big else -1
    rest = sum(n for i, n in enumerate(size) if i != first)
    k = min(1.0, (total - (big or 0)) / rest)
    for i, p in enumerate(items):
        want = big if i == first else max(24, int(size[i] * k))
        if size[i] <= want * 1.05 or size[i] < 40:
            continue
        # points that share a place but not a normal are joined for this, so no crack opens
        u, inv = np.unique(np.round(p["v"], 6), axis=0, return_inverse=True)
        t = inv.reshape(-1)[p["t"]]
        t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
        hard = len(u) < 0.6 * len(p["v"])
        v, t = fast_simplification.simplify(u.astype(np.float32), t.astype(np.int32), 1 - want / size[i], agg=3)
        v, t = v.astype(float), t.astype(int)
        t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
        if len(t) < 8:
            continue
        at = cKDTree(p["v"]).query(v)[1]
        q = {"v": v, "t": t, "c": p["c"][at], "k": p["k"], "i": p["i"][at], "w": p["w"][at], "n": normals(v, t)}
        if hard:           # flat-sided things stay so
            q = {**q, **{key: q[key][t.reshape(-1)] for key in ("v", "c", "i", "w")}, "t": np.arange(len(t) * 3).reshape(-1, 3)}
            q["n"] = np.repeat(np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]), 3, 0)
            q["n"] /= np.maximum(np.linalg.norm(q["n"], axis=1, keepdims=True), 1e-12)
        items[i] = q


# ------------------------------------------------------------------ writing
def write_glb(path, parts=None, rig=True):
    """One mesh node per part, one primitive per material kind, on one skeleton."""
    parts = parts or PARTS
    blob, views, acc = bytearray(), [], []

    def put(a, target, typ, mm=False, unit=False):
        """unit: whole numbers that stand for 0 to 1."""
        a = np.ascontiguousarray(a)
        while len(blob) % 4:
            blob.append(0)
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": a.nbytes, **({"target": target} if target else {})})
        blob.extend(a.tobytes())
        ct = {"f4": 5126, "u4": 5125, "u2": 5123, "u1": 5121}[a.dtype.str[1:]]
        d = {"bufferView": len(views) - 1, "componentType": ct, "count": len(a), "type": typ, **({"normalized": True} if unit else {})}
        if mm:
            d["min"], d["max"] = a.min(0).tolist(), a.max(0).tolist()
        acc.append(d)
        return len(acc) - 1
    gl = lambda p: np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1).astype(np.float32)
    nodes, meshes, mats, kinds = [], [], [], []
    joints = [n for n in NAMES]
    if rig:
        for n in joints:
            par = PARENT.get(n)
            while par is not None and par not in joints:
                par = PARENT.get(par, bd.PAR.get(par))
            base = J[par] if par else V(0, 0, 0)
            nodes.append({"name": n, "translation": gl((J[n] - base)[None])[0].astype(float).tolist(), "_p": par})
        for i, n in enumerate(joints):
            kids = [k for k, m in enumerate(joints) if nodes[k]["_p"] == n]
            if kids:
                nodes[i]["children"] = kids
        roots = [i for i in range(len(joints)) if nodes[i]["_p"] is None]
        for d in nodes:
            del d["_p"]
        ibm = np.tile(np.eye(4, dtype=np.float32), (len(joints), 1, 1))
        ibm[:, 3, :3] = -gl(np.array([J[n] for n in joints]))
        ibm_acc = put(ibm.reshape(-1, 16), None, "MAT4")
    top = []
    for name, items in parts.items():
        prim = []
        for k in dict.fromkeys(p["k"] for p in items):
            its = [p for p in items if p["k"] == k]
            off, tt = 0, []
            for p in its:
                tt.append(p["t"] + off); off += len(p["v"])
            cat = lambda key: np.concatenate([p[key] for p in its])
            if k not in kinds:
                kinds.append(k)
                mats.append({"name": k, "doubleSided": k == "Cloth", "pbrMetallicRoughness": {"metallicFactor": 0.0, "roughnessFactor": 0.85}})
            at = {"POSITION": put(gl(cat("v")), 34962, "VEC3", True), "NORMAL": put(gl(cat("n")), 34962, "VEC3"),
                  "COLOR_0": put(np.round(cat("c") * 65535).astype(np.uint16), 34962, "VEC4", unit=True)}
            # The shader lays its fine grain by where a point sits on the body at rest, which it can't see
            # once the bones have moved it: uv = x, y; uv2 = z and the side's share; uv3 = up and front shares.
            q, m = gl(cat("v")), np.abs(gl(cat("n"))) ** 4
            m = m / np.maximum(m.sum(1, keepdims=True), 1e-9)
            for i, (a, b) in enumerate(((q[:, 0], q[:, 1]), (q[:, 2], m[:, 0]), (m[:, 1], m[:, 2]))):
                at["TEXCOORD_%d" % i] = put(np.stack([a, b], 1).astype(np.float32), 34962, "VEC2")
            if rig:
                at["JOINTS_0"] = put(cat("i").astype(np.uint16), 34962, "VEC4")
                w = cat("w").astype(np.float32)
                at["WEIGHTS_0"] = put(np.round(w / w.sum(1, keepdims=True) * 65535).astype(np.uint16), 34962, "VEC4", unit=True)
            prim.append({"attributes": at, "indices": put(np.concatenate(tt).astype(np.uint32).reshape(-1), 34963, "SCALAR"), "material": kinds.index(k)})
        meshes.append({"name": name, "primitives": prim})
        nodes.append({"name": name, "mesh": len(meshes) - 1, **({"skin": 0} if rig else {})})
        top.append(len(nodes) - 1)
        print("%-16s %6d tris" % (name, sum(len(p["t"]) for p in items)))
    js = {"asset": {"version": "2.0", "generator": "art-src/bosses"}, "scene": 0, "nodes": nodes, "meshes": meshes, "materials": mats,
          "accessors": acc, "bufferViews": views, "buffers": [{"byteLength": len(blob)}]}
    if rig:
        nodes.append({"name": "BossRig", "children": roots})
        js["skins"] = [{"joints": list(range(len(joints))), "inverseBindMatrices": ibm_acc, "skeleton": len(nodes) - 1}]
        top.append(len(nodes) - 1)
    js["scenes"] = [{"nodes": top}]
    s = json.dumps(js, separators=(",", ":")).encode()
    s += b" " * (-len(s) % 4)
    blob.extend(b"\0" * (-len(blob) % 4))
    with open(path, "wb") as fh:
        fh.write(struct.pack("<III", 0x46546C67, 2, 28 + len(s) + len(blob)) + struct.pack("<II", len(s), 0x4E4F534A) + s + struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
