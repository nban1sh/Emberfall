"""Reads a rigged creature from a .glb (Mesh2Motion's spider and dragon, both CC0) and hands kit.py its
rig, so new parts can be modelled on its own bones. Axes are turned to kit.py's: it faces -Y, Z is up."""
import json, struct
import numpy as np
import kit


def read(path):
    b = open(path, "rb").read()
    n = struct.unpack("<I", b[12:16])[0]
    js, blob = json.loads(b[20:20 + n]), b[28 + n:]

    def acc(i):
        a = js["accessors"][i]; bv = js["bufferViews"][a["bufferView"]]
        dt = {5126: "<f4", 5125: "<u4", 5123: "<u2", 5121: "u1"}[a["componentType"]]
        c = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
        sz = np.dtype(dt).itemsize * c
        st = bv.get("byteStride", sz); o = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        out = np.stack([np.frombuffer(blob, dt, c, o + k * st) for k in range(a["count"])]) if st != sz else np.frombuffer(blob, dt, c * a["count"], o).reshape(-1, c)
        if a.get("normalized"):
            out = out / np.iinfo(out.dtype).max
        return out
    sk = js["skins"][0]
    ibm = acc(sk["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    names = [js["nodes"][i]["name"] for i in sk["joints"]]
    par = {}
    for i, nd in enumerate(js["nodes"]):
        for c in nd.get("children", []):
            par[c] = i
    zup = lambda p: np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)
    rest = np.linalg.inv(ibm)
    J = {nm: zup(rest[k, :3, 3][None])[0] for k, nm in enumerate(names)}
    P = {nm: (js["nodes"][par[i]]["name"] if par.get(i) in sk["joints"] else None) for i, nm in zip(sk["joints"], names)}
    pr = js["meshes"][0]["primitives"][0]; at = pr["attributes"]
    v = zup(acc(at["POSITION"]).astype(float)); f = acc(pr["indices"]).reshape(-1, 3).astype(int)
    w = np.zeros((len(v), len(names)))
    ji, wt = acc(at["JOINTS_0"]).astype(int), acc(at["WEIGHTS_0"]).astype(float)
    for k in range(4):
        np.add.at(w, (np.arange(len(v)), ji[:, k]), wt[:, k])
    # weld what the texture seams split
    _, first, inv = np.unique(np.round(v, 4), axis=0, return_index=True, return_inverse=True)
    v, w, f = v[first], w[first], inv.reshape(-1)[f]
    f = f[(f[:, 0] != f[:, 1]) & (f[:, 1] != f[:, 2]) & (f[:, 0] != f[:, 2])]
    return v, f, w / w.sum(1, keepdims=True), names, J, P


def take_rig(names, J, P):
    """From here on kit.py's bones are this creature's."""
    kit.J.clear(); kit.J.update(J)
    kit.NAMES[:] = names
    kit.PARENT.clear(); kit.PARENT.update(P)
    kit.bd.PAR = P
    kit.CHAINS.clear(); kit.PARTS.clear()


def finer(v, f, w, k=0.5):
    """Splits every triangle in four and rounds the result (Loop), weights along with it."""
    x = np.concatenate([v, w], 1)
    e = np.sort(np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]]), 1)
    opp = np.concatenate([f[:, 2], f[:, 0], f[:, 1]])
    u, inv, cnt = np.unique(e, axis=0, return_inverse=True, return_counts=True)
    inv = inv.reshape(-1)
    s = np.zeros((len(u), x.shape[1])); np.add.at(s, inv, x[opp])
    mid = 0.5 * (x[u[:, 0]] + x[u[:, 1]])
    inner = cnt == 2
    mid[inner] = 0.375 * (x[u[inner, 0]] + x[u[inner, 1]]) + 0.125 * s[inner]
    # old points move toward their neighbours, but an open edge only along itself
    n = len(v); nb = np.zeros((n, x.shape[1])); d = np.zeros(n)
    border = np.zeros(n, bool); border[u[~inner].reshape(-1)] = True
    use = inner[:, None] & ~border[u] | ~inner[:, None]
    for a, b in ((0, 1), (1, 0)):
        m = use[:, a]
        np.add.at(nb, u[m, a], x[u[m, b]]); np.add.at(d, u[m, a], 1)
    beta = np.where(border, 0.25, 0.375) * k * 2
    old = x * (1 - beta)[:, None] + nb / np.maximum(d, 1)[:, None] * beta[:, None]
    m = len(f)
    a, b, c = inv[:m] + n, inv[m:2 * m] + n, inv[2 * m:] + n
    f2 = np.concatenate([np.stack([f[:, 0], a, c], 1), np.stack([f[:, 1], b, a], 1), np.stack([f[:, 2], c, b], 1), np.stack([a, b, c], 1)])
    y = np.concatenate([old, mid])
    return y[:, :3], f2, np.maximum(y[:, 3:], 0)


def finished(w):
    """A dense weight table as the four strongest bones a point."""
    o = np.argsort(-w, 1)[:, :4]
    q = np.take_along_axis(w, o, 1)
    return o, q / q.sum(1, keepdims=True)
