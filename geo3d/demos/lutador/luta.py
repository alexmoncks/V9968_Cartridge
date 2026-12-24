#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""luta.py [luta.cfg] : two fighters and an animated stage with parallax -> out/luta/LUTA_98.ROM, _88.ROM.
The .cfg names the sheets (which stay on your machine) and the poses; see README.md."""
import json, os, re, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
import cenario, conv
from celulas import cells
HERE = os.path.dirname(os.path.abspath(__file__)); W, H = 256, 212; SX, SY = 256 / 384, 212 / 224
PAL = dict(ryu=(32, 31), ken=(64, 31), fx=(3, 15), fogo=(18, 14), cena=(96, 160))
FLAGS = dict(volta=1, segura=2, livre=4, ar=8); EVENTS = dict(tiro=1, golpe=2, forte=3)


def read(path):
    c = dict(lutador={}, anim={"ryu": {}, "ken": {}, "fx": {}}, cenario={}); sec = None
    for n, l in enumerate(open(path, encoding="utf-8"), 1):
        l = l.split("#")[0].strip()
        if not l: continue
        if l[0] == "[": sec = l.strip("[]"); continue
        k, v = [x.strip() for x in l.split(":", 1)] if ":" in l else sys.exit(f"{path}, linha {n}: falta ':'")
        if sec in c["anim"]: c["anim"][sec][k] = (v, n)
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


def main():
    path = (sys.argv + [HERE + "/luta.cfg"])[1]; cfg = read(path); base = os.path.dirname(os.path.abspath(path)); out = HERE + "/out/luta"; os.makedirs(out + "/inc", exist_ok=True); C = cfg["cenario"]; rgb = lambda s: tuple(int(x) for x in s.split(","))
    sheets = {k: cells(f"{base}/{C[k]}", rgb(C[k + "_fora"]), rgb(C[k + "_dentro"])) for k in ("ryu", "ken")}; pal = np.zeros((256, 3), "u1"); pal[1] = 31
    names = list(cfg["anim"]["ryu"]); assert names == list(cfg["anim"]["ken"]), "Ryu e Ken precisam das mesmas animações, na mesma ordem"
    V = np.zeros((16, 1024, 256), "u1"); b1 = bytearray(); lab = {}
    def put(n, d): lab[n] = 0x8000 + len(b1); b1.extend(d)
    # ---- fighters and effects
    shelf = [2, 0, 0, 0]; info = {}
    def place(ix):
        b, y, x, sh = shelf; h, w = ix.shape
        if x + w > 256: y += sh; x = sh = 0
        if y + h > 1024: b += 1; x = y = sh = 0
        assert b < 16, "não cabe na VRAM"; V[b, y:y + h, x:x + w] = ix; shelf[:] = [b, y, x + w, max(sh, h)]; return b, x, y
    steps = b""; model = {}
    for who in ("ryu", "ken", "fx", "fogo"):
        sh = sheets["ryu" if who in ("fx", "fogo") else who]; A = {k: anim(v, f"{path}, linha {n}", len(sh)) for k, (v, n) in cfg["anim"]["fx" if who == "fogo" else who].items()}; use = sorted({s[0] for S, *_ in A.values() for s in S}, key=lambda i: (-sh[i][5], i)); T = {}
        for i in use: T[i] = shrink(sh[i][0], sh[i][1])
        px = np.concatenate([T[i][0][T[i][1]] for i in use]).round().astype("u1"); p0, k = PAL[who]; cols = conv.kmeans(px, k); show = cols
        if who == "fogo":                                          # the same light, from blue to fire
            t = np.clip((cols @ [.3, .59, .11]) / 255, 0, 1)[:, None]; show = np.where(t < .5, np.array([120, 10, 0]) + (np.array([255, 90, 0]) - [120, 10, 0]) * t * 2, np.array([255, 90, 0]) + (np.array([255, 250, 200]) - [255, 90, 0]) * (t * 2 - 1))
        pal[p0:p0 + len(cols)] = conv.q5(show); tab = b""; num = {}
        for i in use:
            for body in sorted({A[a][3] for a in A if any(s[0] == i for s in A[a][0])}):
                c, al = T[i]; ix = np.where(al, p0 + conv.near(c.reshape(-1, 3), cols).reshape(al.shape), 0)
                if (i, 0) in num: b, x, y = info[who, i]
                else: b, x, y = info[who, i] = place(ix)
                m = sh[i][1]; ax = m.shape[1] // 2 if who in ("fx", "fogo") else body_x(m) if body else conv.anchor(m); num[i, body] = len(num); num.setdefault((i, 0), num[i, body]) if not body else None; info[who, i] = (b, x, y)
                tab += bytes([b, x, y & 255, y >> 8, al.shape[1], al.shape[0], min(255, round(ax * SX)), al.shape[0] // 2 if who in ("fx", "fogo") else al.shape[0]])
        assert len(num) <= 256; put("T_P_" + who.upper(), tab); an = b""
        for a, (S, fl, vx, body) in A.items():
            an += bytes([len(S), fl]) + (len(steps) // 5).to_bytes(2, "little") + bytes([vx & 255, 0, 0, 0])
            for i, dx, dy, t, ev in S: steps += bytes([num[i, body], round(dx * SX) & 255, round(dy * SY) & 255, t, ev])
        put("T_A_" + who.upper(), an); print(f"{who}: {len(use)} poses em {len(A)} animações, {len(np.unique(px, axis=0))} cores -> {len(cols)}")
    assert len(steps) // 5 < 65536; put("T_STEP", steps)
    # ---- the stage
    F, rate = cenario.load(f"{base}/{C['cenario']}"); P = [tuple(map(int, p.split(","))) for p in C["telhados"].split()]; line = cenario.roof_line(F[0], P, 4); hor = int(C["horizonte"]); chao = int(C["chao"]); roof = np.where(line < hor - 6, line - 4, line); far, mm = cenario.split(F, roof, hor)
    WW = 512; w = round(F.shape[2] * SX); y = lambda v: round(v * SY); yh, yc = y(hor), y(chao); rs = lambda im, h: np.array(Image.fromarray(im).resize((w, h), Image.BOX), float)
    wide = lambda a: np.concatenate([a, np.repeat(a[:, -1:], WW - w, 1)], 1); farl = [wide(rs(f, yh)) for f in far]; full = wide(rs(F[0], H)); mask = wide((np.array(Image.fromarray(mm.astype("f4")).resize((w, H), Image.BOX)) >= .5)[..., None])[..., 0]; top = int(np.nonzero(mask.any(1))[0][0])
    allp = np.concatenate([f.reshape(-1, 3) for f in farl] + [full.reshape(-1, 3)]).round().astype("u1"); p0, k = PAL["cena"]; cols = conv.kmeans(allp, k); pal[p0:p0 + len(cols)] = conv.q5(cols); q = lambda a: (p0 + conv.near(a.reshape(-1, 3), cols).reshape(a.shape[:2])).astype("u1")
    fq = [q(f) for f in farl]; mq = q(full); ch = np.nonzero(np.any([f != fq[0] for f in fq], 0).any(1))[0]; ya = int(ch.max()) + 1 if len(ch) else 0; sy = 0; base_ = {}
    def layer(name, a):                                             # two halves, one below the other, in bank 1
        nonlocal sy
        base_[name] = sy; V[1, sy:sy + len(a)] = a[:, :256]; V[1, sy + len(a):sy + 2 * len(a)] = a[:, 256:]; sy += 2 * len(a); assert sy <= 1024, "o cenário não cabe em um banco"
    for i, f in enumerate(fq): layer(f"FAR{i}", f[:ya]) if ya else None
    layer("FARS", fq[0][ya:]); layer("MIDT", np.where(mask[top:yh], mq[top:yh], 0)); layer("MIDO", mq[yh:yc]); layer("FLOOR", mq[yc:])
    # offset of each band for every camera place: far, middle, floor strips
    vel = [float(C["vel_cidade"]), float(C["vel_meio"])]; st = int(C["faixa"]); pe = int(C["pes"]); ys = list(range(yc, H, st)); CAM = w - 256; mid = CAM / 2; sp = vel + [vel[1] + (1 - vel[1]) * min(1, (v - yc) / (pe - 12 - yc)) for v in ys]
    put("T_OFF", b"".join(bytes(int(np.floor(mid + (c - mid) * s + .5)) for s in sp) for c in range(CAM + 1)))
    # ---- labels, shadow (bank 0, below line 512)
    f = ImageFont.load_default(10)
    for k, t in enumerate(("RYU", "KEN")):
        im = Image.new("L", (32, 12)); ImageDraw.Draw(im).text((3, 0), t, fill=255, font=f); V[0, 512:524, 32 * k:32 * k + 32] = np.where(np.array(im) > 110, 1, 2)
    yy, xx = np.mgrid[0:8, 0:56]; V[0, 528:536, :56] = np.where((((xx - 27.5) / 27) ** 2 + ((yy - 3.5) / 3.6) ** 2 < 1) & ((xx + yy) % 2 == 0), 2, 0)
    put("T_PAL", pal.tobytes()); pages = [k for k in range(256) if V.reshape(256, -1)[k].any()]; put("T_UP", bytes([len(pages)]) + bytes(pages)); assert len(b1) <= 0x4000, f"tabelas: {len(b1)} bytes"
    eq = dict(PAGES1=sum(k < 32 for k in pages), CAM_MAX=CAM, WORLD=w, FEET=pe, NBAND=len(sp), NSTRIP=len(ys), STRIP=st, YH=yh, YC=yc, YA=ya, MTOP=top, NFAR=len(fq), FARRATE=rate, **{"AN_" + n.upper(): i for i, n in enumerate(names)}, **{"S_" + n: v for n, v in base_.items()}, **lab)
    os.makedirs(HERE + "/out/inc", exist_ok=True)
    for port in ("98", "88"):
        open(HERE + "/out/inc/luta_equ.asm", "w").write(f"PORT_BASE: equ 0x{port}\n" + "".join(f"{k}: equ {v}\n" for k, v in eq.items())); r = subprocess.run(["z80asm", "-o", out + "/b0.bin", "luta.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        rom = open(out + "/b0.bin", "rb").read(); assert len(rom) == 0x4000; rom += bytes(b1).ljust(0x4000, b"\0") + b"".join(V.reshape(256, -1)[k].tobytes() for k in pages); size = 1 << (len(rom) - 1).bit_length(); open(f"{out}/LUTA_{port}.ROM", "wb").write(rom.ljust(size, b"\xff"))
    json.dump(dict(eq, names=names, sp=sp, ys=ys), open(out + "/luta.json", "w")); np.save(out + "/pal.npy", pal); V.tofile(out + "/vram.bin"); open(out + "/b1.bin", "wb").write(b1)
    print(f"cenário {w}x{H}, {len(fq)} quadros, camadas em {sy} linhas; {len(ys)} faixas de chão; poses até o banco {shelf[0]}; tabelas {len(b1)} bytes; ROM de {size // 1024} KB")


if __name__ == "__main__":
    main()
