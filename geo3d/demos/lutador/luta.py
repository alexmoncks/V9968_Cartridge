#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""luta.py [luta.cfg] : two fighters and an animated stage with parallax -> out/luta/LUTA_98.ROM, _88.ROM.
The .cfg names the sheets (which stay on your machine) and the poses; see README.md."""
import json, os, pickle, re, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import arenas, cenario, conv, filme, lz, telas
from celulas import cells, loose, strips
from memo import memo
WHO = ("ryu", "ken", "charlie", "chunli", "adon", "birdie", "rose", "akuma", "dan", "sodom", "sagat", "guy", "bison"); NAME = {w: w.upper() for w in WHO} | dict(chunli="CHUN-LI"); SHEET2 = {2: "charlie", 3: "chunli"}      # fighters; poses 2000 on and 3000 on of [fx] are of these sheets
HERE = os.path.dirname(os.path.abspath(__file__)); W, H = 256, 212; SX, SY = 256 / 384, 212 / 224
PSET = dict(hud=0, fx=1, ryu=2, fogo=3, ken=4, branco=5); STAGE = (96, 160)   # palette sets of the sprites (15 colours each), then the stage
HUD = [(255, 255, 255), (0, 0, 0), (255, 224, 32), (255, 144, 0), (232, 32, 16), (96, 8, 8), (80, 240, 255), (32, 96, 255), (64, 72, 96), (255, 248, 176), (48, 56, 184), (128, 24, 128), (112, 232, 40), (216, 176, 255), (200, 128, 8)]
PHRASES = dict(ryu=("O caminho ainda é longo.|Treine e volte a lutar.", "Não busco a vitória.|Busco a mim mesmo."), ken=("Foi só o aquecimento!|Quer tentar de novo?", "Meu Shoryuken continua|mais alto que o seu."),
               charlie=("Missão cumprida.|Aprenda com seus erros.", "Disciplina vence a força.|Lembre-se disso."), chunli=("Força não é tudo.|Velocidade também conta!", "Caso encerrado!|Ainda tenho trabalho hoje."),
               adon=("O Muay Thai sou eu!|Sagat já é passado.", "Você cai fácil demais.|Que decepção!"), birdie=("Fica no chão, baixinho!|O serviço está feito.", "Minha cabeça é dura.|A sua nem tanto."),
               rose=("As cartas já sabiam|como isto acabaria.", "Seu destino mudou hoje.|Siga em paz."), akuma=("Você não vale|a minha força.", "Fraco demais!|Volte quando for digno."), dan=("Viu só? Estilo Saikyo!|O mais forte de todos!", "Pai, esta foi por você!|Quem é o próximo?"),
               sodom=("Banzai! O caminho|do samurai venceu!", "Lutou com honra.|Vamos comer sushi?"), sagat=("O rei do Muay Thai|não perde duas vezes.", "Esta cicatriz lembra|o que é um rival."),
               guy=("Rápido como o vento.|Assim é o Bushin.", "Um só herdeiro.|Um só caminho."), bison=("Tolo! Meu Psycho Power|não tem limites!", "Ajoelhe-se diante|da Shadaloo."))
GRID = ("ryu", "chunli", "charlie", "ken", "guy", "birdie", "sodom", "adon", "akuma", "rose", "sagat", "dan", "bison"); VICTORY = dict(ryu=(4, 4, 316, 164), dan=(306, 332, 591, 492), ken=(4, 332, 301, 492), guy=(592, 332, 904, 492), birdie=(333, 496, 664, 656), akuma=(667, 496, 1020, 656), sodom=(343, 667, 681, 827), adon=(4, 832, 366, 992), charlie=(697, 832, 1025, 992), chunli=(4, 996, 270, 1156), sagat=(271, 996, 557, 1156), rose=(589, 1159, 943, 1319), bison=(4, 1323, 297, 1483))   # in the sheet of [rostos] vitoria
ICON = {**{w: i for i, w in enumerate(GRID)}, "akuma": 11, "dan": 13}   # places in the choice; the icons of the sheet (8: "?")
LADDER = (((7, "charlie"), (2, "chunli"), (6, "birdie"), (4, "rose"), (1, "sodom"), (5, "sagat"), (3, "akuma"), (0, "bison")),
          ((7, "guy"), (2, "ken"), (6, "charlie"), (4, "rose"), (1, "dan"), (5, "adon"), (3, "sodom"), (0, "bison")))      # two ways: stage, who; if that is the player, whoever is here
HEADS = dict(bison=(0, 0), charlie=(0, 1), chunli=(0, 2), sagat=(0, 3), dan=(0, 4), guy=(0, 5), birdie=(1, 1), akuma=(1, 2), ryu=(1, 3), ken=(2, 3), sodom=(2, 5), adon=(3, 1), rose=(4, 0))   # row and column in [rostos] icones
FACES = dict(ryu=8, ken=8, charlie=15, chunli=18, adon=21, birdie=4, rose=17, akuma=9, dan=11, sodom=13, sagat=18, guy=12, bison=12); FACEY = dict(birdie=5, rose=4)                        # where the face begins in the standing pose
FLAGS = dict(volta=1, segura=2, livre=4, ar=8); EVENTS = dict(tiro=1, golpe=2, forte=3, super=4, chama=5, chamaf=6, baixo=7)


def read(path):
    c = dict(lutador={}, anim={k: {} for k in (*WHO, "fx")}, cenario={}, sons={}, telas={}, demo={}, arenas={}, musicas={}, rostos={}); sec = None
    for n, l in enumerate(open(path, encoding="utf-8"), 1):
        l = l.split("#")[0].strip()
        if not l: continue
        if l[0] == "[": sec = l.strip("[]"); continue
        k, v = [x.strip() for x in l.split(":", 1)] if ":" in l else sys.exit(f"{path}, linha {n}: falta ':'")
        if sec in c["anim"]: c["anim"][sec][k] = (v, n)
        elif sec in ("sons", "telas", "demo", "arenas", "musicas", "rostos"): c[sec][k] = v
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


def fit(t, m):
    """A pose far over 112 x 128 dots, all of it smaller."""
    if len(m) <= 131 and m.shape[1] <= 118: return t, m
    k_ = min(128 / len(m), 112 / m.shape[1]); s = (int(m.shape[1] * k_), int(len(m) * k_)); f = lambda a: np.array(Image.fromarray(a.astype("f4")).resize(s, Image.BOX)); w = f(m); return np.dstack([f(t[..., k] * m) / np.maximum(w, .01) for k in range(3)]), w >= .5


@memo
def tones(L):
    """-> the poses as wide as here, each (colours, mask, numbers of the 15 colours + 1), all their dots, the colours."""
    T = {i: fit(*shrink(*p)) for i, p in L.items()}; px = np.concatenate([t[0][t[1]] for t in T.values()]).round().astype("u1"); cols = conv.kmeans(px, 15)
    return {i: (t, m, np.where(m, 1 + conv.near(t.reshape(-1, 3), cols).reshape(m.shape), 0).astype("u1")) for i, (t, m) in T.items()}, px, cols


def trim(ix):
    """A pose a few dots over 112 x 128: without the emptiest edge."""
    while 112 < ix.shape[1] <= 118: ix = ix[:, 1:] if (ix[:, 0] > 0).sum() <= (ix[:, -1] > 0).sum() else ix[:, :-1]
    return ix[-128:] if ix.shape[0] <= 131 else ix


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


def slanted(t, size, w, h, c, edge=2, k=.2, heavy=1):
    """Heavy leaning letters, drawn four times as large."""
    f = ImageFont.load_default(size * 4); im = Image.new("L", (w * 4, h * 4)); d = ImageDraw.Draw(im); b = d.textbbox((0, 0), t, font=f, stroke_width=heavy); d.text(((w * 4 - b[2] + b[0]) // 2 - b[0], (h * 4 - b[3] + b[1]) // 2 - b[1]), t, fill=255, font=f, stroke_width=heavy)
    m = np.array(im.transform(im.size, Image.AFFINE, (1, k, -k * h * 2, 0, 1, 0), Image.BILINEAR).resize((w, h), Image.BOX)) > 105; e = np.zeros_like(m); [e.__ior__(np.roll(np.roll(m, y, 0), x, 1)) for y in (-1, 0, 1) for x in (-1, 0, 1)]
    return np.where(m, c, np.where(e, edge, 0)).astype("u1")


def victory(path, box):
    """The winner's picture: up to 144 x 96 dots in the middle of a page of 16 KB, 4 bits each, and its 15 colours."""
    a = np.array(Image.open(path).convert("RGB").crop(box)); on = np.abs(a.astype(int) - [248, 0, 248]).max(-1) > 12; h, w = on.shape; k = min(144 / (w * SX), 96 / (h * SY)); s = (int(w * SX * k), int(h * SY * k)); f = lambda z: np.array(Image.fromarray(z.astype("f4")).resize(s, Image.BOX)); q = f(on); c = np.dstack([f(a[..., i] * on) / np.maximum(q, .01) for i in range(3)]); m = q >= .5
    cols = conv.kmeans(c[m].round().astype("u1"), 15); o = np.zeros((128, 256), "u1"); x = (144 - s[0]) // 2; y = 96 - s[1]; o[y:96, x:x + s[0]] = np.where(m, 1 + conv.near(c.reshape(-1, 3), cols).reshape(m.shape), 0); return (o[:, 0::2] << 4 | o[:, 1::2]).tobytes(), np.vstack([np.zeros((1, 3), "u1"), conv.q5(cols), np.zeros((15 - len(cols), 3), "u1")]).astype("u1").tobytes()


def backdrop(k):
    """The Super's background: rays from the middle, in the 12 colours every stage has."""
    y, x = np.mgrid[0:H, 0:256].astype(float); a = np.arctan2(y - 120, x - 128); d = np.hypot(x - 128, y - 120); r = np.random.default_rng(5); t = np.zeros((H, 256))
    for i in range(70): c = r.uniform(-np.pi, np.pi); w = r.uniform(.006, .03); s = r.uniform(30, 90); t = np.maximum(t, (np.abs((a - c + k * .05 + np.pi) % (2 * np.pi) - np.pi) < w) * np.clip((d - s) / 60, 0, 1) * r.uniform(.5, 1))
    b = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16 + 1 / 32; return (96 + arenas.NC + np.clip(np.floor(t * 11 + b[y.astype(int) % 4, x.astype(int) % 4]), 0, 11)).astype("u1")


def main():
    path = ([a for a in sys.argv[1:] if a[:2] != "--"] + [HERE + "/luta.cfg"])[0]; cfg = read(path); base = os.path.dirname(os.path.abspath(path)); out = HERE + ("/out/luta16" if "--inteira" in sys.argv else "/out/luta"); os.makedirs(out, exist_ok=True); C = cfg["cenario"]; rgb = lambda s: tuple(int(x) for x in s.split(","))
    sheets = {k: dict(faixas=strips, soltas=loose).get(C.get(k + "_tipo"), cells)(f"{base}/{C[k]}", rgb(C[k + "_fora"]), rgb(C[k + "_dentro"])) for k in WHO if k in C and os.path.exists(f"{base}/{C[k]}")}; who4 = list(sheets); pal = np.zeros((256, 3), "u1"); pal[1:1 + len(HUD)] = conv.q5(np.array(HUD)); pal[PSET["branco"] * 16 + 1:PSET["branco"] * 16 + 16] = 31
    names = list(cfg["anim"]["ryu"]); assert all(names == list(cfg["anim"][w]) for w in who4), "os lutadores precisam das mesmas animações, na mesma ordem"
    V = np.zeros((16, 0x40000), "u1"); b1 = bytearray(); lab = {}; bp, ba = bytearray(), bytearray()        # bp, ba: the fighters' poses and animations, a bank each
    def put(n, d, b=b1): lab[n] = 0x8000 + len(b); b.extend(d)
    def dots4(b, x, y, a):                                          # a picture of 4 bits a dot, 256 dots a line; x even
        a = np.pad(a, ((0, 0), (0, a.shape[1] & 1))); L = V[b].reshape(2048, 128); L[y:y + a.shape[0], x // 2:(x + a.shape[1]) // 2] = a[:, 0::2] << 4 | a[:, 1::2]
    # ---- fighters: a bank each, wherever he is loaded; 16-dot columns, copied to the sprite sheet when shown
    somb = {}; PV = {}; shelf = [None, 0, []]                                  # whose, where the next row begins, rows: line, height, dots used
    def place(ix):                                                  # (the tallest come first: any row with room will do)
        w_, y, rows = shelf; h, w = ix.shape; q = next((q for q in rows if q[2] + w <= 256 and q[1] >= h), None)
        if q is None:
            if y < 2048 < y + h: y = 2048                          # not across the banks
            q = [y, h, 0]; rows.append(q); shelf[1] = y + h
        assert shelf[1] <= 4096, f"{w_}: poses demais para dois bancos"; y, _, x = q; q[2] += w; PV[w_][y:y + h, x // 2:(x + w) // 2] = ix[:, 0::2] << 4 | ix[:, 1::2]; return y // 2048, x, y % 2048
    # ---- the sprite sheet: bank 2, lines 0-255 the fighters' slots, 256-1023 the rest, 16 x 16 tiles
    grid = np.zeros((64, 16), bool); grid[:16] = 1
    def tile(ix):                                                   # -> sz, x, y, columns; the height rounded to 16, 32, 64
        h, w = ix.shape; sz = next(k for k in range(4) if 16 << k >= h); hh = 1 << sz; c = (w + 15) // 16
        for ty in range(16, 64 - hh + 1):
            if ty % 16 + hh > 16: continue
            for tx in range(0, 17 - c):
                if not grid[ty:ty + hh, tx:tx + c].any(): grid[ty:ty + hh, tx:tx + c] = 1; dots4(2, tx * 16, ty * 16, ix); return sz, tx * 16, ty * 16, c
        sys.exit("folha de sprites cheia")
    look = {}; steps = b""; steps4 = b""; W16 = lambda a: np.pad(a, ((0, 0), (0, -a.shape[1] % 16))); gen = {1000: star(16, 2, 8, 9, (4, 3, 1)), 1001: star(32, 4, 16, 11, (5, 4, 3, 1), 4), 1002: star(48, 5, 24, 13, (5, 4, 3, 10), 5), 1003: np.where(star(48, 15, 24, 13, (4, 3), 6) * (star(48, 10, 20, 9, (1,), 7) == 0), 4, 0).astype("u1"), 1004: ring(64, 30, 1.6, 7), 1005: ring(64, 22, 2, 7) + ring(64, 30, 1, 8), 1006: ring(64, 13, 2.4, 1) + ring(64, 25, 1.4, 7)}
    for w in WHO: w not in sheets and [cfg["anim"]["fx"].pop(k, 0) for k in ("voo_" + w, "rajada_" + w)]
    cell = lambda who, i: sheets[who if who != "fx" else SHEET2.get(i // 1000, "ryu")][i % 1000]; F4 = {}
    for who in (*who4, "fx"):                                        # colours and reduced poses
        A = {k: anim(v, f"{path}, linha {n}", 4000 if who == "fx" else len(sheets[who])) for k, (v, n) in cfg["anim"][who].items()}; use = sorted({s[0] for S, *_ in A.values() for s in S}); T, px, cols = tones({i: cell(who, i)[:2] for i in use if i // 1000 != 1}); F4[who] = (A, use, T, cols)
        if who in ("ryu", "ken", "fx"): pal[PSET[who] * 16 + 1:][:len(cols)] = conv.q5(cols)
        print(f"{who}: {len(use)} poses em {len(A)} animações, {len(np.unique(px, axis=0))} cores -> {len(cols)}")
        if who == "fx":                                            # Ken's: the same light, from blue to fire
            t = np.clip((cols @ [.3, .59, .11]) / 255, 0, 1)[:, None]; pal[PSET["fogo"] * 16 + 1:][:len(cols)] = conv.q5(np.where(t < .5, np.array([120, 10, 0]) + (np.array([255, 90, 0]) - [120, 10, 0]) * t * 2, np.array([255, 90, 0]) + (np.array([255, 250, 200]) - [255, 90, 0]) * (t * 2 - 1)))
        else: look[who] = cols
    # where the poses go: first those of the opening's fights, of each pair, then the rest
    IX = {}; pos = {}; early = {w: set() for w in who4}; dm = filme.moves(cfg["demo"])
    for w in who4:
        A, use, T, cols = F4[w]; early[w] = {s[0] for k in dm.get(w, ()) for s in A[k][0]}
        for i in use: IX[w, i] = trim(T[i][2]); h_, w_ = IX[w, i].shape; assert h_ <= 128 and w_ <= 112, f"{w}, pose {i}: {w_}x{h_}"
    first = {}; face = {}
    for w in who4:                                                  # what the menu shows, the rest of the opening, then the others: each from a new page of 16 KB on
        PV[w] = np.zeros((4096, 128), "u1"); shelf[:] = [w, 0, []]; A = F4[w][0]; menu = {s[0] for k in ("parado", "vitoria") for s in A[k][0]}
        for part, q_ in enumerate((menu, early[w] - menu, set(F4[w][1]) - early[w] - menu)):
            for k in sorted(((w, i) for i in q_), key=lambda k: (-IX[k].shape[0], k)): pos[k] = place(W16(IX[k]))
            shelf[1:] = [-(-shelf[1] // 128) * 128, []]
            if part == 0: face[w] = shelf[1] // 128
            if part == 1: first[w] = shelf[1] // 128; assert first[w] <= 16, f"{w}: poses demais na abertura"
        print(f"{w}: {shelf[1] // 128} páginas de 16 KB, {first[w]} na abertura, {face[w]} no menu")
    for who in (*who4, "fx"):
        A, use, T, cols = F4[who]; tab = b""; num = {}
        for i in use:
            if who == "fx":
                ix = gen[i] if i // 1000 == 1 else np.where(T[i][1], 1 + conv.near(T[i][0].reshape(-1, 3), cols).reshape(T[i][1].shape), 0).astype("u1"); h, w = ix.shape; sz, x, y, c = tile(ix); num[i, 0] = num[i, 1] = len(tab) // 8; tab += bytes([sz, x, y & 255, y >> 8, c * 16, 16 << sz, w // 2, h // 2])
            else:
                h, w = IX[who, i].shape; b, x, y = pos[who, i]
                for body in sorted({A[a][3] for a in A if any(s[0] == i for s in A[a][0])}): m = cell(who, i)[1]; ax = body_x(m) if body else conv.anchor(m); num[i, body] = len(tab) // 8; tab += bytes([b, x, y & 255, y >> 8, -(-w // 16) * 16, h, min(255, round(ax * SX)), h])
        assert len(tab) <= 2048; put("T_P_" + who.upper(), tab, b1 if who == "fx" else bp); an = b""
        for a, (S, fl, vx, body) in A.items():
            an += bytes([len(S), fl]) + (len(steps if who == "fx" else steps4) // 5).to_bytes(2, "little") + bytes([vx & 255, 0, 0, 0])
            s_ = b"".join(bytes([num[i, body], round(dx * SX) & 255, round(dy * SY) & 255, t, ev]) for i, dx, dy, t, ev in S)
            if who == "fx": steps += s_
            else: steps4 += s_
        put("T_A_" + who.upper(), an, b1 if who == "fx" else ba)
        if who != "fx":                                            # what a Super shows after its dark opening, for the shadow: 8 bits a dot, colours 81-95, from a new page on
            t_ = 0; sh = []
            for i, _, _, t, _ in A["super"][0]:
                t_ += t
                if t_ > 48 and i not in sh: sh.append(i)
            A8 = PV[who].reshape(2048, 256); y_ = -(-len(PV[who][:np.flatnonzero(PV[who].any(1))[-1] + 1]) // 128) * 64; rows = []; e_ = {}
            for i in sorted(sh, key=lambda i: -IX[who, i].shape[0]):
                ix = IX[who, i]; h, w = ix.shape; q_ = next((q_ for q_ in rows if q_[2] + w <= 256), None)
                if q_ is None:
                    if y_ < 1024 < y_ + h: y_ = 1024
                    q_ = [y_, h, 0]; rows.append(q_); y_ += h
                assert y_ <= 1536, f"{who}: sombras demais ({len(sh)} poses, até {y_ // 64} páginas de 24)"; A8[q_[0]:q_[0] + h, q_[2]:q_[2] + w] = np.where(ix, PSET["branco"] * 16 + ix, 0); e_[num[i, A["super"][3]]] = bytes([num[i, A["super"][3]], q_[0] // 1024, q_[2], q_[0] % 1024 & 255, q_[0] % 1024 >> 8, w, h, -w % 16]); q_[2] += w
            assert len(e_) <= 8; print(f"{who}: sombra de {len(e_)} poses, até a página {-(-y_ // 64)}"); somb[who] = b"".join(e_.values()).ljust(64, b"\xff")
    put("T_STEP", steps); put("T_STEPF", steps4, ba); assert max(len(bp), len(ba)) <= 0x4000, f"tabelas dos lutadores: {len(bp)} e {len(ba)} bytes"; q_ = [lab.get("x") or put("T_SOMB" + w_.upper(), somb[w_]) or lab["T_SOMB" + w_.upper()] for w_ in who4]; put("T_SOMB", b"".join(x.to_bytes(2, "little") for x in q_))
    # ---- HUD sprites
    hud = {}; f = lambda n, ix: hud.__setitem__(n, tile(ix))
    def rows(*c):                                                  # a bar of len(c) lines, as the chip shrinks 16 lines to them
        o = np.zeros((16, 16), "u1")
        for i, v in enumerate(c): o[i * 16 // len(c):] = v
        return o
    f("BRANCO", np.full((16, 16), 1, "u1")); f("VERM", np.full((16, 16), 5, "u1")); f("CIANO", np.full((16, 16), 7, "u1")); f("AMAR", np.full((16, 16), 3, "u1")); f("CHEIO", rows(10, 10, 3, 3, 3, 3, 15, 15)); f("FALTA", rows(4, 5, 5, 5, 5, 5, 5, 6)); f("VAZIO", rows(1, 6, 2, 6, 2, 6, 2, 6, 2, 1)); f("FORCA", rows(1, 7, 7, 7, 8, 8)); f("NIVEL1", rows(10, 13, 13, 13, 13, 11)); f("NIVEL2", rows(1, 10, 3, 3, 3, 15)); f("SUPER", rows(10, 4, 4, 5, 5, 6)); f("FUNDO", rows(12, 8, 11, 8, 11, 8, 11, 12))
    slab = np.full((16, 16), 11, "u1")
    for y in range(16): slab[y, max(4, 16 - max(0, y - 7)) if y > 7 else 16:] = 0
    f("FAIXA", slab)
    def shade(a, top, low, c): m = a == c; ys_ = np.nonzero(m.any(1))[0]; o = a.copy(); mid = (ys_[0] + ys_[-1]) / 2; yy_ = np.arange(len(a))[:, None]; o[m & (yy_ <= mid)] = top; o[m & (yy_ > mid)] = low; return o
    ray = np.zeros((32, 32), "u1")                                  # the slanted sheet behind the clock
    for y in range(27): s_ = round((13 - y) * .3); w0, w1 = (4, 27) if 6 <= y <= 20 else (2, 29); ray[y, max(0, w0 + s_):min(32, w1 + s_)] = 11 if y not in (0, 26) else 8
    small = dict(T="111 010 010 010 010", I="1 1 1 1 1", M="10001 11011 10101 10001 10001", E="111 100 110 100 111", L="100 100 100 100 111", V="10001 10001 01010 01010 00100")
    def tiny(t, w, c, e):                                           # letters of five lines, with an edge
        m = np.zeros((16, w), bool); x = 1
        for l in t: g_ = np.array([[int(v) for v in r_] for r_ in small[l].split()], bool); m[1:6, x:x + g_.shape[1]] = g_; x += g_.shape[1] + 1
        o = np.zeros_like(m); [o.__ior__(np.roll(np.roll(m, a, 0), b, 1)) for a in (-1, 0, 1) for b in (-1, 0, 1)]; return np.where(m, c, np.where(o, e, 0)).astype("u1")
    lab_ = tiny("TIME", 16, 14, 12)[:7]; ray[1:8, 8:24] = np.where(lab_ > 0, lab_, ray[1:8, 8:24]); f("RAIO", ray); f("LEVEL", tiny("LEVEL", 32, 1, 12)); f("PRETO", np.full((16, 16), 2, "u1")); f("AZULZ", np.full((16, 16), 11, "u1")); f("ZDIAG", np.array([[11 if y < 10 and 0 <= x - (22 - 1.4 * y) < 9 or y < 10 and 0 <= x - (22 - 1.4 * y) - .5 < 9 else 0 for x in range(32)] for y in range(16)], "u1")); f("CONTINUA", shade(slanted("CONTINUA?", 11, 64, 16, 1), 10, 4, 1)); f("VENCEU", shade(slanted("VENCEU!", 13, 80, 16, 1), 10, 4, 1)); f("TEMPO", shade(slanted("TEMPO!", 22, 96, 32, 1), 3, 4, 1)); f("EMPATE", shade(slanted("EMPATE", 21, 96, 32, 1), 3, 4, 1))
    yy, xx = np.mgrid[0:16, 0:16]; f("SOMBRA", np.where(((xx - 7.5) / 8) ** 2 + ((yy - 7.5) / 8) ** 2 < 1, 2, 0).astype("u1")); f("HITS", text("HITS", 14, 48, 16, 3)); fire = lambda t, z, w_: shade(slanted(t, z, w_, 32, 1, k=.25), 3, 4, 1); f("KO", fire("K.O.", 27, 80)); f("LUTE", fire("LUTE!", 24, 80)); f("P2", text("2P", 12, 16, 16, 7)); f("CPU", text("CPU", 11, 32, 16, 7))
    def balls(a, b):                                               # rounds won: a ring, or a full one
        y, x = np.mgrid[0:16, 0:16]; o = np.zeros((16, 16), "u1")
        for cx, on in ((3.5, a), (11.5, b)): d = np.hypot(x - cx, (y - 4) * .85); o[d < 3.9] = 1; o[d < 2.7] = 3 if on else 9
        return o
    f("VIT0", balls(0, 0)); f("VIT1E", balls(1, 0)); f("VIT1D", balls(0, 1)); f("VIT2", balls(1, 1))
    for i in "123": f("ROUND" + i, fire("ROUND " + i, 19, 96))
    f("APERTE", text("APERTE UM GOLPE", 14, 128, 16, 1)); f("P1", text("1P", 12, 16, 16, 4))
    names4 = {}
    for w in who4: n = NAME[w]; k = 2 if len(n) < 4 else 4; f("N_" + w.upper(), shade(slanted(n, 12, 16 * k, 16, 1), 10, 4, 1)); names4[w] = k
    at2 = lambda L_: b"".join(bytes([(t[2] // 256) << 4, (t[2] % 256 // 16) << 4 | t[1] // 16]) for t in L_)
    put("T_DIG", at2([tile(text(str(i), 18, 16, 16, 1, 5)) for i in range(10)])); put("T_REL", at2([tile(shade(slanted(str(i), 17, 16, 16, 1, k=.1), 3, 13, 1)) for i in range(10)])); put("T_NIV", at2([tile(shade(slanted(str(i), 17, 16, 16, 1, 12), a_, b_, 1)) for i, (a_, b_) in enumerate(((14, 1), (7, 8), (3, 4), (4, 5)))]))
    def visage(w_):                                                   # 22 x 27 dots of his standing pose, at the right of 32 x 32
        p_ = f"{base}/{cfg['rostos'].get('icones', '-')}"
        if os.path.exists(p_) and w_ in HEADS:
            y_, x_ = HEADS[w_]; a_ = Image.open(p_).convert("RGB").crop((25 * x_ + 2, 25 * y_ + 2, 25 * x_ + 24, 25 * y_ + 24)); on_ = (np.abs(np.array(a_).astype(int) - [96, 96, 128]).max(-1) > 6); f_ = lambda b_: np.array(b_.resize((20, 27), Image.BICUBIC)).astype(float); rgb_ = f_(a_); on_ = f_(Image.fromarray((on_ * 255).astype("u1"))) > 110
            o = np.zeros((32, 32), "u1"); o[:27, 11:31] = np.where(on_, 1 + conv.near(rgb_.reshape(-1, 3), look[w_]).reshape(27, 20), 0)[:, ::-1]; return o
        ix = IX[w_, F4[w_][0]["parado"][0][0][0]][FACEY.get(w_, 0):FACEY.get(w_, 0) + 27, FACES[w_]:FACES[w_] + 22]; o = np.zeros((32, 32), "u1"); o[:len(ix), 10:10 + ix.shape[1]] = ix; return o
    put("T_CARA", at2([tile(visage(w_)) for w_ in who4])); put("T_BARRA", bytes(0 if not i else max(1, round(i * 88 / 192)) for i in range(193))); put("T_VIDA", bytes(0 if not i else max(1, round(i * 85 / 104)) for i in range(105))); sprite = {f"P_{n}": (t[2] % 256 // 16) << 4 | t[1] // 16 for n, t in hud.items()}; sprite.update({f"G_{n}": (t[2] // 256) << 4 for n, t in hud.items()}); fxn = list(cfg["anim"]["fx"])
    pt = lambda n: sprite["P_" + n]; put("T_COMP", bytes([0, pt("FORCA"), pt("FORCA"), round(88 / 3), pt("FORCA"), pt("NIVEL1"), round(176 / 3), pt("NIVEL1"), pt("NIVEL2"), 88, pt("SUPER"), pt("SUPER")])); assert len({sprite["G_" + n] for n in ("FORCA", "NIVEL1", "NIVEL2", "SUPER")}) == 1
    fogo_ = np.array([255, 255, 236]) + np.linspace(0, 1, 12)[:, None] * (np.array([255, 176, 24]) - [255, 255, 236]); blue = np.array([120, 150, 255]) + np.linspace(0, 1, 15)[:, None] * (np.array([8, 8, 72]) - [120, 150, 255]); put("T_RAIOS", conv.q5(arenas.RAMP).astype("u1").tobytes() + conv.q5(fogo_).astype("u1").tobytes()); put("T_AZUL", bytes(3) + conv.q5(blue).astype("u1").tobytes() + bytes(3) + b"\x1f" * 45)
    # ---- "VS" and "WINNER": bank 2 from line 1152 on (the tables of attributes are at 1024)
    def big(n, x, y, ix):
        dots4(2, x, y, ix); sprite["G_" + n] = y // 256 << 4; sprite["P_" + n] = (y % 256 // 16) << 4 | x // 16; return bytes([sprite["G_" + n], sprite["P_" + n]])
    def portrait(w_):                                              # 80 x 107 dots and 15 colours of his own; without the file, the face of his pose three times as large
        o = np.zeros((128, 80), "u1"); p_ = f"{base}/{cfg['rostos'].get(w_, '-')}"
        if os.path.exists(p_):
            im = np.array(Image.open(p_).convert("RGBA")); on = im[..., 3] > 127; c_ = conv.kmeans(im[on][:, :3], 15); ix = np.zeros(on.shape, "u1"); ix[on] = conv.near(im[on][:, :3].astype(float), c_) + 1
        else: ix = np.kron(visage(w_)[:27, 10:], np.ones((3, 3), "u1"))[:, ::-1]; c_ = look[w_]
        ix = ix[:107, :80]; o[107 - len(ix):107, :ix.shape[1]] = ix; q_ = np.zeros((16, 3), "u1"); q_[1:1 + len(c_)] = conv.q5(np.array(c_)); return o, q_.tobytes()
    rs_ = [portrait(w_) for w_ in who4]; put("T_ROSTO", b"".join(big("ROSTO_" + w_.upper(), *[(x_, y_) for y_ in (1152, 1280, 1536, 1664, 1792, 1920) for x_ in (0, 80, 160) if (x_, y_) != (80, 1280)][i], o_) for i, (w_, (o_, _)) in enumerate(zip(who4, rs_)))); put("T_ROSTOP", b"".join(q_ for _, q_ in rs_)); p_ = f"{base}/{cfg['rostos'].get('vs', '-')}"; o = np.zeros((64, 80), "u1")
    if os.path.exists(p_): im = np.array(Image.open(p_).convert("RGBA"))[:64, :80]; on = im[..., 3] > 127; o[:im.shape[0], :im.shape[1]][on] = conv.near(im[on][:, :3].astype(float), vsc := conv.kmeans(im[on][:, :3], 15)) + 1
    else: o = shade(slanted("VS", 54, 80, 64, 1, k=.25), 3, 11, 1); vsc = pal[PSET["fogo"] * 16 + 1:][:15].astype(float) * 255 / 31
    q_ = np.zeros((16, 3), "u1"); q_[1:1 + len(vsc)] = conv.q5(np.array(vsc)); put("T_VSP", q_.tobytes()); big("VS", 80, 1280, o); m_ = slanted("WINNER", 40, 256, 46, 1, 0, k=.2, heavy=9) > 0; assert not m_[:, :48].any() and not m_[:, 208:].any(); o = np.zeros((64, 256), "u1"); o[:46] = np.where(m_, 0, 1); big("WINNER", 0, 1408, o)
    FACE12 = next((ImageFont.truetype(p_, 11) for p_ in ("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf") if os.path.exists(p_)), None) or ImageFont.load_default(12)   # the default one has no accents
    p_ = f"{base}/{cfg['rostos'].get('vitoria', '-')}"; VT = [victory(p_, VICTORY[w_]) if os.path.exists(p_) and w_ in VICTORY else (None, q_[1]) for w_, q_ in zip(who4, rs_)]; q_ = big("VIT", 0, 1920, np.zeros((128, 256), "u1"))
    for i, (d_, c_) in enumerate(VT):                              # without the sheet: the portrait
        if d_ is None: o = np.zeros((128, 256), "u1"); o[:96, 32:112] = rs_[i][0][:96]; VT[i] = ((o[:, 0::2] << 4 | o[:, 1::2]).tobytes(), c_)
    put("T_VITP", b"".join(c_ for _, c_ in VT))
    def phrase(t):
        o = np.zeros((32, 176), "u1")
        for i, l_ in enumerate(t.split("|")): f_ = FACE12; im = Image.new("L", (176, 16)); dr_ = ImageDraw.Draw(im); dr_.fontmode = "1"; dr_.text((2, 1), l_.strip(), fill=255, font=f_); assert ImageDraw.Draw(im).textlength(l_.strip(), font=f_) < 174, l_; o[16 * i:16 * i + 16] = np.array(im) > 110
        return o
    put("T_FRASE", big("FRASE", 0, 1472, np.zeros((32, 176), "u1"))); fr_ = [np.packbits(phrase(PHRASES[w_][k_]), axis=1) for w_ in who4 for k_ in (0, 1)]; assert not any(a[[0, 15, 16, 31]].any() for a in fr_); fr_ = [np.vstack([a[1:15], a[17:31]]) for a in fr_]; fr_ = [a[:, :np.flatnonzero(a.any(0))[-1] + 1] for a in fr_]; FRASES = 0x8000; frb = b""   # a bit a dot, eight bytes at a time, in a bank of their own: FASES.ASM draws the winner's
    fr_ = [np.pad(a, ((0, 0), (0, -a.shape[1] % 8))) for a in fr_]
    for i in range(len(fr_)): frb += (FRASES + 2 * len(fr_) + sum(1 + b_.size for b_ in fr_[:i])).to_bytes(2, "little")
    frb += b"".join(bytes([a.shape[1] // 8]) + a.tobytes() for a in fr_); assert len(frb) <= 0x4000 - 8, f"frases: {len(frb)} bytes"
    put("T_WHO", b"".join((lab["T_P_" + w.upper()]).to_bytes(2, "little") + lab["T_A_" + w.upper()].to_bytes(2, "little") + bytes([sprite["G_N_" + w.upper()], sprite["P_N_" + w.upper()], names4[w], 0, 0, fxn.index("voo_" + w if "voo_" + w in fxn else "voo"), fxn.index("rajada_" + w if "rajada_" + w in fxn else "rajada"), PSET["fogo" if w in ("ken", "sagat") else "fx"], 0, 0, 0, 0]) for w in who4))
    # ---- the stage
    F, rate = cenario.load(f"{base}/{C['cenario']}"); P = [tuple(map(int, p.split(","))) for p in C["telhados"].split()]; line = cenario.roof_line(F[0], P, 4); hor = int(C["horizonte"]); chao = int(C["chao"]); roof = np.where(line < hor - 6, line - 4, line); far, mm = cenario.split(F, roof, hor)
    WW = 512; w = round(F.shape[2] * SX); y = lambda v: round(v * SY); yh, yc = y(hor), y(chao); rs = lambda im, h: np.array(Image.fromarray(im).resize((w, h), Image.BOX), float)
    wide = lambda a: np.concatenate([a, np.repeat(a[:, -1:], WW - w, 1)], 1); farl = [wide(rs(f, yh)) for f in far]; full = wide(rs(F[0], H)); mask = wide((np.array(Image.fromarray(mm.astype("f4")).resize((w, H), Image.BOX)) >= .5)[..., None])[..., 0]; top = int(np.nonzero(mask.any(1))[0][0])
    allp = np.concatenate([f.reshape(-1, 3) for f in farl] + [full.reshape(-1, 3)]).round().astype("u1"); p0, k = STAGE; cols = conv.kmeans(allp, arenas.NC); q = lambda a: (p0 + conv.near(a.reshape(-1, 3), cols).reshape(a.shape[:2])).astype("u1")
    fq = [q(f) for f in farl]; mq = q(full); ch = np.nonzero(np.any([f != fq[0] for f in fq], 0).any(1))[0]; ya = int(ch.max()) + 1; sy = 0; base_ = {}; L0, L1 = V[0].reshape(1024, 256), V[1].reshape(1024, 256)
    def layer(name, a):                                             # bank 0: two halves, one below the other
        nonlocal sy
        base_[name] = sy; L0[sy:sy + len(a)] = a[:, :256]; L0[sy + len(a):sy + 2 * len(a)] = a[:, 256:]; sy += 2 * len(a); assert sy <= 1024
    for i, f_ in enumerate(fq): layer(f"FAR{i}", f_[:ya])
    layer("FARS", fq[0][ya:]); layer("MIDT", np.where(mask[top:yh], mq[top:yh], 0))
    L1[yh:H] = mq[yh:, :256]; L1[256 + yh:256 + H] = mq[yh:, 256:]; p_ = f"{base}/{cfg['telas'].get('super', '-')}"; sf_ = np.load(p_) if os.path.exists(p_) else None       # a picture and what its 12 colours go through
    L1[512:512 + H] = backdrop(0) if sf_ is None else 96 + arenas.NC + sf_["ix"]; L1[768:768 + H] = backdrop(1) if sf_ is None else L1[512:512 + H]; turn = conv.q5(sf_["pal"].transpose(1, 0, 2).astype(float) if sf_ is not None else np.repeat(fogo_[None], 28, 0)).astype("u1").tobytes(); assert len(turn) == 28 * 36
    AR = arenas.read({k_: v for k_, v in cfg["arenas"].items() if os.path.exists(f"{base}/{v.split(';')[0].strip()}")}, base)[:7]
    # ---- the opening, if its video is here
    vid = f"{base}/{C['abertura']}" if "abertura" in C else ""; film = filme.opening(vid, HERE + "/out/abertura.pkl") if os.path.exists(vid) else None
    # ---- the menus: bank 5, lines 0, 256, 512; each picture its own 160 colours, and the stage's three lights
    tl = cfg["telas"]; pth = lambda n: f"{base}/{tl[n]}" if n in tl else None; grounds = []
    for i, a in enumerate((filme.title(film) if film and not (pth("titulo") and os.path.exists(pth("titulo"))) else telas.title(sheets, full, pth("titulo")), None, telas.stages([(C.get("nome", "PATIO"), full)] + [(a["title"], a["full"]) for a in AR], pth("arena")))):
        if a is None: grounds.append(None); continue
        px = np.unique(a.reshape(-1, 3).round().astype("u1"), axis=0); c_ = conv.kmeans(a.reshape(-1, 3).round().astype("u1"), k); V[5].reshape(1024, 256)[256 * i:256 * i + H] = (p0 + conv.near(a.reshape(-1, 3), c_).reshape(H, 256)).astype("u1"); grounds.append(c_)
    def icon(w_):                                                   # 21 x 30 of those the original hides: from the large portrait
        p_ = f"{base}/{cfg['rostos'].get(w_, '-')}"
        if not os.path.exists(p_): return np.full((30, 21, 3), (40, 40, 160.))
        a_ = np.array(Image.open(p_).convert("RGBA").crop((6, 0, 66, 86))); im = np.where(a_[..., 3:] > 127, a_[..., :3], [40, 130, 225]).astype("u1"); a_ = np.array(Image.fromarray(im).resize((21, 30), Image.LANCZOS)).astype(float); a_[[0, -1]] = a_[:, [0, -1]] = (230, 230, 240); return a_
    # ---- the choice of fighters and the ladder: bank 5, lines 256 the wallpaper, 768 its pieces; colours 96-127 and 128-255
    wall, ramp, sh_, on_ = telas.selection(f"{base}/{cfg['telas'].get('selecao', 'folhas/selecao')}", dict(sheets, _icons={ICON[w_]: icon(w_) for w_ in who4 if w_ in ("akuma", "dan", "bison")}), ("U.S.A.", "JAPÃO", "ITÁLIA", "TAILÂNDIA")); V5 = V[5].reshape(1024, 256); V5[256:512] = p0 + np.vstack([wall, wall[:14]]); q_ = conv.kmeans(sh_[on_].round().astype("u1"), 128); V5[768:1024] = 0; V5[768:1024][on_] = p0 + 32 + conv.near(sh_[on_], q_); grounds[1] = np.vstack([ramp[0], q_])
    menus = b"".join(np.vstack([conv.q5(g_), np.zeros((k - len(g_), 3), "u1")]).astype("u1").tobytes() for g_ in grounds); dk_ = np.frombuffer(menus[480:960], "u1").reshape(160, 3); step = lambda t: ramp[int(t)] * (1 - t % 1) + ramp[min(3, int(t) + 1)] * (t % 1); menus = (menus + np.round(dk_ * .42).astype("u1").tobytes()).ljust(2048, b"\0") + b"".join(conv.q5(step(i * 3 / 63.001)).astype("u1").tobytes() for i in range(64)) + turn; coat = lambda c: np.vstack([np.zeros((1, 3), "u1"), conv.q5(c), np.zeros((15 - len(c), 3), "u1")]).astype("u1").tobytes()
    put("T_COR", b"".join(coat(c) for w_ in who4 for c in (look[w_], telas.other(look[w_], w_)))); pal[p0:p0 + len(grounds[0])] = conv.q5(grounds[0])
    fl = filme.build(film, V, pal, grounds[0], V[5].reshape(1024, 256)[:H]) if film else None
    vel = [float(C["vel_cidade"]), float(C["vel_meio"])]; pe = int(C["pes"]); assert pe == arenas.FEET and int(C["faixa"]) == arenas.STRIP; ys, sp_ = arenas.strips(yc, vel[1]); sp = vel + sp_; stg = [arenas.bank(0, yc, len(ys), w, len(fq), rate, cols, sp)] + [a["bank"] for a in AR]
    import sons; put("T_SOM", b""); snd = sons.tables(lab["T_SOM"]); lab.pop("T_SOM"); put("T_SOM", snd); au = sons.build(cfg["sons"], base, names, film=(vid, filme.START["noite1"] / filme.FPS, filme.SOUND, filme.BLANK / 2 / filme.FPS) if film else None, who=who4); ne = len(sons.EFFECTS); put("T_SMPFX", au["fx"] if au else b"\xff" * ne); put("T_VOZ", au["voz"] if au else b"\xff" * (len(who4) * len(names))); put("T_PCM", au["psgptr"] if au else bytes(52)); put("T_NAR", au["nar"] if au else b"\xff" * 9)
    put("T_PAL", pal.tobytes()[:288])
    # ---- what the ROM holds after the two first banks: script and sound (below bank 256), then the VRAM's pages by parts
    pad = lambda d: [d[i:i + 0x4000].ljust(0x4000, b"\0") for i in range(0, len(d), 0x4000)]; ab = []; q = dict(OPL=0, SEQ=0, SELE=0, VSM=0, NAR=0, ABERT=int(bool(fl)), TITY=146 if fl else 176); add = lambda L: (ab.extend(L), 2 + len(ab) - len(L))[1]; RB = sons.CHUNK * sons.RING; mus = b""
    q.update(MENUBANK=add([menus.ljust(0x4000, b"\0")]), MPDARK=0x8000 + 1440, MPRAMP=0x8000 + 2048, MPTURN=0x8000 + 2048 + 64 * 96, SHNEXT=80 * 256 + 200, SHLOCY=190, CODEBANK=add([b""]), FRBANK=add([frb.ljust(0x4000, b"\0")]), POSEBANK=add([bytes(bp).ljust(0x4000, b"\0")]), ANIMBANK=add([bytes(ba).ljust(0x4000, b"\0")]), STAGEBANK=add([arenas.dark(b) for b in stg]))
    if fl: q.update(SCRBANK=add(fl["script"]), PIECEBANK=add([fl["pieces"]])); put("T_PLANE", fl["planes"]); pb = add(fl["pals"]); ab[q["SCRBANK"] - 2:q["SCRBANK"] - 2 + len(fl["script"])] = [filme.fixpal(b, pb) for b in fl["script"]]
    if au:
        ia, ib = pad(au["big"]["data"]), pad(au["small"]["data"]); PB = sons.CHUNK * sons.PERBANK; n128 = lambda d: -(-len(d) // 512) * 4
        q.update(OPL=1, NAR=int(au["nar"][0] != 255), IMGBANK=add(ia), IMGBANKB=add(ib), OLEFT=n128(au["big"]["data"]), OLEFTB=n128(au["small"]["data"]), OLEFT128=min(n128(au["small"]["data"]), (0x1F000 - RB) // 512 * 4), SFNLO=au["big"]["lo"], SFNHI=au["big"]["hi"], SFNLOB=au["small"]["lo"], SFNHIB=au["small"]["hi"], NWAVE=au["n"], NWAVE128=au["n128"], PCMBANK=add(pad(au["psg"])), NRING=sons.RING, RINGLO=sons.HEAD)
        for d, ni in ((au["music"], au["ni"]), (au["music2"] or bytes(sons.CHUNK), max(0, len(au["music2"]) // sons.CHUNK - 1))):   # a track: where it begins, and where it goes on
            m0 = add([d[i:i + PB].ljust(0x4000, b"\0") for i in range(0, len(d), PB)]); n = len(d) // sons.CHUNK; at = lambda c, left: bytes([m0 + c // sons.PERBANK]) + (0x8000 + c % sons.PERBANK * sons.CHUNK).to_bytes(2, "little") + bytes([sons.PERBANK - c % sons.PERBANK]) + left.to_bytes(2, "little"); mus += at(0, n) + at(ni, n - ni)
        put("T_MUS", mus)
        import musicas; F_ = [(w_, f"{base}/{cfg['musicas'][w_]}") for w_ in (*who4, "vs", "selecao") if os.path.exists(f"{base}/{cfg['musicas'].get(w_, '')}") and w_ in cfg["musicas"]]
        if F_:                                                      # the songs of notes: their instruments go after the voices
            mb = -(-(RB + n128(au["big"]["data"]) * 128) // 512) * 512; sg = musicas.build(F_, 508 * 1024 - mb, 0x200000 + mb, ("vs",)); pg = lambda a: bytes([p0 + (a >> 14)]) + (0x8000 + (a & 0x3FFF)).to_bytes(2, "little"); hb = b"".join(sg["songs"][w_]["heads"] for w_, _ in F_); p0 = add(pad(hb + sg["pool"])); th = {}; ram = lambda a: (0x200000 + a).to_bytes(3, "big")
            for i, (w_, _) in enumerate(F_):
                s_ = sg["songs"][w_]; m0 = add(s_["pages"]); at = lambda x: bytes([m0 + x[0]]) + (0x8000 + x[1]).to_bytes(2, "little"); t_ = at((0, 0)) + at(s_["loop"]) + bytes([1]) + pg(512 * i) + ram(musicas.HEADS); x = mb; c_ = b""
                for k_, (o_, n_) in enumerate(s_["pieces"]):
                    u_ = bytes([n_]) + pg(len(hb) + o_) + ram(x); x += 512 * n_
                    if k_ < s_["own"]: c_ += u_
                    else: t_ += u_
                if w_ == "vs": put("T_VSM", t_[:6]); q["VSM"] = 1; assert len(s_["pieces"]) <= s_["own"]; continue
                if w_ == "selecao": q["SELE"] = 1
                if i == len(F_) - 1: put("T_COMUM", c_ + (t_[6:] if w_ == "selecao" else b"") + b"\0")
                assert x <= 508 * 1024; th[w_] = put(f"T_TEMA_{w_.upper()}", t_ + b"\0") or lab[f"T_TEMA_{w_.upper()}"]
            pickle.dump(dict(voices=au["big"]["data"], skip=(sons.HEAD, RB), base=mb, songs=sg), open(out + "/opl4.pkl", "wb"))          # (testar_opl4.py)
            put("T_THEME", b"".join(th.get(w_, 0).to_bytes(2, "little") for w_ in (*who4, "selecao"))); q["SEQ"] = 1
            print(f"temas: {len(sg['pool']) // 1024} KB de instrumentos, {sg['shared'] // 1024} KB comuns, " + ", ".join(f"{w_} {s_['size'] // 1024} KB na memória e {sum(len(p) for p in s_['pages']) // 1024} KB de notas" for w_, s_ in sg["songs"].items()))
    assert 2 + len(ab) <= 256, "som e roteiro passam do banco 255"
    live = [k for k in range(256) if V.reshape(256, -1)[k].any()]; inb = lambda *b: [k for k in live if k >> 4 in b]; nine = lambda *n: [k for k in live if k >> 4 in (8, 9) and any((k >> 4, k % 16 // 4) == filme.PAGE[x] for x in n)]
    one = inb(1)
    SEGS = [inb(6) + nine("noite"), [k for k in inb(2) if k < 40] + [k for k in one if k & 8], [], [], [], [], [], [], inb(7) + nine("faixas"), nine("rosa", "golpe", "alfa", "final"), inb(5), inb(0) + [k for k in one if not k & 8], [k for k in inb(2) if k > 40]]; assert sorted(sum(SEGS, [])) == live, "páginas sem parte"; ent = b""
    # a page: as it is, in a bank of its own, or packed (lz.py), several to a bank. Unpacking takes three times as long, so
    # what the opening needs on time stays as it is: parts 0 to 10, its fighters' first poses and the first pictures of its two stages
    PACK = "--inteira" not in sys.argv; CP = 0xFFFF; dm2 = [v.split(";")[0].split()[2] for v in cfg["demo"].values()] if fl else []; want = [(V.reshape(256, -1)[k].tobytes(), k, i < 11) for i, L_ in enumerate(SEGS) for k in L_]; FP = {w: [(PV[w][128 * p:128 * p + 128].tobytes(), p, fl and p < first[w]) for p in range(32) if p < first[w] or PV[w][128 * p:128 * p + 128].any()] for w in who4}
    for w_ in who4: want += FP[w_]
    want += [(d_, 47, False) for d_, _ in VT]
    for a in AR: want += [(d, k, a["name"] in dm2 and k < 8 or k >= 16) for k, d in a["pages"]]          # (and what moves, which loads during the fight)
    raw = {d for d, _, r_ in want if d and r_}; soft = list(dict.fromkeys(d for d, _, _ in want if d and d not in raw)); pk = PACK and lz.pack(soft) or [b""] * len(soft); small = {d: p for d, p in zip(soft, pk) if p and len(p) < 0x3000}; room = []; same = {}; short = lambda d: 0 if any(d[5120:]) else 0x8000
    for d in sorted(small, key=lambda d: -len(small[d])):          # the fullest bank with room for it
        p = small[d]; b = min((b for b in room if len(b[1]) + len(p) <= 0x4000), key=lambda b: 0x4000 - len(b[1]), default=None)
        if b is None: b = [None, bytearray()]; room.append(b)
        same[d] = (b, len(b[1])); b[1].extend(p)
    for b in room: b[0] = add([bytes(b[1]).ljust(0x4000, b"\0")])
    def entry(d, k):
        if d is None: return CP.to_bytes(2, "little") + bytes([k, 0, 0])
        if d in small: b, at_ = same[d]; w_ = b[0] | 0x4000 | short(d)
        else: at_ = 0; w_ = same.setdefault(d, None) or add([d]) | short(d); same[d] = w_
        return w_.to_bytes(2, "little") + bytes([k]) + (0x8000 + at_).to_bytes(2, "little")
    heads = []
    for L_ in SEGS: heads.append((len(L_), len(ent))); ent += b"".join(entry(V.reshape(256, -1)[k].tobytes(), k) for k in L_)
    sheads = [(0, 0)]
    for a in AR: sheads.append((len(a["pages"]), len(ent))); ent += b"".join(entry(d, k) for k, d in a["pages"])
    print(f"compactadas: {len(small)} páginas, {len(small) * 16} KB em {len(room) * 16} KB; inteiras: {len(same) - len(small)}")
    fheads = []
    for w_ in who4: fheads.append((len(FP[w_]), len(ent), len(FP[w_]) - first[w_])); ent += b"".join(entry(d, k) for d, k, _ in FP[w_])
    q["VITLO"] = len(ent); ent += b"".join(entry(d_, 47) for d_, _ in VT)
    put("T_LOAD", ent); q["VITLO"] += lab["T_LOAD"]; put("T_FACE", bytes(face[w_] for w_ in who4)); put("T_FLOAD", b"".join(bytes([n]) + (lab["T_LOAD"] + o_).to_bytes(2, "little") + bytes([s_]) for n, o_, s_ in fheads)); hd = lambda L_: b"".join(bytes([n]) + (lab["T_LOAD"] + o_).to_bytes(2, "little") + b"\0" for n, o_ in L_); put("T_SEG", hd(heads)); put("T_STAGE", hd(sheads)); q["NSEG"] = len(SEGS); assert all(len(L_) < 256 for L_ in SEGS); print("partes (páginas de 16 KB):", [len(L_) for L_ in SEGS], "arenas:", [sum(d is not None for _, d in a["pages"]) for a in AR])
    if fl: put("T_DEMO", filme.demos(cfg["demo"], names, 0x8000 + len(b1), {w: i for i, w in enumerate(who4)}, {n: i for i, n in enumerate(["patio"] + [a["name"] for a in AR])}))
    assert len(b1) <= 0x4000, f"tabelas: {len(b1)} bytes"
    at_ = lambda w_: who4.index(w_) if w_ in who4 else 255; sub = lambda i, w_: next(at_(x) for x in ("dan", "ryu", "ken", "charlie") if x in who4 and x != w_); L8 = [(s_ if s_ < len(stg) else 0, at_(w_) if w_ in who4 else [at_("ryu"), at_("ken")][i % 2] if "ken" in who4 else 0, sub(i, w_)) for T_ in LADDER for i, (s_, w_) in enumerate(T_)]
    q.update({f"QUEM{i}": at_(w_) for i, w_ in enumerate(GRID)}, **{f"CASA{i}": GRID.index(who4[i]) if i < len(who4) else 0 for i in range(13)}, **{f"ICO{i}": ICON[who4[i]] if i < len(who4) else 8 for i in range(13)}, **{f"FA{i}{x}": v for i, t in enumerate(L8) for x, v in zip("ABC", t)})
    eq = dict(**q, FRASES=FRASES, NSOMB=8, NWHO=len(who4), NSTAGE=len(stg), **{f"{n}{i + 1}": v for i, t in enumerate(telas.BOX) for n, v in zip(("BX", "BY", "BW", "BH"), t)}, **{f"{n}{i + 1}": v for i, t in enumerate(telas.THUMB) for n, v in zip(("AX", "AY", "AW", "AH"), t)}, NANIMS=len(names), FEET=pe, STRIP=arenas.STRIP, YH=yh, YA=ya, MTOP=top, **{"AN_" + n.upper(): i for i, n in enumerate(names)}, **{"FX_" + n.upper(): i for i, n in enumerate(cfg["anim"]["fx"])}, **sprite, **{"S_" + n: v for n, v in base_.items()}, **{"SN_" + n.upper(): i + 1 for i, n in enumerate(sons.EFFECTS)}, **{"PS_" + n.upper(): v for n, v in PSET.items()}, **lab)
    os.makedirs(HERE + "/out/inc", exist_ok=True)
    for port in ("98", "88"):
        open(HERE + "/out/inc/luta_equ.asm", "w").write(f"PORT_BASE: equ 0x{port}\n" + "".join(f"{k}: equ {v}\n" for k, v in eq.items())); r = subprocess.run(["z80asm", "-o", out + "/b0.bin", "--label=" + out + "/labels.txt", "luta.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        open(HERE + "/out/inc/labels.txt", "w").write(open(out + "/labels.txt").read())
        r = subprocess.run(["z80asm", "-o", out + "/b2.bin", "--label=" + out + "/fases.txt", "fases.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        ab[q["CODEBANK"] - 2] = open(out + "/b2.bin", "rb").read(); assert len(ab[q["CODEBANK"] - 2]) == 0x4000
        rom = open(out + "/b0.bin", "rb").read(); assert len(rom) == 0x4000; rom += bytes(b1).ljust(0x4000, b"\0") + b"".join(ab); assert len(rom) <= 1 << 26, "a ROM passaria de 64 MB, o limite do ASCII16-X"; size = 1 << (len(rom) - 1).bit_length(); open(f"{out}/LUTA_{port}.ROM", "wb").write(rom.ljust(size, b"\xff"))
    np.savez_compressed(out + "/arenas.npz", **{f"i{i}_{k_}": x for i, a in enumerate(AR, 1) for k_, x in enumerate(a["idx"])}); json.dump(dict(eq, names=names, ys=[ys] + [a["ys"] for a in AR], nome=[NAME[w_] for w_ in who4], quem=[w_.upper() for w_ in who4], cam=[w - 256] + [min(255, a["w"] - 256) for a in AR], sprites=sprite), open(out + "/luta.json", "w")); np.save(out + "/pal.npy", pal); V.tofile(out + "/vram.bin"); np.savez_compressed(out + "/poses.npz", **{str(i): PV[w_] for i, w_ in enumerate(who4)}); np.savez_compressed(out + "/vitoria.npz", vit=np.array([np.frombuffer(d_, "u1") for d_, _ in VT]), frase=np.array([phrase(PHRASES[w_][k_]) for w_ in who4 for k_ in (0, 1)])); open(out + "/b1.bin", "wb").write(b1); open(out + "/bp.bin", "wb").write(bp); open(out + "/ba.bin", "wb").write(ba); fl and pickle.dump(dict(steps=fl["steps"], blanks=fl["blanks"], base=pal[:96], cols=grounds[0]), open(out + "/filme.pkl", "wb"))
    print(f"{len(stg)} arenas; tabelas {len(b1)}, {len(bp)} e {len(ba)} bytes; ROM: {len(rom) / 1024:.0f} de {size // 1024} KB" + (f"; abertura: {fl['tiles']} desenhos, até {fl['most']} sprites, roteiro {len(fl['script'])} e paletas {len(fl['pals'])} bancos" if fl else ""))


if __name__ == "__main__":
    main()
