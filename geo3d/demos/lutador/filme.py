# SPDX-License-Identifier: MIT
"""The opening taken apart by abertura.py -> what abertura.asm plays: sprite sheets, pictures,
palettes and a script of one record a blank. Loads in parts: see SEGS in luta.py."""
import os, pickle
import numpy as np
import conv
W, H = 256, 212
FPS, BLANK = 29.814, 59.923                                          # pictures a second of the video, blanks of the V9968
FIRST = 352                                                         # the video's picture at step 0
START = dict(capcom=352, noite1=458, luta1=506, noite2=631, luta2=679, raio=805, rosa=931)
SHEET = dict(capcom=6, noite1=6, noite2=6, raio=7, rosa=7)          # the bank of each scene's sprites
PLANE = {None: (8, 0x3F, 2), "rosa": (8, 0x3F, 3), "alfa": (8, 0x7F, 3), "noite": (9, 0x1F, 2), "faixas": (9, 0x3F, 2), "golpe": (9, 0x5F, 2), "final": (9, 0x7F, 2)}   # bank, R#2, R#25
PAGE = {"rosa": (8, 0), "alfa": (8, 2), "noite": (9, 0), "faixas": (9, 1), "golpe": (9, 2), "final": (9, 3)}; BLACKS = ((8, 1), (8, 3))
SOUND = 39.6                                                        # where its music ends, in seconds
END = 200                                                           # blanks the title waits inside the script, music going on


def opening(video, cache):
    """abertura.Opening, kept in out/ while neither the video nor the program changes."""
    import abertura
    src = [video, abertura.__file__, conv.__file__]; key = [(os.path.getmtime(f), os.path.getsize(f)) for f in src]
    if os.path.exists(cache):
        k, o = pickle.load(open(cache, "rb"))
        if k == key: return o
    o = abertura.Opening(video); o.a = o.c = None; pickle.dump((key, o), open(cache, "wb")); return o


def title(o):
    """The last picture, without the words our own take the place of."""
    a = o.final.copy(); t = np.linspace(0, 1, 82)[None, :, None]; a[146:163, 87:169] = a[146:163, 87:88] * (1 - t) + a[146:163, 168:169] * t; return a


class Sheet:
    """Tiles 16 dots wide in a bank: 16 columns x 128 rows of 16 lines, without the page of the attributes."""
    def __init__(s, L): s.L = L; s.g = np.zeros((128, 16), bool); s.g[64:72] = 1; s.has = {}
    def put(s, t):
        k = t.tobytes()
        if k in s.has: return s.has[k]
        n = t.shape[0] // 16
        for y in range(0, 129 - n):
            if y % 16 + n > 16: continue
            x = np.nonzero(~s.g[y:y + n].any(0))[0]
            if len(x): x = int(x[0]); s.g[y:y + n, x] = 1; s.L[y * 16:(y + n) * 16, x * 8:x * 8 + 8] = t[:, 0::2] << 4 | t[:, 1::2]; s.has[k] = ((y // 16) << 4, y % 16 << 4 | x); return s.has[k]
        raise SystemExit("folha da abertura cheia")


def cut(ix):
    """A piece -> (dx, dy, height, dots): columns of 16, each only as high as it needs."""
    o = []
    for x in range(0, ix.shape[1], 16):
        c = ix[:, x:x + 16]; c = np.pad(c, ((0, 0), (0, 16 - c.shape[1]))); r = np.nonzero(c.any(1))[0]
        if not len(r): continue
        y, e = int(r[0]), int(r[-1]) + 1
        while y < e:
            n = e - y; h = next(k for k in (128, 64, 32, 16) if k <= n or k == 16)
            if h < n <= 2 * h <= 128 and 2 * h - n < 16: h *= 2
            t = c[y:y + h]; o.append((x, y, h, np.pad(t, ((0, h - len(t)), (0, 0))))); y += h
    return o


def split(o, two): return ((o + 7) // 8 & (63 if two else 31), -o & 7)


def build(o, V, base, cols, final):
    """Fills banks 6 to 9 of V. base: the game's first 96 colours; cols, final: the title's colours and picture.
    -> dict: script (banks), pieces (bytes), palettes (banks), planes (bytes), steps (for the tests)"""
    for n, (b, p) in PAGE.items():
        a = final if n == "final" else o.planes[n]; V[b].reshape(1024, 256)[p * 256:p * 256 + len(a)] = a
    S = {b: Sheet(V[b].reshape(2048, 128)) for b in (6, 7)}; solid = {b: [S[b].put(np.full((16, 16), c, "u1")) for c in (1, 2)] for b in S}; where = {}
    for n, st in o.scenes:
        if isinstance(st, int): continue
        for d in st:
            for e in d["draw"]:
                if e[0] != "bar": where.setdefault(e[0], SHEET[n]); assert where[e[0]] == SHEET[n], (n, e)
    tiles = {k: [] for k in range(len(o.pieces))}; todo = sorted(((n != "capcom", -h, k, x, y) for k, (n, ix) in enumerate(o.pieces) if k in where for x, y, h, t in cut(ix)))
    got = {(k, x, y): t for k, (n, ix) in enumerate(o.pieces) if k in where for x, y, h, t in cut(ix)}
    for _, h, k, x, y in todo: pg, pt = S[where[k]].put(got[k, x, y]); tiles[k].append(bytes([x, y, (-h // 16).bit_length() - 1 << 6, -h, pg, pt]))
    body = b""; ptr = b""
    for k, (_, ix) in enumerate(o.pieces): ptr += (0x8000 + 2 * len(o.pieces) + len(body)).to_bytes(2, "little"); body += bytes([(ix.shape[1] - 16) & 255, len(tiles[k])]) + b"".join(tiles[k])
    pals = [conv.q5(np.asarray(p)).astype("u1") for p in o.pal]; f = np.zeros((256, 3), "u1"); f[:96] = base[:96]; f[96:96 + len(cols)] = conv.q5(cols); pals.append(f); uniq = {}; pno = [uniq.setdefault(p.tobytes(), len(uniq)) for p in pals]
    names = [None] + [n for n in PLANE if n]; used = {n: np.unique(o.planes[n]) if n in o.planes else np.arange(96, 256) if n == "final" else np.array([0]) for n in names}; used["alfa"] = np.union1d(used["alfa"], [0]); used["rosa"] = np.union1d(used["rosa"], [0])
    recs = []; steps = []; cur = None; t = 0
    def rec(d, sheet):
        nonlocal cur
        two = PLANE[d["plane"]][2] == 3; s = d.get("scroll", [(0, 0)]); a = split(int(s[0][1]), two); line, b = (s[1][0] - 2, split(int(s[1][1]), two)) if len(s) > 1 else (255, a); P = pals[d["pal"]]; u = set(used[d["plane"]].tolist()) | {0}; D = b""; n = 0
        for e in d["draw"]:
            if e[0] == "bar":
                _, x, y, w, h, c, lv = e; pg, pt = solid[sheet][c - 1]; assert w == 256 and x == 0; u.add(c)
                for q in (0, 128): D += bytes([255, (y - 1) & 255, (y - 1) >> 8 & 3, h, lv << 6, q, pg, 128, pt])
                n += 2
            else: k, x, y, st, mi, tp = e; D += bytes([k, st | mi << 4 | tp << 6]) + int(x).to_bytes(2, "little", signed=True) + int(y - 1).to_bytes(2, "little", signed=True); u |= {16 * st + i for i in range(1, 16)}; n += 1
        k = np.array(sorted(u)); ch = k if cur is None else k[(P[k] != cur[k]).any(1)]; pl = bytes(6)
        if len(ch):
            i0, i1 = (0, 255) if cur is None else (int(ch[0]), int(ch[-1])); cur = P.copy() if cur is None else cur.copy(); cur[i0:i1 + 1] = P[i0:i1 + 1]; q = pno[d["pal"]]; pl = bytes([1 + q // 21]) + (0x8000 + q % 21 * 768).to_bytes(2, "little") + bytes([i0, (i1 - i0 + 1) & 255, 0])
        r = bytes([0, 0, names.index(d["plane"]) | sheet << 4, d.get("vy", 0) & 255, *a, line, *b]) + pl[:5] + bytes([n]) + D; recs.append(bytes([len(r)]) + r[1:]); assert len(r) < 256; steps.append((t, d, len(recs) - 1))
    com = lambda *a: recs.append(bytes([1 + len(a), *a]))
    # the script. 1 n b: parts 0 to n-1 are loaded, the last but for b pages; 2: the music; 3 n lo hi: fight n for so many blanks; 4: the title
    for n, st in o.scenes:
        at = 2 * (START[n] - FIRST)
        while t < at: rec(dict(plane=None, pal=lastpal, draw=[]), 6 if n in ("noite1", "luta1", "noite2", "luta2") else 7); t += 1
        if n == "noite1": com(2)
        if n == "raio": com(1, 9, 0)
        if n == "rosa": com(1, 10, 0)
        if isinstance(st, int): com(1, 5 if n == "luta1" else 8, 0); com(3, "luta1 luta2".split().index(n), st & 255, st >> 8); t += st; cur = None; lastpal = 0; continue
        for i, d in enumerate(st):
            if n == "capcom" and i == 21: com(1, 5, 0)
            rec(d, SHEET[n]); t += 1; lastpal = d["pal"]
    for i in range(END): rec(dict(plane="final", pal=len(pals) - 1, draw=[]), 7); t += 1
    com(4); banks = [b""]
    for r in recs:
        if len(banks[-1]) + len(r) > 0x3FFF: banks.append(b"")
        banks[-1] += r
    U = list(uniq); return dict(script=[b.ljust(0x4000, b"\0") for b in banks], pieces=(ptr + body).ljust(0x4000, b"\0"), pals=[b"".join(U[i:i + 21]).ljust(0x4000, b"\0") for i in range(0, len(U), 21)], planes=b"".join(bytes([PLANE[n][0], *PLANE[n][1:]]) for n in names), steps=steps, blanks=t, npieces=len(o.pieces), nbody=len(ptr + body), tiles=sum(map(len, tiles.values())), most=max(sum(1 if e[0] == "bar" else 0 for e in d["draw"]) * 2 + sum(len(tiles[e[0]]) for e in d["draw"] if e[0] != "bar") for _, d, _ in steps))


def fixpal(bank, first):
    """The script's palettes are counted from 1: now from the ROM bank FIRST."""
    b = bytearray(bank); i = 0
    while i < len(b) and b[i]:
        if b[i + 1] == 0 and b[i + 9]: b[i + 9] += first - 1
        i += b[i]
    return bytes(b)


KEYS = dict(e=(0, 1), d=(0, 2), c=(0, 4), b=(0, 8), soco=(1, 1), chute=(1, 2), soco_forte=(1, 4), chute_forte=(1, 8), hadouken=(1, 16), shoryuken=(1, 32), tatsumaki=(1, 64), super=(1, 128))


def moves(cfg):
    """The animations each fighter of the [demo] lines may show: their poses load first."""
    o = {}
    for v in cfg.values():
        head, *ev = [x.split() for x in v.split(";")]
        for i in (0, 1): k = set(w for e in ev for w in e[1 + i].split("+")); o.setdefault(head[i], set("parado frente tras abaixar levantar pulo mortal dano queda defesa defesa_baixa bloqueio bloqueio_baixo vitoria".split())).update((k & set(KEYS) - set("edcb")) | ({"rasteira", "soco_baixo"} if "b" in k and k & {"soco", "chute"} else set()))
    return o


def demos(cfg, names, org, who, where):
    """[demo] lines: 'luta1: ryu ken patio; 0 - e; 30 - e+c ...' = who, who, stage; then blank, keys of one, keys of the other."""
    ptr = b""; body = b""; L = ("luta1", "luta2")
    for n in L:
        head, *ev = [x.split() for x in cfg.get(n, "ryu ken patio").split(";")]; ptr += (org + 2 * len(L) + len(body)).to_bytes(2, "little"); body += bytes([who.get(head[0], 0), who.get(head[1], 1), where.get(head[2], 0)])
        for t, *k in ev:
            body += bytes([int(t)])
            for one in k:
                v = [0, 0]
                for w in one.split("+"):
                    if w != "-": v[KEYS[w][0]] |= KEYS[w][1]
                body += bytes(v)
        body += b"\xff"
    return ptr + body
