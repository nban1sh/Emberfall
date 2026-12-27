"""Makes assets/crypt/deep/orc.glb from the pack's orc (Orc Cook by Almighty, CC0): the same body, with bones that
the game's walking code understands and moves cut to fit a fight.

  git show 39d6f89:assets/crypt/deep/orc.glb > /tmp/orc_pack.glb
  python3 art-src/orc/build_orc.py /tmp/orc_pack.glb assets/crypt/deep/orc.glb

What was wrong with the pack's moves: "hurt" is 14 s of sitting wounded on the ground, "attack" takes 6.6 s with the
blow 2.1 s in, "run" goes a body's width ahead of where the orc is and jumps where it loops, and every clip stands
somewhere else. Here every clip stands on the middle, and there is
  idle, walk, run     as they were, centred, the run's loop closed
  idle_ready          hunched for a fight, swaying a little
  attack, attack_2    the overhead smash with the blow LEAD seconds in, and the same from the other side
  death               the legs give way, it sits down hard and falls on its back
The hips are the root now, with thighs and spine right on them (gait_modifier.gd and weight_modifier.gd need that).
"""
import json, struct, sys
import numpy as np

FPS = 30
PLAY = 1.3      # models.gd attack_pose plays a swing this much faster
LEAD = 0.6      # seconds from the start of a swing to the blow, as played: art.json "lead"
NAMES = {"Pelvis": "Hips", "Waist": "Spine", "Spine01": "Spine1", "Spine02": "Spine2", "NeckTwist01": "Neck",
         "L_Thigh": "LeftUpLeg", "L_Calf": "LeftLeg", "L_Foot": "LeftFoot", "L_ToeBase": "LeftToeBase",
         "R_Thigh": "RightUpLeg", "R_Calf": "RightLeg", "R_Foot": "RightFoot", "R_ToeBase": "RightToeBase",
         "L_Clavicle": "LeftShoulder", "L_Upperarm": "LeftArm", "L_Forearm": "LeftForeArm", "L_Hand": "LeftHand",
         "R_Clavicle": "RightShoulder", "R_Upperarm": "RightArm", "R_Forearm": "RightForeArm", "R_Hand": "RightHand"}


# ---- quaternions (x, y, z, w), any leading shape
def mul(a, b):
    ax, ay, az, aw = np.moveaxis(a, -1, 0)
    bx, by, bz, bw = np.moveaxis(b, -1, 0)
    return np.stack([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
                     aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz], -1)


def inv(q):
    return q * np.array([-1, -1, -1, 1.0])


def turn(q, v):
    u = q[..., :3]
    t = 2 * np.cross(u, v)
    return v + q[..., 3:] * t + np.cross(u, t)


def about(axis, deg):
    a = np.radians(deg) / 2
    return np.append(np.array(axis, float) * np.sin(a), np.cos(a))


def slerp(a, b, k):
    k = np.asarray(k, float)[..., None]
    d = (a * b).sum(-1, keepdims=True)
    b = np.where(d < 0, -b, b)
    d = np.clip(np.abs(d), 0, 1)
    th = np.arccos(d)
    s = np.sin(th)
    near = s < 1e-4
    s = np.where(near, 1, s)
    q = np.where(near, a * (1 - k) + b * k, a * np.sin((1 - k) * th) / s + b * np.sin(k * th) / s)
    return q / np.linalg.norm(q, axis=-1, keepdims=True)


def ease(x):
    x = np.clip(x, 0, 1)
    return x * x * (3 - 2 * x)


def curve(keys, x):
    """A smooth curve through (x, y) keys that never overshoots (monotone cubic)."""
    X, Y = np.array(keys, float).T
    h = np.diff(X)
    d = np.diff(Y) / h
    m = np.concatenate([[d[0]], [0 if a * b <= 0 else 2 * a * b / (a + b) for a, b in zip(d, d[1:])], [d[-1]]])
    i = np.clip(np.searchsorted(X, x, "right") - 1, 0, len(h) - 1)
    t = np.clip((x - X[i]) / h[i], 0, 1)
    return ((1 + 2 * t) * (1 - t) ** 2 * Y[i] + t * (1 - t) ** 2 * h[i] * m[i]
            + t * t * (3 - 2 * t) * Y[i + 1] + t * t * (t - 1) * h[i] * m[i + 1])


# ---- the pack's file
src, dst = sys.argv[1:3]
raw = open(src, "rb").read()
jl = struct.unpack("<I", raw[12:16])[0]
J = json.loads(raw[20:20 + jl])
BIN = raw[28 + jl:]
nodes = J["nodes"]
skin = J["skins"][0]
old_parent = {c: i for i, n in enumerate(nodes) for c in n.get("children", [])}


def acc(i):
    a = J["accessors"][i]
    v = J["bufferViews"][a["bufferView"]]
    c = {"SCALAR": 1, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    return np.frombuffer(BIN, "<f4", a["count"] * c, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, c).astype(float)


top = nodes[J["scenes"][0]["nodes"][0]]
FRONT = np.array(top.pop("rotation"), float)     # the pack turns the whole rig to face +z; here the hips do that themselves
ids = {n.get("name"): i for i, n in enumerate(nodes)}
bones = [i for i in range(len(nodes)) if i in skin["joints"]]
bones += [i for i in (ids["Hip"], ids["BoneRoot"]) if i not in bones]
new_parent = {b: old_parent.get(b) for b in bones}
pelvis = ids["Pelvis"]
new_parent[pelvis] = None
new_parent[ids["Hip"]] = pelvis
new_parent[ids["BoneRoot"]] = pelvis
new_parent[ids["Waist"]] = pelvis
order = []
while len(order) < len(bones):          # parents first
    order += [b for b in bones if b not in order and (new_parent[b] is None or new_parent[b] in order)]
at = {b: k for k, b in enumerate(order)}
par = [-1 if new_parent[b] is None else at[new_parent[b]] for b in order]
P = at[pelvis]


def worlds(rot, pos):
    """Old local turns and places by node -> world turns and places for `order`."""
    got = {}

    def go(i):
        if i not in got:
            if i in old_parent and old_parent[i] in rot:
                q, p = go(old_parent[i])
                got[i] = (mul(q, rot[i]), p + turn(q, pos[i]))
            else:
                got[i] = (mul(FRONT, rot[i]), turn(FRONT, pos[i]))
        return got[i]
    w = [go(b) for b in order]
    return np.stack([x[0] for x in w], -2), np.stack([x[1] for x in w], -2)


def to_local(Q, X):
    q, x = Q.copy(), X.copy()
    for k, p in enumerate(par):
        if p >= 0:
            q[..., k, :] = mul(inv(Q[..., p, :]), Q[..., k, :])
            x[..., k, :] = turn(inv(Q[..., p, :]), X[..., k, :] - X[..., p, :])
    return q, x


def to_world(q, x):
    Q, X = q.copy(), x.copy()
    for k, p in enumerate(par):
        if p >= 0:
            Q[..., k, :] = mul(Q[..., p, :], q[..., k, :])
            X[..., k, :] = X[..., p, :] + turn(Q[..., p, :], x[..., k, :])
    return Q, X


def rest_of(i, what):
    return np.array(nodes[i].get(what, {"rotation": [0, 0, 0, 1], "translation": [0, 0, 0]}[what]), float)


rest_q, rest_x = to_local(*worlds({b: rest_of(b, "rotation") for b in bones}, {b: rest_of(b, "translation") for b in bones}))


def load(name):
    a = next(a for a in J["animations"] if a["name"] == name)
    end = max(J["accessors"][s["input"]]["max"][0] for s in a["samplers"])
    T = np.arange(round(end * FPS) + 1) / FPS
    rot = {b: np.tile(rest_of(b, "rotation"), (len(T), 1)) for b in bones}
    pos = {b: np.tile(rest_of(b, "translation"), (len(T), 1)) for b in bones}
    for c in a["channels"]:
        b, what = c["target"]["node"], c["target"]["path"]
        s = a["samplers"][c["sampler"]]
        t, v = acc(s["input"])[:, 0], acc(s["output"])
        if what == "scale":
            assert np.allclose(v, 1, atol=0.02), "a bone changes size: " + name
        elif b in rot:
            if what == "rotation":
                for k in range(1, len(v)):
                    if v[k] @ v[k - 1] < 0:
                        v[k:] *= -1
            v = np.stack([np.interp(T, t, v[:, k]) for k in range(v.shape[1])], 1)
            if what == "rotation":
                rot[b] = v / np.linalg.norm(v, axis=1, keepdims=True)
            else:
                pos[b] = v
    return to_local(*worlds(rot, pos))


def look(clip, t):
    """The clip's pose at each time of t."""
    q, x = clip
    f = np.clip(np.asarray(t, float) * FPS, 0, len(q) - 1)
    i = np.minimum(f.astype(int), len(q) - 2)
    k = f - i
    return slerp(q[i], q[i + 1], np.repeat(k[:, None], q.shape[1], 1)), x[i] * (1 - k)[:, None, None] + x[i + 1] * k[:, None, None]


def mix(a, b, k):
    """From pose a to pose b; k for each frame, or for each frame and bone."""
    k = np.asarray(k, float)
    k = np.broadcast_to(k[:, None] if k.ndim == 1 else k, a[0].shape[:2])
    return slerp(a[0], b[0], k), a[1] * (1 - k)[..., None] + b[1] * k[..., None]


def centre(clip, t0=None):
    q, x = clip[0], clip[1].copy()
    mid = x[:, P].mean(0) if t0 is None else look(clip, [t0])[1][0, P]
    x[:, P, [0, 2]] -= mid[[0, 2]]
    return q, x


def close(clip, n):
    """Leads the last n frames into the first one, so that the loop has no jump."""
    q, x = clip
    k = np.zeros(len(q))
    k[-n:] = ease(np.arange(1, n + 1) / n)
    # what is missing at the end is spread over those frames
    dq = mul(inv(q[-1]), q[0])
    dq = np.where(dq[..., 3:] < 0, -dq, dq)
    one = np.zeros_like(dq)
    one[..., 3] = 1
    part = slerp(np.broadcast_to(one, q.shape), np.broadcast_to(dq, q.shape), np.repeat(k[:, None], q.shape[1], 1))
    return mul(q, part), x + (x[0] - x[-1]) * k[:, None, None]


def hold(pose, n):
    return np.repeat(pose[0], n, 0), np.repeat(pose[1], n, 0)


def mirror(clip, stand):
    """The same move from the other side: every bone takes its fellow's turn away from stand, one pose that is even
    on both sides (the rest pose isn't)."""
    names = [nodes[b]["name"] for b in order]
    other = [names.index(n.replace("L_", "R_", 1) if n.startswith("L_") else n.replace("R_", "L_", 1) if n.startswith("R_") else n) for n in names]
    Q, X = to_world(*clip)
    RQ, _ = to_world(*stand)
    d = mul(Q, inv(RQ))                          # turn from standing, in the world
    d = d[:, other] * np.array([1, -1, -1, 1.0])   # mirrored across x
    q, _ = to_local(mul(d, RQ), X)
    x = clip[1].copy()
    x[:, P, 0] *= -1
    return q, x


def bend(clip, name, axis, deg):
    """Turns one bone in the world, what hangs on it coming along. deg: one number or one for each frame."""
    q = clip[0].copy()
    Q, _ = to_world(*clip)
    k = [nodes[b]["name"] for b in order].index(name)
    r = np.stack([about(axis, d) for d in np.broadcast_to(deg, len(q))])
    pq = Q[:, par[k]] if par[k] >= 0 else np.tile([0, 0, 0, 1.0], (len(q), 1))
    q[:, k] = mul(inv(pq), mul(r, Q[:, k]))
    return q, clip[1]


# ---- the moves
out = {}
idle = centre(load("idle"))
out["idle"] = idle
out["walk"] = close(centre(load("walk")), 8)
out["run"] = close(centre(load("run")), 9)

fight = centre(load("attack"), 0.3)
n = round(2.8 * FPS)
sway = 0.38 - 0.38 * np.cos(np.arange(n + 1) / n * 2 * np.pi)
out["idle_ready"] = look(fight, sway)


def smash(clip, ready):
    """keys: seconds as played -> seconds in the pack's clip"""
    keys = [(0, 0.8), (0.36, 1.78), (0.48, 1.97), (LEAD, 2.16), (0.72, 2.3), (0.9, 2.75), (1.2, 3.5), (1.5, 4.0)]
    end = keys[-1][0]
    T = np.arange(round(end * PLAY * FPS) + 1) / FPS / PLAY
    c = look(clip, curve(keys, T))
    return mix(c, hold(ready, len(T)), ease((T - (end - 0.5)) / 0.5))


ready = look(fight, [0.0])
out["attack"] = smash(fight, ready)
out["attack_2"] = smash(mirror(fight, look(idle, [0.0])), ready)

# death: hunched -> sat down hard -> flat on its back
sit = look(centre(load("hurt"), 0.0), [0.1])
sit = bend(bend(sit, "R_Forearm", (0, 0, 1), -14), "R_Hand", (0, 0, 1), -50)      # the hand it lands on lies flat
lie = look(idle, [0.0])
lie = bend(bend(lie, "L_Upperarm", (0, 0, 1), 28), "R_Upperarm", (0, 0, 1), -40)
lie = bend(bend(lie, "L_Thigh", (0, 0, 1), 9), "R_Thigh", (0, 0, 1), -12)
lie = bend(bend(lie, "R_Thigh", (1, 0, 0), -24), "R_Calf", (1, 0, 0), 38)
lie = bend(bend(lie, "L_Upperarm", (1, 0, 0), -20), "R_Upperarm", (1, 0, 0), -20)
lie = bend(lie, "Head", (0, 1, 0), 30)
lie = bend(lie, "Pelvis", (1, 0, 0), -90)
LIE_Y = 0.085
lie[1][:, P] = [0, LIE_Y, sit[1][0, P, 2] - 0.04]
T = np.arange(round(1.5 * FPS) + 1) / FPS
d = mix(hold(ready, len(T)), hold(sit, len(T)), curve([(0, 0), (0.12, 0.08), (0.45, 1), (2, 1)], T))
k = curve([(0, 0), (0.42, 0), (0.6, 0.18), (0.95, 1.0), (1.05, 0.965), (1.18, 1.0), (2, 1)], T)
q, x = mix(d, hold(lie, len(T)), k)
low = to_world(q, x)[1][:, [k for k, b in enumerate(order) if nodes[b]["name"] not in ("Hip", "BoneRoot")], 1].min(1)
up = np.maximum(0, 0.02 - low)
x[:, P, 1] += np.convolve(np.pad(up, 2, "edge"), [0.1, 0.2, 0.4, 0.2, 0.1], "valid")       # nothing goes through the floor
out["death"] = q, x

# ---- write it: the pack's file with new bones and new clips
used = {J["accessors"][i]["bufferView"] for p in J["meshes"][0]["primitives"] for i in [*p["attributes"].values(), p["indices"]]}
used |= {J["accessors"][skin["inverseBindMatrices"]]["bufferView"]} | {i["bufferView"] for i in J.get("images", []) if "bufferView" in i}
blob = bytearray()
views, view_at = [], {}
for i in sorted(used):
    v = dict(J["bufferViews"][i])
    o = v.get("byteOffset", 0)
    blob += b"\0" * (-len(blob) % 4)
    v["byteOffset"], view_at[i] = len(blob), len(views)
    blob += BIN[o:o + v["byteLength"]]
    views.append(v)
accs, acc_at = [], {}
for i, a in enumerate(J["accessors"]):
    if a.get("bufferView") in used:
        acc_at[i] = len(accs)
        accs.append({**a, "bufferView": view_at[a["bufferView"]]})
for p in J["meshes"][0]["primitives"]:
    p["attributes"] = {k: acc_at[v] for k, v in p["attributes"].items()}
    p["indices"] = acc_at[p["indices"]]
skin["inverseBindMatrices"] = acc_at[skin["inverseBindMatrices"]]
for im in J.get("images", []):
    if "bufferView" in im:
        im["bufferView"] = view_at[im["bufferView"]]


def add(v, kind):
    v = np.asarray(v, "<f4")
    views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": v.nbytes})
    blob.extend(v.tobytes())
    a = {"bufferView": len(views) - 1, "componentType": 5126, "count": len(v), "type": kind}
    if kind == "SCALAR":
        a["min"], a["max"] = [float(v.min())], [float(v.max())]
    accs.append(a)
    return len(accs) - 1


for i, node in enumerate(nodes):
    if i in at:
        kids = [b for b in order if new_parent[b] == i]
        node.pop("children", None)
        if kids:
            node["children"] = kids
        node["rotation"], node["translation"] = rest_q[at[i]].tolist(), rest_x[at[i]].tolist()
        node["name"] = NAMES.get(node["name"], node["name"])
arm = nodes[ids["Armature"]]
arm["children"] = [pelvis if c == ids["BoneRoot"] else c for c in arm["children"]]
if "skeleton" in skin:
    skin["skeleton"] = pelvis

J["animations"] = []
for name, (q, x) in out.items():
    q = q.copy()
    for f in range(1, len(q)):
        q[f] = np.where((q[f] * q[f - 1]).sum(-1, keepdims=True) < 0, -q[f], q[f])
    t_all, t_one = add(np.arange(len(q)) / FPS, "SCALAR"), add([0.0], "SCALAR")
    an = {"name": name, "samplers": [], "channels": []}
    for k, b in enumerate(order):
        for what, v, kind in (("rotation", q[:, k], "VEC4"), ("translation", x[:, k], "VEC3")):
            still = np.abs(v - v[0]).max() < 2e-4
            an["samplers"].append({"input": t_one if still else t_all, "output": add(v[:1] if still else v, kind)})
            an["channels"].append({"sampler": len(an["samplers"]) - 1, "target": {"node": b, "path": what}})
    J["animations"].append(an)
J["accessors"], J["bufferViews"], J["buffers"] = accs, views, [{"byteLength": len(blob)}]
blob += b"\0" * (-len(blob) % 4)
J["buffers"][0]["byteLength"] = len(blob)
js = json.dumps(J, separators=(",", ":")).encode()
js += b" " * (-len(js) % 4)
with open(dst, "wb") as f:
    f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(js) + len(blob)) + struct.pack("<I4s", len(js), b"JSON") + js
            + struct.pack("<I4s", len(blob), b"BIN\0") + blob)

# ---- what came out
for name, c in out.items():
    Q, X = to_world(*c)
    names = [nodes[b]["name"] for b in order]
    seen = [n not in ('Hip', 'BoneRoot') for n in names]
    low = X[:, seen, 1].min()
    drift = np.abs(c[1] - rest_x).max((0, 2))
    drift[[P, names.index('Hip'), names.index('BoneRoot')]] = 0
    print("%-11s %.2f s, lowest joint %.3f (%s), hips %s to %s, most a bone sits off its rest: %s %.3f" % (
        name, (len(c[0]) - 1) / FPS, low, np.array(names)[seen][X[:, seen, 1].min(0).argmin()], X[:, P].min(0).round(2), X[:, P].max(0).round(2), names[drift.argmax()], drift.max()))
