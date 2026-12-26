#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""patio.cfg + PNGs -> out/PATIO_98.ROM and out/PATIO_88.ROM (V9968 at ports 98h and 88h)."""
import configparser, functools, os, subprocess, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + "/out"; H, MID = 212, 128


def load(p, w=None, hs=(1, 212)):
    q = os.path.join(HERE, p)
    if not os.path.exists(q): sys.exit(f"não achei {p}")
    a = np.array(Image.open(q).convert("RGBA"))
    if w and a.shape[1] != w: sys.exit(f"{p}: tem {a.shape[1]} de largura; precisa ter {w}")
    if not hs[0] <= a.shape[0] <= hs[1]: sys.exit(f"{p}: tem {a.shape[0]} de altura; precisa ter de {hs[0]} a {hs[1]}")
    return a


def quantise(L):
    """All the layers together -> 254 colours of 15 bits; 0 is transparent (and black), 1 is black."""
    px = np.concatenate([a[a[..., 3] > 127][:, :3] for a in L.values()]); n = len(px); side = -(-n // 1024); im = np.resize(px, (side, 1024, 3)); q = Image.fromarray(im).quantize(254, Image.MEDIANCUT, kmeans=3)
    cols = np.array(q.getpalette()[:762], "u1").reshape(-1, 3); cols = np.concatenate([np.zeros((254 - len(cols), 3), "u1"), cols]); pal = np.zeros((256, 3), "u1"); pal[2:] = np.round(cols.astype(float) * 31 / 255); real = pal.astype(float) * 255 / 31
    def index(a):
        u, i = np.unique(a[..., :3].reshape(-1, 3), axis=0, return_inverse=True); near = np.concatenate([((c[:, None].astype(float) - real[None, 1:]) ** 2).sum(-1).argmin(1) + 1 for c in np.array_split(u, max(1, len(u) // 4096))]); return np.where(a[..., 3] > 127, near[i.reshape(-1)].reshape(a.shape[:2]), 0).astype("u1")
    return pal, {k: index(a) for k, a in L.items()}


def boxes(a, cost=700, solid=.6, G=8):
    """A picture with holes -> rectangles x, y, w, h, solid: all that is drawn, in the pieces that
    the VDP copies soonest. A command is worth `cost` dots; a dot of a piece without holes, which
    needs no test, `solid` of one. Pieces do not cross the column 256."""
    H_, W_ = a.shape; m = a > 0; out = []
    for x0 in range(0, W_, 256):
        q = m[:, x0:x0 + 256]; h, w = -(-H_ // G), -(-q.shape[1] // G); pad = np.zeros((h * G, w * G), int); pad[:H_, :q.shape[1]] = q; inside = np.zeros_like(pad); inside[:H_, :q.shape[1]] = 1
        s, t = (np.pad(v.reshape(h, G, w, G).sum((1, 3)).cumsum(0).cumsum(1), ((1, 0), (1, 0))).tolist() for v in (pad, inside)); n = lambda s, y, x, Y, X: s[Y][X] - s[y][X] - s[Y][x] + s[y][x]
        @functools.lru_cache(None)
        def best(y, x, Y, X):
            if not n(s, y, x, Y, X): return 0, ()
            while not n(s, y, x, y + 1, X): y += 1
            while not n(s, Y - 1, x, Y, X): Y -= 1
            while not n(s, y, x, Y, x + 1): x += 1
            while not n(s, y, X - 1, Y, X): X -= 1
            area = n(t, y, x, Y, X); full = n(s, y, x, Y, X) == area; r = cost + area * (solid if full else 1), ((y, x, Y, X, full),)
            if full or area < cost: return r
            for k in range(y + 1, Y):
                u = best(y, x, k, X)
                if u[0] < r[0]:
                    v = best(k, x, Y, X)
                    if u[0] + v[0] < r[0]: r = u[0] + v[0], u[1] + v[1]
            for k in range(x + 1, X):
                u = best(y, x, Y, k)
                if u[0] < r[0]:
                    v = best(y, k, Y, X)
                    if u[0] + v[0] < r[0]: r = u[0] + v[0], u[1] + v[1]
            return r
        for y, x, Y, X, full in best(0, 0, h, w)[1]:
            b = q[y * G:Y * G, x * G:X * G]; r, c = np.flatnonzero(b.any(1)), np.flatnonzero(b.any(0)); out.append((x0 + x * G + int(c[0]), y * G + int(r[0]), int(c[-1] - c[0]) + 1, int(r[-1] - r[0]) + 1, full))
    return out


def full(a):
    """The first line of the lines at the bottom that have no hole at all."""
    k = a.shape[0]
    while k and (a[k - 1] > 0).all(): k -= 1
    return k


def build():
    cfg = configparser.ConfigParser(inline_comment_prefixes=(";",)); cfg.read(HERE + "/patio.cfg", encoding="utf-8"); P = cfg["planos"]; v = cfg["chao"]; far, near, pan = cfg["trem_longe"], cfg["trem"], cfg["painel"]
    floor = load(v["arquivo"], 512, (20, 100)); n = floor.shape[0]; hz = H - n; names = list(P); part = {}; L = {"chao": floor}
    for k in names:
        f, y, s = [x.strip() for x in P[k].split(",")]; part[k] = int(y), float(s); L[k] = load(f, 512, (1, hz - int(y)))
    for q, t in ((far, "trem_longe"), (near, "trem")):
        if q["depois_de"] not in names: sys.exit(f"{t}: depois_de precisa ser um dos planos")
    L["longe"] = load(far["arquivo"], None, (1, 100)); files = [x.strip() for x in near["arquivos"].split(",")]
    for i, f in enumerate(files): L[f"carro{i + 1}"] = load(f, None, (1, 128))
    for k in L:
        if L[k].shape[1] > 256 and k not in part and k != "chao": sys.exit(f"{k}: no máximo 256 de largura")
    L["painel"] = load(pan["arquivo"], 256, (12, 12)); L["algarismos"] = load(pan["algarismos"], 80, (12, 12)); pal, ix = quantise(L)
    feet, strip, wide, s88 = v.getint("linha_dos_pes") - hz, v.getint("faixa"), v.getint("faixa_larga"), v.getint("faixa_88"); v0 = v.getfloat("comeca")
    if min(strip, wide, s88) < 2 or n > 42 * min(strip, wide, s88): sys.exit("faixa: no mínimo 2, e no máximo 42 faixas no chão")
    fast = max([v0 + (1 - v0) * (n - 1) / feet] + [s for _, s in part.values()]); reach = min(118, int(127 / fast)); c0, c1 = MID - reach, MID + reach; off = lambda c, s: int(np.floor(MID + (c - MID) * s + .5)); cams = [min(c1, max(c0, c)) for c in range(256)]
    # the sources: banks 0 and 2 of the VRAM
    src = {0: np.zeros((1024, 256), "u1"), 2: np.zeros((1024, 256), "u1")}; top = {0: 0, 2: 0}; at = {}
    def put(name, a, b):
        y = top[b]
        if y + a.shape[0] > 1024: sys.exit(f"{name}: as imagens não cabem no banco {b} da VRAM")
        src[b][y:y + a.shape[0], :a.shape[1]] = a; at[name] = b, y; top[b] = y + a.shape[0]
    put("painel", ix["painel"], 0); put("algarismos", ix["algarismos"], 0)
    for k in names: put(k, np.concatenate([ix[k][:, :256], ix[k][:, 256:]]), 0)
    for k in [k for k in ix if k == "longe" or k.startswith("carro")]: put(k, ix[k], 2)
    # what is drawn, back to front: (layer, object, x, bank, copy or see through, y, height, width, source x, source line)
    E = []; model = []; order = {k: i for i, k in enumerate(names)}; area = [0, 0]
    def item(lay, ob, x, b, op, y, h, w, sx, sl):
        if h > 0 and w > 0: E.append((lay | ob << 4, x, 0x10 | b, op, y, h, w, sx, sl)); area[op == 0x98] += h * min(w, 256) // (2 if ob == 0 else 1)
    for i, k in enumerate(names):
        a, (y, s) = ix[k], part[k]; h = a.shape[0]; last = h; f = full(a); model.append((k, y, i, 0, 0))
        while last and any(part[q][0] + full(ix[q]) <= y + last - 1 < part[q][0] + ix[q].shape[0] for q in names[i + 1:]): last -= 1            # hidden by what comes in front
        for x, t, w, u, full_ in boxes(a[:last]) if last else []: item(i, 0, x, at[k][0], 0xD0 if full_ else 0x98, y + t, u, w, x & 255, at[k][1] + t + (h if x > 255 else 0))
        if k == far["depois_de"]: a = ix["longe"]; [item(len(names), 1, x, 2, 0xD0 if f_ else 0x98, far.getint("y") + t, u, w, x, at["longe"][1] + t) for x, t, w, u, f_ in boxes(a, 9999)]; model.append(("longe", far.getint("y"), len(names), 1, 0))
        if k == near["depois_de"]:
            for j, c in enumerate(int(x) for x in near["composicao"].split(",")):
                a = ix[f"carro{c}"]; dx = -j * near.getint("distancia"); [item(i, 2, dx + x & 0xFFFF, 2, 0xD0 if f_ else 0x98, near.getint("y") + t, u, w, x, at[f"carro{c}"][1] + t) for x, t, w, u, f_ in boxes(a, 2400)]; model.append((f"carro{c}", near.getint("y"), i, 2, -j * near.getint("distancia")))
            cars = j + 1
    for x, w in ((8, 48), (192, 64)): item(len(names) + 1, 0, x, 0, 0x98, 4, 12, w, x, at["painel"][1])
    for q in E:
        if q[4] + q[5] > hz: sys.exit(f"há um desenho que passa da linha {hz}, onde o chão começa")
    if near.getfloat("pausa") < 10: sys.exit("trem: pausa de no mínimo 10 segundos, para o trem de longe passar")
    if len(names) + 2 > 8: sys.exit("no máximo 6 planos")
    sp = [s for _, s in part.values()] + [far.getfloat("velocidade")]; offs = [[off(c, s) for c in cams] for s in sp] + [[0] * 256]; tabs = {}; floor_o = []
    for st in (strip, wide, s88):                                  # the second set is for the turbo R at 98h, the third for the port 88h
        lines = list(range(hz, H, st)); q = [v0 + (1 - v0) * (y_ - hz + (st - 1) / 2) / feet for y_ in lines]; floor_o.append([[off(c, s) for s in q for _ in range(st)][:n] for c in cams])
        tabs[st] = b"".join(b"".join(bytes([(off(c, s) + 7) // 8, -off(c, s) & 7, lines[i + 1] - 2 if i + 1 < len(lines) else 255]) for i, s in enumerate(q)).ljust(128, b"\0") for c in cams)
    scr = np.zeros((1024, 256), "u1"); scr[hz:H] = ix["chao"][:, :256]; scr[256 + hz:256 + H] = ix["chao"][:, 256:]; sine = bytes(int(round(MID + reach * np.sin(t * 2 * np.pi / 512))) for t in range(512)); nv = near.getint("pontos_por_quadro"); end = 256 + 128 + cars * near.getint("distancia") + 256
    eq = dict(HZ=hz, CAM0=c0, CAM1=c1, NLAYER=len(offs), FAR0=256 + max(offs[len(names)]), FARN=256 - min(offs[len(names)]), NEARV=nv, NEAR1=end, NEAR0=-256 - int(near.getfloat("pausa") * 60 * nv) & 0xFFFF, V_PANEL=at["painel"][1], V_DIGIT=at["algarismos"][1], PANELH=12, PANELX=220, T_PAL=0x8000, T_SINE=0x8300, T_OFF=0x8500)
    b1 = (pal.tobytes() + sine + b"".join(bytes(o) for o in offs)).ljust(0x4000, b"\0"); V = [(16 * b + p, a[64 * p:64 * p + 64].tobytes()) for b, a, m in ((0, src[0], top[0]), (1, scr, 512), (2, src[2], top[2])) for p in range(-(-m // 64))]
    os.makedirs(OUT, exist_ok=True); open(OUT + "/paginas.asm", "w").write("".join(f"        db {p}\n" for p, _ in V) + "        db 0xFF\n")
    for ob in (1, 2): open(f"{OUT}/lista{ob}.asm", "w").write("".join(f"        db {a}\n        dw {x}\n        db {b}, {op}, {y}, {h}\n        dw {w}\n        db {sx}\n        dw {sl}\n" for a, x, b, op, y, h, w, sx, sl in E if a >> 4 == ob) + "        db 0xFF\n")
    cmds = b""; most = 0
    for c in range(256):                                           # the layers' commands, cut to what shows (the first 8 dots are masked)
        o = b""; k = 0; prev = 0
        for a, x, b, op, y, h, w, sx, sl in E:
            if a >> 4:
                if a >> 4 != prev: o += bytes([0xF0 + (a >> 4)])
                prev = a >> 4; continue
            prev = 0; X = x - offs[a][c]; l, u = max(8, X), min(256, X + w)
            if u <= l: continue
            o += bytes([b, (sx + l - X) & 255, 0]) + sl.to_bytes(2, "little") + bytes([l & 255, 0, y, 0]) + (u - l).to_bytes(2, "little") + bytes([h, 0, 0, 0, op]); k += 1
            if k == 1: o += b"\xf0"
        o += b"\xff"; most = max(most, k); assert len(o) <= 512, "desenhos demais numa posição da câmera"; cmds += o.ljust(512, b"\0")
    for port in ("98", "88"):
        open(OUT + "/equ.asm", "w").write(f"PORT_BASE: equ 0x{port}\nNSCR: equ {3 * -(-n // (strip if port == '98' else s88))}\n" + "".join(f"{k}: equ {x}\n" for k, x in eq.items())); r = subprocess.run(["z80asm", "-o", OUT + "/b0.bin", "--label=" + OUT + "/labels.txt", "patio.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        rom = open(OUT + "/b0.bin", "rb").read(); assert len(rom) == 0x4000, len(rom); rom += b1 + (tabs[strip] + tabs[wide] if port == "98" else tabs[s88] * 2) + cmds + b"".join(d for _, d in V); used = len(rom); size = 1 << max(17, (used - 1).bit_length()); open(f"{OUT}/PATIO_{port}.ROM", "wb").write(rom.ljust(size, b"\xff"))
    np.savez_compressed(OUT + "/modelo.npz", pal=pal, offs=offs, floor=ix["chao"], floor_o=floor_o, HZ=hz, ordem=np.array(model, dtype=object), **{"i_" + k: ix[k] for k in ix})
    print(f"PATIO_98.ROM e PATIO_88.ROM: {used // 1024} KB usados de {size // 1024}; câmera de {c0} a {c1}; até {most} desenhos por quadro, fora os trens; por quadro, sem o trem: {area[0]} pontos copiados e uns {area[1] - sum(e[5] * e[6] for e in E if e[0] >> 4 == 2)} recortados")


if __name__ == "__main__": build()
