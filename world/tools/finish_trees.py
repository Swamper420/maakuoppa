"""Shrink the renders of bake/bake_trees.gd into the impostor atlas and measure the outline of every kind for the cards.

    python3 -I world/tools/finish_trees.py DIR world/assets/trees
"""
import pathlib, sys
import numpy as np
from PIL import Image, ImageFilter


def main(folder, target):
    pages = len(list(folder.glob("views_1_*.png")))
    big = {k: np.concatenate([np.asarray(Image.open(folder / f"views_{k}_{p}.png").convert("RGBA")).astype(np.float32) / 255 for p in range(pages)]) for k in (1, 2)}
    alpha = big[1][..., 3:]
    half = lambda a: (a[0::2, 0::2] + a[1::2, 0::2] + a[0::2, 1::2] + a[1::2, 1::2]) / 4
    cover = half(alpha)
    for k, name in ((1, "views_color"), (2, "views_shape")):
        value = big[k][..., :3] ** (2.2 if k == 1 else 1)
        mean = half(value * alpha) / np.maximum(cover, 1e-3)
        blurry = lambda a, r: np.stack([np.asarray(Image.fromarray((np.clip(a[..., c], 0, 1) * 255 + .5).astype(np.uint8)).filter(ImageFilter.BoxBlur(r))).astype(np.float32) / 255 for c in range(a.shape[2])], -1)
        spread = blurry(mean * cover, 12) / np.maximum(blurry(cover.copy(), 12), 1 / 255)
        mean = np.where(cover > .02, mean, spread)
        out = np.clip(mean, 0, 1) ** (1 / 2.2 if k == 1 else 1)
        if k == 1:
            out = np.concatenate([out, cover], -1)
        Image.fromarray((out * 255 + .5).astype(np.uint8)).save(target / f"{name}.png")
        if k == 1:
            im = Image.fromarray((out * 255 + .5).astype(np.uint8))
            flat = Image.new("RGB", im.size, (120, 130, 150))
            flat.paste(im, (0, 0), im)
            flat.crop((0, 0, 1024, 4096)).resize((512, 2048)).save(folder / "views_look.png")
    v = np.linspace(0, 1, 512)
    for kind in range(cover.shape[0] // 512):
        cell = cover[kind * 512:kind * 512 + 512, :, 0].reshape(512, 8, 256).max(1)
        wide = np.array([np.abs(np.nonzero(r > .25)[0] - 127.5).max() / 128 if (r > .25).any() else 0 for r in cell])
        best = None
        for x in np.arange(.04, 1.01, .04):
            for y in np.arange(.04, 1.01, .02):
                for z in np.arange(.04, 1.01, .04):
                    line = np.where(v < .5, x + (y - x) * v * 2, y + (z - y) * (v * 2 - 1))
                    miss = np.maximum(wide - line, 0).sum()
                    cost = line.sum() + miss * 14
                    if best is None or cost < best[0]:
                        best = (cost, x, y, z)
        print("Vector3(%.2f, %.2f, %.2f)," % best[1:])


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
