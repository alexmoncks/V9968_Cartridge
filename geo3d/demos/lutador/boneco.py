#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""boneco.py folha.png : an original test fighter, 16 colours on magenta, one
animation a row, so that the converter can be tried without anybody's sprites."""
import sys, math
from PIL import Image, ImageDraw
S = 4; W, H = 120, 150
SKIN, SKIN2, GI, GI2, GI3, BELT, HAIR, OUT, BAND = (232, 176, 128), (184, 120, 80), (240, 240, 232), (192, 200, 216), (136, 144, 176), (40, 40, 56), (72, 40, 24), (24, 16, 24), (32, 128, 96)
# joints: hip x,y, lean, head, and angles (degrees, 0 = down, + = forward) of arms and legs (upper, lower)
BASE = dict(hx=0, hy=52, lean=8, a1=(50, 130), a2=(20, 120), l1=(35, -5), l2=(-30, -45), up=0)
def P(**k): return {**BASE, **k}
def mix(a, b, t): return {k: tuple(x + (y - x) * t for x, y in zip(a[k], b[k])) if isinstance(a[k], tuple) else a[k] + (b[k] - a[k]) * t for k in a}
def keys(ks, n): return [mix(ks[int(i / n * (len(ks) - 1))], ks[int(i / n * (len(ks) - 1)) + 1], i / n * (len(ks) - 1) % 1) for i in range(n)] + [ks[-1]]
IDLE = P(); LOW = P(hy=49, lean=11, a1=(44, 126), a2=(14, 114), l1=(41, -8), l2=(-36, -50))
ANIM = [("parado", keys([IDLE, LOW, IDLE], 8)[:-1]),
        ("andar", keys([IDLE, P(l1=(10, -10), l2=(-5, -40), hy=55), P(l1=(-28, -45), l2=(35, 0)), P(l1=(-5, -40), l2=(10, -10), hy=55), IDLE], 8)[:-1]),
        ("soco", keys([IDLE, P(lean=-4, a2=(-40, 90), hx=-3), P(lean=22, a2=(88, 92), a1=(20, 130), hx=6, l1=(42, 0)), P(lean=20, a2=(86, 90), a1=(20, 130), hx=6, l1=(42, 0)), IDLE], 7)),
        ("chute", keys([IDLE, P(lean=-6, l2=(40, -50), hx=0, l1=(5, -5)), P(lean=-32, l2=(112, 108), l1=(-4, -6), hx=2, hy=55), P(lean=-30, l2=(108, 104), l1=(-4, -6), hx=2, hy=55), P(lean=-6, l2=(40, -50), l1=(5, -5)), IDLE], 9)),
        ("salto", keys([LOW, P(hy=42, lean=16, l1=(60, -40), l2=(-20, -80)), P(up=14, l1=(20, 0), l2=(-10, -20), a1=(140, 170)), P(up=16, l1=(80, -30), l2=(50, -60)), P(up=6, l1=(30, 0), l2=(-20, -30)), P(hy=42, lean=16, l1=(60, -40), l2=(-20, -80)), IDLE], 10)),
        ("bola", keys([IDLE, P(lean=-10, hy=46, a1=(-30, 60), a2=(-40, 50), hx=-5, l1=(48, -4)), P(lean=26, hy=46, a1=(86, 90), a2=(80, 92), hx=5, l1=(50, -4), l2=(-45, -50)), P(lean=25, hy=46, a1=(86, 90), a2=(80, 92), hx=5, l1=(50, -4), l2=(-45, -50)), IDLE], 10))]
def draw(p):
    im = Image.new("RGB", (W * S, H * S), (255, 0, 255)); d = ImageDraw.Draw(im); ox, gy = 50, 142
    pol = lambda x, y, a, l: (x + math.sin(math.radians(a)) * l, y + math.cos(math.radians(a)) * l)
    hip = (ox + p["hx"], gy - p["hy"] - p["up"]); neck = pol(*hip, 180 - p["lean"], 34); head = pol(*neck, 180 - p["lean"] * .7, 10)
    def cap(a, b, r1, r2, c):
        n = 24
        for i in range(n + 1):
            t = i / n; x, y, r = a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, r1 + (r2 - r1) * t; d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=c)
    def limb(a, m, b, r, c, sh):
        cap(a, m, r[0] + 1.3, r[1] + 1.3, OUT); cap(m, b, r[1] + 1.3, r[2] + 1.3, OUT); cap(a, m, r[0], r[1], sh); cap(m, b, r[1], r[2], sh)
        o = lambda q: (q[0] - 1.1, q[1] - 1.4); cap(o(a), o(m), r[0] - 1.8, r[1] - 1.6, c); cap(o(m), o(b), r[1] - 1.6, r[2] - 1.5, c)
    def leg(ang, c, sh):
        k = pol(*hip, ang[0], 25); f = pol(*k, ang[1], 25); limb(hip, k, f, (8.5, 7, 5), c, sh); t = (f[0] + 8, f[1] + 2); limb(f, (f[0] + 3, f[1] + 1.5), t, (4.4, 4, 3), SKIN, SKIN2)
    def arm(ang, c, sh):
        s = (neck[0], neck[1] + 5); e = pol(*s, ang[0], 17); h = pol(*e, ang[1], 16); limb(s, pol(*s, ang[0], 8), e, (6.5, 6, 5), c, sh); limb(e, pol(*e, ang[1], 8), h, (4, 3.8, 3.6), SKIN, SKIN2); cap(h, h, 6, 6, OUT); cap(h, h, 4.8, 4.8, SKIN2); cap((h[0] - .8, h[1] - 1), (h[0] - .8, h[1] - 1), 3.4, 3.4, SKIN)
    arm(p["a1"], GI2, GI3); leg(p["l2"], GI2, GI3); leg(p["l1"], GI, GI2); limb(hip, pol(*hip, 180 - p["lean"], 17), neck, (10, 11, 11), GI, GI2)
    b = pol(*hip, 180 - p["lean"], 4); cap((b[0] - 7, b[1]), (b[0] + 7, b[1] + 1), 3, 3, BELT); cap((b[0] + 4, b[1]), (b[0] + 6, b[1] + 13), 2, 1.6, BELT)
    cap(neck, head, 4.5, 4.5, SKIN2); cap(head, head, 9.6, 9.6, OUT); cap(head, head, 8.3, 8.3, SKIN2); cap((head[0] + 1, head[1]), (head[0] + 1, head[1]), 7, 7, SKIN)
    cap((head[0] - 3, head[1] - 4), (head[0] + 3, head[1] - 6), 6, 4.5, HAIR); cap((head[0] - 7, head[1] - 1), (head[0] + 6, head[1] - 3), 1.7, 1.7, BAND); cap((head[0] - 8, head[1] - 1), (head[0] - 17, head[1] + 4), 1.8, 1, BAND); cap((head[0] + 5, head[1] + 1), (head[0] + 5, head[1] + 1), 1, 1, OUT)
    arm(p["a2"], GI, GI2); return im
def main():
    cols = [SKIN, SKIN2, GI, GI2, GI3, BELT, HAIR, OUT, BAND, (255, 0, 255)]; pal = Image.new("P", (1, 1)); pal.putpalette([v for c in cols for v in c] + [0] * (768 - 30))
    n = max(len(a) for _, a in ANIM); sheet = Image.new("RGB", (n * W, len(ANIM) * H), (255, 0, 255))
    for r, (_, a) in enumerate(ANIM):
        for c, p in enumerate(a): sheet.paste(draw(p).resize((W, H), Image.NEAREST), (c * W, r * H))
    sheet.save(sys.argv[1]); print(f"{sys.argv[1]}: {sum(len(a) for _, a in ANIM)} poses, " + ", ".join(n for n, _ in ANIM))
if __name__ == "__main__": main()
