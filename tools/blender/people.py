"""Rocketbox FBX -> game/assets/people/*.glb. Run: blender -b -P tools/blender/people.py [-- Name ...]

Each character gets metre-scale bones plus a real root bone, "Bip01" (the FBX keeps that motion on the object).
Clips are copied bone by bone as absolute local rotations, because clip and character rest poses differ.
Two files carry the shared animations: anims_m.glb and anims_f.glb, with ground speeds in speeds.json.
"""
import bpy, json, subprocess, sys, tempfile
from pathlib import Path
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[2]
RAW, OUT = ROOT / "raw", ROOT / "game/assets/people"
HERO = "Male_Adult_20"
TMP = Path(tempfile.mkdtemp())
BODY_BONES = ("Pelvis", "Spine", "Neck", "Head", "Clavicle", "UpperArm", "Forearm", "Hand", "Finger", "Thigh", "Calf",
              "Foot", "Toe", "MJaw", "EyeBlinkTop")  # the rest of the face stays at rest


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.wm.fbx_import(filepath=str(path))
    new = [o for o in bpy.data.objects if o not in before]
    return new, next(o for o in new if o.type == "ARMATURE")


def select(*objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[-1]


def character(name):
    """Import, add the root bone, bake the centimetre scale away. Returns (armature, mesh)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    new, arm = load(RAW / "people" / name / f"{name}.fbx")
    mesh = next(o for o in new if o.type == "MESH")
    for o in [o for o in new if o.type == "EMPTY"]:
        bpy.data.objects.remove(o, do_unlink=True)
    for o in (arm, mesh):
        o.animation_data_clear()
    select(arm)
    bpy.ops.object.mode_set(mode="EDIT")
    eb = arm.data.edit_bones
    root = eb.new("Bip01")
    root.head, root.tail = (0, 0, 0), (0, 10, 0)  # centimetres; identity orientation
    for b in eb:
        if b.parent is None and b is not root:
            b.parent = root
    bpy.ops.object.mode_set(mode="OBJECT")
    select(mesh)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    select(arm, mesh)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mesh.parent = arm
    mesh.name, arm.name = "Body", "Rig"
    return arm, mesh


def materials(name, mesh, size):
    folder = RAW / "people" / name
    for m in mesh.data.materials:
        part = m.name.split("_", 1)[1]
        m.name, m.use_nodes = part, True
        nt = m.node_tree
        nt.nodes.clear()
        out = nt.nodes.new("ShaderNodeOutputMaterial")
        bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
        nt.links.new(bsdf.outputs[0], out.inputs[0])
        bsdf.inputs["Roughness"].default_value = 0.62 if part == "head" else 0.85
        for kind in ("color", "normal"):
            f = next(iter(folder.glob(f"*_{part}_{kind}.tga")), None)
            if not f:
                continue
            img = bpy.data.images.load(str(f))
            img.scale(size, size)
            if part != "opacity":
                img.filepath_raw = str(TMP / f"{name}_{part}_{kind}.jpg")
                img.file_format = "JPEG"
                img.save(quality=95)
                std = img.filepath_raw.replace(".jpg", "_std.jpg")  # Godot cannot read the JPEG flavour Blender writes
                subprocess.run(["ffmpeg", "-nostdin", "-y", "-loglevel", "error", "-i", img.filepath_raw, "-q:v", "2", "-pix_fmt", "yuvj420p", std], check=True)
                img = bpy.data.images.load(std)
            tex = nt.nodes.new("ShaderNodeTexImage")
            tex.image = img
            img.name = f"{name}_{part}_{kind}"
            if kind == "color":
                nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
                if part == "opacity":
                    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
            else:
                img.colorspace_settings.name = "Non-Color"
                nm = nt.nodes.new("ShaderNodeNormalMap")
                nt.links.new(tex.outputs["Color"], nm.inputs["Color"])
                nt.links.new(nm.outputs[0], bsdf.inputs["Normal"])


def export(path, **kw):
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_yup=True,
                              export_image_format="AUTO", export_apply=False, **kw)


def add_clip(arm, clip):
    """Copy one clip onto arm as a new action. Returns ground speed in m/s."""
    scene = bpy.context.scene
    new, src = load(RAW / "clips" / f"{clip}.max.fbx")
    first, last = (int(round(x)) for x in src.animation_data.action.frame_range)
    scene.frame_set(first)
    leg = lambda a: sum((a.matrix_world.to_3x3() @ (a.data.bones[p].head_local - a.data.bones[q].head_local)).length
                        for p, q in (("Bip01 L Thigh", "Bip01 L Calf"), ("Bip01 L Calf", "Bip01 L Foot")))
    k = leg(arm) / leg(src)  # hips ride as high as the legs are long, whatever the pose
    act = bpy.data.actions.new(clip)
    arm.animation_data_create().action = act
    root = arm.pose.bones["Bip01"]
    common = [b for b in arm.pose.bones if b.name != "Bip01" and b.name in src.pose.bones
              and not b.name.endswith("Nub") and any(k in b.name for k in BODY_BONES)]
    for pb in arm.pose.bones:
        pb.rotation_mode = "QUATERNION"
    start = src.matrix_world.translation.copy()
    frames = last - first
    scene.frame_set(last)
    end = src.matrix_world.translation.copy()
    drift = Vector((end.x - start.x, end.y - start.y, 0)) / max(frames, 1)
    moving = drift.length * 30 > 0.3
    prev = {}
    for i in range(frames + 1):
        scene.frame_set(first + i)
        w = src.matrix_world
        loc = w.translation.copy()
        if moving:
            loc -= drift * i  # keep the sway, drop the travel: the game moves the body
        loc = Vector(((loc.x - start.x) * k, (loc.y - start.y) * k, loc.z * k))
        rest = arm.data.bones["Bip01"].matrix_local
        basis = rest.inverted() @ (Matrix.Translation(loc) @ w.to_quaternion().to_matrix().to_4x4())
        poses = {root: basis}
        for pb in common:
            s = src.pose.bones[pb.name]
            local = (s.parent.matrix.inverted() @ s.matrix) if s.parent else s.matrix
            b = arm.data.bones[pb.name]
            rl = b.parent.matrix_local.inverted() @ b.matrix_local
            poses[pb] = rl.to_quaternion().to_matrix().to_4x4().inverted() @ local.to_quaternion().to_matrix().to_4x4()
        for pb, m in poses.items():
            q = m.to_quaternion()
            if pb.name in prev and prev[pb.name].dot(q) < 0:
                q.negate()
            prev[pb.name] = q
            pb.rotation_quaternion = q
            pb.keyframe_insert("rotation_quaternion", frame=i)
        root.location = basis.translation
        root.keyframe_insert("location", frame=i)
    act.use_fake_user = True
    used = src.animation_data.action
    for o in new:
        bpy.data.objects.remove(o, do_unlink=True)
    for a in [a for a in bpy.data.actions if a == used or a.name.startswith("Take")]:
        bpy.data.actions.remove(a)
    return round(drift.length * 30, 3) if moving else 0.0


if __name__ == "__main__":
    want = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    OUT.mkdir(parents=True, exist_ok=True)
    for folder in sorted((RAW / "people").iterdir()):
        if (want and folder.name not in want) or not folder.is_dir():
            continue
        arm, mesh = character(folder.name)
        materials(folder.name, mesh, 2048 if folder.name == HERO else 1024)
        export(OUT / f"{folder.name.lower()}.glb", export_animations=False)
        print("CHARACTER", folder.name, "height", round(mesh.dimensions.z, 2), "tris", len(mesh.data.polygons))
    speeds = {}
    for sex, base in (("m", HERO), ("f", "Female_Adult_05")):
        if want and f"anims_{sex}" not in want:
            continue
        arm, mesh = character(base)
        bpy.context.scene.render.fps = 30
        for f in sorted((RAW / "clips").glob(f"{sex}_*.fbx")):
            clip = f.name.replace(".max.fbx", "")
            speeds[clip] = add_clip(arm, clip)
            print("CLIP", clip, speeds[clip])
        bpy.data.objects.remove(mesh, do_unlink=True)
        arm.animation_data.action = None
        select(arm)
        export(OUT / f"anims_{sex}.glb", export_animations=True, export_animation_mode="ACTIONS",
               export_force_sampling=False, export_optimize_animation_size=True, export_skins=True)
        (OUT / f"speeds_{sex}.json").write_text(json.dumps({k: v for k, v in speeds.items() if k[0] == sex}, indent=1))
