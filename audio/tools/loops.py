"""Everything that runs on. All loops are circular by construction; frequencies are whole multiples of 1 / length."""
from dsp import *
from shots import creak, knock, tube

REG = {}
def loop(name):
    def deco(fn): REG["loop/" + name] = lambda: fn(name, rng(name)); return fn
    return deco


def cphase(f, T, r, wob=.0, rate=1.0):
    """Phase of a tone of about f Hz that closes after T seconds, wandering by the fraction wob."""
    n = n_(T); k = max(1, round(f * T)); w = smooth_rand(n, r, rate, True); w = w - w.mean(); return 2 * np.pi * (k * np.arange(n) / n + np.cumsum(w) * wob * f / SR)


def cfilt(x, points): return tilt(x, points)      # an FFT filter is circular already
def cnoise(T, r, slope, *points): return tilt(colored(n_(T), r, slope), points) if points else colored(n_(T), r, slope)
def cgrains(T, r, dens, *a, **k):
    y = grains(T + 1.0, r, lambda t: dens if t < T else 0, *a, **k); n = n_(T); z = y[:n].copy(); z[:len(y) - n] += y[n:]; return z


def flatten(x, win=1.5, amount=.7):
    """Take most of the slow level changes out of a wind recording: the game decides when it blows."""
    p = np.mean(np.atleast_2d(x.T) ** 2, 0); k = n_(win); w = np.hanning(k); e = np.sqrt(signal.fftconvolve(np.pad(p, k, mode="reflect"), w / w.sum(), "same")[k:-k]) ; return (x.T * (e.mean() / e) ** amount).T


@loop("wind_bed")
def wind_bed(name, r):        # lodgepole pines, binaural: the air of a forest at night, no direction
    x = rec("windpines", 128, 44, stereo=True, a=0, b=0); x = flatten(tilt(x, [(40, -40), (90, -22), (180, -7), (400, 0), (1500, -1), (4000, -8), (9000, -20)])); write_loop(name, circular(x, n_(40), 4), -30, ogg=True, q=2.5)


@loop("wind_sigh")
def wind_sigh(name, r):       # needles: each sheds vortices near 0.2 U / d, a soft band around 1 kHz with no rustle
    x = rec("1051", 84, 28, a=0, b=0); x = flatten(tilt(x, [(60, -50), (200, -18), (450, -3), (900, 0), (2200, -2), (5000, -14), (10000, -34)]), .8, .8); x = circular(x, n_(24), 4); y = cnoise(24, r, -3, (100, -60), (500, -6), (1100, 0), (2600, -8), (8000, -40)); g = 1 + .35 * smooth_rand(len(y), r, .5, True)
    write_loop(name, unit(x) + .10 * unit(y) * g, -26, ogg=True, q=2.0)


@loop("wind_roar")
def wind_roar(name, r):       # a whole hillside of spruce in a gale
    x = rec("windpines", 88, 34, a=0, b=0); x = flatten(tilt(x, [(40, -30), (110, -6), (300, 0), (800, 0), (2500, -7), (8000, -24)]), 1, .6); write_loop(name, circular(x, n_(30), 4), -24, ogg=True, q=2.0)


@loop("snowfall")
def snowfall(name, r):        # flakes on a hood and on the crust: thousands of ticks at the edge of hearing
    y = np.stack([cgrains(12, r, 210, 5200, .35, (.0002, .0009), 1.7, .85) + .5 * cnoise(12, r, -1, (300, -50), (2500, -8), (6000, 0), (12000, -10)) * .012 for _ in range(2)], 1); write_loop(name, y, -40, ogg=True, q=2.0)


@loop("blood")
def blood(name, r):           # one's own head, ears packed with snow
    y = cnoise(8, r, -4, (25, -10), (60, 0), (160, -4), (420, -24), (1200, -60)); y *= 1 + .18 * smooth_rand(len(y), r, 2, True); write_loop(name, y, -34)


@loop("dugout_room")
def dugout_room(name, r):     # a pit under half a metre of snow has almost no sound of its own
    y = np.stack([cnoise(12, r, -5, (30, -6), (70, 0), (130, 2), (300, -10), (900, -30), (3000, -60)) for _ in range(2)], 1); write_loop(name, y, -42, ogg=True, q=1.5)


@loop("watch")
def watch(name, r):           # 18000 beats an hour; the two pallet stones never sound alike
    y = np.zeros(n_(2.0))
    for k in range(10):
        a = unit(modal(.03, np.array([3900, 6300, 9100]) * (1 if k % 2 else .93), [.0016, .001, .0007], [1, .8, .5])); s = .004 + .2 * k + r.normal(0, .0006); add(y, a, s, 1 if k % 2 else .8); add(y, a, s + .0075, .45); add(y, a, s + .013, .3)
    write_loop(name, y + .0008 * cnoise(2.0, r, 0), -46)


# ------------------------------------------------------------------ machines
@loop("drone_rotor")
def drone_rotor(name, r):     # six two-bladed 20 inch rotors near 4100 rpm, each trimmed a little differently
    T = 6.0; n = n_(T); y = np.zeros(n); rev = [68.17, 68.83, 69.33, 67.5, 70.17, 68.5]
    for j, f in enumerate(rev):
        p = cphase(f, T, r, .0025, 1.5); g = 1 + .14 * smooth_rand(n, r, 1.2, True); s = .10 * np.sin(p + j) + .05 * np.sin(3 * p)
        for k in range(1, 26): s = s + np.sin(2 * k * p + r.random() * 6.28) * k ** -.62 * np.exp(-k / 17) * (1 + .05 * np.sin(p + k))
        wash = hp(white(n, r), 300); wash = cnoise(T, r, -2, (100, -40), (500, -5), (1600, 0), (5000, -5), (12000, -18)); s = s + 1.5 * wash * (.45 + .55 * (.5 + .5 * np.cos(2 * p)) ** 2); y += s * g
    write_loop(name, y, -18)


@loop("drone_whine")
def drone_whine(name, r):     # the motors themselves: fourteen poles, current ripple at six times that. Thin, close, like a mosquito of titanium
    T = 4.0; n = n_(T); y = np.zeros(n)
    for j, f in enumerate([68.25, 68.75, 69.25, 67.5, 70.25, 68.5]):
        p = cphase(f, T, r, .003, 2); g = 1 + .2 * smooth_rand(n, r, 2, True); y += g * (np.sin(7 * p) * .55 + .35 * np.sin(14 * p + 1) + .55 * np.sin(42 * p) + .30 * np.sin(42 * p + p) + .30 * np.sin(42 * p - p) + .22 * np.sin(84 * p))
    write_loop(name, y + 1.2 * cnoise(T, r, 0, (1000, -40), (4000, -6), (7000, 0), (14000, -8)), -22)


@loop("hunter_idle")
def hunter_idle(name, r):     # standing still: coolant pump, a 400 Hz inverter, a fan that never hunts. Even to the point of being wrong
    T = 4.0; n = n_(T); p = cphase(47.0, T, r, .001, 1); q = cphase(400, T, r, 0); y = .9 * np.sin(p) + .55 * np.sin(2 * p + .4) + .3 * np.sin(5 * p) + .16 * np.sin(q) * (1 + .3 * np.sin(p)) + .10 * np.sin(2 * q) + .07 * np.sin(3 * q) + .04 * np.sin(6 * q)
    write_loop(name, y + .55 * cnoise(T, r, -2, (80, -30), (300, -4), (900, 0), (2500, -8), (9000, -26)) * (1 + .12 * np.sin(5 * p)), -24)


@loop("lidar")
def lidar(name, r):           # a prism stepping through its fan: 24 dry ticks in two seconds, a hair louder at each end of the sweep
    T = 2.0; n = n_(T); y = np.zeros(n + n_(.1))
    for k in range(24):
        s = 1 + .5 * abs(np.cos(np.pi * k / 12)); add(y, unit(modal(.02, [4700, 7350, 10900], [.0016, .001, .0006], [1, .8, .5])), .002 + k * T / 24, .5 * s); add(y, unit(modal(.03, [2150, 3300], [.003, .002], [1, .5])), .002 + k * T / 24, .30 * s)
    y[:n_(.1)] += y[n:]; y = y[:n]; p = cphase(183, T, r); write_loop(name, y + .035 * (np.sin(p) + .6 * np.sin(4 * p) + .4 * np.sin(9 * p)) + .02 * cnoise(T, r, 0, (1500, -30), (6000, 0), (14000, -10)), -26)


@loop("oil")
def oil(name, r):             # hot oil on snow: a thinning hiss, bubbles bursting, steam
    T = 6.0; a = rec("1486", 6, 8, a=0, b=0); a = circular(tilt(a, [(100, -40), (600, -12), (2500, 0), (7000, -2), (14000, -10)]), n_(T), 2); g = unit(cgrains(T, r, 240, 1300, .6, (.001, .006), 1.5, .45)); m = 1 + .3 * smooth_rand(len(a), r, 7, True); write_loop(name, unit(a) * .5 * m + .75 * g, -24)


@loop("power_hum")
def power_hum(name, r):       # rectifiers of the charging yard: 100 Hz and its family, a cooling fan
    T = 5.0; p = cphase(50, T, r); y = sum(a * np.sin(k * p + r.random() * 6) for k, a in ((2, 1), (4, .55), (6, .6), (8, .2), (12, .35), (18, .12), (24, .14), (36, .05))); write_loop(name, y * (1 + .05 * smooth_rand(len(y), r, 1, True)) + .5 * cnoise(T, r, -3, (60, -20), (250, 0), (900, -4), (4000, -20)), -24)


# ------------------------------------------------------------------ the bow under load
@loop("bow_creak")
def bow_creak(name, r):       # ash laminations sliding on each other
    T = 5.0; n = n_(T); y = np.zeros(n)
    for f, rate, g in ((310, 34, 1), (470, 53, .7), (205, 21, .8)): x = creak(T + 1, r, rate, f, .30); z = x[:n].copy(); k = len(x) - n; w = np.linspace(0, 1, k); z[:k] = x[:k] * np.sqrt(w) + x[n:n + k] * np.sqrt(1 - w); y += g * z / rms(z)
    write_loop(name, tilt(y, [(80, -14), (250, 0), (3000, 0), (8000, -8)]), -24)


@loop("bow_string")
def bow_string(name, r):      # braided copper under tension: strands creeping over each other
    T = 4.0; n = n_(T); x = creak(T + 1, r, 120, 1500, .22); z = x[:n].copy(); k = len(x) - n; w = np.linspace(0, 1, k); z[:k] = x[:k] * np.sqrt(w) + x[n:n + k] * np.sqrt(1 - w)
    write_loop(name, z / rms(z) + .8 * cnoise(T, r, 0, (800, -40), (2800, 0), (6000, -4), (12000, -16)) * (.4 + .6 * np.abs(smooth_rand(n, r, 24, True))), -30)
