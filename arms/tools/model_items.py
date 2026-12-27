#!/usr/bin/env python3
"""Everything loose that Pekka eats, carries or salvages, and the skillet. usage: model_items.py RAW_DIR, then pack.gd.
Names and sizes as in loose.gd. Long things lie along Z with the end that leaves the fist (the bitten one) at -Z: only that way the
grip is mirrored for the left hand. <kind>_<n> is the thing after n bites. Part 3: wet skin (berries, lenses), part 4: waxy leaves, see arms.gdshader."""
import sys; from forge import *
OUT = sys.argv[1]; ONLY = sys.argv[2:]; vn = value_noise(7); TAU = 2 * np.pi
CU, CU_OX = hexc("c07a4c"), hexc("6b4636"); mix = lambda a, b, t: np.asarray(a) + (np.asarray(b) - np.asarray(a)) * np.asarray(t)
def aim(d, roll=0.):
    """Basis whose +Y runs along d"""
    y = norm(np.array(d, float)); x = norm(np.cross(y, [.31, .2, .93])); return np.stack([x, y, np.cross(x, y)], 1) @ rot((0, 1, 0), roll)
def copper(n, seed): r = np.random.default_rng(seed); a = np.cumsum(r.normal(0, .25, n)); a = (a - a.min()) / max(np.ptp(a), 1e-6); return mix(CU, CU_OX, np.clip(a * 1.3 - .4, 0, 1)[:, None])
def decal(f, P, uv, layer, tint, up):
    """A printed patch: P rows x columns x 3, first row the top of the text, columns along the line. uv: pixels x0, y0, x1, y1 of print.png"""
    n, m = P.shape[:2]; x0, y0, x1, y1 = np.array(uv, float) / [2048, 1024, 2048, 1024]; A = np.ones((n, m, 3)); A[..., 0] = np.linspace(x0, x1, m)[None]; A[..., 1] = np.linspace(y0, y1, n)[:, None]
    c = np.cross(P[0, 1] - P[0, 0], P[1, 0] - P[0, 0]) @ np.array(up, float); f.paint(layer, tint, crease=60); f.grid(P, closed=False, atlas=A, flip=bool(c > 0))
def patch(x0, x1, z0, z1, y, n=2, m=2, bend=None):
    """Flat piece seen from above; the line runs along -Z .. +Z, top of the letters at +X"""
    z, x = np.meshgrid(np.linspace(z0, z1, m), np.linspace(x1, x0, n)); return np.stack([x, np.full_like(x, y) if bend is None else bend(x, z) + y, z], 2)
def screw(f, at, d, r=.003): f.paint(METAL, "8a8d90", .9); f.at(at, aim(d)); f.lathe([(0, r), (.0012, r), (.0017, r * .8)], 8, axis=1, caps=(False, True)); f.at()
def shell(f, outline, y, t, face, edge, atlas=None, rings=3):
    """A plate over an outline in XZ: y(x, z) its upper side, t thickness. face, edge: (layer, tint)"""
    O = np.array(outline, float); c = O.mean(0); m = len(O); s = np.linspace(1, 0, rings + 1)
    for sg in (1, -1):
        G = c + (O - c)[None] * s[:, None, None]; P = np.stack([G[..., 0], y(G[..., 0], G[..., 1]) - (0 if sg > 0 else t), G[..., 1]], 2); f.paint(*face[0 if sg > 0 else -1], crease=40)
        A = None if atlas is None or sg < 0 else atlas(P); q = np.cross(P[0, 1] - P[0, 0], P[1, 0] - P[0, 0])[1]; f.grid(P, np.stack([G[..., 0], G[..., 1]], 2), atlas=A, flip=bool((q > 0) == (sg > 0)))
    a = np.stack([O[:, 0], y(O[:, 0], O[:, 1]), O[:, 1]], 1); f.paint(*edge, crease=25); f.grid([a, a + norm(np.stack([O[:, 0] - c[0], 0 * O[:, 0], O[:, 1] - c[1]], 1)) * t * .2 - V(0, t * .5, 0), a - V(0, t, 0)])

# ================================================================ food
def leaf(f, at, d, up, l, w, seed):
    """Lingonberry leaf: thick, waxy, edges rolled under, paler beneath"""
    r = np.random.default_rng(seed); d = norm(np.array(d, float)); s = norm(np.cross(d, up)); n = np.cross(s, d); P, Q = [], []
    for t in np.linspace(0, 1, 7):
        h = w * .5 * np.sin(np.pi * np.clip(t * .93 + .035, 0, 1) ** .85) ** .75 * (1 if t < 1 else .3); c = np.array(at) + d * l * t - n * l * .16 * t * t
        P.append([c + s * h * a + n * (abs(a) * h * .30 - (abs(a) == 1) * h * .22) for a in (-1, -.72, 0, .72, 1)]); Q.append([c + s * h * a + n * (abs(a) * h * .30 - (abs(a) == 1) * h * .22 - .0005) for a in (1, .72, 0, -.72, -1)])
    g = hexc("33601f") * r.uniform(.85, 1.15); T = np.array([mix(g, hexc("8a9a4c"), .22 + .15 * r.random()) if a == 2 else g * (1.1 if a % 4 == 0 else 1) for a in range(5)])
    f.part = 4; f.paint(SKIN, g, crease=70); f.grid(P, closed=False, tints=np.tile(T, (7, 1, 1)), flip=True); f.paint(SKIN, "7d8f63"); f.grid(Q, closed=False, flip=True); f.part = 0
def berries(name, keep=None):
    """A handful pulled off the heath with its stem, frozen together"""
    f = Forge(12); r = np.random.default_rng(1939); N = 19; R = r.uniform(.0047, .0059, N); c = r.normal(size=(N, 3)) * V(.014, .006, .011); core = V(0, -.001, -.008)
    for _ in range(400):        # settle against each other
        c += (core - c) * V(.03, .075, .045)
        for i in range(N):
            d = c[i] - c; l = np.linalg.norm(d, axis=1); l[i] = 1; push = np.clip(R[i] + R + .0001 - l, 0, None); push[i] = 0; c[i] += (d / l[:, None] * push[:, None]).sum(0) * .5
    order = np.argsort(c[:, 2] + .4 * np.abs(c[:, 0])); left = set(range(N)) if keep is None else set(order[-keep:])
    stem = smooth([(-.003, .003, .029), (.001, .0045, .016), (.0, .002, .002), (.003, -.0005, -.014)], 5); f.paint(BARK, "6b4a30", crease=60); f.tube(stem, np.linspace(.0013, .0007, len(stem)), 5)
    for i in range(N):
        s = stem[np.argmin(np.linalg.norm(stem - c[i], axis=1) + np.abs(stem[:, 2] - c[i][2] - .004))]; out = norm(norm(c[i] - s) + r.normal(0, .35, 3)); q = c[i] - out * R[i]
        mid = (s + q) / 2 + r.normal(0, .0006, 3); end = q if i in left else mix(s, q, .75); f.paint(BARK, "8d5a3a", crease=60); f.tube([s, mid, end], [.00045, .0004, .0005], 3, (False, i not in left))
        if i not in left: continue
        ripe = r.random(); red = mix(hexc("ee1a26"), hexc("bc0c1e"), ripe) if ripe < .85 else hexc("f23428"); f.at(c[i], aim(out, r.uniform(0, 6))); k = R[i]; f.part = 3
        a = np.radians([-90, -58, -26, 6, 36, 62, 80]); rows = np.stack([np.sin(a) * k * .97, np.cos(a) * k], 1); rows[-1] = (k * .90, k * .19); shade = np.array([.86, .93, 1, 1.05, 1.03, .88, .5])[:, None, None]
        P = np.stack([np.outer(rows[:, 1], np.cos(np.arange(10) * TAU / 10)), np.repeat(rows[:, :1], 10, 1), np.outer(rows[:, 1], np.sin(np.arange(10) * TAU / 10))], 2); f.paint(PLASTIC, red, crease=80)
        side = 1 - .16 * np.clip(np.cos(np.arange(10) * TAU / 10 + ripe * 9), 0, 1)[None, :, None]; f.grid(P, tints=np.clip(red * shade * side, 0, 1)); f.cap(P[-1][::-1], PLASTIC, "3a0a0c")
        f.part = 0; f.paint(BARK, "7a3a2a", crease=20); e = np.arange(5) * TAU / 5       # what is left of the flower
        for u in e:
            A, B, C = [V(np.cos(u + o) * k * z, k * h, np.sin(u + o) * k * z) for o, z, h in ((-.5, .30, .86), (.5, .30, .86), (0, .46, 1.13))]; f.add([A, B, C, A, B, C], [[0, 1, 2], [3, 5, 4]], np.zeros((6, 2)))
        f.at()
    for i, (t, d, l, w) in enumerate([(3, (-.75, .55, .35), .021, .0115), (6, (.85, .45, .10), .023, .0125), (2, (.35, .40, .85), .019, .0105), (10, (-.8, .5, -.35), .018, .0100)]):
        if keep is None or i in (0, 2): leaf(f, stem[t], d, (0, 1, .25), l, w, i)
    f.save(f"{OUT}/{name}.raw", .011)
def moss(name, cut=None):
    f = Forge(3); r = np.random.default_rng(8); lim = lambda x: -9 if cut is None else cut + .007 * vn(V(x, .3, .1), 60.) ; P = []; sx, sz = .042, .037
    top = lambda x, z: .004 + .012 * np.sqrt(np.clip(1 - (x / sx) ** 2 - (z / sz) ** 2, 0, 1)) + .004 * vn(np.stack([x, x * 0 + .02, z], -1), 55.)
    a = np.arange(26) * TAU / 26
    for q, dy in ((0, -.017), (.55, -.018), (.92, -.013), (1., -.004), (.90, None), (.6, None), (.3, None), (0, None)):
        x, z = np.cos(a) * sx * q * (1 + .09 * np.sin(3 * a + 1)), np.sin(a) * sz * q * (1 + .1 * np.sin(4 * a)); z = np.maximum(z, [lim(v) for v in x]); y = top(x, z) if dy is None else dy + .003 * vn(np.stack([x, z, x], 1), 80.); P.append(np.stack([x, y, z], 1))
    T = np.array([hexc("5a4630")] * 3 + [hexc("5b5230")] + [hexc("4c5a26")] * 4); f.paint(BARK, "5a4630", crease=70); f.grid(P, tints=T)
    for _ in range(430):
        u, q = r.uniform(0, 6.283), np.sqrt(r.random()); x, z = np.cos(u) * sx * q, np.sin(u) * sz * q
        if z < lim(x): continue
        n = norm(V(x * 24, 1.0 - .5 * q ** 3, z * 24)); up = norm(n + r.normal(0, .30, 3)); h = r.uniform(.008, .0135); w = r.uniform(.0018, .0026); base = V(x, float(top(np.array(x), np.array(z))) - .0035, z); tone = r.uniform(.72, 1.25); k = r.uniform(-.12, .30); B = aim(up, r.uniform(0, 6)); f.paint(SKIN, "6f7f2f", crease=80); f.part = 5
        for j, (lo, hi, ww) in enumerate(((0, .70, 1.), (.42, 1.06, .74))):
            e = np.arange(3) * TAU / 3 + j * 1.0; X = np.array([V(np.cos(t) * w * ww, h * lo, np.sin(t) * w * ww) for t in e] + [V(0, h * hi, 0)]) @ B.T + base; g = np.array([mix(hexc("3f5018"), hexc("a2ad42"), np.clip(v + k, 0, 1)) for v in (.12 + .33 * j,) * 3 + (.60 + .25 * j,)]) * tone
            f.add(X, [[(i + 1) % 3, i, 3] for i in range(3)], X[:, [0, 2]] * 30, T=np.clip(g, 0, 1)); f.nor[-1] = norm(f.nor[-1] * .45 + n)
    f.part = 0; f.save(f"{OUT}/{name}.raw", .006)
def chanterelle(f, at, d, size, sides, rows, seed, bite=0.):
    r = np.random.default_rng(seed); a = np.arange(sides) * TAU / sides; ph = r.uniform(0, 6, 4); wave = lambda k: .10 * np.sin(3 * a + ph[0]) + .05 * np.sin(5 * a + ph[1]) + .03 * np.sin(8 * a + ph[2])
    T = np.ones(sides) if not bite else 1 - bite * (.70 + .30 * np.abs(np.sin(a * 2.5 + 1))) * (.45 + .55 * np.clip(np.cos(a - .4) * 1.2 + .9, 0, 1))
    out = [(0, .0, .0042), (.02, .0, .0058), (.2, .010, .0062), (.40, .020, .0066), (.58, .029, .0090), (.74, .036, .0135), (.88, .041, .0190), (.97, .0435, .0232), (1., .0445, .0240)]; O = np.array(out)
    inn = [(1., .0452, .0236), (.90, .0445, .0190), (.74, .0415, .0130), (.55, .0370, .0070), (.35, .0325, .0025), (.2, .0315, 0)]; I = np.array(inn); P, C = [], []
    rib = np.cos(np.arange(sides) * TAU / 4 + .4); yel, deep, pale = hexc("f0a21c"), hexc("c8720e"), hexc("f2c878")
    for side, tab in ((0, O), (1, I)):
        for t in np.linspace(0, 1, rows) if side == 0 else np.linspace(1, .2, rows - 3):
            tt = np.minimum(t, T) if side == 0 else np.minimum(t, T); o = np.argsort(tab[:, 0]); h, q = np.interp(tt, tab[o, 0], tab[o, 1]), np.interp(tt, tab[o, 0], tab[o, 2]); k = np.clip((tt - .45) / .55, 0, 1); q = q * (1 + wave(0) * k) + (rib * .0010 * np.clip(tt * 2 - .6, 0, 1) * (tt < .985) if side == 0 else 0); h = h + .0045 * np.sin(4 * a + ph[3]) * k * k
            P.append(np.stack([np.cos(a) * q, h, np.sin(a) * q], 1) * size); c = mix(pale, yel, np.clip(tt * 1.6 - .1, 0, 1)[:, None]) if side == 0 else mix(deep, yel, np.clip(tt * 1.3 - .3, 0, 1)[:, None])
            if side == 0: c = mix(c, deep, (.75 * np.clip(-rib * .8 + .2, 0, 1) * np.clip(tt * 2 - .4, 0, 1))[:, None])
            C.append(np.where((T < .99)[:, None] & (tt >= T - 1e-6)[:, None], pale, c) * (.93 + .14 * vn(P[-1], 160.)[:, None]))
    f.at(at, aim(d)); f.paint(SKIN, yel, crease=75); f.grid(P, tints=np.clip(C, 0, 1), flip=False if True else None, scale=.6); f.cap(np.array(P[0]), TORN, "b98d4a"); f.at()
def mushroom(name, bite=0.):
    f = Forge(4); chanterelle(f, V(.004, -.003, .025), (-.10, .05, -1), 1.02, 64, 8, 3, bite)
    if not bite: chanterelle(f, V(-.003, .004, .024), (-.48, .36, -.80), .60, 32, 7, 9)
    f.paint(BARK, "3a2c20", crease=60); f.at(V(.003, -.0028, .0262)); f.lathe([(-.0030, .0030), (-.0012, .0052), (.0005, .0040), (.0022, .0050), (.0030, .0030)], 9, caps=(True, True)); f.at(); f.save(f"{OUT}/{name}.raw", .012)
def ration(name, bites=0):
    f = Forge(6); hw, hh, L = .0305, .0125, .055; tip = -.0465 + .0185 * bites; torn = min(tip + .015, .040); r = np.random.default_rng(bites); sides = 28
    def ring(z, grow=0.): k = np.clip((L - abs(z)) / .013, 0, 1) if bites == 0 or z > 0 else 1.; k = k ** .55; e = ellipse(0, 0, hw * (.97 + .03 * k) + grow, .0007 + (hh - .0007) * k + grow, sides, 2 + 3.2 * k); return np.concatenate([e, np.full((sides, 1), z)], 1)
    def paper(zs): R = [ring(z) for z in zs]; return [p + norm(p * V(1, 1, 0)) * (.0006 * vn(p + 3, 130.) + .0004 * vn(p, 300.))[:, None] for p in R]
    f.paint(PLASTIC, "aeb2ae", crease=28); zs = np.linspace(-L if not bites else torn, L, 19 if not bites else max(5, int(18 - bites * 3)))
    R = paper(zs)
    if bites: R[0] = R[0] + np.stack([0 * a_ for a_ in R[0][:, :2].T] + [r.uniform(-.006, .003, sides)], 1) + norm(R[0] * V(1, 1, 0)) * r.uniform(.0002, .0022, sides)[:, None]
    f.loft(R, (not bites, True))
    if bites: f.paint(METAL, "9a9c9c", .5, 28); f.grid([p - norm(p * V(1, 1, 0)) * .0005 + V(0, 0, k) for p, k in ((R[0], 0), (R[0], .006))], flip=True)
    for z in ((-1, 1) if not bites else (1,)):      # crimped ends
        for i in range(3): f.paint(PLASTIC, "9a9e9a", crease=20); f.at((0, 0, z * (.0490 + i * .0022))); f.box((.059, .0030, .0008), .0003); f.at()
    z0 = max(-.040, torn + .006 if bites else -9)
    if z0 < .030: u = lambda z: 512 * (z + .040) / .080; decal(f, patch(-.0215, .0215, z0, .040, hh + .0007, 2, 4), (u(z0), 128, 512, 384), PLASTIC, "aeb2ae", (0, 1, 0))
    if bites:      # a pressed block of oats and fat
        n = 22; E = lambda z, k: np.concatenate([ellipse(0, 0, (hw - .0022) * k, (hh - .0020) * k, n, 5), np.full((n, 1), z)], 1); B = [E(z, 1.) for z in np.linspace(min(torn + .010, .045), tip + .004, 4)]
        arc = lambda P: P + np.stack([0 * P[:, 0], 0 * P[:, 0], .0065 * np.sin(P[:, 0] / hw * 4.4 + bites) ** 2 - .003 + .003 * vn(P + bites, 210.)], 1); B += [arc(E(tip, .99)), arc(E(tip + .0008, .80)), arc(E(tip + .002, .5)), arc(E(tip + .002, .22)), arc(E(tip + .0018, .02))]; B = [p + .0007 * np.stack([vn(p + 1, 260.), vn(p + 5, 260.), 0 * p[:, 0]], 1) for p in B]
        C = [np.repeat(hexc("8a6236")[None], n, 0)] * 4 + [np.clip(hexc("a87c48") * (.82 + .7 * vn(p, 330.)[:, None]), 0, 1) for p in B[4:]]; f.paint(SKIN, "8a6236", crease=30); f.grid(B, tints=np.array(C), flip=None)
    f.save(f"{OUT}/{name}.raw", .02)

# ================================================================ his own things
def skillet():
    """Cast iron, 26 cm, seasoned black. Rim opposite the handle and at the sides knocked bright. Origin and centre as in skillet.gd"""
    f = Forge(26); c = V(0, 0, -.205); n = 56; a = np.arange(n) * TAU / n; back = np.exp(-(((a - 1.5 * np.pi)) / .55) ** 2)      # a = 3/2 pi is -Z, away from the hand
    prof = [(0, -.0318), (.094, -.0318), (.0965, -.0345), (.1035, -.0345), (.1060, -.0325), (.1125, -.0200), (.1185, -.0060), (.1225, .0040), (.1250, .0052), (.1262, .0078), (.1255, .0100), (.1225, .0105), (.1200, .0092), (.1165, -.0010), (.1105, -.0165), (.1050, -.0252), (.0960, -.0288), (.060, -.0292), (.028, -.0290), (0, -.0290)]
    spout = np.exp(-(np.angle(np.exp(1j * a)) / .13) ** 2) + np.exp(-(np.angle(np.exp(1j * (a - np.pi))) / .13) ** 2); P, T = [], []; blk, worn, raw = hexc("302e2d"), hexc("44413e"), hexc("a39e98")
    for i, (r, y) in enumerate(prof):
        k = np.clip((y + .012) / .022, 0, 1) if 4 < i < 15 else 0; rr = r + .0065 * spout * k; yy = np.full(n, y) - .0030 * spout * k; p = np.stack([np.cos(a) * rr, yy, np.sin(a) * rr], 1); p[:, 1] += .0004 * vn(p, 60.) * (r > .01); dent = .0012 * np.clip(vn(p + 4, 45.) - .25, 0, 1) * (8 <= i <= 12); p[:, 1] -= dent; P.append(p + c)
        rub = (np.clip(back * 1.1 + .45 * vn(p + 2, 40.) + .25 * vn(p, 150.) - .25, 0, 1) if 8 <= i <= 11 else (.25 * back if i in (7, 12) else 0 * a)); inner = np.clip(.55 + .8 * vn(p + 9, 28.), 0, 1) if i >= 14 else 0 * a; T.append(mix(mix(blk, worn, (inner * .7)[:, None]), raw, rub[:, None] * .85))
    P, T = np.array(P), np.array(T); arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P[:, 14], axis=0), axis=1))]); f.paint(PLASTIC, blk, .15, 40); f.uvoff = V(.2, .2)
    for lo, hi in ((0, 1), (1, 16), (16, 19)):      # planar on the flats, round the wall
        q = slice(lo, hi + 1); uv = np.stack([np.repeat(arc[q, None], n + 1, 1), np.tile(np.linspace(0, .72, n + 1), (hi + 1 - lo, 1))], 2) if lo == 1 else P[q][..., [0, 2]]; f.grid(P[q], uv, tints=T[q], flip=False, scale=1.2)
    f.uvoff = None
    # the maker's mark cast into the bottom, a gate scar
    f.at((0, -.0318, -.205)); f.paint(PLASTIC, "3c3a39", .35, 30); f.box((.058, .0016, .0022), .0007); f.at((0, -.0318, -.190)); f.box((.030, .0016, .0022), .0007); f.at((0, -.0318, -.220)); f.box((.030, .0016, .0022), .0007); f.at()
    H = []; hz = [(-.0800, .0265, .0088, -.0030), (-.0730, .0200, .0086, -.0020), (-.0620, .0150, .0082, -.0008), (-.045, .0122, .0080, 0), (-.020, .0118, .0082, .0004), (.010, .0128, .0083, .0004), (.034, .0142, .0078, .0002), (.047, .0150, .0068, 0), (.0535, .0148, .0058, 0)]
    for z, w, h, y in hz: e = ellipse(0, 0, w, h, 16, 2.7); q = np.where(e[:, 1] < 0, 1 - .22 * np.exp(-(e[:, 0] / (w * .45)) ** 2), 1); H.append(np.stack([e[:, 0], y + e[:, 1] * q, np.full(16, z)], 1))
    hand = lambda z: mix(hexc("383635"), hexc("4d4a47"), np.exp(-((z + .005) / .035) ** 2)); f.paint(PLASTIC, "383635", .15, 45); f.loft(H, (False, True), tints=np.array([hand(q[0]) for q in hz]), scale=1.4)
    loop = [(.0098, .050), (.0122, .060), (.0126, .071), (.0100, .0815), (.0050, .0880), (0, .0897)]; loop = loop + [(-x, z) for x, z in loop[-2::-1]]; pts = smooth([(x, 0, z) for x, z in loop], 3); t = norm(np.gradient(pts, axis=0)); R = []
    for p, d in zip(pts, t): s = np.cross(V(0, 1, 0), d); e = ellipse(0, 0, .0050, .0058, 10, 2.4); R.append(p + e[:, :1] * s + e[:, 1:] * V(0, 1, 0))
    f.loft(R, scale=1.4); f.save(OUT + "/skillet.raw", .045)
def twig():
    f = Forge(9); n = 15; zs = np.linspace(-.1, .1, 21); C = lambda z: V(.0030 * np.sin(z * 22 + .4), .0018 * np.sin(z * 31), z); rad = lambda z: .0066 - .0055 * (z + .1) * .6 + .0011 * np.exp(-((z - .018) / .006) ** 2) + .0007 * np.exp(-((z + .062) / .005) ** 2); P, T = [], []; a = np.arange(n) * TAU / n
    bark, red, cut = hexc("d8cfc0"), hexc("8c5a40"), hexc("e2c9a0")
    for z in zs:
        cen = C(z); sl = .5 * np.cos(a) * rad(z) if z < -.099 else (-.35 * np.cos(a) * rad(z) if z > .099 else 0 * a); p = np.stack([cen[0] + np.cos(a) * rad(z), cen[1] + np.sin(a) * rad(z), cen[2] + sl], 1); P.append(p + norm(p - cen) * (.00025 * vn(p, 300.))[:, None]); thin = np.clip(.35 + z * 4 + .5 * vn(p + 6, 60.), 0, 1)[:, None]; T.append(mix(bark, red, thin * .75))
    uv = np.stack([np.tile(np.linspace(0, .045, n + 1), (len(zs), 1)), np.repeat(zs[:, None], n + 1, 1)], 2); f.paint(BIRCH, bark, crease=60); f.grid(P, uv, tints=np.array(T), scale=1.6)
    for e, z, s in ((0, -1, 1), (-1, 1, -1)):      # cut slantwise, bored through
        ring, cen = P[e], C(z * .1); hole = [cen + (ring - cen) * V(k, k, 1) + V(0, 0, s * d) for k, d in ((1, 0), (.62, .0002), (.56, .004), (.50, .022))]; f.paint(TORN, cut, crease=30); f.grid(hole[:2], flip=z > 0); f.paint(TORN, "7a5a3c", crease=70); q = [hole[1], hole[2], hole[3]]; f.grid(q, tints=np.array([hexc("a07c50"), hexc("5a4028"), hexc("0c0805")]), flip=z > 0); f.cap(hole[3] if (z < 0) else hole[3][::-1], PLASTIC, "080504")
    f.paint(BARK, "7a5440", crease=50); b = C(.018); f.tube([b + V(.004, .002, 0), b + V(.0085, .0045, -.003), b + V(.0105, .006, -.0062)], [.0026, .0020, .0017], 7); f.save(OUT + "/twig.raw", .012)
def lighter():
    f = Forge(5); m = 34; th = np.linspace(0, 4.6 * np.pi, m); q = .0040 + .0068 * th / th[-1]; O = np.stack([np.cos(th) * q, np.sin(th) * q], 1); n = norm(O); f.at((-.0125, .0005, 0)); ed = np.random.default_rng(2)
    zs = [-.0425, -.030, 0, .030, .0425]; ragged = {0: ed.uniform(-.001, .003, m), 4: ed.uniform(-.003, .001, m)}
    for off, tint, fl in ((.0006, "ddd3c4", None), (-.0006, "b07c50", None)):
        P = np.array([np.stack([O[:, 0] + n[:, 0] * off, O[:, 1] + n[:, 1] * off, np.full(m, z) + ragged.get(i, 0)], 1) for i, z in enumerate(zs)]); f.paint(BIRCH, tint, crease=70); arc = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(O, axis=0), axis=1))]); uv = np.stack([np.tile(arc, (5, 1)), P[..., 2]], 2)
        c = np.cross(P[0, 1] - P[0, 0], P[1, 0] - P[0, 0]) @ np.append(n[0], 0); f.grid(P, uv, closed=False, flip=bool((c > 0) == (off > 0)))
        for i in (0, 4):
            if off < 0: continue
            inn = P[i] - np.stack([n[:, 0], n[:, 1], 0 * n[:, 0]], 1) * .0012; f.paint(TORN, "c99a68", crease=70); G = np.array([P[i], inn]); c = np.cross(G[0, 1] - G[0, 0], G[1, 0] - G[0, 0])[2]; f.grid(G, closed=False, flip=bool((c > 0) == (i == 4)))
    f.at((.0125, -.0010, .002)); f.paint(METAL, "b08a4c", .9, 50); f.at((.0125, -.0010, .0125)); f.box((.025, .0125, .036), .0022, 2); f.at((.0125, -.0010, -.0155)); f.box((.025, .0125, .0185), .0022, 2)     # petrol lighter: case and lid
    f.paint(METAL, "8a6c3c", .9); f.at((.0256, -.001, -.0060)); f.lathe([(-.0055, .0013), (.0055, .0013)], 7, caps=(True, True)); f.at()
    f.paint(METAL, CU, .85, 60)
    for z, s in ((-.020, 1), (.016, 2)): W = np.array([(-.0125, .0122), (.0230, .0062), (.0262, .0), (.0230, -.0082), (-.0125, -.0112), (-.0240, -.0040), (-.0240, .0050)]); f.wrap(W, 3, .0019, .0008, z, sides=4, seg=2, jitter=.3, tints=copper(43, s))
    f.save(OUT + "/lighter.raw", .02)
def wool():
    f = Forge(15); r = np.random.default_rng(3)
    def mitt(at, side, turn, tilt=0.):
        S = 22; rows = [(.119, .0400, .0092), (.116, .0425, .0110), (.092, .0405, .0108), (.070, .0385, .0100), (.055, .0415, .0108), (.030, .0490, .0118), (.0, .0520, .0118), (-.040, .0515, .0112), (-.075, .0480, .0106), (-.098, .0385, .0095), (-.112, .0230, .0070), (-.1185, .0060, .0030)]; g = hexc("a6a198"); d = hexc("4a4038"); red = hexc("7c2f28"); f.at(at, rot((0, 1, 0), turn) @ rot((0, 0, 1), tilt)); P, T = [], []
        dense = [];
        for (z0, w0, h0), (z1, w1, h1) in zip(rows[:-1], rows[1:]):
            for k in (0, .5): dense.append(tuple(mix((z0, w0, h0), (z1, w1, h1), k)))
        dense.append(rows[-1])
        for z, w, h in dense:
            e = ellipse(0, 0, w, h, S, 2.7); rib = .0008 * np.cos(np.arange(S) * np.pi) * (z > .062); p = np.concatenate([e + norm(e) * rib[:, None], np.full((S, 1), z)], 1); p[:, 1] += .0032 * vn(p + 7 * side, 24.) + .0012 * vn(p + side, 60.); P.append(p); T.append(d if .100 < z < .112 or .078 < z < .086 else (red if .088 < z < .098 else g))
        uv = np.stack([np.stack([np.arange(S + 1) / S * .19] * len(P)), np.repeat(np.array([p[0, 2] for p in P])[:, None], S + 1, 1)], 2); f.paint(KNIT, g, crease=80); f.grid(P, uv, tints=np.array(T), scale=1.35); f.cap(P[-1][::-1], KNIT, "a6a198"); k = P[0]; c = k.mean(0); f.paint(KNIT, "2a2622", crease=80); I = [k, c + (k - c) * V(.88, .55, 1) + V(0, 0, -.001), c + (k - c) * V(.80, .3, 1) - V(0, 0, .02)]; f.grid(I, tints=np.array([g, hexc("5c574f"), hexc("191613")]), flip=False); f.cap(I[-1], KNIT, "191613")
        base = V(side * .043, .0, .028); path = smooth([base + V(-side * .012, 0, .018), base + V(side * .006, 0, 0), base + V(side * .015, .001, -.022), base + V(side * .017, .001, -.042), base + V(side * .015, .001, -.052)], 3); rr = np.interp(np.linspace(0, 1, len(path)), [0, .3, .75, .93, 1], [.012, .0135, .0125, .0085, .0003]); t = norm(np.gradient(path, axis=0)); R = []
        for p, dd, q in zip(path, t, rr): s = norm(np.cross(V(0, 1, 0), dd)); e = ellipse(0, 0, q, q * .74, 12, 2.3); R.append(p + e[:, :1] * s + e[:, 1:] * V(0, 1, 0))
        al = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]); uv = np.stack([np.stack([np.arange(13) / 12 * .07] * len(R)), np.repeat(al[:, None], 13, 1)], 2); f.paint(KNIT, g, crease=80); f.grid(R, uv, scale=1.35); f.at()
    mitt(V(-.004, -.0095, 0), -1, .05); mitt(V(.005, .0115, .001), 1, -.10, .03)
    f.save(OUT + "/wool.raw", .03)
def wood():
    f = Forge(17); O = np.array([(-.020, -.013), (-.004, -.019), (.015, -.017), (.021, -.006), (.017, .010), (.005, .019), (-.012, .016), (-.021, .003)]); D = []       # split with an axe, no two faces alike
    for a, b in zip(O, np.roll(O, -1, 0)): D += [a, mix(a, b, .5)]
    D = np.array(D); P, T = [], []; zs = np.concatenate([[-.26, -.252, -.235, -.21, -.185], np.linspace(-.165, .26, 17)]); bow = lambda z: V(.0035 * np.sin(z * 7), .002 * np.cos(z * 9), 0)
    for z in zs:
        k = np.interp(z, [-.26, -.185, -.165, .26], [.12, .80, 1., .93]); p = np.concatenate([D * k, np.full((16, 1), z)], 1) + bow(z); p += norm(p * V(1, 1, 0)) * (.0014 * vn(p * V(1, 1, .25) + 2, 70.) + .0006 * vn(p * V(1, 1, .1), 260.))[:, None]; P.append(p)
        c = np.tile(hexc("c79d68"), (16, 1)) * (.86 + .22 * vn(p * V(1, 1, .12) + 8, 120.)[:, None]); c[3:7] = mix(c[3:7], hexc("8a5e36"), .45); fresh = float(z < -.17); T.append(np.clip(mix(c, hexc("dcb880"), fresh * .7), 0, 1))
    f.paint(PINE, "c79d68", crease=22); f.loft(P, (True, True), END, "b08a58", tints=np.array(T), scale=.8)
    zs = np.linspace(-.10, .245, 15); r = np.random.default_rng(5); B = []       # a strip of bark still on
    for i, z in enumerate(zs): w = .0095 * np.sin(np.pi * np.clip((i + .6) / 15.2, 0, 1)) ** .4 + r.uniform(-.0015, .0015); x = .0175 * .97; b = bow(z); B.append([b + V(x + .0005 + (c * .0034), -.0055 + y * w, z) for y, c in ((-1, -.6), (-.7, .5), (0, 1.1), (.7, .4), (1, -1.0))])
    f.paint(BARK, "7a5642", crease=35); f.grid(B, closed=False, flip=False, scale=1.3)
    for i in range(7): z = .262; q = D[(i * 2 + 1) % 16] * r.uniform(.3, .9); l = r.uniform(.003, .010); f.paint(TORN, "d8b27c", crease=20); f.loft([np.array([V(q[0] + x * .0022 * k, q[1] + y * .0016 * k, z - .004 + (1 - k) * l) for x, y in ((1, 1), (-1, 1), (-1, -1), (1, -1))]) for k in (1., .1)], (False, True))
    f.save(OUT + "/wood.raw", .03)
def shard():
    """What is left of a blue-flowered Arabia mug: a rim piece, a piece with the root of the handle, a splinter"""
    f = Forge(19); R, t = .041, .0042
    def piece(O, at, basis, handle=False, rim=False, seed=1):
        O = np.array(O, float); r = np.random.default_rng(seed); Q = []
        for i in range(len(O)): a, b = O[i], O[(i + 1) % len(O)]; Q += [a, mix(a, b, .5) + (r.normal(0, .0011, 2) if not (rim and i == 0) else 0)]
        O = np.array(Q); f.at(at, basis); c = O.mean(0); m = len(O); s = np.array([1, .93, .5, 0]); U = lambda G, q: np.stack([np.sin(G[..., 0] / R) * q, np.cos(G[..., 0] / R) * q - R, G[..., 1]], -1)
        for sg, q in ((1, R), (-1, R - t)):
            G = c + (O - c)[None] * s[:, None, None]; P = U(G, q); P[0] = U(G[0], q - sg * .0004); A = np.ones(G.shape[:2] + (3,)); A[..., 0] = (512 + np.clip((G[..., 0] + .045) / .09, .02, .98) * 220) / 2048; A[..., 1] = (128 + np.clip((G[..., 1] + .045) / .09, .02, .98) * 220) / 1024; A[..., 2] = sg > 0
            q_ = np.cross(P[0, 1] - P[0, 0], P[2, 0] - P[0, 0])[1]; f.paint(GLAZE, "e6e0d2", crease=50); f.grid(P, G, atlas=A, flip=bool((q_ > 0) == (sg > 0)))
        a, b = U(O, R - .0004), U(O, R - t + .0004); f.paint(SKIN, "c9b99c", crease=18); f.grid([a, mix(a, b, .35) + r.normal(0, .0004, a.shape), mix(a, b, .7) + r.normal(0, .0004, a.shape), b])
        if handle: h = smooth([(.002, -.001, -.012), (.002, .008, -.0135), (.002, .0145, -.009), (.003, .0165, -.001)], 4); f.paint(GLAZE, "3a4a72", crease=60); f.tube(h, np.interp(np.linspace(0, 1, len(h)), [0, .3, 1], [.0068, .0046, .0042]), 9, (False, True))
        f.at()
    piece([(-.021, -.016), (.012, -.019), (.020, -.004), (.010, .014), (-.012, .011)], V(-.017, .0045, -.010), rot((0, 0, 1), .16) @ rot((0, 1, 0), .4), True, seed=2)
    piece([(-.017, .017), (.018, .014), (.013, -.005), (-.002, -.018), (-.016, -.008)], V(.019, .0010, .010), rot((0, 0, 1), -.22) @ rot((0, 1, 0), -.7) , rim=True, seed=3)
    piece([(-.008, -.017), (.007, -.010), (.009, .008), (-.004, .015)], V(-.016, -.0035, .021), rot((1, 0, 0), .20) @ rot((0, 1, 0), 1.3), seed=4)
    f.save(OUT + "/shard.raw", .02)

# ================================================================ out of the machines
def wire():
    f = Forge(20); f.paint(PLASTIC, "8a8f90", crease=40)
    for s in (-1, 1):
        f.lathe([(s * .0205, .0080), (s * .0205, .0350), (s * .0212, .0368), (s * .0250, .0368), (s * .0258, .0355), (s * .0258, .0300), (s * .0238, .0285), (s * .0238, .0165), (s * .0265, .0150), (s * .0265, .0085), (s * .0205, .0080)], 32, flip=None if False else (s > 0))
        for i in range(5): a = i * TAU / 5 + .3; f.at((np.cos(a) * .0228, np.sin(a) * .0228, -s * .0242), rot((0, 0, 1), a)); f.box((.0125, .0030, .0022), .0007)
        f.at()
    f.paint(PLASTIC, "1c1e20"); f.lathe([(-.0265, .0083), (.0265, .0083)], 16, flip=True); rows = []; N = 17       # turns of wire, the last layer uneven
    r = np.random.default_rng(4)
    for i in range(N): x = (i - (N - 1) / 2) * .00242; q = .0308 + (.0021 if 3 < i < 12 else 0) + r.normal(0, .00015); rows += [(x - .00121, q - .0017), (x, q)]
    f.paint(METAL, CU, .85, 50); f.lathe(rows, 28, tints=copper(len(rows), 5)); f.paint(METAL, CU, .85, 60)
    p = smooth([(.0326, -.004, .004), (.0290, .0160, .003), (.0180, .0290, .001), (.0040, .0345, -.003), (-.0110, .0352, -.008), (-.0200, .0360, -.016), (-.0245, .0325, -.024), (-.0300, .0250, -.0272)], 5); f.tube(p, .0013, 6, tints=copper(len(p), 8)); f.tube(p * .985 + V(.0016, 0, .0024), .0013, 6, tints=copper(len(p), 9)); f.save(OUT + "/wire.raw", .02)
def battery():
    f = Forge(21); f.paint(PLASTIC, "646c70"); f.at((-.003, -.001, 0)); f.box((.128, .050, .091), .006, 2); f.at()
    for z in (-.0405, .0405): f.paint(PLASTIC, "3a3f43"); f.at((-.003, -.001, z)); f.box((.131, .055, .012), .003, 2)       # bumpers
    f.paint(RUBBER, "202224")
    for x in (-.052, .046): f.at((x, -.001, 0)); f.box((.010, .053, .094), .002)
    f.at((.0655, .002, 0)); f.paint(PLASTIC, "191b1d"); f.box((.010, .030, .050), .002, 2)
    for z in (-.015, .015): f.paint(METAL, CU, .9, 50); f.at((.0700, .002, z), rot((0, 1, 0), np.pi / 2)); f.lathe([(-.003, .0056), (.0, .0056), (.0, .0030), (-.006, .0028)], 12, flip=None)
    f.paint(METAL, "9ea2a4", .9, 50); f.at((.0700, .002, 0)); f.box((.003, .010, .007), .0005); f.at()
    f.paint(KNIT, "2c2f33", crease=60); s = smooth([(-.050, .0245, 0), (-.046, .0285, 0), (-.030, .0300, 0), (.024, .0300, 0), (.040, .0285, 0), (.044, .0245, 0)], 3); f.loft([np.array([p + V(0, y * .0009, z * .011) for z, y in ((1, 1), (-1, 1), (-1, -1), (1, -1))]) for p in s], scale=2)      # carrying strap
    for sg in (-1, 1): z = np.linspace(-.044, .038, 3); x = np.array([[-.0], [-.0]]); y = np.array([.0165, -.0185]); decal(f, np.array([[V(q * sg, v, sg * .0469) for q in z] for v in y]), (1024, 128, 1536, 384), PLASTIC, "646c70", (0, 0, sg))
    for q in ((-.060, .034), (-.060, -.034), (.054, .034), (.054, -.034)): screw(f, (q[0], .0252, q[1]), (0, 1, 0), .0026)
    c = [(-.066, -.012, .0), (-.0705, -.013, .004), (-.0700, -.020, .012), (-.066, -.024, .018)]; f.paint(RUBBER, "26282b", crease=60); f.tube(smooth(c, 4), .0024, 6); f.save(OUT + "/battery.raw", .025)
def hydraulic():
    f = Forge(22); f.paint(METAL, "7d858a", .30, 40); f.lathe([(-.095, .019), (-.093, .0225), (-.084, .0225), (-.082, .0205), (.050, .0205), (.052, .0235), (.066, .0235), (.069, .021), (.069, .0085)], 24, caps=(True, False)); f.paint(METAL, "9fa4a7", .9, 50); f.lathe([(.066, .0082), (.118, .0082)], 14)       # barrel and chromed rod
    f.paint(METAL, "4a4e52", .7, 30); f.at((0, 0, -.129)); f.lathe([(-.013, .0135), (-.012, .0148), (.008, .0148), (.010, .012)], 12, caps=(True, True)); f.at((0, -.0075, -.129), aim((0, 1, 0))); f.paint(METAL, "b8bcbe", .95); f.lathe([(-.0085, .0062), (.0235, .0062)], 10, axis=1, caps=(True, True)); f.at()
    f.paint(METAL, "4a4e52", .7, 30); f.at((0, .0235, .040)); f.box((.017, .010, .020), .002); f.at((0, .0235, -.030)); f.box((.017, .010, .018), .002); f.at()       # ports
    f.paint(METAL, "8f9698", .9); f.at((0, .0265, .034), rot((0, 1, 0), np.pi)); f.lathe([(0, .0052), (.018, .0052), (.018, .0066), (.028, .0066)], 6, caps=(True, True)); f.at()
    h = smooth([(0, .0265, .060), (-.001, .0265, .082), (-.007, .0215, .108), (-.016, .010, .128), (-.022, -.004, .124), (-.0265, -.010, .098), (-.0272, -.011, .050), (-.0268, -.012, -.010), (-.0262, -.014, -.062)], 4); f.paint(RUBBER, "2a2c2f", crease=60); f.tube(h, .0062, 9, scale=1.4)
    for i in range(6): a = i * TAU / 6; e = h[-1]; d = V(np.cos(a) * .0042, np.sin(a) * .0042, 0); f.paint(METAL, "a8acae", .9); f.tube([e + d, e + d * 1.2 - V(0, 0, .006), e + d * (1.5 + .4 * np.sin(i * 2)) - V(0, 0, .013)], .0005, 3)       # torn braid
    for z in (.020, -.045): f.paint(METAL, "8f9296", .9, 40); f.wrap(np.array([(0, .0212), (-.013, .0170), (-.0335, -.006), (-.0335, -.016), (-.026, -.0205), (0, -.0212), (.0150, -.0150), (.0212, 0), (.0150, .0150)]), 1, .004, .0010, z, sides=4)
    a = np.linspace(-.75, .75, 6); z = np.linspace(-.050, .078, 2); decal(f, np.array([[V(np.sin(t) * .0207 * 1, np.cos(t) * .0207, q) for q in z] for t in np.linspace(1.75, .55, 6)]), (0, 384, 512, 512), METAL, "7d858a", (1, .5, 0)); f.save(OUT + "/hydraulic.raw", .03)
def optic():
    f = Forge(23); f.paint(METAL, "6a7075", .25, 35); f.lathe([(-.030, .0180), (-.028, .0210), (-.010, .0210), (-.008, .0235), (.018, .0235), (.020, .0262), (.034, .0262), (.036, .0250), (.036, .0212), (.030, .0200), (.026, .0190)], 28, caps=(True, False)); f.part = 3
    f.paint(GLAZE, "2a0d12"); f.lathe([(.0245, .0195), (.0275, .0165), (.0295, .0110), (.0303, .0055), (.0306, 0)], 24, tints=np.array([hexc("120a10"), hexc("2a1018"), hexc("4a1218"), hexc("6a141a"), hexc("30080c")])); f.part = 0       # dead red glass
    f.paint(METAL, "24272a", .5, 30)
    for i in range(18): a = i * TAU / 18; f.at((np.cos(a) * .0263, np.sin(a) * .0263, -.027), rot((0, 0, 1), a)); f.box((.0016, .0030, .012), .0005)
    f.at((0, -.0215, .005)); f.paint(METAL, "5a5e62", .7, 30); f.box((.022, .006, .024), .0015); f.at((.0,) * 3)
    for i in range(3): a = i * TAU / 3 + .5; screw(f, (np.cos(a) * .013, np.sin(a) * .013, .0300), (0, 0, 1), .0024)
    decal(f, np.array([[V(np.sin(t) * .02365, np.cos(t) * .02365, z) for t in np.linspace(-1.5, 1.5, 12)] for z in (-.0145, .0045)]), (512, 384, 1024, 448), METAL, "6a7075", (0, 1, 0)); f.at()
    r = np.random.default_rng(2)
    for i, (c, l) in enumerate((("26282b", .016), ("7a2a24", .012), ("8c8f92", .014))): a = i * 2.1; f.paint(RUBBER, c, crease=60); b = V(np.cos(a) * .004, np.sin(a) * .004, .029); f.tube(smooth([b, b + V(np.cos(a) * .002, np.sin(a) * .003, l * .5), b + V(np.cos(a) * .007, np.sin(a) * .006 - .002, l * .75)], 3), .0014, 5); f.at()
    f.save(OUT + "/optic.raw", .02)
def carbon():
    f = Forge(24); r = np.random.default_rng(6); y = lambda x, z: .0085 - 1.9 * x * x - .22 * (z + .02) ** 2; O = [(-.078, -.098), (-.060, -.112), (.056, -.112), (.080, -.092), (.084, .030)]; brk = [(.078, .062), (.064, .058), (.050, .082), (.036, .074), (.022, .100), (.008, .088), (-.010, .112), (-.024, .092), (-.040, .104), (-.054, .078), (-.072, .070)]
    Q = []; Z = O + brk + [(-.084, .020)]
    for i in range(len(Z)): a, b = np.array(Z[i]), np.array(Z[(i + 1) % len(Z)]); n = 3 if i < 4 or i == len(Z) - 1 else 1; Q += [mix(a, b, k / n) for k in range(n)]
    shell(f, Q, y, .0036, [(CARBON, "4c5054"), (CARBON, "2a2d30")], (CARBON, "1f2123"), rings=5); up = lambda x, z: y(x, z)
    decal(f, patch(-.052, .040, -.095, .050, .0004, 5, 7, up), (1536, 128, 2048, 384), CARBON, "4c5054", (0, 1, 0))
    for x, z in brk[1::2] + brk[2::3]:       # fibres
        for _ in range(3): d = norm(V(r.normal(0, .35), r.normal(0, .3), 1.)); b = V(x + r.normal(0, .003), y(x, z) - .0018, z - .003); f.paint(CARBON, "2a2c2f"); f.tube([b, b + d * r.uniform(.006, .016)], [.0006, .0001], 3)
    for x, z in ((-.066, -.092), (.064, -.092), (.070, .012), (-.072, .0)): f.paint(METAL, "6f7478", .85, 40); f.at((x, y(x, z) - .0002, z), aim((3.8 * x, 1, 0))); f.lathe([(-.0055, .0050), (.0008, .0064), (.0012, .0058), (.0012, .0030), (-.0015, .0028)], 12, axis=1, caps=(True, True)); f.at()
    f.paint(PLASTIC, "2a2d30", crease=30)
    for x in (-.034, .034): f.at((x, y(x, -.03) - .0058, -.030)); f.box((.004, .006, .120), .0012)       # stiffeners beneath
    f.at(); f.save(OUT + "/carbon.raw", .03)
def antenna():
    f = Forge(25); f.paint(METAL, "8f9498", .85, 40); f.at((0, 0, 0)); f.box((.0085, .0085, .372), .0012); f.at()
    for i, (z, w) in enumerate(((.150, .100), (.118, .0), (.072, .084), (.030, .080), (-.015, .076), (-.062, .073), (-.110, .070), (-.158, .068))):
        if w == 0: continue
        bent = V(0, .004, .007) if i == 6 else V(0, 0, 0); f.paint(METAL, "b4b9bc", .92, 60); p = smooth([V(-w / 2, .0062, z), V(-w / 4, .0062, z), V(0, .0062, z), V(w / 4, .0062, z) + bent * .3, V(w / 2, .0062, z) + bent], 2); f.tube(p, .0021, 7); f.paint(PLASTIC, "2a2d30"); f.at((0, .0050, z)); f.box((.013, .0075, .011), .0015); f.at()
    f.paint(METAL, CU, .85, 60); d = smooth([(.006, .0085, .118), (.030, .0085, .118), (.0440, .0085, .1155), (.0465, .0085, .110), (.0440, .0085, .1045), (.030, .0085, .102), (0, .0085, .102), (-.030, .0085, .102), (-.0440, .0085, .1045), (-.0465, .0085, .110), (-.0440, .0085, .1155), (-.030, .0085, .118), (-.006, .0085, .118)], 3); f.tube(d, .0019, 6, tints=copper(len(d), 3))
    f.paint(PLASTIC, "2a2d30"); f.at((0, .0065, .111)); f.box((.022, .013, .026), .0025, 2); f.at(); f.paint(RUBBER, "1f2123", crease=60); f.tube(smooth([(0, .006, .123), (.001, .0095, .136), (.004, .0088, .150), (.0055, .0060, .168), (.003, .0070, .184), (.007, .0060, .196)], 4), .0026, 7); f.paint(METAL, CU, .9); f.at((.0076, .0058, .197)); f.lathe([(-.004, .0008), (.002, .0008)], 5, caps=(True, True)); f.at()
    f.paint(METAL, "5a5e62", .7, 25); f.at((0, -.0065, .160)); f.box((.030, .0035, .040), .0008); f.at()       # torn mounting plate
    for x in (-.010, .010): screw(f, (x, -.0045, .150), (0, 1, 0), .0028)
    f.save(OUT + "/antenna.raw", .02)

JOBS = [lambda: berries("puolukka"), lambda: berries("puolukka_1", 7), lambda: moss("sammal"), lambda: moss("sammal_1", -.004), lambda: mushroom("mushroom"), lambda: mushroom("mushroom_1", .62), lambda: ration("ration")] + [lambda i=i: ration(f"ration_{i}", i) for i in range(1, 5)] + [skillet, twig, lighter, wool, wood, shard, wire, battery, hydraulic, optic, carbon, antenna]
NAMES = "puolukka puolukka_1 sammal sammal_1 mushroom mushroom_1 ration ration_1 ration_2 ration_3 ration_4 skillet twig lighter wool wood shard wire battery hydraulic optic carbon antenna".split()
for n, j in zip(NAMES, JOBS):
    if not ONLY or n in ONLY or n.split("_")[0] in ONLY: j()
