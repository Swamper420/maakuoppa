"""Tiny SDF modelling kit: parts are meshed separately, hidden interiors removed, decimated,
and written with fabric-layer attributes for gear.gdshader."""
import numpy as np, struct, json
from skimage.measure import marching_cubes
from scipy import ndimage
import fast_simplification as fs

F = np.float32
_rng = np.random.default_rng(7)
_noise = _rng.uniform(-1, 1, (32, 32, 32)).astype(F)

def noise(P, scale, off=0.0):
    c = (P * np.asarray(scale, F) + off).T % 32
    return ndimage.map_coordinates(_noise, c, order=1 if len(P) > 400000 else 3, mode='grid-wrap').astype(F) if False else _tri(c)

def _tri(c):
    i = np.floor(c).astype(np.int32); f = (c - i).astype(F); f = f*f*(3-2*f); i %= 32; j = (i+1) % 32
    n = _noise
    def L(a, b, t): return a + (b-a)*t
    x00 = L(n[i[0], i[1], i[2]], n[j[0], i[1], i[2]], f[0]); x10 = L(n[i[0], j[1], i[2]], n[j[0], j[1], i[2]], f[0])
    x01 = L(n[i[0], i[1], j[2]], n[j[0], i[1], j[2]], f[0]); x11 = L(n[i[0], j[1], j[2]], n[j[0], j[1], j[2]], f[0])
    return L(L(x00, x10, f[1]), L(x01, x11, f[1]), f[2])

def fbm(P, scale, oct=3, off=0.0):
    s = np.zeros(len(P), F); a = 0.5; sc = np.asarray(scale, F)
    for o in range(oct):
        s += a * noise(P, sc, off + o*7.3); a *= 0.5; sc = sc * 2.03
    return s

def v(*a): return np.array(a, F)
def length(a): return np.sqrt((a*a).sum(-1))
def smin(a, b, k):
    h = np.clip(0.5 + 0.5*(b-a)/k, 0, 1); return b + (a-b)*h - k*h*(1-h)
def smax(a, b, k): return -smin(-a, -b, k)
def capsule(P, a, b, ra, rb=None):
    rb = ra if rb is None else rb
    ab = b-a; t = np.clip(((P-a)@ab)/max(ab@ab, 1e-9), 0, 1)
    return length(P-a-t[:, None]*ab) - (ra+(rb-ra)*t)
def along(P, a, b):
    ab = b-a; L = np.sqrt(ab@ab); return ((P-a)@ab)/L
def ellipsoid(P, c, r):
    q = (P-c)/r; k = length(q); g = length((P-c)/(r*r)); return k*(k-1)/np.maximum(g, 1e-6)
def box(P, c, h, r=0.0):
    q = np.abs(P-c)-h+r; return length(np.maximum(q, 0))+np.minimum(q.max(-1), 0)-r
def torus(P, c, n, R, r):
    n = n/np.linalg.norm(n); q = P-c; h = q@n; rad = length(q-h[:, None]*n); return np.sqrt((rad-R)**2+h*h)-r
def interp(y, xs, ys): return np.interp(y, xs, ys).astype(F)
def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0, 1); return t*t*(3-2*t)

def cyl_uv(a, b, tile, turns, twist=0.0):
    """angle around axis a->b, distance along it. turns = whole texture repeats per revolution."""
    ax = (b-a)/np.linalg.norm(b-a); ref = v(0, 0, 1) if abs(ax[2]) < 0.8 else v(0, 1, 0)
    e1 = np.cross(ref, ax); e1 /= np.linalg.norm(e1); e2 = np.cross(ax, e1)
    def f(P):
        q = P-a; return np.stack([np.arctan2(q@e1, q@e2)/(2*np.pi)*turns, -(q@ax)/tile], -1), float(turns)
    return f

def planar_uv(ax_u, ax_v, tile):
    def f(P): return np.stack([P@v(*ax_u), P@v(*ax_v)], -1)/tile, 0.0
    return f

def grad(f, P, e=0.0012):
    g = np.stack([f(P+v(e, 0, 0))-f(P-v(e, 0, 0)), f(P+v(0, e, 0))-f(P-v(0, e, 0)), f(P+v(0, 0, e))-f(P-v(0, 0, e))], -1)
    return g/np.maximum(length(g), 1e-9)[:, None]

class Part:
    def __init__(s, name, f, lo, hi, h, tris, layer, col, uv, tint=0.0, metal=0.0, rough=1.0, colf=None, e=None, w=None, hide=0.004, ngeo=None):
        s.__dict__.update(locals())

def evalgrid(f, lo, hi, h):
    n = [int(np.ceil((hi[i]-lo[i])/h))+1 for i in range(3)]
    ax = [lo[i]+np.arange(n[i])*h for i in range(3)]
    out = np.empty(n, F)
    yz = np.stack(np.meshgrid(ax[1], ax[2], indexing='ij'), -1).reshape(-1, 2).astype(F)
    step = max(1, int(600000/len(yz)))
    for i in range(0, n[0], step):
        xs = ax[0][i:i+step]
        P = np.concatenate([np.repeat(xs, len(yz))[:, None].astype(F), np.tile(yz, (len(xs), 1))], 1)
        out[i:i+step] = f(P).reshape(len(xs), n[1], n[2])
    return out

def srgb(c): c = np.asarray(c, F); return np.where(c <= 0.04045, c/12.92, ((c+0.055)/1.055)**2.4)

def build(parts, weights=None, verbose=True):
    """-> dict of arrays. weights(P, part)->(idx Nx4, w Nx4)."""
    out = {k: [] for k in ['pos', 'nrm', 'uv', 'col', 'cus', 'bi', 'bw', 'idx']}; base = 0
    for p in parts:
        g = evalgrid(p.f, p.lo, p.hi, p.h)
        g = np.pad(g, 1, constant_values=0.05)
        V, T, _, _ = marching_cubes(g, 0.0); V = V.astype(F)*p.h + np.asarray(p.lo, F) - p.h; T = T[:, ::-1].astype(np.int64)
        # drop interior
        if p.hide is not None:
            inside = np.zeros(len(V), bool)
            for q in parts:
                if q is not p and q.hide is not None:
                    m = ((V > np.asarray(q.lo)) & (V < np.asarray(q.hi))).all(1)
                    if m.any(): inside[np.where(m)[0][q.f(V[m]) < -p.hide]] = True
            T = T[~inside[T].all(1)]
        if len(T) > p.tris:
            V, T = fs.simplify(V, T.astype(np.uint32), target_reduction=float(1-p.tris/len(T)), agg=4); V = V.astype(F); T = T.astype(np.int64)
        used = np.unique(T); mp = -np.ones(len(V), np.int64); mp[used] = np.arange(len(used)); V = V[used]; T = mp[T]
        N = grad(p.f, V, p.e or p.h*0.8)
        # orient like the field
        fn = np.cross(V[T[:, 1]]-V[T[:, 0]], V[T[:, 2]]-V[T[:, 0]]); s = (fn*N[T].mean(1)).sum(-1)
        if (s < 0).mean() > 0.5: T = T[:, ::-1]
        uv, per = p.uv(V)
        if per > 0:  # split the wrap seam
            u = uv[T, 0]; hi_ = u.max(1); seam = (hi_-u.min(1)) > per/2
            sel = T[seam]; low = uv[sel, 0] < (hi_[seam][:, None]-per/2)
            vv = np.unique(sel[low]); mp = -np.ones(len(V), np.int64); mp[vv] = len(V)+np.arange(len(vv))
            t2 = sel.copy(); t2[low] = mp[sel[low]]; T[seam] = t2
            V = np.concatenate([V, V[vv]]); N = np.concatenate([N, N[vv]]); uv = np.concatenate([uv, uv[vv]+np.array([per, 0])])
        ao = np.ones(len(V), F)
        for d in (0.012, 0.035, 0.08):
            m = np.full(len(V), 9.0, F); Q = V+N*d
            for q in parts:
                if q.hide is None and q is not p: continue
                m = np.minimum(m, np.where(((Q > np.asarray(q.lo)-0.1) & (Q < np.asarray(q.hi)+0.1)).all(1), q.f(Q), 9.0))
            ao *= 1-np.clip((d-m)/d, 0, 1)*0.36
        c = np.tile(np.asarray(p.col, F), (len(V), 1))
        if p.colf is not None: c = p.colf(V, c)
        n = len(V)
        out['pos'].append(V); out['nrm'].append(N); out['uv'].append(uv.astype(F))
        out['col'].append(np.concatenate([srgb(c), ao[:, None]], 1).astype(F))
        out['cus'].append(np.tile(np.array([(p.layer+0.5)/16, p.tint, p.metal, p.rough*0.5], F), (n, 1)))
        bi, bw = (weights(V, p) if weights else (np.zeros((n, 4), F), np.tile(v(1, 0, 0, 0), (n, 1))))
        out['bi'].append(bi.astype(F)); out['bw'].append(bw.astype(F))
        out['idx'].append((T+base).astype(F)); base += n
        if verbose: print('  %-14s v=%d t=%d' % (p.name, n, len(T)))
    return {k: np.concatenate(a) for k, a in out.items()}

def mirror_x(m, bone_map=None):
    r = {k: a.copy() for k, a in m.items()}
    r['pos'][:, 0] *= -1; r['nrm'][:, 0] *= -1; r['idx'] = r['idx'][:, ::-1].copy()
    if bone_map is not None: r['bi'] = np.asarray(bone_map, F)[r['bi'].astype(int)]
    return r

def topk(W):
    i = np.argsort(-W, 1)[:, :4]; w = np.take_along_axis(W, i, 1); w /= np.maximum(w.sum(1, keepdims=True), 1e-9); return i, w

def save(path, m, meta=None):
    m = {k: np.ascontiguousarray(a, F) for k, a in m.items()}
    h = {'arrays': [[k, list(a.shape)] for k, a in m.items()], 'meta': meta or {}}
    j = json.dumps(h).encode(); j += b' '*(-len(j) % 4)
    with open(path, 'wb') as f:
        f.write(struct.pack('<I', len(j))); f.write(j)
        for a in m.values(): f.write(a.tobytes())
    print('->', path, len(m['pos']), 'verts', len(m['idx']), 'tris')
