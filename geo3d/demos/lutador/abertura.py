# SPDX-License-Identifier: MIT
"""abertura.py : takes the opening named in [abertura] of the .cfg (a video that stays on your
machine) apart: scrolling pictures, figures, palette states. Nothing of it is played as video;
luta.py turns the result into bitmaps, sprites and a table of positions, 60 a second."""
import subprocess
import numpy as np
from PIL import Image
from scipy import ndimage as nd
import conv
W, H, SX, SY = 256, 212, 2 / 3, 212 / 224


def frames(path, n=1110):
    return np.frombuffer(subprocess.check_output(["ffmpeg", "-v", "error", "-i", path, "-frames:v", str(n), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]), "u1").reshape(-1, 224, 384, 3)


def largest(m, n=1, mn=60):
    l, k = nd.label(m, np.ones((3, 3))); s = nd.sum(m, l, range(1, k + 1)); return np.isin(l, [i + 1 for i in np.argsort(-s)[:n] if s[i] > mn])


def resize(v, w, h): return np.array(Image.fromarray(np.asarray(v, "f4")).resize((w, h), Image.BOX))


def shrink(c, m, sx=SX, thr=.5):
    """Source colours and mask -> smaller colours, mask."""
    h, w = m.shape; w2, h2 = max(1, round(w * sx)), max(1, round(h * SY)); a = resize(m, w2, h2); return np.clip(np.stack([resize(c[..., k] * m, w2, h2) for k in range(3)], -1) / np.maximum(a, 1e-3)[..., None], 0, 255), a >= thr


def small(c, sx=SX): h, w = c.shape[:2]; return np.stack([resize(c[..., k], round(w * sx), round(h * SY)) for k in range(3)], -1)


class Cut:
    """The figures' masks and tracks (source dots; i = frame)."""
    def __init__(s, a): s.a = a
    def f(s, i): return s.a[i].astype(int)
    pK = staticmethod(lambda i: 4 * (501 - i) + 90); pR = staticmethod(lambda i: 125 + 4 * (674 - i)); pT = staticmethod(lambda i: 145 + 2.5 * (913 - i)); pU = staticmethod(lambda i: 4 + 2.5 * (i - 831))
    def ken(s, i):
        f = s.f(i); m = (f[..., 0] >= f[..., 2] - 6) & (f.sum(-1) > 40); m[:, :max(0, round(s.pK(i)) - 4)] = False; return largest(m, 4, 200)
    def ryu(s, i):
        f = s.f(i); r, g, b = f[..., 0], f[..., 1], f[..., 2]; t = f.sum(-1); y = np.arange(224)[:, None]
        m = ((r > b + 12) & (t > 70)) | ((b - r < 34) & (b - g < 34) & (t > 105)) | ((r > 62) & (g > 62) & (b - r < 74) & (y > 80)) | ((y > 92) & (b < 74) & (r > 9) & (g > 9) & (b - r < 48)); m[:, round(s.pR(i)) + 6:] = False; m = largest(m, 5, 120); q = nd.binary_closing(m, iterations=2) & ~((b > 70) & (r < 12) & (g < 14)); return largest(m | q, 3, 200)
    def band(s, i, top):
        f = s.f(i); m = ~((f[..., 2] > 150) & (f[..., 2] > f[..., 0] + 45)); m[95:129] = False; m[slice(95, None) if top else slice(0, 129)] = False; return nd.binary_fill_holes(largest(m, 3, 150))


def against(a, i, pan, ys, lim, keep, reach):
    """What differs from a background that repeats (its place is found), joined to what is surely the figure."""
    f = a[i][ys].astype(float); P = np.concatenate([pan, pan, pan], 1); D = [np.abs(f - P[:, o:o + 384]).sum(-1) for o in range(256)]; d = D[int(np.argmin([np.median(np.minimum(v, 90)) + np.minimum(v, 90).mean() for v in D]))]
    m = np.zeros((224, 384), bool); m[ys] = d > lim; m |= keep; l, k = nd.label(m, np.ones((3, 3))); near = np.unique(l[nd.binary_dilation(keep, iterations=reach)]); s = nd.sum(m, l, range(1, k + 1)); return keep | np.isin(l, [n for n in near if n and s[n - 1] >= 12])


def pose(a, i, m, p, x0, x1, y0, y1):
    """The figure of frame i in the box x0..x1 (from its track p) -> small colours, mask."""
    s = int(round(p)); c = np.zeros((y1 - y0, x1 - x0, 3)); k = np.zeros(c.shape[:2], bool); l, r = max(0, s + x0), min(384, s + x1); c[:, l - s - x0:r - s - x0] = a[i][y0:y1, l:r]; k[:, l - s - x0:r - s - x0] = m[y0:y1, l:r]; return shrink(c, k)


def panorama(a, I, speed, ys, width, hide, i0, wrap=None, near=False):
    """Frames laid side by side by their scroll; the median, or the nearest frame, where a figure does not hide it."""
    n = ys.stop - ys.start; S = [[] for _ in range(width)]
    for i in I:
        o = speed * (i - i0); m = nd.binary_dilation(hide(i), iterations=3)[ys]; f = a[i][ys]
        for x in range(384):
            u = int(round(x - o)); u = u % wrap if wrap else u
            if 0 <= u < width: S[u].append((x, i, f[:, x], m[:, x]))
    out = np.zeros((n, width, 3)); bad = np.zeros((n, width), bool)
    for u, L in enumerate(S):
        if not L: bad[:, u] = True; continue
        c = np.array([l[2] for l in L], float); k = np.array([l[3] for l in L])
        if near: j = np.argmin(k * 1000 + np.abs(np.array([l[0] for l in L]) - 192)[:, None], 0); out[:, u] = c[j, np.arange(n)]; bad[:, u] = k[j, np.arange(n)]
        else: c[k] = np.nan; q = np.nanmedian(c, 0) if (~k).any() else np.zeros((n, 3)); bad[:, u] = np.isnan(q[:, 0]) | k.all(0); out[:, u] = np.nan_to_num(q)
    if bad.any(): j = nd.distance_transform_edt(bad, return_distances=False, return_indices=True); out = out[j[0], j[1]]
    return out, bad.mean()


def states(L, k):
    """One picture whose colours change: the frames L -> indexes, and a palette for each."""
    v = np.concatenate([f.reshape(-1, 3) for f in L], 1).astype("f4"); u, inv = np.unique((v / 6).round().astype("i2"), axis=0, return_inverse=True); inv = inv.ravel(); n = np.bincount(inv); c = np.stack([np.bincount(inv, v[:, d]) / n for d in range(v.shape[1])], 1); r = np.random.default_rng(1)
    w = n ** .6; q = c[[int(w.argmax())]]; d = ((c - q) ** 2).sum(1)
    while len(q) < min(k, len(c)): j = int((d * w).argmax()); q = np.vstack([q, c[j]]); d = np.minimum(d, ((c - c[j]) ** 2).sum(1))
    for _ in range(10):
        e = np.concatenate([((c[s:s + 4000, None] - q[None]) ** 2).sum(-1).argmin(1) for s in range(0, len(c), 4000)]); z = np.bincount(e, w, len(q)); nz = z > 0
        for dd in range(q.shape[1]): q[nz, dd] = np.bincount(e, w * c[:, dd], len(q))[nz] / z[nz]
    e = np.concatenate([((c[s:s + 4000, None] - q[None]) ** 2).sum(-1).argmin(1) for s in range(0, len(c), 4000)]); return e[inv].reshape(L[0].shape[:2]).astype("u1"), [q[:, 3 * i:3 * i + 3] for i in range(len(L))]


# ---------------------------------------------------------------- the opening, scene by scene
ALPHA = {1053: (-208, 97), 1054: (-153, 77), 1055: (-112, 56), 1056: (-74, 37), 1057: (-40, 20), 1058: (-9, 5), 1059: (18, -9), 1060: (41, -20), 1061: (61, -30), 1062: (78, -39), 1063: (91, -45), 1064: (101, -50), 1065: (107, -53), 1066: (110, -55), 1067: (109, -54), 1068: (104, -52), 1069: (96, -48), 1070: (85, -42), 1071: (70, -35), 1072: (52, -26), 1073: (24, -15), 1074: (5, -2), 1075: (0, 0)}   # where the plate is, from its last place (measured); the other logo mirrors it
KEN16 = (470, [0, -2, -5, -6, -11, -12, -14, -12, -8, -5, -3, -2, 0, 1, 1, 1]); RYU16 = (660, [0, -3, -4, -9, -10, -12, -10, -6, -3, -1, 0, 2, 3, 3, 3, 2])   # the swing: a frame, and the heights from there on
UTIL, WHITE, BLACK = 0, 1, 2                                         # palette set 0: plain colours for bars and veils


class Opening:
    """pieces: small pictures of 15 colours; pal: palettes of 256; planes: bitmaps; scenes: lists of steps, one a blank:
    dict(plane, scroll=[(line, x)...], vy, pal, draw=[(piece, x, y, set, mirrored, veil)])"""
    def __init__(s, path): s.a = frames(path); s.c = Cut(s.a); s.pieces = []; s.org = []; s.sets = {}; s.pal = []; s.planes = {}; s.scenes = []; s.make()

    def group(s, name, L):
        """Poses (colours, mask) that share 15 colours -> their numbers and the colours."""
        cols = conv.kmeans(np.concatenate([c[m] for c, m in L]).round().astype("u1"), 15); ids = []
        for c, m in L:
            yy, xx = np.nonzero(m); y0, x0 = yy.min(), xx.min(); c, m = c[y0:yy.max() + 1, x0:xx.max() + 1], m[y0:yy.max() + 1, x0:xx.max() + 1]
            ids.append(len(s.pieces)); s.pieces.append((name, np.where(m, 1 + conv.near(c.reshape(-1, 3), cols).reshape(m.shape), 0).astype("u1"))); s.org.append((int(x0), int(y0)))
        s.sets[name] = cols; return ids

    def bitmap(s, img, cols, base): return (base + conv.near(img.reshape(-1, 3), cols).reshape(img.shape[:2])).astype("u1")

    def small(s, i, box, mask, thr=.5):
        x0, x1, y0, y1 = box; return shrink(s.a[i][y0:y1, x0:x1].astype(float), mask(i)[y0:y1, x0:x1], SX, thr)

    def make(s):
        a, c = s.a, s.c; X = lambda v: v * SX; Y = lambda v: v * SY; w5 = np.full(3, 255.); util = np.array([[0, 0, 0], [255, 255, 255], [0, 0, 0]] + [[0, 0, 0]] * 13, float)
        def warm(i): f = c.f(i); m = (f[..., 0] >= f[..., 2] - 6) & (f.sum(-1) > 40); return m | nd.binary_dilation((f[..., 0] > 105) & (f[..., 1] > 105), iterations=5)
        def person(i): f = c.f(i); r, g, b = f[..., 0], f[..., 1], f[..., 2]; return largest(((r > b + 12) & (r > 60)) | ((r > 34) & (g > 38) & (b - r < 95)), 6, 10)
        # ---- the night and the speed lines: 256 dots that repeat, not reduced across
        n, _ = panorama(a, range(459, 495), 6, slice(32, 166), 256, warm, 501, wrap=256); sky = n; n = small(n, 1); f1, _ = panorama(a, range(808, 866), -32, slice(0, 95), 256, lambda i: c.band(i, 1), 808, wrap=256); f2, _ = panorama(a, range(808, 866), 32, slice(129, 224), 256, lambda i: c.band(i, 0), 808, wrap=256)
        def join(u, v, n=16): k = np.linspace(0, 1, n)[None, :, None]; return np.concatenate([u[:, :-n], u[:, -n:] * (1 - k) + v[:, :n] * k, v[:, n:]], 1)
        old = {}                                                     # sharper masks, against those backgrounds: thin ribbons too
        def finer(f, pan, ys, lim, reach):
            def g(i, *t):
                q = (f, i, t)
                if q not in old: keep = f(i, *t); old[q] = nd.binary_fill_holes(against(a, i, pan(t), ys(t), lim, keep, reach)) if pan(t) is not None else keep
                return old[q]
            return g
        band = finer(c.band, lambda t: f1 if t[0] else f2, lambda t: slice(0, 95) if t[0] else slice(129, 224), 90, 5); ryu_ = finer(c.ryu, lambda t: sky, lambda t: slice(32, 166), 84, 4); ken_ = finer(c.ken, lambda t: sky, lambda t: slice(32, 166), 84, 3)
        def ryu_c(i): m = ryu_(i).copy(); m[:, round(c.pR(i)) + 6:] = False; return m
        def ken_c(i): m = ken_(i).copy(); m[:, :max(0, round(c.pK(i)) - 4)] = False; return m
        # ---- figures
        # the big ones swing 15 dots in 16 frames, and everything on them repeats with it: a pose is one side from a
        # frame where it is clear, and the other from the same moment a cycle or two away
        def two(i, k, mask, p, x0, x1, cut):
            q, l = pose(a, i, mask(i), p(i), x0, x1, 32, 192), pose(a, k, mask(k), p(k), x0, x1, 32, 192); q[0][:, :cut] = l[0][:, :cut]; q[1][:, :cut] = l[1][:, :cut]; return tuple(np.concatenate([v] + [v[-1:]] * 6) for v in q)      # (6 lines more, for the moves between poses)
        K = s.group("ken", [two(i, i - 16 if i < 498 else i - 32, ken_c, c.pK, -2, 222, 52) for i in range(486, 502, 2)]); R = s.group("ryu", [two(i, i - 16, ryu_c, c.pR, -232, 8, 100) for i in range(648, 664, 2)])
        r_ = s.group("ryuzinho", [s.small(i, (int(63 + 3 * (i - 466)) - 8, int(63 + 3 * (i - 466)) + 72, 112, 192), person, .32) for i in range(460, 476, 2)]); k_ = s.group("kenzinho", [s.small(i, (int(270.5 + 3 * (i - 660)) - 30, int(270.5 + 3 * (i - 660)) + 50, 112, 192), person, .4) for i in range(655, 671, 2)])
        moon = s.group("lua", [s.small(490, (58, 100, 70, 96), lambda i: (c.f(i)[..., 0] > 105) & (c.f(i)[..., 1] > 105))])
        T = s.group("ryu2", [pose(a, i, band(i, 1), c.pT(i), -186, 54, 0, 95) for i in range(844, 868, 4)]); U = s.group("ken2", [pose(a, i, band(i, 0), c.pU(i), -20, 172, 129, 224) for i in range(843, 864, 3)])
        T2 = s.group("carga1", [pose(a, i, band(i, 1), c.pT(i), -132, 30, 0, 95) for i in (888, 889, 890, 891)]); U2 = s.group("carga2", [pose(a, i, band(i, 0), c.pU(i), -30, 162, 129, 224) for i in (888, 889, 890, 891)])
        beam = lambda i: s.c.f(i).min(-1) > 176
        def fire(i, top):
            m = band(i, top); m2 = m & ~beam(i); m2[:, (232 if top else None):(None if top else 152)] = False; b_ = (0, 232, 0, 95) if top else (152, 384, 129, 224); return s.small(i, b_, lambda i: largest(m2, 6, 60))
        F1 = s.group("fogo1", [fire(918, 1)]); F2 = s.group("fogo2", [fire(918, 0)])
        def ray(i): m = beam(i); m[95:] = False; m[:, :200] = False; m[:14] = False; m[84:] = False; return nd.binary_fill_holes(largest(m, 2, 200))
        ball = s.group("raio", [s.small(918, (206, 286, 16, 80), ray), s.small(920, (206, 366, 16, 80), ray)]); cap = s.group("capcom", [s.small(400, (118, 262, 102, 132), lambda i: s.a[i].max(-1) > 40)])
        sea = small(join(a[671][166:192, 112:280].astype(float), a[462][166:192, 112:232].astype(float)), 1); k = np.linspace(0, 1, 16)[None, :, None]; sea = np.concatenate([sea[:, 256:272] * (1 - k) + sea[:, :16] * k, sea[:, 16:256]], 1); z = (sea[..., 0] > sea[..., 2] - 6) | (sea[..., 0] > 60); j = nd.distance_transform_edt(z, return_distances=False, return_indices=True); sea = sea[j[0], j[1]]
        p1, p2 = small(f1, 1), small(f2, 1); q1 = conv.kmeans(np.concatenate([n.reshape(-1, 3), sea.reshape(-1, 3)]).round().astype("u1"), 40); q2 = conv.kmeans(np.concatenate([p1.reshape(-1, 3), p2.reshape(-1, 3)]).round().astype("u1"), 40)
        N = np.full((H, 256), BLACK, "u1"); y0 = round(Y(32)); N[y0:y0 + len(n)] = s.bitmap(n, q1, 176); ys = y0 + len(n); N[ys:ys + len(sea)] = s.bitmap(sea, q1, 176); s.sea = ys; S_ = np.full((H, 256), BLACK, "u1"); S_[:len(p1)] = s.bitmap(p1, q2, 216); yb = round(Y(129)); S_[yb:yb + len(p2)] = s.bitmap(p2, q2, 216)[:H - yb]; s.planes["noite"] = N; s.planes["faixas"] = S_
        order = ["ken", "ryu", "ryuzinho", "kenzinho", "lua", "ryu2", "ken2", "carga1", "carga2", "raio"]; P = np.zeros((256, 3)); P[:16] = util; P[176:176 + len(q1)] = q1; P[216:216 + len(q2)] = q2; s.no = {}
        for k, m in enumerate(order): P[16 * (k + 1) + 1:][:len(s.sets[m])] = s.sets[m]; s.no[m] = k + 1
        Pf = P.copy()
        for m, k in (("fogo1", 8), ("fogo2", 9)): Pf[16 * k + 1:16 * k + 16] = 0; Pf[16 * k + 1:][:len(s.sets[m])] = s.sets[m]; s.no[m] = k          # in place of the charge
        Pf[16 * 6 + 1:16 * 7] = 255                                  # set 6: a white figure
        pc = P.copy(); pc[17:32] = 0; pc[17:][:len(s.sets["capcom"])] = s.sets["capcom"]; s.no["capcom"] = 1
        def pal(p): s.pal.append(np.clip(p, 0, 255)); return len(s.pal) - 1
        dim = lambda p, f, to=0: p * (1 - f) + to * f; cf = [pal(dim(pc, f)) for f in (.75, .5, .25, 0)]; base = pal(P); fr = pal(Pf); wh = [pal(dim(Pf, f, 255)) for f in (.2, .4, .6, .8, 1)]
        # ---- the picture with many lights, and the other pose
        A = [946 + 0 * 0, 966, 970, 972] ; A = [966, 970, 972] + list(range(1002, 1008)); ia, pa = states([small(a[i].astype(float)) for i in A], 238); ib, pb = states([small(a[i].astype(float)) for i in (1034, 1035, 1036, 1037, 1038, 1040, 1042)], 238)
        def wide(p, i0=16): q = np.zeros((256, 3)); q[:16] = util; q[i0:i0 + len(p)] = p; return q
        s.planes["rosa"] = ia + 16; s.planes["golpe"] = ib + 16; pa = [pal(wide(p)) for p in pa]; pb0 = pb; pb = [pal(wide(p)) for p in pb]; lit = (pb0[6][:, 2] > pb0[6][:, 0] + 70) & (pb0[6][:, 0] < 60); pz = [pal(wide(np.where(lit[:, None], np.array([0, 14, 255.]) * f, 0))) for f in (.6, 1)]
        # ---- the logos
        blue = lambda f: (f[..., 0] < 34) & (f[..., 1] < 34) & (f[..., 2] > f[..., 1] + 40); cv = np.zeros((224, 384, 3)); cm = np.zeros((224, 384), bool)
        for i, l, r in ((1073, 0, 150), (1067, 150, 268), (1058, 268, 384)):
            ox, oy = -ALPHA[i][0], -ALPHA[i][1]; yy, xx = np.mgrid[0:128, l:r]; u, v = np.clip(xx + ox, 0, 383), np.clip(yy + oy, 0, 223); f = c.f(i)[v, u]; ok = (xx + ox >= 0) & (xx + ox < 384) & (yy + oy >= 0); cv[:128, l:r] = f; cm[:128, l:r] = ok & ~blue(f)
        cm = largest(cm, 14, 40); cm[:, :24] = False; box = (24, 348, 0, 128); lc, lm = shrink(cv[0:128, 24:348], cm[0:128, 24:348]); h_ = X(168 - 24); h_ = int(h_ // 16 * 16); s.sf = (24, 0, h_)
        L1 = s.group("rua", [(lc[:, :h_], lm[:, :h_])]); L2 = s.group("luta", [(lc[:, h_:], lm[:, h_:])])
        acc = np.full((5, 128, 200, 3), np.nan)                      # the plate, from the frames where the letters are elsewhere
        for k, i in enumerate((1069, 1067, 1064, 1062, 1092)):
            ox, oy = ALPHA.get(i, (0, 0)); yy, xx = np.mgrid[58:186, 92:292]; u, v = xx + ox, yy + oy; ok = (u >= 0) & (u < 384) & (v >= 0) & (v < 224); f = c.f(i)[np.clip(v, 0, 223), np.clip(u, 0, 383)].astype(float); mu, mv = np.clip(xx + 2 * ox, 0, 383), np.clip(yy + 2 * oy, 0, 223); ok &= ~nd.binary_dilation(cm, iterations=4)[mv, mu]; f[~ok] = np.nan; acc[k] = f
        pl = np.nanmedian(acc, 0); bad = np.isnan(pl[..., 0]); j = nd.distance_transform_edt(bad, return_distances=False, return_indices=True); pl = pl[j[0], j[1]]; pm = ~blue(pl); pm[86:] &= pl[86:].min(-1) > 120; pm[97:] = False; pm = largest(nd.binary_opening(pm, iterations=1), 1); pc_, pm_ = shrink(pl, nd.binary_fill_holes(pm)); qa = conv.kmeans(pc_[pm_].round().astype("u1"), 120)
        Lp = np.zeros((256, 256), "u1"); ax, ay = 64, 64; t_ = s.bitmap(pc_, qa, 64); Lp[ay:ay + pm_.shape[0], ax:ax + pm_.shape[1]] = np.where(pm_, t_, 0); s.planes["alfa"] = Lp; s.alpha = (ax - X(92), ay - Y(58))
        PL = np.zeros((256, 3)); PL[:16] = util; PL[17:][:len(s.sets["rua"])] = s.sets["rua"]; PL[33:][:len(s.sets["luta"])] = s.sets["luta"]; PL[64:64 + len(qa)] = qa; s.no["rua"], s.no["luta"] = 1, 2; bl = []
        for i in range(1054, 1076): q = PL.copy(); q[0] = c.f(i)[205, 40] if i > 1055 else (0, 0, 60); bl.append(pal(q))
        s.final = small(a[1092].astype(float))
        # ---- the script, a step a blank (two a frame of the video)
        D = lambda ids, k, x, y, m, st=None, veil=0: (ids[k % len(ids)], round(X(x)) + s.org[ids[k % len(ids)]][0], round(Y(y)) + s.org[ids[k % len(ids)]][1], s.no[m] if st is None else st, 0, veil); veil = lambda lv, col=WHITE: ("bar", 0, 0, 256, H, col, lv)
        k16 = lambda i, i0: int((i - i0) % 16 // 2); bar_ = ("bar", 0, round(Y(192)), 256, H - round(Y(192)), BLACK, 0)
        def sway(t, i, i0): f = lambda x: float(np.interp((x - t[0]) % 16, range(17), t[1] + t[1][:1])); return f(i) - f(i0 + ((i - i0) % 16 // 2) * 2)      # what the pose does not show yet
        st = []; f_ = lambda v, n: cf[min(3, v // 5)] if v < 20 else cf[max(0, (n - 1 - v) // 4)] if v > n - 16 else cf[3]
        for v in range(196): st.append(dict(plane=None, pal=f_(v, 196), draw=[D(cap, 0, 118, 102, "capcom")]))
        s.scenes.append(("capcom", st)); st = []
        for v in range(88): i = 458 + v / 2; st.append(dict(plane="noite", scroll=[(0, -2 * v), (s.sea, round(1.1 * v))], pal=base, draw=[bar_, D(K, k16(i, 486), c.pK(i) - 2, 32 + sway(KEN16, i, 486), "ken"), D(r_, k16(i, 460), 55 + 3 * (i - 466), 112, "ryuzinho"), D(moon, 0, 58 + 6 * (i - 490), 70, "lua")]))
        s.scenes.append(("noite1", st)); s.scenes.append(("luta1", 242)); st = []
        for v in range(88): i = 631 + v / 2; st.append(dict(plane="noite", scroll=[(0, -2 * v - 90), (s.sea, round(1.1 * v) + 60)], pal=base, draw=[bar_, D(R, k16(i, 648), c.pR(i) - 232, 32 + sway(RYU16, i, 648), "ryu"), D(k_, k16(i, 655), 240.5 + 3 * (i - 660), 112, "kenzinho")]))
        s.scenes.append(("noite2", st)); s.scenes.append(("luta2", 240)); st = []
        for v in range(252):
            i = 805 + v / 2; o = 16 * v; d = dict(plane="faixas", scroll=[(0, o), (104, -o)], pal=base)
            if i < 869: d["draw"] = [D(T, int((i - 844) // 4), c.pT(i) - 186, 0, "ryu2"), D(U, int((i - 843) // 3), c.pU(i) - 20, 129, "ken2")]
            elif i < 914: d["draw"] = [D(T2, v // 2, c.pT(i) - 132, 0, "carga1"), D(U2, v // 2, c.pU(i) - 30, 129, "carga2")]
            elif i < 918: d.update(pal=fr, draw=[D(T2, 0, c.pT(i) - 132, 0, "carga1", 6), D(U2, 0, c.pU(i) - 30, 129, "carga2", 6)])
            else:
                e = max(0, i - 918); b = 0 if i < 920 else 1; bx = 204; yb_ = 129; d["pal"] = fr if i < 919.5 else wh[min(4, int((i - 919.5) // 1.5))]
                pw = X(80 if b == 0 else 160); d["draw"] = [D(F1, 0, 0, 0, "fogo1"), D(F2, 0, 152, 129, "fogo2"), D(ball, b, bx, 16, "raio"), (ball[b], round(W - X(bx) - s.org[ball[b]][0] - s.pieces[ball[b]][1].shape[1]), round(Y(16 + yb_)) + s.org[ball[b]][1], s.no["raio"], 1, 0)]
            st.append(d)
        s.scenes.append(("raio", st)); st = []; sl = lambda i: float(np.interp(i, (931, 936, 942, 948, 951, 954, 957, 960), (150, 115, 80, 48, 32, 18, 6, 0)))
        for v in range(224):
            i = 931 + v / 2; k = 0 if i < 969 else 1 if i < 972 else 2 if i < 975 else 3 + int(i - 975) % 6; o = X(sl(i)); hb = max(0, (963 - i) * 2.1 * SY); d = dict(plane="rosa", scroll=[(0, round(o)), (108, round(-o))], pal=pa[k], draw=[])
            if i >= 1034: d = dict(plane="golpe", scroll=[(0, 0)], pal=pb[min(6, int(i - 1034))] if i < 1039 else pb[5] if i < 1041 else pb[6], draw=[])
            if i < 966: y1 = round(108 - hb); d["draw"].append(("bar", 0, max(0, y1), 256, max(2, round(2 * hb)) if y1 > 0 else H, WHITE, 0))
            if i < 957: d["draw"].append(veil(1 if i < 939 else 2 if i < 949 else 3))
            st.append(d)
        for v in range(6): st.append(dict(plane="alfa", scroll=[(0, 0)], pal=bl[0], draw=[veil(0, BLACK)]))
        for v in range(8): st.append(dict(plane="alfa", scroll=[(0, 0)], pal=bl[0], draw=[veil(0)]))
        for v in range(6): st.append(dict(plane="golpe", scroll=[(0, 0)], pal=pz[min(1, v // 2)], draw=[]))
        at = lambda i: np.array([np.interp(i, sorted(ALPHA), [ALPHA[k][q] for k in sorted(ALPHA)]) for q in (0, 1)])
        for v in range(44):
            i = 1054 + v / 2; ox, oy = at(i); d = dict(plane="alfa", scroll=[(0, round(s.alpha[0] - X(ox)))], vy=round(s.alpha[1] - Y(oy)), pal=bl[min(21, int(i - 1054))]); d["draw"] = [(L1[0], round(X(24 - ox)) + s.org[L1[0]][0], round(Y(-oy)) + s.org[L1[0]][1], 1, 0, 0), (L2[0], round(X(24 - ox)) + h_ + s.org[L2[0]][0], round(Y(-oy)) + s.org[L2[0]][1], 2, 0, 0)]; st.append(d)
        s.scenes.append(("rosa", st))

    def draw(s, d):
        """What the V9968 will show for a step (only for the preview)."""
        P = s.pal[d["pal"]]; P = (P * 31 / 255).round() * 255 / 31; bg = np.full((H, W), BLACK, "u1") if d["plane"] is None else None
        if bg is None:
            p = s.planes[d["plane"]]; p = np.hstack([p, np.zeros_like(p)]) if d["plane"] in ("rosa", "alfa") else p; y = (np.arange(H) + d.get("vy", 0)) % 256; p = np.vstack([p, np.zeros((256 - len(p), p.shape[1]), "u1")]) if len(p) < 256 else p; off = np.zeros(H, int)
            for l, o in d.get("scroll", [(0, 0)]): off[l:] = o
            bg = p[y[:, None], (np.arange(W)[None] + off[:, None]) % p.shape[1]]
        im = P[bg]; done = np.zeros((H, W), bool); out = im.copy(); n = np.zeros(H, int)
        for e in d["draw"]:
            if e[0] == "bar": _, x, y, w, h, col, lv = e; ix = np.full((h, w), col, "u1"); st, mi, tp = UTIL, 0, lv
            else: ix = s.pieces[e[0]][1]; x, y, st, mi, tp = e[1:]; ix = ix[:, ::-1] if mi else ix
            yy, xx = np.nonzero(ix); c = ix[yy, xx]; yy, xx = yy + y, xx + x; k = (yy >= 0) & (yy < H) & (xx >= 0) & (xx < W); yy, xx, c = yy[k], xx[k], c[k]; k = ~done[yy, xx]; yy, xx, c = yy[k], xx[k], c[k]; out[yy, xx] = P[16 * st + c] * (1 - tp / 4) + im[yy, xx] * tp / 4; done[yy, xx] = True
            q = [t for t in range(0, ix.shape[1], 16) if -16 < x + t < W] if e[0] != "bar" else [0, 1]; n[max(0, y):max(0, y + ix.shape[0])] += len(q)
        s.most = max(getattr(s, "most", 0), n.max()); return out
