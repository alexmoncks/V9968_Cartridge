#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""patio.cfg + PNGs -> out/PATIO_98.ROM and out/PATIO_88.ROM (V9968 at ports 98h and 88h)."""
import configparser, os, subprocess, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); OUT = HERE + "/out"; H, MID = 212, 128


def load(cfg, k, size=None):
    p = cfg["camadas"][k]; q = os.path.join(HERE, p)
    if not os.path.exists(q): sys.exit(f"{k}: não achei {p}")
    a = np.array(Image.open(q).convert("RGBA"))
    if size and (a.shape[1], a.shape[0]) != size: sys.exit(f"{k}: {p} tem {a.shape[1]}x{a.shape[0]}; precisa ter {size[0]}x{size[1]}")
    return a


def quantise(L):
    """All the layers together -> 254 colours of 15 bits; 0 is transparent (and black), 1 is black."""
    px = np.concatenate([a[a[..., 3] > 127][:, :3] for a in L.values()]); n = len(px); side = -(-n // 1024); im = np.resize(px, (side, 1024, 3)); q = Image.fromarray(im).quantize(254, Image.MEDIANCUT, kmeans=3)
    cols = np.array(q.getpalette()[:762], "u1").reshape(-1, 3); cols = np.concatenate([np.zeros((254 - len(cols), 3), "u1"), cols]); pal = np.zeros((256, 3), "u1"); pal[2:] = np.round(cols.astype(float) * 31 / 255); real = pal.astype(float) * 255 / 31
    def index(a):
        u, i = np.unique(a[..., :3].reshape(-1, 3), axis=0, return_inverse=True); near = np.concatenate([((c[:, None].astype(float) - real[None, 1:]) ** 2).sum(-1).argmin(1) + 1 for c in np.array_split(u, max(1, len(u) // 4096))]); return np.where(a[..., 3] > 127, near[i.reshape(-1)].reshape(a.shape[:2]), 0).astype("u1")
    return pal, {k: index(a) for k, a in L.items()}


def boxes(a, line, cost=1400):
    """The front layer -> boxes (x, width, first line) with all that is drawn, each in one half
    of 256 dots, for the least area copied; a box more is worth `cost` dots."""
    h = a.shape[0]; T = 8; out = []
    for half in (0, 256):
        m = a[:, half:half + 256] > 0; top = [int(np.argmax(r.any(1))) if r.any() else h for r in np.split(m, 256 // T, 1)]; best = [(0, [])]
        for j in range(1, len(top) + 1):
            c = [(best[j - 1][0], best[j - 1][1])] if top[j - 1] == h else []
            for i in range(j):
                t = min(top[i:j])
                if t < h: c.append((best[i][0] + cost + (j - i) * T * (h - t), best[i][1] + [(half + i * T, (j - i) * T, t)]))
            best.append(min(c, key=lambda q: q[0]))
        out += best[-1][1]
    return out


def build():
    cfg = configparser.ConfigParser(inline_comment_prefixes=(";",)); cfg.read(HERE + "/patio.cfg", encoding="utf-8"); v = cfg["velocidades"]; w = cfg["lugares"]; L = {"chao": load(cfg, "chao")}
    if L["chao"].shape[1] != 512 or not 20 <= L["chao"].shape[0] <= 100: sys.exit("chao: precisa ter 512 de largura e de 20 a 100 de altura")
    n = L["chao"].shape[0]; hz = H - n; L["fundo"] = load(cfg, "fundo"); L["frente"] = load(cfg, "frente", (512, hz)); L["trem"] = load(cfg, "trem"); L["personagem"] = load(cfg, "personagem"); L["painel"] = load(cfg, "painel", (256, 12)); L["algarismos"] = load(cfg, "algarismos", (80, 12))
    if L["fundo"].shape[0] != hz or not 256 <= L["fundo"].shape[1] <= 512: sys.exit(f"fundo: precisa ter {hz} de altura e de 256 a 512 de largura")
    if L["trem"].shape[1] != 256: sys.exit("trem: precisa ter 256 de largura")
    nq = w.getint("quadros_do_personagem"); mw = L["personagem"].shape[1] // nq
    if nq != 4 or L["personagem"].shape[1] % 4 or mw > 63: sys.exit("personagem: quatro quadros iguais lado a lado, de até 63 pontos cada")
    feet, strip = v.getint("linha_dos_pes") - hz, v.getint("faixa"); vb, vf = v.getfloat("fundo"), v.getfloat("frente")
    if strip < 2: sys.exit("faixa: no mínimo 2")
    fast = vf + (1 - vf) * (n - 1) / feet; reach = min(118, int(127 / max(1, fast))); c0, c1 = MID - reach, MID + reach; pal, ix = quantise(L)
    far = ix["fundo"]; far = np.concatenate([far, far], 1)[:, :512] if far.shape[1] < 512 else far; mid = (512 - 256) // 2
    # bank 0: the sources
    src = np.zeros((1024, 256), "u1"); y = 0; eq = {}
    def put(name, a):
        nonlocal y
        if y + a.shape[0] > 1024: sys.exit(f"{name}: as camadas não cabem no banco 0 da VRAM")
        src[y:y + a.shape[0], :a.shape[1]] = a; eq[name] = y; y += a.shape[0]
    for k, a in (("V_FAR", far), ("V_FRONT", ix["frente"])): put(k, a[:, :256]); src[y:y + hz] = a[:, 256:]; y += hz
    put("V_TRAIN", ix["trem"]); put("V_MAN", ix["personagem"]); put("V_PANEL", ix["painel"]); put("V_DIGIT", ix["algarismos"]); scr = np.zeros((1024, 256), "u1"); scr[hz:H] = ix["chao"][:, :256]; scr[256 + hz:256 + H] = ix["chao"][:, 256:]
    off = lambda c, s: int(np.floor(mid + (c - MID) * s + .5)); cams = [min(c1, max(c0, c)) for c in range(256)]; far_o = [off(c, vb) for c in cams]; front_o = [off(c, vf) for c in cams]; tabs = {}; floor_o = []; wide = max(strip, v.getint("faixa_larga")); s88 = int(os.environ.get("FAIXA_88", v.getint("faixa_88")))
    if s88 < 2 or n > 42 * min(strip, s88): sys.exit("faixa: o chão tem faixas demais; aumente 'faixa'")
    for st in (strip, wide, s88):                                  # the second set is for the turbo R at 98h, the third for the port 88h
        lines = list(range(hz, H, st)); sp = [vf + (1 - vf) * (y_ - hz + (st - 1) / 2) / feet for y_ in lines]; floor_o.append([[off(c, s) for s in sp for _ in range(st)][:n] for c in cams])
        tabs[st] = b"".join(b"".join(bytes([(off(c, s) + 7) // 8, -off(c, s) & 7, lines[i + 1] - 2 if i + 1 < len(lines) else 255]) for i, s in enumerate(sp)).ljust(128, b"\0") for c in cams)
    bx = boxes(ix["frente"], eq["V_FRONT"])
    if not 1 <= len(bx) <= 16: sys.exit("frente: precisa ter algum desenho, em no máximo 16 partes")
    man_y = w.getint("personagem_y"); ty = w.getint("trem_y")
    if man_y + L["personagem"].shape[0] > hz or ty + L["trem"].shape[0] > hz: sys.exit(f"trem e personagem: não podem passar da linha {hz}, onde o chão começa")
    eq.update(HZ=hz, CAM0=c0, CAM1=c1, TRAINY=ty, TRAINH=L["trem"].shape[0], TRAIN0=w.getint("trem_inicio"), TRAINN=-w.getint("trem_fim"), MANX=w.getint("personagem_x"), MANY=man_y, MANW=mw, MANH=L["personagem"].shape[0], PANELH=12, PANELX=220, T_PAL=0x8000, T_OFF=0x8300)
    b1 = (pal.tobytes() + bytes(far_o) + bytes(front_o)).ljust(0x4000, b"\0"); V = [(p, src[64 * p:64 * p + 64].tobytes()) for p in range(-(-y // 64))] + [(16 + p, scr[64 * p:64 * p + 64].tobytes()) for p in range(8)]
    os.makedirs(OUT, exist_ok=True); open(OUT + "/paginas.asm", "w").write("        db " + ", ".join(str(p) for p, _ in V) + ", 0xFF\n")
    open(OUT + "/caixas.asm", "w").write(f"        db {len(bx)}\n" + "".join(f"        dw {x}\n        db {x & 255}\n        dw {eq['V_FRONT'] + t + (hz if x > 255 else 0)}, {bw}\n        db {t}, {hz - t}\n" for x, bw, t in bx))
    for port in ("98", "88"):
        open(OUT + "/equ.asm", "w").write(f"PORT_BASE: equ 0x{port}\n" + "".join(f"{k}: equ {x}\n" for k, x in eq.items())); r = subprocess.run(["z80asm", "-o", OUT + "/b0.bin", "--label=" + OUT + "/labels.txt", "patio.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        rom = open(OUT + "/b0.bin", "rb").read(); assert len(rom) == 0x4000, len(rom); rom += b1 + (tabs[strip] + tabs[wide] if port == "98" else tabs[s88] * 2) + b"".join(d for _, d in V); used = len(rom); size = 1 << max(17, (used - 1).bit_length()); open(f"{OUT}/PATIO_{port}.ROM", "wb").write(rom.ljust(size, b"\xff"))
    np.savez_compressed(OUT + "/modelo.npz", pal=pal, far=far, front=ix["frente"], floor=ix["chao"], train=ix["trem"], man=ix["personagem"], panel=ix["painel"], digits=ix["algarismos"], far_o=far_o, front_o=front_o, floor_o=floor_o, **{k: x for k, x in eq.items() if k in ("HZ", "TRAINY", "TRAINH", "MANX", "MANY", "MANW")})
    print(f"PATIO_98.ROM e PATIO_88.ROM: {used // 1024} KB usados de {size // 1024}; câmera de {c0} a {c1}; faixas de {strip} linhas no chão ({wide} no turbo R em 98h, {s88} na porta 88h); frente em {len(bx)} caixas, {100 * sum(b * (hz - t) for _, b, t in bx) // (512 * hz)}% da área")


if __name__ == "__main__": build()
