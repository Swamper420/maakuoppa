"""Coat, trousers and felt boots seen from the wearer's own eyes, and the two sleeves: one mesh, one draw call.  bake_body.py <out>
Bone space: every part is modelled at its own origin and hangs on one bone (sleeves on two). view.gd moves the bones.
 0 chest (origin at the breastbone, -Z forward, +Y to the head)  1 skirt  2,3 thighs (origin hip, -Y to the knee)  4,5 shins (origin knee)
 6,7 forearms (origin wrist, +Z to the elbow)  8,9 upper arms (origin elbow, +Z to the shoulder). Left first."""
import sys; from sdflib import *
OUT = sys.argv[1]; names = ['chest', 'skirt', 'thigh_l', 'thigh_r', 'shin_l', 'shin_r', 'fore_l', 'fore_r', 'upper_l', 'upper_r']
CLOTH, BELT = 0., 1.
def ring(P, y0, y1, prof, squash=1.0, z0=0.0):      # tube along Y with radius profile, open to the eye from above
    q = np.sqrt((P[:, 0])**2+((P[:, 2]-z0)/squash)**2); return (q-prof(P[:, 1]))*min(squash, .85)
def fold(P, s, a, o=0.): return fbm(P, s, 3, o)*a
def chest(P):
    pr = lambda y: interp(y, [-.42, -.30, -.12, .04, .14, .20], [.186, .176, .196, .200, .165, .110])
    d = ring(P, 0, 0, pr, .72, .045); d = smax(d, np.abs(P[:, 1]+.12)-.30, .02)
    lap = box(P, v(.035, -.13, -.100), v(.012, .30, .012), .008)             # the overlapping front edge
    return smin(d, lap, .012)+fold(P, (14, 7, 14), .012)+fold(P, (40, 22, 40), .004, 3.)
def collar(P): q = torus(P*v(1, 1.25, 1), v(0, .19, .035), v(0, 1, -.35), .098, .022); return q+fold(P, 30, .006)
def belt(P):
    q = np.sqrt(P[:, 0]**2+((P[:, 2]-.045)/.72)**2); return smax(np.abs(q-.186)*.72-.005, np.abs(P[:, 1]+.335+.012*np.sin(P[:, 0]*9))-.024, .004)
def buckle(P): return smax(box(P, v(-.02, -.335, -.097), v(.026, .031, .005), .003), -box(P, v(-.02, -.335, -.10), v(.018, .022, .02), .002), .002)
def pocket(P): return box(P, v(-.095, -.03, -.090), v(.052, .062, .010), .008)+fold(P, 30, .003)
def flap(P): return box(P, v(-.095, .035, -.099), v(.056, .022, .008), .006)+fold(P, 40, .003)
def skirt(P):
    pr = lambda y: interp(y, [-.44, -.30, -.10, .02], [.262, .240, .205, .184]); q = ring(P, 0, 0, pr, .74, .045)
    a = np.arctan2(P[:, 0], -(P[:, 2]-.045)); q += np.sin(a*9+fbm(P, 6, 2)*4)*.010*smooth(.0, -.35, P[:, 1])
    d = np.abs(q)-.006; return smax(d, np.abs(P[:, 1]+.20)-.215, .008)+fold(P, (12, 5, 12), .010)
def thigh(P): return smax(capsule(P, v(0, .02, 0), v(0, -.43, 0), .088, .064), P[:, 1]-.03, .02)+fold(P, (22, 34, 22), .012)
def shin(P): return capsule(P, v(0, .01, 0), v(0, -.20, 0), .066, .062)+fold(P, (22, 40, 22), .014)
def boot(P):          # huopikas: thick grey felt, no laces
    d = capsule(P, v(0, -.17, .004), v(0, -.40, .006), .068, .060); f = capsule(P, v(0, -.425, .02), v(0, -.435, -.155), .050, .046)
    return smax(smin(d, f, .045), -(P[:, 1]+.478), .006)+fold(P, (18, 26, 18), .008)
def sole(P): return smax(box(P*v(1, 1, 1), v(0, -.481, -.065), v(.047, .006, .145), .006), -9+P[:, 1]*0, .01)
L1, L2 = .262, .28
def srad(z): return interp(z, [-.02, .0, .05, .15, .262, .40, .52, .56], [.0500, .0505, .0530, .0575, .0620, .0680, .0760, .0720])
def sleeve(P):
    z = P[:, 2]; r = np.sqrt(P[:, 0]**2+(P[:, 1]*1.05)**2)
    rolls = np.abs(np.sin(np.pi*(z+.012*np.sin(3*np.arctan2(P[:, 0], P[:, 1]))+fbm(P, 9, 1)*.05)/.075))**.6
    d = (r-srad(z)-(rolls-.6)*.0085*smooth(.02, .07, z))*.75+fold(P, (26, 26, 48), .009)+fold(P, (70, 70, 90), .002, 5.)
    d = smax(d, np.abs(z-.27)-.285, .006); return smax(d, -np.maximum(r-(srad(z)-.007), z-.05), .003)
def cuffband(P): z = P[:, 2]; r = np.sqrt(P[:, 0]**2+(P[:, 1]*1.05)**2); return smax(np.abs(r-.0525)-.0045, np.abs(z-.006)-.018, .003)+fold(P, 40, .003)
def cu(a, b, tile, t): return cyl_uv(v(*a), v(*b), tile, t)
YU = cu((0, .3, .045), (0, -.5, .045), .06, 18); LU = cu((0, .1, 0), (0, -.6, 0), .06, 7); ZU = cu((0, 0, -.1), (0, 0, .6), .06, 6)
def bw(i):
    def f(V, p): W = np.zeros((len(V), 4), F); W[:, 0] = 1; I = np.zeros((len(V), 4), F); I[:, 0] = i; return I, W
    return f
coat, trouser, felt, hide, brass = (.205, .135, .085), (.110, .112, .118), (.235, .225, .210), (.150, .088, .050), (.42, .34, .20)
lo, hi = v(-.32, -.62, -.30), v(.32, .34, .36)
def P_(n, f, h, t, layer, c, uv, l=lo, u=hi, hide_=.004): return Part(n, f, l, u, h, t, layer, c, uv, hide=hide_)
sets = [
 (0, [P_('chest', chest, .0055, 1500, 0, coat, YU), P_('collar', collar, .004, 500, 0, tuple(x*.8 for x in coat), YU), P_('belt', belt, .003, 420, 1, hide, YU), P_('buckle', buckle, .0028, 160, 2, brass, YU),
      P_('pocket', pocket, .004, 160, 0, coat, YU), P_('flap', flap, .003, 160, 0, coat, YU)]),
 (1, [P_('skirt', skirt, .005, 1500, 0, coat, YU)])]
legs = [(2, [P_('thigh', thigh, .0055, 420, 0, trouser, LU)]), (4, [P_('shin', shin, .0055, 320, 0, trouser, LU), P_('boot', boot, .0045, 620, 3, felt, LU), P_('sole', sole, .003, 120, 1, (.03, .028, .026), LU)])]
def sw(V, p):
    s = smooth(L1-.05, L1+.05, V[:, 2]); I = np.zeros((len(V), 4), F); I[:, 0] = 0; I[:, 1] = 1; return I, np.stack([1-s, s, s*0, s*0], 1).astype(F)
sl = build([P_('sleeve', sleeve, .0032, 2600, 0, coat, ZU, v(-.1, -.1, -.04), v(.1, .1, .58)), P_('band', cuffband, .0024, 420, 0, tuple(x*.72 for x in coat), ZU, v(-.1, -.1, -.04), v(.1, .1, .58))], sw)
out = []
def add(m, mp, mir=False):
    m = {k: a.copy() for k, a in (mirror_x(m) if mir else m).items()}; b = m['bi'].astype(int); m['bi'] = np.array(mp)[b].astype(F); out.append(m)
for i, ps in sets: add(build(ps, bw(0)), [i]*4)
for i, ps in legs: m = build(ps, bw(0)); add(m, [i+1]*4); add(m, [i]*4, True)
# the upper arm part of the sleeve is modelled from the wrist on: its bone rests at the elbow
add(sl, [7, 9, 0, 0]); add(sl, [6, 8, 0, 0], True)
r = {k: [] for k in out[0]}; base = 0
for m in out:
    for k in r: r[k].append(m[k]+base if k == 'idx' else m[k])
    base += len(m['pos'])
save(OUT+'/coat.bin', {k: np.concatenate(a) for k, a in r.items()}, {'elbow': L1, 'upper': L2})
