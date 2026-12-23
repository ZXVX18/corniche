#!/usr/bin/env python3
"""Fetch the free assets in CREDITS.md into raw/, checking every file's published hash.

python3 tools/fetch_assets.py --list            show files and sizes, download nothing
python3 tools/fetch_assets.py previews people   download only those groups (default: all)
"""
import hashlib, json, sys, urllib.parse, urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

RAW = Path(__file__).resolve().parent.parent / "raw"
UA = {"User-Agent": "asset-fetch/1.0"}

# Chosen from the library's own preview pictures. First entry is the player.
PEOPLE = ["Male_Adult_20", "Male_Adult_08", "Male_Adult_12", "Male_Adult_14",
          "Female_Adult_05", "Female_Adult_15", "Police_Male_05"]
CLIPS = """m_idle_neutral_01 m_idle_look_around_01 m_walk_neutral m_walk_cool_01 m_walk_stroll_01 m_run_neutral
m_run_fast_01 m_run_stop m_sit_chair_idle_neutral_01 m_cell_phone_talk_01 m_gestic_talk_neutral_01
m_gestic_talk_angry_01 m_gestic_listen_neutral_01 m_idle_waiting_01 m_wave_01 m_crouch_idle
f_idle_neutral_01 f_walk_neutral f_walk_stroll_01 f_walk_cool_01 f_run_neutral f_run_fast_01
f_gestic_talk_neutral_01 f_gestic_listen_neutral_01""".split()
TEXTURES = """worn_asphalt asphalt_02 concrete_pavers_02 square_concrete_pavers diamond_concrete_pavers
patterned_paving_02 seaworn_sandstone_brick white_sandstone_bricks_03 white_stucco yellow_plaster
painted_plaster_wall worn_plaster_wall wood_shutter painted_metal_shutter concrete_wall_008
concrete_floor_worn_001 coast_sand_01 palm_bark""".split()
PROPS = """street_lamp_01 street_lamp_02 exterior_aircon_unit rollershutter_door outdoor_table_chair_set_01
plastic_monobloc_chair_01 metal_trash_can trashbag water_manhole_cover modular_electricity_poles
utility_box_01 power_box_01 planter_box_01 potted_plant_01 covered_car CoffeeCart_01 plastic_crate_01
cardboard_box_01 painted_wooden_bench""".split()
SKIES = ["qwantani_sunset_puresky", "qwantani_dusk_2_puresky", "qwantani_night_puresky"]
FONTS = {"lalezar": "Lalezar-Regular.ttf", "cairo": "Cairo[slnt,wght].ttf", "rakkas": "Rakkas-Regular.ttf"}


def get_json(url):
    return json.load(urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60))


def github(repo, branch, keep):
    """keep(path) -> destination or None. Hash is git's own blob id."""
    tree = get_json(f"https://api.github.com/repos/{repo}/git/trees/{branch}?recursive=1")["tree"]
    for f in tree:
        dest = f["type"] == "blob" and keep(f["path"])
        if dest:
            url = f"https://raw.githubusercontent.com/{repo}/{branch}/{urllib.parse.quote(f['path'])}"
            yield dest, url, f["size"], "git", f["sha"]


def rocketbox(group):
    clips = {f"{c}.max.fbx" for c in CLIPS}

    def keep(p):
        parts = p.split("/")
        name = parts[-1]
        if group == "clips" and p.startswith("Assets/Animations/") and name in clips:
            return f"clips/{name}"
        if not p.startswith("Assets/Avatars/") or len(parts) < 5:
            return None
        who = parts[3]
        if group == "previews" and name == f"{who}.png" and (parts[2] == "Adults" or who.startswith("Police_Male")):
            return f"previews/{name}"
        skip = ("specular", "wrinkle", "shotgun", "machinegun", "opacity_normal")
        if group == "people" and who in PEOPLE and not any(s in name for s in skip) \
                and (name == f"{who}.fbx" or name.endswith(".tga")):
            return f"people/{who}/{name}"
    return github("microsoft/Microsoft-Rocketbox", "master", keep)


def car():
    base = "Models/CarConcept/glTF/"
    return github("KhronosGroup/glTF-Sample-Assets", "main",
                  lambda p: "car/" + p[len(base):] if p.startswith(base) else None)


def fonts():
    want = {f"ofl/{d}/{f}": f"fonts/{f}" for d, f in FONTS.items()}
    want |= {f"ofl/{d}/OFL.txt": f"fonts/{d}-OFL.txt" for d in FONTS}
    for path, dest in want.items():  # the full google/fonts tree is too big to list, so ask per folder
        f = next(x for x in get_json("https://api.github.com/repos/google/fonts/contents/" + path.rsplit("/", 1)[0])
                 if x["path"] == path)
        yield dest, f["download_url"], f["size"], "git", f["sha"]


def polyhaven(group):
    names = {"textures": TEXTURES, "props": PROPS, "skies": SKIES}[group]
    with ThreadPoolExecutor(8) as ex:
        for name, d in zip(names, ex.map(lambda n: get_json(f"https://api.polyhaven.com/files/{n}"), names)):
            if group == "skies":
                files = {f"{name}.hdr": d["hdri"]["4k"]["hdr"]}
            elif group == "textures":
                files = {f"{name}/{m}.jpg": d[m]["2k"]["jpg"] for m in ("Diffuse", "nor_gl", "arm")}
            else:
                g = d["gltf"]["1k"]["gltf"]
                files = {f"{name}/{name}.gltf": g, **{f"{name}/{p}": f for p, f in g["include"].items()}}
            for p, f in files.items():
                yield f"{group}/{p}", f["url"], f["size"], "md5", f["md5"]


GROUPS = {"previews": lambda: rocketbox("previews"), "people": lambda: rocketbox("people"),
          "clips": lambda: rocketbox("clips"), "car": car, "fonts": fonts,
          "textures": lambda: polyhaven("textures"), "props": lambda: polyhaven("props"),
          "skies": lambda: polyhaven("skies")}


def digest(data, kind):
    if kind == "md5":
        return hashlib.md5(data).hexdigest()
    return hashlib.sha1(b"blob %d\0" % len(data) + data).hexdigest()


def fetch(job):
    dest, url, _, kind, want = job
    path = (RAW / dest).resolve()
    if not path.is_relative_to(RAW.resolve()):
        raise ValueError(f"unsafe path {dest}")
    if path.exists() and digest(path.read_bytes(), kind) == want:
        return
    data = urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=180).read()
    if digest(data, kind) != want:
        raise ValueError(f"hash mismatch: {dest}")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(data)


if __name__ == "__main__":
    args = sys.argv[1:]
    groups = [a for a in args if a in GROUPS] or list(GROUPS)
    total = 0
    for g in groups:
        jobs = list(GROUPS[g]())
        size = sum(j[2] for j in jobs)
        total += size
        print(f"{g:9s} {len(jobs):4d} files {size / 1e6:7.1f} MB", flush=True)
        if "--list" in args:
            continue
        with ThreadPoolExecutor(8) as ex:
            list(ex.map(fetch, jobs))
    print(f"total {total / 1e6:.0f} MB")
