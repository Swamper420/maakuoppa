#!/usr/bin/env python3
"""Bakes ui/paper/grain.png: tileable paper fibre (R) and pencil tooth (G), both around 0.5. numpy, scipy, pillow."""
import numpy as np, sys
from scipy.ndimage import gaussian_filter
from PIL import Image
N = 512; rng = np.random.default_rng(7)
norm = lambda a: (a - a.mean()) / a.std()
g = lambda s: norm(gaussian_filter(rng.standard_normal((N, N)), s, mode="wrap"))
fib = np.zeros((N, N))
for _ in range(2600):  # short curved fibres
    x, y, a = rng.random(3) * [N, N, 2 * np.pi]; v = rng.normal(); c = rng.normal() * .04
    for _ in range(int(rng.integers(8, 34))):
        fib[int(y) % N, int(x) % N] += v; x += np.cos(a); y += np.sin(a); a += c
fib = norm(gaussian_filter(fib, .7, mode="wrap"))
paper = norm(g(40) * .6 + fib * .7 + g(.8) * .4)
tooth = norm(g(.9) + g(1.8) * .8 + fib * .3)
im = np.stack([paper, tooth, np.zeros((N, N))], -1) * .14 + .5
Image.fromarray((im.clip(0, 1) * 255).astype("uint8")).save(sys.argv[1] if len(sys.argv) > 1 else "paper/grain.png")
