"""Build web-ready images from generated + catalog sources into public/assets.

Usage: python3 scripts/assets/build_images.py
Outputs WebP (with alpha where needed). Re-runnable; sources live in assets/ (not shipped).
"""
import json
import os
import numpy as np
from PIL import Image, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, 'assets')
OUT = os.path.join(ROOT, 'public', 'assets')
GEN = os.path.join(SRC, 'gen')
CAT = os.path.join(SRC, 'catalog')
report = {}


def out(rel):
    p = os.path.join(OUT, rel)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    return p


def save(im, rel, q=82, lossless=False):
    p = out(rel)
    im.save(p, 'WEBP', quality=q, method=6, lossless=lossless)
    report[rel] = os.path.getsize(p)


def tileable(im):
    """Cross-fade the image with its half-offset copy so edges wrap seamlessly."""
    a = np.asarray(im.convert('RGB')).astype(np.float32)
    h, w, _ = a.shape
    rolled = np.roll(np.roll(a, h // 2, 0), w // 2, 1)
    y = np.sin(np.linspace(0, np.pi, h))[:, None]
    x = np.sin(np.linspace(0, np.pi, w))[None, :]
    m = np.clip((y * x) * 1.6, 0, 1) ** 0.8
    r = a * m[..., None] + rolled * (1 - m[..., None])
    return Image.fromarray(np.clip(r, 0, 255).astype(np.uint8))


def bleed(im, passes=12):
    """Extend opaque colours into transparent texels so mip/linear filtering has no dark fringes."""
    im = im.convert('RGBA')
    a = np.asarray(im).astype(np.float32)
    rgb = a[..., :3].copy()
    alpha = a[..., 3] / 255.0
    known = alpha > 0.5
    for _ in range(passes):
        acc = np.zeros_like(rgb)
        cnt = np.zeros(alpha.shape, np.float32)
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            k = np.roll(np.roll(known, dy, 0), dx, 1)
            c = np.roll(np.roll(rgb, dy, 0), dx, 1)
            acc += c * k[..., None]
            cnt += k
        grow = (~known) & (cnt > 0)
        rgb[grow] = acc[grow] / cnt[grow][:, None]
        known = known | grow
    rgb[~known] = rgb[known].mean(0) if known.any() else 0
    res = np.dstack([rgb, a[..., 3]])
    return Image.fromarray(np.clip(res, 0, 255).astype(np.uint8), 'RGBA')


def trim(im, pad=6):
    bbox = im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()
    if not bbox:
        return im
    l, t, r, b = bbox
    return im.crop((max(0, l - pad), max(0, t - pad), min(im.width, r + pad), min(im.height, b + pad)))


def fit(im, w=None, h=None):
    if w and not h:
        h = round(im.height * w / im.width)
    if h and not w:
        w = round(im.width * h / im.height)
    return im.resize((w, h), Image.LANCZOS)


def additive(im):
    """Premultiply onto black for additive blending (RGB only)."""
    a = np.asarray(im.convert('RGBA')).astype(np.float32)
    rgb = a[..., :3] * (a[..., 3:4] / 255.0)
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), 'RGB')


# ── tiling surface textures ───────────────────────────────────────────────
for name in ['tex_hide_moss', 'tex_hide_ash', 'tex_hide_tide', 'tex_moss', 'tex_leather']:
    im = Image.open(os.path.join(GEN, name + '.png'))
    im = tileable(im).resize((1024, 1024), Image.LANCZOS)
    if name == 'tex_leather':
        # Neutral detail map: hue comes from material tints / vertex zones, so normalise the
        # luminance to a bright mid-grey with moderate contrast (the source is very dark brown).
        g = np.asarray(im.convert('L')).astype(np.float32) / 255.0
        g = (g - g.mean()) / max(1e-4, g.std()) * 0.13 + 0.72
        im = Image.fromarray((np.clip(g, 0, 1) * 255).astype(np.uint8), 'L').convert('RGB')
    # Moss is a noisy tiling overlay: a lower quality is invisible at game distance and saves ~200 KB of boot.
    save(im, f'tex/{name[4:]}.webp', q=64 if name == 'tex_moss' else 80)

catalog_tex = {
    'ground_forest': ('forrest_ground_01', 'forrest_ground_01_diff_1k.jpg', 'forrest_ground_01_nor_gl_1k.jpg'),
    'ground_grassrock': ('aerial_grass_rock', 'aerial_grass_rock_diff_1k.jpg', 'aerial_grass_rock_nor_gl_1k.jpg'),
    'ground_leaves': ('forest_leaves_02', 'forest_leaves_02_diffuse_1k.jpg', 'forest_leaves_02_nor_gl_1k.jpg'),
    'ground_rocks': ('aerial_rocks_04', 'aerial_rocks_04_diff_1k.jpg', 'aerial_rocks_04_nor_gl_1k.jpg'),
    'rock_moss': ('rock_moss_set_01', 'rock_moss_set_01_diff_1k.jpg', 'rock_moss_set_01_nor_gl_1k.jpg'),
    'rock_face1': ('rock_face_01', 'rock_face_01_diff_1k.jpg', 'rock_face_01_nor_gl_1k.jpg'),
    'rock_face2': ('rock_face_02', 'rock_face_02_diff_1k.jpg', 'rock_face_02_nor_gl_1k.jpg'),
    'bark': ('bark_brown_02', 'bark_brown_02_diff_1k.jpg', 'bark_brown_02_nor_gl_1k.jpg'),
    'stump': ('tree_stump_01', 'tree_stump_01_diff_1k.jpg', 'tree_stump_01_nor_gl_1k.jpg'),
    'log': ('dead_tree_trunk', 'dead_tree_trunk_diff_1k.jpg', 'dead_tree_trunk_nor_gl_1k.jpg'),
}
for key, (folder, diff, nor) in catalog_tex.items():
    d = Image.open(os.path.join(CAT, folder, diff)).convert('RGB')
    n = Image.open(os.path.join(CAT, folder, nor)).convert('RGB')
    # Ground layers use half resolution for the boot bundle; hi-res variants stream later.
    small = key.startswith('ground')
    save(d.resize((512, 512), Image.LANCZOS) if small else d, f'tex/{key}_d.webp', q=80)
    # Bark normals also ship at 512 (trunks rarely fill the screen; keeps the boot bundle under budget).
    save(n.resize((512, 512), Image.LANCZOS) if small or key == 'bark' else n, f'tex/{key}_n.webp', q=86)
    if small:
        save(d, f'tex/hi/{key}_d.webp', q=80)
        save(n, f'tex/hi/{key}_n.webp', q=86)

# ── foliage cards ─────────────────────────────────────────────────────────
for name, size in [('leaf_broad', 512), ('leaf_pine', 512), ('fern', 512), ('grass_clump', 512), ('flowers', 512)]:
    im = Image.open(os.path.join(GEN, name + '.png')).convert('RGBA')
    if name in ('grass_clump', 'flowers', 'fern'):
        # keep the rooted bottom edge: trim sides and top only
        bbox = im.getchannel('A').point(lambda v: 255 if v > 8 else 0).getbbox()
        if bbox:
            im = im.crop((bbox[0], bbox[1], bbox[2], im.height if name != 'fern' else bbox[3]))
    else:
        im = trim(im)
    im = bleed(im.resize((size, round(size * im.height / im.width)) if im.width >= im.height else (round(size * im.width / im.height), size), Image.LANCZOS))
    save(im, f'foliage/{name}.webp', q=84)

# ── particle sprites ─────────────────────────────────────────────────────
for name, size, add in [('fx_smoke', 256, False), ('fx_dirt', 256, False), ('fx_splash', 256, False), ('fx_flame', 256, True), ('fx_slash', 512, True)]:
    im = Image.open(os.path.join(GEN, name + '.png')).convert('RGBA')
    # square, centred
    im = trim(im, 20)
    s = max(im.width, im.height)
    canvas = Image.new('RGBA', (s, s), (0, 0, 0, 0))
    canvas.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
    canvas = canvas.resize((size, size), Image.LANCZOS)
    if add:
        save(additive(canvas), f'fx/{name[3:]}.webp', q=84)
    else:
        save(bleed(canvas, 6), f'fx/{name[3:]}.webp', q=84)

# ── HUD ───────────────────────────────────────────────────────────────────
hud = {
    'hud_player_frame': 1100, 'hud_boss_frame': 1500, 'hud_banner': 1100, 'hud_ring': 256, 'hud_stamp': 512, 'hud_minimap': 400,
    'icon_potion': 160, 'icon_herb': 160, 'icon_hook': 160, 'icon_claw': 256, 'icon_sword': 256,
}
geometry = {}
for name, w in hud.items():
    im = trim(Image.open(os.path.join(GEN, name + '.png')).convert('RGBA'), 2)
    im = fit(im, w=w) if im.width >= im.height else fit(im, h=w)
    save(im, f'ui/{name.replace("hud_", "")}.webp', q=86)
    geometry[name] = [im.width, im.height]
    # locate empty (near-black, opaque) bar channels for CSS fill alignment
    if name in ('hud_player_frame', 'hud_boss_frame'):
        a = np.asarray(im).astype(np.int32)
        dark = (a[..., 3] > 200) & (a[..., :3].max(-1) < 22)
        rows = np.where(dark.sum(1) > im.width * 0.25)[0]
        groups = []
        for r in rows:
            if groups and r - groups[-1][-1] <= 2:
                groups[-1].append(r)
            else:
                groups.append([r])
        bars = []
        for g in groups:
            band = dark[g[0]:g[-1] + 1]
            cols = np.where(band.mean(0) > 0.6)[0]
            bars.append({'top': g[0] / im.height, 'bottom': (g[-1] + 1) / im.height, 'left': cols.min() / im.width, 'right': (cols.max() + 1) / im.width})
        geometry[name + '_bars'] = bars

# loading background (boot-critical, keep small) + tiny blurred placeholder
bg = Image.open(os.path.join(GEN, 'loading_bg.png')).convert('RGB')
save(bg.resize((1920, 1080), Image.LANCZOS), 'ui/loading_bg.webp', q=74)
save(bg.resize((48, 27), Image.LANCZOS).filter(ImageFilter.GaussianBlur(1)), 'ui/loading_bg_tiny.webp', q=60)

# rune greatsword → vertical blade texture (pommel up)
sw = Image.open(os.path.join(GEN, 'icon_sword.png')).convert('RGBA')
sw = trim(sw.rotate(45, resample=Image.BICUBIC, expand=True), 4)
sw = bleed(sw.resize((round(1024 * sw.width / sw.height), 1024), Image.LANCZOS), 8)
save(sw, 'tex/greatsword.webp', q=88)
a = np.asarray(sw).astype(np.float32)
alpha = a[..., 3] > 128
widths = alpha.sum(1)
geometry['sword'] = {'size': [sw.width, sw.height], 'widths': [int(v) for v in widths[::16]]}
# emissive rune mask: saturated orange texels
r, g, b = a[..., 0], a[..., 1], a[..., 2]
mask = ((r > 150) & (r - b > 90) & (g > 70) & alpha).astype(np.float32)
glow = np.dstack([mask * 255, mask * 150, mask * 50]).astype(np.uint8)
save(Image.fromarray(glow, 'RGB').filter(ImageFilter.GaussianBlur(1.2)), 'tex/greatsword_glow.webp', q=84)

# ── share art ─────────────────────────────────────────────────────────────
og = Image.open(os.path.join(GEN, 'og_card.png')).convert('RGB')
og = og.resize((1200, 675), Image.LANCZOS).crop((0, 22, 1200, 652))
og.save(os.path.join(SRC, 'share', 'og.png'), optimize=True)
fav = Image.open(os.path.join(GEN, 'favicon.png')).convert('RGB')
# crop to the shield disc so it fills the icon
w, h = fav.size
c = fav.crop((int(w * 0.07), int(h * 0.07), int(w * 0.93), int(h * 0.93)))
c.resize((512, 512), Image.LANCZOS).save(os.path.join(SRC, 'share', 'favicon.png'), optimize=True)

with open(os.path.join(OUT, 'ui', 'geometry.json'), 'w') as f:
    json.dump(geometry, f, indent=1)
total = sum(report.values())
for k, v in sorted(report.items()):
    print(f'{v/1024:8.1f} KB  {k}')
print(f'TOTAL {total/1024/1024:.2f} MB')
print(json.dumps({k: v for k, v in geometry.items() if 'bars' in k or k == 'sword'}, indent=0)[:1500])
