"""tex/noise.png: R soft cloud, G ice ferns, B fine grain. Tiles."""
import numpy as np, sys
from PIL import Image
from scipy import ndimage
rng = np.random.default_rng(5); N = 256
def fb(base, oct=5, pers=.55, seed=0):
    s = np.zeros((N, N)); a = 1; t = 0
    for o in range(oct):
        f = base*2**o
        if f > N: break
        g = rng.uniform(-1, 1, (f, f)); c = np.arange(N)*f/N
        s += a*ndimage.map_coordinates(g, np.meshgrid(c, c, indexing='ij'), order=3, mode='grid-wrap'); t += a; a *= pers
    return s/t
def norm(x): lo, hi = np.percentile(x, [1, 99]); return np.clip((x-lo)/(hi-lo), 0, 1)
soft = norm(fb(4))
w = fb(5, 3)*26; w2 = fb(5, 3)*26
r = 1-np.abs(fb(9, 4, .6))*3.2; yy, xx = np.meshgrid(np.arange(N), np.arange(N), indexing='ij')
fern = ndimage.map_coordinates(r, [yy+w, xx+w2], order=1, mode='grid-wrap')
Image.fromarray((np.stack([soft, norm(fern)**1.6, norm(fb(48, 2))], -1)*255).astype(np.uint8)).save(sys.argv[1])
