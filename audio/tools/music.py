"""The only music: one piece for the title, a few bars when a night is over. Five wire strings and a low drone, played slowly by someone
who is not performing. Nothing plays during a night."""
from dsp import *

REG = {}
def hz(m): return 440 * 2 ** ((m - 69) / 12)


def pluck(m, d, r, force=.6, where=.21):
    """A steel string on a carved box. Partials sharpen (stiffness), high ones die first, two polarisations beat slowly."""
    f = hz(m); n = n_(d); t = t_(d); y = np.zeros(n); B = 1.1e-4 * (220 / f) ** .5; T1 = 2.9 * (220 / f) ** .35
    for k in range(1, 34):
        fk = f * k * np.sqrt(1 + B * k * k); 
        if fk > 11000: break
        a = np.sin(np.pi * k * where) / k ** 1.15 * np.exp(-k * (1.05 - force) * .13); tau = T1 / (1 + .10 * k ** 1.25)
        y += a * np.exp(-t / tau) * np.sin(2 * np.pi * fk * t + r.random() * .5) + .5 * a * np.exp(-t / (tau * 1.6)) * np.sin(2 * np.pi * fk * (1 + .0006 + .0002 * r.random()) * t)
    body = unit(modal(.25, [182, 331, 498, 760, 1240], [.05, .04, .03, .02, .01], [1, .9, .6, .4, .25])); nail = np.zeros(n); add(nail, body, 0, .10 * force); k = n_(.0018); y[:k] *= np.linspace(0, 1, k); return y + nail * np.abs(y).max()


def drone(ms, d, r, lps=420):
    n = n_(d); y = np.zeros((n, 2))
    for m, g in ms:
        for c in range(2):
            for det in (-.0011, .0007, .0019):
                k = max(1, round(hz(m) * (1 + det + .0004 * c) * d)); p = 2 * np.pi * k * np.arange(n) / n + .02 * smooth_rand(n, r, .5, True); y[:, c] += g * sum(np.sin(h * p + h) / h ** 1.7 for h in range(1, 9))
    y *= (1 + .22 * smooth_rand(n, r, .16, True))[:, None]; air = np.stack([tilt(colored(n, r, -3), [(60, -30), (200, -6), (500, -10), (2000, -40)]) for _ in range(2)], 1); return tilt(y, [(40, -4), (90, 0), (lps, -4), (1500, -30), (6000, -60)]) + .10 * air * rms(y) * 4


ROOM = impulse(5.0, rng("kantele"), 3.2, 3200, .035, 1, .3)


def render(d, notes, r, dr=None, circular_=False, wet=.33):
    n = n_(d); y = np.zeros((n, 2)); 
    for at, m, g in notes:
        s = pluck(m, 11.0, r, .35 + .5 * g) * g; pan = .5 + .06 * (m - 60) / 7; i = n_(at)
        for c, w in enumerate((np.cos(pan * np.pi / 2), np.sin(pan * np.pi / 2))):
            if circular_: idx = (i + np.arange(len(s))) % n; y[idx, c] += s * w
            else: add(y[:, c], s, at, w)
    y = y / np.abs(y).max() * .5; y = reverb(y, ROOM, wet, circular=circular_)
    if dr is not None: y = y + dr / np.abs(dr).max()
    return y


# D minor pentachord: D3 E3 F3 G3 A3 (50 52 53 55 57), low A and D under it.
def title():
    r = rng("title"); b = 1.42; N = []; t = 3.0
    phrases = [[(0, 57), (1, 55), (2, 53), (3, 52), (4, 50)], [(0, 50), (1, 52), (2, 53), (3.5, 52), (4, 50)], [(0, 55), (1, 53), (2, 57), (3, 55), (4, 52)], [(0, 53), (1, 52), (2, 50), (4, 45)]]
    for bar, ph in enumerate([0, 1, 2, 3, 0, 2, 1, 3]):
        for k, (at, m) in enumerate(phrases[ph]): N.append((t + at * b + r.normal(0, .025), m, r.uniform(.42, .6) * (1.15 if k == 0 else 1)))
        if bar % 2 == 0: N.append((t + r.normal(0, .02) + .01, 38, .5))
        if ph == 3: N.append((t + 4 * b + .06, 38, .35))
        t += 5 * b + (1.9 if ph == 3 else .35) * b * (1 if ph == 3 else .6)
    d = np.ceil(t + 3.5); x = render(d, N, r, .30 * drone([(38, 1), (45, .55), (26, .5)], d, r), True); write_music("title", x, -25, True)


def dawn():                    # still alive
    r = rng("dawn"); N = [(.2, 38, .5), (.25, 57, .5), (1.8, 55, .42), (3.3, 57, .45), (5.0, 60, .42), (6.9, 57, .4), (7.0, 45, .4), (9.4, 50, .45), (9.45, 38, .4), (9.55, 57, .3)]; x = render(19, N, r, None); write_music("dawn", fade(x, .01, 5), -25, False)


def lost():                    # the same strings, going down, unfinished
    r = rng("lost"); N = [(.2, 38, .5), (.3, 53, .42), (2.3, 52, .38), (4.6, 50, .36), (7.4, 45, .4), (7.46, 33, .35)]; x = render(17, N, r, None); write_music("lost", fade(x, .01, 5), -26, False)


def write_music(name, x, lv, loop):
    x = hp(x.T, 30).T if not loop else x; x = x * db(lv - loudness(x, 3.0)); x = limit(x, db(-2), circular=loop); p = f"{OUT}/music/{name}.ogg"; os.makedirs(os.path.dirname(p), exist_ok=True); encode(p, x, 3.5)


REG = {"music/title": title, "music/dawn": dawn, "music/lost": lost}
