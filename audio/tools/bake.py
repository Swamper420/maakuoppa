"""bake.py [prefix ...]     bakes one-shots, loops and music whose name starts with a prefix (all without arguments).
Needs the recordings (python sources.py) and numpy, scipy, soundfile, ffmpeg; numba makes it fast."""
import sys, glob, os
from multiprocessing import Pool
import shots, loops, music
from dsp import OUT, rng, write_shot


def one(job):
    name, i = job; fn, count, lv, st, kw = shots.REG[name]
    try: write_shot(f"{name}_{i + 1}", fn(i, rng(name, i)), lv, stereo=st, **kw); return None
    except Exception as e: return f"{name} {i}: {e!r}"


def longer(job):
    try: (loops.REG if job.startswith("loop/") else music.REG)[job](); return None
    except Exception as e: import traceback; return f"{job}: {traceback.format_exc()}"


if __name__ == "__main__":
    want = sys.argv[1:]; hit = lambda n: not want or any(n.startswith(w) for w in want); jobs = []
    for n, v in shots.REG.items():
        if not hit(n): continue
        for old in glob.glob(f"{OUT}/sfx/{n}_[0-9]*.*"): os.remove(old)
        jobs += [(n, i) for i in range(v[1])]
    if jobs: one(jobs[0])                       # compiles and caches numba once, before the workers start
    with Pool(4, maxtasksperchild=40) as p:
        bad = [e for e in p.imap_unordered(one, jobs, 4) if e] + [e for e in p.imap_unordered(longer, [n for m in (loops, music) for n in m.REG if hit(n)]) if e]
    print(len(jobs), "shots,", len(bad), "failed"); [print(b) for b in bad]; sys.exit(bool(bad))
