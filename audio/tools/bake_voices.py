"""bake_voices.py [ID ...]     speaks machines/lines.gd in English and Finnish into voice/<lang>/<ID>.ogg, and writes voice_marks.gd.
Run it again whenever a line changes, then tools/import.sh; without arguments it does all of them and removes recordings of lines
that no longer exist. The same text always gives the same recording.

English is eSpeak NG. Its Finnish is not good enough: through a loudspeaker t becomes p, v becomes m, and long sounds become short
ones, which in Finnish are other words. Finnish is Piper with the voice "harri" (see CREDITS.md). Its melody is drawn together until it
is as flat as the English one. Needs espeak-ng, ffmpeg and a venv with numpy scipy soundfile piper-tts pyworld "setuptools<81".
The voice model (60 MB, not committed) is fetched into $MAAKUOPPA_DEV/audio/piper once.

A clean synthesiser is clear but thin. What is added: speech evened out until no sentence means more than another, a chest
(resonances of a shell of two metres), the band of a loudspeaker, a second faint voice a few milliseconds late, and the click of a
channel opening before the first word."""
import hashlib, os, re, subprocess, sys, tempfile, urllib.request
from multiprocessing import Pool
from dsp import *

LINES = os.path.join(OUT, "..", "machines", "lines.gd")
MARKS = os.path.join(OUT, "voice_marks.gd")
ESPEAK = ("en-gb-x-rp", 132, 26, 34)      # voice, words a minute, pitch 0..99, pitch range in per cent of natural
MODEL = os.path.join(os.path.dirname(SRC), "piper", "fi_FI-harri-medium.onnx")
URL = "https://huggingface.co/rhasspy/piper-voices/resolve/main/fi/fi_FI/harri/medium/fi_FI-harri-medium.onnx"
SHA = "315cd970fc5e3dbae98998cbe9926527196c0a3ebdc7e02e21bd9e7325fd085b"
HARRI = dict(length_scale=1.12, noise_scale=0.0, noise_w_scale=0.0)      # no chance in it
PITCH, RANGE = 88.0, .45                  # Hz in the middle; how much of the melody is left
LANGS = ("en", "fi"); PAUSE = .26         # between sentences


def table():
    out = {}
    for m in re.finditer(r'&"(\w+)"\s*:\s*\{\s*en\s*=\s*"((?:[^"\\]|\\.)*)"\s*,\s*fi\s*=\s*"((?:[^"\\]|\\.)*)"', open(LINES, encoding="utf-8").read()): out[m[1]] = {"en": m[2], "fi": m[3]}
    return out


def sentences(text): return re.split(r"(?<=[.:]) ", text)


def bare(x): k = np.nonzero(np.abs(x) > np.abs(x).max() * .008)[0]; return x[max(0, k[0] - 200): k[-1] + 700]


def say_en(s):
    v, wpm, p, rng_ = ESPEAK
    with tempfile.NamedTemporaryFile(suffix=".wav") as f:
        subprocess.run(["espeak-ng", "-v", v, "-s", str(wpm), "-p", str(p), "-g", "2", "-m", "-w", f.name, f'<speak><prosody range="{rng_}%">{s}</prosody></speak>'], check=True); x, sr = sf.read(f.name)
    return x, sr


_harri = None
def say_fi(s):
    global _harri
    from piper import PiperVoice, SynthesisConfig
    import pyworld
    if _harri is None: _harri = PiperVoice.load(MODEL)
    c = list(_harri.synthesize(s, SynthesisConfig(normalize_audio=True, **HARRI))); sr = c[0].sample_rate; x = np.concatenate([q.audio_float_array for q in c]).astype(float)
    f0, t = pyworld.harvest(x, sr, f0_floor=55, f0_ceil=260); sp = pyworld.cheaptrick(x, f0, t, sr); ap = pyworld.d4c(x, f0, t, sr); on = f0 > 0; mid = np.median(f0[on])
    f0[on] = PITCH * (f0[on] / mid) ** RANGE; return pyworld.synthesize(f0, sp, ap, sr), sr


def model():
    if os.path.exists(MODEL): return
    os.makedirs(os.path.dirname(MODEL), exist_ok=True); tmp = MODEL + ".part"; urllib.request.urlretrieve(URL, tmp); urllib.request.urlretrieve(URL + ".json", MODEL + ".json")
    if hashlib.sha256(open(tmp, "rb").read()).hexdigest() != SHA: os.remove(tmp); raise SystemExit("the voice model is not the one expected")
    os.rename(tmp, MODEL)


def say(text, lang):      # every sentence by itself, so that none can swallow the next; also where each one ends
    out = []; ends = []; n = 0
    for s in sentences(text):
        x, sr = {"en": say_en, "fi": say_fi}[lang](s); x = fade(bare(signal.resample_poly(x, SR, sr)), .002, .012); x = x * db(-20 - loudness(x, .4))
        if out: out.append(np.zeros(n_(PAUSE))); n += n_(PAUSE)
        out.append(x); n += len(x); ends.append(n / SR + .12)      # process() puts 0.12 s in front
    return np.concatenate(out), ends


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
        x, ends = say(text, lang); x = process(x, rng(lang, id_)); x = fade(x * db(-19 - loudness(x, .4)), .002, .03); x = limit(x, db(-1.5)); p = f"{OUT}/voice/{lang}/{id_}.ogg"; os.makedirs(os.path.dirname(p), exist_ok=True)
        encode(p, signal.resample_poly(x, 1, 2), 3.0, SR // 2); return lang, id_, ends
    except Exception as e: return f"{lang}/{id_}: {e!r}"


def write_marks(new, keep):
    old = {(m[1], m[2]): m[3] for m in re.finditer(r'&"(\w\w)/(\w+)": \[([^\]]*)\]', open(MARKS, encoding="utf-8").read())} if os.path.exists(MARKS) else {}
    old.update({(l, i): ", ".join(f"{e:.2f}" for e in ends) for l, i, ends in new})
    with open(MARKS, "w", encoding="utf-8") as f:
        f.write("extends RefCounted\n## Written by tools/bake_voices.py: where each sentence of a recording ends, in seconds. speech.gd stops a line only there.\n\nconst ENDS := {\n")
        for l, i in sorted(old):
            if i in keep: f.write(f'\t&"{l}/{i}": [{old[l, i]}],\n')
        f.write("}\n")


if __name__ == "__main__":
    T = table(); want = sys.argv[1:] or list(T); bad = [w for w in want if w not in T]; model()
    with Pool(2) as p: done = p.map(one, [(l, k, T[k][l]) for l in LANGS for k in want if k in T])
    bad += [e for e in done if isinstance(e, str)]; write_marks([e for e in done if not isinstance(e, str)], T)
    if not sys.argv[1:]:
        for l in LANGS:
            for f in os.listdir(f"{OUT}/voice/{l}"):
                if f.split(".")[0] not in T: os.remove(f"{OUT}/voice/{l}/{f}")
    print(len(want), "lines", "problems:", bad or "none"); sys.exit(bool(bad))
