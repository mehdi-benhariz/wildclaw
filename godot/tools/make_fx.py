"""Draws the effect textures that are not photographs: runes, cracks, scorch, frost, glow, streak, noise.
Run from anywhere: python3 godot/tools/make_fx.py   (needs Pillow and numpy)"""
import math, os, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../assets/tex')
N = 512
rng = np.random.default_rng(7); random.seed(7)
y, x = np.mgrid[0:N, 0:N]; u = (x + .5) / N * 2 - 1; v = (y + .5) / N * 2 - 1; r = np.hypot(u, v); th = np.arctan2(v, u)

def fbm(cells=4, octaves=5):
    """Tileable value noise, 0..1."""
    out = np.zeros((N, N)); amp = 1.0; total = 0
    for o in range(octaves):
        c = cells * 2 ** o; g = rng.random((c, c)); px = x / N * c; py = y / N * c
        i = px.astype(int); j = py.astype(int); fx = px - i; fy = py - j; fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy)
        s = lambda a, b: g[b % c, a % c]
        out += amp * ((s(i, j) * (1 - fx) + s(i + 1, j) * fx) * (1 - fy) + (s(i, j + 1) * (1 - fx) + s(i + 1, j + 1) * fx) * fy)
        total += amp; amp *= .5
    out /= total
    return (out - out.min()) / (out.max() - out.min())

def save(name, rgb, a):
    im = np.zeros((N, N, 4)); im[..., :3] = rgb; im[..., 3] = a
    Image.fromarray((np.clip(im, 0, 1) * 255).astype('uint8')).save(f'{OUT}/{name}.png')

step = lambda a, b, t: np.clip((t - a) / (b - a), 0, 1) ** 2 * (3 - 2 * np.clip((t - a) / (b - a), 0, 1))
n1, n2 = fbm(4), fbm(8)
save('fx_noise', np.stack([n1, n2, fbm(16, 3)], -1), 1)
save('fx_glow', 1, np.clip(1 - r, 0, 1) ** 2.4)
save('fx_streak', 1, np.clip(1 - np.hypot(u / .16, v), 0, 1) ** 1.2)
# Scorch: black heart, ragged edge. Frost: pale, with needle shapes at the rim.
edge = 1 - step(.35, .95, r + (n1 - .5) * .7)
save('fx_scorch', np.stack([.05 + .08 * n2, .04 + .06 * n2, .035 + .05 * n2], -1), edge * (.75 + .25 * n2))
needle = np.abs(np.sin(th * 13 + n1 * 5)) * .22 + np.abs(np.sin(th * 31)) * .08
frost = 1 - step(.5, .92, r + needle * .9 + (n2 - .5) * .25)
save('fx_frost', np.stack([.72 + .25 * n2, .88 + .12 * n2, np.ones_like(r)], -1), frost * (.55 + .45 * n2))

def crack_image():
    im = Image.new('L', (N, N), 0); d = ImageDraw.Draw(im)
    def walk(px, py, a, left, w):
        while left > 0:
            l = random.uniform(10, 24); a += random.uniform(-.45, .45); qx, qy = px + math.cos(a) * l, py + math.sin(a) * l
            d.line((px, py, qx, qy), fill=255, width=max(1, int(w))); px, py = qx, qy; left -= l; w *= .9
            if random.random() < .28 and w > 1.4: walk(px, py, a + random.choice((-1, 1)) * random.uniform(.5, 1.1), left * .55, w * .7)
    for i in range(11): walk(N / 2, N / 2, i * math.tau / 11 + random.uniform(-.2, .2), random.uniform(150, 235), 9)
    return np.asarray(im.filter(ImageFilter.GaussianBlur(.8))) / 255
cr = crack_image()
save('fx_crack', np.stack([.04 + 0 * cr] * 3, -1), np.clip(cr * .95 + .45 * np.clip(1 - r * 2.2, 0, 1), 0, 1) * step(1, .8, r))

def rune_image():
    S = N * 2; im = Image.new('L', (S, S), 0); d = ImageDraw.Draw(im); c = S / 2
    def ring(rad, w): d.ellipse((c - rad, c - rad, c + rad, c + rad), outline=255, width=w)
    pt = lambda a, rad: (c + math.cos(a) * rad, c + math.sin(a) * rad)
    for rad, w in ((495, 8), (470, 3), (385, 5), (250, 4), (232, 2), (90, 5)): ring(rad, w)
    for i in range(72): d.line((*pt(i * math.tau / 72, 470), *pt(i * math.tau / 72, 482 if i % 6 else 455)), fill=255, width=3)
    for k in range(2):
        p = [pt(k * math.pi / 3 + i * math.tau / 3 - math.pi / 2, 385) for i in range(3)]; d.line(p + [p[0]], fill=255, width=5)
    for i in range(6):
        q = pt(i * math.tau / 6 - math.pi / 2, 318); d.ellipse((q[0] - 34, q[1] - 34, q[0] + 34, q[1] + 34), outline=255, width=4)
    for i in range(24):
        # Made-up letters: a stem with two or three strokes, turned to face the middle.
        a = i * math.tau / 24; o = pt(a, 428); ux, uy = math.cos(a), math.sin(a); tx, ty = -uy, ux
        P = lambda s, t: (o[0] + tx * s + ux * t, o[1] + ty * s + uy * t)
        d.line((*P(0, -20), *P(0, 20)), fill=255, width=5)
        for _ in range(random.randint(2, 3)): s = random.choice((-1, 1)); t = random.choice((-20, -8, 4, 20)); d.line((*P(0, t), *P(s * 14, t + random.choice((-11, 0, 11)))), fill=255, width=5)
    return np.asarray(im.resize((N, N), Image.LANCZOS)) / 255
ru = rune_image(); soft = np.asarray(Image.fromarray((ru * 255).astype('uint8')).filter(ImageFilter.GaussianBlur(6))) / 255
save('fx_rune', 1, np.clip(ru + soft * .7, 0, 1))
print('ok')
