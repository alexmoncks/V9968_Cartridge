# SPDX-License-Identifier: MIT
"""The railway yard at dusk: an original stage, drawn by this file and nothing else.
Three layers: far (sky, range of hills, town), front (wagons, water tower, trees; the
far layer shows through where alpha is 0) and floor (ballast, tracks, platform)."""
import sys
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

W, H, FW, HZ, FEET, K = 512, 212, 384, 142, 200, 4                 # front width, screen, far width, floor's first line, feet, oversampling
rng = np.random.default_rng(1957)


def noise(w, h, cx, cy):
    """Smooth noise that wraps sideways, 0..1."""
    g = rng.random((h // cy + 3, max(1, w // cx))); g = np.concatenate([g, g[:, :2]], 1); y, x = np.mgrid[0:h, 0:w]
    return ndimage.map_coordinates(g, [y / cy, (x / cx) % (g.shape[1] - 2)], order=1)


def ramp(t, stops):
    p, c = zip(*stops); return np.stack([np.interp(t, p, [k[i] for k in c]) for i in range(3)], -1)


def far():
    y, x = np.mgrid[0:H, 0:FW]; sky = ramp(y / 118, [(0, (38, 30, 84)), (.35, (112, 52, 116)), (.65, (216, 92, 92)), (.88, (250, 160, 84)), (1, (255, 214, 130))])
    c = .6 * noise(FW, H, 48, 9) + .4 * noise(FW, H, 16, 4); m = np.clip((c - .52) * 5, 0, 1) * np.clip((96 - y) / 60, 0, 1); sky += m[..., None] * (np.array([255, 150, 110]) - sky) * .55
    d = np.hypot(x - 262, (y - 92) * 1.0); sky += np.clip(1 - d / 80, 0, 1)[..., None] ** 2 * np.array([70, 60, 20]); sky[d < 15] = 255, 240, 176
    xs = np.arange(FW) * 2 * np.pi / FW
    for base, col, amp, ph in ((96, (150, 78, 112), 15, .4), (110, (104, 56, 100), 11, 2.1), (124, (62, 40, 78), 7, 4.0)):
        r = base - amp * (np.sin(2 * xs + ph) + .55 * np.sin(5 * xs + 2 * ph) + .25 * np.sin(11 * xs + ph)); k = y >= r; t = np.clip((y - r) / 40, 0, 1)[..., None]
        sh = (noise(FW, H, 12, 6) - .5)[..., None] * 16; sky = np.where(k[..., None], np.array(col) * (1 - .25 * t) + sh, sky)
    im = Image.fromarray(np.clip(sky, 0, 255).astype("u1")); dr = ImageDraw.Draw(im)
    for i in range(46):                                            # the town below the hills, with its first lights
        a = int(rng.integers(0, FW)); w, h = int(rng.integers(8, 20)), int(rng.integers(6, 17)); dr.rectangle([a, 140 - h, a + w, 160], fill=(40, 28, 58)); dr.polygon([(a - 1, 140 - h), (a + w // 2, 136 - h), (a + w + 1, 140 - h)], fill=(58, 34, 60))
        for u in range(a + 2, a + w - 2, 5):
            if rng.random() < .5: dr.rectangle([u, 143 - h, u + 1, 145 - h], fill=(255, 206, 110))
    dr.rectangle([176, 104, 184, 142], fill=(44, 28, 60)); dr.polygon([(174, 104), (180, 90), (186, 104)], fill=(70, 38, 66)); dr.line([(180, 85), (180, 91)], fill=(44, 28, 60)); dr.line([(178, 87), (182, 87)], fill=(44, 28, 60))
    return np.array(im)


def wagon(dr, x, y, w, h, col, kind):
    k = K; R = lambda a, b, c, d, f: dr.rectangle([a * k, b * k, c * k, d * k], fill=f); lo = tuple(int(v * .55) for v in col); hi = tuple(min(255, int(v * 1.3) + 14) for v in col); ink = (26, 18, 30, 255)
    R(x, y, x + w, y + h, ink); R(x + 1, y + 1, x + w - 1, y + h - 1, col + (255,)); R(x + 1, y + 1, x + w - 1, y + 3, hi + (255,)); R(x + 1, y + h - 7, x + w - 1, y + h - 1, lo + (255,))
    if kind == "box":
        for u in range(x + 6, x + w - 3, 7): R(u, y + 4, u + 1, y + h - 8, lo + (255,)); R(u + 1.25, y + 4, u + 1.75, y + h - 8, hi + (255,))
        a, b = x + w // 2 - 17, x + w // 2 + 17; R(a, y + 5, b, y + h - 4, ink); R(a + 1, y + 6, b - 1, y + h - 5, tuple(int(v * .82) for v in col) + (255,)); dr.line([(a * k, (y + 6) * k), (b * k, (y + h - 5) * k)], fill=lo + (255,), width=k * 2); dr.line([(b * k, (y + 6) * k), (a * k, (y + h - 5) * k)], fill=lo + (255,), width=k * 2)
    else:                                                          # an open wagon with its load of ore
        for u in range(x + 9, x + w - 3, 13): R(u, y + 2, u + 2, y + h - 4, lo + (255,)); R(u + 2.25, y + 2, u + 2.75, y + h - 4, hi + (255,))
        p = [(x * k + 3 * k, y * k)] + [((x + 3 + i * (w - 6) / 8) * k, (y - 5 - 5 * np.sin(i * np.pi / 8) - rng.random() * 3) * k) for i in range(9)] + [((x + w - 3) * k, y * k)]; dr.polygon(p, fill=(86, 46, 48, 255)); dr.line(p[1:-1], fill=(190, 104, 74, 255), width=k)
    R(x - 5, y + h, x + w + 5, y + h + 3, ink)
    for c in (x + 15, x + 31, x + w - 31, x + w - 15): dr.ellipse([(c - 7) * k, (y + h + 1) * k, (c + 7) * k, (y + h + 15) * k], fill=ink); dr.ellipse([(c - 5) * k, (y + h + 3) * k, (c + 5) * k, (y + h + 13) * k], fill=(96, 70, 78, 255)); dr.ellipse([(c - 2) * k, (y + h + 6) * k, (c + 2) * k, (y + h + 10) * k], fill=(206, 150, 110, 255))


def front():
    k = K; im = Image.new("RGBA", (W * k, H * k), (0, 0, 0, 0)); dr = ImageDraw.Draw(im); P = lambda *q: [(a * k, b * k) for a, b in q]; ink = (26, 18, 30, 255)
    for x, h in ((212, 88), (232, 74)):                            # two palms
        dr.line(P((x, HZ), (x + 2, HZ - h // 2), (x + 6, HZ - h)), fill=(50, 32, 48, 255), width=3 * k)
        for a in np.linspace(0, 2 * np.pi, 10)[:-1]:
            q = [(x + 6 + t * 24 * np.cos(a), HZ - h + t * 12 * np.sin(a) * .7 + 15 * t * t - 4 * t) for t in np.linspace(0, 1, 7)]; dr.line(P(*q), fill=(36, 44, 58, 255), width=3 * k); dr.line(P(*[(u, v - 1) for u, v in q]), fill=(104, 92, 72, 255), width=k)
    wagon(dr, 6, 84, 118, 46, (150, 58, 46), "box"); wagon(dr, 262, 94, 112, 36, (74, 92, 110), "ore")
    for x in (142, 178):                                           # the water tower
        dr.line(P((x, 62), (x + (-5 if x < 160 else 5), HZ + 2)), fill=ink, width=4 * k); dr.line(P((x, 62), (x + (-5 if x < 160 else 5), HZ + 2)), fill=(118, 78, 70, 255), width=2 * k)
    dr.line(P((141, 84), (182, 118)), fill=ink, width=2 * k); dr.line(P((179, 84), (138, 118)), fill=ink, width=2 * k); dr.rectangle([134 * k, 26 * k, 186 * k, 64 * k], fill=ink)
    for u in range(51): s = np.sin(np.pi * (u + 4) / 58) ** .8 * (1.15 - u / 90); dr.rectangle([(135 + u) * k, 27 * k, (136 + u) * k, 63 * k], fill=(int(168 * s), int(112 * s), int(88 * s), 255))
    for v in (34, 45, 56): dr.line(P((134, v), (186, v)), fill=(70, 42, 48, 255), width=k)
    dr.polygon(P((130, 27), (160, 12), (190, 27)), fill=ink); dr.polygon(P((133, 26), (160, 13), (172, 26)), fill=(186, 92, 66, 255)); dr.polygon(P((172, 26), (160, 13), (187, 26)), fill=(112, 52, 54, 255))
    dr.rectangle([396 * k, 74 * k, 512 * k, (HZ + 1) * k], fill=ink); dr.rectangle([398 * k, 76 * k, 512 * k, HZ * k], fill=(196, 142, 96, 255))              # the station
    dr.rectangle([398 * k, 122 * k, 512 * k, HZ * k], fill=(112, 62, 62, 255)); dr.polygon(P((386, 78), (404, 54), (512, 54), (512, 78)), fill=ink); dr.polygon(P((389, 76), (405, 56), (512, 56), (512, 76)), fill=(166, 74, 54, 255))
    for v in range(59, 76, 4): dr.line(P((404 - (v - 56) * .8, v), (512, v)), fill=(112, 46, 46, 255), width=k)
    for x in (412, 446, 480):
        dr.rectangle([x * k, 88 * k, (x + 20) * k, (HZ if x == 446 else 118) * k], fill=ink); dr.rectangle([(x + 2) * k, 90 * k, (x + 18) * k, (HZ if x == 446 else 116) * k], fill=(255, 204, 112, 255) if x != 446 else (78, 48, 52, 255)); dr.line(P((x + 10, 90), (x + 10, 116)), fill=(110, 62, 50, 255), width=k); dr.line(P((x + 2, 103), (x + 18, 103)), fill=(110, 62, 50, 255), width=k)
    dr.line(P((390, 78), (390, HZ)), fill=ink, width=3 * k); dr.line(P((244, 40), (244, HZ + 2)), fill=ink, width=3 * k); dr.line(P((244, 42), (258, 42)), fill=ink, width=2 * k); dr.polygon(P((252, 42), (264, 42), (261, 49), (255, 49)), fill=(255, 226, 150, 255))
    im = im.resize((W, H), Image.BOX); a = np.array(im); a[..., 3] = np.where(a[..., 3] > 127, 255, 0); a[H - 1:] = 0
    g = (noise(W, H, 5, 3) - .5)[..., None] * 18; a[..., :3] = np.clip(a[..., :3] + g * (a[..., 3:] > 0), 0, 255); a[HZ:, :, 3] = 0
    return a


def floor():
    """Lines HZ..H, drawn as they are with the camera in the middle."""
    n = H - HZ; o = np.zeros((n, W, 3)); g1, g2 = noise(W, n, 3, 2), noise(W, n, 24, 5)
    for i in range(n):
        s = (i + C) / (FEET - HZ + C); X = (np.arange(W) - W / 2) / s                                                                                        # world x: the same z has the same speed
        t = i / n; c = np.array([92, 60, 74]) * (1 - t) + np.array([196, 142, 110]) * t; r = (g1[i] - .5)[:, None] * (34 + 26 * t) + (g2[i] - .5)[:, None] * 26; o[i] = c + r
        if 3 <= i < 22: o[i, (X % 18) < 8] = np.array([74, 44, 50]) + (g1[i, (X % 18) < 8, None] - .5) * 20                                                 # sleepers
        if i in (6, 7, 17, 18): o[i] = (244, 186, 130) if i in (6, 17) else (52, 34, 46)                                                                    # rails, lit by the dusk
        if i >= 30:                                                                                                                                         # platform slabs
            e = (np.abs((X + 22) % 44 - 22) < .55 / s) | (i in (30, 31, 43, 59)); o[i] = np.where(e[:, None], np.array([98, 66, 78]), np.array([188, 142, 124]) * (.8 + .3 * t) + (g1[i] - .5)[:, None] * 20 + (g2[i] - .5)[:, None] * 16)
    o[29] = 255, 206, 96; o[28] = 226, 160, 70; o[27] = 40, 26, 38
    return np.clip(o, 0, 255).astype("u1")


C, VFAR, VFRONT = 87, .3, 87 / (FEET - HZ + 87)                      # the floor starts at the speed of what stands on it


def speeds():
    """How fast each floor line goes for one dot of camera: the feet's line is 1."""
    i = np.arange(H - HZ); return (i + C) / (FEET - HZ + C)


def train():
    """A train far away, 256 x 14, that goes by between the hills and the wagons."""
    im = Image.new("RGBA", (256 * K, 14 * K), (0, 0, 0, 0)); dr = ImageDraw.Draw(im); R = lambda a, b, c, d, f: dr.rectangle([a * K, b * K, c * K - 1, d * K - 1], fill=f + (255,)); ink = (30, 18, 40)
    R(2, 3, 34, 11, ink); R(3, 4, 33, 6, (190, 92, 60)); R(3, 6, 33, 10, (120, 46, 52)); R(5, 1, 14, 4, ink); R(6, 5, 11, 8, (255, 214, 120)); R(1, 7, 3, 9, (255, 240, 170))
    for i in range(7): x = 37 + 31 * i; c = ((92, 84, 112), (132, 74, 70), (70, 88, 98))[i % 3]; R(x - 3, 9, x, 10, ink); R(x, 3 + i % 2, x + 28, 11, ink); R(x + 1, 4 + i % 2, x + 27, 6, tuple(v + 40 for v in c)); R(x + 1, 6, x + 27, 10, c)
    for x in [5, 11, 24, 30] + [37 + 31 * i + d for i in range(7) for d in (3, 8, 19, 24)]: R(x, 11, x + 3, 13, ink)
    a = np.array(im.resize((256, 14), Image.BOX)); a[..., 3] = np.where(a[..., 3] > 127, 255, 0); return a


def worker():
    """A railwayman who swings his lantern: four pictures of 32 x 46."""
    o = []
    for t in (-1, -.35, .35, 1):
        im = Image.new("RGBA", (32 * K, 46 * K), (0, 0, 0, 0)); dr = ImageDraw.Draw(im); ink = (28, 18, 32, 255); L = lambda p, f, w: dr.line([(a * K, b * K) for a, b in p], fill=f, width=int(w * K), joint="curve"); E = lambda x, y, r, f: dr.ellipse([(x - r) * K, (y - r) * K, (x + r) * K, (y + r) * K], fill=f)
        L([(12, 28), (11, 43)], ink, 6); L([(17, 28), (18, 43)], ink, 6); L([(12, 28), (11, 42)], (58, 62, 96, 255), 4); L([(17, 28), (18, 42)], (74, 80, 118, 255), 4); L([(8, 44), (13, 44)], ink, 3); L([(16, 44), (21, 44)], ink, 3)
        dr.rounded_rectangle([8 * K, 13 * K, 21 * K, 31 * K], 3 * K, fill=ink); dr.rounded_rectangle([9 * K, 14 * K, 20 * K, 30 * K], 3 * K, fill=(214, 116, 48, 255)); L([(9, 21), (20, 21)], (250, 226, 130, 255), 2); L([(9, 16), (6, 26)], ink, 5); L([(9, 16), (6, 25)], (188, 96, 44, 255), 3)
        E(14.5, 8, 5.4, ink); E(14.5, 8, 4.4, (150, 96, 70, 255)); dr.rectangle([9 * K, 3 * K, 20 * K, 6 * K], fill=ink); dr.rectangle([10 * K, 2 * K, 19 * K, 5 * K], fill=(66, 72, 108, 255)); L([(17, 6), (22, 6)], ink, 1.5)
        x, y = 24.5 + 1.2 * t, 24 - 7 * t; L([(19, 16), (x, y)], ink, 5); L([(19, 16), (x, y)], (232, 136, 60, 255), 3); E(x, y, 1.6, (150, 96, 70, 255)); lx = x + 2 * t; L([(x, y), (lx, y + 4)], ink, 1); E(lx, y + 7, 3.6, ink); E(lx, y + 7, 2.6, (255, 232, 140, 255)); a = np.array(im.resize((32, 46), Image.BOX)); a[..., 3] = np.where(a[..., 3] > 127, 255, 0); o.append(a)
    return o


GLYPHS = {c: r.split() for c, r in {"0": "0110 1001 1001 1001 0110", "1": "0010 0110 0010 0010 0111", "2": "1110 0001 0110 1000 1111", "3": "1110 0001 0110 0001 1110", "4": "1001 1001 1111 0001 0001", "5": "1111 1000 1110 0001 1110", "6": "0110 1000 1110 1001 0110", "7": "1111 0001 0010 0100 0100", "8": "0110 1001 0110 1001 0110", "9": "0110 1001 0111 0001 0110", "F": "1111 1000 1110 1000 1000", "P": "1110 1001 1110 1000 1000", "S": "0111 1000 0110 0001 1110", "Z": "1111 0001 0110 1000 1111", "X": "1001 1001 0110 1001 1001", ".": "0000 0000 0000 0000 0100", " ": "0000 0000 0000 0000 0000"}.items()}


def text(t):
    """8 x 12 dots a letter, white with a dark edge."""
    m = np.zeros((12, 8 * len(t)), bool)
    for i, c in enumerate(t):
        g = np.array([[int(v) for v in r] for r in GLYPHS[c]]).astype(bool); g = np.repeat(np.repeat(g, 2, 0), 1, 1); m[1:11, 8 * i + 2:8 * i + 6] = g
    e = ndimage.binary_dilation(m, np.ones((3, 3))); o = np.zeros(m.shape + (4,), "u1"); o[e] = 24, 16, 32, 255; o[m] = 255, 250, 230, 255; return o


def save(d):
    """Every layer in a PNG of its own: what montar.py reads."""
    im = lambda a, n: Image.fromarray(a.astype("u1")).save(f"{d}/{n}.png"); im(far()[:HZ], "fundo"); im(front()[:HZ], "frente"); im(floor(), "chao"); im(train(), "trem"); im(np.concatenate(worker(), 1), "ferroviario")
    p = np.zeros((12, 256, 4), "u1"); p[:, 12:36] = text("FPS"); p[:, 192:216] = text("Z80"); p[:, 228:236] = text("."); p[:, 244:252] = text("X"); im(p, "painel"); im(text("0123456789"), "algarismos")


if __name__ == "__main__":
    import os
    d = os.path.join(os.path.dirname(os.path.abspath(__file__)), "camadas"); os.makedirs(d, exist_ok=True); save(d); print("camadas/ refeita")
