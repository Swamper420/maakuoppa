#!/usr/bin/env python3
"""The Mättääjä-3000, its bolts and quiver. usage: model_bow.py RAW_DIR
Bow frame and part numbers as in geo.gd and shaders/bow.gdshader. Parts: 1 ski, 2 string, 3 trigger, 4 peg, 5 rod.
Groups: 1 second leaf, 2 heavy string, 3 spanner, 4 sight, 5 damping, 6 carbon backing, 7 sling, 8 splint, 9 splinters, 10 first string."""
import sys; from forge import *
OUT = sys.argv[1]; FIXED, STR = .045, .4311; PROD = V(0, .0625, -.525)
CU, CU_OX, CU_GR = hexc("c07a4c"), hexc("6b4636"), hexc("6d8a78"); WOOD, BIR = "8b7355", "b0946c"
vn = value_noise(4)
def copper(n, seed):
    r = np.random.default_rng(seed); a = np.cumsum(r.normal(0, .25, n)); a = (a - a.min()) / max(np.ptp(a), 1e-6)
    return np.clip(CU + (CU_OX - CU) * np.clip(a * 1.6 - .2, 0, 1)[:, None] + (CU_GR - CU) * (np.clip(a * 3 - 2.3, 0, 1) * .7)[:, None], 0, 1)
def interp(x, rows): rows = np.array(rows, float); return [np.interp(x, rows[:, 0], rows[:, i]) for i in range(1, rows.shape[1])]
def wire(b): b.paint(METAL, CU, .8, 60)

b = Forge(3000)
# ---------------------------------------------------------------- stock: one piece of pine, hewn with an axe and a knife
ROWS = [(-.508, .0845, .044, .0165), (-.500, .0845, .040, .0182), (-.44, .0845, .038, .0190), (-.28, .0845, .037, .0195), (-.14, .0845, .038, .0205), (-.09, .0845, .036, .0215), (-.03, .0845, .038, .0215),
        (.008, .0845, .043, .0200), (.035, .080, .045, .0180), (.075, .074, .036, .0172), (.13, .0745, .016, .0178), (.185, .077, -.004, .0185), (.203, .077, -.009, .0182), (.208, .075, -.007, .0165)]
zs = sorted(set(np.round(np.concatenate([np.linspace(-.508, .208, 62), [-.0405, -.0395, -.0290, -.0280, .009, .012]]), 5))); rings, tint, at = [], [], []
strokes = [np.sort(np.concatenate([[-.52], -.52 + np.cumsum(b.rng.uniform(.026, .060, 22))])) for _ in range(12)]
for z in zs:
    top, bot, hw = interp(z, ROWS); g = .0032 if z < .0095 else 0.; ch = .0045; h = top - bot
    pts = [(hw - ch, top), (.0066, top), (.0048, top - g * .55), (0, top - g), (-.0048, top - g * .55), (-.0066, top), (-(hw - ch), top)]
    if -.0400 < z < -.0285: pts = [(x, min(y, top - .0036)) for x, y in pts]
    side = [(1., .22), (1.02, .45), (.99, .68), (.90, .86), (.66, .97)]
    P = np.array(pts + [(-hw, top - ch * 1.1)] + [(-hw * a, top - h * t) for a, t in side] + [(0, bot)] + [(hw * a, top - h * t) for a, t in side[::-1]] + [(hw, top - ch * 1.1)]); c = V(0, (top + bot) / 2)
    for i in range(7, len(P)):       # each strip was taken off with its own row of strokes
        q = strokes[i % 12]; k = np.searchsorted(q, z) - 1; f = (z - q[k]) / (q[min(k + 1, len(q) - 1)] - q[k] + 1e-9); P[i] -= norm(P[i] - c) * (.0019 * (1 - (2 * f - 1) ** 2) + .0005 * vn(V(k, i, 3.3), 1.))
    ring = np.stack([P[:, 0], P[:, 1], np.full(len(P), z)], 1); ring += vn(ring + 5, 90.)[:, None] * V(.0004, .0003, 0); rings.append(ring)
    hand = np.exp(-((z + .28) / .09) ** 2) * .5 + np.exp(-((z - .01) / .05) ** 2) * .6; tar = np.exp(-((z + .505) / .03) ** 2)
    tt = np.repeat((hexc(WOOD) * (1 - .30 * hand) * (1 - .4 * tar))[None], len(P), 0); dirt = np.clip(.5 + .9 * vn(ring * V(1.6, 1.6, .5) + 9, 42.), 0, 1)[:, None]; tt = tt * (1 - .30 * dirt); tt[1:6] *= .72; tint.append(tt)
    A = np.zeros((len(P), 3))
    A[7:13, 0] = (1024 + np.clip((z - .08) / .09, .01, .99) * 256) / 2048; A[7:13, 1] = (384 + np.clip((.066 - P[7:13, 1]) / .024, 0, 1) * 64) / 1024; A[8:11, 2] = float(.075 < z < .175)
    at.append(A)
b.uvoff = V(.13, .31); b.paint(PINE, WOOD, crease=9.); b.loft(rings, tints=tint, atlas=np.array(at), cap_layer=END, cap_tint="9a8260"); b.uvoff = None
# the grip: the stub of a branch, bark left on, worn by the hand
R, T = [], []
for y, r in [(.056, .0195), (.049, .0205), (.043, .0215), (.036, .0188), (.028, .0172), (.016, .0165), (.0, .0168), (-.016, .0172), (-.034, .0170), (-.052, .0168), (-.066, .0172), (-.074, .0170), (-.0765, .0158)]:
    c = V(0, y, .004 - y * .30); e = ellipse(0, 0, r * .95, r * 1.10, 18); P = np.stack([e[:, 0], np.zeros(18), e[:, 1]], 1) @ rot((1, 0, 0), .28).T + c; k = vn(P, 95.) * .0008 + vn(P, 240.) * .0004; P += norm(P - c) * k[:, None]; R.append(P)
    rub = np.exp(-((y + .01) / .035) ** 2); T.append(hexc("7a5b47") * (1 - rub * .35) + hexc("8f6a48") * rub * .35)
b.paint(BARK, "7a5b47", crease=60.); b.loft(R, (False, True), END, "b99a6c", tints=np.array(T), scale=.9)
# birch pins, a nail for the trigger, two wedges behind the ski
for y, z in ((.056, -.185), (.066, -.105), (.060, .030)):
    for sd in (-1, 1): b.paint(TORN, BIR, crease=50); b.at((sd * (interp(z, ROWS)[2] - .001), y, z), rot((0, 1, 0), -sd * np.pi / 2)); b.lathe([(0, .0042), (.0022, .0041), (.0028, .0034)], 9, caps=(False, True))
for sd in (-1, 1): b.paint(METAL, "6f6b66", .85); b.at((sd * .0205, .050, -.030), rot((0, 1, 0), -sd * np.pi / 2)); b.lathe([(0, .0032), (.0016, .0031), (.0021, .0018)], 9, caps=(False, True))
for sd in (-1, 1): b.paint(TORN, "a08660", crease=30); b.at((sd * .010, .060, -.5115), rot((0, 0, 1), sd * .06) @ rot((1, 0, 0), .10)); b.box((.0135, .050, .0065), .0012)
b.at()
# ---------------------------------------------------------------- the ski
def thick(x): return np.interp(abs(x), [0, .05, .16, .30, .43, .52], [.0205, .0200, .0155, .0108, .0082, .0080])
def width(x): return np.interp(x, [-.512, -.508, -.495, -.47, -.43, -.36, -.20, 0, .20, .43, .46], [.004, .014, .030, .044, .054, .0565, .051, .046, .0465, .049, .049])
def curl(x): e = max(-x - .435, 0); return e * e * 6.5
def ski_ring(x, belly):
    w, t = width(x) / 2, thick(x) / 2; z0 = curl(x); saddle = .0052 * np.exp(-(abs(x) / .013) ** 4); n = .0034 * np.exp(-((abs(x) - .43) / .0032) ** 2)
    top, bot = w - max(saddle, n), -w + n; bv = min(.0022, t * .5, w * .4)
    if belly: ys = np.array([1, .72, .3, 0, -.3, -.72, -1]); y = np.where(ys > 0, ys * (top - bv), -ys * (bot + bv)); return np.stack([np.full(7, x), y, z0 + t + .0009 * (1 - ys ** 2)], 1)
    g = min(.0042, w * .4); d = min(.0016, t * .4) if w > .012 else 0
    return np.array([[x, a, z0 + c] for a, c in [(bot + bv, t), (bot, t - bv), (bot, -t + bv), (bot + bv, -t), (-g, -t), (-g * .6, -t + d), (g * .6, -t + d), (g, -t), (top - bv, -t), (top, -t + bv), (top, t - bv), (top - bv, t)]])
def ski_piece(xs):
    xs = np.array(xs); B = np.array([ski_ring(x, True) for x in xs]); A = np.ones((len(xs), 7, 3)); A[..., 0] = (B[..., 0] + .512) / .972 * .998 + .001; A[..., 1] = np.clip(.5 - B[..., 1] / .060, .04, .96) * 128 / 1024
    b.uvoff = V(.4, .2); b.paint(SKI, "9a7a55", crease=30); b.grid(B, B[..., :2], closed=False, atlas=A, flip=True)
    K = np.array([ski_ring(x, False) for x in xs]); tt = np.zeros(K.shape); tar = np.clip(1.35 - np.abs(xs)[:, None] / .32 + .8 * vn(K * V(1, 2.5, 1) + 3, 26.), 0, 1); tar = np.where(xs[:, None] < -.40, np.maximum(tar, .8), tar)[..., None]
    for j in range(12): tt[:, j] = hexc("a88a60") * (1 - tar[:, j]) + hexc("32241a") * tar[:, j] if 3 <= j <= 8 else hexc("806246") * (1 - .45 * tar[:, j])
    per = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(K[len(K) // 2], axis=0), axis=1))]); b.grid(K, np.stack([K[..., 0], np.repeat(per[None], len(xs), 0)], 2), closed=False, tints=tt, flip=True); b.uvoff = None
    for i, sg in ((0, -1), (-1, 1)):
        r = np.concatenate([B[i], K[i][1:-1]]); a = .5 * (np.roll(r[:, 2], -1) * r[:, 1] - np.roll(r[:, 1], -1) * r[:, 2]).sum()
        b.cap(r if a * sg > 0 else r[::-1], TORN, "c3a274")
b.part = 1; BR = FIXED + .13
ski_piece(np.concatenate([-np.linspace(.512, .44, 13), [-.4365, -.4335, -.430, -.4265, -.4235], -np.linspace(.41, .03, 20), [-.018, -.012, 0, .012, .018], np.linspace(.03, BR, 11)]))
ski_piece(np.concatenate([np.linspace(BR, .41, 17), [.4235, .4265, .430, .4335, .4365, .446, .456]]))
# the break: fibres torn at their own lengths
r = np.random.default_rng(11); W, Tk = width(.456) / 2, thick(.456) / 2; b.paint(TORN, "cfae7e", crease=22)
for i in range(13):
    for j in range(2):
        y0 = -W + (i + .5) * W * 2 / 13; z0 = -Tk + (j + .5) * Tk; l = .008 + .038 * r.random() ** 1.7 * (1.2 - .7 * abs(y0) / W) + (.016 if 5 < i < 9 and j else 0); h, d = W / 13 * 1.15, Tk / 2 * 1.02; sk = r.normal(0, .0015, 2)
        P = [np.array([[x, y0 + a * h * k + sk[0] * (1 - k), z0 + c * d * k + sk[1] * (1 - k)] for a, c in ((1, 1), (-1, 1), (-1, -1), (1, -1))]) for x, k in ((.4555, 1.), (.456 + l * .45, .85), (.456 + l, .12))]
        b.loft(P, (False, True), tints=np.array([hexc("a8875c"), hexc("cfae7e"), hexc("dcc094")]) * r.uniform(.8, 1.05))
def limb_outline(x, grow=0.):
    w, t = width(x) / 2 + grow, thick(x) / 2 + grow; return np.array([[w * a, t * c] for a, c in ((1, .5), (.86, 1), (.3, 1.06), (-.3, 1.06), (-.86, 1), (-1, .5), (-1, -.5), (-.86, -1), (.86, -1), (1, -.5))])
def limb_wrap(x, turns, r=.0011, seed=1, grow=0.): wire(b); b.wrap(limb_outline(x, grow), turns, r * 2.15, r, x - turns * r * 1.075, axis=0, sides=3, tints=copper(97, seed))
for sd in (-1, 1):
    limb_wrap(sd * .430, 4, seed=5 + sd); wire(b)       # and the loop that carries the string
    for k in (-1, 1): b.tube(smooth([(sd * .433, k * .016, .0045), (sd * .428, k * .010, .0085), (sd * .4285, k * .003, .0102), (sd * .424, 0, .0100)], 4), .0016, 5, tints=copper(13, 9 + k))
limb_wrap(.300, 5, .0010, 31); limb_wrap(-.343, 4, .0010, 32); limb_wrap(.449, 4, .0011, 33)
# ---- groups on the ski
b.group = 1
def leaf(xs, w, t, off, layer, tint):
    P = [np.array([[x, a * w(x) / 2, off(x) + c * t(x) / 2] for a, c in ((1, -.5), (.9, -1), (0, -1.05), (-.9, -1), (-1, -.5), (-1, .5), (-.9, 1), (.9, 1), (1, .5))]) for x in xs]; b.paint(layer, tint, crease=30); b.loft(P, cap_layer=TORN, cap_tint="b8986a")
for lo, hi in ((-.255, BR), (BR, .255)): leaf(np.linspace(lo, hi, 16 if lo < 0 else 5), lambda x: np.interp(abs(x), [0, .19, .24, .255], [.042, .042, .036, .024]), lambda x: np.interp(abs(x), [0, .255], [.0085, .0045]), lambda x: -(thick(x) / 2 + .0030 + np.interp(abs(x), [0, .255], [.0043, .0023])), SKI, "8d6c48")
for x, q in ((-.232, 41), (-.13, 42), (.12, 43), (.232, 44)): limb_wrap(x, 4, .0011, q, .0042)
b.group = 5
for x in (-.375, -.335, .335, .375): O = limb_outline(x, .0032); b.paint(RUBBER, "2b2c2e", crease=35); b.loft([np.stack([np.full(10, x + dx), O[:, 0] * k, O[:, 1] * k], 1) for dx, k in ((-.0075, .90), (-.0062, 1.), (.0062, 1.), (.0075, .90))])
b.group = 6
for lo, hi in ((-.405, -.05), (.05, BR), (BR, .405)): leaf(np.linspace(lo, hi, 11), lambda x: .030, lambda x: .0022, lambda x: -(thick(x) / 2 + .0008), CARBON, "2e3134")
for x, q in ((-.40, 51), (-.30, 52), (-.19, 53), (.19, 54), (.262, 55), (.40, 56)): limb_wrap(x, 3, .0009, q, .0012)
b.group = 8
for f in (-1, 1): leaf(np.linspace(BR - .062, BR + .062, 9), lambda x: np.interp(abs(x - BR), [0, .05, .062], [.030, .028, .018]), lambda x: np.interp(abs(x - BR), [0, .05, .062], [.0055, .005, .0022]), lambda x: f * (thick(x) / 2 + .0026), TORN, "c8a878")
for x, q in ((BR - .040, 61), (BR, 62), (BR + .040, 63)): limb_wrap(x, 6, .0011, q, .0048)
b.group = 9; b.paint(TORN, "d8b888", crease=22)
for sg, base in ((1, BR - .001), (-1, BR + .001)):
    for i in range(10):
        y0 = -.021 + i * .0047; l = sg * (.010 + .055 * r.random() ** 2); z0 = r.uniform(-.005, .005); o = r.normal(0, .002)
        b.loft([np.array([[x, y0 + a * .0026 * k, z0 + c * .003 * k + (1 - k) * o] for a, c in ((1, 1), (-1, 1), (-1, -1), (1, -1))]) for x, k in ((base, 1.), (base + l * .5, .75), (base + l, .08))])
b.group = 0; b.part = 0
# ---------------------------------------------------------------- lashing: ski to stock through a hole, then frapped
lean = rot((1, 0, 0), .10)
for sd in (-1, 1):
    for k in range(6):
        x = sd * (.0215 + k * .0028); hx = sd * (.0192 + (k % 3) * .0012); hy = .058 + (k - 3) * .0014; hz = -.452 + (k % 2) * .002
        f = lambda y, z: PROD + lean @ V(x, y, z)
        P = [V(sd * .012, hy, hz), V(hx, hy + .001, hz - .003), f(.0235, .026), f(.0243, .0085), f(.0242, -.008), f(.0215, -.0112), f(0, -.0114), f(-.0215, -.0112), f(-.0243, -.008), f(-.0243, .0085), f(-.0225, .026), V(hx, hy - .001, hz - .002), V(sd * .012, hy, hz + .001)]
        wire(b); p = smooth(P, 2); b.tube(p, .00132, 4, tints=copper(len(p), 70 + k + 10 * sd))
def open_wrap(z, turns, r=.00115, seed=1):
    # the table stays free for bolt and string: turns go under the stock from side to side
    wire(b); O = np.array([(.0188, .0800), (.0207, .066), (.0204, .052), (.0180, .042), (.0105, .0355), (-.0105, .0355), (-.0180, .042), (-.0204, .052), (-.0207, .066), (-.0188, .0800)]); S = interp(z, ROWS)[2] / .0195; p = []
    for k in range(turns): p += [(x * S, y, z + k * r * 2.15 + r * .9 * j / 9) for j, (x, y) in enumerate(O if k % 2 == 0 else O[::-1])]
    b.tube(p, r, 3, tints=copper(len(p), seed))
open_wrap(-.4925, 7, seed=81); open_wrap(-.425, 5, seed=82); open_wrap(-.075, 5, seed=83)
# ---------------------------------------------------------------- latch: the string drops into a notch, a peg pushes it out
b.part = 4; b.paint(TORN, BIR, crease=40); b.at((0, .0660, -.0345)); b.lathe([(0, .0040), (.0140, .0038), (.0150, .0028)], 9, axis=1, caps=(False, True)); b.at()
b.part = 3; P = smooth([(0, .056, -.030), (0, .044, -.035), (0, .031, -.0435), (0, .016, -.0475), (0, .003, -.0445), (0, -.004, -.038)], 4); t = norm(np.gradient(P, axis=0)); R = []; Q = np.linspace(0, 1, len(P))
for p, d, q in zip(P, t, Q): n = np.cross(V(1, 0, 0), d); w = np.interp(q, [0, .3, .7, 1], [.0052, .0048, .0062, .0040]); h = np.interp(q, [0, .3, .8, 1], [.0062, .0046, .0036, .0020]); e = ellipse(0, 0, w, h, 10, 2.6); R.append(p + e[:, :1] * V(1, 0, 0) + e[:, 1:] * n)
b.paint(TORN, "c2a072", crease=60); b.loft(R, tints=np.array([hexc("c2a072") * (1 - .25 * np.exp(-((q - .6) / .2) ** 2)) for q in Q]), scale=.5); b.part = 0
P = smooth([(0, .040, -.092), (0, .022, -.093), (0, .0, -.086), (0, -.016, -.068), (0, -.024, -.040), (0, -.026, -.006)], 4)      # guard, a juniper withe
b.paint(BARK, "5c4436", crease=60); b.tube(P, np.interp(np.linspace(0, 1, len(P)), [0, .1, .9, 1], [.0042, .0034, .0032, .0036]), 7)
wire(b); b.wrap(ellipse(0, .0118, .0182, .0205, 12), 5, .0024, .0011, -.032, axis=1, sides=4, tints=copper(63, 88))
# ---------------------------------------------------------------- string, laid up in metres along x, scaled to -1..1
def string(group, strands, r, R, pitch, pts, serve):
    b.group = group; b.part = 2; tone = [CU, CU_OX, hexc("a8694a"), hexc("66604f"), CU]
    for sd in (-1, 1):
        for k in range(strands): x = np.linspace(0, STR, pts); a = 2 * np.pi * (k / strands + x / pitch); p = np.stack([sd * x, np.cos(a) * R, np.sin(a) * R], 1); b.paint(METAL, tone[k], .82, 70); b.tube(p, r, 4 if strands == 3 else 3, (False, False), tints=np.clip(tone[k] * (.85 + .3 * np.abs(vn(p + k, 30.))[:, None]), 0, 1))
    rows = []
    for i in range(23): x = (i - 11) * .0030; rows += [(x - .0011, serve - .0007), (x, serve)]
    b.paint(METAL, CU, .85, 70); b.lathe(rows, 8, axis=0, tints=copper(len(rows), 6))
first = len(b.pos); string(10, 3, .00130, .00150, .052, 44, .0036); string(2, 5, .00125, .00215, .062, 36, .0042); b.group = 5
for sd in (-1, 1): b.paint(RUBBER, "2b2c2e", crease=35); b.at((sd * .075, 0, 0)); b.lathe([(-.013, .0045), (-.0115, .0062), (.0115, .0062), (.013, .0045)], 10, axis=0, caps=(True, True)); b.at()
for i in range(first, len(b.pos)): b.pos[i] = b.pos[i] / V(STR, 1, 1)
b.part = 0
# ---------------------------------------------------------------- hydraulic spanner
b.group = 3; c = V(.0345, .060, -.10); b.at(c); b.paint(METAL, "4a4e52", .55); b.lathe([(-.001, .0085), (.004, .0112), (.212, .0112), (.216, .0135), (.226, .0135), (.229, .0115)], 16, caps=(True, True))
for z in (-.30, -.135): b.at((.026, .060, z)); b.paint(METAL, "5a5c5e", .8, 30); b.box((.022, .030, .010), .002)
b.part = 5; b.at((.0345, .060, -.326)); b.paint(METAL, "c4c8ca", .95); b.lathe([(-.19, .0046), (.170, .0046)], 10, caps=(True, True)); b.paint(METAL, "54575a", .8, 30); b.at((.0345, .060, -.500)); b.box((.013, .020, .014), .002); b.part = 0
b.at(); b.paint(RUBBER, "26272a", crease=60); b.tube(smooth([(.0345, .060, -.100), (.036, .058, -.066), (.041, .052, -.020), (.040, .046, .030), (.034, .042, .080), (.027, .040, .100)], 5), .0048, 8, scale=1.4)
b.at((.0245, .040, .130)); b.paint(PLASTIC, "3a3d40"); b.box((.016, .046, .070), .003, 2); b.at()
for z in (.112, .150): t, bo, hw = interp(z, ROWS); wire(b); b.wrap([(.034, .066), (0, t + .0006), (-hw, t - .004), (-hw * 1.01, .045), (-hw * .7, bo), (.012, bo - .001), (.034, .015)], 3, .0024, .0011, z, tints=copper(22, 90 + int(z * 1000)), sides=4)
# ---------------------------------------------------------------- sight: lens barrel on a cut plate
b.group = 4; b.at((0, .160, -.015)); b.paint(METAL, "3c3f42", .6); b.lathe([(-.024, .0192), (-.019, .0200), (.019, .0200), (.021, .0212), (.028, .0212)], 22); b.lathe([(.028, .0212), (.028, .0180)], 22, flip=False); b.lathe([(-.024, .0170), (-.024, .0192)], 22, flip=False)
k = len(b.pos); b.lathe([(-.024, .0170), (.018, .0172), (.028, .0180)], 22); b.nor[k] = -b.nor[k]; b.idx[k] = b.idx[k][:, ::-1]
b.paint(CARBON, "33363a", crease=30); b.at((-.0245, .1155, -.012)); b.box((.0030, .078, .026), .001); b.at((-.012, .1412, -.012)); b.box((.026, .003, .022), .001)
for y, z in ((.066, -.019), (.066, -.004), (.146, -.012)): b.paint(METAL, "8a8d90", .9); b.at((-.0255, y, z), rot((0, 1, 0), np.pi / 2)); b.lathe([(0, .0034), (.0022, .0034), (.0028, .0028)], 6, caps=(False, True))
b.paint(PLASTIC, "2c2e30"); b.at((-.0315, .128, -.012)); b.box((.012, .020, .040), .003, 2); b.at(); wire(b); b.tube(smooth([(-.0315, .139, -.002), (-.030, .152, .001), (-.022, .162, -.002), (-.0195, .163, -.008)], 4), .0011, 5)
# ---------------------------------------------------------------- sling
b.group = 7; P = smooth([(-.0195, .030, .192), (-.034, .012, .150), (-.046, -.004, .060), (-.050, -.012, -.060), (-.047, -.004, -.200), (-.036, .020, -.330), (-.0215, .046, -.408)], 6); t = norm(np.gradient(P, axis=0)); R = []; U = [norm(V(0, 1, 0) - d * d[1]) for d in t]
for p, d, u in zip(P, t, U): n = np.cross(d, u); R.append(np.array([p + u * a * .013 + n * c * .0016 for a, c in ((1, .4), (.8, 1), (0, 1.1), (-.8, 1), (-1, .4), (-1, -.4), (-.8, -1), (.8, -1), (1, -.4))]))
b.paint(BIRCH, "a98a6a", crease=50); b.loft(R)
for k in (.0105, -.0105): wire(b); q = P + np.array([u * k + np.cross(d, u) * .0018 for d, u in zip(t, U)]); b.tube(q, .0011, 4, tints=copper(len(q), 99))
b.group = 0; b.at(); by = {}
for m, i in zip(b.meta, b.idx): k = (int(m[0, 1]) >> 4, int(m[0, 0])); by[k] = by.get(k, 0) + len(i)
print("first bow", sum(v for k, v in by.items() if k[0] in (0, 10)), "all fitted", sum(v for k, v in by.items() if k[0] not in (8, 9, 10))); b.save(OUT + "/crossbow.raw", .035)

l = Forge(2); l.paint(GLAZE, "202428"); l.at((0, .160, -.015)); a = np.arange(28) * 2 * np.pi / 28; X = np.concatenate([[[0, 0, 0]], np.stack([np.cos(a), np.sin(a), a * 0], 1) * .0174]); l.add(X, [[0, 1 + i, 1 + (i + 1) % 28] for i in range(28)], X[:, :2] / .0174); l.save(OUT + "/sight_lens.raw")

# ================================================================ bolts
def shaft(f, seed, lo=-.232, hi=.26):
    r = np.random.default_rng(seed); zs = np.linspace(lo, hi, 14); R = []; bend = r.normal(0, .0005, (14, 2)); bend[[0, -1]] = 0
    for i, z in enumerate(zs): a = np.arange(7) * 2 * np.pi / 7 + .25; k = .0061 + r.normal(0, .00022, 7) - (.0012 if i == 0 else 0); R.append(np.stack([np.cos(a) * k + bend[i, 0], np.sin(a) * k + bend[i, 1], np.full(7, z)], 1))
    f.paint(PINE, "b7976b", crease=14); f.loft(R, cap_layer=END, cap_tint="a98a60", scale=1.3)
def vanes(f):
    f.paint(BIRCH, "a58c70", crease=20); O = [(.150, 0), (.166, .0085), (.196, .0125), (.232, .0128), (.246, .0095), (.249, 0)]
    for a in (0, np.pi / 2, np.pi):
        d = V(np.cos(a), np.sin(a), 0); n = V(-np.sin(a), np.cos(a), 0)
        for sg in (1, -1):
            X = np.array([V(0, 0, z) + d * (.0052 + h) + n * sg * .00035 for z, h in O]); F = np.array([[0, i, i + 1] for i in range(1, 5)]); q = np.cross(X[2] - X[0], X[3] - X[0]) @ n * sg
            f.add(X, F if q > 0 else F[:, ::-1], np.array(O) * 6)
    wire(f)
    for z in (.149, .247): f.wrap(ellipse(0, 0, .0062, .0062, 7), 3, .0014, .0006, z - .002, sides=3, tints=copper(24, int(z * 999)))
def lash(f, z0, turns, r=.0009, o=.0066, seed=3): wire(f); f.wrap(ellipse(0, 0, o, o * .95, 8), turns, r * 2.1, r, z0, sides=4, tints=copper(turns * 8 + 3, seed))
def chip(f, outline, t, edge, face=GLAZE, tint="d9d3c4", atlas=None, bev=.0013, curve=0.):
    """A flat shard in the XZ plane: finished faces, raw broken edge with small flakes. atlas: u, v at the middle, atlas per metre, both sides"""
    O = np.array(outline, float); m = len(O); c = O.mean(0); n2 = lambda P, z: np.stack([P[:, 0], z - curve * P[:, 0] ** 2, P[:, 1]], 1); rr = np.random.default_rng(m); I = O + norm(c - O) * (bev * rr.uniform(.6, 1.7, m))[:, None]
    f.paint(face, tint, 0., 25)
    for sg in (1, -1):
        X = np.concatenate([n2(I, sg * t / 2), n2(c[None], sg * t / 2)]); F = np.array([[i, (i + 1) % m, m] for i in range(m)]); F = F if np.cross(X[1] - X[0], X[m] - X[0])[1] * sg > 0 else F[:, ::-1]
        A = np.stack([atlas[0] + (X[:, 0] - c[0]) * atlas[2], atlas[1] + (X[:, 2] - c[1]) * atlas[3], np.ones(len(X))], 1) if atlas and (sg > 0 or atlas[4]) else None
        f.add(X, F, X[:, [0, 2]] * TILE[face], A=A)
    f.paint(SKIN, edge, 0., 18); f.grid([n2(I, t / 2), n2(O, t * .22), n2(O + norm(c - O) * .0004, -t * .22), n2(I, -t / 2)])
S1 = [(0, -.2600), (.0036, -.2535), (.0082, -.2440), (.0118, -.2360), (.0125, -.2290), (.0088, -.2215), (.0060, -.2180), (-.0052, -.2170), (-.0098, -.2230), (-.0112, -.2320), (-.0070, -.2425), (-.0040, -.2520)]
def bolt(name, seed, make): f = Forge(seed); shaft(f, seed); vanes(f); make(f); f.save(f"{OUT}/{name}.raw", .02)
def mug_head(f): f.at((0, .0003, 0), rot((0, 0, 1), .15)); chip(f, S1, .0042, "b8a68c", atlas=(.36, .24, 6., 12., False), curve=9.); f.at(); lash(f, -.2285, 8)
def carbon_head(f): chip(f, [(0, -.2600), (.0048, -.2470), (.0095, -.2320), (.0102, -.2280), (.0060, -.2230), (.0052, -.2100), (-.0052, -.2100), (-.0060, -.2230), (-.0102, -.2280), (-.0095, -.2320), (-.0048, -.2470)], .0024, "8f9498", CARBON, "3a3e42", bev=.0021); lash(f, -.2240, 8, seed=8)
def shock_head(f):
    f.paint(PLASTIC, "5d6a58"); f.lathe([(.200, .0062), (.203, .0082), (.240, .0082), (.2425, .0070)], 14, caps=(True, True)); f.paint(METAL, "9a9da0", .9); f.lathe([(.2420, .0062), (.2440, .0060)], 12, caps=(False, True))
    for x in (-.0036, .0036): f.paint(METAL, CU, .9, 60); f.at((x, 0, 0)); f.lathe([(.238, .0016), (.2555, .0014), (.2600, .0003)], 7)
    f.at(); wire(f); f.tube(smooth([(.0060, .005, -.236), (.0092, .001, -.225), (.0085, .002, -.208), (.0066, .001, -.190)], 4), .0008, 5); lash(f, -.2130, 5, o=.0086, seed=4); lash(f, -.1960, 5, seed=5)
bolt("bolt_mug", 21, mug_head); bolt("bolt_carbon", 22, carbon_head); bolt("bolt_shock", 23, shock_head)
for i, n in enumerate(("mug", "carbon", "shock")):
    f = Forge(24 + i); shaft(f, 24 + i, -.10, .26); vanes(f); r = np.random.default_rng(i); f.paint(TORN, "d2b184", crease=22)
    for _ in range(9): a, q = r.uniform(0, 6.28), r.uniform(0, .0042); l_ = r.uniform(.006, .045); c = V(np.cos(a) * q, np.sin(a) * q, 0); f.loft([np.array([c * (1 + .3 * (1 - k)) + V(x * .002 * k, y * .002 * k, -.099 - l_ * (1 - k)) for x, y in ((1, 1), (-1, 1), (-1, -1), (1, -1))]) for k in (1., .5, .05)])
    f.save(f"{OUT}/bolt_{n}_broken.raw", .02)
# quiver: birch bark sewn with wire, a leather mouth
q = Forge(5); q.paint(BIRCH, "b8a184", crease=40); q.lathe([(-.20, .030), (-.198, .036), (-.10, .040), (.04, .046), (.135, .050)], 20, axis=1, caps=(True, False)); k = len(q.pos); q.paint(BIRCH, "7a5f48"); q.lathe([(.135, .0465), (0, .041), (-.17, .031)], 20, axis=1, caps=(False, False)); q.nor[k] = -q.nor[k]; q.idx[k] = q.idx[k][:, ::-1]
q.paint(RUBBER, "4b382b", crease=50); q.lathe([(.118, .0498), (.119, .0518), (.139, .0522), (.1405, .0500), (.139, .0470)], 20, axis=1)
for y in (-.165, -.02, .095): R_ = np.interp(y, [-.198, -.10, .04, .135], [.036, .040, .046, .050]) + .0002; wire(q); q.wrap(ellipse(0, 0, R_, R_, 16), 2, .0024, .0010, y, axis=1, sides=4, tints=copper(35, int(y * 1000) + 300))
q.save(OUT + "/quiver.raw", .06)
# sparks: streaks, direction and speed in the colour
r = np.random.default_rng(9); s = Forge(9)
for i in range(26):
    d = r.normal(size=3); d[2] = abs(d[2]) * 1.2 + .3; d = d / np.linalg.norm(d); X = np.array([[-1e-3, 0, 0], [1e-3, 0, 0], [1e-3, 1e-3, 0], [-1e-3, 1e-3, 0]]); k = s.n
    s.pos.append(X); s.nor.append(np.tile([0, 0, 1.], (4, 1))); s.uv.append(np.array([[-1, 0], [1, 0], [1, 1], [-1, 1.]])); s.col.append(np.tile(d * .5 + .5, (4, 1))); s.meta.append(np.tile([r.random(), 0], (4, 1))); s.extra.append(np.zeros((4, 4))); s.idx.append(np.array([[0, 1, 2], [0, 2, 3]]) + k); s.n += 4
s.save(OUT + "/spark.raw")
