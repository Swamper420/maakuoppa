"""tex/dial.png: left the watch (24 hour field dial), right the strap thermometer. R print, G lume, B wear.   bake_dial.py <font.ttf> <out dir>"""
import sys, math, numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter
S = 4; N = 512*S//2; im = Image.new('RGB', (N*2, N)); d = ImageDraw.Draw(im); font = lambda s: ImageFont.truetype(sys.argv[1], int(s*N))
def at(cx, a, r): return cx+math.sin(a)*r*N, N/2-math.cos(a)*r*N
def text(p, s, f, c): d.text(p, s, font=f, fill=c, anchor='mm')
def tick(cx, a, r0, r1, w, c): d.line([at(cx, a, r0), at(cx, a, r1)], fill=c, width=max(1, int(w*N)))
for m in range(60): tick(N/2, m*math.pi/30, .445 if m % 5 else .425, .468, .005 if m % 5 else .011, (230, 0, 0))
for h in range(1, 13):
    a = h*math.pi/6; text(at(N/2, a, .335), str(h), font(.125), (240, 240, 0)); text(at(N/2, a, .215), str(h+12), font(.052), (165, 0, 0))
    x, y = at(N/2, a, .408); r = .011*N; d.ellipse([x-r, y-r, x+r, y+r], fill=(200, 255, 0))
text((N/2, N*.385), 'LEIJONA', font(.036), (170, 0, 0))
C = N*1.5            # -50 .. +10 over 270 degrees
for t in range(-50, 11, 2):
    a = math.radians(-135+(t+50)*4.5); big = t % 10 == 0; tick(C, a, .40 if big else .425, .458, .012 if big else .006, (235, 235 if big else 0, 0))
    if big: text(at(C, a, .305), str(abs(t)), font(.098), (240, 200, 0))
text((C, N*.74), '°C', font(.085), (190, 0, 0)); text((C-.0*N, N*.635), '−', font(.10), (190, 0, 0))
im = im.resize((512, 256), Image.LANCZOS); a = np.asarray(im).copy(); rng = np.random.default_rng(4)
a[..., 2] = np.asarray(Image.fromarray((rng.uniform(0, 1, (64, 128))*255).astype(np.uint8)).resize((512, 256), Image.BICUBIC)); Image.fromarray(a).save(sys.argv[2]+'/dial.png')
