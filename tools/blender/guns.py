"""Three guns, own shapes -> game/assets/guns/<name>.glb. Run: blender -b -P tools/blender/guns.py [-- name ...]

The barrel points along +Y here, which is forward (-Z) in the game. The origin is where the web of the right hand sits, right behind the trigger.
"""
import bpy, bmesh, math, sys
from pathlib import Path
from mathutils import Euler, Matrix, Vector

OUT = Path(__file__).resolve().parents[2] / "game/assets/guns"
OUT.mkdir(exist_ok=True)
MATS = ["steel", "worn", "black", "wood", "brass", "dark"]


class Model:
    def __init__(self):
        self.bm = bmesh.new()

    def _done(self, before, mat, bevel=0.0, segments=2):
        new = [f for f in self.bm.faces if f not in before]
        if bevel:
            edges = {e for f in new for e in f.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > math.radians(35)}
            got = bmesh.ops.bevel(self.bm, geom=list(edges), offset=bevel, segments=segments, affect="EDGES", clamp_overlap=True)
            new = [f for f in self.bm.faces if f not in before]
        for f in new:
            f.material_index = MATS.index(mat)

    def box(self, at, size, mat, bevel=.0012, turn=(0, 0, 0)):
        before = set(self.bm.faces)
        m = Matrix.Translation(at) @ Euler([math.radians(a) for a in turn]).to_matrix().to_4x4() @ Matrix.Diagonal((*size, 1))
        bmesh.ops.create_cube(self.bm, size=1, matrix=m)
        self._done(before, mat, bevel)

    def rod(self, a, b, r, mat, r2=None, sides=20, bevel=0.0, open_end=False):
        """A cylinder or cone from a to b."""
        before = set(self.bm.faces)
        a, b = Vector(a), Vector(b)
        m = Matrix.Translation((a + b) / 2) @ (b - a).to_track_quat("Z", "X").to_matrix().to_4x4()
        bmesh.ops.create_cone(self.bm, cap_ends=not open_end, segments=sides, radius1=r, radius2=r if r2 is None else r2, depth=(b - a).length, matrix=m)
        self._done(before, mat, bevel)

    def plate(self, outline, width, mat, bevel=.002, x=0.0):
        """A side view (y, z) given some width."""
        before = set(self.bm.faces)
        left = [self.bm.verts.new((x - width / 2, y, z)) for y, z in outline]
        right = [self.bm.verts.new((x + width / 2, y, z)) for y, z in outline]
        k = len(outline)
        faces = [self.bm.faces.new(left), self.bm.faces.new(right[::-1])]
        faces += [self.bm.faces.new((left[(i + 1) % k], left[i], right[i], right[(i + 1) % k])) for i in range(k)]
        bmesh.ops.recalc_face_normals(self.bm, faces=faces)
        self._done(before, mat, bevel, 3)

    def bent(self, points, r, mat, sides=8):
        """A wire through some points."""
        for a, b in zip(points, points[1:]):
            self.rod(a, b, r, mat, sides=sides)
        for p in points[1:-1]:
            before = set(self.bm.faces)
            bmesh.ops.create_uvsphere(self.bm, u_segments=sides, v_segments=6, radius=r, matrix=Matrix.Translation(p))
            self._done(before, mat)

    def save(self, name):
        me = bpy.data.meshes.new(name)
        self.bm.normal_update()
        self.bm.to_mesh(me)
        for m in MATS:
            me.materials.append(bpy.data.materials.new("gun_" + m))
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        bpy.context.view_layer.objects.active = ob
        ob.select_set(True)
        bpy.ops.object.shade_smooth_by_angle(angle=math.radians(32))
        print("GUN", name, "tris", sum(len(p.vertices) - 2 for p in me.polygons), [round(x, 3) for x in ob.dimensions])
        bpy.ops.export_scene.gltf(filepath=str(OUT / f"{name}.glb"), export_format="GLB", export_animations=False)


def trigger(g, y, z, guard=.03):
    g.bent([(0, y + .002, z), (0, y - .002, z - .010), (0, y + .004, z - .018)], .0022, "steel", 6)
    g.bent([(0, y + guard, z + .002), (0, y + guard - .002, z - .018), (0, y + guard - .012, z - .025), (0, y - .012, z - .025), (0, y - .022, z - .014)], .0024, "black", 6)


def pistol():
    g = Model()
    g.plate([(-.036, .022), (-.036, .040), (-.030, .047), (.140, .047), (.146, .041), (.146, .022)], .0235, "steel", .0025)  # slide
    for i in range(7):
        for x in (-.0119, .0119):
            g.box((x, -.030 + i * .0045, .034), (.0010, .0018, .020), "dark", 0)
    g.box((.0085, .052, .040), (.0080, .032, .0125), "worn", .0006)  # ejection port
    g.rod((0, .120, .034), (0, .1485, .034), .0066, "worn")
    g.rod((0, .1480, .034), (0, .1488, .034), .0046, "dark")
    g.box((0, .134, .0495), (.0034, .007, .0050), "steel", .0008)  # sights
    for x in (-.0055, .0055):
        g.box((x, -.026, .0495), (.0050, .008, .0055), "steel", .0008)
    g.plate([(-.034, .021), (.138, .021), (.138, .006), (.060, .004), (.024, -.002), (-.010, -.004), (-.040, .010), (-.046, .019)], .0215, "black", .002)  # frame
    g.plate([(.024, .002), (.010, -.040), (-.004, -.088), (-.046, -.080), (-.034, -.034), (-.030, .006)], .0290, "black", .0055)  # grip
    for x in (-.0148, .0148):
        g.plate([(.014, -.012), (.004, -.044), (-.006, -.076), (-.036, -.070), (-.027, -.034), (-.022, -.008)], .0022, "wood", .0008, x)
    g.box((0, -.0265, -.0875), (.0265, .046, .006), "steel", .0015, (-11, 0, 0))
    g.box((0, -.038, .030), (.0060, .010, .016), "steel", .0015, (25, 0, 0))  # hammer
    trigger(g, .036, .002, .030)
    g.save("pistol")


def smg():
    g = Model()
    g.rod((0, -.085, .042), (0, .205, .042), .0185, "steel", bevel=.0015, sides=28)  # tube
    g.rod((0, -.098, .042), (0, -.084, .042), .0200, "black", bevel=.002, sides=28)
    g.rod((0, .204, .042), (0, .222, .042), .0205, "black", bevel=.0015, sides=28)
    g.rod((0, .222, .042), (0, .372, .042), .0170, "steel", bevel=.001, sides=28)  # barrel jacket with rows of holes
    for i in range(6):
        for k in range(8):
            a = k * math.tau / 8 + (i % 2) * math.pi / 8
            p = Vector((math.cos(a) * .0171, .236 + i * .0235, .042 + math.sin(a) * .0171))
            g.rod(p - Vector((math.cos(a), 0, math.sin(a))) * .0008, p + Vector((math.cos(a), 0, math.sin(a))) * .0003, .0052, "dark", sides=10)
    g.rod((0, .370, .042), (0, .392, .042), .0085, "worn", sides=16)
    g.rod((0, .3916, .042), (0, .3924, .042), .0052, "dark", sides=16)
    g.box((0, .360, .064), (.003, .010, .014), "steel", .0008)
    g.box((0, -.020, .066), (.014, .016, .012), "steel", .0015)
    g.box((.0165, .070, .046), (.0060, .062, .0150), "dark", .001)  # port
    g.rod((.016, .125, .046), (.044, .125, .050), .0048, "worn", bevel=.001, sides=12)  # cocking handle
    g.box((0, .128, .020), (.034, .056, .030), "steel", .003)  # magazine well
    g.plate([(.150, .012), (.106, .012), (.102, -.090), (.112, -.182), (.150, -.176), (.146, -.090)], .0225, "black", .0025)
    for z in (-.05, -.10, -.15):
        for x in (-.0116, .0116):
            g.box((x, .127, z), (.0010, .028, .004), "dark", 0)
    g.plate([(-.070, .026), (.104, .026), (.100, .008), (.040, .004), (-.040, .004), (-.070, .014)], .0240, "steel", .002)
    g.plate([(.018, .006), (.006, -.040), (-.006, -.092), (-.044, -.086), (-.034, -.038), (-.030, .006)], .0300, "wood", .006)  # grip
    trigger(g, .036, .005, .032)
    g.bent([(.013, -.088, .036), (.013, -.300, .030), (.010, -.318, .020), (.010, -.324, -.070), (-.010, -.324, -.070), (-.010, -.318, .020), (-.013, -.300, .030), (-.013, -.088, .036)], .0042, "steel", 10)  # wire stock
    g.save("smg")


def shotgun():
    g = Model()
    g.plate([(-.050, .060), (.150, .060), (.156, .052), (.156, .006), (.060, .002), (-.030, .006), (-.058, .030)], .0350, "steel", .004)  # receiver
    g.box((.0165, .080, .040), (.0060, .070, .0200), "dark", .001)
    g.rod((0, .150, .046), (0, .640, .046), .0125, "steel", sides=24)  # barrel
    g.rod((0, .6395, .046), (0, .6404, .046), .0098, "dark", sides=20)
    g.rod((0, .150, .018), (0, .560, .018), .0128, "steel", sides=24)  # magazine tube
    g.rod((0, .558, .018), (0, .582, .018), .0140, "worn", bevel=.002, sides=24)
    g.box((0, .560, .033), (.012, .012, .020), "steel", .001)
    g.rod((0, .628, .0585), (0, .628, .0640), .0028, "brass", sides=10)
    g.rod((0, .250, .018), (0, .430, .018), .0225, "wood", bevel=.005, sides=20)  # pump
    for i in range(9):
        g.rod((0, .268 + i * .018, .018), (0, .272 + i * .018, .018), .0231, "dark", sides=20)
    g.plate([(-.046, .054), (-.100, .034), (-.200, .022), (-.400, .024), (-.404, -.096), (-.250, -.060), (-.150, -.044), (-.095, -.052), (-.060, -.034), (-.030, .008)], .0360, "wood", .010)  # stock with a grip
    g.box((0, -.409, -.036), (.0340, .012, .118), "black", .003)
    trigger(g, .034, .004, .034)
    g.save("shotgun")


for name in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["pistol", "smg", "shotgun"]):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    globals()[name]()
