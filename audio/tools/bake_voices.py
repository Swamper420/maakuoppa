"""bake_voices.py [ID ...]     speaks machines/lines.gd in English and Finnish into voice/<lang>/<ID>.ogg.
Needs espeak-ng, ffmpeg and numpy/scipy/soundfile only. Run it again whenever a line changes; without arguments it does all of
them and removes recordings of lines that no longer exist.

A good formant synthesiser is clear but thin. What is added: speech evened out until no sentence means more than another, a chest
(resonances of a shell of two metres), the band of a loudspeaker, a second faint voice a few milliseconds late, and the click of a
channel opening before the first word."""
import os, re, subprocess, sys, tempfile
from multiprocessing import Pool
from dsp import *

LINES = os.path.join(OUT, "..", "machines", "lines.gd")
# voice, words a minute, pitch 0..99, pitch range in per cent of natural
VOICE = {"en": ("en-gb-x-rp", 132, 26, 34), "fi": ("fi", 138, 27, 32)}


def table():
    out = {}
    for m in re.finditer(r'&"(\w+)"\s*:\s*\{\s*en\s*=\s*"((?:[^"\\]|\\.)*)"\s*,\s*fi\s*=\s*"((?:[^"\\]|\\.)*)"', open(LINES, encoding="utf-8").read()): out[m[1]] = {"en": m[2], "fi": m[3]}
    return out


def say(text, lang, pitch=0, rate=1.0):
    v, wpm, p, rng_ = VOICE[lang]; ssml = f'<speak><prosody range="{rng_}%">{re.sub(r"([.:]) ", chr(92) + "1 <break time=" + chr(34) + "260ms" + chr(34) + "/> ", text)}</prosody></speak>'
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        subprocess.run(["espeak-ng", "-v", v, "-s", str(int(wpm * rate)), "-p", str(p + pitch), "-g", "2", "-m", "-w", f.name, ssml], check=True); x, sr = sf.read(f.name)
    x = signal.resample_poly(x, SR, sr); k = np.nonzero(np.abs(x) > .004)[0]; return x[max(0, k[0] - 200): k[-1] + 900]


def even(x, amount=.65, win=.18):       # nobody's temper: loud and soft syllables drawn together
    k = n_(win); w = np.hanning(k); e = np.sqrt(np.convolve(x ** 2, w / w.sum(), "same")); ref = np.sqrt(np.mean(e[e > e.max() * .15] ** 2)); g = (ref / np.maximum(e, ref * .18)) ** amount; g[e < ref * .06] *= .3; return x * g


def process(x, r):
    x = even(hp(x, 70)); n = len(x) + n_(.35); x = np.pad(x, (n_(.12), n - len(x) - n_(.12)))
    body = tilt(x, [(60, -12), (110, 2), (190, 4), (330, 1), (700, 0), (1800, 1.5), (3200, 4), (4600, 0), (6200, -9), (8000, -26), (12000, -60)])      # chest, then presence, then the end of the loudspeaker
    chest = sum(svf(x, np.full(n, f), np.full(n, q), "band") * g for f, q, g in ((128, 5, .55), (214, 6, .40), (372, 7, .20)))
    late = np.zeros(n); d = n_(.0135); t = np.arange(n - d); wob = d + 26 * np.sin(2 * np.pi * .7 * t / SR); late[d:] = np.interp(np.arange(d, n) - wob, np.arange(n), body)      # the second voice, never quite in step
    shell = np.zeros(n_(.03)); shell[0] = 1
    for at, g in ((.0021, .30), (.0047, -.22), (.0079, .16), (.0131, -.10), (.0193, .07)): shell[n_(at)] += g
    y = signal.fftconvolve(body + chest * rms(body) / rms(chest) * .42 + .24 * late, shell)[:n]; y = y / np.abs(y).max(); y = .82 * y + .18 * np.tanh(3 * y) / 1.0
    e = np.clip(np.sqrt(lp(y ** 2, 12).clip(0)) * 6, 0, 1); carrier = .0045 * bp(white(n, r), 300, 5200) + .0022 * np.sin(2 * np.pi * 400 * np.arange(n) / SR); gate = env([(0, 0), (.006, 1), (n / SR - .05, 1), (n / SR, 0)], n)
    y = y + carrier * gate * (1 + 1.2 * e); add(y, modal(.03, [1900, 3100], [.003, .002], [.05, .03]), .004); add(y, modal(.03, [1700, 2800], [.003, .002], [.035, .02]), n / SR - .06); return y


def one(job):
    lang, id_, text = job
    try:
        x = process(say(text, lang), rng(lang, id_)); x = fade(x * db(-19 - loudness(x, .4)), .002, .03); x = limit(x, db(-1.5)); p = f"{OUT}/voice/{lang}/{id_}.ogg"; os.makedirs(os.path.dirname(p), exist_ok=True)
        encode(p, signal.resample_poly(x, 1, 2), 3.0, SR // 2); return None
    except Exception as e: return f"{lang}/{id_}: {e!r}"


if __name__ == "__main__":
    T = table(); want = sys.argv[1:] or list(T); bad = [w for w in want if w not in T]
    with Pool(4) as p: bad += [e for e in p.map(one, [(l, k, T[k][l]) for k in want if k in T for l in VOICE]) if e]
    if not sys.argv[1:]:
        for l in VOICE:
            for f in os.listdir(f"{OUT}/voice/{l}"):
                if f.split(".")[0] not in T: os.remove(f"{OUT}/voice/{l}/{f}")
    print(len(want), "lines", "problems:", bad or "none"); sys.exit(bool(bad))
