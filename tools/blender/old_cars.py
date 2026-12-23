"""Boxy 1980s-style cars, original shapes -> game/assets/cars/<name>.glb + .json. Front faces -Y.

The side outline (wheel arches included) is extruded across the car, sliced, then bent by body_x() so panels
curve slightly and catch light. The cabin is a real glasshouse with seats, so you can see the driver.
"""
import bpy, bmesh, json, math, sys
from pathlib import Path
from mathutils import Vector

OUT = Path(__file__).resolve().parents[2] / "game/assets/cars"
MATS = ["paint", "paint2", "glass", "trim", "chrome", "headlight", "taillight", "signal", "interior", "leather", "tyre", "rim", "plate", "wood", "sign"]
R = .30  # wheel radius

SPECS = {
    "sedan": dict(W=1.64, yf=-1.28, yr=1.24, nose=[(2.06, .32), (2.15, .46), (2.17, .8), (2.12, .9), (1.52, .935)],
                  deck=[(-.78, .915), (-1.95, .815), (-2.11, .76), (-2.15, .46), (-2.07, .30)],
                  cabin=[(-.80, .90), (-.20, 1.375), (.35, 1.41), (.98, 1.385), (1.50, .92)], pillars=[(.36, 1), (1.06, 0)]),
    "wagon": dict(W=1.66, yf=-1.30, yr=1.30, nose=[(2.10, .32), (2.18, .46), (2.17, .90)],
                  deck=[(-.80, .915), (-1.97, .815), (-2.13, .76), (-2.17, .46), (-2.09, .30)],
                  cabin=[(-.82, .90), (-.22, 1.38), (.6, 1.43), (1.86, 1.40), (2.13, .90)], pillars=[(.34, 1), (1.14, 1)]),
    "van": dict(W=1.70, yf=-1.32, yr=1.22, nose=[(1.92, .34), (2.0, .48), (1.99, 1.02)],
                deck=[(-1.80, 1.02), (-2.02, .92), (-2.06, .46), (-1.99, .32)],
                cabin=[(-1.82, 1.0), (-1.36, 1.80), (-.6, 1.90), (1.6, 1.88), (1.95, 1.0)], pillars=[(-.72, 1), (.32, 1), (1.24, 1)]),
}


def build(name):
    S = SPECS[name]
    W, yf, yr = S["W"], S["yf"], S["yr"]
    belt = S["cabin"][0][1]
    ymax = max(abs(p[0]) for p in S["nose"] + S["deck"])

    def body_x(y, z):
        """Half width of the body at (y, z): gentle barrel sides, tapered ends."""
        side = 1 - .055 * abs((z - .62) / .4) ** 2.2
        ends = 1 - .075 * (abs(y) / ymax) ** 5
        return W / 2 * side * ends

    objs = []

    def finish(bm, label, bevel=.0, angle=40):
        me = bpy.data.meshes.new(label)
        bm.normal_update()
        bm.to_mesh(me)
        bm.free()
        for m in MATS:
            me.materials.append(bpy.data.materials.get("car_" + m) or bpy.data.materials.new("car_" + m))
        ob = bpy.data.objects.new(label, me)
        bpy.context.scene.collection.objects.link(ob)
        if bevel:
            b = ob.modifiers.new("b", "BEVEL")
            b.width, b.segments, b.limit_method, b.angle_limit, b.harden_normals = bevel, 3, "ANGLE", math.radians(angle), True
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        dg = bpy.context.evaluated_depsgraph_get()
        ob.data = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(35))
        ob.select_set(False)
        objs.append(ob)
        return ob

    def mi(m):
        return MATS.index(m)

    def prism(outline, half):
        bm = bmesh.new()
        a = [bm.verts.new((-half, y, z)) for y, z in outline]
        b = [bm.verts.new((half, y, z)) for y, z in outline]
        k = len(outline)
        fa, fb = bm.faces.new(a), bm.faces.new(b[::-1])
        for i in range(k):
            bm.faces.new((a[(i + 1) % k], a[i], b[i], b[(i + 1) % k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        return bm

    def cut(bm, co, no):
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, dist=1e-5)

    # ---- body with wheel arches
    ar = R + .065
    arch = lambda c: [(c + ar * -math.cos(t), R + ar * math.sin(t)) for t in (math.radians(-14 + 208 * k / 14) for k in range(15))]
    outline = [*arch(yf), *arch(yr), *S["nose"], *S["deck"]]
    bm = prism(outline, .5)
    for z in (.42, .54, .62, .74, .86):
        cut(bm, (0, 0, z), (0, 0, 1))
    y = -ymax + .2
    while y < ymax:
        cut(bm, (0, y, 0), (0, 1, 0))
        y += .3
    for x in (-.47, -.38, 0, .38, .47):
        cut(bm, (x, 0, 0), (1, 0, 0))
    inside = S["cabin"][0][0] + .06, S["cabin"][-1][0] - .06
    for y in inside:
        cut(bm, (0, y, 0), (0, 1, 0))
    for v in bm.verts:
        h = body_x(v.co.y, v.co.z)
        crown = .018 * (1 - (v.co.x * 2) ** 2) if v.co.z > .7 else 0
        v.co.x *= 2 * h
        v.co.z += crown
    bm.normal_update()
    for f in bm.faces:
        c = f.calc_center_median()
        f.material_index = mi("paint2") if f.normal.z > .75 and c.z > .7 else mi("paint")
        if c.z < .95 and abs(c.x) < W / 2 - .02 and f.normal.z < .3 and any(abs(math.hypot(c.y - a, c.z - R) - ar) < .05 for a in (yf, yr)):
            f.material_index = mi("trim")
        if f.normal.z < -.8:
            f.material_index = mi("trim")
    lid = [f for f in bm.faces if f.material_index == mi("paint2") and inside[0] < f.calc_center_median().y < inside[1] and abs(f.calc_center_median().x) < .95 * body_x(f.calc_center_median().y, f.calc_center_median().z)]
    bmesh.ops.delete(bm, geom=lid, context="FACES")  # open under the windows, so you look down on seats and driver
    finish(bm, "body", .028)

    # ---- cabin: windows are inset faces
    bm = prism(S["cabin"], .5)
    for y, _ in S["pillars"]:
        cut(bm, (0, y, 0), (0, 1, 0))
    zt = max(p[1] for p in S["cabin"])
    for v in bm.verts:
        t = (v.co.z - belt) / (zt - belt)
        v.co.x *= 2 * (body_x(v.co.y * .6, belt) - .03 - .125 * max(t, 0) - (.012 if name == "van" else 0))
    bm.normal_update()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < -.9], context="FACES")
    glass_from = [-9] + [p[0] for p in S["pillars"]]
    keep = [True] + [bool(p[1]) for p in S["pillars"]]
    windows = []
    for f in bm.faces:
        c = f.calc_center_median()
        f.material_index = mi("paint2") if f.normal.z > .75 else mi("paint")
        if abs(f.normal.x) > .7:
            zone = sum(c.y > g for g in glass_from) - 1
            if keep[zone]:
                windows.append(f)
        elif f.normal.z < .8 and abs(f.normal.y) > .2:
            windows.append(f)
    bmesh.ops.inset_individual(bm, faces=windows, thickness=.052)
    bmesh.ops.inset_individual(bm, faces=windows, thickness=.014)
    rubber = {g for f in windows for e in f.edges for g in e.link_faces if g not in windows}
    for g in rubber:
        g.material_index = mi("trim")
    for f in windows:
        f.material_index = mi("glass")
        for v in f.verts:
            v.co -= f.normal * .006
    finish(bm, "cabin", .02, 28)

    # ---- everything else is boxes and lathes
    bm = bmesh.new()

    def box(c, s, m, rot=None, bev=0.0):
        done = bm.faces.layers.int.get("done") or bm.faces.layers.int.new("done")
        for f in bm.faces:
            f[done] = 1  # bevel rebuilds faces and clears tags, so mark old ones in a data layer
        r = bmesh.ops.create_cube(bm, size=1)
        for v in r["verts"]:
            v.co = Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
        if bev:
            bmesh.ops.bevel(bm, geom=list({e for v in r["verts"] for e in v.link_edges}), offset=bev, segments=2, affect="EDGES", profile=.6)
        fs = [f for f in bm.faces if not f[done]]
        vs = {v for f in fs for v in f.verts}
        for v in vs:
            p = v.co.copy()
            if rot:
                p.rotate(rot)
            v.co = p + Vector(c)
        for f in fs:
            f.material_index = mi(m)

    def lathe(c, axis, prof, m, sides=20):
        rings = []
        for r, h in prof:
            ring = []
            for k in range(sides):
                a = k * math.tau / sides
                p = (h, r * math.cos(a), r * math.sin(a)) if axis == "x" else ((r * math.cos(a), h, r * math.sin(a)) if axis == "y" else (r * math.cos(a), r * math.sin(a), h))
                ring.append(bm.verts.new(Vector(p) + Vector(c)))
            rings.append(ring)
        for i, (a, b) in enumerate(zip(rings, rings[1:])):
            for k in range(sides):
                f = bm.faces.new((a[k], a[(k + 1) % sides], b[(k + 1) % sides], b[k]))
                f.material_index = mi(m if isinstance(m, str) else m[i])

    from mathutils import Euler
    front, back = min(p[0] for p in S["deck"]), max(p[0] for p in S["nose"])
    van = name == "van"
    for y, s in ((front, -1), (back, 1)):  # bumpers with wrapped ends
        box((0, y + s * .035, .44), (W * .93, .13, .115), "chrome" if not van else "trim", bev=.025)
        box((0, y + s * .105, .44), (W * .9, .012, .03), "trim")
        for x in (-1, 1):
            box((x * (W / 2 - .045), y - s * .13, .44), (.07, .4, .1), "chrome" if not van else "trim", bev=.02)
    fz = .66 if not van else .74
    box((0, front + .02, fz), (W * .86, .05, .185), "trim")
    for k in range(6):
        box((0, front - .012, fz - .07 + k * .028), (W * .44, .02, .009), "chrome")
    for x in (-1, 1):
        box((x * W * .34, front - .004, fz), (.29, .035, .175), "chrome", bev=.01)
        box((x * W * .34, front - .018, fz), (.255, .03, .142), "headlight", bev=.014)
        box((x * (W * .34 + .2), front + .02, fz), (.075, .06, .15), "signal", bev=.01)
        tz = .69 if not van else .8
        box((x * W * .36, back + .004, tz), (.33 if not van else .13, .03, .165 if not van else .34), "taillight", bev=.01)
        box((x * W * (.36 if not van else .36) - x * .1 * (not van), back + .012, tz - (.0 if not van else .1)), (.07, .03, .15 if not van else .08), "signal", bev=.008)
        box((x * (body_x(-.55, belt) + .075), S["cabin"][0][0] + .14, belt + .075), (.14, .06, .1), "trim", bev=.018)
        box((x * body_x(-.5, belt), S["cabin"][0][0] + .15, belt + .03), (.06, .03, .03), "trim")
        L0, L1 = yf + ar + .03, yr - ar - .03
        box((x * (body_x(0, .57) + .004), (L0 + L1) / 2, .57), (.02, L1 - L0, .035), "trim", bev=.004)
    for y, z in ((front - .055, .345), (back + .06, .6 if not van else .56)):
        box((0, y, z), (.44, .014, .12), "plate")
    # door shut lines and handles follow the curved side
    doors = [S["cabin"][0][0] + .06, *[p[0] for p in S["pillars"]]]
    for y in doors:
        for x in (-1, 1):
            zs = [.27 + (belt - .28) * k / 8 for k in range(9)]
            for z0, z1 in zip(zs, zs[1:]):
                if any(math.hypot(y - a, z0 - R) < ar + .015 for a in (yf, yr)):
                    continue
                q = [Vector((x * (body_x(yy, z) + .0022), yy, z)) for yy, z in ((y - .004, z0), (y + .004, z0), (y + .004, z1), (y - .004, z1))]
                f = bm.faces.new([bm.verts.new(p) for p in (q if x > 0 else q[::-1])])
                f.material_index = mi("trim")
    for y in doors[1:]:
        for x in (-1, 1):
            box((x * (body_x(y, .8) + .006), y - .12, .8), (.022, .13, .026), "chrome", bev=.006)
    # interior
    floor = .30 if not van else .50
    hip = .50 if not van else .90
    mid, long = sum(inside) / 2, inside[1] - inside[0]
    box((0, mid, floor - .02), (W - .14, long, .04), "interior")
    for x in (-1, 1):
        box((x * (W / 2 - .075), mid, (floor + belt) / 2 - .02), (.02, long, belt - floor - .04), "interior")
    box((0, S["cabin"][0][0] + .17, belt - .06), (W * .84, .3, .16), "interior", bev=.03)
    sy = S["cabin"][0][0] + .82 if not van else -1.0
    base = hip - .165
    rows = [sy, sy + .88] if not van else [sy, sy + .85, sy + 1.65]
    for i, y in enumerate(rows):
        for x in (-.36, .36):
            wide = .5 if i == 0 else .68
            box((x, y, base + .02), (wide, .5, .15), "leather", bev=.04)
            box((x, y + .28, base + .37), (wide, .13, .64), "leather", Euler((math.radians(-12), 0, 0)), .04)
    hub = .87 if not van else 1.13
    lathe((.36, sy - .43, hub), "y", [(.175, -.012), (.19, 0), (.175, .012), (.16, 0), (.175, -.012)], "trim", 18)
    box((.36, sy - .42, hub), (.33, .012, .03), "trim")
    for x in (-.32, .3):
        c0 = S["cabin"][0]
        box((x, c0[0] + .06, c0[1] + .055), (.5, .012, .012), "trim", Euler((0, math.radians(-4), 0)))
    lathe((W * .28, back - .02, .29), "y", [(.025, 0), (.025, .16), (.018, .16), (.018, 0)], "chrome", 10)
    ztop = max(p[1] for p in S["cabin"])
    if name == "wagon":  # loaded roof rack
        for y in (-.05, .55, 1.15, 1.7):
            box((0, y, ztop + .06), (1.12, .03, .03), "chrome")
        for x in (-.55, .55):
            box((x, .82, ztop + .1), (.03, 1.9, .03), "chrome")
        for (x, y, z), s, m in (((-.2, .2, ztop + .2), (.62, .42, .2), "leather"), ((.27, .85, ztop + .19), (.45, .68, .18), "wood"), ((-.24, 1.02, ztop + .23), (.5, .6, .26), "interior")):
            box((x, y, z), s, m, bev=.03)
    finish(bm, "details")

    # ---- wheel: steel rim with hubcap, axle along X
    bm = bmesh.new()
    prof = [(.185, .085), (.20, .098), (.27, .095), (.292, .075), (R, .05), (R, -.05), (.292, -.075), (.27, -.095), (.20, -.098), (.185, -.085)]
    lathe((0, 0, 0), "x", prof, "tyre", 32)
    lathe((0, 0, 0), "x", [(.185, .085), (.19, .092), (.175, .08), (.165, .03), (.125, .035), (.115, .06), (.07, .078), (.0, .084)], ["rim", "rim", "rim", "rim", "chrome", "chrome", "chrome"], 32)
    lathe((0, 0, 0), "x", [(0, -.02), (.185, -.085)], "trim", 32)
    for k in range(10):
        a = k * math.tau / 10
        box((.034, .146 * math.cos(a), .146 * math.sin(a)), (.012, .03, .03), "trim")
    wheel = finish(bm, "Wheel")
    objs.remove(wheel)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = objs[0].data.name = "Body"
    print("CAR", name, "tris", sum(len(p.vertices) - 2 for p in objs[0].data.polygons), "wheel", sum(len(p.vertices) - 2 for p in wheel.data.polygons), [round(x, 2) for x in objs[0].dimensions])
    for m in list(bpy.data.materials):
        if m.users == 0:
            bpy.data.materials.remove(m)
    return dict(radius=R, width=.19, hub_y=R, front=dict(x=W / 2 - .12, z=-yf), rear=dict(x=W / 2 - .12, z=-yr), hip=[.36, hip, -sy], wheel=[.36, hub, .43 - sy], floor=floor)


for name in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else SPECS):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    info = build(name)
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_animations=False)
    (OUT / f"{name}.json").write_text(json.dumps(info))
