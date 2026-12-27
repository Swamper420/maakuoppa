"""Textures of the scanned boulders, stumps and trunk as arrays of 4 x 2 layers of 512 px.   python3 -I world/tools/bake_things.py CACHE_DIR world/assets/things"""
import pathlib, sys
import numpy as np
from PIL import Image

SIZE = 512
LAYERS = ["boulder_01", "rock_moss_set_01", "tree_stump_01", "tree_stump_02", "dead_tree_trunk_02"]


def main(cache, target):
    color = np.zeros((SIZE * 2, SIZE * 4, 3), np.uint8)
    detail = np.full_like(color, 128)
    for i, name in enumerate(LAYERS):
        folder = cache / name / "textures"
        pick = lambda key: next(p for p in folder.iterdir() if key in p.name)
        at = np.s_[i // 4 * SIZE:(i // 4 + 1) * SIZE, i % 4 * SIZE:(i % 4 + 1) * SIZE]
        read = lambda p: np.asarray(Image.open(p).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS))
        color[at] = read(pick("_diff"))
        n, arm = read(pick("_nor_gl")), read(pick("_arm" if any("_arm" in p.name for p in folder.iterdir()) else "_rough"))
        detail[at] = np.stack([n[..., 0], n[..., 1], arm[..., 1]], -1)
        print(name, color[at].mean((0, 1)))
    Image.fromarray(color).save(target / "color.png")
    Image.fromarray(detail).save(target / "detail.png")


main(pathlib.Path(sys.argv[1]), pathlib.Path(sys.argv[2]))
