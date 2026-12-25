#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Sprite sheet -> animation test ROM for the V9968 with 4 MB (SCREEN 8).

  conv.py separar folha.png [--grade LxA] [--juntar 3] [--fundo-cor RRGGBB]
      finds the poses; writes out/<nome>/poses.png (numbered) and animacoes.txt
  conv.py rom folha.png [--cenario foto.png] [--escala X,Y] [--segundo]
      reads animacoes.txt (edit it) and writes out/<nome>/<nome>_98.ROM and _88.ROM
See README.md."""
import argparse, json, os, re, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage
from memo import memo
HERE = os.path.dirname(os.path.abspath(__file__)); W, H = 256, 212
F1, F2, BG = 32, 64, 96                    # palette: fighter 1 (32-63), fighter 2 (64-95), scenery (96-255)
MAXANIM = 24


def sheet(path, key):
    im = Image.open(path).convert("RGBA"); a = np.array(im)
    if key: k = np.array([int(key[i:i + 2], 16) for i in (0, 2, 4)])
    elif (a[..., 3] < 128).mean() > .05: return a[..., :3], a[..., 3] >= 128
    else:
        e = np.concatenate([a[0], a[-1], a[:, 0], a[:, -1]])[:, :3]; u, n = np.unique(e, axis=0, return_counts=True); k = u[n.argmax()]
    return a[..., :3], (np.abs(a[..., :3].astype(int) - k).max(-1) > 8) & (a[..., 3] >= 128)


def find(mask, grid, join):
    """Boxes x, y, w, h in reading order, and the row of each."""
    if grid:
        gw, gh = grid; B = []
        for y in range(0, mask.shape[0] - gh + 1, gh):
            for x in range(0, mask.shape[1] - gw + 1, gw):
                if mask[y:y + gh, x:x + gw].sum() > 20: B.append((x, y, gw, gh, y // gh))
        return B
    lab, n = ndimage.label(ndimage.binary_dilation(mask, np.ones((2 * join + 1,) * 2)) if join else mask, np.ones((3, 3))); B = []
    for i, s in enumerate(ndimage.find_objects(lab), 1):
        m = mask[s] & (lab[s] == i); ys, xs = np.nonzero(m)
        if len(ys) >= 40: B.append((s[1].start + xs.min(), s[0].start + ys.min(), xs.max() - xs.min() + 1, ys.max() - ys.min() + 1))
    big = np.median([b[3] for b in B]) if B else 0; B = [b for b in B if b[3] > big * .25 or b[2] > big * .25]
    rows = []
    for b in sorted(B, key=lambda b: b[1] + b[3] / 2):         # rows: centres inside the row's height
        for r in rows:
            t, u = min(q[1] for q in r), max(q[1] + q[3] for q in r)
            if t < b[1] + b[3] / 2 < u: r.append(b); break
        else: rows.append([b])
    return [tuple(map(int, b)) + (i,) for i, r in enumerate(rows) for b in sorted(r)]


def anchor(m):
    """Column of the feet: middle of what touches the lowest eighth of the pose."""
    ys, xs = np.nonzero(m); low = xs[ys >= ys.max() - max(2, (ys.max() - ys.min()) // 8)]; return int((low.min() + low.max()) // 2)


@memo
def kmeans(px, k, seed=1):
    u, n = np.unique(px, axis=0, return_counts=True)
    if len(u) <= k: return u.astype(float)
    if len(u) > 20000: s = np.random.default_rng(seed).choice(len(u), 20000, False, n / n.sum()); u, n = u[s], n[s]
    im = Image.fromarray(np.repeat(u.astype("u1"), np.minimum(n, 50), 0)[None]).quantize(k, Image.MEDIANCUT, dither=0); c = np.array((im.getpalette() + [0] * 768)[:3 * k], float).reshape(-1, 3); u = u.astype(float)
    for _ in range(25):
        a = near(u, c); w = np.bincount(a, n, k); s = np.stack([np.bincount(a, u[:, i] * n, k) for i in range(3)], 1); c = np.where(w[:, None] > 0, s / np.maximum(w, 1)[:, None], c)
    return c


def near(p, c):
    w = np.sqrt([.3, .59, .2]); out = np.empty(len(p), int); c = c * w
    for i in range(0, len(p), 20000): out[i:i + 20000] = ((p[i:i + 20000, None] * w - c[None]) ** 2).sum(-1).argmin(1)
    return out


q5 = lambda c: np.clip(np.round(np.asarray(c) * 31 / 255), 0, 31).astype("u1")


def cmd_sep(a, out, name):
    rgb, m = sheet(a.folha, a.fundo_cor); grid = tuple(map(int, a.grade.lower().split("x"))) if a.grade else None; B = find(m, grid, a.juntar)
    if not B: sys.exit("Nenhuma pose encontrada: tente --fundo-cor RRGGBB ou --grade LxA.")
    base = {}
    for x, y, w, h, r in B: base[r] = max(base.get(r, 0), y + h)
    P = []
    for x, y, w, h, r in B: P.append(dict(x=x, y=y, w=w, h=h, linha=r, ax=anchor(m[y:y + h, x:x + w]), chao=base[r] - y if a.linha_chao else int(np.nonzero(m[y:y + h, x:x + w])[0].max()) + 1))
    if grid:                                # a grid keeps the place in the cell: one anchor for the row, then crop
        for r in base:
            Q = [p for p in P if p["linha"] == r]; ax = Q[0]["ax"]; ch = max(p["chao"] for p in Q)
            for p in Q:
                ys, xs = np.nonzero(m[p["y"]:p["y"] + p["h"], p["x"]:p["x"] + p["w"]]); x0, y0 = int(xs.min()), int(ys.min())
                p.update(x=p["x"] + x0, y=p["y"] + y0, w=int(xs.max()) - x0 + 1, h=int(ys.max()) - y0 + 1, ax=ax - x0, chao=ch - y0)
    json.dump(dict(folha=os.path.abspath(a.folha), cor=a.fundo_cor, poses=P), open(out + "/poses.json", "w"))
    v = Image.fromarray(np.where(m[..., None], rgb, 60).astype("u1")); d = ImageDraw.Draw(v); f = ImageFont.load_default(12)
    for i, p in enumerate(P):
        d.rectangle([p["x"] - 1, p["y"] - 1, p["x"] + p["w"], p["y"] + p["h"]], outline=(90, 200, 255)); X, Y = p["x"] + p["ax"], p["y"] + p["chao"]; d.line([X - 5, Y, X + 5, Y], fill=(255, 230, 0)); d.line([X, Y - 5, X, Y + 3], fill=(255, 230, 0))
        d.rectangle([p["x"], p["y"], p["x"] + 8 * len(str(i)) + 2, p["y"] + 13], fill=(0, 0, 0)); d.text((p["x"] + 2, p["y"]), str(i), fill=(255, 255, 255), font=f)
    v.save(out + "/poses.png"); t = out + "/animacoes.txt"; txt = "# nome: poses @duração (em 1/60 s) [uma]   -- 'uma' = golpe: alterna com a primeira animação\n# poses: 0-7 ou 0,1,2,1 ou 0-3,2; 5*12 = pose 5 por 12/60 s; 5<3 5>3 5^2 5v2 = desloca a pose\n"
    for r in sorted(base): i = [k for k, p in enumerate(P) if p["linha"] == r]; txt += f"linha{r + 1}: {i[0]}-{i[-1]} @5\n" if len(i) > 1 else f"linha{r + 1}: {i[0]} @5\n"
    if os.path.exists(t) and not a.refazer: print(f"{t} já existe e foi mantido (--refazer para trocar)")
    else: open(t, "w").write(txt)
    print(f"{len(P)} poses em {len(base)} linhas. Confira {out}/poses.png e edite {t}")


def anims(path, n):
    A = []
    for ln, l in enumerate(open(path, encoding="utf-8"), 1):
        l = l.split("#")[0].strip()
        if not l: continue
        g = re.fullmatch(r"([^:]+):\s*([^@]+?)\s*(?:@\s*(\d+))?\s*(uma)?", l)
        if not g: sys.exit(f"animacoes.txt, linha {ln}: não entendi '{l}'")
        d = int(g[3] or 5); S = []
        for t in re.split(r"[,\s]+", g[2].strip()):
            k = re.fullmatch(r"(\d+)(?:-(\d+))?((?:[<>^v]\d+)*)(?:\*(\d+))?", t)
            if not k: sys.exit(f"animacoes.txt, linha {ln}: não entendi a pose '{t}'")
            a, b = int(k[1]), int(k[2] or k[1]); dx = sum(int(v) * {"<": -1, ">": 1}.get(c, 0) for c, v in re.findall(r"([<>^v])(\d+)", k[3])); dy = sum(int(v) * {"^": -1, "v": 1}.get(c, 0) for c, v in re.findall(r"([<>^v])(\d+)", k[3]))
            for i in range(a, b + 1) if b >= a else range(a, b - 1, -1):
                if i >= n: sys.exit(f"animacoes.txt, linha {ln}: a pose {i} não existe (há {n})")
                S.append((i, dx, dy, int(k[4] or d)))
        A.append((g[1].strip(), S, bool(g[4])))
    if not A: sys.exit("animacoes.txt está vazio")
    if len(A) > MAXANIM: sys.exit(f"São {len(A)} animações; o limite é {MAXANIM}")
    if max(len(a[1]) for a in A) > 255 or max(s[3] for a in A for s in a[1]) > 255: sys.exit("Limites: 255 poses por animação e 255/60 s por pose")
    return A


def scenery():
    y, x = np.mgrid[0:H, 0:W].astype(float); t = np.clip(y / 150, 0, 1)[..., None]; im = np.array([40, 52, 110]) * (1 - t) + np.array([236, 150, 110]) * t
    for base, amp, c, s in ((118, 22, (92, 74, 120), .021), (136, 14, (58, 48, 88), .034)):
        r = base - amp * (np.sin(x * s + base) + .5 * np.sin(x * s * 2.7)) / 1.5; im[y > r] = c
    k = y >= 156; z = 34 / np.maximum(y - 145, 1); u = (x - 128) * z; ch = (np.floor(u / 26) + np.floor(z * 14)) % 2; fl = np.where(ch[..., None] > 0, (150, 112, 84), (122, 88, 68)) * np.clip(.55 + (y - 156) / 110, 0, 1.05)[..., None]; im[k] = fl[k]; return im


def cmd_rom(a, out, name):
    J = json.load(open(out + "/poses.json")); P = J["poses"]; A = anims(out + "/animacoes.txt", len(P)); rgb, m = sheet(a.folha, J["cor"]); sx, sy = map(float, a.escala.split(","))
    use = sorted({s[0] for _, S, _ in A for s in S}); T = {}; px = []
    for i in use:
        p = P[i]; s = np.s_[p["y"]:p["y"] + p["h"], p["x"]:p["x"] + p["w"]]; c, al = rgb[s].astype("f4"), m[s].astype("f4"); w, h = max(1, round(p["w"] * sx)), max(1, round(p["h"] * sy)); w += w & 1
        if w > 254 or h > 211: sys.exit(f"A pose {i} fica com {w}x{h}; o limite é 254x211. Use --escala menor.")
        if (w, h) != (p["w"], p["h"]):
            z = lambda v: np.array(Image.fromarray(v).resize((w, h), Image.BOX)); al2 = z(al); c = np.stack([z(c[..., k] * al) for k in range(3)], -1) / np.maximum(al2, 1e-3)[..., None]; al = al2
        T[i] = (np.clip(c, 0, 255), al >= .5); px.append(T[i][0][T[i][1]])
    px = np.concatenate(px).round().astype("u1"); cols = kmeans(px, 31); cols = cols[np.argsort(cols @ [.3, .59, .11])]; pal = np.zeros((256, 3), "u1"); pal[1] = 31; pal[F1 + 1:F1 + 1 + len(cols)] = q5(cols); g = cols.max(1) - cols.min(1) < .28 * np.maximum(cols.max(1), 1); alt = np.where(g[:, None], cols * [.42, .52, .95], cols); pal[F2 + 1:F2 + 1 + len(cols)] = q5(np.clip(alt, 0, 255))
    if a.cenario:
        im = Image.open(a.cenario).convert("RGB"); r = max(W / im.width, H / im.height); im = im.resize((round(im.width * r + .49), round(im.height * r + .49)), Image.LANCZOS); x, y = (im.width - W) // 2, (im.height - H) // 2; bg = np.array(im.crop((x, y, x + W, y + H)), float)
    else: bg = scenery()
    bc = kmeans(bg.reshape(-1, 3).round().astype("u1"), 256 - BG); pal[BG:BG + len(bc)] = q5(bc); V = np.zeros((16, 1024, 256), "u1"); V[0, 512:512 + H] = BG + near(bg.reshape(-1, 3), bc).reshape(H, W)
    # names of the animations: bank 0, from line 724, 12 lines each, colours 1 and 2 (black)
    f = ImageFont.load_default(10)
    for k, (nm, _, _) in enumerate(A):
        t = Image.new("L", (128, 12)); dt = ImageDraw.Draw(t); tx = f"{k + 1} {nm.upper()}"[:20]; dt.text((3, 0), tx, fill=255, font=f); n = min(128, int(dt.textlength(tx, font=f)) + 6); L = V[0, 724 + 12 * k:736 + 12 * k, :128]; L[:] = V[0, 516:528, 8:136]; L[:, :n] = np.where(np.array(t) > 110, 1, 2)[:, :n]
    # poses on shelves, tallest first, in banks 1-15
    sets = [F1, F2] if a.segundo else [F1]; where = {}; b, y, x, sh = 1, 0, 0, 0
    for off in sets:
        for i in sorted(use, key=lambda i: -T[i][1].shape[0]):
            h, w = T[i][1].shape
            if x + w > 256: y += sh; x = sh = 0
            if y + h > 1024: b += 1; x = y = sh = 0
            if b > 15: sys.exit("As poses não cabem nos 3,75 MB de VRAM" + (": tire --segundo." if a.segundo else ": use menos poses ou --escala menor."))
            c, al = T[i]; V[b, y:y + h, x:x + w] = np.where(al, off + 1 + near(c.reshape(-1, 3), cols).reshape(h, w), 0); where[off, i] = (b, x, y); x += w; sh = max(sh, h)
    # tables: poses (8 bytes: bank, sx, sy, w, h, ax, ay), animations, steps (pose u16, dx, dy, time)
    b1 = bytearray(); lab = {}; idx = {i: k for k, i in enumerate(use)}
    def put(n, d): lab[n] = 0x8000 + len(b1); b1.extend(d)
    put("T_PAL", pal.tobytes())
    for n, off in (("T_POSE1", F1), ("T_POSE2", F2 if a.segundo else F1)):
        d = b""
        for i in use: bk, x, y = where[off, i]; h, w = T[i][1].shape; p = P[i]; d += bytes([bk, x, y & 255, y >> 8, w, h, min(255, max(0, round(p["ax"] * sx))), min(255, round(p["chao"] * sy))])
        put(n, d)
    st = b""; an = b""
    for nm, S, once in A:
        an += bytes([len(S), once]) + (len(st) // 5).to_bytes(2, "little")
        for i, dx, dy, t in S: st += idx[i].to_bytes(2, "little") + bytes([round(dx * sx) & 255, round(dy * sy) & 255, t])
    put("T_ANIM", an); put("T_STEP", st); pages = [k for k in range(256) if V.reshape(256, -1)[k].any()]; put("T_UP", bytes([len(pages)]) + bytes(pages))
    if len(b1) > 0x4000: sys.exit("Tabelas grandes demais: use menos poses.")
    if len(pages) + 2 > 256: sys.exit("A ROM passaria de 4 MB: use menos poses" + (" ou tire --segundo." if a.segundo else "."))
    eq = dict(NANIM=len(A), PAGES1=sum(k < 16 for k in pages), **lab); os.makedirs(HERE + "/out/inc", exist_ok=True)
    for port in ("98", "88"):
        open(HERE + "/out/inc/equ.asm", "w").write(f"PORT_BASE: equ 0x{port}\n" + "".join(f"{k}: equ {v}\n" for k, v in eq.items())); r = subprocess.run(["z80asm", "-o", out + "/b0.bin", "lutador.asm"], cwd=HERE, capture_output=True, text=True)
        if r.returncode or r.stderr: sys.exit(r.stderr)
        open(out + "/equ.asm", "w").write(open(HERE + "/out/inc/equ.asm").read())
        rom = open(out + "/b0.bin", "rb").read(); assert len(rom) == 0x4000; rom += bytes(b1).ljust(0x4000, b"\0") + b"".join(V.reshape(256, -1)[k].tobytes() for k in pages); size = 1 << max(17, (len(rom) - 1).bit_length()); open(f"{out}/{name}_{port}.ROM", "wb").write(rom.ljust(size, b"\xff"))
    area = sum(t[1].size for t in T.values()); big = max((t[1].shape for t in T.values()), key=lambda s: s[0] * s[1]); np.save(out + "/pal.npy", pal)
    print(f"{len(use)} poses, {len(np.unique(px, axis=0))} cores -> {len(cols)}; maior pose {big[1]}x{big[0]}; {area * len(sets) / 1024:.0f} KB de poses, até o banco {b} da VRAM; ROM de {size // 1024} KB")
    gifs(A, T, P, cols, sx, sy, out)


def gifs(A, T, P, cols, sx, sy, out):
    """previa.gif: every animation in turn, as the ROM shows it."""
    F = []; D = []
    for nm, S, _ in A:
        for i, dx, dy, t in S * (1 if len(S) > 12 else 2):
            c, al = T[i]; h, w = al.shape; im = np.full((150, 200, 3), 60, "u1"); x0, y0 = 100 - round(P[i]["ax"] * sx) + round(dx * sx), 142 - round(P[i]["chao"] * sy) + round(dy * sy); q = (q5(cols[near(c.reshape(-1, 3), cols)]).astype("u2") * 255 // 31).reshape(h, w, 3)
            Y0, X0 = max(0, y0), max(0, x0); Y1, X1 = min(150, y0 + h), min(200, x0 + w); s = np.s_[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]; im[Y0:Y1, X0:X1][al[s]] = q[s][al[s]]; F.append(Image.fromarray(im).resize((600, 450), 0)); D.append(max(20, round(t * 1000 / 60, -1)))
    F[0].save(out + "/previa.gif", save_all=True, append_images=F[1:], duration=D, loop=0)


def main():
    p = argparse.ArgumentParser(); p.add_argument("acao", choices=["separar", "rom"]); p.add_argument("folha"); p.add_argument("--grade"); p.add_argument("--juntar", type=int, default=2); p.add_argument("--fundo-cor"); p.add_argument("--linha-chao", action="store_true"); p.add_argument("--refazer", action="store_true")
    p.add_argument("--cenario"); p.add_argument("--escala", default="0.667,0.946"); p.add_argument("--segundo", action="store_true"); a = p.parse_args(); name = re.sub(r"\W+", "_", os.path.splitext(os.path.basename(a.folha))[0]).upper()[:20]; out = f"{HERE}/out/{name}"; os.makedirs(out, exist_ok=True)
    if a.acao == "rom" and not os.path.exists(out + "/poses.json"): sys.exit("Rode primeiro: conv.py separar " + a.folha)
    (cmd_sep if a.acao == "separar" else cmd_rom)(a, out, name)


if __name__ == "__main__":
    main()
