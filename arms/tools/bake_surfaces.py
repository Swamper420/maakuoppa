#!/usr/bin/env python3
"""Bakes assets/surfaces/{color,detail,print}.png. usage: bake_surfaces.py SOURCES_DIR (Poly Haven 1k jpgs, see ../CREDITS.md)
color: grain around 0.5 (multiplied by the tint of the mesh). detail: slope x, slope y (along +U, +V), roughness, height."""
import sys, os, subprocess
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
from scipy import ndimage as ndi
SRC, OUT, N = sys.argv[1], os.path.join(os.path.dirname(__file__), "..", "assets", "surfaces"), 512
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(3000)

def load(n, m, size=N, crop=None, turn=False):
    p = f"{SRC}/{n}/{m}.jpg"
    if not os.path.exists(p): return None
    im = Image.open(p).convert("RGB")
    if crop: im = im.crop(crop)
    if turn: im = im.transpose(Image.ROTATE_90)
    return np.asarray(im.resize((size, size), Image.LANCZOS), float) / 255
def lin(c): return np.where(c < .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4)
def srgb(c): c = np.clip(c, 0, 1); return np.where(c < .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)
def noise(f, seed=0, ax=1., ay=1., octaves=4, size=N):
    """Tileable 1/f noise, 0..1, mean .5"""
    r = np.random.default_rng(seed); w = r.normal(size=(size, size)); k = np.fft.fftfreq(size) * size
    kx, ky = np.meshgrid(k / ax, k / ay); q = np.hypot(kx, ky) / f
    g = np.fft.ifft2(np.fft.fft2(w) * np.where(q > 0, 1 / (1 + q ** 2) ** (1.0), 0)).real
    g = (g - g.mean()) / g.std(); return np.clip(.5 + g * .2, 0, 1)
def neutral(c, amount=1., sat=.6):
    """Scan to grain: large stains out, mean one half in linear light, less colour."""
    c = lin(c); g = c.mean(2, keepdims=True); c = g + (c - g) * sat
    m = c.reshape(-1, 3).mean(0); low = ndi.gaussian_filter(c.mean(2), 60, mode="wrap")[..., None]
    c = c / m * (.5 + .5 * low.mean() / np.maximum(low, 1e-3)); return .5 * (1 + (c - 1) * amount)
def slopes(h, k):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5; gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * .5
    return -gx * k, -gy * k
def scan(name, amount=1., sat=.6, bump=1., rough=(0., 1.), crop=None, turn=False):
    c = neutral(load(name, "Diffuse", crop=crop, turn=turn), amount, sat)
    n = load(name, "nor_gl", crop=crop) * 2 - 1
    if turn: n = np.rot90(n, 1).copy(); n = np.stack([-n[..., 1], n[..., 0], n[..., 2]], 2)
    r = load(name, "Rough", crop=crop, turn=turn)[..., 0]; r = rough[0] + rough[1] * r
    d = load(name, "Displacement", crop=crop, turn=turn); h = d[..., 0] if d is not None else c.mean(2)
    lo, hi = np.percentile(h, [2, 98]); h = np.clip((h - lo) / max(hi - lo, 1e-3), 0, 1)
    return c, n[..., 0] * bump, -n[..., 1] * bump, r, h
def grey(g): return np.repeat(g[..., None], 3, 2)
def made(c, h, k, r):
    sx, sy = slopes(h, k); return (grey(c) if c.ndim == 2 else c), sx, sy, np.broadcast_to(r, h.shape), h
yy, xx = np.mgrid[0:N, 0:N] / N

L = [None] * 16
L[0] = scan("rough_wood", .75, .35, .8, (.12, .75), turn=True)                               # hewn pine
c, a, b, r, h = scan("dark_wood", .55, .35, .5, (.30, .5)); L[1] = (c, a, b, r, h)           # planed ski wood
# birch bark: papery white, dark lenticels across the trunk (U runs around the trunk), curls
c, a, b, r, h = scan("sakura_bark", .30, .5, .7, (.35, .5))
len_ = noise(34, 5, ax=.18, ay=1.6); dash = np.clip((len_ - .66) * 7, 0, 1) * np.clip(noise(5, 6) * 2.4 - .55, 0, 1)
stain = np.clip(noise(4, 7) * 2 - 1.05, 0, 1)
c = c * (1 - .72 * dash[..., None]) * (1 - stain[..., None] * np.array([.25, .38, .52])) ; L[2] = (c, a, b, r, np.clip(h * .5 + .5 - dash * .5, 0, 1))
L[3] = scan("pine_bark", .95, .9, 1.1, (.2, .8))
# seasoned iron: fine sand-cast grain, black, rust blooming through in spots
rust = lin(load("rusty_metal_02", "Diffuse")); mask = np.clip((rust[..., 0] - rust[..., 2]) * 1.9 - .25, 0, 1)
mask *= np.clip(noise(3, 8) * 2.6 - .95, 0, 1); pit = noise(110, 9); big = noise(6, 10)
base = grey(.20 + .10 * (pit - .5) + .12 * (big - .5)); red = np.array([.86, .36, .12]) * (.75 + .5 * pit[..., None])
h = np.clip(.5 + (pit - .5) * .9 + mask * .25, 0, 1); sx, sy = slopes(h, 2.2)
L[4] = (base * (1 - mask[..., None]) + red * mask[..., None], sx, sy, np.clip(.40 + .16 * big + .42 * mask + .15 * (pit - .5), 0, 1), h)
# handled metal: scratches in every direction, dull patches
s = Image.new("L", (N * 2, N * 2), 0); d = ImageDraw.Draw(s)
for i in range(520):
    x, y = rng.uniform(0, N * 2, 2); t = rng.normal(0, .5) + rng.choice([0, 1.4]); l = rng.exponential(60) + 10
    d.line([x, y, x + np.cos(t) * l, y + np.sin(t) * l], fill=int(rng.uniform(40, 200)), width=1)
s = np.asarray(s.resize((N, N), Image.LANCZOS), float) / 255; dull = noise(7, 11); fine = noise(140, 12)
L[5] = made(np.clip(.5 + (dull - .5) * .5 + s * .35 + (fine - .5) * .15, 0, 1), np.clip(.6 - s * .5 + (fine - .5) * .3, 0, 1), 1.4, np.clip(.34 + .34 * dull + .25 * s, 0, 1))
L[6] = scan("fabric_leather_01", .8, .3, 1.0, (.25, .7), crop=(420, 100, 1020, 700))          # rubber, hose, leather
# stocking stitch: 16 x 20 stitches a tile
u, v = xx * 16, yy * 20; fu = (u % 1) - .5; lean = np.abs(fu); q = ((v + lean * 1.1) % 1) - .5
strand = np.clip(1 - (q / .46) ** 2, 0, 1) ** .5 * np.clip(1 - ((lean - .25) / .25) ** 2, 0, 1) ** .5
fuzz = noise(120, 13); ply = .5 + .5 * np.sin((v * 3 + lean * 9) * 6.283); h = np.clip(strand * (.8 + .2 * ply) + (fuzz - .5) * .3, 0, 1)
L[7] = made(np.clip(.16 + .52 * h + .25 * (noise(6, 14) - .5) + .25 * (fuzz - .5), 0, 1), h, 3.0, .93)
# 2/2 twill of carbon tows, matt lacquer, scuffed
tu, tv = np.floor(xx * 32), np.floor(yy * 32); over = ((tu + tv) % 4) < 2; fu, fv = (xx * 32) % 1 - .5, (yy * 32) % 1 - .5
h = np.where(over, 1 - fu ** 2 * 2.6, 1 - fv ** 2 * 2.6); fib = np.where(over, noise(150, 15, ax=2.5, ay=.2), noise(150, 16, ax=.2, ay=2.5))
c = np.where(over, .56, .40) * (.8 + .4 * fib) + s * .30; L[8] = made(np.clip(c, 0, 1), np.clip(h * .7 + fib * .3, 0, 1), 1.1, np.clip(np.where(over, .42, .52) + s * .3 + .15 * (dull - .5), 0, 1))
# glaze with fine crackle
pts = rng.random((150, 2)) * N; pts = np.concatenate([pts + [i * N, j * N] for i in (-1, 0, 1) for j in (-1, 0, 1)])
from scipy.spatial import cKDTree
dd, _ = cKDTree(pts).query(np.stack([yy.ravel() * N, xx.ravel() * N], 1), k=2); edge = (dd[:, 1] - dd[:, 0]).reshape(N, N); crack = np.clip(1 - edge / 1.3, 0, 1)
L[9] = made(np.clip(.5 - crack * .12 + (noise(8, 17) - .5) * .06, 0, 1), np.clip(.6 - crack * .3, 0, 1), .5, np.clip(.13 + .1 * noise(9, 18) + .3 * crack, 0, 1))
# end grain: year rings about the middle of the tile, checks
rr = np.hypot(xx - .5, yy - .5) + (noise(3, 19) - .5) * .05; an = np.arctan2(yy - .5, xx - .5); ring = (rr * 26) % 1
check = np.clip(1 - np.abs(((an / 6.283 * 7 + (noise(6, 20) - .5) * .3) % 1) - .5) * (30 * (rr + .1)), 0, 1) * (rr > .06) * (noise(3, 21) > .5)
c = .62 - .36 * ring ** 3 + (noise(150, 22) - .5) * .25 - check * .4; L[10] = made(np.clip(c, 0, 1), np.clip(.6 - .3 * ring ** 3 - check * .6 + (noise(150, 22) - .5) * .4, 0, 1), 1.6, .82)
sp = noise(60, 23); bl = noise(9, 24); L[11] = made(np.clip(.5 + (bl - .5) * .55 + (sp - .5) * .35, 0, 1), np.clip(sp * .6 + bl * .4, 0, 1), 1.0, np.clip(.38 + .35 * bl, 0, 1))  # skins, lichen
L[12] = made(np.clip(.5 + (noise(150, 25) - .5) * .10 + (dull - .5) * .16 + s * .10, 0, 1), np.clip(.55 + (noise(170, 26) - .5) * .8 - s * .2, 0, 1), .8, np.clip(.60 + .22 * (dull - .5) + .1 * s, 0, 1))   # moulded plastic
pat = np.clip(noise(4, 27) * .6 + noise(26, 28) * .4, 0, 1); pat = np.clip((pat - .5) * 1.9 + .5, 0, 1); L[13] = made(np.clip(.45 + .15 * noise(120, 29), 0, 1), pat, 1.5, .8)   # rime
c, a, b, r, h = scan("dark_wood", 1.35, .3, 1.7, (.6, .4)); L[14] = (c, a, b, r, h)            # torn fibres
L[15] = scan("rusty_metal_05", .9, .8, .9, (.4, .6))

color = np.zeros((N * 4, N * 4, 3)); detail = np.zeros((N * 4, N * 4, 4))
for i, (c, sx, sy, r, h) in enumerate(L):
    y, x = i // 4 * N, i % 4 * N; color[y:y + N, x:x + N] = srgb(c)
    detail[y:y + N, x:x + N] = np.stack([np.clip(sx * .5 + .5, 0, 1), np.clip(sy * .5 + .5, 0, 1), np.clip(r, 0, 1), h], 2)
Image.fromarray((color * 255 + .5).astype(np.uint8)).save(f"{OUT}/color.png"); Image.fromarray((detail * 255 + .5).astype(np.uint8), "RGBA").save(f"{OUT}/detail.png")

# ---------------------------------------------------------------- everything printed or painted
W, H = 2048, 1024; atlas = np.zeros((H, W, 4))
def font(q, s): return ImageFont.truetype(subprocess.run(["fc-match", "-f", "%{file}", q], capture_output=True, text=True).stdout, s)
def panel(w, h, draw, scale=2):
    im = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0)); draw(ImageDraw.Draw(im), scale); return np.asarray(im.resize((w, h), Image.LANCZOS), float) / 255
def put(x, y, p, worn=None):
    p = p.copy(); rgb = p[..., :3]; a = p[..., 3]
    if worn is not None: a = a * worn
    # colour bleeds outwards so that mipmaps stay clean
    k = p[..., 3] > .02
    if k.any() and not k.all(): i = ndi.distance_transform_edt(~k, return_distances=False, return_indices=True); rgb = rgb[i[0], i[1]]
    atlas[y:y + p.shape[0], x:x + p.shape[1]] = np.dstack([rgb, a])
grey_ink = (92, 95, 97, 235)
# the ski, tip at the left: faded oxblood, cream centre line and two stripes, the maker, most of it worn to the wood
peel = np.asarray(Image.open(f"{SRC}/wood_peeling_paint_weathered/Diffuse.jpg").convert("RGB").resize((1024, 1024), Image.LANCZOS), float) / 255
bare = np.clip((peel[..., 0] - peel[..., 2]) * 5 - .1, 0, 1); bare = np.hstack([bare, np.roll(bare, 300, 0)])[400:528]
def ski(d, s):
    w, h = 2048 * s, 128 * s; d.rectangle([0, 0, w, h], fill=(104, 34, 26, 255))
    d.rectangle([0, 10 * s, w, 14 * s], fill=(196, 180, 140, 255)); d.rectangle([0, 114 * s, w, 118 * s], fill=(196, 180, 140, 255))
    d.rectangle([330 * s, 0, 348 * s, h], fill=(196, 180, 140, 255)); d.rectangle([358 * s, 0, 364 * s, h], fill=(38, 58, 78, 255)); d.rectangle([374 * s, 0, 380 * s, h], fill=(196, 180, 140, 255))
    f = font("Liberation Serif:bold:italic", 62 * s); d.text((440 * s, 64 * s), "Lahtinen", font=f, fill=(206, 190, 150, 255), anchor="lm")
    d.text((735 * s, 76 * s), "SOTKAMO", font=font("Liberation Sans:bold", 24 * s), fill=(206, 190, 150, 255), anchor="lm")
    d.text((1660 * s, 64 * s), "210", font=font("Liberation Sans:bold", 34 * s), fill=(206, 190, 150, 255), anchor="lm")
p = panel(2048, 128, ski); wear = noise(5, 30, size=2048)[:128] * .9 + noise(40, 31, ax=.3, size=2048)[:128] * .35; ew = np.minimum(np.arange(128), np.arange(128)[::-1])[:, None] / 14.
keep = np.clip(1.25 - bare * 1.0 - np.clip(wear * 2.4 - 1.05, 0, 1) * 1.1 - np.clip(1 - ew, 0, 1) * .8, 0, 1); x = np.arange(2048) / 2048
keep *= np.clip(1 - np.exp(-((x - .52) / .05) ** 2) * .8, 0, 1)[None]          # the foot rubbed it off
fade = .82 + .3 * noise(3, 32, size=2048)[:128, :, None]; p[..., :3] = np.clip(p[..., :3] * fade, 0, 1); put(0, 0, p, np.clip(keep, 0, 1) * .94)
def ration(d, s):
    t = font("Liberation Sans", 15 * s); b = font("Liberation Sans:bold", 19 * s); y = 26 * s
    d.text((26 * s, y), "ANNOS 7", font=b, fill=grey_ink); d.text((26 * s, y + 25 * s), "RAVITSEMUSYKSIKKÖ / NUTRITION UNIT", font=t, fill=grey_ink)
    for i, l in enumerate(["Energia 420 kcal     Massa 300 g", "Yksi (1) rekisteröity henkilö, 1 vrk", "One (1) registered person, 24 h", "Nautitaan valvotusti. Consume under supervision."]): d.text((26 * s, (94 + i * 20) * s), l, font=t, fill=grey_ink)
    d.line([26 * s, 84 * s, 486 * s, 84 * s], fill=grey_ink, width=s); d.text((486 * s, 228 * s), "AD-K 0719-7741", font=font("Liberation Mono", 14 * s), fill=grey_ink, anchor="rs")
put(0, 128, panel(512, 256, ration), .72 + .28 * np.clip(noise(20, 33)[:256] * 3 - .9, 0, 1))
def mug(d, s):
    for i in range(6):
        for j in range(3):
            cx, cy = (45 + i * 85 + (j % 2) * 42) * s, (45 + j * 85) * s
            for k in range(8):
                a = k * np.pi / 4; px, py = cx + np.cos(a) * 19 * s, cy + np.sin(a) * 19 * s; d.ellipse([px - 9 * s, py - 9 * s, px + 9 * s, py + 9 * s], fill=(38, 66, 112, 255))
            d.ellipse([cx - 10 * s, cy - 10 * s, cx + 10 * s, cy + 10 * s], fill=(176, 112, 40, 255)); d.line([cx, cy + 28 * s, cx, cy + 44 * s], fill=(70, 92, 62, 255), width=3 * s)
put(512, 128, panel(512, 256, mug), .97)
def battery(d, s):
    b = font("Liberation Sans:bold", 30 * s); t = font("Liberation Sans", 15 * s); m = font("Liberation Mono", 15 * s); k = (198, 202, 204, 235)
    d.rectangle([20 * s, 22 * s, 34 * s, 234 * s], fill=(190, 194, 196, 235)); d.text((52 * s, 22 * s), "Li-ion 25.2 V  9.8 Ah", font=b, fill=k)
    for i, l in enumerate(["7S2P   247 Wh   -40 °C ... +60 °C", "PROPERTY OF THE DIRECTORATE", "Return depleted units to the nearest collection point."]): d.text((52 * s, (70 + i * 22) * s), l, font=t, fill=k)
    d.text((52 * s, 152 * s), "HK-E 04 / 2231-0078", font=m, fill=k); x = 52
    r = np.random.default_rng(5)
    while x < 470: w = int(r.integers(1, 5)); d.rectangle([x * s, 178 * s, (x + w) * s, 226 * s], fill=k); x += w + int(r.integers(2, 6))
put(1024, 128, panel(512, 256, battery), .55 + .45 * np.clip(noise(12, 34)[:256] * 3 - .8, 0, 1))
def plate(d, s):
    k = (170, 174, 176, 235); d.text((40 * s, 46 * s), "AD", font=font("Liberation Sans:bold", 92 * s), fill=k); d.text((44 * s, 160 * s), "UNIT 31-0417", font=font("Liberation Sans:bold", 34 * s), fill=k)
    d.text((44 * s, 204 * s), "NO STEP", font=font("Liberation Sans", 22 * s), fill=k); d.rectangle([300 * s, 60 * s, 306 * s, 230 * s], fill=k)
put(1536, 128, panel(512, 256, plate), np.clip(noise(9, 35)[:256] * 4 - 1.2, 0, 1) * .85)
def hose(d, s):
    k = (200, 204, 200, 230)
    for i in range(2): d.text((20 * s, (18 + i * 64) * s), "350 bar   EN 857 2SC  DN 6    AD-H 12", font=font("Liberation Sans", 26 * s), fill=k)
put(0, 384, panel(512, 128, hose), np.clip(noise(16, 36)[:128] * 3 - .8, 0, 1))
def ringtext(d, s): d.text((20 * s, 32 * s), "THERMO-OPTIC  f=19  8-14 µm   No 55102", font=font("Liberation Sans", 24 * s), fill=(150, 154, 156, 230), anchor="lm")
put(512, 384, panel(512, 64, ringtext), .9)
# pencil on the stock: the maker's own mark
def mark(d, s): d.text((10 * s, 30 * s), "M-3000", font=font("Liberation Serif:italic", 44 * s), fill=(30, 26, 22, 220), anchor="lm")
put(1024, 384, panel(256, 64, mark), np.clip(noise(30, 37)[:64, :256] * 3 - .7, 0, 1) * .8)
Image.fromarray((np.clip(atlas, 0, 1) * 255 + .5).astype(np.uint8), "RGBA").save(f"{OUT}/print.png")
