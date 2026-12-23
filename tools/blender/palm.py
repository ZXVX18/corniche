"""Date palms -> game/assets/nature/palm_0..2.glb, each with a Full mesh and a Lite one (far away, and for every shadow). Vertex colour: r = sway weight, g = random phase, b = dryness."""
import bpy, math, random
from pathlib import Path
from mathutils import Vector, Matrix

OUT = Path(__file__).resolve().parents[2] / "game/assets/nature"
UP = Vector((0, 0, 1))


def palm(seed, height, lite=False):
    r = random.Random(seed)
    v, f, mat, uv, col, smooth = [], [], [], [], [], []

    def face(pts, m, uvs, cols, sm=False):
        i = len(v)
        v.extend(pts)
        f.append(tuple(range(i, i + len(pts))))
        mat.append(m); uv.append(uvs); col.append(cols); smooth.append(sm)

    lean = Vector((r.uniform(-.5, .5), r.uniform(-.5, .5), 0))
    spine = lambda t: lean * (t * t) + UP * (height * t)
    # trunk: ringed taper
    n, sides, rings = int(height / (.9 if lite else .11)), 7 if lite else 12, []
    for i in range(n + 1):
        t = i / n
        rad = .27 * (1 - t) ** 6 + .19 - .03 * t
        rings.append([spine(t) + Vector((math.cos(a), math.sin(a), 0)) * rad * (1 + .05 * math.sin(3 * a + i)) for a in (k * math.tau / sides for k in range(sides))])
    for i in range(n):
        for k in range(sides):
            q = (k + 1) % sides
            y0, y1 = i * height / n, (i + 1) * height / n
            face([rings[i][k], rings[i][q], rings[i + 1][q], rings[i + 1][k]], 0,
                 [(k / sides * 1.4, y0), ((k + 1) / sides * 1.4, y0), ((k + 1) / sides * 1.4, y1), (k / sides * 1.4, y1)], [(0, 0, 0, 1)] * 4, True)
    stubs, row, y = 9, 0, .25  # old leaf bases in a diamond pattern
    while not lite and y < height - .05:
        t = y / height
        rad = .27 * (1 - t) ** 6 + .185 - .03 * t
        c, half, tall = spine(t), math.pi / stubs * .98, .095
        for k in range(stubs):
            a = (k + .5 * (row % 2)) * math.tau / stubs + r.uniform(-.03, .03)
            at = lambda da, rr, dy: c + Vector((math.cos(a + da), math.sin(a + da), 0)) * rr + UP * dy
            lip = at(0, rad + r.uniform(.035, .06), tall * .55)
            l, q, lo, hi = at(-half, rad, tall * .3), at(half, rad, tall * .3), at(0, rad, -tall), at(0, rad - .01, tall)
            for tri in ((lo, q, lip), (l, lo, lip), (q, hi, lip), (hi, l, lip)):
                face(list(tri), 0, [(a * .2 + .02 * j, y + .04 * j) for j in range(3)], [(0, 0, 0, 1)] * 3)
        y, row = y + tall * 1.02, row + 1
    top = spine(1)
    count = 58
    for i in range(count):
        r = random.Random(seed * 1000 + i)  # per frond, so Full and Lite match
        t = i / (count - 1)  # 0 = oldest, hanging; 1 = youngest, upright
        az = i * 2.39996 + r.uniform(-.2, .2)
        el = math.radians(-58 + 140 * t ** .8 + r.uniform(-7, 7))
        length = (2.5 + 1.5 * math.sin(math.pi * min(t + .25, 1))) * r.uniform(.9, 1.1)
        dry = max(0, 1 - t * 7) * r.uniform(.6, 1)
        droop = (1.15 - .75 * t) * r.uniform(.8, 1.2)
        out = Vector((math.cos(az), math.sin(az), 0))
        phase, side = r.random(), out.cross(UP)
        seg, pts, dirs = 9, [top + out * .1 + UP * (t * .35 - .15)], []
        for s in range(seg):
            e = el - droop * ((s + 1) / seg) ** 1.4
            d = out * math.cos(e) + UP * math.sin(e)
            dirs.append(d)
            pts.append(pts[-1] + d * length / seg)
        dirs.append(dirs[-1])
        for s in range(seg):  # midrib
            w0, w1 = .028 * (1 - s / seg) + .004, .028 * (1 - (s + 1) / seg) + .004
            c0, c1 = (((s / seg) ** 2, phase, max(dry, .35), 1), (((s + 1) / seg) ** 2, phase, max(dry, .35), 1))
            if lite:
                face([pts[s] + side * w0, pts[s] - side * w0, pts[s + 1] - side * w1, pts[s + 1] + side * w1], 1, [(.5, 0)] * 4, [c0, c0, c1, c1])
                continue
            for sg in (-1, 1):
                nn = dirs[s].cross(side)
                face([pts[s] + side * w0 * sg, pts[s] - nn * w0, pts[s + 1] - nn * w1, pts[s + 1] + side * w1 * sg][::sg], 1, [(.5, 0)] * 4, [c0, c0, c1, c1])
        leaves = 44
        for k in range(3, leaves, 3 if lite else 1):
            q = k / leaves
            s = min(int(q * seg), seg - 1)
            fr = q * seg - s
            base, d = pts[s].lerp(pts[s + 1], fr), dirs[s].lerp(dirs[s + 1], fr).normalized()
            nn = side.cross(d).normalized()
            ll = (.62 * math.sin(math.pi * (q * .86 + .1)) + .1) * r.uniform(.85, 1.1)
            for sg in (-1, 1):
                fwd = .55 + .5 * q
                tip_d = (side * sg * math.cos(fwd) + d * math.sin(fwd) + nn * r.uniform(.12, .42)).normalized()
                tip = base + tip_d * ll - UP * ll * (.16 + .2 * (1 - t))
                mid = base + tip_d * ll * .5
                w = d * (.058 if lite else .021)
                cb, ct = (q * q, phase, dry, 1), (min(q * q + .25, 1), phase, dry, 1)
                if lite:
                    face([base - w, tip, base + w][::sg], 1, [(0, 0), (.5, 1), (1, 0)][::sg], [cb, ct, cb])
                    continue
                face([base - w * .6, mid - w, tip, mid + w, base + w * .6][::sg], 1, [(0, 0), (0, .5), (.5, 1), (1, .5), (1, 0)][::sg], ([cb, cb, ct, cb, cb]))
    for _ in range(0 if lite else 5):  # date bunches
        az = r.uniform(0, math.tau)
        out = Vector((math.cos(az), math.sin(az), 0))
        c = top + out * .55 - UP * .55
        for _ in range(26):
            p = c + Vector((r.gauss(0, .09), r.gauss(0, .09), r.uniform(-.38, .1)))
            s = .024
            o = [p + Vector(d) * s for d in ((1, 0, 0), (0, 1, 0), (-1, 0, 0), (0, -1, 0), (0, 0, 1.3), (0, 0, -1.3))]
            for a, b, e in ((0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)):
                face([o[a], o[b], o[e]], 2, [(0, 0)] * 3, [(.05, .5, 0, 1)] * 3)
    me = bpy.data.meshes.new("palm")
    me.from_pydata(v, [], f)
    for m in ("palm_trunk", "palm_leaf", "palm_dates"):
        me.materials.append(bpy.data.materials.get(m) or bpy.data.materials.new(m))
    me.polygons.foreach_set("material_index", mat)
    me.polygons.foreach_set("use_smooth", smooth)
    me.uv_layers.new(name="UVMap").data.foreach_set("uv", [c for u in uv for p in u for c in p])
    me.color_attributes.new("Col", "BYTE_COLOR", "CORNER").data.foreach_set("color", [x for c in col for p in c for x in p])
    return me


OUT.mkdir(parents=True, exist_ok=True)
for i, (seed, h) in enumerate(((3, 7.2), (8, 8.6), (15, 10.0))):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for part in ("Full", "Lite"):
        ob = bpy.data.objects.new(part, palm(seed, h, part == "Lite"))
        bpy.context.scene.collection.objects.link(ob)
        print("PALM", i, part, "tris", sum(len(p.vertices) - 2 for p in ob.data.polygons))
    bpy.ops.export_scene.gltf(filepath=str(OUT / f"palm_{i}.glb"), export_format="GLB", export_animations=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False)
