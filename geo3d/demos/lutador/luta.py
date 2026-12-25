#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""luta.py [luta.cfg] : two fighters and an animated stage with parallax -> out/luta/LUTA_98.ROM, _88.ROM.
The .cfg names the sheets (which stay on your machine) and the poses; see README.md."""
import json, os, pickle, re, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import cenario, conv, filme, telas
from celulas import cells
HERE = os.path.dirname(os.path.abspath(__file__)); W, H = 256, 212; SX, SY = 256 / 384, 212 / 224
PSET = dict(hud=0, fx=1, ryu=2, fogo=3, ken=4, branco=5); STAGE = (96, 160)   # palette sets of the sprites (15 colours each), then the stage
HUD = [(255, 255, 255), (0, 0, 0), (255, 224, 32), (255, 144, 0), (232, 32, 16), (96, 8, 8), (80, 240, 255), (32, 96, 255), (64, 72, 96), (255, 248, 176)]
FLAGS = dict(volta=1, segura=2, livre=4, ar=8); EVENTS = dict(tiro=1, golpe=2, forte=3, super=4, chama=5, chamaf=6, baixo=7)


def read(path):
    c = dict(lutador={}, anim={"ryu": {}, "ken": {}, "fx": {}}, cenario={}, sons={}, telas={}, demo={}); sec = None
    for n, l in enumerate(open(path, encoding="utf-8"), 1):
        l = l.split("#")[0].strip()
        if not l: continue
        if l[0] == "[": sec = l.strip("[]"); continue
        k, v = [x.strip() for x in l.split(":", 1)] if ":" in l else sys.exit(f"{path}, linha {n}: falta ':'")
        if sec in c["anim"]: c["anim"][sec][k] = (v, n)
        elif sec in ("sons", "telas", "demo"): c[sec][k] = v
        else: c["cenario"][k] = v
    return c


def anim(v, where, npose):
    """'9-12, 20*8!golpe @5 vx2 volta' -> steps (pose, dx, dy, time, event), flags, vx"""
    m = re.match(r"([^@]+?)\s*@(\d+)(.*)$", v) or sys.exit(f"{where}: falta @duração em '{v}'"); S = []; fl = vx = 0; body = 0
    for t in m[3].split():
        if t.startswith("vx"): vx = int(t[2:])
        elif t == "corpo": body = 1
        elif t in FLAGS: fl |= FLAGS[t]
        else: sys.exit(f"{where}: não entendi '{t}'")
    for t in re.split(r"[,\s]+", m[1].strip()):
        k = re.fullmatch(r"(\d+)(?:-(\d+))?((?:[<>^v]\d+)*)(?:\*(\d+))?(?:!(\w+))?", t) or sys.exit(f"{where}: não entendi '{t}'"); a, b = int(k[1]), int(k[2] or k[1]); o = {c: int(x) for c, x in re.findall(r"([<>^v])(\d+)", k[3])}
        for i in range(a, b + 1) if b >= a else range(a, b - 1, -1):
            if i >= npose: sys.exit(f"{where}: a pose {i} não existe (há {npose})")
            S.append((i, o.get(">", 0) - o.get("<", 0), o.get("v", 0) - o.get("^", 0), int(k[4] or m[2]), EVENTS[k[5]] if k[5] else 0))
    return S, fl, vx, body


def shrink(c, m):
    h, w = m.shape; nw, nh = max(2, round(w * SX)), max(1, round(h * SY)); z = lambda v: np.array(Image.fromarray(v.astype("f4")).resize((nw, nh), Image.BOX)); a = z(m)
    return np.clip(np.stack([z(c[..., k] * m) for k in range(3)], -1) / np.maximum(a, 1e-3)[..., None], 0, 255), a >= .5


def body_x(m):
    """Middle of the trunk: columns weighted by the pose's upper two thirds."""
    u = m[:max(1, m.shape[0] * 2 // 3)].sum(0); return int(round((u * np.arange(len(u))).sum() / u.sum()))


def star(n, r1, r2, k, cols, seed=3):
    """A spark: k points between two radii, colours from the middle out."""
    y, x = np.mgrid[0:n, 0:n] - (n - 1) / 2; a = np.arctan2(y, x); d = np.hypot(x, y); g = np.random.default_rng(seed).uniform(.6, 1, k); u = (a / (2 * np.pi) * k) % k; i = u.astype(int) % k
    lim = r1 + (r2 * g[i] - r1) * np.abs(1 - 2 * (u % 1)) ** 2.2; o = np.zeros((n, n), "u1"); t = d / np.maximum(lim, .1)
    for c, th in zip(cols, np.linspace(1, 1 / len(cols), len(cols))): o[t <= th] = c
    return o


def ring(n, r, w, c):
    y, x = np.mgrid[0:n, 0:n] - (n - 1) / 2; d = np.hypot(x, y); return np.where(np.abs(d - r) < w, c, 0).astype("u1")


def text(t, size, w, h, c, edge=2):
    f = ImageFont.load_default(size); im = Image.new("L", (w, h)); d = ImageDraw.Draw(im); b = d.textbbox((0, 0), t, font=f); d.text(((w - b[2] + b[0]) // 2 - b[0], (h - b[3] + b[1]) // 2 - b[1]), t, fill=255, font=f); m = np.array(im) > 120
    e = np.zeros_like(m)
    for y in (-1, 0, 1):
        for x in (-1, 0, 1): e |= np.roll(np.roll(m, y, 0), x, 1)
    return np.where(m, c, np.where(e, edge, 0)).astype("u1")


def backdrop(q, k):
    """The Super's background: dark blue with rays from the middle."""
    y, x = np.mgrid[0:H, 0:256].astype(float); a = np.arctan2(y - 120, x - 128); d = np.hypot(x - 128, y - 120); r = np.random.default_rng(5); t = np.zeros((H, 256))
    for i in range(70): c = r.uniform(-np.pi, np.pi); w = r.uniform(.006, .03); s = r.uniform(30, 90); t = np.maximum(t, (np.abs((a - c + k * .05 + np.pi) % (2 * np.pi) - np.pi) < w) * np.clip((d - s) / 60, 0, 1) * r.uniform(.5, 1))
    return q(np.array([6, 14, 40]) + t[..., None] * np.array([90, 190, 215]))


def main():
    path = (sys.argv + [HERE + "/luta.cfg"])[1]; cfg = read(path); base = os.path.dirname(os.path.abspath(path)); out = HERE + "/out/luta"; os.makedirs(out, exist_ok=True); C = cfg["cenario"]; rgb = lambda s: tuple(int(x) for x in s.split(","))
    sheets = {k: cells(f"{base}/{C[k]}", rgb(C[k + "_fora"]), rgb(C[k + "_dentro"])) for k in ("ryu", "ken")}; pal = np.zeros((256, 3), "u1"); pal[1:1 + len(HUD)] = conv.q5(np.array(HUD)); pal[PSET["branco"] * 16 + 1:PSET["branco"] * 16 + 16] = 31
    names = list(cfg["anim"]["ryu"]); assert names == list(cfg["anim"]["ken"]), "Ryu e Ken precisam das mesmas animações, na mesma ordem"
    V = np.zeros((16, 0x40000), "u1"); b1 = bytearray(); lab = {}
    def put(n, d): lab[n] = 0x8000 + len(b1); b1.extend(d)
    def dots4(b, x, y, a):                                          # a picture of 4 bits a dot, 256 dots a line; x even
        a = np.pad(a, ((0, 0), (0, a.shape[1] & 1))); L = V[b].reshape(2048, 128); L[y:y + a.shape[0], x // 2:(x + a.shape[1]) // 2] = a[:, 0::2] << 4 | a[:, 1::2]
    # ---- fighters: banks 3 on, 16-dot columns, copied to the sprite sheet when shown
    shelf = [3, 0, 0, 0]
    def place(ix):
        b, y, x, sh = shelf; h, w = ix.shape
        if x + w > 256: y += sh; x = sh = 0
        if y + h > 2048: b += 1; x = y = sh = 0
        assert b < 16, "não cabe na VRAM"; dots4(b, x, y, ix); shelf[:] = [b, y, x + w, max(sh, h)]; return b, x, y
    # ---- the sprite sheet: bank 2, lines 0-255 the fighters' slots, 256-1023 the rest, 16 x 16 tiles
    grid = np.zeros((64, 16), bool); grid[:16] = 1
    def tile(ix):                                                   # -> sz, x, y, columns; the height rounded to 16, 32, 64
        h, w = ix.shape; sz = next(k for k in range(4) if 16 << k >= h); hh = 1 << sz; c = (w + 15) // 16
        for ty in range(16, 64 - hh + 1):
            if ty % 16 + hh > 16: continue
            for tx in range(0, 17 - c):
                if not grid[ty:ty + hh, tx:tx + c].any(): grid[ty:ty + hh, tx:tx + c] = 1; dots4(2, tx * 16, ty * 16, ix); return sz, tx * 16, ty * 16, c
        sys.exit("folha de sprites cheia")
    look = {}; steps = b""; W16 = lambda a: np.pad(a, ((0, 0), (0, -a.shape[1] % 16))); gen = {1000: star(16, 2, 8, 9, (4, 3, 1)), 1001: star(32, 4, 16, 11, (5, 4, 3, 1), 4), 1002: star(48, 5, 24, 13, (5, 4, 3, 10), 5), 1003: np.where(star(48, 15, 24, 13, (4, 3), 6) * (star(48, 10, 20, 9, (1,), 7) == 0), 4, 0).astype("u1"), 1004: ring(64, 30, 1.6, 7), 1005: ring(64, 22, 2, 7) + ring(64, 30, 1, 8), 1006: ring(64, 13, 2.4, 1) + ring(64, 25, 1.4, 7)}
    for who in ("ryu", "ken", "fx"):
        sh = sheets["ryu" if who == "fx" else who]; A = {k: anim(v, f"{path}, linha {n}", 1007 if who == "fx" else len(sh)) for k, (v, n) in cfg["anim"][who].items()}; use = sorted({s[0] for S, *_ in A.values() for s in S}); T = {i: shrink(sh[i][0], sh[i][1]) for i in use if i < 1000}
        use = sorted(use, key=lambda i: (-T[i][1].shape[0] if i in T else 0, i)); px = np.concatenate([t[0][t[1]] for t in T.values()]).round().astype("u1"); p0 = PSET[who] * 16 + 1; cols = conv.kmeans(px, 15); pal[p0:p0 + len(cols)] = conv.q5(cols); tab = b""; num = {}
        if who != "fx": look[who] = cols
        if who == "fx":                                            # Ken's: the same light, from blue to fire
            t = np.clip((cols @ [.3, .59, .11]) / 255, 0, 1)[:, None]; pal[PSET["fogo"] * 16 + 1:][:len(cols)] = conv.q5(np.where(t < .5, np.array([120, 10, 0]) + (np.array([255, 90, 0]) - [120, 10, 0]) * t * 2, np.array([255, 90, 0]) + (np.array([255, 250, 200]) - [255, 90, 0]) * (t * 2 - 1)))
        for i in use:
            ix = gen[i] if i >= 1000 else np.where(T[i][1], 1 + conv.near(T[i][0].reshape(-1, 3), cols).reshape(T[i][1].shape), 0).astype("u1"); h, w = ix.shape; w16 = -(-w // 16) * 16; assert h <= 128 and w16 <= 112, f"pose {i}: {w}x{h}"
            if who == "fx":
                sz, x, y, c = tile(ix); num[i, 0] = num[i, 1] = len(tab) // 8; tab += bytes([sz, x, y & 255, y >> 8, c * 16, 16 << sz, w // 2, h // 2])
            else:
                pos = place(W16(ix))
                for body in sorted({A[a][3] for a in A if any(s[0] == i for s in A[a][0])}):
                    m = sh[i][1]; ax = body_x(m) if body else conv.anchor(m); num[i, body] = len(tab) // 8; b, x, y = pos; tab += bytes([b, x, y & 255, y >> 8, w16, h, min(255, round(ax * SX)), h])
        assert len(tab) <= 2048; put("T_P_" + who.upper(), tab); an = b""
        for a, (S, fl, vx, body) in A.items():
            an += bytes([len(S), fl]) + (len(steps) // 5).to_bytes(2, "little") + bytes([vx & 255, 0, 0, 0])
            for i, dx, dy, t, ev in S: steps += bytes([num[i, body], round(dx * SX) & 255, round(dy * SY) & 255, t, ev])
        put("T_A_" + who.upper(), an); print(f"{who}: {len(use)} poses em {len(A)} animações, {len(np.unique(px, axis=0))} cores -> {len(cols)}")
    put("T_STEP", steps)
    # ---- HUD sprites
    hud = {}; f = lambda n, ix: hud.__setitem__(n, tile(ix))
    for c, n in ((3, "CHEIO"), (5, "VAZIO"), (7, "FORCA"), (9, "FUNDO"), (4, "SUPER"), (1, "BRANCO")): f(n, np.full((16, 16), c, "u1"))
    yy, xx = np.mgrid[0:16, 0:16]; f("SOMBRA", np.where(((xx - 7.5) / 8) ** 2 + ((yy - 7.5) / 8) ** 2 < 1, 2, 0).astype("u1")); f("RYU", text("RYU", 12, 32, 16, 1)); f("KEN", text("KEN", 12, 32, 16, 1)); f("KOM", text("KO", 10, 16, 16, 3)); f("HITS", text("HITS", 14, 48, 16, 3)); f("KO", text("K.O.", 30, 80, 32, 4, 1)); f("SUPERT", text("SUPER!", 20, 80, 32, 3)); f("LUTE", text("LUTE!", 26, 80, 32, 3)); f("P2", text("2P", 12, 16, 16, 7)); f("CPU", text("CPU", 11, 32, 16, 7))
    def balls(a, b):                                               # rounds won: a ring, or a full one
        y, x = np.mgrid[0:16, 0:16]; o = np.zeros((16, 16), "u1")
        for cx, on in ((3.5, a), (11.5, b)): d = np.hypot(x - cx, (y - 4) * .85); o[d < 3.9] = 1; o[d < 2.7] = 3 if on else 9
        return o
    f("VIT0", balls(0, 0)); f("VIT1E", balls(1, 0)); f("VIT1D", balls(0, 1)); f("VIT2", balls(1, 1))
    for i in "123": f("ROUND" + i, text("ROUND " + i, 21, 96, 32, 3))
    f("VENCE1", text("RYU VENCE!", 21, 128, 32, 3)); f("VENCE2", text("KEN VENCE!", 21, 128, 32, 3)); f("APERTE", text("APERTE UM GOLPE", 14, 128, 16, 1)); f("P1", text("1P", 12, 16, 16, 4))
    ds = [tile(text(str(i), 18, 16, 16, 1, 5)) for i in range(10)]; put("T_DIG", b"".join(bytes([(t[2] // 256) << 4, (t[2] % 256 // 16) << 4 | t[1] // 16]) for t in ds)); sprite = {f"P_{n}": (t[2] % 256 // 16) << 4 | t[1] // 16 for n, t in hud.items()}; sprite.update({f"G_{n}": (t[2] // 256) << 4 for n, t in hud.items()})
    # ---- the stage
    F, rate = cenario.load(f"{base}/{C['cenario']}"); P = [tuple(map(int, p.split(","))) for p in C["telhados"].split()]; line = cenario.roof_line(F[0], P, 4); hor = int(C["horizonte"]); chao = int(C["chao"]); roof = np.where(line < hor - 6, line - 4, line); far, mm = cenario.split(F, roof, hor)
    WW = 512; w = round(F.shape[2] * SX); y = lambda v: round(v * SY); yh, yc = y(hor), y(chao); rs = lambda im, h: np.array(Image.fromarray(im).resize((w, h), Image.BOX), float)
    wide = lambda a: np.concatenate([a, np.repeat(a[:, -1:], WW - w, 1)], 1); farl = [wide(rs(f, yh)) for f in far]; full = wide(rs(F[0], H)); mask = wide((np.array(Image.fromarray(mm.astype("f4")).resize((w, H), Image.BOX)) >= .5)[..., None])[..., 0]; top = int(np.nonzero(mask.any(1))[0][0])
    allp = np.concatenate([f.reshape(-1, 3) for f in farl] + [full.reshape(-1, 3)]).round().astype("u1"); p0, k = STAGE; cols = conv.kmeans(allp, k); pal[p0:p0 + len(cols)] = conv.q5(cols); q = lambda a: (p0 + conv.near(a.reshape(-1, 3), cols).reshape(a.shape[:2])).astype("u1")
    fq = [q(f) for f in farl]; mq = q(full); ch = np.nonzero(np.any([f != fq[0] for f in fq], 0).any(1))[0]; ya = int(ch.max()) + 1; sy = 0; base_ = {}; L0, L1 = V[0].reshape(1024, 256), V[1].reshape(1024, 256)
    def layer(name, a):                                             # bank 0: two halves, one below the other
        nonlocal sy
        base_[name] = sy; L0[sy:sy + len(a)] = a[:, :256]; L0[sy + len(a):sy + 2 * len(a)] = a[:, 256:]; sy += 2 * len(a); assert sy <= 1024
    for i, f_ in enumerate(fq): layer(f"FAR{i}", f_[:ya])
    layer("FARS", fq[0][ya:]); layer("MIDT", np.where(mask[top:yh], mq[top:yh], 0))
    L1[yh:H] = mq[yh:, :256]; L1[256 + yh:256 + H] = mq[yh:, 256:]; L1[512:512 + H] = backdrop(q, 0); L1[768:768 + H] = backdrop(q, 1)
    # ---- the opening, if its video is here
    vid = f"{base}/{C['abertura']}" if "abertura" in C else ""; film = filme.opening(vid, HERE + "/out/abertura.pkl") if os.path.exists(vid) else None
    # ---- the menus: bank 5, lines 0, 256, 512; each picture its own 160 colours, and the stage's three lights
    tl = cfg["telas"]; pth = lambda n: f"{base}/{tl[n]}" if n in tl else None; grounds = []
    for i, a in enumerate((filme.title(film) if film and not (pth("titulo") and os.path.exists(pth("titulo"))) else telas.title(sheets, full, pth("titulo")), telas.fighters(sheets, pth("lutador")), telas.stages(full, pth("arena")))):
        px = np.unique(a.reshape(-1, 3).round().astype("u1"), axis=0); c_ = conv.kmeans(a.reshape(-1, 3).round().astype("u1"), k); V[5].reshape(1024, 256)[256 * i:256 * i + H] = (p0 + conv.near(a.reshape(-1, 3), c_).reshape(H, 256)).astype("u1"); grounds.append(c_)
    grounds += [telas.light(cols, i) for i in range(3)]; put("T_FUNDO", b"".join(np.vstack([conv.q5(g_), np.zeros((k - len(g_), 3), "u1")]).astype("u1").tobytes() for g_ in grounds)); coat = lambda c: np.vstack([np.zeros((1, 3), "u1"), conv.q5(c), np.zeros((15 - len(c), 3), "u1")]).astype("u1").tobytes()
    put("T_COR", b"".join(coat(c) for w_ in ("ryu", "ken") for c in (look[w_], telas.other(look[w_], w_)))); pal[p0:p0 + len(grounds[0])] = conv.q5(grounds[0])
    fl = filme.build(film, V, pal, grounds[0], V[5].reshape(1024, 256)[:H]) if film else None
    vel = [float(C["vel_cidade"]), float(C["vel_meio"])]; st = int(C["faixa"]); pe = int(C["pes"]); ys = list(range(yc, H, st)); CAM = w - 256; mid = CAM / 2; sp = vel + [vel[1] + (1 - vel[1]) * min(1, (v - yc) / (pe - 12 - yc)) for v in ys]
    put("T_OFF", b"".join(bytes(int(np.floor(mid + (c - mid) * s + .5)) for s in sp) for c in range(CAM + 1)))
    import sons; put("T_SOM", b""); snd = sons.tables(lab["T_SOM"]); lab.pop("T_SOM"); put("T_SOM", snd); au = sons.build(cfg["sons"], base, names, film=(vid, filme.START["noite1"] / filme.FPS, filme.SOUND, filme.BLANK / 2 / filme.FPS) if film else None); ne = len(sons.EFFECTS); put("T_SMPFX", au["fx"] if au else b"\xff" * ne); put("T_VOZ", au["voz"] if au else b"\xff" * (2 * len(names))); put("T_PCM", au["psgptr"] if au else bytes(52)); put("T_NAR", au["nar"] if au else b"\xff" * 9)
    put("T_PAL", pal.tobytes()[:288])
    # ---- what the ROM holds after the two first banks: script and sound (below bank 256), then the VRAM's pages by parts
    pad = lambda d: [d[i:i + 0x4000].ljust(0x4000, b"\0") for i in range(0, len(d), 0x4000)]; ab = []; q = dict(OPL=0, NAR=0, ABERT=int(bool(fl)), TITY=146 if fl else 176); add = lambda L: (ab.extend(L), 2 + len(ab) - len(L))[1]; RB = sons.CHUNK * sons.RING; mus = b""
    if fl: q.update(SCRBANK=add(fl["script"]), PIECEBANK=add([fl["pieces"]])); put("T_PLANE", fl["planes"]); pb = add(fl["pals"]); ab[q["SCRBANK"] - 2:q["SCRBANK"] - 2 + len(fl["script"])] = [filme.fixpal(b, pb) for b in fl["script"]]
    if au:
        ia, ib = pad(au["big"]["data"]), pad(au["small"]["data"]); PB = sons.CHUNK * sons.PERBANK; n128 = lambda d: -(-len(d) // 128)
        q.update(OPL=1, NAR=int(au["nar"][0] != 255), IMGBANK=add(ia), IMGBANKB=add(ib), OLEFT=n128(au["big"]["data"]), OLEFTB=n128(au["small"]["data"]), OLEFT128=min(n128(au["small"]["data"]), (0x1F000 - RB) // 128), SFNLO=au["big"]["lo"], SFNHI=au["big"]["hi"], SFNLOB=au["small"]["lo"], SFNHIB=au["small"]["hi"], NWAVE=au["n"], NWAVE128=au["n128"], PCMBANK=add(pad(au["psg"])), NRING=sons.RING, RINGLO=sons.HEAD)
        for d, ni in ((au["music"], au["ni"]), (au["music2"] or bytes(sons.CHUNK), max(0, len(au["music2"]) // sons.CHUNK - 1))):   # a track: where it begins, and where it goes on
            m0 = add([d[i:i + PB].ljust(0x4000, b"\0") for i in range(0, len(d), PB)]); n = len(d) // sons.CHUNK; at = lambda c, left: bytes([m0 + c // sons.PERBANK]) + (0x8000 + c % sons.PERBANK * sons.CHUNK).to_bytes(2, "little") + bytes([sons.PERBANK - c % sons.PERBANK]) + left.to_bytes(2, "little"); mus += at(0, n) + at(ni, n - ni)
        put("T_MUS", mus)
    assert 2 + len(ab) <= 256, "som e roteiro passam do banco 255"
    live = [k for k in range(256) if V.reshape(256, -1)[k].any()]; inb = lambda *b: [k for k in live if k >> 4 in b]; nine = lambda *n: [k for k in live if k >> 4 in (8, 9) and any((k >> 4, k % 16 // 4) == filme.PAGE[x] for x in n)]
    SEGS = [inb(6) + nine("noite"), inb(0, 1, 2, 3, 4), inb(7) + nine("faixas"), nine("rosa", "golpe", "alfa", "final"), inb(5)]; assert sorted(sum(SEGS, [])) == live, "páginas sem parte"; same = {}; seg = b""; ent = b""
    for L_ in SEGS:
        seg += bytes([len(L_)]) + (lab_ := len(ent)).to_bytes(2, "little") + b"\0"
        for k in L_:
            d = V.reshape(256, -1)[k].tobytes()
            if d not in same: same[d] = add([d])
            ent += same[d].to_bytes(2, "little") + bytes([k])
    org = 0x8000 + len(b1) + len(seg); put("T_SEG", b"".join(seg[i:i + 1] + (org + int.from_bytes(seg[i + 1:i + 3], "little")).to_bytes(2, "little") + b"\0" for i in range(0, len(seg), 4)) + ent); q["NSEG"] = len(SEGS); assert all(len(L_) < 256 for L_ in SEGS)
    if fl: put("T_DEMO", filme.demos(cfg["demo"], names, 0x8000 + len(b1), dict(ryu=0, ken=1)))
    assert len(b1) <= 0x4000, f"tabelas: {len(b1)} bytes"
    eq = dict(**q, **{f"{n}{i + 1}": v for i, t in enumerate(telas.BOX) for n, v in zip(("BX", "BY", "BW", "BH"), t)}, **{f"{n}{i + 1}": v for i, t in enumerate(telas.THUMB) for n, v in zip(("AX", "AY", "AW", "AH"), t)}, NANIMS=len(names), CAM_MAX=CAM, WORLD=w, FEET=pe, NBAND=len(sp), NSTRIP=len(ys), STRIP=st, YH=yh, YC=yc, YA=ya, MTOP=top, NFAR=len(fq), FARRATE=rate, **{"AN_" + n.upper(): i for i, n in enumerate(names)}, **{"FX_" + n.upper(): i for i, n in enumerate(cfg["anim"]["fx"])}, **sprite, **{"S_" + n: v for n, v in base_.items()}, **{"SN_" + n.upper(): i + 1 for i, n in enumerate(sons.EFFECTS)}, **{"PS_" + n.upper(): v for n, v in PSET.items()}, **lab)
    os.makedirs(HERE + "/out/inc", exist_ok=True)
    for port in ("98", "88"):
        open(HERE + "/out/inc/luta_equ.asm", "w").write(f"PORT_BASE: equ 0x{port}\n" + "".join(f"{k}: equ {v}\n" for k, v in eq.items())); r = subprocess.run(["z80asm", "-o", out + "/b0.bin", "--label=" + out + "/labels.txt", "luta.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        rom = open(out + "/b0.bin", "rb").read(); assert len(rom) == 0x4000; rom += bytes(b1).ljust(0x4000, b"\0") + b"".join(ab); assert len(rom) <= 1 << 23, "a ROM passaria de 8 MB"; size = 1 << (len(rom) - 1).bit_length(); open(f"{out}/LUTA_{port}.ROM", "wb").write(rom.ljust(size, b"\xff"))
    json.dump(dict(eq, names=names, sp=sp, ys=ys, sprites=sprite), open(out + "/luta.json", "w")); np.save(out + "/pal.npy", pal); V.tofile(out + "/vram.bin"); open(out + "/b1.bin", "wb").write(b1); fl and pickle.dump(dict(steps=fl["steps"], blanks=fl["blanks"], base=pal[:96], cols=grounds[0]), open(out + "/filme.pkl", "wb"))
    print(f"cenário {w}x{H}, {len(fq)} quadros; {len(ys)} faixas de chão; poses até o banco {shelf[0]}, linha {shelf[1] + shelf[3]}; tabelas {len(b1)} bytes; ROM: {len(rom) / 1024:.0f} de {size // 1024} KB" + (f"; abertura: {fl['tiles']} desenhos, até {fl['most']} sprites, roteiro {len(fl['script'])} e paletas {len(fl['pals'])} bancos" if fl else ""))


if __name__ == "__main__":
    main()
