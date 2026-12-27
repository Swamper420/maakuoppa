#!/usr/bin/env python3
"""Second half: turns the renders of plates.gd into pen drawings. ink.py IN_DIR OUT_DIR [name …]
White with the ink in alpha, cropped, longest side 1024. Outline heavy, inner edges fine, dark parts and shade in ruled hatching."""
import sys, glob, os, json
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, maximum_filter, minimum_filter, binary_opening
src, out, only = sys.argv[1], sys.argv[2], sys.argv[3:]
where = json.load(open(src + '/anchors.json')); kept = src + '/kept.json'
anchors = json.load(open(kept)) if os.path.exists(kept) else {}
for p in sorted(glob.glob(src + "/*_n.png")):
    name = os.path.basename(p)[:-6]
    if (only and name not in only) or name not in where: continue
    n = np.asarray(Image.open(p).convert("RGBA"), float) / 255
    d = np.asarray(Image.open(p[:-6] + "_d.png").convert("RGBA"), float) / 255
    solid = n[..., 3] > .5
    nv = n[..., :3] * 2 - 1
    nv[~solid] = 0
    z = np.where(solid, d[..., 0] + d[..., 1] / 255, 2.0)
    tone = np.where(solid, d[..., 2], 1.0)
    N = n.shape[0]
    rng = lambda a, s: maximum_filter(a, s) - minimum_filter(a, s)
    # outline: solid against nothing, or a step in depth
    dz = z - 0  # plane-corrected step: second difference
    lap = lambda a: np.maximum(abs(np.roll(a, 1, 0) + np.roll(a, -1, 0) - 2 * a), abs(np.roll(a, 1, 1) + np.roll(a, -1, 1) - 2 * a))
    step = np.clip((lap(np.minimum(z, 1.2)) - .006) / .012, 0, 1) * maximum_filter(solid, 3)
    sil = rng(solid.astype(float), 3)
    crease = np.clip((sum(rng(gaussian_filter(nv[..., i], .6), 3) ** 2 for i in range(3)) ** .5 - .42) / .4, 0, 1) * solid
    edge_tone = np.clip((rng(gaussian_filter(tone, .8), 3) - .10) / .15, 0, 1) * solid
    ink = np.maximum.reduce([gaussian_filter(maximum_filter(sil, 5), .9), gaussian_filter(maximum_filter(step, 3), .8) * .95, gaussian_filter(crease, .7) * .85, gaussian_filter(edge_tone, .8) * .5])
    # light from the upper left; ruled hatching at 45 degrees where it is dark
    lit = nv @ (np.array([-.55, .65, .52]) / np.linalg.norm([-.55, .65, .52]))
    shade = np.where(solid, np.clip(.55 - lit, 0, 1.3), 0)
    yy, xx = np.mgrid[0:N, 0:N]
    pitch = 13.0
    def rule(a, width): 
        f = abs(((a / pitch) % 1) - .5) * pitch
        return np.clip((width - f) + .5, 0, 1)
    s = gaussian_filter(shade, 2)
    h = rule((xx + yy) * .7071, np.clip(s * 3.2 - .5, -1, 2.2)) * (s > .22) * .62
    h = np.maximum(h, rule((xx - yy) * .7071, np.clip(s * 3.2 - 2.2, -1, 1.6)) * (s > .75) * .55)
    a = np.clip(np.maximum(ink, h * solid), 0, 1)
    ys, xs = np.where(a > .05); m = 6
    y0, x0 = max(ys.min() - m, 0), max(xs.min() - m, 0); wh = (min(xs.max() + m, N) - x0, min(ys.max() + m, N) - y0)
    anchors[name] = {k: [round((v[0] * N - x0) / wh[0], 4), round((v[1] * N - y0) / wh[1], 4)] for k, v in where[name].items()}
    a = a[max(ys.min() - m, 0):ys.max() + m, max(xs.min() - m, 0):xs.max() + m]
    im = Image.fromarray((a * 255).astype(np.uint8))
    k = 1024 / max(im.size); im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    rgba = Image.merge("RGBA", [Image.new("L", im.size, 255)] * 3 + [im]); rgba.save(f"{out}/{name}.png"); print(name, im.size)
    prev = Image.new("RGB", im.size, "#d8d3c4"); prev.paste(Image.new("RGB", im.size, "#23231f"), mask=im); prev.save(f"{src}/prev_{name}.png")

json.dump(anchors, open(kept, "w"))
with open(os.path.join(out, "..", "anchors.gd"), "w") as f:
    f.write("extends RefCounted\n## Written by ui/tools/ink.py: where the named parts are in each plate, 0..1.\n\nconst AT := {\n")
    for n in sorted(anchors): f.write('\t"%s": {%s},\n' % (n, ", ".join('"%s": Vector2(%s, %s)' % (k, *v) for k, v in anchors[n].items())))
    f.write("}\n")
