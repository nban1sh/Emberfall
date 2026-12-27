"""One chest, dressed many ways. The box stands on z = 0 and is hollow; the lid's hinge line is the x axis at
the origin, and it reaches out toward -y. Both are narrower at the foot than at the rim, like a real sea chest."""
from chunky import *

INSIDE = "#1d1612"


def _wall_x(z, w, h, lean):
    return w / 2 - lean * (1 - z / h)


def box(m, w, d, h, woods, band, rows=2, lean=0.03, bands=(-0.3, 0.3), bw=0.085, feet=None, corner=None, rim=None, nail="#c9c6be", floor=True):
    """rows of heavy boards, iron straps at bands (share of the width), feet, and a rim the lid sits on."""
    t, lo = 0.05, 0.035
    rh = (h - lo) / rows
    tilt = math.atan2(lean, h)
    for r in range(rows):
        z = lo + rh * (r + 0.5)
        hx, hy = _wall_x(z, w, h, lean), _wall_x(z, d, h, lean)
        for s in (-1, 1):
            board(m, hx * 2, t, rh - 0.004, R.choice(woods), T((0, s * (hy - t / 2), z)) @ RX(-s * tilt), 0.013, 0.002, along=0, vary=0.12)
            board(m, t, hy * 2 - t * 1.6, rh - 0.004, R.choice(woods), T((s * (hx - t / 2), 0, z)) @ RY(s * tilt), 0.013, 0.002, along=1, vary=0.12)
    if floor:
        board(m, w - lean * 2 - t, d - lean * 2 - t, 0.03, INSIDE, T((0, 0, lo + 0.02)), 0, 0, vary=0)
    if rim:
        for s in (-1, 1):
            board(m, w + 0.02, 0.062, 0.05, rim, T((0, s * (d / 2 - 0.022), h - 0.025)), 0.012, along=0)
            board(m, 0.062, d - 0.08, 0.05, rim, T((s * (w / 2 - 0.022), 0, h - 0.025)), 0.012, along=1)
    for x in bands:
        for s in (-1, 1):
            zc = h / 2
            iron(m, bw, 0.02, h - 0.012, band, T((x * w, s * (_wall_x(zc, d, h, lean) + 0.007), zc)) @ RX(-s * tilt), 0.007)
            for z in (0.1, h - 0.10):
                if s < 0:
                    stud(m, (x * w, s * (_wall_x(z, d, h, lean) + 0.017), z), (0, s, 0), 0.02, nail)
    if corner:
        for sx in (-1, 1):
            for sy in (-1, 1):
                for z, k in ((0.055, 0), (h - 0.05, 1)):
                    iron(m, 0.13, 0.13, 0.10 if k else 0.11, corner, T((sx * (_wall_x(z, w, h, lean) - 0.052), sy * (_wall_x(z, d, h, lean) - 0.052), z)), 0.012)
    if feet:
        for sx in (-1, 1):
            for sy in (-1, 1):
                board(m, 0.14, 0.14, 0.07, feet, T((sx * (w / 2 - lean - 0.045), sy * (d / 2 - lean - 0.045), 0.03)), 0.016)


def handles(m, w, h, col, lean=0.03, z=0.6):
    for s in (-1, 1):
        x = _wall_x(h * z, w, h, lean)
        iron(m, 0.02, 0.13, 0.08, col, T((s * (x + 0.006), 0, h * z + 0.03)), 0.006)
        ring(m, 0.058, 0.013, T((s * (x + 0.032), 0, h * z - 0.02)) @ RY(PI / 2) @ RX(0.0), col, 8)


def lock(m, d, h, col, big=1.0, hole="#0d0b0a", glow=None):
    """A shield-shaped plate with a raised edge and a keyhole."""
    w, t = 0.10 * big, 0.115 * big
    pts = [(-w, t * 0.75), (w, t * 0.75), (w, -t * 0.2), (0, -t), (-w, -t * 0.2)]
    for k, y, c in ((1.0, 0.024, col), (0.72, 0.034, col)):
        bm = bmesh.new()
        front = [bm.verts.new((x * k * 0.9, -y, z * k * 0.9)) for x, z in pts]
        back = [bm.verts.new((x * k, -y + 0.024, z * k)) for x, z in pts]
        bm.faces.new(front)
        for i in range(5):
            bm.faces.new((front[i], back[i], back[(i + 1) % 5], front[(i + 1) % 5]))
        bm.normal_update()
        if bm.faces[:][0].normal.y > 0:
            bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        m.add(bm, c, T((0, -d / 2 - 0.004, h - t * 0.95)), kind="iron", grain=0.25, edge=0.026, vary=0.0)
    c = T((0, -d / 2 - 0.040, h - t * 0.95))
    m.add(slab(0.028 * big, 0.006, 0.028 * big, 0), glow or hole, c @ T((0, 0, 0.012 * big)) @ RY(PI / 4), kind="plain", grain=0, glow=bool(glow), vary=0)
    m.add(slab(0.014 * big, 0.006, 0.05 * big, 0), glow or hole, c @ T((0, 0, -0.018 * big)), kind="plain", grain=0, glow=bool(glow), vary=0)


def round_lid(m, w, d, rise, woods, band, n=5, bands=(-0.3, 0.3), bw=0.085, rim=None, caps=None, nail="#c9c6be", hasp=None):
    """Heavy boards bent over in an arch, straps over them, a rim, and iron along the ends if caps."""
    over, t = 0.02, 0.045
    pts = [(-d / 2 - (d / 2 + over) * math.cos(PI * i / n), 0.03 + (rise - 0.03) * math.sin(PI * i / n) ** 0.8) for i in range(n + 1)]
    for i in range(n):
        (y0, z0), (y1, z1) = pts[i], pts[i + 1]
        L, a = math.hypot(y1 - y0, z1 - z0), math.atan2(z1 - z0, y1 - y0)
        f = T((0, (y0 + y1) / 2, (z0 + z1) / 2)) @ RX(a)
        board(m, w + 0.02, L + 0.006, t, R.choice(woods), f @ T((0, 0, -t / 2)), 0.013, 0.002, along=0, vary=0.12)
        for x in bands:
            iron(m, bw, L + 0.012, 0.022, band, f @ T((x * w, 0, 0.006)), 0.007)
            if i in (0, n // 2, n - 1):
                stud(m, f @ Vector((x * w, 0, 0.017)), f.to_3x3() @ Vector((0, 0, 1)), 0.02, nail)
        if caps:
            for s in (-1, 1):
                iron(m, 0.06, L + 0.012, 0.026, caps, f @ T((s * (w / 2 - 0.012), 0, 0.004)), 0.008)
    for s in (-1, 1):                                            # the ends, cut to the arch
        bm = bmesh.new()
        o = [bm.verts.new((0, y * 0.985 - 0.005, max(0, z - 0.02))) for y, z in pts]
        if s < 0:
            o.reverse()
        bm.faces.new(o)
        i2 = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])["geom"]
        for v in i2:
            if isinstance(v, bmesh.types.BMVert):
                v.co.x -= s * 0.04
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        m.add(bm, woods[0], T((s * (w / 2 - 0.006), 0, 0)), along=1)
    if rim:
        for y in (-d - 0.004, 0.004):
            board(m, w + 0.045, 0.06, 0.055, rim, T((0, y, 0.026)), 0.013, along=0)
        for s in (-1, 1):
            board(m, 0.055, d, 0.055, rim, T((s * (w / 2 - 0.002), -d / 2, 0.026)), 0.013, along=1)
    if hasp:
        iron(m, 0.085, 0.022, 0.15, hasp, T((0, -d - 0.040, 0.02)), 0.008)
        stud(m, (0, -d - 0.051, 0.055), (0, -1, 0), 0.017, nail)
    return pts


def flat_lid(m, w, d, top, woods, band, n=3, bands=(-0.3, 0.3), bw=0.085, rim=None, nail="#c9c6be", hasp=None, warp=0.004):
    pw = (d + 0.03) / n
    for i in range(n):
        board(m, w + 0.04, pw - 0.004, 0.05, R.choice(woods), T((0, -d - 0.015 + pw * (i + 0.5), top - 0.025)), 0.014, warp, along=0, vary=0.12)
    if rim:
        for s in (-1, 1):
            board(m, 0.05, d, top - 0.04, rim, T((s * (w / 2 - 0.03), -d / 2, (top - 0.04) / 2)), 0.008, along=1)
        for y in (-d + 0.025, -0.025):
            board(m, w - 0.08, 0.05, top - 0.04, rim, T((0, y, (top - 0.04) / 2)), 0.008, along=0)
    for x in bands:
        iron(m, bw, d + 0.07, 0.022, band, T((x * w, -d / 2, top + 0.006)), 0.007)
        iron(m, bw, 0.022, top + 0.012, band, T((x * w, -d - 0.026, top / 2)), 0.007)
        for y in (-d + 0.08, -d / 2, -0.08):
            stud(m, (x * w, y, top + 0.017), (0, 0, 1), 0.02, nail)
    if hasp:
        iron(m, 0.085, 0.022, 0.13, hasp, T((0, -d - 0.040, 0.02)), 0.008)
