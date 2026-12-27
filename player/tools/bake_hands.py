"""Mittens (own model) and bare hands (Godot XR Tools hand, CC0) on one skeleton.  bake_hands.py <xr-tools hands dir> <out dir>
Modelled in the frame of the XR Tools skeleton (right hand: fingers -Z, palm -X, thumb +Y), written in the frame of core/item.gd
(fingers -Z, palm -Y, thumb -X, origin in the palm). The left hand is the mirror image."""
import json, sys, os, base64
from sdflib import *
XR, OUT = sys.argv[1], sys.argv[2]; os.makedirs(OUT, exist_ok=True)
H = json.load(open(os.path.dirname(os.path.abspath(__file__))+'/hands.json'))
J = {b['name'][:-2]: v(*b['g']) for b in H['right']}
FING = ['Index', 'Middle', 'Ring', 'Little', 'Thumb']
def chain(f): return [J[f+'_'+x] for x in (['Metacarpal', 'Proximal', 'Distal', 'Tip'] if f == 'Thumb' else ['Proximal', 'Intermediate', 'Distal', 'Tip'])]
CH = {f: chain(f) for f in FING}; MC = {f: J[f+'_Metacarpal'] for f in FING}
ORG = v(-.017, 0, -.050)                                             # palm skin, middle
def out_frame(P): Q = P-ORG if P.ndim == 2 else P; return np.stack([-Q[:, 1], Q[:, 0], Q[:, 2]], -1).astype(F)
def out_dir(P): return np.stack([-P[:, 1], P[:, 0], P[:, 2]], -1).astype(F)
def p1(p): return out_frame(p[None])[0]

# ---------------------------------------------------------------- bones: palm, then three for each finger, then cuff
names = ['palm']+[f'{f}_{k}' for f in FING for k in range(3)]+['cuff']
class Bone: pass
bones = []
def frame(d, down):
    z = -d/np.linalg.norm(d); y = -(down-z*(down@z)); y /= np.linalg.norm(y); x = np.cross(y, z); return np.stack([x, y, z], 1)
G = [(np.eye(3), v(0, 0, 0))]; par = [-1]
for fi, f in enumerate(FING):
    j = [p1(q) for q in CH[f]]
    down = v(0, -1, 0) if f != 'Thumb' else v(.80, -.60, 0)
    for k in range(3):
        G.append((frame(j[k+1]-j[k], down), j[k])); par.append(0 if k == 0 else len(G)-2)
WR = p1(v(0, 0, .010)); G.append((np.eye(3), WR)); par.append(0)
def local(i):
    R, t = G[i]
    if par[i] < 0: return R, t
    Rp, tp = G[par[i]]; return Rp.T@R, Rp.T@(t-tp)
def meta():
    o = []
    for i, n in enumerate(names):
        R, t = local(i); o.append({'name': n, 'parent': par[i], 'pos': [float(x) for x in t], 'basis': [float(x) for x in R.T.ravel()]})   # columns
    return {'bones': o}

# ---------------------------------------------------------------- mitten
R = {'Index': (.0185, .0165, .0155, .0140), 'Middle': (.0190, .0176, .0166, .0150), 'Ring': (.0190, .0172, .0162, .0146), 'Little': (.0178, .0162, .0150, .0136), 'Thumb': (.0235, .0200, .0178, .0160)}
def digit(P, f, g=0.0):
    j = CH[f]; r = R[f]; d = np.full(len(P), 9., F)
    for i in range(3):
        a, b = j[i], j[i+1]
        if i == 2: b = b+(b-a)/np.linalg.norm(b-a)*.004
        d = smin(d, capsule(P, a, b, r[i], r[i+1])-g, .006)
    return d
def back(P):
    d = np.full(len(P), 9., F)
    for f in FING[:4]: d = smin(d, capsule(P, MC[f]+v(-.004, 0, .006), CH[f][0], .0205, .0185), .016)
    d = smin(d, capsule(P, MC['Thumb']+v(-.002, -.010, .004), CH['Thumb'][1], .0235, .0215), .020)
    d = smin(d, ellipsoid(P, v(-.014, -.020, -.028), v(.017, .026, .036)), .014)
    d = smin(d, ellipsoid(P, v(-.002, .002, .024), v(.031, .037, .040)), .018)
    return d
def bag(P):
    d = np.full(len(P), 9., F)
    for f in FING[1:4]: d = smin(d, digit(P, f), .020)
    for a, b in (('Middle', 'Ring'), ('Ring', 'Little')):        # no fingers show: the wool spans them
        A, B = CH[a], CH[b]; r = [(R[a][i]+R[b][i])*.5-.0008 for i in range(4)]; tip = [(c[3]-c[2])/np.linalg.norm(c[3]-c[2])*.002 for c in (A, B)]
        for i in range(4): d = smin(d, capsule(P, A[i]+tip[0]*(i == 3), B[i]+tip[1]*(i == 3), r[i]), .010)
        for i in range(3): d = smin(d, capsule(P, (A[i]+B[i])/2, (A[i+1]+B[i+1])/2, r[i], r[i+1]), .010)
    return d
def folds(P): return fbm(P, (52, 52, 30), 2)*.0030+fbm(P, (120, 120, 90), 2, 4.)*.0010
def mitten(P):
    d = smin(back(P), bag(P), .012); d = smin(d, digit(P, 'Index'), .0055); d = smin(d, digit(P, 'Thumb'), .008)
    return d+folds(P)
def wrist_r(z): return interp(z, [.020, .035, .050, .075, .100, .112, .118], [.0400, .0385, .0390, .0415, .0440, .0450, .0425])
def ribs(P):
    q = np.sqrt((P[:, 0]/.82)**2+P[:, 1]**2); a = np.arctan2(P[:, 1], P[:, 0]/.82)
    d = (q-wrist_r(P[:, 2])-.0010*np.cos(a*26))*.85+fbm(P, (40, 40, 60), 2)*.0030
    d = smax(d, np.abs(P[:, 2]-.070)-.048, .004)
    return smax(d, -(np.maximum(q-.036, .094-P[:, 2])), .002)       # hollow where the arm goes in
SKR = {f: tuple(x-.003 for x in R[f]) for f in FING}
def weights(V, p):
    n = len(V); W = np.zeros((n, len(names)), F)
    if p.name == 'cuff':
        s = smooth(.022, .050, V[:, 2]); W[:, 0] = 1-s; W[:, -1] = s; return topk(W)
    D = np.stack([np.minimum(digit(V, f), capsule(V, MC[f], CH[f][0], .017, .0165)) for f in FING], 1)
    # the common bag of three fingers shares its bend, so its weights run smoothly across; index and thumb move alone
    e = np.exp(-(D-D.min(1, keepdims=True))/.0045); e /= e.sum(1, keepdims=True)
    for fi, f in enumerate(FING):
        j = CH[f]; ids = [1+fi*3+k for k in range(3)]; rest = np.ones(n, F)
        for k in (2, 1, 0):
            ax = j[k+1]-j[k]
            if k > 0: ax = ax/np.linalg.norm(ax)+(j[k]-j[k-1])/np.linalg.norm(j[k]-j[k-1])
            half = .012 if k > 0 else (.024 if f == 'Thumb' else .017)
            s = smooth(-half, half, along(V, j[k], j[k]+ax)); W[:, ids[k]] += e[:, fi]*rest*s; rest = rest*(1-s)
        W[:, 0] += e[:, fi]*rest
    c = smooth(.020, .050, V[:, 2]); W *= (1-c)[:, None]; W[:, -1] += c
    return topk(W)

# UV: knitting runs around each finger and around the hand. 80 mm of knit per tile. Region per triangle, vertices split at the borders.
TILE = .080
def region(V):
    a, b, c = digit(V, 'Index'), digit(V, 'Thumb'), np.minimum(back(V), bag(V))
    # a finger starts where it leaves the hand
    ia = along(V, CH['Index'][0], CH['Index'][1]) > .012; ib = along(V, CH['Thumb'][0], CH['Thumb'][1]) > .030
    r = np.zeros(len(V), int); r[(a < c+.001) & (a < b) & ia] = 1; r[(b < c+.001) & (b < a) & ib] = 2; return r
UVF = [cyl_uv(v(-.002, 0, .1), v(.004, 0, -.2), TILE, 3), cyl_uv(CH['Index'][0], CH['Index'][2], TILE, 1), cyl_uv(CH['Thumb'][0], CH['Thumb'][2], TILE, 1)]
def reuv(m):
    P, T = m['pos'], m['idx'].astype(np.int64); r = region(P[T].reshape(-1, 3)).reshape(-1, 3); r = np.sort(r, 1)[:, 1]
    keep = {k: [] for k in m if k != 'idx'}; idx = []; base = 0
    for q in range(3):
        t = T[r == q]
        if not len(t): continue
        uv, per = UVF[q](P); u = uv[t, 0]; hi = u.max(1); low = (u < hi[:, None]-per/2)
        key = t*2+low; uq, inv = np.unique(key, return_inverse=True); vi = uq//2; lo = (uq % 2)[:, None]
        for k in keep: keep[k].append(m[k][vi] if k != 'uv' else (uv[vi]+np.concatenate([lo*per, lo*0], 1)).astype(F))
        idx.append(inv.reshape(-1, 3)+base); base += len(uq)
    o = {k: np.concatenate(a) for k, a in keep.items()}; o['idx'] = np.concatenate(idx).astype(F); return o

def patch(V):
    """Signed distance-like border of the leather facing: palm, inside of the fingers and the thumb. Positive on leather."""
    best = np.full(len(V), 9., F); m = np.zeros(len(V), F)
    for f in FING:
        j = CH[f]
        for i in range(3):
            d = capsule(V, j[i], j[i+1], .012); k = d < best; best = np.minimum(best, d)
            t = np.clip(((V-j[i])@(j[i+1]-j[i]))/((j[i+1]-j[i])@(j[i+1]-j[i])), 0, 1); c = j[i][None]+t[:, None]*(j[i+1]-j[i])
            if f == 'Thumb': n = v(-.62, -.60, 0); n = n/np.linalg.norm(n); s = (V-c)@n+.001
            else: s = c[:, 0]-V[:, 0]+.0005
            m = np.where(k, s, m)
    pal = -(V[:, 0]+.006); z = V[:, 2]
    w = smooth(-.060, -.082, z); m = pal*(1-w)+m*w if True else m
    th = smooth(.022, .036, V[:, 1]); m2 = np.where(digit(V, 'Thumb') < digit(V, 'Index'), 1, 0)*th
    q = (V-CH['Thumb'][1])@(v(-.62, -.60, 0)/np.linalg.norm(v(-.62, -.60, 0)))+.002; m = m*(1-m2)+q*m2
    return np.minimum(m, .022-z)
def scar(m):      # custom: r leather border +-10 mm, g distance along the arm, b part (0 hand, 1 ribbing), a curvature-ish wear
    P = m['_P']; n = len(P); c = np.zeros((n, 4), F)
    c[:, 0] = np.clip(patch(P)/.020+.5, 0, 1); c[:, 1] = np.clip((P[:, 2]+.21)/.34, 0, 1); c[:, 2] = m['cus'][:, 1]
    k = np.full(n, 9., F)
    for f in FING: k = np.minimum(k, length(P-CH[f][3])-.020)
    for f in FING[:4]: k = np.minimum(k, length(P-(CH[f][0]+v(.018, 0, 0)))-.004)
    c[:, 3] = 1-smooth(0, .016, k); m['cus'] = c; return m
lo, hi = v(-.065, -.095, -.215), v(.065, .125, .125)
print('mitten')
hand = build([Part('hand', mitten, lo, hi, .00165, 5200, 0, (1, 1, 1), lambda P: (P[:, :2], 0.0), hide=None)], weights)
hand['_P'] = hand['pos'].copy(); hand = reuv(hand)
CUV = cyl_uv(v(0, 0, .1), v(0, 0, -.1), TILE, 3)
cuf = build([Part('cuff', ribs, lo, hi, .0019, 1500, 0, (1, 1, 1), CUV, tint=1.0, hide=None)], weights); cuf['_P'] = cuf['pos'].copy()
def join(a, b): o = {k: np.concatenate([a[k], b[k]]) for k in a if k != 'idx'}; o['idx'] = np.concatenate([a['idx'], b['idx']+len(a['pos'])]); return o
m = scar(join(hand, cuf)); del m['_P']
def ship(name, m):
    m['pos'] = out_frame(m['pos']); m['nrm'] = out_dir(m['nrm'])
    save(f'{OUT}/{name}_r.bin', m, meta()); save(f'{OUT}/{name}_l.bin', mirror_x(m), meta())
ship('mitten', m)

# ---------------------------------------------------------------- bare hand
g = json.load(open(XR+'/model/hand_r.gltf')); buf = base64.b64decode(g['buffers'][0]['uri'].split(',')[1])
def acc(i):
    a = g['accessors'][i]; bv = g['bufferViews'][a['bufferView']]; t = {5121: np.uint8, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}[a['componentType']]
    n = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4, 'MAT4': 16}[a['type']]; off = bv.get('byteOffset', 0)+a.get('byteOffset', 0)
    x = np.frombuffer(buf, t, a['count']*n, off).reshape(-1, n).astype(np.float64); return x/{5121: 255, 5123: 65535}[a['componentType']] if a.get('normalized') else x
pr = g['meshes'][0]['primitives'][0]; at = pr['attributes']; P, N, U, JI, JW = [acc(at[k]) for k in ('POSITION', 'NORMAL', 'TEXCOORD_0', 'JOINTS_0', 'WEIGHTS_0')]; T = acc(pr['indices']).astype(int).reshape(-1, 3)
sk = g['skins'][0]; jn = [g['nodes'][k]['name'] for k in sk['joints']]; print(jn[:4], P.min(0), P.max(0))
mp = []
for n in jn:
    f, _, k = n.replace('_R', '').partition('_')
    ks = ['Metacarpal', 'Proximal', 'Distal'] if f == 'Thumb' else ['Proximal', 'Intermediate', 'Distal']
    mp.append(1+FING.index(f)*3+ks.index(k) if f in FING and k in ks else 0)
mp = np.array(mp); W = np.zeros((len(P), len(names)))
for c in range(4): np.add.at(W, (np.arange(len(P)), mp[JI[:, c].astype(int)]), JW[:, c])
P = P.astype(F); bi, bw = topk(W.astype(F))
# frost: how close to the finger tips (r), nails do not take it; g which finger (index 0 .. thumb 1)
tip = np.stack([capsule(P, CH[f][1]*.5+CH[f][2]*.5, CH[f][3], .001) for f in FING], 1); fi = tip.argmin(1)
s = np.stack([np.clip(((P-CH[f][0])@(CH[f][3]-CH[f][0]))/((CH[f][3]-CH[f][0])@(CH[f][3]-CH[f][0])), 0, 1) for f in FING], 1)[np.arange(len(P)), fi]
near = 1-smooth(.012, .022, tip.min(1)); c = np.zeros((len(P), 4), F); c[:, 0] = s*near; c[:, 1] = fi/4.; c[:, 3] = np.clip((P[:, 2]+.21)/.34, 0, 1)
b = {'pos': P, 'nrm': N.astype(F), 'uv': U.astype(F), 'col': np.ones((len(P), 4), F), 'cus': c, 'bi': bi.astype(F), 'bw': bw.astype(F), 'idx': T.astype(F)}
ship('bare', b)
