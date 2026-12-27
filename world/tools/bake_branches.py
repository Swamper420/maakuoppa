"""Whole branches composed out of scanned twigs, seen from above, and the small growth that pokes through the snow.

    python3 -I world/tools/bake_branches.py CACHE_DIR world/assets/trees

branch_color.png: needles and bark with alpha. branch_shape.png: normal x and y, and how early snow settles.
4096 x 1024. Eight branches of 448 px (0-2 spruce, 3-4 pine, 5 birch, 6 dead wood, 7 juniper), then four barks of 128 px: spruce, pine, birch, grey dead wood.
growth_color.png / growth_shape.png: 1024 x 512, four plants of 256 px: lingonberry, bilberry stems, dry grass, dead twigs.
Grown out of tools/bake_branches.py of biathlon-vr (MIT, same author).
"""
import math, pathlib, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage

W, H, STRIP = 448, 1024, 128
rng = np.random.default_rng(5)
# Left, top, right, bottom and base of the twigs on the 2048 px scans, and how far their axis leans from upright.
FIR = [(620, 800, 1330, 1600, 990, 1588, 0), (1290, 900, 1970, 1705, 1620, 1698, 0), (1325, 75, 1930, 760, 1658, 752, 0), (380, 85, 885, 645, 625, 637, 0)]
PINE = [(55, 70, 470, 910, 277, 905, 0), (1335, 680, 1935, 1080, 1385, 952, 72)]


def load(folder, twigs):
    def part(name):
        path = folder / f"{name}.png"
        return Image.open(path if path.exists() else folder / f"{name}.jpg")
    color, alpha, normal = part("twig_diff").convert("RGB"), part("twig_alpha").convert("L"), part("twig_nor_gl").convert("RGB")
    out = []
    alpha = alpha.point(lambda v: v if v > 20 else 0)
    for l, t, r, b, x, y, lean in twigs:
        reach = int(max(y - t, x - l, r - x) * 1.05)
        size = reach * 2
        box = (x - reach, y - reach, x + reach, y + reach)
        # Only the twig itself: the scan has other things in the corners of the crop.
        cut = np.asarray(alpha.crop((l, t, r, b)))
        parts, _ = ndimage.label(cut > 90)
        sizes = np.bincount(parts.ravel())
        sizes[0] = 0
        keep = parts[min(y - t, b - t - 1) - 14:min(y - t, b - t - 1), max(x - l - 12, 0):x - l + 12]
        own = np.bincount(keep[keep > 0], minlength=2).argmax() if (keep > 0).any() else sizes.argmax()
        cut = np.where(ndimage.binary_dilation(parts == own, iterations=3), cut, 0).astype(np.uint8)
        a = Image.new("L", (size, size))
        a.paste(Image.fromarray(cut), (l - x + reach, t - y + reach))
        out.append(tuple(im.rotate(lean, Image.BICUBIC) for im in (color.crop(box), a, normal.crop(box))) + (reach,))
    return out


shrunk = {}


class Sheet:
    def __init__(self, w=W, h=H):
        self.w, self.h = w, h
        self.color = np.zeros((h, w, 3), np.float32)
        self.alpha = np.zeros((h, w), np.float32)
        self.slope = np.zeros((h, w, 2), np.float32)

    def stamp(self, twig, x, y, angle, length, light, tint):
        color, alpha, normal, reach = twig
        size = max(8, int(length * 2) // 12 * 12)
        key = (id(twig), size)
        if key not in shrunk:
            shrunk[key] = tuple(im.resize((size, size), Image.LANCZOS) for im in (color, alpha, normal))
        color, alpha, normal = shrunk[key]
        turn = lambda im: np.asarray(im.rotate(-math.degrees(angle), Image.BICUBIC)).astype(np.float32) / 255
        a, c, n = turn(alpha), turn(color), turn(normal)
        l, t = int(x - size / 2), int(y - size / 2)
        x0, y0, x1, y1 = max(0, l), max(0, t), min(self.w, l + size), min(self.h, t + size)
        if x1 <= x0 or y1 <= y0:
            return
        cut = np.s_[y0 - t:y1 - t, x0 - l:x1 - l]
        put = np.s_[y0:y1, x0:x1]
        a = a[cut][..., None]
        c = c[cut] ** 2.2 * light * tint
        nx, ny = n[cut][..., 0] * 2 - 1, n[cut][..., 1] * 2 - 1
        s, k = math.sin(angle), math.cos(angle)
        turned = np.stack([nx * k + ny * s, -nx * s + ny * k], -1)
        self.color[put] = self.color[put] * (1 - a) + c * a
        self.slope[put] = self.slope[put] * (1 - a) + turned * a
        self.alpha[put] = np.maximum(self.alpha[put], a[..., 0])

    def lines(self, strokes, color, r):
        """strokes: (x0, y0, x1, y1, width). Round twigs with a lit side."""
        big = Image.new("L", (self.w * 3, self.h * 3))
        pen = ImageDraw.Draw(big)
        for x0, y0, x1, y1, w in strokes:
            pen.line((x0 * 3, y0 * 3, x1 * 3, y1 * 3), fill=255, width=max(1, int(w * 3)))
            q = w * 1.5
            pen.ellipse((x1 * 3 - q, y1 * 3 - q, x1 * 3 + q, y1 * 3 + q), fill=255)
        a = np.asarray(big.resize((self.w, self.h), Image.LANCZOS)).astype(np.float32) / 255
        a = np.clip(a * 1.5, 0, 1)
        grain = np.asarray(Image.fromarray((r.random((self.h // 4, self.w // 4)) * 255).astype(np.uint8)).resize((self.w, self.h))).astype(np.float32) / 255
        k = a[..., None]
        self.color = self.color * (1 - k) + np.array(color, np.float32) * (.6 + .8 * grain[..., None]) * k
        gy, gx = np.gradient(soft(a, 1.2))
        self.slope = self.slope * (1 - k) + np.clip(np.stack([-gx, gy], -1) * 3, -1, 1) * k
        self.alpha = np.maximum(self.alpha, a)


def grow(r, x, y, angle, length, width, strokes, droop=0., fork=(.22, .40), wild=.10, least=1.0, every=26, wide=W, margin=14):
    steps = max(2, int(length / every))
    for i in range(steps):
        angle += r.uniform(-wild, wild) + droop
        nx, ny = x + math.sin(angle) * length / steps, y - math.cos(angle) * length / steps
        w = max(width * (1 - .7 * i / steps), .75)
        if not (margin < nx < wide - margin and ny > margin):
            return
        strokes.append((x, y, nx, ny, w))
        if width > least and i > 0:
            side = 1 if (i % 2) else -1
            grow(r, nx, ny, angle + side * r.uniform(.5, 1.05), length * r.uniform(*fork) * (1 - .45 * i / steps), width * .5, strokes, droop * 1.5, fork, wild, least, every, wide, margin)
        x, y = nx, ny


def spruce(twigs, sheet, seed):
    r = np.random.default_rng(seed)
    axis = lambda t: (W / 2 + math.sin(t * 3 + seed) * 10, H - 6 - t * (H - 120))
    count = 15
    # From underneath to the top: shaded layers first.
    for layer, light in ((0, .42), (1, .70), (2, 1.0)):
        for i in range(count):
            t = (i + r.uniform(-.2, .2)) / count
            if t < .06 + .06 * layer:
                continue
            for side in (-1, 1):
                reach = (W * .47) * min(1, .45 + t * 1.6) * (1 - max(0, t - .35) / .65 * .80) * r.uniform(.78, 1.06) * (1, .86, .62)[layer]
                lean = side * math.radians(r.uniform(48, 66) - 18 * t)
                x, y = axis(max(t, 0))
                steps = max(1, int(reach / 62))
                for k in range(steps):
                    d = reach * (k + .15) / steps
                    size = min(120, reach * .72) * r.uniform(.85, 1.15)
                    tint = np.array([r.uniform(.80, 1.02), r.uniform(.88, 1.04), r.uniform(.85, 1.15)], np.float32)
                    sheet.stamp(twigs[r.integers(4)], x + math.sin(lean) * d, y - math.cos(lean) * d,
                                lean + side * r.uniform(-.25, .3), size, light * r.uniform(.8, 1.1), tint)
        for i in range(12):
            t = i / 12
            x, y = axis(t)
            sheet.stamp(twigs[r.integers(4)], x, y, r.uniform(-.2, .2), 105, light * r.uniform(.85, 1.1), np.ones(3, np.float32))


def pine(twigs, sheet, seed):
    """A bare bough that carries its needles in clumps at the ends of the shoots."""
    r = np.random.default_rng(seed)
    wood, tips = [], []

    def shoot(x, y, angle, length, width, order):
        steps = max(3, int(length / 45))
        for i in range(steps):
            angle += r.uniform(-.13, .13)
            nx, ny = x + math.sin(angle) * length / steps, y - math.cos(angle) * length / steps
            if not (64 < nx < W - 64 and ny > 84):
                break
            wood.append((x, y, nx, ny, max(width * (1 - .6 * i / steps), 1.6)))
            t = (i + 1) / steps
            if order < 2 and t > (.30 if order == 0 else .35) and i < steps - 1:
                for side in (-1, 1):
                    if r.random() < .78:
                        shoot(nx, ny, angle + side * r.uniform(.55, 1.0), length * r.uniform(.24, .42) * (1.15 - .55 * t), width * .5, order + 1)
            if order > 0 and t > .45:
                tips.append((nx, ny, angle))
            x, y = nx, ny
        tips.append((x, y, angle))

    shoot(W / 2, H - 4, r.uniform(-.05, .05), H * .84, 13, 0)
    sheet.lines(wood, (.105, .062, .034), r)
    r.shuffle(tips)
    tips = [tuple(t) for t in tips[:105]]
    for layer, light in ((0, .45), (1, .75), (2, 1.05)):
        for x, y, angle in tips:
            for _ in range(2):
                if y > H * .86:
                    continue
                tint = np.array([r.uniform(.78, 1.0), r.uniform(.92, 1.08), r.uniform(.95, 1.25)], np.float32)
                sheet.stamp(twigs[int(r.random() < .35)], x + r.uniform(-10, 10), y + r.uniform(-6, 26), angle + r.uniform(-.75, .75) * (1.25 - layer * .3), r.uniform(92, 140), light * r.uniform(.8, 1.1), tint)


def birch(sheet, seed):
    r = np.random.default_rng(seed)
    strokes = []
    grow(r, W / 2, H - 4, 0, H - 40, 8, strokes, 0, (.30, .52), .09, .9, 34)
    sheet.lines(strokes, (.070, .045, .036), r)


def dead(sheet, seed):
    r = np.random.default_rng(seed)
    strokes = []
    grow(r, W / 2, H - 4, 0, H * .80, 15, strokes, 0, (.20, .42), .16, 3.0, 44)
    sheet.lines(strokes, (.235, .22, .20), r)


def juniper(twigs, sheet, seed):
    r = np.random.default_rng(seed)
    for layer, light in ((0, .35), (1, .62), (2, .95)):
        for i in range(70):
            t = r.random() ** .8
            x = W / 2 + (r.random() - .5) * W * .62 * (1 - .65 * t)
            y = H - 40 - t * (H - 190)
            lean = (x - W / 2) / W * 1.3 + r.uniform(-.3, .3)
            sheet.stamp(twigs[r.integers(4)], x, y, lean, r.uniform(80, 125), light * r.uniform(.75, 1.1), np.array([.88, .98, 1.18], np.float32))


def soft(a, radius):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(radius))).astype(np.float32) / 255


def field(w, h, cells, r):
    return np.asarray(Image.fromarray((r.random(cells) * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)).astype(np.float32) / 255


def finish(sheet, blur, start, gain, floor, seed):
    """Snow bridges the needles where they are dense and leaves the tips free. Colour is spread under the edge for the mipmaps."""
    r = np.random.default_rng(seed)
    w, h = sheet.w, sheet.h
    dense = soft(sheet.alpha, blur)
    snow = np.clip((dense - start) * gain, 0, 1) * (floor + .55 * field(w, h, (40, 18), r)) * (.70 + .55 * field(w, h, (128, 56), r))
    rim = np.minimum(np.minimum(np.arange(w), np.arange(w)[::-1])[None, :], np.minimum(np.arange(h), np.arange(h)[::-1])[:, None])
    snow *= np.clip(rim / 26, 0, 1)
    snow = soft(np.clip(snow, 0, 1), 2.5)
    gy, gx = np.gradient(soft(snow, 4))
    pillow = np.stack([-gx, gy], -1) * 22
    mixing = np.clip((snow - .35) * 5, 0, 1)[..., None]
    slope = np.clip(sheet.slope * (1 - mixing) + pillow * mixing, -1, 1)
    weight = soft(sheet.alpha, 9)[..., None] + 1e-3
    spread = np.stack([soft(np.clip(sheet.color[..., k] * 2 * sheet.alpha, 0, 1), 9) for k in range(3)], -1) / 2 / weight
    a = sheet.alpha[..., None]
    color = np.concatenate([np.clip(sheet.color * a + spread * (1 - a), 0, 1) ** (1 / 2.2), a], -1)
    return color, np.concatenate([slope * .5 + .5, snow[..., None]], -1)


def barks(cache):
    read = lambda p, box=None: np.asarray((Image.open(p).convert("RGB").crop(box) if box else Image.open(p).convert("RGB")).resize((STRIP, H), Image.LANCZOS)).astype(np.float32) / 255
    fir = lambda n: next((cache / "fir_tree_01").glob(n + ".*"))
    m = cache / "material"
    out = [(read(fir("bark_diff")), read(fir("bark_nor_gl")))]
    # Pine: the scale bark of the foot.
    out.append((read(m / "pine_bark/Diffuse.jpg", (0, 0, 256, 1024)) * np.array([.95, .90, .88]), read(m / "pine_bark/nor_gl.jpg", (0, 0, 256, 1024))))
    # Birch: white paper, dark cracks that the scan of an old bark gives, and thin level scars.
    r = np.random.default_rng(9)
    old = read(m / "tree_bark_03/Diffuse.jpg", (300, 0, 640, 1024))
    bumps = read(m / "tree_bark_03/nor_gl.jpg", (300, 0, 640, 1024))
    luma = old.mean(-1)
    luma = (luma - luma.mean()) / luma.std()
    paper = np.clip(.70 + .05 * luma + .05 * field(STRIP, H, (30, 5), r), 0, 1)
    scars = Image.new("L", (STRIP * 2, H * 2))
    pen = ImageDraw.Draw(scars)
    for _ in range(150):
        x, y, l = r.uniform(-20, STRIP * 2), r.uniform(0, H * 2), r.uniform(10, 60)
        pen.line((x, y, x + l, y + r.uniform(-2, 2)), fill=int(r.uniform(90, 220)), width=int(r.uniform(1, 5)))
    for _ in range(9):
        x, y, l = r.uniform(0, STRIP * 2), r.uniform(0, H * 2), r.uniform(20, 46)
        pen.polygon([(x - l, y), (x, y - l * .7), (x + l, y), (x, y + l * 1.1)], fill=235)
    dark = np.asarray(scars.filter(ImageFilter.GaussianBlur(1.6)).resize((STRIP, H), Image.LANCZOS)).astype(np.float32) / 255
    dark = np.clip(dark * (.75 + .3 * luma), 0, 1)[..., None]
    out.append((paper[..., None] * np.array([1.0, .975, .93]) * (1 - dark) + np.array([.14, .125, .115]) * dark, .5 + (bumps - .5) * .5))
    # Kelo: grey, split, without bark.
    out.append((read(m / "rough_wood/Diffuse.jpg", (0, 0, 420, 1024)), read(m / "rough_wood/nor_gl.jpg", (0, 0, 420, 1024))))
    return out


def growth(cache, fir):
    w, h = 256, 512
    out = []
    r = np.random.default_rng(3)
    # Lingonberry: leathery evergreen leaves in pairs on short stems, still green under the snow.
    s = Sheet(w, h)
    for i in range(15):
        strokes, x, a = [], w / 2 + r.uniform(-34, 34), r.uniform(-.26, .26)
        y, l = h - 4, r.uniform(180, 430)
        n = int(l / 26)
        leaves = []
        for k in range(n):
            a += r.uniform(-.09, .09)
            nx, ny = x + math.sin(a) * l / n, y - math.cos(a) * l / n
            strokes.append((x, y, nx, ny, 2.6))
            if k > n * .25:
                leaves += [(nx, ny, a + side * r.uniform(.6, 1.2)) for side in (-1, 1)]
            x, y = nx, ny
        s.lines(strokes, (.10, .05, .03), r)
        for x, y, a in leaves:
            im = Image.new("L", (w * 2, h * 2))
            L, B = r.uniform(26, 38), r.uniform(12, 17)
            pts = [(x + math.sin(a) * L * (1 - math.cos(t)) / 2 + math.cos(a) * B * math.sin(t) / 2, y - math.cos(a) * L * (1 - math.cos(t)) / 2 + math.sin(a) * B * math.sin(t) / 2) for t in np.linspace(0, 2 * np.pi, 14)]
            ImageDraw.Draw(im).polygon([(p * 2, q * 2) for p, q in pts], fill=255)
            m = np.asarray(im.resize((w, h), Image.LANCZOS)).astype(np.float32)[..., None] / 255
            tone = np.array([.040, .072, .026]) * r.uniform(.6, 1.35) if r.random() > .12 else np.array([.11, .035, .02])
            s.color = s.color * (1 - m) + tone.astype(np.float32) * m
            s.slope = s.slope * (1 - m) + np.array([math.cos(a), math.sin(a)], np.float32) * r.uniform(-.5, .5) * m
            s.alpha = np.maximum(s.alpha, m[..., 0])
    out.append(finish(s, 5, .45, 1.6, .3, 1))
    s = Sheet(w, h)                       # bilberry: bare angular green-brown stems
    strokes = []
    for i in range(13):
        grow(r, w / 2 + r.uniform(-50, 50), h - 3, r.uniform(-.4, .4), r.uniform(230, 480), 3.2, strokes, 0, (.25, .5), .22, .8, 30, w, 8)
    s.lines(strokes, (.060, .058, .030), r)
    out.append(finish(s, 4, .5, 1.2, .2, 2))
    s = Sheet(w, h)                       # grass: bleached straws bent by the first snow
    strokes = []
    for i in range(34):
        x, y, a, l = w / 2 + r.uniform(-40, 40), h - 3, r.uniform(-.35, .35), r.uniform(200, 500)
        bend = r.uniform(-.09, .09)
        for k in range(12):
            nx, ny = x + math.sin(a) * l / 12, y - math.cos(a) * l / 12
            strokes.append((x, y, nx, ny, 2.2 * (1 - k / 16)))
            a += bend * (k / 6)
            x, y = nx, ny
    s.lines(strokes, (.30, .235, .135), r)
    out.append(finish(s, 4, .5, 1.2, .2, 3))
    s = Sheet(w, h)                       # dead twigs
    strokes = []
    for i in range(3):
        grow(r, w / 2 + r.uniform(-20, 20), h - 3, r.uniform(-.5, .5), r.uniform(340, 480), 5, strokes, 0, (.3, .55), .2, 1.2, 34, w, 8)
    s.lines(strokes, (.085, .065, .052), r)
    out.append(finish(s, 4, .5, 1.2, .2, 4))
    return out


def save(parts, path_c, path_s):
    color = np.concatenate([p[0] for p in parts], 1)
    shape = np.concatenate([p[1] for p in parts], 1)
    Image.fromarray((np.clip(color, 0, 1) * 255 + .5).astype(np.uint8)).save(path_c)
    Image.fromarray((np.clip(shape, 0, 1) * 255 + .5).astype(np.uint8)).save(path_s)


def main(cache, target):
    fir, needles = load(cache / "fir_tree_01", FIR), load(cache / "pine_tree_01", PINE)
    parts = []
    for i in range(8):
        s = Sheet()
        print("sheet", i, flush=True)
        if i < 3:
            spruce(fir, s, i + 1)
            parts.append(finish(s, 13, .22, 1.9, .62, i))
        elif i < 5:
            pine(needles, s, 20 + i)
            parts.append(finish(s, 11, .30, 1.9, .50, i))
        elif i == 5:
            birch(s, 41)
            parts.append(finish(s, 3, .25, 1.5, .25, i))
        elif i == 6:
            dead(s, 46)
            parts.append(finish(s, 3, .25, 1.5, .30, i))
        else:
            juniper(fir, s, 50)
            parts.append(finish(s, 12, .30, 1.8, .50, i))
    for c, n in barks(cache):
        c = np.concatenate([c, np.ones((H, STRIP, 1), np.float32)], -1)
        n = n.copy()
        n[..., 2] = 0
        parts.append((c, n))
    save(parts, target / "branch_color.png", target / "branch_shape.png")
    save(growth(cache, fir), target / "growth_color.png", target / "growth_shape.png")
    # To look at.
    im = Image.open(target / "branch_color.png")
    flat = Image.new("RGB", im.size, (120, 130, 150))
    flat.paste(im, (0, 0), im)
    flat.resize((2048, 512)).save(cache.parent / "branch_look.png")
    im = Image.open(target / "growth_color.png")
    flat = Image.new("RGB", im.size, (170, 175, 185))
    flat.paste(im, (0, 0), im)
    flat.save(cache.parent / "growth_look.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
