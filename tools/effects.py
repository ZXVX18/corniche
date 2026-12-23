"""Makes the small pictures for shots, blood, smoke and fire (game/assets/fx). Everything is noise and circles, nothing is downloaded.
Run: /Applications/Blender.app/Contents/Resources/5.3/python/bin/python3.13 tools/effects.py   (any Python with numpy, plus ffmpeg)"""
import pathlib, subprocess
import numpy as np

OUT = pathlib.Path(__file__).resolve().parent.parent / "game/assets/fx"
OUT.mkdir(exist_ok=True)
rng = np.random.default_rng(5)


def save(name, rgb, alpha):
    """rgb: a colour, or one per pixel, 0 to 1."""
    n = alpha.shape[0]
    px = np.zeros((n, alpha.shape[1], 4))
    px[..., :3] = rgb
    px[..., 3] = alpha
    data = (np.clip(px, 0, 1) * 255 + .5).astype(np.uint8).tobytes()
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "rgba", "-s", f"{alpha.shape[1]}x{n}", "-i", "-", str(OUT / name)], input=data, check=True)
    print(name, n)


def cloud(n, rough=1.7, coarse=2):
    """Soft noise from 0 to 1. rough: larger is smoother."""
    f = np.hypot(*np.meshgrid(np.fft.fftfreq(n) * n, np.fft.fftfreq(n) * n))
    x = np.fft.ifft2(np.fft.fft2(rng.standard_normal((n, n))) / np.maximum(f, coarse) ** rough).real
    return np.clip((x - x.mean()) / x.std() * .22 + .5, 0, 1)


def grid(n):
    a = (np.arange(n) + .5) / n * 2 - 1
    x, y = np.meshgrid(a, a)
    return x, y, np.hypot(x, y)


def step(lo, hi, x):
    t = np.clip((x - lo) / (hi - lo), 0, 1)
    return t * t * (3 - 2 * t)


# ---------- holes: a dark middle, a broken rim, and flakes around it
x, y, r = grid(128)
edge = r + (cloud(128, 1.1, 4) - .5) * .5
rim = step(.34, .24, edge) - step(.20, .12, edge)
deep = step(.17, .07, r + (cloud(128, 1.2, 5) - .5) * .12)
save("hole_stone.png", np.stack([(.04 + .72 * rim + .5 * step(.5, .3, edge) * (1 - rim)) * (1 - .93 * deep)] * 3, -1) * [1, .96, .9], np.clip(step(.62, .30, edge) * .85 + step(.2, .1, edge), 0, 1))
edge = r + (cloud(128, 1.4, 5) - .5) * .28
rim = step(.40, .35, edge) - step(.30, .26, edge)
save("hole_metal.png", np.stack([.012 + .42 * rim] * 3, -1), step(.44, .38, edge))

# ---------- blood: one big blot, and drops flung outwards from it
for i in range(1, 4):
    n = 256
    x, y, r = grid(n)
    thick = .34 - r + (cloud(n, 1.5, 3) - .5) * .5
    for _ in range(46):
        a, d = rng.uniform(0, 2 * np.pi), rng.uniform(.22, .92)
        size = rng.uniform(.012, .07) * (1.15 - d)
        u, v = (x - np.cos(a) * d) * np.cos(a) + (y - np.sin(a) * d) * np.sin(a), -(x - np.cos(a) * d) * np.sin(a) + (y - np.sin(a) * d) * np.cos(a)
        thick = np.maximum(thick, size - np.hypot(u / rng.uniform(1.2, 3.2), v))
    deep = step(0, .14, thick)
    save(f"blood_{i}.png", np.stack([.30 - .17 * deep, .012 - .006 * deep, .008 + 0 * deep], -1), step(0, .02, thick) * .94)
n = 512
x, y, r = grid(n)
thick = .60 - r + (cloud(n, 2.0, 2) - .5) * .55
deep = step(0, .25, thick)
save("pool.png", np.stack([.24 - .14 * deep, .010 - .005 * deep, .007 + 0 * deep], -1), step(0, .018, thick) * .97)

# ---------- burnt ground
soot = step(1, .15, r + (cloud(n, 1.5, 3) - .5) * .7)
save("scorch.png", np.stack([.015 + .03 * cloud(n, 1.0, 6)] * 3, -1), soot * .93)


# ---------- smoke and fire: four different puffs in one picture
def four(make):
    parts = [make() for _ in range(4)]
    return [np.block([[parts[0][k], parts[1][k]], [parts[2][k], parts[3][k]]]) for k in range(2)]


def puff():
    x, y, r = grid(256)
    c = cloud(256, 1.9, 2) * .75 + cloud(256, 1.1, 6) * .25
    a = step(.0, .75, (1 - r) * 1.15 + (c - .5) * 1.5 - .12) * step(1, .82, r)
    light = np.clip(.62 - y * .28 + (c - .5) * .9, .15, 1)  # brighter on top
    return light, a


light, a = four(puff)
save("smoke.png", light[..., None], a)


def flame():
    x, y, r = grid(256)
    c = cloud(256, 2.3, 2)
    up = (1 - y) / 2  # 0 at the bottom
    width = .62 * np.sin(np.clip(up * 1.08 + .10, 0, 1) * np.pi) ** .8 * (1 - up * .45) + .02
    body = 1 - np.abs(x + (cloud(256, 2.2, 2) - .5) * 1.5 * up) / width
    a = step(-.15, 1.1, body + (c - .5) * 1.5) * step(1, .75, r)
    return np.clip(a * .95 + (c - .5) * .4, 0, 1), a * .9


hot, a = four(flame)
save("flame.png", np.stack([np.ones_like(hot), .30 + .62 * hot, .05 + .55 * hot ** 2.4], -1), a)

# ---------- muzzle flash, seen from the front: a hot middle and uneven spikes
x, y, r = grid(256)
a = np.arctan2(y, x)
spikes = sum(rng.uniform(.5, 1) * np.maximum(np.cos(a - p), 0) ** rng.uniform(14, 60) for p in np.linspace(0, 2 * np.pi, 8)[:-1] + rng.uniform(-.2, .2, 7))
glow = np.clip(np.exp(-(r / .20) ** 2) * 1.3 + spikes * np.exp(-(r / .40) ** 1.6) * (.75 + cloud(256, 1.3, 4) * .6), 0, 1) * step(1, .75, r)
save("flash.png", np.stack([np.ones_like(glow), .55 + .45 * glow, .18 + .8 * glow ** 2], -1), glow)

# ---------- a bank note: frames, fine lines and a round picture
h, w = 128, 256
x, y = np.meshgrid((np.arange(w) + .5) / w * 2 - 1, (np.arange(h) + .5) / h * 2 - 1)
ink = np.zeros((h, w))
for d, thick in ((.94, .035), (.84, .012)):
    ink = np.maximum(ink, (np.abs(np.maximum(np.abs(x) * 1.0, 1 - (1 - np.abs(y)) * .5) - d) < thick * .5) * 1.0)
ink = np.maximum(ink, .35 * (np.sin((x * 3 + np.sin(y * 6) * .25) * 22) > .55) * (np.abs(x) < .8) * (np.abs(y) < .66))
ring = np.hypot((x - .32) * 2, y)
ink = np.where(ring < .56, .15 + .55 * cloud(256, 1.6, 3)[:h, :w], ink)
ink = np.maximum(ink, (np.abs(ring - .56) < .04) * 1.0)
ink = np.maximum(ink, .9 * (np.abs(np.hypot((x + .5) * 2, y) - .3) < .07))
save("note.png", np.stack([.80 - .62 * ink, .84 - .46 * ink, .70 - .52 * ink], -1), np.ones((h, w)))
