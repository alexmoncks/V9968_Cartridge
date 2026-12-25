# SPDX-License-Identifier: MIT
"""The stages of [arenas] in the .cfg: a flat picture, animated or not. Each one is
data that loads when it is chosen: pages of VRAM, 160 colours, offsets of its strips, and
the pieces that move, in every state."""
import numpy as np
from PIL import Image
from scipy import ndimage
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


def dark(b):
    """A stage's bank, with its colours in the dark of a Super's opening at BE00h."""
    assert len(b) <= 0x3E00, "arena com quadros demais"; p = np.frombuffer(b[0x20:0x200], "u1").reshape(160, 3); q = p.copy(); q[:NC] = np.round(p[:NC] * .42); return b.ljust(0x3E00, b"\0") + q.tobytes() + bytes(0x20)


def pieces(P, w):
    """What moves -> boxes (x, y, w, h) that hold all of it, not across the column 256."""
    m = np.stack([np.abs(p - P[0]).max(-1) > 2 for p in P]).any(0); B = []
    for x0, x1 in ((0, min(256, w)), (256, w)):
        if x1 <= x0: continue
        l, n = ndimage.label(ndimage.binary_dilation(m[:, x0:x1], np.ones((5, 5))))
        for s in ndimage.find_objects(l):
            q = m[s[0], x0 + s[1].start:x0 + s[1].stop]; yy, xx = np.nonzero(q)
            if len(yy): B.append((x0 + s[1].start + int(xx.min()), s[0].start + int(yy.min()), int(np.ptp(xx)) + 1, int(np.ptp(yy)) + 1))
    out = []                                                       # boxes inside others go; the tall ones in slices, each only as wide as it needs
    for b in sorted(set(B), key=lambda b: -b[2] * b[3]):
        if any(b[0] >= c[0] and b[1] >= c[1] and b[0] + b[2] <= c[0] + c[2] and b[1] + b[3] <= c[1] + c[3] for c in out): continue
        out.append(b)
    return out


def flat(path, title, opt):
    """opt: topo (lines cut at the top) chao (the floor's first line) vel quadros (0,2,.. or a step: /2) tempo (blanks each)."""
    F, rate = cenario.load(path); top = int(opt.get("topo", 0)); q = opt.get("quadros", "/1"); F = F[slice(None, None, int(q[1:])) if q[0] == "/" else [int(i) for i in q.split(",")], top:top + 224]; h, w0 = F.shape[1:3]; w = min(511, round(w0 * SX)); rs = lambda f: np.array(Image.fromarray(f).resize((w, H), Image.BOX), float); P = [rs(f) for f in F]
    move = [np.abs(p - P[0]).max(-1) > 2 for p in P]; allp = np.concatenate([P[0].reshape(-1, 3)] + [p[m] for p, m in zip(P, move)]).round().astype("u1"); cols = conv.kmeans(allp, NC); ix = [(96 + conv.near(p.reshape(-1, 3), cols).reshape(H, w)).astype("u1") for p in P]
    ix = [np.where(m, i, ix[0]) for i, m in zip(ix, move)]; a = np.zeros((256, 512), "u1"); a[:H, :w] = ix[0]; a[:H, w:] = ix[0][:, -1:]; pages = [(4 * x + j, a[64 * j:64 * j + 64, 256 * x:256 * x + 256].tobytes()) for x in (0, 1) for j in range(4)]; ani = b""
    if len(P) > 1:                                                 # the second picture (the VDP copies it), then the sheet with every state of every piece
        pages += [(8 + p, None) for p in range(8)]; L = np.zeros((1024, 256), "u1"); B = pieces(P, w); seen = {}; job = sorted({(b, i[b[1]:b[1] + b[3], b[0]:b[0] + b[2]].tobytes()) for i in ix for b in B}, key=lambda t: (-t[0][3], t)); y = x = sh = 0
        for b, d in job:
            if d in seen: continue
            if x + b[2] > 256: y += sh; x = sh = 0
            assert y + b[3] <= 1024, f"{title}: animação grande demais"; L[y:y + b[3], x:x + b[2]] = np.frombuffer(d, "u1").reshape(b[3], b[2]); seen[d] = x, y; x += b[2]; sh = max(sh, b[3])
        used = -(-(y + sh) // 64); pages += [(16 + p, L[64 * p:64 * p + 64].tobytes()) for p in range(used)]; body = b""; ptr = b""
        for i in ix:
            ptr += (0x9200 + 2 * len(ix) + len(body)).to_bytes(2, "little"); body += bytes([len(B)])
            for b in B: sx, sy = seen[i[b[1]:b[1] + b[3], b[0]:b[0] + b[2]].tobytes()]; body += bytes([sx, sy & 255, sy >> 8, b[0] & 255, b[1], b[0] >> 8, b[2] & 255, b[3]])
        assert len(B) <= 16, f"{title}: {len(B)} pedaços"; ani = ptr + body; assert len(ani) <= 0x2C00
    yc = round(int(opt["chao"]) * SY); ys, sp = strips(yc, float(opt.get("vel", .85)))
    return dict(title=title, full=P[0], idx=ix, cols=cols, pages=pages, ys=ys, sp=[0, sp[0]] + sp, w=w, nf=len(ix), bank=bank(1, yc, len(ys), w, len(ix), int(opt.get("tempo", rate)), cols, [0, sp[0]] + sp).ljust(0x1200, b"\0") + ani)


def read(cfg, base):
    o = []
    for name, v in cfg.items():
        f, t, *r = [x.strip() for x in v.split(";")]; o.append(flat(f"{base}/{f}", t, dict(x.split() for x in r)) | dict(name=name))
    return o
