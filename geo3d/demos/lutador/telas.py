# SPDX-License-Identifier: MIT
"""The pictures of the menus, 256 x 212: title, choice of fighters, choice of stage. All drawn
here from the fighters' poses and the stage; an image named in [telas] of the .cfg takes
the place of the first one, or the background of the others."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
W, H, K = 256, 212, 4                                                # drawn 4 times larger, then reduced
BOX = tuple((34 + 48 * i, 30, 44, 44) for i in range(4))                       # the portraits: x, y, w, h (also in luta.asm)
THUMB = tuple((8 + 62 * (i % 4), 50 + 72 * (i // 4), 54, 46) for i in range(8))      # the stages
LIGHT = ((1, 1, 1, 0, 0, 0), (1.12, .74, .56, 24, 2, 8), (.34, .42, .74, 0, 2, 14))   # each stage's light: gains, offsets


def light(a, i):
    l = np.array(LIGHT[i], float); return np.clip(a * l[:3] + l[3:], 0, 255)


def _text(im, xy, t, size, fill, edge=(0, 0, 0), w=2, anchor="mm"):
    ImageDraw.Draw(im).text((xy[0] * K, xy[1] * K), t, font=ImageFont.load_default(size * K), fill=fill, stroke_width=w * K, stroke_fill=edge, anchor=anchor)


def _logo(im, xy, t, size, a, b):
    """Letters in a vertical gradient a -> b with a double edge."""
    f = ImageFont.load_default(size * K); m = Image.new("L", im.size); ImageDraw.Draw(m).text((xy[0] * K, xy[1] * K), t, font=f, fill=255, anchor="mm", stroke_width=K); o = Image.new("L", im.size); ImageDraw.Draw(o).text((xy[0] * K, xy[1] * K), t, font=f, fill=255, anchor="mm", stroke_width=4 * K); y0, y1 = m.getbbox()[1::2]
    g = np.clip((np.arange(im.size[1]) - y0) / (y1 - y0), 0, 1)[:, None, None]; g = np.array(a) * (1 - g) + np.array(b) * g; im.paste((0, 0, 0), (0, 0), o); im.paste(Image.fromarray(np.broadcast_to(g, (*im.size[::-1], 3)).astype("u1")), (0, 0), m)


def _pose(im, cell, x, foot, h, flip=False, tint=None):
    """A pose of the sheet, h lines high, its middle at x."""
    c, m = cell[:2]; a = np.dstack([c, m * 255]).astype("u1"); p = Image.fromarray(a, "RGBA"); w = round(p.width * h / p.height * 224 / 212 * 256 / 384); p = p.resize((w * K, h * K), Image.LANCZOS)
    if flip: p = p.transpose(Image.FLIP_LEFT_RIGHT)
    if tint is not None: q = np.array(p); q[..., :3] = np.clip(q[..., :3] * np.array(tint), 0, 255); p = Image.fromarray(q)
    im.paste(p, (round(x * K - p.width / 2), (foot - h) * K), p)


def _back(path, top, bottom):
    if path and os.path.exists(path): return Image.open(path).convert("RGB").resize((W * K, H * K), Image.LANCZOS)
    y = np.linspace(0, 1, H * K)[:, None, None]; x = np.linspace(-1, 1, W * K)[None, :, None]; a = np.array(top) * (1 - y) + np.array(bottom) * y; return Image.fromarray(np.clip(a * (1.15 - .45 * x * x), 0, 255).astype("u1"))


def _out(im): return np.array(im.resize((W, H), Image.BOX), float)


def title(sheets, full, path, face=(151, 35)):
    if path and os.path.exists(path): return np.array(Image.open(path).convert("RGB").resize((W, H), Image.LANCZOS), float)
    a = light(full[:, (full.shape[1] - W) // 2:][:, :W], 1) * .55; im = Image.fromarray(a.astype("u1")).resize((W * K, H * K), Image.BICUBIC).filter(ImageFilter.GaussianBlur(2 * K))
    _pose(im, sheets["ryu"][face[0]], 58, 224, 168, flip=True); _pose(im, sheets["ken"][face[1]], 198, 224, 168, flip=True)
    y = np.clip((np.arange(H * K) / K - 118) / 40, 0, 1)[:, None, None] * .8; im = Image.fromarray((np.array(im) * (1 - y)).astype("u1"))
    _logo(im, (74, 138), "RYU", 50, (255, 255, 255), (70, 150, 255)); _logo(im, (184, 138), "KEN", 50, (255, 240, 90), (240, 40, 10)); _logo(im, (129, 142), "x", 34, (255, 255, 255), (190, 190, 190))
    _text(im, (128, 201), "MSX  V9968  OPL4      projeto pessoal", 9, (170, 180, 200), w=1); return _out(im)


def fighters(sheets, path, face=(9, 9, 0, 0)):
    im = _back(path, (12, 18, 52), (52, 22, 60)); d = ImageDraw.Draw(im)
    if not (path and os.path.exists(path)):
        for i in range(-14, 15): d.line([(128 * K, 150 * K), ((128 + i * 30) * K, H * K)], fill=(96, 60, 120), width=K)
        for i in range(8): v = 150 + i * i * 1.1 + i; d.line([(0, v * K), (W * K, v * K)], fill=(96, 60, 120), width=K)
    _text(im, (128, 14), "ESCOLHA O LUTADOR", 15, (255, 224, 32))
    for (x, y, w, h), who, i, c in zip(BOX, sheets, face, ((30, 70, 130), (130, 50, 20), (30, 90, 50), (90, 40, 110))):
        c_, m = sheets[who][i][:2]; r = np.nonzero(m.any(1))[0][0]; q = m[r:r + 34]; col = np.nonzero(q[:26].any(0))[0]; mid = (col[0] + col[-1]) // 2; s = 40; p = np.zeros((s, s, 4), "u1"); x0 = max(0, mid - s // 2); cut = np.dstack([c_, m * 255])[max(0, r - 3):][:s, x0:x0 + s]; p[:cut.shape[0], :cut.shape[1]] = cut; p = Image.fromarray(p, "RGBA").resize((w * K, h * K), Image.LANCZOS)
        b = Image.new("RGB", (w * K, h * K), c); b.paste(p, (0, 0), p); im.paste(b, (x * K, y * K)); d.rectangle([x * K, y * K, (x + w) * K - 1, (y + h) * K - 1], outline=(200, 200, 220), width=K)
    return _out(im)


def stages(L, path):
    """L: the name and the whole picture of each stage."""
    im = _back(path, (10, 30, 46), (30, 12, 44)); d = ImageDraw.Draw(im); _text(im, (128, 22), "ESCOLHA A ARENA", 15, (255, 224, 32))
    for (x, y, w, h), (t, full) in zip(THUMB, L):
        shot = full[:, (full.shape[1] - W) // 2:][:, :W]; im.paste(Image.fromarray(shot.clip(0, 255).astype("u1")).resize((w * K, h * K), Image.LANCZOS), (x * K, y * K)); d.rectangle([x * K, y * K, (x + w) * K - 1, (y + h) * K - 1], outline=(200, 200, 220), width=K); _text(im, (x + w / 2, y + h + 9), t, 9, (255, 255, 255))
    return _out(im)


def other(cols, who):
    """The second fighter's clothes when both are the same: Ryu's white goes blue, Ken's red goes green."""
    c = cols.astype(float); r, g, b = c.T; o = c.copy()
    if who == "ryu": k = (c.max(1) - c.min(1) < 62) & (c.max(1) > 60); o[k] = c[k] * [.42, .52, .92]
    elif who == "charlie": k = (g > r * 1.25) & (g > b); y_ = (r > 150) & (b < .55 * r) & (g > .55 * r); o[k] = np.stack([g[k] * .75, g[k] * .5, g[k] * .28], 1); o[y_] = c[y_] * [.45, .75, 1] + [0, 0, 60]
    elif who == "chunli": k = (b > r * 1.3) & (b > 60); o[k] = np.stack([b[k] * .85, g[k] * .35, b[k] * .3], 1)
    else: k = (r > 90) & (g < .5 * r) & (b < .5 * r); o[k] = np.stack([g[k] * .5, r[k] * .66, r[k] * .42], 1)
    return np.clip(o, 0, 255)
