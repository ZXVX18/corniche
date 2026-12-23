"""Parametric Mediterranean apartment blocks -> game/assets/buildings/<name>.glb + .json (prop spots).

blender -b -P tools/blender/buildings.py [-- name ...]
Facades are built in a local frame: u right, v up, w outward (metres). Blender -Y is the sea side.
Materials are named slots; the game assigns the real ones and tints each building.
Glass carries UV2 in metres plus a random seed in the vertex colour, for the fake-interior shader.
"""
import bpy, bmesh, json, math, random, sys
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "game/assets/buildings"
MATS = ["wall", "stone", "wood", "frame", "glass", "metal", "roof", "awning", "roller", "sign", "shopglass", "cloth", "door", "tank", "dial"]
SHELL = {"wall", "stone", "roof", "awning", "tank"}  # the Shell mesh; everything else goes in Detail, which only casts shadows up close
Z = Vector((0, 0, 1))


class Builder:
    def __init__(self, seed):
        self.v, self.f, self.m, self.uv, self.uv2, self.col, self.smooth = [], [], [], [], [], [], []
        self.rng = random.Random(seed)
        self.props = []

    def face(self, pts, mat, uv, uv2=None, col=(0, 0, 0, 1), smooth=False):
        i = len(self.v)
        self.v += pts
        self.f.append(tuple(range(i, i + len(pts))))
        self.m.append(MATS.index(mat))
        self.uv.append(uv)
        self.uv2.append(uv2 or [(0, 0)] * len(pts))
        self.col.append(col)
        self.smooth.append(smooth)

    def mesh(self, name, shell):
        keep = [i for i, m in enumerate(self.m) if (MATS[m] in SHELL) == shell]
        fs, ms, uvs, uv2s, cols, smooth = ([x[i] for i in keep] for x in (self.f, self.m, self.uv, self.uv2, self.col, self.smooth))
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], fs)
        for m in MATS:
            me.materials.append(bpy.data.materials.get("b_" + m) or bpy.data.materials.new("b_" + m))
        me.polygons.foreach_set("material_index", ms)
        me.polygons.foreach_set("use_smooth", smooth)
        a, b = me.uv_layers.new(name="UVMap"), me.uv_layers.new(name="UV2")
        a.data.foreach_set("uv", [c for f in uvs for p in f for c in p])
        b.data.foreach_set("uv", [c for f in uv2s for p in f for c in p])
        c = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        c.data.foreach_set("color", [x for f, k in zip(fs, cols) for _ in f for x in k])
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(me)
        return me


class Frame:
    def __init__(self, b, o, u, v=Z):
        self.b, self.o, self.u, self.v = b, Vector(o), Vector(u).normalized(), v
        self.n = self.u.cross(self.v)

    def p(self, u, v, w=0.0):
        return self.o + self.u * u + self.v * v + self.n * w

    def turned(self, u, v, w, angle, flip=False):
        """Hinged sub-frame: 0 = along +u (or -u if flip), 90 = straight out of the wall."""
        a = math.radians(angle)
        return Frame(self.b, self.p(u, v, w), self.u * math.cos(a) * (-1 if flip else 1) + self.n * math.sin(a), self.v)

    def poly(self, pts, mat, **k):
        """Counter-clockwise seen from outside. UVs are metres on the dominant plane."""
        a, b, c = (Vector(p) for p in pts[:3])
        n = (b - a).cross(c - a)
        ax = max(range(3), key=lambda i: abs(n[i]))
        i, j = ((2, 1), (0, 2), (0, 1))[ax]
        self.b.face([self.p(*p) for p in pts], mat, [(p[i] + self.o.x * .37, p[j]) for p in pts], **k)

    def box(self, u0, v0, w0, u1, v1, w1, mat, skip=""):
        P = self.poly
        if "f" not in skip: P([(u0, v0, w1), (u1, v0, w1), (u1, v1, w1), (u0, v1, w1)], mat)
        if "b" not in skip: P([(u1, v0, w0), (u0, v0, w0), (u0, v1, w0), (u1, v1, w0)], mat)
        if "r" not in skip: P([(u1, v0, w1), (u1, v0, w0), (u1, v1, w0), (u1, v1, w1)], mat)
        if "l" not in skip: P([(u0, v0, w0), (u0, v0, w1), (u0, v1, w1), (u0, v1, w0)], mat)
        if "t" not in skip: P([(u0, v1, w1), (u1, v1, w1), (u1, v1, w0), (u0, v1, w0)], mat)
        if "d" not in skip: P([(u0, v0, w0), (u1, v0, w0), (u1, v0, w1), (u0, v0, w1)], mat)

    def extrude(self, prof, u0, u1, mat, m0=0.0, m1=0.0, cap0=True, cap1=True, dv=0.0):
        """Sweep a (w, v) profile, listed wall-bottom -> out -> up -> wall, along u. m = mitre slope at each end."""
        for (aw, av), (bw, bv) in zip(prof, prof[1:]):
            av, bv = av + dv, bv + dv
            self.poly([(u0 - aw * m0, av, aw), (u1 + aw * m1, av, aw), (u1 + bw * m1, bv, bw), (u0 - bw * m0, bv, bw)], mat)
            if cap0 and not m0 and abs(av - bv) > 1e-4:
                self.poly([(u0, av, 0), (u0, av, aw), (u0, bv, bw), (u0, bv, 0)], mat)
            if cap1 and not m1 and abs(av - bv) > 1e-4:
                self.poly([(u1, av, aw), (u1, av, 0), (u1, bv, 0), (u1, bv, bw)], mat)

    def tube(self, pts, r, mat, sides=6):
        pts = [self.p(*p) for p in pts]
        rings = []
        for i, p in enumerate(pts):
            d = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
            x = d.cross(Vector((0.3, 0.2, 1)) if abs(d.z) < .9 else Vector((1, 0, 0))).normalized()
            y = d.cross(x)
            rings.append([p + (x * math.cos(t) + y * math.sin(t)) * r for t in (k * math.tau / sides for k in range(sides))])
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            for k in range(sides):
                q = (k + 1) % sides
                self.b.face([a[k], a[q], b[q], b[k]], mat, [(k * .1, i), (k * .1 + .1, i), (k * .1 + .1, i + 1), (k * .1, i + 1)], smooth=sides > 4)

    def lathe(self, u, v, w, prof, mat, sides=10, du=.2):
        """Revolve (radius, height) points, bottom to top, around the vertical at (u, v, w)."""
        c = self.p(u, v, w)
        rings = [[c + Vector((r * math.cos(t), r * math.sin(t), h)) for t in (k * math.tau / sides for k in range(sides))] for r, h in prof]
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            for k in range(sides):
                q = (k + 1) % sides
                self.b.face([a[k], a[q], b[q], b[k]], mat, [(k * du, prof[i][1]), (k * du + du, prof[i][1]), (k * du + du, prof[i + 1][1]), (k * du, prof[i + 1][1])], smooth=True)


# ---------- pieces ----------

def arch_pts(a0, a1, b1, n=10):
    r, c = (a1 - a0) / 2, (a0 + a1) / 2
    return [(c - r * math.cos(t), b1 - r + r * math.sin(t)) for t in (k * math.pi / n for k in range(n + 1))]


def opening(F, u0, u1, v0, v1, a0, a1, b0, b1, mat, arch=False, depth=.28):
    """Wall cell with a hole in it, plus the hole's inner sides."""
    F.poly([(u0, v0, 0), (a0, v0, 0), (a0, v1, 0), (u0, v1, 0)], mat)
    F.poly([(a1, v0, 0), (u1, v0, 0), (u1, v1, 0), (a1, v1, 0)], mat)
    if b0 > v0 + 1e-3:
        F.poly([(a0, v0, 0), (a1, v0, 0), (a1, b0, 0), (a0, b0, 0)], mat)
    top = arch_pts(a0, a1, b1) if arch else [(a0, b1), (a1, b1)]
    for (x, y), (x2, y2) in zip(top, top[1:]):
        F.poly([(x, y, 0), (x2, y2, 0), (x2, v1, 0), (x, v1, 0)], mat)
        F.poly([(x, y, -depth), (x2, y2, -depth), (x2, y2, 0), (x, y, 0)], mat, smooth=arch)
    s = top[0][1]
    F.poly([(a0, b0, 0), (a0, b0, -depth), (a0, s, -depth), (a0, s, 0)], mat)
    F.poly([(a1, b0, -depth), (a1, b0, 0), (a1, s, 0), (a1, s, -depth)], mat)
    F.poly([(a0, b0, 0), (a1, b0, 0), (a1, b0, -depth), (a0, b0, -depth)], "stone")


def pane(F, a0, a1, b0, b1, w, mat="glass", arch=False):
    pts = [(a0, b0), (a1, b0)] + (arch_pts(a0, a1, b1)[::-1] if arch else [(a1, b1), (a0, b1)])
    seed = F.b.rng.random()
    F.poly([(x, y, w) for x, y in pts], mat, uv2=[(x - a0, y - b0) for x, y in pts],
           col=(seed, min((a1 - a0) / 8, 1), min((b1 - b0) / 8, 1), 1))


def window_unit(F, a0, a1, b0, b1, arch=False, depth=.28, bars=True):
    w, t = -depth + .05, .065
    pane(F, a0, a1, b0, b1, w - .02, arch=arch)
    top = b1 - (a1 - a0) / 2 if arch else b1
    for u in (a0, a1 - t):
        F.box(u, b0, w - .03, u + t, top, w + .03, "frame", "bd")
    F.box(a0, b0, w - .03, a1, b0 + t, w + .03, "frame", "b")
    m = (a0 + a1) / 2
    F.box(m - .045, b0, w - .02, m + .045, top, w + .035, "frame", "bd")
    if bars:
        y = b0 + (top - b0) * (1 if arch else .72)
        F.box(a0, y - .035, w - .02, a1, y + .035, w + .035, "frame", "b")
    if not arch:
        F.box(a0, b1 - t, w - .03, a1, b1, w + .03, "frame", "bt")


def leaf(F, w, h):
    """Louvred shutter leaf, hinge at the frame origin."""
    s, t = .055, .018
    F.box(0, 0, -t, s, h, t, "wood")
    F.box(w - s, 0, -t, w, h, t, "wood")
    for y in (0, h * .5 - .04, h - .08):
        F.box(s, y, -t * .8, w - s, y + .08, t * .8, "wood", "lr")
    y = .08
    while y < h - .13:
        if not h * .5 - .09 < y < h * .5 + .03:
            F.poly([(s, y, t * .7), (w - s, y, t * .7), (w - s, y + .062, -t * .7), (s, y + .062, -t * .7)], "wood")
        y += .062


def shutters(F, a0, a1, b0, b1, mode):
    w, h = (a1 - a0) / 2, b1 - b0
    r = F.b.rng
    if mode == "closed":
        angles = (0, 0)
    elif mode == "ajar":
        angles = (r.uniform(20, 60), r.uniform(15, 70))
    else:
        angles = (r.uniform(150, 174), r.uniform(150, 174))
    leaf(F.turned(a0, b0, .03 if angles[0] else -.06, angles[0]), w - .01, h)
    leaf(F.turned(a1, b0, .03 if angles[1] else -.06, angles[1], flip=True), w - .01, h)


HOOD = [(0, 0), (.05, 0), (.07, .05), (.15, .09), (.2, .1), (.2, .16), (0, .2)]
BAND = [(0, 0), (.05, .0), (.09, .05), (.09, .15), (.04, .19), (0, .2)]
CORNICE = [(0, 0), (.08, 0), (.1, .1), (.2, .18), (.26, .32), (.5, .4), (.72, .46), (.72, .6), (.8, .68), (.8, .76), (0, .84)]
CORBEL = [(0, -.72), (.07, -.7), (.13, -.6), (.15, -.46), (.24, -.36), (.42, -.3), (.62, -.27), (.72, -.2), (.72, -.14), (0, -.14)]


def surround(F, a0, a1, b0, b1, arch=False, hood=False, sill=True, t=.15, d=.045):
    top = b1 - (a1 - a0) / 2 if arch else b1
    F.box(a0 - t, b0, 0, a0, top, d, "stone", "b")
    F.box(a1, b0, 0, a1 + t, top, d, "stone", "b")
    if arch:
        inner, r = arch_pts(a0, a1, b1), (a1 - a0) / 2
        outer = [((a0 + a1) / 2 + (x - (a0 + a1) / 2) * (r + t) / r, top + (y - top) * (r + t) / r) for x, y in inner]
        for i in range(len(inner) - 1):
            (x, y), (x2, y2), (X, Y), (X2, Y2) = inner[i], inner[i + 1], outer[i], outer[i + 1]
            F.poly([(x, y, d), (x2, y2, d), (X2, Y2, d), (X, Y, d)], "stone")
            F.poly([(X, Y, d), (X2, Y2, d), (X2, Y2, 0), (X, Y, 0)], "stone", smooth=True)
        m = (a0 + a1) / 2
        F.box(m - .11, b1 - .04, 0, m + .11, b1 + .3, .1, "stone", "b")
    else:
        F.box(a0 - t, b1, 0, a1 + t, b1 + t, d, "stone", "b")
        if hood:
            F.extrude(HOOD, a0 - .28, a1 + .28, "stone", dv=b1 + t)
    if sill:
        F.box(a0 - .2, b0 - .11, 0, a1 + .2, b0, .16, "stone", "b")


def railing(F, u0, u1, v, d, kind, h=1.0):
    """Three-sided balcony front at depth d."""
    runs = [((u0, d), (u1, d)), ((u0, .02), (u0, d)), ((u1, d), (u1, .02))]
    for (x0, w0), (x1, w1) in runs:
        n = max(2, int(math.hypot(x1 - x0, w1 - w0) / (.125 if kind != "stone" else .24)))
        at = lambda t: (x0 + (x1 - x0) * t, w0 + (w1 - w0) * t)
        if kind == "panel":
            a, b = F.p(x0, v, w0), F.p(x1, v, w1)
            S = Frame(F.b, a, b - a)
            L = (b - a).length
            S.box(0, .1, -.05, L, h - .08, .05, "wall")
            S.box(-.06, h - .08, -.08, L + .06, h, .08, "stone")
            continue
        mat = "stone" if kind == "stone" else "metal"
        for y, r in ((h, .09 if kind == "stone" else .028), (.09, .08 if kind == "stone" else .018)):
            F.tube([(x0, v + y, w0), (x1, v + y, w1)], r, mat, 4)
        out = (0, 1) if w0 == w1 else ((-1, 0) if x0 == u0 else (1, 0))
        for k in range(n + 1):
            x, w = at(k / n)
            if kind == "stone":
                F.lathe(x, v + .1, w, [(.05, 0), (.085, .12), (.09, .25), (.045, .5), (.04, .62), (.07, .72), (.07, h - .15)], "stone", 7)
            elif kind == "belly":
                F.tube([(x + out[0] * o, v + y, w + out[1] * o) for y, o in ((.09, 0), (.25, .1), (.45, .1), (.72, .02), (h, 0))], .008, "metal", 3)
            else:
                F.tube([(x, v + .09, w), (x, v + h, w)], .009, "metal", 3)
        if kind == "bars":  # ring frieze under the handrail
            for k in range(n):
                x, w = at((k + .5) / n)
                ring = [(x + .045 * math.cos(t) * (x1 != x0), v + h - .12 + .045 * math.sin(t), w + .045 * math.cos(t) * (x1 == x0)) for t in (j * math.tau / 6 for j in range(7))]
                F.tube(ring, .006, "metal", 3)


def balcony(F, u0, u1, v, d, kind):
    F.box(u0, v - .14, 0, u1, v, d, "stone", "b")
    F.extrude([(d, -.04), (d + .05, -.03), (d + .05, .03), (d, .04)], u0, u1, "stone", dv=v - .05)
    if kind != "panel":
        n = max(2, round((u1 - u0) / 1.5) + 1)
        for k in range(n):
            c = u0 + .2 + (u1 - u0 - .4) * k / (n - 1)
            F.extrude([(w * d / .95, y) for w, y in CORBEL], c - .1, c + .1, "stone", dv=v)
    railing(F, u0 + .05, u1 - .05, v, d - .06, kind)
    r = F.b.rng
    if r.random() < .28:  # laundry
        y, u, w = v + 1.55, u0 + .25, d + .12
        F.tube([(u0 + .1, y, w), ((u0 + u1) / 2, y - .06, w), (u1 - .1, y, w)], .004, "metal", 3)
        while u < u1 - .5:
            cw, ch = r.uniform(.3, .6), r.uniform(.45, .95)
            col = (r.random(), r.random(), 0, 1)
            cols = 3
            for k in range(cols):
                x0, x1 = u + cw * k / cols, u + cw * (k + 1) / cols
                z0, z1 = w + .03 * math.sin(k * 2.1), w + .03 * math.sin((k + 1) * 2.1)
                F.poly([(x0, y - ch, z0 * 1.01), (x1, y - ch, z1 * 1.01), (x1, y - .03, w), (x0, y - .03, w)], "cloth", col=col, smooth=True)
            u += cw + r.uniform(.05, .3)


def rusticated(F, u0, u1, v0, v1):
    y = v0
    while y < v1 - .05:
        t = min(y + .46, v1)
        F.box(u0, y + .02, 0, u1, t, .05, "stone", "b")
        y = t
    F.poly([(u0, v0, 0), (u1, v0, 0), (u1, v1, 0), (u0, v1, 0)], "stone")


def awning(F, u0, u1, v, reach, col):
    drop, n = .62, 6
    at = lambda t: (v - drop * t - .05 * math.sin(t * math.pi), .06 + reach * t)
    for k in range(n):
        (y0, w0), (y1, w1) = at(k / n), at((k + 1) / n)
        F.b.face([F.p(u0, y1, w1), F.p(u1, y1, w1), F.p(u1, y0, w0), F.p(u0, y0, w0)], "awning",
                 [(0, w1), (u1 - u0, w1), (u1 - u0, w0), (0, w0)], col=col, smooth=True)
    y, w = at(1)
    x, s = u0, (u1 - u0) / round((u1 - u0) / .24)
    while x < u1 - .01:
        pts = [(x + s, y), (x, y), (x, y - .13), (x + s * .2, y - .2), (x + s * .5, y - .23), (x + s * .8, y - .2), (x + s, y - .13)]
        F.b.face([F.p(a, b, w) for a, b in reversed(pts)], "awning", [(a - u0, w + y - b) for a, b in reversed(pts)], col=col)
        x += s
    for u in (u0 + .04, u1 - .04):
        F.tube([(u, v - .7, .05), (u, y + .02, w - .02)], .014, "metal", 4)
        F.poly([(u, y, w), (u, v, .06), (u, v - .75, .06)], "awning", col=col)


def shop(F, u0, u1, h, kind, idx):
    """Ground-floor bay: opening, glazing or roller, signboard, optional awning."""
    p, r = .38, F.b.rng
    a0, a1, b1 = u0 + p, u1 - p, 3.15
    rusticated(F, u0, a0, 0, h)
    rusticated(F, a1, u1, 0, h)
    F.poly([(a0, b1, 0), (a1, b1, 0), (a1, h, 0), (a0, h, 0)], "stone")
    d = .42
    F.poly([(a0, 0, 0), (a0, 0, -d), (a0, b1, -d), (a0, b1, 0)], "stone")
    F.poly([(a1, 0, -d), (a1, 0, 0), (a1, b1, 0), (a1, b1, -d)], "stone")
    F.poly([(a0, b1, -d), (a1, b1, -d), (a1, b1, 0), (a0, b1, 0)], "stone")
    F.poly([(a0, .02, 0), (a1, .02, 0), (a1, .02, -d), (a0, .02, -d)], "stone")
    if kind == "door":
        m, w = (a0 + a1) / 2, .8
        F.poly([(a0, 0, -d), (a1, 0, -d), (a1, b1, -d), (a0, b1, -d)], "stone")
        for s in (-1, 1):
            x0, x1 = sorted((m, m + s * w))
            F.box(x0 + .01, .03, -d, x1 - .01, 2.5, -d + .06, "door", "b")
            for y0, y1 in ((.25, 1.0), (1.12, 2.3)):
                F.box(x0 + .14, y0, -d + .06, x1 - .14, y1, -d + .085, "door", "b")
        F.box(m - w - .12, 0, -d, m - w, 2.62, -d + .1, "frame", "b")
        F.box(m + w, 0, -d, m + w + .12, 2.62, -d + .1, "frame", "b")
        pane(F, m - w, m + w, 2.62, 3.08, -d + .02)
        F.b.props.append(("lantern", F.p(m, 3.3, .1), F.n))
        return
    if kind == "roller":
        y = .02
        while y < b1 - .02:
            for (y0, w0), (y1, w1) in (((y, 0), (y + .035, .025)), ((y + .035, .025), (y + .085, 0))):
                F.poly([(a0, y0, -d + .1 + w0), (a1, y0, -d + .1 + w0), (a1, min(y1, b1), -d + .1 + w1), (a0, min(y1, b1), -d + .1 + w1)], "roller")
            y += .085
    else:
        pane(F, a0, a1, .5, b1, -d + .03, "shopglass")
        F.box(a0, .02, -d, a1, .5, -d + .08, "frame", "b")
        n = max(2, round((a1 - a0) / 1.1))
        for k in range(n + 1):
            x = a0 + (a1 - a0 - .06) * k / n
            F.box(x, .5, -d, x + .06, b1, -d + .09, "frame", "b")
        F.box(a0, 2.45, -d, a1, 2.52, -d + .09, "frame", "b")
        F.box(a0, b1 - .07, -d, a1, b1, -d + .09, "frame", "b")
    s0, s1 = a0 - .15, a1 + .15
    F.box(s0, 3.34, .05, s1, 4.02, .16, "metal", "bf")
    F.poly([(s0, 3.34, .161), (s1, 3.34, .161), (s1, 4.02, .161), (s0, 4.02, .161)], "sign",
           uv2=[(0, 0), (1, 0), (1, 1), (0, 1)], col=(idx / 16, (s1 - s0) / 8, 0, 1))
    F.b.props.append(("sign", F.p((s0 + s1) / 2, 3.7, .9), F.n))
    if kind == "cafe" or r.random() < .45:
        awning(F, a0 - .1, a1 + .1, 3.3, 1.9 if kind == "cafe" else 1.3, (r.random(), 0, 0, 1))


# ---------- whole buildings ----------

def facade(F, L, spec, m0, m1, cap0, cap1):
    r, st = F.b.rng, spec["style"]
    gh, fh, floors = spec["ground"], spec["floor"], spec["floors"]
    top = gh + fh * floors
    n = max(1, round(L / spec.get("bay", 3.5)))
    bw = L / n
    shops = spec.get("shops", ["glass", "roller", "glass", "door"])
    names = random.Random(round(L * 10) + floors).sample(range(1, 16), 15)  # so that no name hangs twice side by side; 0 is the café
    for i in range(n):
        kind = "door" if n == 1 and L < 3 else shops[(i + spec.get("shift", 0)) % len(shops)]
        r.randrange(16)  # keeps every other choice in the house the same
        shop(F, i * bw, (i + 1) * bw, gh, kind, 0 if kind == "cafe" else names[i % 15])
    if n > 1:
        F.b.props.append(("lamp", F.p(round(n / 2) * bw, 2.75, .06), F.n))
    miter = dict(m0=m0, m1=m1, cap0=cap0, cap1=cap1)
    F.extrude([(w * 1.5, v * 1.5) for w, v in BAND], 0, L, "stone", dv=gh - .15, **miter)
    for f in range(floors):
        v0, v1 = gh + f * fh, gh + (f + 1) * fh
        arch = st == "classic" and f == floors - 1
        wide = spec.get("long", ()) and f in spec["long"] and L > 6
        if wide:
            balcony(F, .25, L - .25, v0 + .12, 1.05, spec["rail"])
        for i in range(n):
            u0, u1, c = i * bw, (i + 1) * bw, (i + .5) * bw
            if st == "modern":
                w, b0, b1 = min(bw * .62, 2.4), v0 + .95, v0 + 2.55
                door = spec["balc"](i, f, n)
            else:
                w, b0, b1 = 1.2, v0 + .85, v0 + fh - (.45 if not arch else .4)
                door = wide or spec["balc"](i, f, n)
            if door:
                b0 = v0 + .14
            a0, a1 = c - w / 2, c + w / 2
            opening(F, u0, u1, v0, v1, a0, a1, b0, b1, "wall", arch)
            window_unit(F, a0, a1, b0, b1, arch)
            if st == "classic":
                surround(F, a0, a1, b0, b1, arch, hood=(f == 0 or (f + i) % 2 == 0) and not arch, sill=not door)
            elif st == "plain":
                F.box(a0 - .12, b0 - .1, 0, a1 + .12, b0, .1, "stone", "b")
            else:
                F.box(a0 - .06, b0 - .08, 0, a1 + .06, b0, .08, "stone", "b")
                if r.random() < .5 and not door:  # part-lowered roller blind
                    y = b1 - (b1 - b0) * r.choice((.25, .5, 1))
                    F.box(a0, y, -.18, a1, b1, -.14, "wood", "b")
            if st != "modern" and not arch:
                x = r.random()
                if x < .92:
                    shutters(F, a0, a1, b0, b1, "closed" if x < .2 else "ajar" if x < .36 else "open")
            if door and not wide:
                half = min(bw / 2 - .12, w / 2 + (.55 if st != "modern" else 1.0))
                balcony(F, c - half, c + half, v0 + .12, 1.0 if st != "modern" else 1.25, spec["rail"])
            if r.random() < spec.get("ac", .22) and bw > 2.4:
                F.b.props.append(("ac", F.p(u0 + .32 if door else c, (v0 + 1.9) if door else b0 - .78, .02), F.n))
        if st != "modern":
            F.extrude(BAND, 0, L, "stone", dv=v1 - .1, **miter)
        else:
            F.box(0 - 0, v1 - .22, 0, L, v1, .07, "stone", "b")
    if st == "modern":
        F.box(0, top, 0, L, top + .35, .35, "stone", "b")
    else:
        F.extrude(CORNICE, 0, L, "stone", dv=top - .05, **miter)
        k = int(L / .55)
        for i in range(k + 1):
            u = .1 + (L - .32) * i / k
            F.box(u, top + .17, .1, u + .12, top + .36, .42, "stone", "b")
    if st == "classic":  # corner stones
        for u, s, on in ((0, 1, cap0 or m0), (L, -1, cap1 or m1)):
            y, k = gh + .25, 0
            while on and y < top - .4:
                e = (.55 if k % 2 else .36) * s
                F.box(min(u, u + e), y, 0, max(u, u + e), y + .34, .035, "stone", "b")
                y, k = y + .4, k + 1
    if spec.get("pipe", True):
        u = L - .22 if L > 5 else .2
        F.tube([(u, .3, .12), (u, top - .2, .12)], .05, "metal", 6)


def plain_wall(F, L, H, windows, spec):
    if not windows:
        F.poly([(0, 0, 0), (L, 0, 0), (L, H, 0), (0, H, 0)], "wall")
        return
    n = max(1, round(L / 3.6))
    yard = random.Random(spec["seed"])  # its own dice, so the rest of the house stays as it was
    rest, F.b.rng = F.b.rng, yard
    for i in range(n):  # what you see from the alley: back doors, barred windows, meters
        u0, u1, G = i * L / n, (i + 1) * L / n, spec["ground"]
        c, kind = (u0 + u1) / 2, yard.choice(("door", "bars", "bars", "meter"))
        if kind == "door":
            opening(F, u0, u1, 0, G, c - .5, c + .5, .02, 2.2, "wall", depth=.16)
            F.box(c - .5, .02, -.16, c + .5, 2.2, -.12, yard.choice(("door", "roller")), "b")
            F.box(c + .34, 1.0, -.12, c + .4, 1.16, -.06, "metal", "b")
            F.box(c - .66, 2.2, 0, c + .66, 2.36, .07, "stone", "b")
            F.box(c - .7, 0, 0, c + .7, .13, .34, "stone", "bd")
        elif kind == "bars":
            opening(F, u0, u1, 0, G, c - .5, c + .5, 1.5, 2.6, "wall", depth=.18)
            window_unit(F, c - .5, c + .5, 1.5, 2.6, depth=.18, bars=False)
            for k in range(7):
                F.tube([(c - .45 + k * .15, 1.45, .03), (c - .45 + k * .15, 2.65, .03)], .011, "metal", 4)
            for y in (1.6, 2.5):
                F.box(c - .55, y, .02, c + .55, y + .03, .04, "metal", "b")
        else:
            F.poly([(u0, 0, 0), (u1, 0, 0), (u1, G, 0), (u0, G, 0)], "wall")
            F.box(c - .3, 1.15, 0, c + .3, 1.85, .17, "tank", "b")
            F.tube([(c, 1.85, .06), (c, G, .06)], .025, "metal", 5)
    F.b.rng = rest
    for f in range(spec["floors"]):
        v0 = spec["ground"] + f * spec["floor"]
        for i in range(n):
            u0, u1 = i * L / n, (i + 1) * L / n
            c = (u0 + u1) / 2
            opening(F, u0, u1, v0, v0 + spec["floor"], c - .55, c + .55, v0 + 1, v0 + 2.4, "wall", depth=.18)
            window_unit(F, c - .55, c + .55, v0 + 1, v0 + 2.4, depth=.18, bars=False)
            if yard.random() < .4:
                F.b.props.append(("vent", F.p(c, v0 + .22, .02), F.n))
    for u in (.3, L / n + .15):
        F.tube([(u, .1, .12), (u, H - .2, .12)], .06, "metal", 6)


def rooftop(b, pts, H, spec):
    r = b.rng
    F = Frame(b, (0, 0, 0), (1, 0, 0))
    b.face([Vector((*p, H)) for p in pts], "roof", [(p[0], p[1]) for p in pts])
    hp = .95
    for (p, q) in zip(pts, pts[1:] + pts[:1]):
        e = Frame(b, (*p, H), (q[0] - p[0], q[1] - p[1], 0))
        L = math.dist(p, q)
        e.box(0, 0, -.2, L, hp, .0, "wall", "d")
        e.box(-.03, hp, -.25, L + .03, hp + .08, .05, "stone")
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    x0, x1, y0, y1 = min(xs) + 2.2, max(xs) - 2.2, min(ys) + 3, max(ys) - 2
    cx, cy = (x0 + x1) / 2, y0 + (y1 - y0) * .7
    hut = Frame(b, (cx - 1.6, cy, H), (1, 0, 0))
    hut.box(0, 0, -3, 3.2, 2.7, 0, "wall", "d")
    hut.box(-.15, 2.7, -3.15, 3.35, 2.85, .15, "stone")
    for _ in range(spec.get("tanks", 3)):
        x, y = r.uniform(x0, x1), r.uniform(y0, y1)
        if abs(x - cx) < 2.6 and y > cy - 1:
            continue
        T = Frame(b, (x, y, H), (1, 0, 0))
        T.box(-.6, 0, -.6, .6, .5, .6, "metal", "d")
        T.lathe(0, .5, 0, [(0, 0), (.62, 0), (.64, .5), (.62, 1.3), (.5, 1.45), (.22, 1.55), (0, 1.56)], "tank", 14)
    for _ in range(spec.get("dishes", 7)):
        x, y = r.uniform(x0 - 1, x1 + 1), r.uniform(y0 - 1.6, y1)
        a = math.radians(r.uniform(-120, -60))
        rad = r.uniform(.4, .75)
        D = Frame(b, (x, y, H), (math.cos(a + math.pi / 2), math.sin(a + math.pi / 2), 0))
        D.tube([(0, 0, 0), (0, 1.0, 0)], .03, "metal", 5)
        rings = [[(rad * q * math.cos(t), 1.25 + rad * q * math.sin(t) * .8 + (q * q) * .06, .1 + .3 * q * q * rad + rad * q * math.sin(t) * -.5) for t in (k * math.tau / 14 for k in range(14))] for q in (.05, .5, 1)]
        for A, B in zip(rings, rings[1:]):
            for k in range(14):
                q = (k + 1) % 14
                D.poly([A[k], B[k], B[q], A[q]], "tank", smooth=True)
                D.poly([A[q], B[q], B[k], A[k]], "tank", smooth=True)
        D.tube([(0, .95, .15), (0, 1.35, .15 + rad * .9)], .012, "metal", 4)
    for _ in range(3):
        x, y = r.uniform(x0, x1), r.uniform(y0, y1)
        F.tube([(x, H, -y), (x, H + r.uniform(2, 3.5), -y)], .02, "metal", 4)


def turret(b, c, H):
    """Corner cupola: the landmark at the junction."""
    F = Frame(b, (c[0], c[1], H), (1, 0, 0))
    F.lathe(0, 0, 0, [(2.0, -.2), (2.0, .5), (2.15, .55), (2.15, .75), (1.75, .8), (1.75, 2.9), (1.9, 2.95), (2.15, 3.15), (2.15, 3.3), (1.8, 3.4)], "stone", 8)
    dome = [(1.8 * math.cos(t), 3.4 + 2.1 * math.sin(t)) for t in (k * math.pi / 2 / 9 for k in range(9))]
    F.lathe(0, 0, 0, dome + [(.28, 5.5), (.32, 5.7), (.16, 5.8), (.12, 6.3), (.2, 6.4), (.04, 6.6), (.03, 7.6), (0, 7.62)], "tank", 24)
    for k in range(8):
        a = math.radians(22.5 + 45 * k)
        e = Frame(b, (c[0] + 1.62 * math.cos(a), c[1] + 1.62 * math.sin(a), H), (-math.sin(a), math.cos(a), 0))
        pane(e, -.38, .38, 1.1, 2.65, .03, arch=True)
        surround(e, -.38, .38, 1.1, 2.65, arch=True)


# ---------- landmarks ----------

def door_in(F, a0, a1, b0, b1, depth):
    """A shut arched door with iron bands, at the back of an opening."""
    F.poly([(a0, b0, -depth), (a1, b0, -depth)] + [(x, y, -depth) for x, y in arch_pts(a0, a1, b1)[::-1]], "door")
    for y in (b0 + .45, b0 + (b1 - b0) * .42):
        F.box(a0, y, -depth, a1, y + .13, -depth + .05, "metal", "b")
    F.box((a0 + a1) / 2 - .03, b0, -depth, (a0 + a1) / 2 + .03, b1 - .02, -depth + .04, "metal", "b")


def quoins(F, L, v0, v1, d=.06):
    y, k = v0, 0
    while y < v1 - .4:
        e = .62 if k % 2 else .4
        F.box(0, y, 0, e, y + .4, d, "stone", "b")
        F.box(L - e, y, 0, L, y + .4, d, "stone", "b")
        y, k = y + .46, k + 1


def gate():
    """The old town wall across each end of the seafront. Symmetric, so the same one fits both ends."""
    b = Builder(5)
    W, H, T, D = 32.5, 8.6, 2.6, .9
    F = Frame(b, (0, 0, 0), (1, 0, 0))
    cells = (0, 7.4, 4, 1.7, 3.0), (7.4, W / 2, 10.9, 6.2, 6.3), (W / 2, W - 7.4, W - 10.9, 6.2, 6.3), (W - 7.4, W, W - 4, 1.7, 3.0)
    for u0, u1, c, w, h in cells:
        a0, a1 = c - w / 2, c + w / 2
        opening(F, u0, u1, 0, H, a0, a1, 0, h, "wall", arch=True, depth=D)
        surround(F, a0, a1, 0, h, arch=True, sill=False, t=.2 + w * .07, d=.12)
        door_in(F, a0, a1, 0, h, D - .05)
    F.box(0, 0, -T, W, H, -D - .01, "wall", "f")
    F.extrude([(w * 1.5, v * 1.5) for w, v in BAND], 0, W, "stone", dv=H - .95)
    for k in range(19):
        F.box(.35 + k * 1.7, H, -.6, 1.3 + k * 1.7, H + 1, 0, "wall", "d")
    for u in (-1.7, W + 1.7):  # a round tower at each end
        c = F.p(u, 0, -1.2)
        F.lathe(u, -5, -1.2, [(4.1, 0), (3.6, 5), (3.4, 15.4), (3.75, 16), (3.75, 17), (3.1, 17), (3.1, 16.2), (0, 16.2)], "wall", 20, du=1.13)
        for k in range(20):
            a = math.tau * k / 20
            if k % 2:
                Frame(b, (c.x + 3.75 * math.cos(a), c.y + 3.75 * math.sin(a), 12), (-math.sin(a), math.cos(a), 0)).box(-.5, 0, -.55, .5, 1, 0, "wall", "d")
            elif k in (12, 14, 16, 18):
                Frame(b, (c.x + 3.45 * math.cos(a), c.y + 3.45 * math.sin(a), 5.6), (-math.sin(a), math.cos(a), 0)).box(-.09, 0, 0, .09, 1.3, .06, "metal", "b")
    return b, 5, 5, H


def clock():
    """The clock tower on the little square. The game adds the hands, 17.3 m up and 2.2 m out on every side."""
    b = Builder(7)
    sides = lambda r: [Frame(b, (x * r, y * r, 0), (u, v, 0)) for x, y, u, v in ((-1, -1, 1, 0), (1, -1, 0, 1), (1, 1, -1, 0), (-1, 1, 0, -1))]
    for r, y in ((3.5, 0), (3.1, .2)):
        sides(r)[0].box(0, y, -2 * r, 2 * r, y + .2, 0, "stone", "d")
    for r, v0, v1, w, b0, b1, crown in ((2.4, .4, 6, 1.9, .4, 3.9, .62), (1.9, 6, 15, .9, 8.4, 12.8, .5), (2.1, 15, 19.6, 0, 0, 0, .75)):
        for F in sides(r):
            L, a0, a1 = 2 * r, r - w / 2, r + w / 2
            if w:
                opening(F, 0, L, v0, v1, a0, a1, b0, b1, "wall", arch=True, depth=.35)
                surround(F, a0, a1, b0, b1, arch=True, sill=b0 > 1, t=.24, d=.08)
                window_unit(F, a0, a1, b0, b1, arch=True) if b0 > 1 else door_in(F, a0, a1, b0, b1, .3)
            else:
                F.poly([(0, v0, 0), (L, v0, 0), (L, v1, 0), (0, v1, 0)], "wall")
                dial(F, r, 17.3)
            quoins(F, L, v0 + .1, v1 - .84 * crown)
            F.extrude([(p * crown, q * crown) for p, q in CORNICE], 0, L, "stone", 1, 1, False, False, v1 - .84 * crown)
        sides(r + .3)[0].box(0, v1 - .05, -2 * r - .6, 2 * r + .6, v1, 0, "stone", "d")
    turret(b, (0, 0), 19.6)
    return b, 6, 4.5, 27.2


def dial(F, c, y):
    ring = lambda r, w: [(c + r * math.cos(t), y + r * math.sin(t), w) for t in (k * math.tau / 40 for k in range(40))]
    F.poly(ring(1.36, .06), "dial")
    edge = (1.36, .06), (1.4, .17), (1.62, .17), (1.7, 0)
    for (r0, w0), (r1, w1) in zip(edge, edge[1:]):
        A, B = ring(r0, w0), ring(r1, w1)
        for k in range(40):
            F.poly([A[k], B[k], B[(k + 1) % 40], A[(k + 1) % 40]], "stone", smooth=True)
    for k in range(12):
        s, t, h = math.sin(k * math.tau / 12), math.cos(k * math.tau / 12), .03 if k % 3 else .06
        F.poly([(c + r * s + e * t, y + r * t - e * s, .075) for r, e in ((1.0, -h), (1.0, h), (1.24, h), (1.24, -h))], "metal")


LANDMARKS = {"gate": gate, "clock": clock}


def every(k, o=0, skip=()):
    return lambda i, f, n: f not in skip and (i + o) % k == 0


SPECS = {
    # Edge kinds: s = street facade, b = back with small windows, p = blank party wall. Points run counter-clockwise.
    "corner_a": dict(seed=11, style="classic", pts=[(-22, 0), (-3.2, 0), (0, 3.2), (0, 20), (-22, 20)], edges="sssbp", floors=5, floor=3.7,
                     ground=4.7, rail="belly", balc=every(2, 1), long=(1,), shops=["cafe", "cafe", "glass", "door", "roller"], turret=(-2.6, 2.6)),
    "corner_b": dict(seed=23, style="modern", pts=[(3, 0), (24, 0), (24, 20), (0, 20), (0, 3)], edges="spbss", floors=8, floor=3.15,
                     ground=4.4, rail="panel", balc=lambda i, f, n: i % 3 != 1, shops=["glass", "glass", "roller", "door"], ac=.5, bay=4.0, dishes=10),
    "row_a": dict(seed=31, style="classic", pts=[(0, 0), (17, 0), (17, 17), (0, 17)], edges="spbp", floors=5, floor=3.6, ground=4.6,
                  rail="bars", balc=every(2), long=(0, 3), shops=["glass", "door", "roller", "glass"]),
    "row_b": dict(seed=47, style="plain", pts=[(0, 0), (14, 0), (14, 16), (0, 16)], edges="spbp", floors=6, floor=3.3, ground=4.3,
                  rail="bars", balc=every(2, 1), shops=["roller", "glass", "door", "glass"], ac=.45),
    "row_c": dict(seed=59, style="modern", pts=[(0, 0), (20, 0), (20, 18), (0, 18)], edges="spbp", floors=9, floor=3.1, ground=4.4,
                  rail="panel", balc=lambda i, f, n: (i + f // 3) % 2 == 0, shops=["glass", "roller", "glass", "door", "glass"], ac=.5, bay=4.0, dishes=12),
    "row_d": dict(seed=71, style="plain", pts=[(0, 0), (11, 0), (11, 15), (0, 15)], edges="spbp", floors=4, floor=3.5, ground=4.4,
                  rail="belly", balc=every(3, 1), shops=["glass", "door", "roller"], ac=.35),
}


def build(name):
    spec = SPECS[name]
    b = Builder(spec["seed"])
    pts, kinds = spec["pts"], spec["edges"]
    H = spec["ground"] + spec["floor"] * spec["floors"]
    k = len(pts)
    dirs = [Vector((pts[(i + 1) % k][0] - pts[i][0], pts[(i + 1) % k][1] - pts[i][1], 0)).normalized() for i in range(k)]
    miter = [math.tan(dirs[i - 1].angle(dirs[i]) / 2) for i in range(k)]
    for i in range(k):
        L = math.dist(pts[i], pts[(i + 1) % k])
        F = Frame(b, (*pts[i], 0), dirs[i])
        if kinds[i] == "s":
            before, after = kinds[i - 1] == "s", kinds[(i + 1) % k] == "s"
            facade(F, L, spec, miter[i] if before else 0, miter[(i + 1) % k] if after else 0, not before, not after)
        else:
            plain_wall(F, L, H, kinds[i] == "b", spec)
    rooftop(b, pts, H + (.35 if spec["style"] == "modern" else .7), spec)
    if "turret" in spec:
        turret(b, spec["turret"], H + 1.4)
    return b, spec["ground"], spec["floor"], H


def finish(name, b, ground, floor, H):
    for part in ("Shell", "Detail"):
        me = b.mesh(part, part == "Shell")
        bpy.context.scene.collection.objects.link(bpy.data.objects.new(part, me))
        print("BUILDING", name, part, "tris", sum(len(p.vertices) - 2 for p in me.polygons))
    print("BUILDING", name, "props", len(b.props), "height", round(H, 1))
    spots = [[t, round(p.x, 3), round(p.z, 3), round(-p.y, 3), round(math.degrees(math.atan2(n.x, -n.y)), 1)] for t, p, n in b.props]
    return {"props": spots, "ground": ground, "floor": floor, "height": H}


if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else [*SPECS, *LANDMARKS]
    OUT.mkdir(parents=True, exist_ok=True)
    for name in want:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        info = finish(name, *(LANDMARKS[name]() if name in LANDMARKS else build(name)))
        bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_animations=False,
                                  export_vertex_color="ACTIVE", export_all_vertex_colors=False)
        (OUT / f"{name}.json").write_text(json.dumps(info))
