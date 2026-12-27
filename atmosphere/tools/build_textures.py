"""Packs the scans of fetch.sh into atmosphere/textures.   python3 -I build_textures.py <src dir> <out dir>

detail.png  five 1024 layers, one below the other (imported as a 2D array). RG slope -dh/dx, -dh/dz (x0.5+0.5), B height, A extra
  0 powder 1.7 m  A cavity   1 settled, wind-touched snow 2.2 m  A cavity   2 crumbs 0.9 m  A cavity
  3 forest floor 1.4 m  A roughness   4 lake ice 5 m  B cracks, A bubbles and frost
floor.png   albedo of layer 3
macro.png   RG slope of wind-shaped undulation, B patches, A streaks (17 m)
clouds.png  R closed overcast, G broken cloud: luminance of photographed skies, upper hemisphere
puff.png    four soft powder clouds (R) and four crumb clusters (G)
"""
import sys, numpy as np
from PIL import Image
SRC, OUT = sys.argv[1], sys.argv[2]
rng = np.random.default_rng(7)
N = 1024

def load(n, rgb=False, size=N):
    a = Image.open(f"{SRC}/{n}.jpg").convert("RGB" if rgb else "L")
    if a.size[0] != size: a = a.resize((size, size), Image.LANCZOS)
    return np.asarray(a).astype(np.float32) / 255

def blur(a, s):
    f = np.fft.rfft2(a); fy = np.fft.fftfreq(a.shape[0])[:, None]; fx = np.fft.rfftfreq(a.shape[1])[None]
    return np.fft.irfft2(f * np.exp(-2 * (np.pi * s) ** 2 * (fx**2 + fy**2)), a.shape)

def noise(size, lo, hi, slope, ax=1.0, ay=1.0):
    fy = np.fft.fftfreq(size)[:, None] * size * ay; fx = np.fft.rfftfreq(size)[None] * size * ax
    r = np.sqrt(fx**2 + fy**2); amp = np.where((r >= lo) & (r <= hi), np.maximum(r, 1e-3) ** -slope, 0)
    n = np.fft.irfft2(np.fft.rfft2(rng.standard_normal((size, size))) * amp, (size, size))
    return (n - n.mean()) / n.std()

def unit(a, lo=0.5, hi=99.5):
    p, q = np.percentile(a, [lo, hi]); return np.clip((a - p) / (q - p), 0, 1)

def slopes(n):                      # from a scanned OpenGL normal map; image down is world +z
    a = load(n, True) * 2 - 1; z = np.maximum(a[..., 2], .25)
    return a[..., 0] / z, -a[..., 1] / z

def grad(h, metres):                # h in metres -> -dh/dx, -dh/dz
    k = h.shape[0] / metres / 2
    return -(np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k, -(np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k

def flat(sx, sz, s):                # drop what the eye would recognise as a repeat
    return sx - blur(sx, s), sz - blur(sz, s)

def layer(sx, sz, h, e):
    return np.stack([np.clip(sx * .5 + .5, 0, 1), np.clip(sz * .5 + .5, 0, 1), np.clip(h, 0, 1), np.clip(e, 0, 1)], -1)

L = []
# 0 powder: the grain of a scan, plus soft clumps
sx, sz = flat(*slopes("snow_02_nor_gl"), 22); h = load("snow_02_disp"); h = unit(h - blur(h, 30))
c = noise(N, 8, 90, 1.7); cx, cz = grad(c * .0030, 1.7); g = noise(N, 120, 480, .3); gx, gz = grad(g * .00035, 1.7)
hh = h * .4 + unit(c) * .6
L.append(layer(sx * .9 + cx + gx, sz * .9 + cz + gz, hh, unit(c - blur(c, 14)) * .7 + unit(g) * .3))
# 1 settled snow with the scallops the wind leaves
sx, sz = flat(*slopes("Snow006/Snow006_1K-JPG_NormalGL"), 60); h = load("Snow006/Snow006_1K-JPG_Displacement"); h = unit(h - blur(h, 60))
L.append(layer(sx * 1.2, sz * 1.2, h, load("Snow006/Snow006_1K-JPG_AmbientOcclusion") * .6 + h * .4))
# 2 crumbs, broken out by hands
sx, sz = slopes("snow_03_nor_gl"); h = load("snow_03_disp"); h = unit(h - blur(h, 80))
L.append(layer(sx * .8, sz * .8, h, unit(h - blur(h, 9))))
# 3 forest floor: litter and needles over raw humus, cushions of moss
lh, lc = load("forest_leaves_03_disp"), load("forest_leaves_03_diff", True); lx, lz = slopes("forest_leaves_03_nor_gl")
small = lambda a: np.concatenate([np.concatenate([a[::4, ::4]] * 4, 0)] * 4, 1)    # leaves shrink to flakes of litter
lh, lc, lx, lz = (small(a) for a in (lh, lc, lx, lz))
sh, sc = load("forest_ground_04_disp"), load("forest_ground_04_diff", True); tx, tz = slopes("forest_ground_04_nor_gl")
mc = load("Moss002/Moss002_1K-JPG_Color", True); mh = load("Moss002/Moss002_1K-JPG_Displacement"); mx, mz = slopes("Moss002/Moss002_1K-JPG_NormalGL")
def gray(c, tint, k): l = c.mean(-1, keepdims=True); l = l / l.mean(); return np.clip((l ** 1.15) * np.array(tint) * (1 - k) + c / c.mean() * np.array(tint) * k, 0, 1)
lc = gray(lc, (.165, .125, .092), .25); sc = gray(sc, (.120, .092, .070), .2); mc = gray(mc, (.120, .122, .072), .1)
needles = np.zeros((N, N), np.float32); nc = np.zeros((N, N), np.float32)
for _ in range(16000):                # spruce and pine needles, 12 to 35 mm
    x, y = rng.uniform(0, N, 2); a = rng.uniform(0, np.pi * 2); n = int(rng.uniform(9, 26)); v = rng.uniform(.5, 1); b = rng.normal(0, .012)
    t = np.arange(n); aa = a + b * t; px = (x + np.cumsum(np.cos(aa))).astype(int) % N; py = (y + np.cumsum(np.sin(aa))).astype(int) % N
    needles[py, px] = np.maximum(needles[py, px], v); nc[py, px] = rng.uniform(.4, 1)
ns = blur(needles, .7); m1 = noise(N, 2, 24, 1.5); m2 = noise(N, 2, 24, 1.5)
wm = np.clip(m1 * 1.6 + (mh - .5) * 1.2 - .1, 0, 1); wl = np.clip(m2 * 1.5 + (lh - .5) * 2 + .1, 0, 1) * (1 - wm)
def mixl(a, b, c): return a * (1 - wl - wm) + b * wl + c * wm
alb = np.stack([mixl(sc[..., i], lc[..., i], mc[..., i]) for i in range(3)], -1)
k = np.clip(ns * 1.6, 0, 1)[..., None] * .8; alb = alb * (1 - k) + k * blur(nc, .6)[..., None] * 1.3 * np.array([.30, .205, .125])
hh = mixl(unit(sh) * .45, unit(lh) * .6, .45 + unit(mh) * .55) + ns * .12; nx, nz = grad(ns * .0022, 1.4)
L.append(layer(mixl(tx, lx, mx * 1.2) * .9 + nx, mixl(tz, lz, mz * 1.2) * .9 + nz, unit(hh), mixl(load("forest_ground_04_rough"), load("forest_leaves_03_rough"), .95 + 0 * lh)))
Image.fromarray((np.clip(alb, 0, 1) ** (1 / 2.2) * 255 + .5).astype(np.uint8)).save(f"{OUT}/floor.png", optimize=True)
# 4 lake ice
ic = load("Ice003/Ice003_1K-JPG_Color", True).mean(-1); ix, iz = slopes("Ice003/Ice003_1K-JPG_NormalGL")
veil = blur(ic, 5); crack = unit(np.maximum(ic - blur(ic, 9), 0), 5, 99.7); frost = unit(veil, 2, 99.8)
L.append(layer(ix, iz, crack ** .7, frost))
Image.fromarray((np.concatenate(L) * 255 + .5).astype(np.uint8), "RGBA").save(f"{OUT}/detail.png", optimize=True)
for i, l in enumerate(L): print(i, "slope rms %.3f %.3f" % (l[..., 0].std() * 2, l[..., 1].std() * 2), "mean", l.mean((0, 1)))

S = 512
dune = noise(S, 2, 40, 1.9, 1.0, 2.1); ridge = -np.abs(noise(S, 3, 40, 1.7, 1.0, 2.6)); d = dune + ridge * .6
gx, gz = grad(d * .055, 17.0); streak = noise(S, 3, 90, 1.15, 5.0, 1.0)
print("macro slope rms", gx.std(), gz.std())
m = np.stack([np.clip(gx * 2.5 + .5, 0, 1), np.clip(gz * 2.5 + .5, 0, 1), unit(noise(S, 2, 40, 1.4)), unit(streak)], -1)
Image.fromarray((m * 255 + .5).astype(np.uint8), "RGBA").save(f"{OUT}/macro.png", optimize=True)

def read_hdr(p):
    b = open(p, "rb").read(); i = b.index(b"\n\n") + 2; j = b.index(b"\n", i); t = b[i:j].split(); H, W = int(t[1]), int(t[3]); q = j + 1
    out = np.zeros((H, W, 4), np.uint8); buf = np.frombuffer(b, np.uint8)
    for y in range(H):
        q += 4
        for c in range(4):
            x = 0
            while x < W:
                k = int(buf[q]); q += 1
                if k > 128: out[y, x:x + k - 128, c] = buf[q]; q += 1; x += k - 128
                else: out[y, x:x + k, c] = buf[q:q + k]; q += k; x += k
    return (out[..., :3] * np.ldexp(1.0, out[..., 3].astype(int) - 136)[..., None])[: H // 2].mean(-1)
ch = []
for n in ("snow_field_2_puresky", "kloppenheim_07_puresky"):
    a = read_hdr(f"{SRC}/{n}_2k.hdr")
    env = np.array([blur(np.tile(r, (8, 1)), 90)[0] for r in np.minimum(a, np.median(a) * 3)])   # the sun is not the moon: keep structure only
    r = np.minimum(a, np.median(a) * 3) / np.maximum(env, 1e-6); print(n, "structure", r.std()); ch.append(np.clip((r - 1) * .8 + .5, 0, 1))
Image.fromarray((np.stack([ch[0], ch[1], np.zeros_like(ch[0])], -1) * 255 + .5).astype(np.uint8)).save(f"{OUT}/clouds.png", optimize=True)

c = 128; im = np.zeros((c, c * 4, 3)); y, x = np.mgrid[0:c, 0:c] / (c - 1) * 2 - 1; rr = np.hypot(x, y)
for i in range(4):
    f = unit(noise(c, 1.5, 40, 1.35)); im[:, i * c:(i + 1) * c, 0] = np.clip((1 - rr) * 1.7, 0, 1) ** 1.5 * np.clip(f * 1.7 - .28, 0, 1)
    g = np.zeros((c, c))
    for _ in range(46):
        px, py = rng.normal(0, .36, 2); r = rng.uniform(.012, .055) * (1 - .3 * np.hypot(px, py)); a = rng.uniform(.7, 1.4)
        g = np.maximum(g, np.clip((r - np.hypot((x - px) * a, y - py)) * 40, 0, 1) * rng.uniform(.6, 1))
    im[:, i * c:(i + 1) * c, 1] = g * (rr < .95)
Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype(np.uint8)).save(f"{OUT}/puff.png", optimize=True)
