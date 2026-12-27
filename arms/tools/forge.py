"""Mesh building for arms/. Parts are lists of polygons with smooth-group angles; everything is written as raw arrays
that tools/pack.gd turns into .res meshes (it also bakes occlusion). Units metres, -Z forward, +Y up."""
import json, os, struct
import numpy as np
PINE, SKI, BIRCH, BARK, IRON, METAL, RUBBER, KNIT, CARBON, GLAZE, END, SKIN, PLASTIC, RIME, TORN, RUST = range(16)
TILE = {PINE: 2.6, SKI: 5., BIRCH: 6., BARK: 5., IRON: 4., METAL: 7., RUBBER: 8., KNIT: 7., CARBON: 14., GLAZE: 12., END: 10., SKIN: 14., PLASTIC: 7., RIME: 8., TORN: 9., RUST: 6.}
V = lambda *a: np.array(a, float)
def norm(a): return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
def hexc(h): return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
def rot(axis, a):
    x, y, z = norm(np.array(axis, float)); c, s = np.cos(a), np.sin(a); C = 1 - c
    return np.array([[c + x * x * C, x * y * C - z * s, x * z * C + y * s], [y * x * C + z * s, c + y * y * C, y * z * C - x * s], [z * x * C - y * s, z * y * C + x * s, c + z * z * C]])
def value_noise(seed):
    r = np.random.default_rng(seed); t = r.random((64, 64, 64))
    def f(p, scale):
        q = np.asarray(p) * scale; i = np.floor(q).astype(int); u = q - i; u = u * u * (3 - 2 * u); out = 0
        for dx in (0, 1):
            for dy in (0, 1):
                for dz in (0, 1):
                    w = np.where(dx, u[..., 0], 1 - u[..., 0]) * np.where(dy, u[..., 1], 1 - u[..., 1]) * np.where(dz, u[..., 2], 1 - u[..., 2])
                    out = out + w * t[(i[..., 0] + dx) % 64, (i[..., 1] + dy) % 64, (i[..., 2] + dz) % 64]
        return out * 2 - 1
    return f

class Forge:
    def __init__(s, seed=1):
        s.pos, s.nor, s.uv, s.col, s.meta, s.extra, s.idx, s.n = [], [], [], [], [], [], [], 0
        s.part = 0; s.group = 0; s.layer = PINE; s.tint = V(.5, .5, .5); s.metal = 0.; s.crease = 38.; s.frame = (np.eye(3), np.zeros(3)); s.rng = np.random.default_rng(seed); s.uvoff = None
    def paint(s, layer, tint, metal=0., crease=None):
        s.layer = layer; s.tint = hexc(tint) if isinstance(tint, str) else np.array(tint, float); s.metal = metal
        if crease is not None: s.crease = crease
        return s
    def at(s, origin=(0, 0, 0), basis=None): s.frame = (np.eye(3) if basis is None else basis, np.array(origin, float)); return s
    def grid(s, P, uv=None, closed=True, tints=None, atlas=None, flip=None, crease=None, scale=1.):
        """P: rings x sides x 3. closed: rings close on themselves. uv in metres; default arc lengths."""
        P = np.asarray(P, float); n, m = P.shape[:2]; mm = m + 1 if closed else m
        Q = np.concatenate([P, P[:, :1]], 1) if closed else P
        if uv is None:
            u = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P.mean(1), axis=0), axis=1))]); seg = np.linalg.norm(np.diff(Q, axis=1), axis=2)
            v = np.concatenate([np.zeros((n, 1)), np.cumsum(seg, 1)], 1); per = v[:, -1:].max(); v = v / np.maximum(v[:, -1:], 1e-9) * per
            uv = np.stack([np.repeat(u[:, None], mm, 1), v], 2)
        elif closed and uv.shape[1] == m: uv = np.concatenate([uv, uv[:, :1]], 1)
        off = s.rng.random(2) if s.uvoff is None else s.uvoff
        uv = uv * TILE[s.layer] * scale + off
        i, j = np.meshgrid(np.arange(n - 1), np.arange(mm - 1), indexing="ij"); a = i * mm + j; b = a + 1; c = a + mm; d = c + 1
        F = np.concatenate([np.stack([a, c, b], -1).reshape(-1, 3), np.stack([b, c, d], -1).reshape(-1, 3)])
        X = Q.reshape(-1, 3)
        if flip is None:   # outwards from the middle of each ring
            fc = X[F].mean(1); mid = P.mean(1); r = F[:, 0] // mm; fn = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]]); flip = (fn * (fc - (mid[r] + mid[r + 1]) / 2)).sum() < 0
        if flip: F = F[:, ::-1]
        T = None if tints is None else np.repeat(np.asarray(tints, float).reshape(n, -1, 3), 1, 1)
        if T is not None: T = np.broadcast_to(T, (n, T.shape[1], 3)); T = np.repeat(T, mm, 1) if T.shape[1] == 1 else (np.concatenate([T, T[:, :1]], 1) if closed and T.shape[1] == m else T); T = T.reshape(-1, 3)
        A = None if atlas is None else (np.concatenate([atlas, atlas[:, :1]], 1) if closed and atlas.shape[1] == m else atlas).reshape(-1, 3)
        s.add(X, F, uv.reshape(-1, 2), T, A, weld=True, crease=crease)
    def add(s, X, F, uv, T=None, A=None, weld=True, crease=None):
        """Corner normals: average of the faces round a point that lie within the crease angle, by area."""
        X = np.asarray(X, float); F = np.asarray(F, int); ang = np.cos(np.radians(s.crease if crease is None else crease))
        key = np.round(X * 2e5).astype(np.int64); _, pid = np.unique(key, axis=0, return_inverse=True); pid = pid.reshape(-1)
        fn = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]]); area = np.linalg.norm(fn, axis=1); ok = area > 1e-13; F, fn, area = F[ok], fn[ok], area[ok]; fu = fn / area[:, None]
        around = [[] for _ in range(pid.max() + 1)]
        for f, tri in enumerate(F):
            for k in tri: around[pid[k]].append(f)
        seen = {}; out = []; tris = []
        for f, tri in enumerate(F):
            t = []
            for k in tri:
                near = [g for g in around[pid[k]] if fu[g] @ fu[f] >= ang]; nn = fn[near].sum(0); nn = nn / max(np.linalg.norm(nn), 1e-12); q = (int(k),) + tuple(np.round(nn * 64).astype(int))
                if q not in seen: seen[q] = len(out); out.append((k, nn))
                t.append(seen[q])
            tris.append(t)
        k = np.array([o[0] for o in out]); N = np.array([o[1] for o in out]); R, o = s.frame
        s.pos.append(X[k] @ R.T + o); s.nor.append(N @ R.T); s.uv.append(np.asarray(uv)[k])
        s.col.append(np.broadcast_to(s.tint, (len(k), 3)) if T is None else T[k]); s.meta.append(np.tile([s.layer, s.part + 16 * s.group], (len(k), 1)))
        e = np.zeros((len(k), 4)); e[:, 3] = s.metal
        if A is not None: e[:, :3] = A[k]
        s.extra.append(e); s.idx.append(np.array(tris) + s.n); s.n += len(k)
    def cap(s, ring, layer=None, tint=None, dome=0., center_uv=True, crease=20., atlas=None):
        """Flat or slightly domed end; the texture lies flat on it."""
        old = (s.layer, s.tint)
        if layer is not None: s.layer = layer
        if tint is not None: s.tint = hexc(tint) if isinstance(tint, str) else np.array(tint, float)
        ring = np.asarray(ring, float); c = ring.mean(0); n = norm(np.cross(ring[len(ring) // 3] - ring[0], ring[2 * len(ring) // 3] - ring[0])); x = norm(ring[0] - c); y = np.cross(n, x)
        m = len(ring); X = np.concatenate([ring, [c + n * dome]]); F = np.array([[i, (i + 1) % m, m] for i in range(m)])
        uv = np.stack([(X - c) @ x, (X - c) @ y], 1) * TILE[s.layer] + (.5 if center_uv else 0)
        s.add(X, F, uv, crease=crease, A=atlas); s.layer, s.tint = old
    def loft(s, rings, caps=(True, True), cap_layer=None, cap_tint=None, **k):
        rings = np.asarray(rings, float); s.grid(rings, **k); mid = rings.mean((0, 1))
        for on, r, nxt in ((caps[0], rings[0], rings[1]), (caps[1], rings[-1], rings[-2])):
            if not on: continue
            n = np.cross(r[len(r) // 3] - r[0], r[2 * len(r) // 3] - r[0]); s.cap(r if n @ (r.mean(0) - nxt.mean(0)) > 0 else r[::-1], cap_layer, cap_tint)
    def lathe(s, rows, sides=20, axis=2, caps=(False, False), **k):
        """rows (along, radius); axis 2: along -Z, 1: along +Y, 0: along +X"""
        a = np.arange(sides) * 2 * np.pi / sides; rows = np.asarray(rows, float); R = rows[:, 1][:, None]; c, d = np.cos(a)[None] * R, np.sin(a)[None] * R; l = np.repeat(rows[:, :1], sides, 1)
        P = np.stack([c, d, -l] if axis == 2 else ([c, l, d] if axis == 1 else [l, c, d]), 2)
        al = np.concatenate([[0], np.cumsum(np.hypot(np.diff(rows[:, 0]), np.diff(rows[:, 1])))]); r = max(rows[:, 1].max(), 1e-4)
        uv = np.stack([np.repeat(al[:, None], sides + 1, 1), np.repeat((np.arange(sides + 1) / sides * 2 * np.pi * r)[None], len(rows), 0)], 2); k.setdefault("uv", uv)
        flip = k.pop("flip", None)
        if flip is None: flip = axis != 1
        s.grid(P, flip=flip, **k)
        for on, i, o in ((caps[0], 0, 1), (caps[1], -1, -2)):
            if on and rows[i, 1] > 1e-5:
                r = P[i]; n = np.cross(r[sides // 3] - r[0], r[2 * sides // 3] - r[0]); s.cap(r if n @ (r.mean(0) - P[o].mean(0)) > 0 else r[::-1])
    def tube(s, path, radius, sides=6, caps=(True, True), up=None, twist=0., **k):
        path = np.asarray(path, float); n = len(path); r = np.broadcast_to(np.asarray(radius, float), (n,)); t = norm(np.gradient(path, axis=0)); u = np.array(up if up is not None else ([0, 1, 0] if abs(t[0][1]) < .9 else [1, 0, 0]), float); rings = []
        for i in range(n):   # parallel transport
            u = norm(u - t[i] * (u @ t[i])); w = np.cross(t[i], u); a = np.arange(sides) * 2 * np.pi / sides + twist * i; rings.append(path[i] + (np.cos(a)[:, None] * u + np.sin(a)[:, None] * w) * r[i])
        s.loft(rings, caps, **k)
    def box(s, size, bevel=.002, segs=1, atlas_top=None, **k):
        """Box with rounded edges, along Z. atlas_top (u0, v0, u1, v1): print on the +Y face."""
        x, y, z = np.array(size, float) / 2; b = min(bevel, x * .9, y * .9, z * .9); cs = []
        for cx, cy, a0 in ((x - b, y - b, 0), (b - x, y - b, 90), (b - x, b - y, 180), (x - b, b - y, 270)):
            for a in np.radians(a0 + np.linspace(0, 90, segs + 1)): cs.append((cx, cy, np.cos(a), np.sin(a)))
        cs = np.array(cs); rings = []
        steps = [(-z, b, 0)] + [(-z + b * (1 - np.sin(a)), b * (1 - np.cos(a)), 1) for a in np.radians(np.linspace(0, 90, segs + 1))][1:] ; steps += [(-q[0], q[1], 0) for q in steps[::-1]]
        for zz, inset, _ in steps: rr = b - inset; rings.append(np.stack([cs[:, 0] + cs[:, 2] * rr, cs[:, 1] + cs[:, 3] * rr, np.full(len(cs), zz)], 1))
        s.loft(rings, crease=k.pop("crease", 50), **k)
        if atlas_top:
            u0, v0, u1, v1 = atlas_top; h = y + .00015; c = np.array([[-x + b, h, -z + b], [x - b, h, -z + b], [x - b, h, z - b], [-x + b, h, z - b]]); A = np.array([[u0, v0, 1], [u0, v1, 1], [u1, v1, 1], [u1, v0, 1]], float)
            s.add(c, [[0, 2, 1], [0, 3, 2]], c[:, [2, 0]] * TILE[s.layer], A=A)
    def wrap(s, outline, turns, pitch, r, start=0., axis=2, sides=5, jitter=.25, ends=.012, tints=None, seg=1):
        """Wire wound round a convex outline (points in the plane across the axis) as one tube."""
        O = np.asarray(outline, float); d = np.concatenate([O, O[:1]]); L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(d, axis=0), axis=1))]); m = len(O) * seg; path = []
        off = norm(O - O.mean(0)) * r
        dd = np.concatenate([O + off, O[:1] + off[:1]]); wob = s.rng.normal(0, jitter * pitch, turns + 2)
        for i in range(int(turns * m) + 1):
            t = i / m; f = (t % 1) * L[-1]; x = np.interp(f, L, dd[:, 0]); y = np.interp(f, L, dd[:, 1]); z = start + t * pitch + np.interp(t, np.arange(turns + 2), wob) * .5
            path.append([x, y, z] if axis == 2 else ([z, x, y] if axis == 0 else [x, z, y]))
        path = np.array(path)
        if ends:   # tucked ends
            c = path.mean(0); e0 = path[0] + norm(c - path[0]) * ends * .5; e1 = path[-1] + norm(c - path[-1]) * ends * .5; path = np.concatenate([[e0], path, [e1]])
        s.tube(path, r, sides, **({} if tints is None else {"tints": np.resize(np.asarray(tints), (len(path), 3))}))
    def merge(s, o, R=None, t=(0, 0, 0), group=None, part=None):
        R = np.eye(3) if R is None else R
        for i in range(len(o.pos)):
            s.pos.append(o.pos[i] @ R.T + np.array(t)); s.nor.append(o.nor[i] @ R.T); m = o.meta[i].copy()
            if group is not None or part is not None: m[:, 1] = (part or 0) + 16 * (group or 0)
            s.uv.append(o.uv[i]); s.col.append(o.col[i]); s.meta.append(m); s.extra.append(o.extra[i]); s.idx.append(o.idx[i] - sum(len(p) for p in o.pos[:i]) + s.n); s.n += len(o.pos[i])
        return s
    def save(s, path, ao=.05):
        P, N, U, C, M, E, I = (np.concatenate(a) for a in (s.pos, s.nor, s.uv, s.col, s.meta, s.extra, s.idx))
        # tangents along +U, handed so that cross(N, T) * w runs along +V
        e1, e2 = P[I[:, 1]] - P[I[:, 0]], P[I[:, 2]] - P[I[:, 0]]; d1, d2 = U[I[:, 1]] - U[I[:, 0]], U[I[:, 2]] - U[I[:, 0]]; det = d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1]; k = np.where(np.abs(det) > 1e-14, 1 / np.where(np.abs(det) > 1e-14, det, 1), 0)[:, None]
        t = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * k; b = (e2 * d1[:, :1] - e1 * d2[:, :1]) * k; t, b = norm(t), norm(b); T = np.zeros_like(P); B = np.zeros_like(P)
        for c in range(3): np.add.at(T, I[:, c], t); np.add.at(B, I[:, c], b)
        T = T - N * (T * N).sum(1, keepdims=True); bad = np.linalg.norm(T, axis=1) < 1e-6; T[bad] = np.cross(N[bad], [.31, .74, .6]); T = norm(T); w = np.where((np.cross(N, T) * B).sum(1) < 0, -1., 1.)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "wb") as f:
            f.write(struct.pack("<IIf", len(P), len(I) * 3, ao))
            for a in (P, N, np.concatenate([T, w[:, None]], 1), U, C, M, E): f.write(a.astype("<f4").tobytes())
            f.write(I[:, ::-1].astype("<i4").tobytes())   # Godot fronts are clockwise
        print(f"{os.path.basename(path):24s} {len(I):6d} triangles {len(P):6d} vertices")
def ellipse(cx, cy, rx, ry, sides=16, p=2., a0=0.):
    a = np.arange(sides) * 2 * np.pi / sides + a0; c, d = np.cos(a), np.sin(a); return np.stack([cx + np.sign(c) * np.abs(c) ** (2 / p) * rx, cy + np.sign(d) * np.abs(d) ** (2 / p) * ry], 1)
def smooth(path, n=6):
    """Catmull-Rom"""
    p = np.asarray(path, float); q = np.concatenate([[2 * p[0] - p[1]], p, [2 * p[-1] - p[-2]]]); o = []
    for i in range(len(p) - 1):
        a, b, c, d = q[i:i + 4]
        for t in np.arange(n) / n: o.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(o + [p[-1]])
