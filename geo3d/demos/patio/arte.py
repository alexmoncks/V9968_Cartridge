# SPDX-License-Identifier: MIT
"""The railway yard at dusk: an original stage, drawn by this file and nothing else.
Back to front: sky, hills, town, yard (what stands beyond the tracks), track bed, the
train that goes by, and the platform. Each one is a PNG that montar.py reads."""
import os
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

W, H, UP, BED, FEET, K = 512, 212, 164, 140, 200, 4                # width, screen, lines above the platform, the track bed's first line, feet, oversampling
C, VBED = 120, .62                                                # the platform's depth; the yard's and the tracks' speed
rng = np.random.default_rng(1957); INK = np.array([24, 16, 30.])


def noise(w, h, cx, cy, seed):
    r = np.random.default_rng(seed); g = r.random((h // cy + 3, max(1, w // cx))); g = np.concatenate([g, g[:, :2]], 1); y, x = np.mgrid[0:h, 0:w]
    return ndimage.map_coordinates(g, [y / cy, (x / cx) % (g.shape[1] - 2)], order=1)


def fbm(w, h, cx, cy, seed): return sum(noise(w, h, max(1, cx >> i), max(1, cy >> i), seed + i) * .5 ** i for i in range(4)) / 1.875


def ramp(t, stops): p, c = zip(*stops); return np.stack([np.interp(t, p, [k[i] for k in c]) for i in range(3)], -1)


def rgba(c, m): return np.concatenate([np.clip(c, 0, 255), 255. * m[..., None]], -1).astype("u1")


def sky(h=130):
    y, x = np.mgrid[0:h, 0:W]; s = ramp(y / 112, [(0, (30, 26, 74)), (.3, (92, 46, 112)), (.6, (196, 78, 98)), (.82, (244, 142, 86)), (1, (255, 206, 130))]); d = np.hypot((x - 300) * .8, y - 98); s += np.clip(1 - d / 150, 0, 1)[..., None] ** 2 * np.array([60, 60, 24])
    n = fbm(W, h, 96, 16, 11); m = np.clip((n - .5) * 6, 0, 1) * np.clip((74 - y) / 26, 0, 1); up = np.clip((n - np.roll(n, -3, 0)) * 14 + .5, 0, 1)[..., None]                                       # lit from below, by the sun
    cl = np.array([86, 48, 104]) * (1 - up) + np.array([255, 164, 118]) * up; s = s * (1 - .8 * m[..., None]) + cl * .8 * m[..., None]; r = np.hypot((x - 300) * .87, y - 96); s = np.where((r < 13)[..., None], np.array([255, 244, 196]), s); return np.clip(s, 0, 255).astype("u1")


def hills(h=64):
    """Two ranges, 512 wide and round, on the sky near the horizon (no clouds there: it joins the sky
    above it, which goes slower, without a seam). Line 0 of the picture is line 76 of the screen."""
    y, x = np.mgrid[0:h, 0:W]; t = np.arange(W) * 2 * np.pi / W; o = np.concatenate([sky(), np.zeros((40, W, 3), "u1") + 90])[76:76 + h].astype(float)
    for base, amp, far, seed, ph in ((24, 20, 1., 21, .7), (40, 13, .45, 41, 2.9)):
        r = base - amp * (.62 * np.sin(2 * t + ph) + .3 * np.sin(5 * t + 2.3 * ph) + .16 * np.sin(13 * t + ph)) - 5 * (fbm(W, 1, 20, 1, seed)[0] - .5); k = y >= r; relief = fbm(W, h, 40, 22, seed + 5); lit = np.clip((np.roll(relief, 3, 1) - relief) * 9 + .42, 0, 1); dep = np.clip((y - r) / 46, 0, 1)
        lo, hi = np.array([74, 42, 88]) * (.62 + .5 * far), np.array([196, 104, 116]) * (.62 + .42 * far); c = lo + (hi - lo) * lit[..., None]; c = c + (np.array([128, 74, 112]) - c) * dep[..., None] * .55; c = np.where(((y - r) < 1.4)[..., None], c * .5 + np.array([255, 176, 130]) * .5, c); o = np.where(k[..., None], c, o)
    return np.clip(o, 0, 255).astype("u1")


def town(h=46):
    """Houses in three quarters, a church, trees; line 0 is line 96 of the screen."""
    im = Image.new("RGBA", (W * K, h * K)); d = ImageDraw.Draw(im); P = lambda *q: [(a * K, b * K) for a, b in q]; r = np.random.default_rng(7)
    def tree(x, y, s):
        for i in range(9): a = r.random() * 6.28; q = r.random() * s; u, v, w = x + q * np.cos(a), y - s + q * .7 * np.sin(a), s * .55; c = (34, 34, 52, 255) if i < 5 else (62, 52, 62, 255); d.ellipse([(u - w) * K, (v - w * .8) * K, (u + w) * K, (v + w * .8) * K], fill=c)
    def house(x, y, w, q, hh):                                     # front w wide, side q, walls hh high; the sun is on the side
        d.polygon(P((x, y - hh), (x + w / 2, y - hh - w * .32), (x + w, y - hh), (x + w, y), (x, y)), fill=(70, 46, 74, 255)); d.polygon(P((x + w, y - hh), (x + w + q, y - hh - 1), (x + w + q, y), (x + w, y)), fill=(134, 78, 86, 255)); d.polygon(P((x + w / 2, y - hh - w * .32), (x + w / 2 + q, y - hh - w * .32 - 1), (x + w + q + 1, y - hh), (x + w + 1, y - hh + 1)), fill=(176, 84, 72, 255)); d.line(P((x - 1, y - hh + 1), (x + w / 2, y - hh - w * .32), (x + w / 2 + q, y - hh - w * .32 - 1)), fill=(216, 122, 88, 255), width=3)
        for u in np.arange(x + 2, x + w - 2, 4.5):
            if r.random() < .6: d.rectangle([u * K, (y - hh + 3) * K, (u + 1.7) * K, (y - hh + 5.5) * K], fill=(255, 208, 116, 255))
        if q > 7: d.rectangle([(x + w + q / 2) * K, (y - hh + 3) * K, (x + w + q / 2 + 1.7) * K, (y - hh + 5.5) * K], fill=(58, 36, 60, 255))
    for x in range(0, W, 13): tree(x + r.random() * 9, 34 + r.random() * 5, 5 + r.random() * 4)
    x = 4
    while x < W - 28:
        w, q = 9 + r.random() * 7, 6 + r.random() * 6
        if not 196 < x < 236 and not 176 < x + w + q < 236: house(x, 40 + r.random() * 3, w, q, 9 + r.random() * 5)
        x += w + q + r.random() * 7
    d.polygon(P((198, 24), (206, 17), (214, 24), (214, 44), (198, 44)), fill=(84, 54, 84, 255)); d.polygon(P((214, 24), (230, 23), (230, 44), (214, 44)), fill=(150, 88, 92, 255)); d.polygon(P((206, 17), (222, 16), (231, 24), (214, 25)), fill=(178, 86, 74, 255)); d.rectangle([188 * K, 14 * K, 194 * K, 44 * K], fill=(80, 52, 82, 255)); d.rectangle([194 * K, 14 * K, 199 * K, 44 * K], fill=(164, 98, 98, 255)); d.polygon(P((187, 14), (194, 3), (200, 14)), fill=(120, 62, 74, 255)); d.polygon(P((194, 3), (200, 14), (194, 14)), fill=(206, 110, 84, 255)); d.line(P((194, 0), (194, 4)), fill=(60, 40, 66, 255), width=3); d.line(P((192.6, 1.4), (195.4, 1.4)), fill=(60, 40, 66, 255), width=3); d.rectangle([190 * K, 18 * K, 192 * K, 22 * K], fill=(255, 214, 120, 255))
    for x in range(0, W, 9): tree(x + r.random() * 7, 47, 5)
    a = np.array(im.resize((W, h), Image.BOX)); m = a[..., 3] > 120; m[27:] = 1; c = a[..., :3].astype(float); c[~(a[..., 3] > 120)] = 36, 32, 52; return rgba(c + (noise(W, h, 2, 2, 5)[..., None] - .5) * 12, m)


# ---------------------------------------------------------------- things with volume: a small renderer
class Cena:
    """Boxes and cylinders seen from the side and a little from above: x to the right, y up,
    z away from us. A point goes to (x + z * ax, base - y - z * ay); the light comes from the sun, behind and to the right."""
    def __init__(s, w, h, base, ax=.32, ay=.42): s.k = K; s.w, s.h, s.base, s.ax, s.ay = w, h, base, ax, ay; s.c = np.zeros((h * K, w * K, 3)); s.a = np.zeros((h * K, w * K), bool)
    def poly(s, q, col, grad=None):
        """q: 3D points; grad: a function of (u, v) in 0..1 over the box around it -> light."""
        p = [((x + z * s.ax) * K, (s.base - y - z * s.ay) * K) for x, y, z in q]; im = Image.new("L", (s.w * K, s.h * K)); ImageDraw.Draw(im).polygon(p, fill=255); m = np.array(im) > 0
        if not m.any(): return
        c = np.array(col, float)
        if grad: yy, xx = np.nonzero(m); u = (xx - xx.min()) / max(1, np.ptp(xx)); v = (yy - yy.min()) / max(1, np.ptp(yy)); s.c[yy, xx] = c * grad(u, v)[:, None]
        else: s.c[m] = c
        s.a |= m
    def box(s, x, y, z, w, h, d, col, top=1.45, side=.7, grad=None):
        X, Y, Z = x + w, y + h, z + d; s.poly([(X, y, z), (X, y, Z), (X, Y, Z), (X, Y, z)], np.array(col) * side); s.poly([(x, Y, z), (X, Y, z), (X, Y, Z), (x, Y, Z)], np.minimum(255, np.array(col) * top + 16), lambda u, v: 1.08 - .3 * (1 - v)); s.poly([(x, y, z), (X, y, z), (X, Y, z), (x, Y, z)], col, grad or (lambda u, v: 1.06 - .34 * v))
    def tubo(s, x, y, z, w, r, col):                               # a cylinder that lies along x
        ny, nx = s.h * K, s.w * K; yy, xx = np.mgrid[0:ny, 0:nx]; cy = (s.base - y - z * s.ay) * K; t = (cy - yy) / (r * K); m = (np.abs(t) < 1) & (xx >= (x + z * s.ax) * K) & (xx < (x + w + z * s.ax) * K); l = np.clip(.42 + .55 * t + .5 * np.exp(-((t - .62) / .16) ** 2), .2, 1.7); s.c[m] = np.array(col, float) * l[m][:, None]; s.a |= m
    def disco(s, x, y, z, r, col, edge=None):
        yy, xx = np.mgrid[0:s.h * K, 0:s.w * K]; cx, cy = (x + z * s.ax) * K, (s.base - y - z * s.ay) * K; q = np.hypot(xx - cx, yy - cy) / K; m = q < r; l = 1.1 - .5 * (yy - cy) / (r * K); s.c[m] = (np.array(col, float) * l[..., None])[m]; s.a |= m
        if edge: e = m & (q > r - 1); s.c[e] = edge
    def linha(s, p, col, w=1.):
        im = Image.new("L", (s.w * K, s.h * K)); ImageDraw.Draw(im).line([((x + z * s.ax) * K, (s.base - y - z * s.ay) * K) for x, y, z in p], fill=255, width=max(1, int(w * K))); m = np.array(im) > 0; s.c[m] = col; s.a |= m
    def fim(s, seed=3, dirt=16, ink=True):
        a = s.a.reshape(s.h, K, s.w, K).mean((1, 3)); c = (s.c * s.a[..., None]).reshape(s.h, K, s.w, K, 3).sum((1, 3)) / np.maximum(1, s.a.reshape(s.h, K, s.w, K).sum((1, 3)))[..., None]; m = a > .5; c = c + (fbm(s.w, s.h, 14, 6, seed)[..., None] - .5) * dirt * 2 + (noise(s.w, s.h, 1, 1, seed + 9)[..., None] - .5) * dirt * .5
        if ink: e = m & ~ndimage.binary_erosion(m, border_value=1); c[e] = c[e] * .35 + INK * .5
        return rgba(c, m)


RUST, IRON, SUN = np.array([112, 58, 40.]), np.array([50, 42, 52.]), np.array([255, 196, 138.])


def grime(a, seed, top, floor):
    """Years of work on a painted wagon: dust from below, rust that runs from the seams, faded paint,
    and the low sun on the edges that look up."""
    c = a[..., :3].astype(float); m = a[..., 3] > 0; h, w = m.shape; y = np.arange(h)[:, None]; n = fbm(w, h, 24, 10, seed); fine = noise(w, h, 1, 1, seed + 1); runs = noise(w, h, 2, 26, seed + 2) * noise(w, h, 9, 14, seed + 3)
    g = c.mean(-1, keepdims=True); c = c * .74 + g * .26; dust = np.clip((y - (floor - 30)) / 34, 0, 1) * (.35 + .5 * n); c = c + (np.array([116, 84, 74]) - c) * dust[..., None] * .62; k = np.clip((runs - .34) * 3.2, 0, .62) * (y > top + 3) * (y < floor); c = c + (RUST * (.7 + .5 * n[..., None]) - c) * k[..., None]; c *= (.86 + .2 * n + .1 * fine)[..., None]
    up = m & ~np.roll(m, 1, 0); up[0] = 0; c[up] = c[up] * .45 + SUN * .55; low = m & ~np.roll(m, -1, 0); c[low] *= .45; return rgba(c, m)


def bogie(s, x, n=3, gap=15, r=5.6):
    """n axles: wheels in the dark behind a cast frame, axle boxes, springs, brake gear."""
    w = gap * (n - 1); s.box(x - 7, 3, 7, w + 14, 9, 12, (26, 20, 28), 1, 1)
    for u in range(n): s.disco(x + u * gap, r, 3, r, (58, 48, 56), (128, 100, 92)); s.disco(x + u * gap, r, 3, r * .5, (36, 28, 36))
    s.box(x - 7, 8, 1, w + 14, 2.6, 1.6, (66, 56, 64), 1.5)
    for u in range(n):
        X = x + u * gap; s.box(X - 2.6, 3.4, .6, 5.2, 5.4, 1, (76, 64, 70), 1.4); s.disco(X, 5.8, .4, 1.5, (150, 116, 100))
        if u < n - 1: s.poly([(X + 4, 8, .8), (X + gap - 4, 8, .8), (X + gap - 6, 5, .8), (X + 6, 5, .8)], (58, 48, 56)); [s.linha([(X + gap / 2 - 2 + d, 5, .6), (X + gap / 2 - 2 + d, 8.4, .6)], (140, 108, 94), .5) for d in (0, 1.5, 3)]
    for X in (x - 9, x + w + 8): s.linha([(X, 2.4, .5), (X, 9, .5)], (70, 56, 60), .7)


def frame(s, L, y=11):
    s.box(3, y, 1, L, 3.2, 20, (58, 48, 56), 1.3); s.linha([(3, y + .4, .8), (3 + L, y + .4, .8)], (30, 24, 32), .6)
    for x in (-3, L + 3): s.box(x, y + .4, 8, 6, 2.4, 4, (46, 38, 46), 1.4)
    for x in (4, L): s.linha([(x + 1, y, 1), (x + 1, y - 5, 1)], (120, 92, 84), .5)


def loco():
    """A road switcher of six axles: long low hood, narrow cab, a walkway with thin rails."""
    s = Cena(250, 72, 69, .3, .32); L = 232; blue, sand = (44, 62, 78), (186, 150, 104); frame(s, L); bogie(s, 34); bogie(s, 176)
    s.tubo(84, 6.6, 3, 62, 4.8, (72, 62, 70)); s.box(82, 10, 2, 66, 1.4, 14, (64, 54, 62))
    for x in (84, 104, 126, 145): s.linha([(x, 2.4, 1.6), (x, 11, 1.6)], (112, 88, 84), .6)
    s.box(3, 14, 0, L, 1.6, 22, (92, 78, 78), 1.35)
    s.box(12, 15.6, 5, 146, 25, 12, blue, 1.35); s.box(12, 15.6, 4.8, 146, 6.4, .3, sand, 1, 1)
    for x in range(20, 158, 11):
        s.linha([(x, 16, 4.6), (x, 40, 4.6)], (26, 36, 48), .45); s.linha([(x + .7, 16, 4.6), (x + .7, 40, 4.6)], (76, 92, 104), .3)
        s.linha([(x + 8.6, 27, 4.4), (x + 8.6, 29.6, 4.4)], (168, 138, 112), .5)
    for x0, x1, y0, y1 in ((22, 52, 30, 38.6), (111, 151, 29, 38.6), (67, 84, 33, 38.6)):
        s.box(x0, y0, 4.4, x1 - x0, y1 - y0, .3, (22, 24, 34), 1, 1)
        for y in np.arange(y0 + .8, y1, 1.25): s.linha([(x0 + .6, y, 4.2), (x1 - .6, y, 4.2)], (90, 100, 108), .32)
        for x in range(x0 + 10, x1 - 3, 10): s.linha([(x, y0, 4.1), (x, y1, 4.1)], (44, 56, 68), .8)
    for x in (24, 40, 118, 134): s.box(x, 40.6, 6.4, 12, 1.4, 9, (44, 50, 60), 1.5); [s.linha([(x + d, 42, 7), (x + d, 42, 15)], (24, 28, 36), .35) for d in range(2, 12, 2)]
    s.box(70, 40.6, 8, 11, 3, 5, (50, 46, 54)); s.box(90, 40.6, 8, 8, 2, 6, (64, 66, 72)); s.tubo(57, 42.6, 9, 9, 1.4, (150, 124, 104))
    s.box(160, 15.6, 1.4, 27, 32, 18, blue, 1.3); s.box(158.6, 47.4, .4, 30.4, 1.4, 20.5, (52, 60, 72), 1.45); s.box(160, 15.6, 1.2, 27, 6.4, .3, sand, 1, 1)
    for x, w in ((163.4, 8.6), (174.6, 8.6)):
        s.box(x - .7, 34, 1, w + 1.4, 10.6, .3, (24, 28, 38), 1, 1); s.poly([(x, 34.8, .8), (x + w, 34.8, .8), (x + w, 43.8, .8), (x, 43.8, .8)], (232, 170, 100), lambda u, v: .34 + .62 * (1 - v) ** 2); s.linha([(x + w / 2, 34.8, .7), (x + w / 2, 43.8, .7)], (40, 40, 50), .5)
    s.linha([(162, 45.4, .2), (185, 45.4, .2)], (28, 34, 44), .9); s.poly([(187, 36, 4), (187, 36, 17), (187, 44, 17), (187, 44, 4)], (170, 112, 78)); s.linha([(187, 40, 10.4), (187, 36, 10.4)], (40, 40, 50), .5)
    s.box(187, 15.6, 5, 34, 17, 12, blue, 1.35); s.box(187, 15.6, 4.8, 34, 6.4, .3, sand, 1, 1); s.poly([(221, 32.6, 5), (221, 32.6, 17), (225, 28, 17), (225, 28, 5)], (96, 110, 118)); s.poly([(225, 15.6, 5), (225, 15.6, 17), (225, 28, 17), (225, 28, 5)], (60, 74, 86)); s.poly([(221, 15.6, 5), (225, 15.6, 5), (225, 28, 5), (221, 32.6, 5)], blue)
    for x in (198, 210): s.linha([(x, 16, 4.6), (x, 32, 4.6)], (26, 36, 48), .45)
    s.box(190, 32.6, 9, 7, 1.6, 5, (60, 66, 74)); s.disco(225, 25, 8, 1.5, (255, 232, 170)); s.disco(225, 25, 12.5, 1.5, (255, 232, 170))
    for a, b in ((6, 158), (190, 232)):                             # the rails of the walkway
        for x in range(a, b, 13): s.linha([(x, 15.6, 0), (x, 24, 0)], (164, 132, 106), .42)
        s.linha([(a, 24, 0), (b - (b - a - 1) % 13, 24, 0)], (206, 168, 128), .45)
    for x in (5, 228):
        for y in (2.6, 5.6, 8.6): s.box(x, y, 0, 6.4, .8, 4, (124, 98, 88), 1.5)
    s.poly([(235, 2.4, 3), (238, 2.4, 11), (236, 11, 11), (234, 11, 3)], (80, 66, 70)); a = grime(s.fim(12, 5, False), 12, 20, 60); d = GL("1957")[::2]; m = d > 0; y, x = 45, 166; a[y:y + 5, x:x + d.shape[1]][m] = 206, 178, 136, 255; return a


def vagao(col, kind, seed):
    s = Cena(190, 72, 69, .3, .32); L = 168; frame(s, L); bogie(s, 22, 2, 17); bogie(s, 134, 2, 17); lo = tuple(v * .5 for v in col); hi = tuple(min(255, v * 1.3 + 10) for v in col); s.tubo(66, 7, 6, 22, 2.8, (72, 60, 66)); s.box(96, 5, 6, 9, 5, 5, (62, 52, 60)); s.linha([(58, 9, 3), (126, 9, 3)], (90, 72, 74), .6)
    if kind == "fechado":                                          # a box car: ribs, one sliding door, its ladder, a walkway on the roof
        s.box(4, 14.2, 1, L - 2, 34, 18, col, 1.25); s.poly([(3, 48.2, 0), (L + 3, 48.2, 0), (L + 3, 51.4, 10), (3, 51.4, 10)], tuple(v * .86 for v in col), lambda u, v: 1.3 - .3 * v); s.linha([(3, 48, 0), (L + 3, 48, 0)], lo, .8)
        for x in np.arange(9.5, L, 7.6):
            if not 64 < x < 108: s.box(x, 15, .5, 1.5, 32.4, .5, hi, 1, .5); s.linha([(x + 2, 15, .4), (x + 2, 47, .4)], lo, .6)
        s.box(68, 15, .2, 35, 32, .6, lo, 1, 1); s.box(69, 15.8, -.2, 33, 30.6, .4, tuple(v * .92 for v in col), 1, 1)
        for x in np.arange(74, 101, 5.4): s.linha([(x, 16, -.4), (x, 46, -.4)], lo, .45); s.linha([(x + .7, 16, -.4), (x + .7, 46, -.4)], hi, .3)
        for y in (15.2, 47): s.linha([(64, y, -.4), (142, y, -.4)], (120, 92, 82), .7)
        s.linha([(97, 26, -.7), (97, 33, -.7)], (196, 158, 118), .6); s.box(4, 51.6, 8.6, L - 2, .5, 3, (118, 92, 84), 1.4)
        for x in range(12, L, 16): s.linha([(x, 48.4, 0), (x, 51.4, 10)], lo, .4)
        for x in (6, L - 6):
            for y in range(16, 48, 4): s.linha([(x, y, -.2), (x + 5, y, -.2)], (156, 122, 100), .4)
    elif kind == "tanque":                                         # a tank car: rounded ends, straps, dome, a rail round the walkway
        for i in range(8): q = i / 8; s.tubo(8 - 5 * q, 31, 9, 160 + 10 * q, 15.6 * np.sqrt(1 - q ** 2.4), col)
        for x in (24, 62, 106, 146): s.tubo(x, 31, 9, 1.3, 15.9, lo)
        for x in (43, 84, 126): s.tubo(x, 31, 9, .5, 15.7, tuple(v * .72 for v in col))
        s.box(78, 45.4, 6, 14, 4.4, 7, tuple(v * .9 for v in col), 1.4); s.box(66, 45.4, 3, 38, .7, 13, (96, 78, 76), 1.4)
        for x in range(66, 106, 8): s.linha([(x, 46, 3), (x, 51.6, 3)], (150, 120, 100), .4)
        s.linha([(66, 51.6, 3), (104, 51.6, 3)], (190, 154, 120), .45)
        for x in (82, 88): s.linha([(x, 12, 0), (x, 46, 2)], (168, 134, 108), .5)
        for y in range(14, 46, 3): s.linha([(82, y, 0), (88, y, 0)], (150, 118, 98), .4)
        for x in (20, 142): s.poly([(x, 14, 3), (x + 12, 14, 3), (x + 10, 20, 3), (x + 2, 20, 3)], (60, 50, 58))
    else:                                                          # a hopper, with its slopes and ribs, heaped with ore
        s.poly([(4, 24, 3), (24, 14.2, 3), (24, 40, 3), (4, 40, 3)], (40, 34, 42)); s.poly([(L + 2, 24, 3), (L - 18, 14.2, 3), (L - 18, 40, 3), (L + 2, 40, 3)], (40, 34, 42)); r = np.random.default_rng(seed); s.poly([(5, 34, 17)] + [(5 + (L - 6) * t, 37.5 + 5 * abs(np.sin(t * np.pi * 3)) ** .8, 9) for t in np.linspace(0, 1, 40)] + [(L, 34, 17), (L, 30, 2), (5, 30, 2)], (62, 38, 38))
        for i in range(620): x, z = 7 + r.random() * (L - 9), 1.5 + r.random() * 16; b = 39 + 5.4 * abs(np.sin((x - 7) / (L - 9) * np.pi * 3)) ** .8 * np.sin(z / 18 * np.pi) + r.random(); g = .45 + .75 * r.random() ** 1.5; s.disco(x, b, z, .7 + r.random() * 1.1, tuple(v * g for v in (122, 74, 62)))
        s.poly([(4, 26, 1), (26, 14.2, 1), (L - 20, 14.2, 1), (L + 2, 26, 1), (L + 2, 40, 1), (4, 40, 1)], col, lambda u, v: 1.1 - .42 * v); s.box(3, 39, .4, L, 1.8, .8, hi, 1.3, .6)
        for x in np.arange(12, L, 11.3): s.box(x, 15.6 if 26 < x < L - 22 else 22, .4, 1.8, 24, .6, hi, 1, .5); s.linha([(x + 2.4, 17 if 26 < x < L - 22 else 23, .3), (x + 2.4, 39, .3)], lo, .6)
        for x in (48, 86, 124): s.poly([(x - 9, 14.2, 2), (x + 9, 14.2, 2), (x + 4, 6, 2), (x - 4, 6, 2)], lo, lambda u, v: 1.2 - .5 * v); s.linha([(x - 4, 6, 1.6), (x + 4, 6, 1.6)], (150, 118, 100), .7)
    return grime(s.fim(seed, 5, False), seed * 7, 18, 60)


G5 = {"1": "0010 0110 0010 0010 0111", "9": "0110 1001 0111 0001 0110", "5": "1111 1000 1110 0001 1110", "7": "1111 0001 0010 0100 0100"}
def GL(t): return np.concatenate([np.pad(np.repeat(np.array([[int(v) for v in r] for r in G5[c].split()]), 2, 0), ((0, 0), (0, 2))) for c in t], 1)


def yard():
    """What stands beyond the tracks: water tower, palms, lamp, station. Lines 0 to BED + 2."""
    s = Cena(W, BED + 4, BED + 2, .3, .3); wood, iron = (150, 92, 72), (74, 52, 62)
    for z in (22, 0):
        for x in (110, 152): s.linha([(x + (-6 if x < 130 else 6), 0, z), (x, 76, z)], (58, 40, 52) if z else (134, 88, 78), 3.4)
        s.linha([(106, 22, z), (156, 60, z)], (70, 48, 58) if z else (156, 104, 88), 1.4); s.linha([(156, 22, z), (106, 60, z)], (70, 48, 58) if z else (156, 104, 88), 1.4); s.linha([(105, 40, z), (157, 40, z)], (84, 58, 64), 1.6)
    s.box(102, 76, -2, 58, 3, 28, (108, 70, 66)); yy, xx = np.mgrid[0:s.h * K, 0:s.w * K]; cx, r = 134.6, 28.5                          # the tank, round
    x, y = xx / K, s.base - yy / K; u = (x - cx) / r; e = np.sqrt(np.clip(1 - u ** 2, 0, 1)) * 5; m = (np.abs(u) < 1) & (y > 84 - e) & (y < 118 + e * .2); l = np.clip(.46 + .5 * u + .75 * np.exp(-((u - .62) / .2) ** 2), .3, 1.55); pl = .9 + .16 * (np.floor(np.arcsin(np.clip(u, -1, 1)) * 9) % 2); s.c[m] = (np.array(wood, float) * (l * pl)[..., None])[m]; s.a |= m
    for b in (90, 101, 112): q = m & (np.abs(y - b + e) < .9); s.c[q] = (np.array([226, 170, 130.]) * (l * .8)[..., None])[q]
    k = (y > 116 - e) & (y < 138) & (np.abs(x - cx) < (138 - y) * 1.42 + 1) & (np.abs(u) < 1.13); t = np.clip((x - cx) / np.maximum(1, (138 - y) * 1.42), -1, 1); s.c[k] = (np.array([182, 74, 54.]) * np.clip(.6 + .5 * t + .5 * np.exp(-((t - .5) / .25) ** 2), .4, 1.6)[..., None])[k]; s.a |= k; s.linha([(163, 0, 0), (163, 84, 0)], (120, 82, 76), 1); s.linha([(167, 0, 0), (167, 84, 0)], (170, 116, 98), 1)
    for v in range(3, 84, 5): s.linha([(163, v, 0), (167, v, 0)], (160, 108, 92), .8)
    st = 372                                                       # the station: its end wall and its long side, and a platform roof
    s.box(st + 14, 0, 4, 140, 52, 40, (206, 146, 98), 1, .62, lambda u, v: 1.05 - .22 * v); s.box(st + 14, 0, 3.6, 140, 15, .4, (124, 62, 58), 1, 1); s.poly([(st + 4, 50, -6), (st + 150, 50, -6), (st + 150, 74, 26), (st + 18, 74, 26)], (182, 78, 54), lambda u, v: .78 + .4 * v)
    for i in range(1, 9): f = i / 9; s.linha([(st + 4 + 14 * f, 50 + 24 * f, -6 + 32 * f), (st + 150, 50 + 24 * f, -6 + 32 * f)], (126, 48, 42), .9)
    for x in range(st + 8, st + 150, 5): s.linha([(x, 50, -6), (x + 9, 74, 26)], (150, 60, 46), .5)
    s.linha([(st + 4, 50, -6), (st + 150, 50, -6)], (238, 150, 100), 1.6); s.linha([(st + 18, 74, 26), (st + 150, 74, 26)], (232, 140, 98), 1.8)
    for x in (st + 26, st + 58, st + 90, st + 122):
        if x == st + 58: s.box(x, 0, 3, 19, 38, .6, (70, 38, 44), 1, 1); s.box(x + 2, 2, 2.6, 7, 33, .4, (126, 74, 62), 1, 1); s.box(x + 10, 2, 2.6, 7, 33, .4, (126, 74, 62), 1, 1)
        else: s.box(x, 15, 3, 19, 24, .6, (96, 54, 52), 1, 1); s.poly([(x + 2, 17, 2), (x + 17, 17, 2), (x + 17, 37, 2), (x + 2, 37, 2)], (255, 208, 118), lambda u, v: .74 + .36 * (1 - v)); s.linha([(x + 9.5, 17, 2), (x + 9.5, 37, 2)], (110, 62, 54), 1.2); s.linha([(x + 2, 28, 2), (x + 17, 28, 2)], (110, 62, 54), 1.2); s.box(x - 1, 14, 2, 21, 1.6, 2, (232, 178, 128))
    for x in (st + 8, st + 48, st + 86): s.box(x, 0, -4, 2.6, 50, 2.6, (96, 62, 62)); s.linha([(x + 2, 40, -4), (x + 10, 50, -4)], (120, 78, 72), 1.4)
    s.box(262, 0, 2, 2.4, 96, 2.4, (70, 50, 60)); s.box(259, 0, 0, 8, 5, 6, (92, 66, 70)); s.linha([(263, 94, 2), (280, 97, 2)], (104, 74, 76), 1.6); s.poly([(273, 96, 2), (287, 96, 2), (283, 90, 2), (277, 90, 2)], (84, 58, 62)); s.poly([(276, 90, 2), (284, 90, 2), (282, 87, 2), (278, 87, 2)], (255, 238, 170))
    a = s.fim(8, 12); r = np.random.default_rng(3); im = Image.new("RGBA", (W * K, s.h * K)); d = ImageDraw.Draw(im)                          # palms, leaf by leaf
    for px, ph, ln in ((206, 92, 30), (228, 74, 25), (330, 84, 27)):
        q = [(px + 7 * np.sin(t * 1.4) * t, s.base - ph * t) for t in np.linspace(0, 1, 20)]
        for i in range(19): d.line([(q[i][0] * K, q[i][1] * K), (q[i + 1][0] * K, q[i + 1][1] * K)], fill=(70, 46, 56, 255), width=int(4.6 * K - i * .08 * K)); d.line([((q[i][0] + 1.1) * K, q[i][1] * K), ((q[i + 1][0] + 1.1) * K, q[i + 1][1] * K)], fill=(178, 108, 88, 255) if i % 2 else (120, 74, 70, 255), width=int(1.4 * K))
        tx, ty = q[-1]
        for j, an in enumerate(np.linspace(0, 2 * np.pi, 15)[:-1]):
            f = [(tx + t * ln * np.cos(an), ty - 9 * np.sin(t * 2.2) + t * t * 17 + t * 7 * np.sin(an)) for t in np.linspace(0, 1, 16)]; back = np.sin(an) < 0
            for i in range(1, 16):
                (x0, y0), l = f[i], (1 - abs(i / 15 - .45)) * 9
                for sg in (-1, 1): c = (44, 56, 58, 255) if back else ((88, 96, 66, 255) if sg < 0 else (52, 70, 62, 255)); d.line([(x0 * K, y0 * K), ((x0 + sg * l * .35 + 2 * np.cos(an)) * K, (y0 + l * .8) * K)], fill=c, width=int(1.3 * K))
            d.line([(u * K, v * K) for u, v in f], fill=(196, 160, 96, 255) if not back else (92, 84, 70, 255), width=int(.9 * K))
    p = np.array(im.resize((W, s.h), Image.BOX)); m = p[..., 3] > 110; a[m] = np.concatenate([p[m][:, :3], np.full((m.sum(), 1), 255, "u1")], 1); return a[:BED]


def bed():
    """Lines BED to UP: ballast, sleepers and the two rails; all of it at the yard's speed."""
    h = UP - BED; y, x = np.mgrid[0:h, 0:W]; g = noise(W, h, 2, 1, 61); big = fbm(W, h, 30, 8, 71); c = np.array([104, 70, 78]) * (.62 + .5 * g + .35 * (big - .5))[..., None]; c = np.where((g > .72)[..., None], c * 1.35 + 14, c); c *= np.linspace(.8, 1.12, h)[:, None, None]
    s = (x + (h - y) * .35) % 16 < 8; z = (y >= 4) & (y < 21); wood = np.array([92, 56, 54]) * (.8 + .5 * noise(W, h, 7, 1, 81))[..., None]; c = np.where((s & z)[..., None], wood, c); e = ((x + (h - y) * .35) % 16 < 1.2) & z; c[e] = 150, 96, 82; c[(s & (y == 21))] = 44, 28, 36
    for r in (7, 16): c[r - 1] = 255, 206, 150; c[r] = 176, 118, 104; c[r + 1] = 84, 56, 66; c[r + 2] = c[r + 2] * .5
    c[:2] = c[:2] * .75; return np.clip(c, 0, 255).astype("u1")


def platform():
    """The platform, UP to H, as it is with the camera in the middle: its edge, then slabs in perspective."""
    n = H - UP; o = np.zeros((n, W, 3)); g = noise(W, n, 2, 1, 91); b = fbm(W, n, 60, 14, 95); r = np.random.default_rng(4); tone = r.random((9, 40))
    for i in range(n):
        s = (i + C) / (FEET - UP + C); X = (np.arange(W) - W / 2) / s; t = i / n
        if i < 7: o[i] = np.array([[255, 214, 150], [226, 160, 118], [150, 98, 90], [126, 80, 80], [112, 70, 74], [100, 62, 68], [88, 54, 62]][i]) * (.88 + .24 * g[i])[:, None]; o[i, (X % 38) < 1] *= .55; continue                    # its edge, seen from the front... and lit
        row = int(np.searchsorted([14, 23, 34], i, "right")); u = X + 21 * (row % 2); k = np.floor(u / 42).astype(int) % 40; c = np.array([186, 134, 116]) * (.84 + .16 * tone[row, k] + .1 * t)[:, None] * (.9 + .16 * g[i] + .22 * (b[i] - .5))[:, None]; f = u % 42
        c = np.where((f < 1.1 / s)[:, None], c * .5, np.where((f < 2.3 / s)[:, None], c * 1.18, c)); o[i] = c * (.5 if i in (14, 23, 34) else 1.16 if i in (15, 24, 35) else 1)
        if 7 <= i < 12: o[i] = o[i] * .25 + np.array([240, 184, 72]) * (.72 + .3 * g[i])[:, None]                                                                  # the yellow line
    return np.clip(o, 0, 255).astype("u1")


def train():
    """A train far away, 256 x 14, that goes by between the hills and the wagons."""
    im = Image.new("RGBA", (256 * K, 14 * K), (0, 0, 0, 0)); dr = ImageDraw.Draw(im); R = lambda a, b, c, d, f: dr.rectangle([a * K, b * K, c * K - 1, d * K - 1], fill=f + (255,)); ink = (30, 18, 40)
    R(2, 3, 34, 11, ink); R(3, 4, 33, 6, (190, 92, 60)); R(3, 6, 33, 10, (120, 46, 52)); R(5, 1, 14, 4, ink); R(6, 5, 11, 8, (255, 214, 120)); R(1, 7, 3, 9, (255, 240, 170))
    for i in range(7): x = 37 + 31 * i; c = ((92, 84, 112), (132, 74, 70), (70, 88, 98))[i % 3]; R(x - 3, 9, x, 10, ink); R(x, 3 + i % 2, x + 28, 11, ink); R(x + 1, 4 + i % 2, x + 27, 6, tuple(v + 40 for v in c)); R(x + 1, 6, x + 27, 10, c)
    for x in [5, 11, 24, 30] + [37 + 31 * i + d for i in range(7) for d in (3, 8, 19, 24)]: R(x, 11, x + 3, 13, ink)
    a = np.array(im.resize((256, 14), Image.BOX)); a[..., 3] = np.where(a[..., 3] > 127, 255, 0); return a


GLYPHS = {c: r.split() for c, r in {"0": "0110 1001 1001 1001 0110", "1": "0010 0110 0010 0010 0111", "2": "1110 0001 0110 1000 1111", "3": "1110 0001 0110 0001 1110", "4": "1001 1001 1111 0001 0001", "5": "1111 1000 1110 0001 1110", "6": "0110 1000 1110 1001 0110", "7": "1111 0001 0010 0100 0100", "8": "0110 1001 0110 1001 0110", "9": "0110 1001 0111 0001 0110", "F": "1111 1000 1110 1000 1000", "P": "1110 1001 1110 1000 1000", "S": "0111 1000 0110 0001 1110", "Z": "1111 0001 0110 1000 1111", "X": "1001 1001 0110 1001 1001", ".": "0000 0000 0000 0000 0100", " ": "0000 0000 0000 0000 0000"}.items()}


def text(t):
    """8 x 12 dots a letter, white with a dark edge."""
    m = np.zeros((12, 8 * len(t)), bool)
    for i, c in enumerate(t):
        g = np.array([[int(v) for v in r] for r in GLYPHS[c]]).astype(bool); g = np.repeat(np.repeat(g, 2, 0), 1, 1); m[1:11, 8 * i + 2:8 * i + 6] = g
    e = ndimage.binary_dilation(m, np.ones((3, 3))); o = np.zeros(m.shape + (4,), "u1"); o[e] = 24, 16, 32, 255; o[m] = 255, 250, 230, 255; return o


def save(d):
    """Every layer in a PNG of its own: what montar.py reads."""
    im = lambda a, n: Image.fromarray(a.astype("u1")).save(f"{d}/{n}.png"); im(sky()[:76], "ceu"); im(hills(), "serra"); im(town(), "cidade"); im(yard(), "patio"); im(bed(), "trilhos"); im(platform(), "chao"); im(train(), "trem_longe")
    im(loco(), "trem1_locomotiva"); im(vagao((78, 82, 84), "minerio", 5), "trem2_minerio"); im(vagao((122, 66, 50), "fechado", 6), "trem3_fechado"); im(vagao((104, 98, 98), "tanque", 7), "trem4_tanque")
    p = np.zeros((12, 256, 4), "u1"); p[:, 12:36] = text("FPS"); p[:, 192:216] = text("Z80"); p[:, 228:236] = text("."); p[:, 244:252] = text("X"); im(p, "painel"); im(text("0123456789"), "algarismos")


if __name__ == "__main__":
    d = os.path.join(os.path.dirname(os.path.abspath(__file__)), "camadas"); os.makedirs(d, exist_ok=True); save(d); print("camadas/ refeita")
