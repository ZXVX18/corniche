"""raw/car (Khronos Car Concept, CC-BY 4.0) -> game/assets/cars/hero.glb, logos removed.

Output objects: Body, DoorL, DoorR (origin at the hinge), Wheel (axle along X, origin at the hub).
Empties mark the four hubs. Materials are named slots; the game assigns the real ones.
"""
import bpy, json
import numpy as np
from pathlib import Path
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "game/assets/cars"
SLOTS = {"Brake": "brake", "Brakelight": "taillight", "Dashboard": "dash", "Disc": "disc", "Floormat": "interior",
         "Glass": "glass", "Hardware": "metal", "Headlight": "headlight", "Interior 1": "interior",
         "Interior 2": "interior", "Interior 3 Carmine": "leather", "Material_2": "trim", "Mechanical": "mech",
         "Mirror": "mirror", "Paint 1 Carmine": "paint", "Paint 2 Carmine": "paint_dark", "Panel Sides": "interior",
         "Rim1": "rim", "Rim2": "rim_bright", "Signallight": "signal", "Tireside": "tyre", "Tiretread": "tread"}

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=str(ROOT / "raw/car/CarConcept.gltf"))
D = bpy.data.objects
for n in ("InteriorSteeringEmblem", "License Plate"):  # carry the logo
    D.remove(D[n], do_unlink=True)


def tree(o):
    return [x for c in [o, *o.children_recursive] for x in [c] if x.type == "MESH"]


wheels = {n: tree(D[n]) for n in ("WheelFrontL", "WheelFrontR", "WheelRearL", "WheelRearR")}
doors = {"DoorL": (D["BodyDoorLColor1"], tree(D["BodyDoorLColor1"])), "DoorR": (D["BodyDoorRColor1"], tree(D["BodyDoorRColor1"]))}
taken = {o for v in wheels.values() for o in v} | {o for _, v in doors.values() for o in v}
body = [o for o in D if o.type == "MESH" and o not in taken]
hinges = {k: o.matrix_world.translation.copy() for k, (o, _) in doors.items()}

slot_mats = {}
for m in list(bpy.data.materials):
    slot = SLOTS.get(m.name)
    if slot:
        slot_mats.setdefault(slot, bpy.data.materials.new("car_" + slot))
for o in D:
    if o.type == "MESH":
        o.data = o.data.copy()
        for s in o.material_slots:
            m = s.material
            s.link = "DATA"  # some parts carry their paint on the object, which joining would drop
            if m:
                s.material = slot_mats[SLOTS[m.name]] if m.name in SLOTS else m


def join(objs, name, origin, align=Matrix()):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        w = o.matrix_world.copy()
        o.parent = None
        o.data.transform(align @ Matrix.Translation(-origin) @ w)
        o.matrix_world = Matrix()
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    j = bpy.context.object
    j.name = j.data.name = name
    j.location = origin
    return j


def hub(objs):
    """Hub centre and axle direction, from the tyre's own vertices."""
    tyre = next(o for o in objs if any(s.material.name == "car_tread" for s in o.material_slots))
    p = np.array([tyre.matrix_world @ v.co for v in tyre.data.vertices])
    c = (p.min(0) + p.max(0)) / 2
    axis = np.linalg.eigh(np.cov((p - p.mean(0)).T))[1][:, 0]
    along = (p - p.mean(0)) @ axis
    c = p.mean(0) + axis * (along.max() + along.min()) / 2
    r = np.linalg.norm((p - c) - np.outer((p - c) @ axis, axis), axis=1).max()
    return Vector(c), Vector(axis if axis[0] > 0 else -axis), float(r), float(along.max() - along.min())


hubs = {n: hub(o) for n, o in wheels.items()}
for n, (c, a, r, w) in hubs.items():
    print("HUB", n, [round(x, 3) for x in c], "axle", [round(x, 3) for x in a], "radius", round(r, 3), "width", round(w, 3))
src = "WheelRearL"
c, a, radius, width = hubs[src]
wheel = join(wheels.pop(src), "Wheel", c, a.rotation_difference(Vector((1, 0, 0))).to_matrix().to_4x4())
wheel.location = (0, 0, 0)
for objs in wheels.values():
    for o in objs:
        D.remove(o, do_unlink=True)
for name, (_, objs) in doors.items():
    join(objs, name, hinges[name])
join(body, "Body", Vector())
for o in [o for o in D if o.type != "MESH"]:
    D.remove(o, do_unlink=True)
for o in D:
    o.data.gltf2_variant_mesh_data.clear()  # the source file's paint variants would override our slots
    o.data.gltf2_variant_default_materials.clear()
    for uv in list(o.data.uv_layers)[1:]:
        o.data.uv_layers.remove(uv)
    print("PART", o.name, "tris", sum(len(p.vertices) - 2 for p in o.data.polygons), [s.material.name for s in o.material_slots])
bpy.ops.export_scene.gltf(filepath=str(OUT / "hero.glb"), export_format="GLB", export_animations=False)
front = [(hubs["WheelFrontL"][0].x - hubs["WheelFrontR"][0].x) / 2, (hubs["WheelFrontL"][0].y + hubs["WheelFrontR"][0].y) / 2]
rear = [(hubs["WheelRearL"][0].x - hubs["WheelRearR"][0].x) / 2, (hubs["WheelRearL"][0].y + hubs["WheelRearR"][0].y) / 2]
(OUT / "hero.json").write_text(json.dumps({"hip": [.40, .27, -.12], "wheel": [.40, .63, .31], "floor": .13, "radius": round(radius, 3), "width": round(width, 3), "hub_y": round(sum(h[0].z for h in hubs.values()) / 4, 3),
    "front": {"x": round(front[0], 3), "z": round(-front[1], 3)}, "rear": {"x": round(rear[0], 3), "z": round(-rear[1], 3)}}))
