"""Recordings the bake uses. Run once: downloads them to ~/.cache/maakuoppa-dev/audio/src and converts to 44.1 kHz WAV.
They are not committed; what is baked from them is. Licences are in ../CREDITS.md."""
import os, subprocess, sys
from dsp import SRC

BSB = {  # bigsoundbank.com, Joseph Sardin, CC0 1.0
    "3363": "steps-in-the-snow-3", "2890": "footstep-in-the-snow-2", "2195": "man-breathing", "1103": "breathless-man", "2190": "chattering-teeth-2",
    "0407": "eat-a-rusk", "1594": "raw-carrot-crunched-1", "0352": "mouth-noises-1", "3247": "drink-from-the-gourd-1", "1639": "strangled-man-1", "1640": "strangled-man-2",
    "2107": "zombie-2", "2109": "zombie-4", "2110": "zombie-5", "2108": "zombie-3", "2106": "zombie-1", "0243": "heartbeat-1", "2205": "cracking-ice-1", "2206": "cracking-ice-2", "2207": "cracking-ice-3",
    "2208": "cracking-ice-4", "3211": "creaking-door-8", "0306": "long-creaking-door", "1299": "broken-twigs-1", "1300": "broken-twigs-2", "1301": "steps-on-the-twigs",
    "0549": "archery", "0548": "an-arrow-on-a-target", "0554": "rope", "0659": "wind-in-a-tree", "1051": "wind-and-tree-squeaks", "0937": "long-eared-owl-2",
    "3549": "drone-5", "2939": "servomotor-4-90-1", "2931": "servomotor-3-180-1", "1486": "air-leak", "1490": "pneumatic-brake-released", "1491": "pneumatic-cylinder-small-1",
    "0771": "broken-glass", "1591": "broken-glass-of-champagne", "3233": "pencil-2", "2212": "pages-that-turn-5", "2210": "pages-that-turn-3", "0493": "pages-that-turn", "0164": "turned-page", "0952": "short-welds",
    "0134": "electric-shock", "0538": "wooden-barn-door", "0616": "creaking-metallic-door", "1104": "synthetic-coat-rubbed", "0013": "cloth", "0705": "ax-on-log",
    "2452": "body-fall-1", "1771": "falling-sheet-steel-bar-1", "0794": "small-ratchet"}
NPS = {"fox": "YELLMJ23200837redfox", "lake": "YellowstoneLakeSings", "windpines": "040201LowerGeyserBasinWindInTreesBinaural01011"}     # National Park Service, public domain


def curl(url, out):
    return subprocess.run(["curl", "-sL", "-m", "120", "-A", "Mozilla/5.0", "-o", out, "-w", "%{http_code}", url], capture_output=True, text=True).stdout == "200"


if __name__ == "__main__":
    os.makedirs(SRC + "/raw", exist_ok=True); os.makedirs(SRC + "/w", exist_ok=True)
    jobs = [(k, [f"https://bigsoundbank.com/UPLOAD/{d}/{k}.{e}" for d, e in (("flac", "flac"), ("bwf-en", "wav"), ("ogg", "ogg"))]) for k in BSB]
    jobs += [(k, [f"https://www.nps.gov/nps-audiovideo/legacy/mp3/imr/avElement/yell-{v}.mp3"]) for k, v in NPS.items()]
    for k, urls in jobs:
        w = f"{SRC}/w/{k}.wav"
        if os.path.exists(w): continue
        for u in urls:
            raw = f"{SRC}/raw/{k}.{u.rsplit('.', 1)[1]}"
            if curl(u, raw) and subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", raw, "-ar", "44100", "-c:a", "pcm_s24le", w]).returncode == 0: break
        else: print("MISSING", k); sys.exitcode = 1
        print(k, "ok")
