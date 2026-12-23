#!/usr/bin/env python3
"""Copy raw/ textures, skies, fonts and props into game/assets with the right Godot import settings."""
import shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW, OUT = ROOT / "raw", ROOT / "game/assets"
IMPORT = """[remap]

importer="texture"
type="CompressedTexture2D"

[params]

compress/mode={mode}
compress/high_quality={hq}
compress/normal_map={normal}
mipmaps/generate=true
"""


def texture(src, dst, normal=False, mode=2, hq=False):
    dst.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(src, dst)
    imp = dst.with_name(dst.name + ".import")
    if not imp.exists():
        imp.write_text(IMPORT.format(mode=mode, normal=1 if normal else 2, hq=str(hq).lower()))


for d in (RAW / "textures").iterdir():
    if d.is_dir():
        for src, suffix in (("Diffuse", "d"), ("nor_gl", "n"), ("arm", "arm")):
            texture(d / f"{src}.jpg", OUT / "tex" / f"{d.name}_{suffix}.jpg", normal=suffix == "n")
for f in (RAW / "skies").glob("*.hdr"):
    texture(f, OUT / "sky" / f.name.replace("qwantani_", "").replace("_puresky", ""), mode=3)  # uncompressed: HDR compression takes minutes
for f in (RAW / "fonts").iterdir():
    (OUT / "fonts").mkdir(parents=True, exist_ok=True)
    shutil.copyfile(f, OUT / "fonts" / f.name.replace("[slnt,wght]", ""))
for d in (RAW / "props").iterdir():
    if d.is_dir():
        shutil.copytree(d, OUT / "props" / d.name, dirs_exist_ok=True)
        for t in (OUT / "props" / d.name).rglob("*.jpg"):
            imp = t.with_name(t.name + ".import")
            if not imp.exists():
                imp.write_text(IMPORT.format(mode=2, normal=1 if "_nor_" in t.name else 2, hq="false"))
print("assets ready:", sum(1 for f in OUT.rglob("*") if f.is_file()), "files")
