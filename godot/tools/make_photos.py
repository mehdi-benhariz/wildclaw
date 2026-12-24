#!/usr/bin/env python3
"""Turns the downloaded CC0 photos, fire films and weapon scans into game assets.
Run: python3 tools/make_photos.py DOWNLOADS   (see README, "Pictures and models")
DOWNLOADS holds models/<id>/ (Poly Haven, 1k glTF), <id>/ (ambientCG, 1K JPG) and u_<name>-flipbooks/ (Unity Labs).
Writes assets/tex/{weapon_*,fx_*}.webp with their import settings, and tools/weapons/*.{gltf,bin}."""
import json, pathlib, re, shutil, sys
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

src = pathlib.Path(sys.argv[1]); root = pathlib.Path(__file__).resolve().parent.parent
tex = root / "assets/tex"; shapes = root / "tools/weapons"; shapes.mkdir(exist_ok=True)
params = (tex / "hide_moss.webp.import").read_text().split("[params]")[1]

pool = ThreadPoolExecutor(4); jobs = []
def save(*a, **k): jobs.append(pool.submit(_save, *a, **k))

def _save(im, name, size, normal=False, quality=90):
    if im.size != size: im = im.resize(size, Image.LANCZOS)
    im.save(tex / name, quality=quality, method=4, exact=True)
    p = params
    if normal: p = p.replace("compress/normal_map=2", "compress/normal_map=1")
    imp = tex / (name + ".import")
    if not imp.exists(): imp.write_text('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/tex/%s"\n\n[params]%s' % (name, p))
    print(name, im.size, im.mode)

def orm(arm, metal):
    r, g, b = arm.convert("RGB").split()
    return Image.merge("RGB", (r, g, b.point(lambda v: int(v * metal))))

# ── weapons: colour, normals, and occlusion/roughness/metal in one ──
for short, mid, pre in [("saber", "wooden_handle_saber", None), ("dagger", "ornate_medieval_dagger", None), ("hammer", "ornate_war_hammer", None), ("estoc", "antique_estoc", None),
                        ("shield", "kite_shield", "kite_shield_body"), ("trim", "kite_shield", "kite_shield_clamps_trim")]:
    d = src / "models" / mid / "textures"; pre = pre or mid
    save(Image.open(d / f"{pre}_diff_1k.jpg").convert("RGB"), f"weapon_{short}_d.webp", (1024, 1024))
    save(Image.open(d / f"{pre}_nor_gl_1k.jpg").convert("RGB"), f"weapon_{short}_n.webp", (512, 512), True)
    # Fully metal parts go black where there is little to reflect, so they are eased off.
    save(orm(Image.open(d / f"{pre}_arm_1k.jpg"), 0.6), f"weapon_{short}_orm.webp", (512, 512))
    g = json.loads((src / "models" / mid / f"{mid}.gltf").read_text())
    for k in ("images", "textures", "samplers"): g.pop(k, None)
    g["materials"] = [{"name": m.get("name", "m")} for m in g["materials"]]
    b = src / "models" / mid / g["buffers"][0]["uri"]; assert re.fullmatch(r"[\w.]+", g["buffers"][0]["uri"])
    shutil.copy(b, shapes / b.name); (shapes / f"{mid}.gltf").write_text(json.dumps(g))
for short, mid, metal in [("steel", "Metal032", 0.6), ("wood", "Wood049", 0.0)]:
    d = src / mid; save(Image.open(d / f"{mid}_1K-JPG_Color.jpg").convert("RGB"), f"weapon_{short}_d.webp", (512, 512))
    save(Image.open(d / f"{mid}_1K-JPG_NormalGL.jpg").convert("RGB"), f"weapon_{short}_n.webp", (512, 512), True)
    rough = Image.open(d / f"{mid}_1K-JPG_Roughness.jpg").convert("L")
    save(Image.merge("RGB", (Image.new("L", rough.size, 255), rough, Image.new("L", rough.size, int(255 * metal)))), f"weapon_{short}_orm.webp", (256, 256))

# ── ice and lava photos ──
d = src / "Ice004"; save(Image.open(d / "Ice004_1K-JPG_Color.jpg").convert("RGB"), "fx_ice_d.webp", (1024, 1024)); save(Image.open(d / "Ice004_1K-JPG_NormalGL.jpg").convert("RGB"), "fx_ice_n.webp", (512, 512), True)
d = src / "Lava004"; r, g, b = Image.open(d / "Lava004_1K-JPG_Color.jpg").convert("RGB").split()
heat = Image.open(d / "Lava004_1K-JPG_Emission.jpg").convert("L")
save(Image.merge("RGBA", (r, g, b, heat)), "fx_lava.webp", (512, 512))

# ── filmed fire ──
for name, file in [("fx_fire", "u_SmallFlame01-flipbooks/SmallFlame01_16x4.tga"), ("fx_blast", "u_Explosion01-flipbooks/Explosion01_5x5.tga")]:
    im = Image.open(src / file); save(im.convert("RGBA"), name + ".webp", im.size, quality=92)
for j in jobs: j.result()
