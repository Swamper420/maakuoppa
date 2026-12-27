"""Every one-shot. Physical models where physics is simple, CC0 recordings where it is not (snow, breath, twigs)."""
from dsp import *

REG = {}
def sound(name, count=6, lv=-18.0, stereo=False, **kw):
    def deco(fn): REG[name] = (fn, count, lv, stereo, kw); return fn
    return deco


def pick(xs, i): return xs[i % len(xs)]


# ================================================================== snow
# 3363: heavy boots in soft snow (dark, 400 Hz). 2890: steps in cold dry snow (bright, 4.5 kHz).
SOFT = [(.10, .52), (1.02, .55), (1.90, .65), (2.90, .45), (3.88, .44), (6.62, .36), (10.30, .38), (11.22, .32), (12.24, .33), (13.18, .36), (14.94, .46), (15.48, .7), (16.66, .5), (17.36, .72), (20.46, .58), (22.96, .52), (24.84, .58), (28.64, .62)]
DRY = [(2.70, .42), (5.13, .42), (6.34, .36), (7.46, .45), (8.75, .5), (10.02, .42), (11.19, .43), (12.40, .4), (15.98, .4), (17.21, .36), (18.35, .42), (19.53, .58), (21.98, .43), (24.26, .48), (26.50, .5), (30.13, .5), (36.08, .5), (37.34, .42), (41.92, .43), (54.88, .5)]


def crush(dur, r, f=1500, dens=2400, shape=None, tau=(.0005, .005), spread=.6):
    """Snow giving way under load: fracture grains follow the loading rate."""
    shape = shape or (lambda t: np.sin(np.pi * min(max(t / dur, 0), 1)) ** .8)
    g = grains(dur, r, lambda t: dens * shape(t), f, spread, tau, 1.5, .7, shape); e = np.interp(t_(dur), np.linspace(0, dur, 256), [shape(t) for t in np.linspace(0, dur, 256)])
    return unit(g) + .10 * lp(hp(white(len(g), r), 250), f * 1.6) * e * (1 + .4 * smooth_rand(len(g), r, 40)).clip(0)


def squeak(dur, r, f0, rise=.18, rough=.12):
    """Cold snow under a boot: ice bonds stick and slip. A pulse train near f0 whose rate climbs as the load does,
    broken up by the grain structure. Never a clean tone."""
    n = n_(dur); o = np.linspace(0, 1, n); e = np.sin(np.pi * o ** .8) ** 1.2
    rate = f0 * (1 - rise / 2 + rise * o ** 1.4) * (1 + rough * smooth_rand(n, r, 34) + .05 * smooth_rand(n, r, 160))
    s = glottal(rate, r, .3, .10, .5) * (.25 + .75 * (smooth_rand(n, r, 42) > -.3)) ; s = lp(s, 9000)
    y = formants(s, [(f0 * 1.05, 420, 0), (f0 * 2.2, 700, -3), (f0 * 3.7, 1300, -8), (f0 * 6, 2500, -13)])
    return unit(y * e * (.6 + .4 * smooth_rand(n, r, 22)).clip(0))


def boot(i, r, soft=1.0, dry=.5, heel=.5):
    a = pick(SOFT, i * 5 + int(r.integers(3))); b = pick(DRY, i * 3 + int(r.integers(3)))
    s = unit(rec("3363", *a, a=.01, b=.12, speed=r.uniform(.92, 1.05))); d = unit(tilt(hp(rec("2890", *b, a=.02, b=.12, speed=r.uniform(.85, 1.0)), 250), [(200, -6), (900, 0), (4000, -2), (9000, -9)]))
    y = mix(.72, (s, .0, 20 * np.log10(soft + 1e-9)), (d, .015, 20 * np.log10(dry + 1e-9)), (thump(.22, 95, 52, .035), .012, 20 * np.log10(heel + 1e-9)))
    return y


@sound("step/snow", 10, -20)
def step_snow(i, r): return boot(i, r, .8, .55, .32)


@sound("step/cold", 10, -20)
def step_cold(i, r):      # below about -18: drier, higher, and it squeaks
    y = .62 * unit(boot(i, r, .3, 1.0, .25)); s = squeak(r.uniform(.24, .34), r, r.uniform(560, 760)); add(y, s, .05, .30); return y


@sound("snow/squeak", 8, -23)
def snow_squeak(i, r): return mix(.5, (squeak(r.uniform(.22, .4), r, r.uniform(700, 1150)), .01, 0), (crush(.4, r, 3200, 900), .02, -14))


@sound("step/crust", 7, -19)
def step_crust(i, r):     # a wind crust holds for a moment, breaks as a plate, then the foot drops through
    y = mix(.75, (unit(boot(i, r, 1, .5, .4)), .055, -5)); c = grains(.5, r, lambda t: 4200 * np.exp(-t / .02) + 700 * np.exp(-t / .12), 1700, .5, (.001, .007), 1.3, .35, lambda t: np.exp(-t / .08)); add(y, unit(c), .03, .75)
    p = modal(.12, r.uniform(330, 420) * np.array([1, 1.9, 3.1, 4.4]), [.014, .010, .007, .005], [1, .8, .6, .4], r, True); add(y, unit(p), .03, .4); return y


@sound("step/ice", 7, -20)
def step_ice(i, r):       # a boot on lake ice with a skin of wind-packed snow: hard, dead, a faint ring of the plate
    y = mix(.6, (thump(.2, 130, 78, .028), .01, -2), (unit(boot(i, r, .3, 1, 0)), .0, -9)); g = hit_body(strike(1.6, r), modal(.4, r.uniform(560, 700) * np.array([1, 1.42, 2.3, 3.4, 5.2]), [.03, .025, .018, .012, .008], [1, .7, .5, .35, .2], r, True)); add(y, unit(g), .01, .32); return y


@sound("step/wood", 7, -20)
def step_wood(i, r):      # floor boards on beams over a pit: a low knock with air under it
    f = r.uniform(88, 112); b = hit_body(strike(5, r), modal(.5, f * np.array([1, 1.62, 2.35, 3.6, 5.1, 7.7]), [.075, .055, .04, .026, .016, .009], [1, .8, .55, .4, .22, .12], r, True))
    y = mix(.7, (unit(b), .005, 0), (unit(rec("3363", *pick(SOFT, i + 4), a=.01, b=.1)), .02, -14))
    if i % 3 == 0: add(y, creak(.3, r, 40, 420), .12, .10)
    return y


@sound("step/rock", 5, -21)
def step_rock(i, r): return mix(.5, (unit(crush(.22, r, 2600, 1500, lambda t: np.exp(-t / .06))), .0, -3), (thump(.12, 190, 120, .016), .004, -4), (unit(rec("2890", *pick(DRY, i + 2), a=.02, b=.1)), .02, -13))


@sound("step/moss", 6, -21)
def step_moss(i, r):      # frozen moss and needles under dense spruce: soft body, dry stalks breaking
    g = grains(.5, r, lambda t: 420 * np.exp(-((t - .12) / .09) ** 2), 3600, .5, (.0006, .004), 1.3, .35); return mix(.6, (unit(lp(boot(i, r, 1, .25, .5), 1700)), .0, 0), (unit(g), .0, -8))


@sound("snow/crawl", 8, -21)
def crawl(i, r):          # a body dragged through a drift: long shove, cloth, no impact
    d = r.uniform(.75, 1.0); a = rec("2890", *pick(DRY, i * 3 + 1), a=.12, b=.2, speed=.55); a = unit(tilt(a, [(150, 0), (600, 3), (2500, -4), (8000, -16)])); g = unit(crush(d, r, 1100, 1900, lambda t: np.sin(np.pi * t / d) ** .9 * (1 + .35 * np.sin(19 * t + i))))
    c = unit(hp(rec("1104", *pick([(.3, .55), (1.38, .55), (2.55, .55), (6.36, .42), (7.9, .46)], i), a=.1, b=.15), 500)); return mix(d + .15, (g, .02, -2), (a, .04, -4), (lp(c, 5000), .05, -17))


@sound("snow/dig", 10, -19)
def dig(i, r):            # a clawed stroke: mitten bites, snow shears, the scoop comes free
    d = r.uniform(.42, .6); g = unit(crush(d, r, 1700, 3000, lambda t: (1 - np.exp(-t / .03)) * np.exp(-((t - .15) / .16) ** 2) + .45 * np.exp(-((t - .34) / .05) ** 2)))
    a = unit(tilt(rec("2890", *pick(DRY, i * 7 + 2), a=.02, b=.15, speed=r.uniform(.7, .85)), [(150, 2), (900, 2), (4000, -3), (9000, -12)])); return mix(d + .1, (g, .0, -2), (a, .02, -2), (thump(.15, 120, 70, .03), .02, -11))


@sound("snow/crumble", 8, -26)
def crumble(i, r):        # what falls back into the hole
    d = r.uniform(.6, 1.0); g = unit(grains(d, r, lambda t: 700 * np.exp(-t / .22) * min(1, t / .03), 1900, .6, (.0004, .003), 1.5, .7, lambda t: np.exp(-t / .3))); y = mix(d + .1, (g, 0, 0))
    for _ in range(int(r.integers(3, 7))): add(y, unit(crush(.07, r, 1200, 3000)), d * r.random() ** 1.4, r.uniform(.1, .35))
    return y


@sound("snow/body", 4, -17)
def body_fall(i, r):      # a man going down into a drift
    b = unit(lp(rec("2452", .05, .55, b=.2, speed=.8), 900)); y = mix(1.3, (thump(.4, 88, 40, .075), .02, 0), (b, .0, -4), (unit(crush(.55, r, 1000, 4200, lambda t: np.exp(-t / .13))), .02, -3), (unit(boot(i, r, 1, .5, 0)), .09, -7)); add(y, crumble(i, r), .35, .3); return y


@sound("snow/settle", 6, -25)
def settle(i, r):         # shifting weight, kneeling, rolling
    a = pick(SOFT, i * 5 + 2); return mix(.9, (unit(lp(rec("3363", *a, a=.05, b=.2, speed=.75), 2600)), 0, 0), (unit(crush(.6, r, 1400, 800)), .1, -9))


@sound("snow/pack", 6, -21)
def pack(i, r): return mix(.6, (unit(crush(.4, r, 1300, 3000, lambda t: (t / .4) ** 1.3 * np.exp(-((t - .28) / .12) ** 2))), 0, 0), (thump(.2, 110, 62, .035), .26, -8))      # pulling snow over oneself and patting it


@sound("snow/slide", 5, -20)
def slide(i, r):          # a spruce lets go of its load: hiss down through the branches, a soft heavy whump, the branch swings back
    y = np.zeros(n_(2.6)); fall = r.uniform(.55, .85); n = n_(fall + .15); o = np.linspace(0, 1, n); h = svf(colored(n, r, -2), 700 + 2600 * o, .6) * o ** 1.6 * np.minimum(1, (1 - o) * 14); add(y, unit(h), 0, .30)
    add(y, unit(grains(1.0, r, lambda t: 900 * min(1, t / .4), 2300, .5, (.0004, .003), 1.6, .8, lambda t: min(1, t / .5))), 0, .22)
    for k in range(int(r.integers(2, 5))):
        at = fall + k * r.uniform(.04, .16); s = r.uniform(.6, 1); add(y, thump(.35, 82 / s, 38 / s, .07 * s), at, .75 * s); add(y, unit(crush(.4, r, 850, 4000, lambda t: np.exp(-t / .09))), at, .5 * s)
    add(y, unit(grains(1.4, r, lambda t: 420 * np.exp(-t / .5), 2700, .5, (.0004, .002), 1.7, .8, lambda t: np.exp(-t / .5))), fall + .1, .12); return y


# ================================================================== wood
def creak(d, r, rate=38, f=480, wander=.35, curve=None):
    """Stick-slip in wood: irregular pulses drive the resonances of a beam. rate = slips per second, f = body."""
    n = n_(d); c = np.ones(n) if curve is None else np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(curve)), curve); fr = rate * c * np.exp(wander * smooth_rand(n, r, 5) + .12 * smooth_rand(n, r, 40))
    x = np.zeros(n); ph = 0.0; k = 0
    inc = fr / SR; cum = np.cumsum(inc); hits = np.nonzero(np.diff(np.floor(cum)) > 0)[0]
    for h in hits:
        h = min(n - 40, h + int(r.normal(0, SR / rate * .06))); w = int(r.uniform(10, 34)); 
        if h > 0: x[h:h + w] += np.hanning(w) * r.lognormal(0, .55)
    b = f * r.uniform(.94, 1.06); y = formants(np.diff(x, prepend=0), [(b, b * .11, 0), (b * 1.83, b * .16, -1), (b * 2.9, b * .28, -2), (b * 4.7, b * .5, -5), (b * 8.1, b * 1.4, -9)])
    return unit(y * np.minimum(1, np.minimum(np.linspace(0, d, n) / .04, np.linspace(d, 0, n) / .08)))


@sound("dugout/groan", 6, -22)
def groan(i, r):          # the birch logs of the roof taking two hundred kilos
    d = r.uniform(1.1, 1.9); a = creak(d, r, r.uniform(15, 26), r.uniform(120, 175), .45, [1, 1.35, 1.2, .8]); b = creak(d, r, r.uniform(30, 44), r.uniform(260, 340), .3, [.7, 1.3, 1]); n = n_(d); o = np.linspace(0, 1, n)
    low = unit(lp(colored(n, r, -5), 140)) * np.sin(np.pi * o); return lp(mix(d + .1, (a, 0, 0), (b, .05, -8), (low, 0, -8)), 1500)


@sound("dugout/soil", 6, -27)
def soil(i, r):           # frozen soil and snow trickling between the logs onto cloth and boards
    d = r.uniform(1.0, 1.9); g = unit(grains(d, r, lambda t: 260 * np.exp(-((t - .3 * d) / (.33 * d)) ** 2), 2400, .55, (.0006, .003), 1.4, .55)); y = mix(d + .2, (g, 0, 0))
    for _ in range(int(r.integers(4, 9))): add(y, unit(modal(.05, r.uniform(700, 2300) * np.array([1, 2.3]), [.004, .002], [1, .5])), r.uniform(.1, d), r.uniform(.15, .5))
    return y


def knock(r, f, ms=1.6, d=.35, hard=1.0):     # two pieces of dry wood
    return unit(hit_body(strike(ms, r), modal(d, f * np.array([1, 1.58, 2.21, 3.35, 4.8, 6.9, 9.3]), np.array([.032, .026, .02, .013, .009, .006, .004]) , np.array([1, .8, .65, .5, .35, .22, .12]) * hard ** np.arange(7), r, True)))


AX = [2.19, 3.99, 5.74, 7.48, 9.27, 10.99, 12.71, 14.50, 16.23, 17.97, 19.75, 21.57, 23.42]
def axe(i, speed=1.0, d=.16): return unit(rec("0705", AX[i % len(AX)] - .008, d, a=.002, b=.08, speed=speed))      # a solid blow into a log


@sound("handle/wood", 6, -23)
def h_wood(i, r): return mix(.45, (knock(r, r.uniform(300, 420), 2.4, hard=.8), 0, 0), (knock(r, r.uniform(340, 520), 2.0, hard=.7), r.uniform(.05, .12), -9), (unit(lp(hp(rec("1104", .3 + i, .3, a=.05, b=.1), 600), 4000)), 0, -20))


@sound("handle/cloth", 6, -27)
def h_cloth(i, r): return unit(tilt(rec("0013", *pick([(3.2, .5), (4.1, .55), (4.9, .5), (7.2, .5), (8.0, .6), (8.9, .5)], i), a=.08, b=.2), [(150, 2), (1500, 0), (5000, -8), (12000, -20)]))


@sound("handle/small", 5, -28)
def h_small(i, r): return mix(.3, (unit(lp(hp(rec("0013", 3.3 + i * .4, .22, a=.03, b=.1), 300), 3000)), 0, -3), (knock(r, r.uniform(800, 1300), .9, .1), .06, -5))


@sound("handle/metal", 5, -25)
def h_metal(i, r):        # a spool, a cell pack, a hydraulic block in a mitten
    f = r.uniform(900, 1700); return mix(.5, (unit(modal(.3, f * np.array([1, 1.47, 2.13, 2.9, 4.3]), [.03, .024, .016, .01, .006], [1, .7, .6, .3, .2], r, True)), .03, -4), (h_cloth(i, r), 0, -8), (thump(.1, 180, 120, .015), .03, -8))


@sound("camp/hatch_open", 3, -17)
def hatch_open(i, r):     # a bar drawn back, frost bond breaking, heavy boards swung up with snow sliding off
    d = 2.1; y = mix(d, (axe(3 + i, 1.1), .02, -6), (unit(rec("0538", 6.48, 1.04, b=.3, speed=.9)), .22, -5), (creak(.9, r, 24, 230, .4, [.7, 1.3, 1.1]), .3, -10), (unit(crush(.9, r, 1300, 1500, lambda t: np.exp(-((t - .4) / .3) ** 2))), .5, -10), (unit(modal(.2, [620, 1130, 1800, 2700], [.03, .025, .015, .01], [1, .8, .5, .3])), .04, -13)); return y


@sound("camp/hatch_close", 3, -15)
def hatch_close(i, r):    # and shut: mass on a frame, the pit's air pushed out
    return mix(1.6, (creak(.45, r, 30, 240, .3, [1.2, .7]), 0, -13), (thump(.5, 78, 44, .09), .42, 0), (axe(6 + i, .62, .22), .42, -2), (unit(rec("0538", 13.73 + .35, .9, b=.4, speed=.85)), .40, -7), (unit(modal(.2, [560, 1010, 1700, 2500], [.03, .025, .015, .01], [1, .8, .5, .3])), .86, -11), (knock(r, 280), .87, -9), (crumble(i, r), .55, -15))


@sound("camp/shutter_open", 3, -23)
def shutter_open(i, r): return mix(.7, (unit(lp(rec("0554", 1.0 + i * 1.7, .4, a=.05, b=.15), 3000)), 0, -8), (creak(.35, r, 60, 700, .3, [.8, 1.4]), .02, -7), (knock(r, 520, 1.6), .38, -3))


@sound("camp/shutter_close", 3, -22)
def shutter_close(i, r): return mix(.7, (creak(.28, r, 66, 680, .3, [1.4, .8]), 0, -8), (knock(r, 430, 2.0), .28, 0), (thump(.1, 170, 110, .018), .28, -6))


@sound("camp/install", 3, -20)
def install(i, r):        # a part fitted to the bow: ratchet, two taps, wire drawn tight
    y = np.zeros(n_(2.6)); at = .05
    for k in range(7): add(y, unit(hp(rec("0794", 2.35 + .001 * k, .05, a=.001, b=.02), 500)), at, r.uniform(.12, .22)); at += r.uniform(.075, .1)
    add(y, unit(modal(.3, [1250, 2330, 3480, 5100], [.05, .03, .02, .01], [1, .6, .4, .2])), 1.05, .3); add(y, axe(i, 1.5), 1.05, .6); add(y, unit(modal(.3, [1310, 2400, 3600], [.05, .03, .02], [1, .6, .4])), 1.42, .35); add(y, axe(i + 1, 1.45), 1.42, .7)
    add(y, creak(.5, r, 90, 900, .2, [.7, 1.5]), 1.8, .18); return y


# ================================================================== Pekka
IN = [3.93, 7.68, 11.58, 15.14, 18.93, 22.77, 26.55, 34.27, 38.03, 41.93, 46.35]; OUTB = [5.02, 9.05, 12.75, 16.48, 20.27, 24.09, 27.83, 35.53, 39.45, 43.40, 47.67]
HIN = [1.44, 2.80, 4.23, 5.60, 7.02, 8.38, 12.63, 14.04, 16.95, 18.30, 21.15]; HOUT = [2.15, 3.55, 4.95, 6.36, 7.74, 9.14, 13.39, 14.84, 17.64, 19.04, 21.93]
def quiet(x, src="2195", at=2.75, d=.9): return denoise(x, rec(src, at, d, a=0, b=0), 1.0, -20)


@sound("pekka/in", 8, -27)
def b_in(i, r): return tilt(quiet(rec("2195", IN[i], 1.0, a=.08, b=.12)), [(80, -14), (250, -3), (700, 0), (3000, 2), (9000, -4)])
@sound("pekka/out", 8, -26)
def b_out(i, r): return tilt(quiet(rec("2195", OUTB[i], 1.45, a=.03, b=.35)), [(80, -14), (250, -2), (700, 0), (4000, 0), (9000, -5)])
@sound("pekka/in_hard", 8, -22)
def b_inh(i, r): return tilt(rec("1103", HIN[i], .62, a=.05, b=.09, speed=.94), [(80, -20), (250, -4), (900, 0), (3000, 2), (9000, -3)])
@sound("pekka/out_hard", 8, -21)
def b_outh(i, r): return tilt(rec("1103", HOUT[i], .60, a=.03, b=.14, speed=.9), [(80, -20), (250, 0), (900, 1), (4000, 0), (9000, -5)])


def tremble(x, r, f, depth):      # muscles shaking the breath: irregular, 8 to 11 Hz, deeper at the start
    n = len(x); p = np.cumsum(f * (1 + .10 * smooth_rand(n, r, 6))) / SR; m = np.maximum(0, np.sin(2 * np.pi * p)) ** .7; return x * (1 - depth + depth * 1.6 * m * (1 + .25 * smooth_rand(n, r, 9)).clip(.2))


@sound("pekka/in_cold", 6, -24)
def b_inc(i, r): return tremble(b_in(i + 1, r), r, r.uniform(8.5, 10.5), .75)
@sound("pekka/out_cold", 6, -24)
def b_outc(i, r): return tremble(b_out(i + 1, r), r, r.uniform(7.5, 9.5), .6)


def tube(x, L=.24, q=9.0):
    """A hollow twig: an open pipe of length L. Resonances at n c / 2L, the air jet hisses at its mouth."""
    f = 331.0 / (2 * (L + .006)); y = np.zeros(len(x))
    for k in range(1, 8): y += svf(x, np.full(len(x), f * k), np.full(len(x), q * (1 - .07 * k)), "band") * db(-3.2 * (k - 1))
    return y


@sound("pekka/in_twig", 6, -26)
def b_int(i, r):
    x = rec("2195", IN[i + 2], 1.0, a=.10, b=.10); e = np.sqrt(lp(x ** 2, 12).clip(0)); e /= e.max(); x = x + .5 * white(len(x), r) * e * rms(x) * 2; return .9 * unit(tube(x, .235 + .004 * (i % 3))) + .06 * unit(hp(white(len(x), r), 3500) * e ** 1.6) + .05 * unit(lp(x, 500))
@sound("pekka/out_twig", 6, -27)
def b_outt(i, r):
    x = rec("2195", OUTB[i + 2], 1.4, a=.06, b=.35); e = np.sqrt(lp(x ** 2, 12).clip(0)); e /= e.max(); x = x + .5 * white(len(x), r) * e * rms(x) * 2; return .9 * unit(tube(x, .235 + .004 * (i % 3), 7)) + .04 * unit(hp(white(len(x), r), 3000) * e ** 1.6) + .10 * unit(lp(x, 450))


TEETH = [.46, .56, .65, .74, .95, 1.03, 1.49, 1.79, 2.08, 2.47, 2.77, 2.87, 3.06, 3.48, 3.88]
@sound("pekka/teeth", 6, -26)
def teeth(i, r):          # a burst of jaw tremor, 9 to 12 closures a second, coming and going
    d = r.uniform(.9, 1.6); y = np.zeros(n_(d + .1)); at = .03; f = r.uniform(9, 12)
    while at < d: add(y, unit(rec("2190", TEETH[int(r.integers(len(TEETH)))] - .004, .04, a=.001, b=.02)), at, (.25 + .75 * np.sin(np.pi * at / d)) * r.uniform(.4, 1)); at += r.normal(1 / f, .009)
    return tilt(y, [(100, -8), (500, 0), (3000, 0), (9000, -5)])


@sound("pekka/chew_berry", 5, -23)
def chew_berry(i, r):     # frozen lingonberries: skins of ice that crack, then grit, then softer strokes with the mouth shut
    y = np.zeros(n_(2.5)); at = .03; ICE = [("2205", .53, .1), ("2205", .66, .1), ("2206", .52, .14), ("2206", .72, .14), ("2207", .28, .12), ("2207", .42, .12), ("2208", .24, .16), ("2205", 1.05, .12), ("2206", .86, .1)]
    for k in range(int(r.integers(5, 7))):
        g = .82 ** k; c = pick(ICE, i * 2 + k); add(y, lp(unit(rec(c[0], c[1], c[2], a=.002, b=.05, speed=r.uniform(.7, .9))), 5200 - 500 * k), at, .75 * g); m = pick([(1.69, .17), (6.29, .15), (7.03, .15), (7.69, .17), (11.47, .11)], i + k)
        add(y, unit(lp(rec("0407", *m, a=.01, b=.05), 2500)), at + .015, .55); add(y, unit(grains(.12, r, lambda t: 260, 4200, .3, (.0004, .0015), 1.3, .3)), at + .03, .20 * g); at += r.uniform(.36, .45)
    return tilt(y, [(80, -3), (300, 3), (1500, 0), (6000, -6), (12000, -16)])


@sound("pekka/chew_moss", 4, -26)
def chew_moss(i, r):      # reindeer moss: wet cardboard, dry stalks at first
    y = np.zeros(n_(2.6)); at = .04
    for k in range(5):
        m = pick([(2.01, .2), (2.48, .18), (2.94, .2), (3.45, .16), (4.88, .15), (5.37, .13), (8.92, .16), (9.48, .14)], i * 2 + k); add(y, unit(lp(rec("1594", *m, a=.015, b=.06, speed=.85), 2600)), at, .8); add(y, unit(grains(.16, r, lambda t: 500 * np.exp(-t / .05), 2500, .4, (.0005, .002), 1.4, .6)), at + .01, .4 * .7 ** k); at += r.uniform(.42, .52)
    return y


@sound("pekka/swallow", 3, -28)
def swallow(i, r): a = [(4.62, .3), (3.75, .33), (5.46, .26)][i]; return tilt(lp(rec("3247", *a, a=.02, b=.08, speed=[.95, .9, 1.0][i]), 1800), [(60, -6), (300, 2), (1500, -4)])


@sound("pekka/effort", 6, -24)
def effort(i, r):         # held breath let go through a tight throat while the string comes back
    a = [("1640", .06, .33), ("1640", 1.17, .17), ("1639", .82, .14), ("1639", 2.66, .13), ("1639", 3.54, .16), ("1640", 4.17, .16)][i]; v = lp(unit(rec(*a, a=.012, b=.07, speed=.8)), 3800); return mix(.95, (v, 0, 0), (unit(b_outh(i, r)), .08 + a[2] * .6, -10))


@sound("pekka/pain", 4, -19)
def pain(i, r):
    a = [("1639", 6.98, .36), ("1639", 7.60, .30), ("1640", .06, .34), ("1639", 1.82, .16)][i]; return mix(1.1, (lp(unit(rec(*a, a=.004, b=.09, speed=.86)), 5000), 0, 0), (unit(b_inh(i, r)), a[2] + .18, -11))


@sound("pekka/roar", 3, -13)
def roar(i, r):           # the skillet charge: a hoarse chest shout, nothing theatrical
    a = [("2109", 1.27, .85, 1.22), ("2107", 8.92, .95, 1.18), ("2110", .02, 1.2, 1.25)][i]; x = rec(a[0], a[1], a[2], a=.03, b=.16, speed=a[3]); x = tilt(x, [(70, -12), (160, 0), (500, 1), (1200, 4), (3000, 2), (8000, -6)]); return mix(1.6, (unit(x), 0, 0), (unit(b_inh(i, r)), a[2] / a[3] + .16, -14))


@sound("pekka/heart", 4, -24)
def heart(i, r):          # heard from inside: two low thuds through bone, no click
    t1 = thump(.22, 62, 44, .042, glide=.03); t2 = thump(.18, 78, 56, .028, glide=.02); x = mix(.6, (t1, .01, 0), (t2, .30 + .008 * (i % 2), -5), (unit(lp(rec("0243", .02, .5, a=.01, b=.2), 260)), .0, -9)); return lp(x, 240)


# ================================================================== the Mattaaja-3000
def twang(d, r, f, tau, bright=1.0, buzz=.5):
    """The braided copper string after the shot: tight, heavy, stopped by its own mass. Partials slightly sharp; pitch falls as the swing dies."""
    n = n_(d); t = t_(d); g = f * (1 + .10 * np.exp(-t / .025)); ph = 2 * np.pi * np.cumsum(g) / SR; y = np.zeros(n)
    for k in range(1, 26): y += np.sin(k * np.sqrt(1 + .0009 * k * k) * ph + r.random() * 6.28) * np.exp(-t / (tau / (1 + .11 * k))) * k ** (-1.0 / bright)
    return unit(y + buzz * .4 * sat(y * 2, 2.5) * np.exp(-t / (tau * .5)))


@sound("bow/shot", 5, -11)
def shot(i, r):           # string slap, both limbs stopping against it, 60 g leaving, and the wood's answer
    y = np.zeros(n_(.9)); add(y, thump(.3, 105, 62, .045, glide=.015), .004, .75)
    limb = unit(hit_body(strike(.55, r, .5), modal(.4, r.uniform(205, 225) * np.array([1, 1.71, 2.63, 3.9, 5.6, 8.1, 11.7, 16]), [.05, .042, .03, .021, .014, .009, .006, .004], [1, .95, .85, .75, .6, .5, .4, .3], r, True))); add(y, limb, .004, .95)
    add(y, unit(grains(.05, r, lambda t: 9000 * np.exp(-t / .006), 4200, .5, (.0002, .0012), 1.2, .5, lambda t: np.exp(-t / .006))), .003, .55); add(y, twang(.8, r, r.uniform(84, 92), .085, 1.15), .007, .5)
    add(y, unit(hp(rec("0549", .10, .2, a=.001, b=.1), 200)), .0, .45); n = n_(.12); w = bp(white(n, r), 700, 4200) * np.hanning(n); add(y, unit(w), .0, .14); return sat(y, 1.3)


@sound("bow/dry", 3, -12)
def dry(i, r):            # nothing took the energy: the whole ski shakes
    y = shot(i, r)[:n_(.9)] * .8; y = np.r_[y, np.zeros(n_(.3))]; b = unit(modal(1.0, r.uniform(150, 165) * np.array([1, 2.4, 3.9, 6.1]), [.12, .07, .04, .02], [1, .8, .5, .3], r, True)); add(y, b, .004, .5)
    for k in range(7): add(y, knock(r, 480 + 90 * k, .8, .1), .02 + .023 * k * (1 + .1 * k), .32 * .75 ** k)
    return sat(y, 1.2)


@sound("bow/split", 2, -10)
def split(i, r):          # the ski gives: a long grain fracture under full load, whip of the string, splinters
    y = np.zeros(n_(1.7)); add(y, unit(rec("1300", .165, .25, a=.001, b=.1, speed=.55)), .03, .9); add(y, unit(rec("1299", 3.74, .1, a=.001, b=.04, speed=.45)), 0, .55); add(y, limbcrack(r), .035, 1); add(y, thump(.3, 120, 55, .06), .035, .7); add(y, twang(.7, r, 61, .06, 1.3, .8), .05, .4)
    for k in range(16): add(y, unit(lp(rec("1301", *pick([(.52, .12), (2.17, .08), (4.04, .06), (7.12, .07), (13.77, .1)], k), a=.001, b=.03, speed=r.uniform(.6, .9)), 7000)), .05 + .5 * r.random() ** 2, r.uniform(.05, .3))
    for k in range(4): add(y, knock(r, r.uniform(350, 900), 1.2), r.uniform(.5, 1.2), r.uniform(.04, .14))
    return sat(y, 1.3)


def limbcrack(r, f=260): return unit(hit_body(strike(.3, r, .8), modal(.3, f * np.array([1, 1.7, 2.7, 4.1, 6.3, 9.7, 14.4, 21, 30]), [.03, .025, .02, .014, .01, .007, .005, .003, .002], [.8, .9, 1, .9, .8, .7, .6, .5, .4], r, True)))


@sound("bow/latch", 4, -18)
def latch(i, r):          # the string jumps the birch nut, the sear drops behind it
    return mix(.35, (knock(r, r.uniform(620, 700), .9, .2), .01, -2), (unit(modal(.15, [1850, 2960, 4300, 6100], [.018, .012, .008, .005], [1, .7, .5, .3], r, True)), .012, -9), (knock(r, r.uniform(410, 450), 1.4, .25), .058, 0), (thump(.08, 210, 140, .012), .058, -7))


@sound("bow/seat", 5, -23)
def seat(i, r):           # a pine stake sliding down a waxed groove until it touches the string
    d = r.uniform(.22, .32); n = n_(d); o = np.linspace(0, 1, n); s = bp(white(n, r), 700, 3600) * (.4 + .6 * np.abs(smooth_rand(n, r, 60))) * np.sin(np.pi * o ** .7) + .5 * unit(grains(d, r, lambda t: 500, 1900, .4, (.0006, .003), 1.3, .4))[:n]; return mix(d + .25, (unit(s), 0, -13), (knock(r, r.uniform(760, 900), .8, .15), 0, -10), (knock(r, r.uniform(560, 640), 1.1, .2), d, 0))


@sound("bow/tick", 10, -22)
def tick(i, r):           # one fibre of the ski letting go
    a = pick([("1299", 1.14, .03), ("1299", 2.79, .02), ("1299", 1.64, .02), ("1299", .26, .04), ("1301", 9.28, .02), ("1301", 8.70, .04), ("1301", 12.18, .03), ("1301", 15.11, .07), ("1301", 11.42, .02), ("1301", 12.71, .05)], i)
    return mix(.14, (unit(rec(a[0], a[1] - .003, a[2] + .01, a=.001, b=.012, speed=r.uniform(.5, .75))), 0, 0), (knock(r, r.uniform(500, 900), .3, .08), .003, -9))


@sound("bolt/fly", 5, -20)
def fly(i, r):            # seen from the shooter: a short flutter that drops away with the bolt
    d = 1.1; n = n_(d); o = np.linspace(0, 1, n); f = r.uniform(1050, 1250) * (1 - .12 * o); s = svf(white(n, r), f, 7, "band") + .7 * svf(white(n, r), f * 2.1, 5, "band") + .35 * bp(white(n, r), 1500, 7000); fl = 1 + .5 * np.sin(2 * np.pi * np.cumsum(46 * (1 - .15 * o)) / SR); return s * fl * np.minimum(1, o * 40) * np.exp(-o * 3.0)


@sound("bolt/snow", 6, -21)
def b_snow(i, r): return mix(.6, (thump(.18, 150, 74, .028), .002, 0), (unit(crush(.3, r, 1300, 5200, lambda t: np.exp(-t / .035))), 0, -2), (crumble(i, r)[:n_(.45)], .05, -15))


def stake(r, d=.5):       # what stands out of the target still shaking
    t = t_(d); f = r.uniform(46, 58); y = sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t / (.09 / k ** .7)) / k ** .8 for k in (1, 2, 3, 5)); return unit(y * (1 + .3 * np.sin(2 * np.pi * f * t)))


@sound("bolt/wood", 6, -15)
def b_wood(i, r): return mix(.8, (unit(rec("0548", [.135, .81, 1.605, .135, .81, 1.605][i] , .14, a=.001, b=.07, speed=r.uniform(.72, .95))), 0, 0), (axe(i + 2, r.uniform(1.0, 1.25)), 0, -4), (stake(r), .006, -8))


def shard(r, d=.5, n=9, f=3600):   # stoneware breaking
    y = np.zeros(n_(d)); 
    for k in range(n): g = f * r.uniform(.55, 1.9); add(y, unit(modal(.09, g * np.array([1, 1.53, 2.4, 3.3]), r.uniform(.006, .02) * np.array([1, .8, .6, .4]), [1, .7, .5, .3], r, True)), 0 if k < 2 else r.random() ** 2 * d * .7, 1 if k < 2 else r.uniform(.08, .45))
    return unit(y)


@sound("bolt/rock", 5, -15)
def b_rock(i, r): return mix(.8, (limbcrack(r, 420), 0, -3), (shard(r), .001, -2), (unit(grains(.3, r, lambda t: 5000 * np.exp(-t / .01), 3500, .5, (.0002, .0015), 1.2, .6, lambda t: np.exp(-t / .015))), 0, -3), (knock(r, 640, .7), .11 + .05 * r.random(), -13), (knock(r, 720, .7), .27, -18))


@sound("bolt/ice", 5, -15)
def b_ice(i, r):          # chips, and the plate itself: a small dispersive ping
    return mix(1.0, (limbcrack(r, 330), 0, -4), (unit(rec(*pick([("2205", .53, .12), ("2206", .72, .16), ("2207", .28, .12), ("2208", .24, .18), ("2205", 1.31, .1)], i), a=.001, b=.05)), 0, -2), (flex(.6, 6, r, .02), .0, -8))


@sound("bolt/metal", 5, -14)
def b_metal(i, r):        # tempered mug on steel plate
    f = r.uniform(520, 610); m = hit_body(strike(.25, r, .5), modal(.9, f * np.array([1, 1.59, 2.14, 2.92, 3.6, 4.9, 6.4, 8.8, 11.6, 15]), [.13, .12, .10, .08, .07, .05, .04, .03, .02, .012], [.6, .8, 1, .9, .8, .7, .6, .45, .35, .25], r, True)); return mix(1.0, (unit(m), 0, 0), (limbcrack(r, 380), 0, -6), (shard(r, .35, 6), .002, -10))


@sound("bolt/armor", 6, -14)
def b_armor(i, r):        # carbon laminate over a hollow: a hard crack, no ring, a dull box behind it
    f = r.uniform(215, 260); m = hit_body(strike(.35, r, .6), modal(.35, f * np.array([1, 1.66, 2.5, 3.9, 6.2, 9.4, 13.5, 19]), [.026, .02, .014, .009, .006, .004, .003, .002], [1, .8, .8, .7, .7, .6, .5, .4], r, True)); return mix(.6, (unit(m), 0, 0), (unit(grains(.12, r, lambda t: 8000 * np.exp(-t / .008), 5200, .5, (.0002, .0012), 1.1, .4, lambda t: np.exp(-t / .01))), 0, -5), (thump(.15, 130, 85, .022), .001, -4), (shard(r, .3, 5), .004, -14))


@sound("bolt/cable", 4, -14)
def b_cable(i, r):        # rubber and steel braid parting, then live copper touching carbon
    y = mix(1.1, (unit(lp(limbcrack(r, 200), 5000)), 0, 0), (unit(grains(.1, r, lambda t: 6000 * np.exp(-t / .012), 2600, .5, (.0004, .003), 1.2, .5, lambda t: np.exp(-t / .015))), 0, -4), (thump(.15, 160, 90, .02), 0, -4)); add(y, arcs(r, .7), .02, .6); return y


@sound("bolt/glass", 4, -14)
def b_glass(i, r): return mix(1.1, (limbcrack(r, 520), 0, -5), (unit(rec("0771", [.17, 1.97, 3.88, 6.26][i], .6, a=.001, b=.2)), 0, 0), (unit(rec("1591", .08, .7, a=.001, b=.3)), .01, -8))


@sound("bolt/glance", 5, -17)
def b_glance(i, r):       # deflected: a skid, then the bolt tumbling end over end
    d = 1.0; n = n_(d); o = np.linspace(0, 1, n); f = r.uniform(1500, 2100) * (1 - .35 * o); rot = r.uniform(17, 26); w = svf(white(n, r), f, 9, "band") * np.abs(np.sin(np.pi * np.cumsum(rot * (1 - .3 * o)) / SR)) ** 2 * np.exp(-o * 3.2)
    return mix(d + .1, (b_armor(i, r), 0, -5), (unit(hp(b_metal(i, r), 1200)), 0, -12), (unit(w), .012, -9))


@sound("bolt/break", 3, -20)
def b_break(i, r): return mix(.5, (unit(rec("1299", 3.74, .1, a=.001, b=.05, speed=.8)), 0, 0), (shard(r, .4, 7), .004, -5))


# ================================================================== the skillet
#  26 cm grey cast iron, 2.4 kg, held by its handle. A rimmed plate, so the ovalling mode sits high (about 650 Hz); the handle breaks
#  the symmetry and splits every pair by 2 to 5 per cent, which is the slow beating one hears. Grey iron damps itself: Q near 450.
PAN = [(655, 1.0), (688, .85), (1571, .95), (1648, .8), (1985, .35), (2794, .75), (2883, .6), (3349, .3), (3472, .28), (4248, .5), (4357, .45), (5010, .22), (5935, .33), (6071, .3), (7240, .2), (8420, .16), (9870, .12), (11600, .08)]


def pan(r, ms, d=2.2, q=450, damp=1.0, force=1.0):
    """ms = contact time: how hard the other thing is. A long contact cannot excite the high modes."""
    fs = np.array([f for f, _ in PAN]); w = r.uniform(.55, 1.25, len(fs)); a = np.array([g for _, g in PAN]) * w / (1 + (fs / 7000) ** 2)
    m = modal(d, fs * r.uniform(.997, 1.003), q * damp / (np.pi * fs) * (1 + fs / 9000), a, r, False); x = strike(ms, r, .25)
    if force > .5: k = n_(r.uniform(.011, .019)); x = np.r_[x, np.zeros(k), .22 * strike(ms * .8, r, .25)]      # it bounces once in the grip
    h = modal(d, [94, 171, 402], [.09, .06, .035], [1, .6, .5]); return unit(hit_body(x, m)) + .16 * unit(hit_body(x, h))


@sound("skillet/armor", 6, -9)
def sk_armor(i, r):       # on carbon plate over a machine's skull
    y = mix(2.3, (pan(r, .85), 0, 0)); shell = hit_body(strike(.9, r, .5), modal(.4, r.uniform(178, 205) * np.array([1, 1.7, 2.6, 4.1, 6.6, 10.2, 15]), [.032, .022, .015, .01, .006, .004, .003], [1, .9, .8, .6, .5, .4, .3], r, True)); add(y, unit(shell), 0, .8); add(y, thump(.35, 92, 54, .06), 0, .75); add(y, unit(grains(.12, r, lambda t: 6000 * np.exp(-t / .01), 4200, .5, (.0002, .0014), 1.1, .5, lambda t: np.exp(-t / .012))), .001, .35); return sat(y, 1.25)


@sound("skillet/metal", 5, -9)
def sk_metal(i, r):       # iron on steel: harder, brighter, the other part answers
    y = mix(2.4, (pan(r, .38), 0, 0)); f = r.uniform(380, 440); m = hit_body(strike(.4, r, .4), modal(.8, f * np.array([1, 1.52, 2.3, 3.1, 4.4, 6.2, 8.7, 12]), [.09, .08, .07, .05, .04, .03, .02, .012], [1, .9, .8, .7, .5, .4, .3, .2], r, True)); add(y, unit(m), 0, .55); add(y, thump(.3, 100, 60, .045), 0, .55); return sat(y, 1.2)


@sound("skillet/glass", 4, -9)
def sk_glass(i, r): return sat(mix(2.4, (pan(r, .6, q=380), 0, 0), (unit(rec("0771", [.17, 1.97, 3.88, 6.26][i], .7, a=.001, b=.3)), .001, -3), (unit(rec("1591", .08, 1.0, a=.001, b=.4)), .004, -10), (thump(.3, 95, 56, .05), 0, -3)), 1.2)


@sound("skillet/snow", 4, -17)
def sk_snow(i, r): return mix(1.0, (thump(.3, 86, 44, .06), 0, 0), (unit(crush(.4, r, 1000, 5200, lambda t: np.exp(-t / .06))), 0, -2), (pan(r, 4.5, .8, 450, .16, 0), 0, -17))


@sound("skillet/wood", 4, -12)
def sk_wood(i, r): return mix(1.8, (pan(r, 1.3, 1.8, 420, .8), 0, -3), (axe(i, .75, .2), 0, 0), (thump(.25, 105, 62, .04), 0, -4))


@sound("skillet/rock", 4, -11)
def sk_rock(i, r): return mix(2.2, (pan(r, .28), 0, 0), (limbcrack(r, 460), 0, -8), (unit(grains(.2, r, lambda t: 4000 * np.exp(-t / .01), 3900, .5, (.0002, .001), 1.2, .5, lambda t: np.exp(-t / .015))), 0, -8), (thump(.2, 110, 70, .03), 0, -5))


@sound("skillet/grip", 4, -26)
def sk_grip(i, r): return mix(.7, (pan(r, 2.6, .6, 450, .22, 0), .05, -3), (h_cloth(i, r), 0, -6), (thump(.12, 130, 90, .02), .05, -8))


# ================================================================== machines
def servo(d, r, f0, f1, curve=None, load=.4):
    """A geared brushless joint: torque ripple at the pole rate, gear mesh above it with sidebands at the shaft rate."""
    n = n_(d); o = np.linspace(0, 1, n); v = np.sin(np.pi * np.clip(o, 0, 1)) ** .75 if curve is None else np.interp(o, np.linspace(0, 1, len(curve)), curve); f = f0 + (f1 - f0) * v; f = f * (1 + .006 * smooth_rand(n, r, 30)); p = 2 * np.pi * np.cumsum(f) / SR
    y = np.sin(p) + .5 * np.sin(2 * p + 1) + .22 * np.sin(3 * p); sh = 1 + .35 * np.sin(p / 7); mesh = (np.sin(5.13 * p) + .55 * np.sin(5.13 * p + p / 7) + .4 * np.sin(10.26 * p)) * sh; hiss = svf(white(n, r), np.clip(f * 5.1, 200, 12000), 3, "band"); 
    return unit((y * .8 + .55 * mesh + load * hiss) * (.15 + .85 * v) * np.minimum(1, np.minimum(o, 1 - o) * d / .025))


@sound("machine/servo", 8, -22)
def m_servo(i, r):        # one leg swinging through: knee and hip slightly apart, brake click at the end
    d = r.uniform(.36, .46); return lp(mix(d + .12, (servo(d, r, 95, r.uniform(330, 390)), 0, 0), (servo(d * .8, r, 70, r.uniform(215, 250)), .06, -3), (unit(rec("2939", .03, .38, a=.03, b=.08, speed=.42))[:n_(d)], 0, -13), (unit(modal(.06, [1400, 2600, 3900], [.007, .005, .003], [1, .6, .4])), d + .02, -12)), 7500)


@sound("machine/servo_small", 6, -27)
def m_servo_s(i, r):      # the head turning a few degrees, stopping exactly
    d = r.uniform(.18, .5); return mix(d + .08, (servo(d, r, 260, r.uniform(640, 820), [0, 1, 1, 1, .9, 0], .25), 0, 0), (unit(modal(.04, [2300, 4100], [.005, .003], [1, .5])), d, -9))


@sound("machine/step", 10, -13)
def m_step(i, r):         # 190 kg: thud, then the ankle locks with a clank
    y = np.zeros(n_(1.0)); add(y, thump(.4, 74, 41, .075, glide=.025), .003, 1); s = unit(lp(rec("3363", *pick(SOFT, i * 5 + 1), a=.004, b=.2, speed=.62), 2200)); add(y, s, .0, .55); add(y, unit(crush(.3, r, 900, 4200, lambda t: np.exp(-t / .07))), 0, .3)
    at = r.uniform(.085, .115); f = r.uniform(395, 455); c = hit_body(strike(.5, r, .4), modal(.5, f * np.array([1, 1.48, 2.27, 3.35, 4.9, 7.2, 10.5]), [.045, .036, .028, .02, .013, .008, .005], [.8, 1, .9, .7, .55, .4, .25], r, True)); add(y, unit(c), at, .5); add(y, thump(.12, 170, 120, .018), at, .3); add(y, unit(c), at + .031, .16); return y


@sound("machine/step_ice", 6, -12)
def m_step_ice(i, r): return mix(1.4, (m_step(i, r), 0, -1), (limbcrack(r, 240), 0, -6), (flex(1.1, 25, r, .05), .0, -7))


@sound("machine/step_roof", 7, -14)
def m_step_roof(i, r):    # from below, through half a metre of snow, soil and birch
    y = mix(1.3, (thump(.6, 58, 33, .12, glide=.03), 0, 0), (unit(lp(axe(i, .42, .2), 420)), .0, -4), (unit(modal(.5, r.uniform(64, 76) * np.array([1, 1.7, 2.6, 3.8]), [.10, .07, .05, .03], [1, .8, .5, .3])), .004, -5), (thump(.2, 95, 70, .03), r.uniform(.09, .12), -8)); return lp(y, 520)


@sound("machine/step_ground", 5, -20)
def m_step_ground(i, r): return lp(mix(.8, (thump(.5, 48, 31, .10, glide=.03), 0, 0), (unit(lp(crush(.2, r, 300, 2500), 300)), 0, -14)), 160)      # felt more than heard, with an ear in the snow


def arcs(r, d=.6, n=None):
    y = np.zeros(n_(d)); n = n or int(r.integers(4, 9)); at = 0.0
    for k in range(n):
        L = r.uniform(.008, .05); m = n_(L); b = hp(white(m, r), 1500) * (np.sin(2 * np.pi * 100 * np.arange(m) / SR) ** 2 * .6 + .4) * np.exp(-np.linspace(0, 2, m)); add(y, b, at, r.uniform(.25, 1)); add(y, unit(modal(.02, [r.uniform(1800, 4000)], [.002], [1])), at, 1.5); at += r.exponential(d / n / 1.3)
    return unit(y)


@sound("machine/arc", 6, -18)
def m_arc(i, r): return mix(.8, (arcs(r, .55), 0, 0), (unit(hp(rec("0134", [3.0, 9.3, 14.2, 18.0, 22.4, 26.1][i], .4, a=.002, b=.15), 700)), 0, -8))


@sound("machine/burst", 3, -10)
def m_burst(i, r):        # 200 bar let go: a crack, a jet that chokes down over seconds, oil spattering and boiling
    d = 3.2; n = n_(d); t = t_(d); p = np.exp(-t / .75); jet = svf(white(n, r), 900 + 6800 * p, .9, "band") * (p ** .8 + .06) * (1 + .22 * smooth_rand(n, r, 24)); lowj = lp(colored(n, r, -3), 700) * p ** 1.4 * .35; spat = unit(grains(d, r, lambda t: 850 * np.exp(-t / .8) + 200, 1500, .6, (.0008, .006), 1.3, .5, lambda t: np.exp(-t / 1.2)))
    return mix(d, (unit(jet + lowj) * np.minimum(1, t / .004), .004, -1), (unit(rec("1490", .34, .5, a=.001, b=.3)), 0, -3), (limbcrack(r, 230), 0, -3), (spat, .06, -11), (thump(.25, 120, 60, .05), 0, -3))


@sound("machine/fall", 4, -9)
def m_fall(i, r):         # two metres of carbon, steel and cells going over into a drift
    y = np.zeros(n_(2.4)); add(y, servo(.5, r, 320, 90, [1, .8, .4, 0]), 0, .2); hits = [(.42, 1.0), (.50 + .05 * r.random(), .6), (.70 + .1 * r.random(), .45), (.98 + .1 * r.random(), .22)]
    for k, (at, g) in enumerate(hits):
        add(y, thump(.5, 70 + 14 * k, 36 + 6 * k, .10), at, g); add(y, unit(rec("1771", .045, .7, a=.001, b=.4, speed=r.uniform(.42, .6))), at, .42 * g); add(y, unit(lp(b_armor(i + k, r), 3500)), at, .5 * g); add(y, unit(crush(.5, r, 900, 4500, lambda t: np.exp(-t / .1))), at + .01, .42 * g)
    for k in range(7): add(y, unit(lp(m_step(i, r)[n_(.085):], 2600)), .5 + r.random() * .9, r.uniform(.04, .16))
    add(y, unit(grains(1.3, r, lambda t: 500 * np.exp(-t / .4), 2200, .5, (.0004, .003), 1.5, .8, lambda t: np.exp(-t / .5))), .7, .10); return sat(y, 1.2)


@sound("machine/prime", 2, -21)
def m_prime(i, r):        # four seconds of warning: relays find another path, a pump picks up pressure
    d = 4.0; n = n_(d); o = np.linspace(0, 1, n); f = 26 + 74 * o ** 1.4; p = 2 * np.pi * np.cumsum(f) / SR; pump = (np.sin(p) + .6 * np.sin(2 * p) + .4 * np.sin(3 * p + 1) + .25 * np.sin(6 * p)) * (1 + .5 * np.sin(p)); wh = np.sin(2 * np.pi * np.cumsum(700 * np.exp(1.5 * o)) / SR) * .10 * o; y = unit(pump * (.15 + .85 * o ** 1.2) + wh * 4)
    y = mix(d, (y, 0, -3))
    for k in range(9): at = [.02, .21, .30, .9, 1.02, 1.9, 2.6, 2.72, 3.5][k]; add(y, unit(modal(.05, r.uniform(1500, 2100) * np.array([1, 1.9, 3.1]), [.006, .004, .002], [1, .7, .4])), at, .3)
    return fade(y, .05, .03)


@sound("machine/reboot", 2, -13)
def m_reboot(i, r):       # pressure is back: every joint homes, one after the other, and locks
    y = np.zeros(n_(2.6)); at = 0.0
    for k, (d, a, b) in enumerate([(.35, 120, 420), (.28, 150, 520), (.5, 80, 330), (.3, 200, 610), (.55, 70, 380)]): add(y, servo(d, r, a, b), at, .4); add(y, unit(m_step(k, r)[n_(.085):n_(.5)]), at + d, .3); at += d * r.uniform(.6, .8)
    add(y, thump(.4, 70, 42, .08), 1.75, .8); add(y, m_step(1 + i, r), 1.74, .9); return y


@sound("machine/power_down", 3, -13)
def m_down(i, r):         # the inverter lets go, what still spins runs out
    d = 2.3; n = n_(d); t = t_(d); f = 60 + 880 * np.exp(-t / .55); p = 2 * np.pi * np.cumsum(f * (1 + .01 * smooth_rand(n, r, 12))) / SR; y = (np.sin(p) + .5 * np.sin(2 * p) + .25 * np.sin(5.13 * p)) * np.exp(-t / .8); low = np.sin(2 * np.pi * np.cumsum(30 + 70 * np.exp(-t / .4)) / SR) * np.exp(-t / .6)
    return mix(d, (unit(y), .02, -7), (unit(low), 0, -3), (limbcrack(r, 180), 0, -5), (arcs(r, 1.2, 7), .05, -9), (unit(modal(.05, [900, 1700, 2900], [.01, .007, .004], [1, .7, .4])), 1.9, -14))


@sound("machine/crash", 3, -8)
def m_crash(i, r):        # a drone into the forest floor: rotors first, then the body
    y = np.zeros(n_(2.6))
    for k in range(9): add(y, unit(lp(limbcrack(r, r.uniform(200, 420)), 6000)), .02 + .028 * k * (1 + .06 * k), .5 * .86 ** k)       # blades striking at the rotor rate, slowing
    add(y, m_fall(i, r)[n_(.4):], .26, 1); add(y, unit(rec("1299", 3.74, .3, a=.001, b=.1, speed=.5)), .1, .4); add(y, arcs(r, .9), .5, .16); return sat(y, 1.2)


@sound("machine/cool", 8, -30)
def m_cool(i, r):         # metal shrinking as it cools
    f = r.uniform(1500, 3600); return mix(.3, (unit(modal(.25, f * np.array([1, 1.63, 2.7]), [.022, .014, .008], [1, .6, .35], r, True)), 0, 0), (unit(modal(.05, [r.uniform(500, 800)], [.006], [1])), 0, -7))


@sound("machine/lamp", 3, -20)
def m_lamp(i, r):         # contactor, then the discharge humming up
    d = .9; t = t_(d); h = sum(np.sin(2 * np.pi * 400 * k * t) / k for k in (1, 2, 3, 5)) * (1 - np.exp(-t / .15)) * np.exp(-t / .35); return mix(d, (unit(modal(.08, [1100, 1900, 3300, 5200], [.012, .009, .006, .004], [1, .8, .5, .3])), 0, 0), (thump(.06, 260, 180, .01), 0, -4), (unit(h), .01, -17))


@sound("machine/salvage", 4, -20)
def m_salvage(i, r):      # a part twisted out of its seat, wire drawn off
    y = mix(1.1, (unit(rec("0616", [18.2, 23.0, 30.1, 41.3][i], .45, a=.03, b=.12, speed=.8)), 0, -7), (unit(m_step(i, r)[n_(.085):n_(.4)]), .42, -3), (unit(rec("0794", 6.0 + i, .5, a=.01, b=.1)), .2, -13)); add(y, h_cloth(i, r), .5, .1); return y


# ================================================================== forest
def flex(d, dist, r, h=.5, f1=9000):
    """Impulse through floating ice of thickness h after dist metres. Flexural waves disperse: group velocity 2 sqrt(w) (D/m)^(1/4), so the
    treble arrives first and the pitch falls. This is the whistle of a frozen lake."""
    E, rho, nu = 9e9, 917.0, .33; c4 = (E * h * h / (12 * rho * (1 - nu * nu))) ** .25; n = n_(d); f = np.fft.rfftfreq(n, 1 / SR); w = 2 * np.pi * np.maximum(f, 1); k = np.sqrt(w) / c4
    ph = -k * dist + w * (dist / (2 * np.sqrt(2 * np.pi * f1) * c4)); A = (f / 60) ** 1.0 / (1 + (f / 60) ** 1.0) / (1 + (f / f1) ** 4) / (1 + (f / 900) ** .9); y = np.fft.irfft(A * np.exp(1j * ph), n); return unit(y * np.exp(-t_(d) / (d * .35)))


WOODS = impulse(2.2, rng("woods"), 1.15, 2600, .06, 1, .25).mean(1)       # trunks scatter, snow eats the treble
LAKE = impulse(4.5, rng("lake"), 3.4, 1500, .12, 1, .15).mean(1)


@sound("forest/crack", 8, -10)
def frost(i, r):          # sap wood splitting along a frozen trunk: a rifle shot with a wooden body
    y = np.zeros(n_(2.4)); a = pick([("1300", .165, .2, .42), ("1299", 3.74, .09, .30), ("1299", 1.13, .05, .25), ("1301", .51, .14, .36), ("1301", 13.76, .12, .34), ("1301", 2.16, .1, .32), ("1301", 7.11, .09, .30), ("1299", .25, .05, .28)], i)
    add(y, unit(rec(a[0], a[1], a[2], a=.0005, b=.04, speed=a[3])), 0, .75); add(y, limbcrack(r, r.uniform(120, 190)), 0, .8); add(y, thump(.25, 130, 70, .035), 0, .5)
    if i % 3 == 1: add(y, y[:n_(.4)].copy(), r.uniform(.05, .13), .4)
    w = signal.fftconvolve(y, WOODS)[:len(y)]; return unit(y) + .30 * unit(w)


@sound("forest/branch", 6, -15)
def branch(i, r): a = pick([("1300", .165, .3, .8), ("1301", .51, .18, .75), ("1301", 2.16, .14, .7), ("1301", 13.76, .16, .72), ("1299", 3.74, .32, .7), ("1301", 7.11, .12, .65)], i); return mix(.7, (unit(rec(a[0], a[1], a[2], a=.0005, b=.08, speed=a[3])), 0, 0), (limbcrack(r, r.uniform(330, 480)), 0, -8), (unit(boot(i, r, 1, .3, 0)), .02, -14))


@sound("forest/ice_boom", 6, -12)
def ice_boom(i, r):       # a crack running for hundreds of metres under tension
    y = np.zeros(n_(6.0)); 
    for k in range(int(r.integers(2, 5))): add(y, flex(3.0, r.uniform(120, 420), r, .45, 5000), .5 * k * r.random(), r.uniform(.4, 1))
    add(y, thump(1.4, 58, 27, .32, glide=.2), .05, .9); n = n_(1.6); add(y, unit(lp(colored(n, r, -4), 110)) * np.hanning(n), 0, .4); w = signal.fftconvolve(y, LAKE)[:len(y)]; return lp(unit(y) + .45 * unit(w), 3200)


LAKEREC = [(0.6, 9.0), (50.5, 10.0), (57.5, 10.5), (72.5, 9.5), (88.0, 10.0)]
@sound("forest/ice_sing", 5, -19)
def ice_sing(i, r):       # Yellowstone Lake, December
    x = rec("lake", *LAKEREC[i], a=1.0, b=2.8); x = tilt(x, [(60, -10), (150, 0), (2500, 0), (4000, -14), (8000, -40)]); return x


@sound("forest/owl", 4, -20)
def owl(i, r):            # long-eared owl, two or three hoots, the noise around them removed
    at = [27.2, 38.3, 46.6, 55.2][i]; x = rec("0937", at, 6.4, a=.4, b=.6); x = denoise(x, rec("0937", at + 1.2, 1.1, a=0, b=0), 1.3, -34, 2048); x = bp(x, 220, 1100, 3); w = signal.fftconvolve(x, WOODS)[:len(x)]; return unit(x) + .25 * unit(w)


@sound("forest/fox", 3, -18)
def fox(i, r): x = rec("fox", [.5, 2.25, 7.4][i], [1.4, 1.5, 1.2][i], a=.1, b=.5); x = denoise(x, rec("fox", 5.3, 1.6, a=0, b=0), 1.0, -26); x = np.r_[hp(x, 350), np.zeros(n_(1.2))]; w = signal.fftconvolve(x, WOODS)[:len(x)]; return unit(x) + .35 * unit(w)


# ================================================================== paper and pencil
@sound("ui/hover", 5, -34)
def u_hover(i, r): return unit(tilt(hp(rec("2210", [.12, .24, .36, .8, .92][i], .07, a=.015, b=.04), 700), [(500, 0), (3000, 0), (9000, -10)]))
@sound("ui/click", 4, -27)
def u_click(i, r): x = hp(rec("3233", [2.62, 5.45, 4.6, 6.4][i], .10, a=.004, b=.04), 250); return mix(.16, (unit(x), 0, -5), (knock(r, 900, 1.0, .08), .004, -3))      # a pencil set down on the mark
@sound("ui/back", 3, -29)
def u_back(i, r): return unit(tilt(hp(rec("2212", [1.12, .72, 1.28][i], .22, a=.02, b=.1), 300), [(300, 0), (5000, -3), (12000, -14)]))
@sound("ui/slider", 6, -34)
def u_slider(i, r): return unit(hp(rec("3233", 2.75 + .17 * i, .06, a=.012, b=.025), 500))
@sound("ui/page", 5, -24)
def u_page(i, r): a = [("0164", .03, .5), ("2212", .55, .8), ("2210", .42, .5), ("0493", 4.0, 1.0), ("0493", 8.65, .95)][i]; return unit(tilt(hp(rec(*a, a=.03, b=.2), 160), [(150, -4), (1000, 0), (9000, -5)]))
@sound("ui/write", 5, -27)
def u_write(i, r): a = [(2.6, .9), (3.3, .8), (5.4, .55), (7.65, .85), (.35, .38)][i]; return unit(tilt(hp(rec("3233", *a, a=.02, b=.1), 180), [(150, -8), (600, 0), (9000, -3)]))


# ================================================================== things other modules asked for
@sound("machine/probe", 4, -14)
def m_probe(i, r):        # two metres of steel rod driven into snow, stopping on frozen ground, drawn out again
    s = rec("2890", *pick(DRY, i + 1), a=.01, b=.1, speed=.8); return mix(1.5, (servo(.3, r, 120, 520, [0, 1, 1, .2]), 0, -9), (unit(s), .10, -3), (unit(crush(.18, r, 2100, 5000)), .10, -4), (unit(modal(.7, r.uniform(170, 195) * np.array([1, 2.75, 5.4, 8.9]), [.14, .09, .05, .02], [.7, 1, .6, .3], r, True)), .27, -5), (thump(.2, 130, 80, .03), .27, -3), (servo(.35, r, 420, 160), .75, -11), (unit(crush(.3, r, 2400, 1500)), .75, -12))


@sound("machine/probe_hollow", 3, -11)
def m_probe_h(i, r):      # the same rod stopping on birch logs with a room under them, heard from the room
    return lp(mix(1.6, (unit(lp(crush(.18, r, 900, 5000), 700)), .06, -8), (axe(i, .5, .2), .24, 0), (unit(modal(.7, r.uniform(78, 88) * np.array([1, 1.7, 2.6, 3.9, 6]), [.13, .09, .06, .04, .02], [1, .9, .7, .4, .3])), .24, 0), (unit(modal(.7, 182 * np.array([1, 2.75, 5.4]), [.14, .09, .05], [.7, 1, .5])), .24, -9), (soil(i, r), .35, -13)), 1400)


@sound("machine/rotor_break", 3, -10)
def m_rotor(i, r):        # a blade goes, the hub shakes itself loose at the speed it was turning
    y = np.zeros(n_(1.5)); add(y, b_armor(i, r), 0, 1)
    for k in range(18): add(y, unit(lp(limbcrack(r, r.uniform(260, 520)), 7000)), .012 + k * .0146 * (1 + .02 * k), .55 * .87 ** k)
    add(y, servo(1.1, r, 900, 130, [0, .1, .3, .6, .9, 1]), .02, .3); add(y, shard(r, .6, 8, 2600), .0, .3); return sat(y, 1.2)


@sound("machine/report", 5, -30)
def m_report(i, r):       # a unit's position report on the listening antenna: static, eight tones, static
    d = .62; n = n_(d); y = np.zeros(n); p = 0.0
    for k in range(8): f = 780 * 2 ** (int(r.integers(0, 5)) / 12 * 2); m = n_(.034); t = np.arange(m) / SR; add(y, np.sin(2 * np.pi * f * t) * np.hanning(m) ** .3, .12 + k * .036)
    st = bp(white(n, r), 500, 3200) * env([(0, 0), (.02, 1), (.10, .45), (.45, .45), (d, 0)], n); return bp(y + .22 * st, 380, 3000)


@sound("site/power", 2, -9)
def s_power(i, r):        # a breaker torn open under load; the yard runs down
    d = 3.4; n = n_(d); t = t_(d); f = 100 * np.exp(-t / 1.7) ** .8 + 4; p = 2 * np.pi * np.cumsum(f) / SR; h = (np.sin(p) + .5 * np.sin(2 * p) + .5 * np.sin(3 * p) + .25 * np.sin(6 * p)) * np.exp(-t / 1.0)
    return mix(d, (limbcrack(r, 210), 0, 0), (arcs(r, 1.3, 14), 0, -3), (unit(h), .03, -6), (m_down(i, r), .05, -8), (sk_metal(i, r)[:n_(.5)], .02, -12), (thump(.3, 100, 52, .06), 0, -3))


@sound("site/cable", 3, -8)
def s_cable(i, r):        # 24 mm of steel rope under tons: the strands go, the rest whips over the ice, the mast answers
    d = 3.6; n = n_(d); t = t_(d); y = np.zeros(n); add(y, limbcrack(r, 240), 0, 1); add(y, unit(grains(.3, r, lambda t: 2600 * np.exp(-t / .06), 3600, .5, (.0004, .003), 1.2, .4, lambda t: np.exp(-t / .08))), 0, .5)
    z = np.zeros(n)
    for k in range(1, 30): fk = 37.0 * k * (1 + .0012 * k * k) ** .5; z += np.sin(2 * np.pi * fk * t + r.random() * 6) * np.exp(-t * (1.1 + .10 * k)) / k ** .55
    w = svf(white(n, r), 350 + 1800 * np.exp(-((t - .35) / .16) ** 2), 1.2, "band") * np.exp(-((t - .35) / .15) ** 2); add(y, unit(z), 0, .55); add(y, unit(w), 0, .3); add(y, flex(2.5, 60, r, .5), .55, .45); add(y, thump(.6, 70, 40, .1), .5, .5); return unit(y) + .3 * unit(signal.fftconvolve(y, LAKE)[:n])
