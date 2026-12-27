"""Tone maps a dump from test/stereo_capture.gd: python3 stereo_png.py in.bin out.png [exposure]"""
import sys, numpy as np
from PIL import Image
b = open(sys.argv[1], "rb").read(); w, h = (int(x) for x in np.frombuffer(b[:8], np.uint32))
c = np.frombuffer(b[8:], np.float16).reshape(h, w, 4)[..., :3].astype(float) * float(sys.argv[3] if len(sys.argv) > 3 else 1.6)
Image.fromarray((np.clip(c * (1 + c / 9) / (1 + c), 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)).save(sys.argv[2])
