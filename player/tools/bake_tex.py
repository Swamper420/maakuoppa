"""knit, cloth, leather (rg normal, b shade; all procedural) and the skin of the bare hand (Godot XR Tools textures, CC0).  bake_tex.py <xr textures> <out>"""
import sys, numpy as np
from PIL import Image
from scipy import ndimage
XR, OUT = sys.argv[1], sys.argv[2]; rng = np.random.default_rng(11); N = 512
def fb(n, base, oct=4, pers=.5, st=(1, 1)):
    s = np.zeros((n, n), np.float32); a = 1; tot = 0
    for o in range(oct):
        fy, fx = min(base*st[0]*2**o, n), min(base*st[1]*2**o, n); g = rng.uniform(-1, 1, (fy, fx)).astype(np.float32)
        s += a*ndimage.map_coordinates(g, np.meshgrid(np.arange(n)*fy/n, np.arange(n)*fx/n, indexing='ij'), order=3, mode='grid-wrap'); tot += a; a *= pers
    return s/tot
def nrm(h, k):
    gx = (np.roll(h, -1, 1)-np.roll(h, 1, 1))*k; gy = (np.roll(h, -1, 0)-np.roll(h, 1, 0))*k; l = np.sqrt(gx*gx+gy*gy+1); return np.stack([-gx/l*.5+.5, gy/l*.5+.5], -1)
def fuzz(n, count, length, sig=.6):
    """Loose fibres: short curved random strokes, wrapping."""
    im = np.zeros((n, n), np.float32); a = rng.uniform(0, 6.28, count); x, y = rng.uniform(0, n, (2, count)); b = rng.uniform(.3, 1, count); c = rng.normal(0, .10, count)
    for s in range(length):
        np.add.at(im, (y.astype(int) % n, x.astype(int) % n), b*np.sin(np.pi*(s+.5)/length)); x += np.cos(a); y += np.sin(a); a += c
    return ndimage.gaussian_filter(im, sig, mode='wrap')
def put(name, n, shade): Image.fromarray((np.clip(np.concatenate([n, shade[..., None]], -1), 0, 1)*255).astype(np.uint8)).save(f'{OUT}/{name}.png')
# ---- stocking stitch: 14 columns x 18 rows on 80 mm; each stitch is a V of two plump leaves of two-ply yarn
CX, CY = 14, 18; yy, xx = np.mgrid[0:N, 0:N].astype(np.float32); jx, jy = fb(N, 14, 2)*3.0, fb(N, 14, 2)*3.0
u = ((xx+jx)/N*CX) % CX; w = ((yy+jy)/N*CY) % CY; h = np.zeros((N, N), np.float32); ply = np.zeros((N, N), np.float32); rand = rng.uniform(.82, 1.12, (CY, CX, 2))
for side in (0, 1):
    for dy in (-1, 0, 1):
        cx = np.floor(u); fx = u-cx; fy = w-np.floor(w)-dy; row = ((np.floor(w)+dy) % CY).astype(int)
        lx = fx-(.27 if side == 0 else .73); s = 1 if side == 0 else -1
        ang = .42*s; a = (lx*np.cos(ang)+(fy-.5)*.80*np.sin(-ang)); b = (-lx*np.sin(-ang)+(fy-.5)*.80*np.cos(ang))
        r = (a/.225)**2+(b/.70)**2; leaf = np.sqrt(np.clip(1-r, 0, 1))*rand[row, cx.astype(int), side]
        k = leaf > h; h = np.where(k, leaf, h); ply = np.where(k, np.sin((b*9+a*7*s)*2.2+side), ply)
f1 = fuzz(N, 9000, 26); f2 = fuzz(N, 14000, 12, .5)
h2 = ndimage.gaussian_filter(h, 1.3, mode='wrap')+.10*ply*(h > .05)+.16*np.minimum(f1, 1.2)+.08*np.minimum(f2, 1.2)
put('knit', nrm(h2, 3.4), np.clip(.30+.52*ndimage.gaussian_filter(h, 1.0, mode='wrap')+.08*ply*(h > .05)+.16*np.minimum(f1, 1)+.05*fb(N, 6, 4)-.06, 0, 1))
# ---- sarka: fulled wool twill, the weave half gone under the nap. 60 mm per tile
t = np.sin((xx+yy)*2*np.pi/N*40+fb(N, 20, 2)*2.2)*.5+.5; t2 = np.sin((xx*1.0-yy*3.0)*2*np.pi/N*20+fb(N, 20, 2)*2.)*.5+.5; nap = fuzz(N, 26000, 22); nap2 = fuzz(N, 30000, 9, .5); lump = fb(N, 12, 4, .6)
c = .34*t*(.6+.4*t2)+.34*np.minimum(nap, 1.5)+.12*np.minimum(nap2, 1.5)+.34*lump
put('cloth', nrm(c, 2.6), np.clip(.55+.30*(c-c.mean())/c.std()*.42+.10*fb(N, 5, 4), 0, 1))
# ---- leather: grain from the nearest-point cells, creases, wear
M = 512; pts = rng.uniform(0, M, (4200, 2)); from scipy.spatial import cKDTree
p9 = np.concatenate([pts+np.array([a, b])*M for a in (-1, 0, 1) for b in (-1, 0, 1)]); d, _ = cKDTree(p9).query(np.stack([yy.ravel(), xx.ravel()], -1), k=2); cell = np.clip((d[:, 1]-d[:, 0])/3.2, 0, 1).reshape(M, M)
cre = 1-np.clip(np.abs(fb(M, 5, 4, .6))*9, 0, 1); hh = ndimage.gaussian_filter(cell, .8, mode='wrap')*1.0-cre*1.3+fb(M, 60, 2)*.4
put('leather', nrm(hh, 1.5), np.clip(.62+.10*(cell-.5)-.22*cre+.26*fb(M, 7, 5, .6), 0, 1))
# ---- skin: colour with roughness in alpha, normal
c = np.asarray(Image.open(XR+'/caucasian_realistic_baseColor.png').convert('RGB'), np.float32)/255; orm = np.asarray(Image.open(XR+'/hands_occlusionRoughnessMetallic.png').convert('RGB'), np.float32)/255
Image.fromarray((np.concatenate([c, orm[..., 1:2]], -1)*255).astype(np.uint8)).save(OUT+'/skin_c.png'); n = np.asarray(Image.open(XR+'/hands_normal.png').convert('RGB')); n = n.copy(); n[..., 2] = (orm[..., 0]*255).astype(np.uint8); Image.fromarray(n).save(OUT+'/skin_n.png')
