# SPDX-License-Identifier: MIT
"""The stages of [arenas] in the .cfg: a flat picture, up to 4 pictures of animation. Each one is
data that loads when it is chosen: pages of VRAM, 160 colours, offsets of its strips."""
import numpy as np
from PIL import Image
import cenario, conv
W, H, SX, SY, FEET, STRIP, MAXSTRIPS = 256, 212, 256 / 384, 212 / 224, 200, 6, 14
NC = 148                                                           # colours of a stage; 12 more, the same for all, draw the Super's background
RAMP = np.array([6, 14, 40]) + np.linspace(0, 1, 12)[:, None] * np.array([110, 200, 215])


def pal(cols): p = np.zeros((160, 3)); p[:len(cols)] = cols; p[NC:] = RAMP; return conv.q5(p).astype("u1")


def table(cam, sp):
    """R#26/27 offsets: 16 bytes for each camera, a layer or strip each."""
    mid = cam / 2; t = np.zeros((256, 16), "u1")
    for c in range(cam + 1):
        for k, s in enumerate(sp): t[c, k] = int(np.floor(mid + (c - mid) * s + .5))
    return t.tobytes()


def strips(yc, base, pe=FEET): ys = list(range(yc, H, STRIP)); assert len(ys) <= MAXSTRIPS, "chão alto demais"; return ys, [base + (1 - base) * min(1, max(0, (y - yc) / max(1, pe - 12 - yc))) for y in ys]


def head(kind, yc, ns, w, nf, rate):
    cam = min(255, w - W); mid = w // 2; return bytes([kind, yc, ns, cam, nf, rate]) + (mid - 64).to_bytes(2, "little") + (mid + 64).to_bytes(2, "little")


def bank(kind, yc, ns, w, nf, rate, cols, sp): return (head(kind, yc, ns, w, nf, rate).ljust(32, b"\0") + pal(cols).tobytes()).ljust(0x200, b"\0") + table(min(255, w - W), sp)


def flat(path, title, opt):
    """opt: topo (lines cut at the top) chao (the floor's first line) vel quadros (0,2,..) tempo (blanks each)."""
    F, rate = cenario.load(path); top = int(opt.get("topo", 0)); F = F[[int(i) for i in opt.get("quadros", "0").split(",")], top:top + 224]; h, w0 = F.shape[1:3]; w = min(511, round(w0 * SX)); rs = lambda f: np.array(Image.fromarray(f).resize((w, H), Image.BOX), float); P = [rs(f) for f in F]
    move = [np.abs(p - P[0]).max(-1) > 2 for p in P]; allp = np.concatenate([P[0].reshape(-1, 3)] + [p[m] for p, m in zip(P, move)]).round().astype("u1"); cols = conv.kmeans(allp, NC); ix = [(96 + conv.near(p.reshape(-1, 3), cols).reshape(H, w)).astype("u1") for p in P]
    ix = [np.where(m, i, ix[0]) for i, m in zip(ix, move)]; pages = []
    for k, i in enumerate(ix):                                     # 64 x 256 dots a page: left half, right half
        a = np.zeros((256, 512), "u1"); a[:H, :w] = i; a[:H, w:] = i[:, -1:]
        for x in (0, 1):
            for j in range(4): pages.append((8 * k + 4 * x + j, a[64 * j:64 * j + 64, 256 * x:256 * x + 256].tobytes()))
    base = {p: d for p, d in pages[:8]}; pages = [(p, None if p >= 8 and d == base[p % 8] else d) for p, d in pages]; yc = round(int(opt["chao"]) * SY); ys, sp = strips(yc, float(opt.get("vel", .85)))
    return dict(title=title, full=P[0], idx=ix, cols=cols, pages=pages, ys=ys, sp=[0, sp[0]] + sp, w=w, nf=len(ix), bank=bank(1, yc, len(ys), w, len(ix), int(opt.get("tempo", rate)), cols, [0, sp[0]] + sp))


def read(cfg, base):
    o = []
    for name, v in cfg.items():
        f, t, *r = [x.strip() for x in v.split(";")]; o.append(flat(f"{base}/{f}", t, dict(x.split() for x in r)) | dict(name=name))
    return o
