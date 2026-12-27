"""Packs four CC0 scans into machines/textures/wear.png. usage: pack_wear.py <dir with unpacked ambientCG 1K zips> <out.png>
R scuffs (SurfaceImperfections003), G frozen droplets (SurfaceImperfections012), B brushed scratches (Metal009), A frost clumps (Snow006)"""
import sys
import numpy as np
from PIL import Image
d, out = sys.argv[1], sys.argv[2]
def ch(p, lo=1, hi=99):
    a = np.asarray(Image.open(f"{d}/{p}").convert("L").resize((512, 512), Image.LANCZOS), float)
    l, h = np.percentile(a, lo), np.percentile(a, hi)
    return np.clip((a - l) / (h - l), 0, 1)
r = ch("SurfaceImperfections003/SurfaceImperfections003_1K-JPG_Opacity.jpg")
g = ch("SurfaceImperfections012/SurfaceImperfections012_1K-JPG_Opacity.jpg")
b = ch("Metal009/Metal009_1K-JPG_Roughness.jpg")
a = ch("Snow006/Snow006_1K-JPG_Displacement.jpg")
Image.fromarray((np.stack([r, g, b, a], -1) * 255).astype(np.uint8), "RGBA").save(out)
