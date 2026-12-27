"""Pack the surfaces of the dugout into two sheets of 4 x 4 layers.

    python3 -I camp/tools/bake_textures.py SOURCE_DIR camp/assets

SOURCE_DIR holds <name>-Diffuse.jpg, -nor_gl.jpg and -Rough.jpg at 1k from polyhaven.com (names below), and branch_color.png.
color.jpg is albedo in sRGB; detail.jpg holds the slope in red and green and the roughness in blue. Everything tiles.
"""
import pathlib, sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

N = 1024
rng = np.random.default_rng(3)


def lin(a): return a ** 2.2
def wrapped(a, s): return nd.gaussian_filter(a, s, mode="wrap")
def step(a, lo, hi):
    t = np.clip((a - lo) / (hi - lo), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, k): return a + (b - a) * k[..., None]
def noise(sx, sy=None):
    n = wrapped(rng.standard_normal((N, N)), (sy or sx, sx)); return n / n.std()
def slope(h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    l = np.sqrt(dx * dx + dy * dy + 1); return np.stack([-dx / l, dy / l], -1)


class Source:
    def __init__(self, folder): self.folder = folder
    def __call__(self, name):
        def img(k, mode): return np.asarray(Image.open(self.folder / f"{name}-{k}.jpg").convert(mode).resize((N, N), Image.LANCZOS)).astype(np.float64) / 255
        c, n, r = lin(img("Diffuse", "RGB")), img("nor_gl", "RGB"), img("Rough", "L")
        return c, n[..., :2] * 2 - 1, r


def toned(c, mean, contrast=1.0, hue=.6):
    """Scan with its light and dark kept, its hue pulled towards the wanted mean."""
    l = c.mean(-1, keepdims=True); k = 1 + (l / l.mean() - 1) * contrast
    own = c / np.maximum(l, 1e-4) / (c.mean((0, 1)) / c.mean())
    return np.clip(np.array(mean) * k * (1 + (own - 1) * hue), 0.002, .95)


def strokes(count, length, width, curve=0.0):
    """Height field of thin things lying about, wrapped at the edges."""
    s = Image.new("F", (N, N), 0); d = ImageDraw.Draw(s)
    for i in range(count):
        x, y = rng.random(2) * N; a = rng.random() * 6.283; l = length * rng.uniform(.5, 1.3); v = rng.uniform(.35, 1)
        pts = [(x + np.cos(a + curve * t * rng.normal()) * l * t, y + np.sin(a) * l * t) for t in (0, .5, 1)]
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                if -l < x + ox < N + l and -l < y + oy < N + l: d.line([(px + ox, py + oy) for px, py in pts], fill=float(v), width=width)
    return np.asarray(s).astype(np.float64)


def birch(src):
    c, n, r = src("sakura_bark"); grain = c.mean(-1); grain = grain / wrapped(grain, 60)
    tone = 1 + .10 * noise(90, 30) + .05 * noise(8, 3)
    a = np.array([.60, .565, .50])[None, None] * (tone * (.55 + .45 * np.clip(grain, .4, 1.5)))[..., None]
    # lenticels: short dark dashes round the trunk
    s = Image.new("F", (N, N), 0); d = ImageDraw.Draw(s)
    for i in range(420):
        x, y = rng.random(2) * N; l = rng.gamma(2, 11) + 5; w = rng.choice([1, 2, 2, 3, 4], p=[.3, .3, .2, .15, .05])
        for ox in (-N, 0, N): d.line([(x + ox - l, y), (x + ox + l, y + rng.normal() * 2)], fill=1., width=int(w))
    dash = np.asarray(s).astype(np.float64); dash = np.clip(wrapped(dash, .8), 0, 1) * step(noise(5), -1.6, .3)
    # black scars where branches died, wide and pointed, with cracks
    scar = np.zeros((N, N)); yy, xx = np.mgrid[0:N, 0:N]
    for x, y, sx, sy in ((210, 190, 120, 30), (700, 520, 170, 46), (330, 830, 80, 22), (900, 930, 60, 15)):
        dx = (xx - x + N / 2) % N - N / 2; dy = (yy - y + N / 2) % N - N / 2
        q = 1 - np.abs(dx) / sx - np.abs(dy + 10 * np.sin(dx / 40)) / sy
        scar = np.maximum(scar, step(q + .22 * noise(12, 4), .0, .35))
    # sheets of outer bark that have torn round the trunk and curled away
    tear = noise(70, 16) * .7 + noise(24, 6) * .5
    bare = step(tear, 1.05, 1.13); lip = step(tear, .90, 1.05) * (1 - bare)
    a = mix(a, np.array([.40, .235, .14])[None, None] * (1 + .15 * noise(30, 2))[..., None], bare * .85)
    a = a * (1 + .22 * lip[..., None])
    a = mix(a, np.array([.045, .038, .034])[None, None], np.clip(dash * .85 + scar * .95, 0, 1))
    a = a * (1 - .22 * step(noise(110, 60), .4, 2.))[..., None]
    h = -dash * 1.2 - scar * 2.2 * (1 + .3 * noise(3)) - bare * 2.5 + lip * 1.2 + noise(20, 2) * .12
    return np.clip(a, .01, .9), slope(h, .7) + n * .35, np.clip(.62 + .2 * scar + .1 * bare, 0, 1)


def moss(src):
    c, n, r = src("forrest_ground_01")
    strands = strokes(5200, 26, 1); tuft = noise(14)
    a = toned(c, (.066, .080, .030), .9, .5) * (.65 + .8 * strands[..., None]) * (1 + .22 * tuft[..., None])
    frost = step(noise(26) + .7 * tuft, .8, 2.2) * (.3 + strands) * .55       # rime on the tips
    a = mix(a, np.array([.42, .46, .50])[None, None], np.clip(frost, 0, 1))
    return a, slope(strands * 1.6 + tuft * .7, .9) + n * .4, np.full((N, N), .93)


def boards(src):
    c, n, r = src("raw_wooden_floor_01"); return toned(c, (.215, .170, .122), .9, .35), n, np.clip(r + .15, 0, 1)
def door(src):
    c, n, r = src("distressed_painted_planks"); chip = np.clip((c[..., 0] - c[..., 2]) * 5, 0, 1)
    a = toned(c, (.20, .235, .205), 1.1, .25); wood = np.array([.17, .125, .085])[None, None] * (1 + .25 * noise(2, 50))[..., None]
    wear = np.clip(chip + step(noise(30, 90) + .5 * noise(4, 24), 1.15, 1.6), 0, 1)
    return mix(a, wood, wear), n + slope(-wear * 1.2, .8), np.clip(.5 + .3 * wear, 0, 1)
def rust(src):
    c, n, r = src("rust_coarse_01"); steel = step(noise(50) + .7 * noise(5) + .4 * noise(1.5), -.2, 1.6) * .75
    a = mix(toned(c, (.13, .070, .040), 1.1, .8), np.array([.13, .125, .12])[None, None], steel); return a * (1 + .1 * noise(2)[..., None]), n, np.clip(.75 - .35 * steel, 0, 1)
def earth(src):
    c, n, r = src("forest_ground_06"); root = strokes(70, 90, 3, curve=.8); root = np.clip(wrapped(root, 1.2) * 1.6, 0, 1)
    a = mix(toned(c, (.062, .046, .034), 1.6, .6) * (1 + .25 * noise(40)[..., None]), np.array([.16, .11, .075])[None, None], root * .8)
    a = mix(a, np.array([.40, .43, .47])[None, None], step(noise(50) + .6 * noise(4), 1.5, 2.6) * .5); return a, n * 1.3 + slope(root * 4, .6), np.full((N, N), .94)
def litter(src):
    c, n, r = src("winter_leaves"); a = toned(c, (.075, .055, .038), .9, .5); h = np.zeros((N, N))
    for col, cnt, ln, w in (((.13, .085, .045), 5000, 20, 2), ((.085, .095, .045), 5500, 21, 2), ((.20, .13, .07), 2200, 19, 2), ((.10, .07, .05), 90, 190, 5)):
        s = strokes(cnt, ln, w); a = mix(a * (1 - .35 * wrapped(s, 3))[..., None], np.array(col)[None, None] * (.6 + .6 * s[..., None]), step(s, .1, .4)); h = np.maximum(h, s * (1 if w < 4 else 3))
    return a, slope(h, .9) + n * .3, np.full((N, N), .88)
def wool(src):
    c, n, r = src("poly_wool_herringbone"); fuzz = noise(1.6)
    stripe = np.zeros((N, N)); yy = np.arange(N)
    for y, w in ((120, 34), (190, 10), (840, 34), (770, 10)): stripe[np.abs(yy - y) < w] = 1
    a = mix(toned(c, (.105, .108, .112), 1.2, .2), np.array([.17, .052, .040])[None, None], stripe * .85) * (1 + .13 * fuzz + .12 * noise(50))[..., None]
    return a, n * .8 + slope(fuzz, .12), np.full((N, N), .97)
def hide(src):
    # hair: noise combed along v, wavering
    hair = wrapped(rng.standard_normal((N, N)), (22, .8)); hair /= hair.std(); lock = wrapped(rng.standard_normal((N, N)), (46, 5)); lock /= lock.std()
    xx = (np.arange(N)[None] + (noise(60) * 9).astype(int)) % N; hair = np.take_along_axis(hair, xx, 1); lock = np.take_along_axis(lock, xx, 1)
    k = step(noise(120) + .3 * lock, -.9, 1.1)
    a = mix(np.array([.15, .115, .085])[None, None] * np.ones((N, N, 1)), np.array([.42, .38, .32])[None, None], k) * (1 + .26 * hair + .16 * lock)[..., None]
    return np.clip(a, .02, .8), slope(hair * .8 + lock * 1.6, .5), np.full((N, N), .85)
def pine(src):
    c, n, r = src("pine_bark"); return toned(c, (.100, .078, .060), 1.1, .5), n, np.clip(r + .1, 0, 1)
def endgrain(src):
    yy, xx = np.mgrid[0:N, 0:N] / N * 2 - 1; q = np.sqrt((xx + .06) ** 2 + (yy - .03) ** 2) + .012 * noise(60) + .004 * noise(12)
    ring = .5 + .5 * np.sin(q * 6.283 * 17 + 2 * np.sin(q * 20)); ang = np.arctan2(yy - .03, xx + .06)
    crack = np.zeros((N, N))
    for t, w in ((.4, 3.), (2.7, 2.), (4.5, 2.4)):
        off = np.abs((ang - t + np.pi) % 6.283 - np.pi) * q; crack = np.maximum(crack, step(-off, -.006 * w, 0) * step(q, .08, .2) * step(-q, -.95, -.6))
    a = np.array([.34, .255, .165])[None, None] * (.62 + .38 * ring + .1 * noise(2))[..., None] * (1.05 - .45 * step(q, .5, 1.))[..., None]
    a = mix(a, np.array([.02, .015, .012])[None, None], crack * .9); return np.clip(a, .01, .8), slope(ring * .5 - crack * 4, .5), np.full((N, N), .85)
def paper(src):
    f = noise(1.5) * .025 + noise(120) * .05; crease = np.zeros((N, N)); crease[N // 2 - 1:N // 2 + 1] = 1; crease[:, N // 3:N // 3 + 2] = 1
    a = np.array([.50, .455, .36])[None, None] * (1 + f)[..., None] * (1 - .25 * wrapped(crease, 1.5))[..., None]
    a = a * (1 - .35 * step(noise(90), 1., 2.))[..., None]; return a, slope(noise(30) * 1.5 - wrapped(crease, 2) * 6, .3), np.full((N, N), .9)
def frost(src):
    h = noise(7) + .6 * noise(2.2); g = np.clip(noise(1.0), 0, 3); a = np.array([.62, .66, .71])[None, None] * (1 + .06 * h + .04 * g)[..., None]
    return np.clip(a, .1, .9), slope(h, .5), np.clip(.7 - .12 * g, .25, 1)
def tin(src):
    scr = strokes(500, 160, 1); a = np.array([.36, .355, .345])[None, None] * (1 + .05 * noise(70) + .12 * scr)[..., None]
    spot = step(noise(22) + .5 * noise(4), 1.7, 2.3); a = mix(a, np.array([.16, .085, .045])[None, None], spot * .85); return a, slope(-scr * .4 + noise(80) * 3, .25), np.clip(.32 + .5 * spot - .06 * scr, .1, 1)
def leather(src):
    c, n, r = src("wood_table_worn"); return toned(c, (.12, .075, .045), .8, .6), n * .4 + slope(noise(3), .12), np.clip(r, .45, .9)
def card(src):
    a, s, r = paper(src); return np.clip(a * np.array([1.05, 1.08, 1.12]), 0, .8), s * .4, r * .9


LAYERS = [birch, moss, boards, door, rust, earth, litter, wool, hide, pine, endgrain, paper, frost, tin, leather, card]


def main(src, out):
    out.mkdir(parents=True, exist_ok=True); get = Source(src)
    color = np.zeros((N * 4, N * 4, 3), np.uint8); detail = np.zeros_like(color)
    for i, f in enumerate(LAYERS):
        a, s, r = f(get); at = np.s_[i // 4 * N:(i // 4 + 1) * N, i % 4 * N:(i % 4 + 1) * N]
        color[at] = (np.clip(a, 0, 1) ** (1 / 2.2) * 255 + .5).astype(np.uint8)
        detail[at] = (np.concatenate([np.clip(s, -1, 1) * .5 + .5, np.clip(r, 0, 1)[..., None]], -1) * 255 + .5).astype(np.uint8)
        print(f.__name__, np.round(a.mean((0, 1)), 3))
    Image.fromarray(color).save(out / "color.jpg", quality=91); Image.fromarray(detail).save(out / "detail.jpg", quality=93, subsampling=0)
    b = Image.open(src / "branch_color.png").convert("RGBA").resize((1024, 512), Image.LANCZOS); b.save(out / "branch.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
