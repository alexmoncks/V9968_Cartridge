#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
# Copyright (c) 2026 Alex Moncks
"""Tables and textures of the 512 x 424 (flat interlace) SCREEN 7 sphere.
Textures, palettes and font come from ../../sphere7/gen_assets.py; here they
are 240 x 204 texels, five light levels each, two to a 256 KB VRAM bank.

Usage: gen_assets.py [--pace N]     (vertical blanks per picture, default 2)"""
import json, math, os, sys
from multiprocessing import Pool
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../../sphere7"))
import gen_assets as g  # noqa: E402  (sphere7's)
if g.__file__ == os.path.abspath(__file__):
    import importlib.util
    sp = importlib.util.spec_from_file_location("sphere7_assets", os.path.join(HERE, "../../sphere7/gen_assets.py"))
    g = importlib.util.module_from_spec(sp); sp.loader.exec_module(g)

OUT = os.path.join(HERE, "out")
W, H = g.W, g.H = 512, 424
NLON, g.NLON = 24, 24
NLAT, g.NLAT = 12, 12
UT, g.UT = 240, 240
HT, g.HT = 204, 204
RADIUS = 120                  # pixels, before perspective
FOCAL = g.FOCAL = RADIUS * g.TZ // g.RMOD
STRIDE, LEVELS = HT, g.LEVELS
TEXBANK = 2                   # VRAM banks 2, 3, 4: textures; 0, 1: the pictures
SRCY = 512                    # HUD bitmaps: bank 0, from this line
HUD_H = 14
NAME, CREDIT, LOADING = (8, 402, 160), (444, 402, 60), (214, 205, 84)


def rotation(k):
    """Pixels are square here: only row Z is halved (TZ is half the distance)."""
    m = g.rotation(k)
    a = -2 * math.pi * k / g.NROT
    cx, sx, cz, sz = math.cos(g.TILT_VIEW), math.sin(g.TILT_VIEW), math.cos(g.TILT_SIDE), math.sin(g.TILT_SIDE)
    ry = [[math.cos(a), 0, math.sin(a)], [0, 1, 0], [-math.sin(a), 0, math.cos(a)]]
    r = g.mat_mul([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]], g.mat_mul([[1, 0, 0], [0, cx, -sx], [0, sx, cx]], ry))
    return m[:3] + [g.q14(x) for x in r[1]] + m[6:]


def model():
    verts = [(0, g.RMOD, 0)]
    for i in range(1, NLAT):
        t = math.pi * i / NLAT
        for j in range(NLON):
            p = math.pi + 2 * math.pi * j / NLON
            verts.append((round(g.RMOD * math.sin(t) * math.cos(p)), round(g.RMOD * math.cos(t)), round(g.RMOD * math.sin(t) * math.sin(p))))
    verts.append((0, -g.RMOD, 0)); south = len(verts) - 1
    ring = lambda i, j: 0 if i == 0 else south if i == NLAT else 1 + (i - 1) * NLON + j % NLON
    vb = [round((HT - 1) * b / NLAT) for b in range(NLAT + 1)]; du = UT // NLON; faces, uvs = [], []
    for b in range(NLAT):
        for j in range(NLON):
            u0, u1, um, v0, v1 = du * j, du * (j + 1), du * j + du // 2, vb[b], vb[b + 1]
            if b == 0: ids, uv = (0, ring(1, j + 1), ring(1, j), ring(1, j)), (um, v0, u1, v1, u0, v1, u0, v1)
            elif b == NLAT - 1: ids, uv = (ring(b, j), ring(b, j + 1), south, south), (u0, v0, u1, v0, um, v1, um, v1)
            else: ids, uv = (ring(b, j), ring(b, j + 1), ring(b + 1, j + 1), ring(b + 1, j)), (u0, v0, u1, v0, u1, v1, u0, v1)
            n = g.norm([sum(verts[k][a] for k in set(ids)) for a in range(3)])
            faces.append((ids, [g.q14(g.NSCALE * x) for x in n])); uvs.append(uv)
    return verts, faces, uvs, vb


def texture(t):
    name, fn, night = g.TEXTURES[t]
    p, lat, lon = g.texel_grid([round((HT - 1) * b / NLAT) for b in range(NLAT + 1)])
    alb, emit = fn(p[:, :UT], lat[:, :UT], lon[:, :UT])
    lv = [np.clip(alb * b + (0 if emit is None else emit), 0, 1) for b in g.BRIGHT]
    pal = g.make_palette([x[::3, ::3] for x in lv], night, 5, 100 + t)
    ix = np.concatenate([g.dither(x, pal, [0] + list(range(2, 16)) + [1]) for x in lv])
    ix = np.concatenate([ix[:1], ix])                               # the guard row
    return np.concatenate([ix[:, -1:], ix, ix[:, :1]], 1), pal      # and the guard columns


def text(s, colour, width):
    return np.repeat(np.array(g.text_bitmap(s, colour, width), "u1"), 2, 0)


def main():
    pace = int(sys.argv[sys.argv.index("--pace") + 1]) if "--pace" in sys.argv else 2
    os.makedirs(OUT + "/inc", exist_ok=True)
    verts, faces, uvs, vb = model(); mats = [rotation(k) for k in range(g.NROT)]
    lx, ly, lz = g.norm(g.LIGHT); light = [g.q14(lx), g.q14(ly), g.q14(2 * lz)]
    top = 0
    for m in [g.squash_rows(m, a, b) for m in mats[::8] for a in range(4) for b in range(4)]:
        lm = [sum(m[3 * i + j] * light[i] for i in range(3)) >> 14 for j in range(3)]
        top = max(top, max((sum(lm[j] * n[j] for j in range(3)) >> 14) * 7 >> 14 for _, n in faces))
    assert top < LEVELS, top
    xl, xr, yt, yb = g.extents(verts, mats[::2])
    box = [g.extents(verts, [g.squash_rows(m, a, b) for m in mats[::8]]) for a in range(4) for b in range(4)]
    boxx, boxy = [max(e[:2]) + 2 for e in box], [max(e[2:]) + 2 for e in box]; assert max(boxx + boxy) < 256
    with Pool(4) as p: tex = p.map(texture, range(6), 1)
    vram = np.zeros((3, 1024, 512), "u1")
    for t, (ix, _) in enumerate(tex): vram[t // 2, :ix.shape[0], 256 * (t % 2):256 * (t % 2) + UT + 2] = ix
    pack = lambda a: (a[..., 0::2] << 4 | a[..., 1::2]).astype("u1")
    pack(vram).tofile(OUT + "/tex.bin")
    hud = np.zeros((64, 512), "u1")
    for t, (n, _, _) in enumerate(g.TEXTURES): hud[16 * (t % 3):16 * (t % 3) + HUD_H, 256 * (t // 3):256 * (t // 3) + NAME[2]] = text(n, 15, NAME[2])
    hud[48:48 + HUD_H, :CREDIT[2]] = text("GEO3D", 14, CREDIT[2])
    g.FONT["."] = "00000 00000 00000 00000 00000 01100 01100"
    hud[48:48 + HUD_H, 256:256 + LOADING[2]] = text("LOADING", 14, LOADING[2]); pack(hud).tofile(OUT + "/hud.bin")
    # stars: two dots high, so that both fields show them
    rng = np.random.default_rng(7077); stars = []
    while len(stars) < 2 * 90:
        x, y = int(rng.integers(0, 512)), int(rng.integers(0, 423))
        if y > 392 and (x < 176 or x > 436) or any(abs(x - a) < 6 and abs(y - b) < 5 for a, b, _ in stars): continue
        c = 15 if rng.random() < .35 else 14; stars += [(x, y, c), (x, y + 1, c)]
    stars.sort(key=lambda s: (s[1], s[0]))
    b1, lab = bytearray(), {}
    words = lambda ws: b"".join(int(w & 0xFFFF).to_bytes(2, "little") for w in ws)
    def put(n, d): lab[n] = 0x8000 + len(b1); b1.extend(d)
    put("T_ROT", b"".join(map(words, mats))); put("T_VERTS", b"".join(map(words, verts)))
    put("T_FACES", b"".join(bytes([i & 255 for i in f]) + bytes([sum((i >> 8) << 2 * k for k, i in enumerate(f))]) + words(n) + bytes([g.BASE]) for f, n in faces))
    put("T_UVS", b"".join(map(bytes, uvs))); put("T_PALS", b"".join(g.palette_bytes(p, 5) for _, p in tex))
    # per texture: TEXX TEXY, window WSX WSY WEX WEY, HUD source x, y (low byte), VRAM bank
    put("T_TEXP", b"".join(words([256 * (t % 2) + 1, 1, 256 * (t % 2), 0, 256 * (t % 2) + UT + 1, LEVELS * STRIDE, 256 * (t // 3)]) + bytes([16 * (t % 3), TEXBANK + t // 2]) for t in range(6)))
    put("T_STARS", b"".join(words([x, y]) + bytes([c]) for x, y, c in stars) + b"\xff" * 5)
    put("T_STARY", words([lab["T_STARS"] + 5 * sum(s[1] < y for s in stars) for y in range(H + 1)]))
    put("T_BOXX", bytes(boxx)); put("T_BOXY", bytes(boxy)); assert len(b1) <= 0x4000, len(b1)
    open(OUT + "/bank1.bin", "wb").write(b1 + bytes(0x4000 - len(b1)))
    rx, ry = max(xl, xr), max(yt, yb)
    eq = dict(NVERT=len(verts), NFACE=len(faces), NTEX=6, PALBYTES=48, TSTRIDE=STRIDE, X_MIN=xl, X_MAX=W - 1 - xr, Y_MIN=yt, Y_MAX=H - 1 - yb,
              VX0=2 * pace, VY0=2 * pace, SQ_UX=4, SQ_UY=4, NAME_X=NAME[0], NAME_Y=NAME[1], NAME_W=NAME[2], HUD_H=HUD_H, CRED_X=CREDIT[0], CRED_Y=CREDIT[1],
              CRED_W=CREDIT[2], CRED_SX=0, CRED_SY=48, LOAD_X=LOADING[0], LOAD_Y=LOADING[1], LOAD_W=LOADING[2], LOAD_SX=256, SRCY=SRCY, HUD_ROWS=64,
              LIGHTX=light[0] & 0xFFFF, LIGHTY=light[1] & 0xFFFF, LIGHTZ=light[2] & 0xFFFF, **lab)
    for k, d in enumerate((16, 8, 4), 1): eq[f"SQDX{k}"], eq[f"SQDY{k}"] = round(rx / d), round(ry / d)
    open(OUT + "/inc/equ.asm", "w").write("".join(f"{k}: equ {v}\n" for k, v in eq.items()))
    open(OUT + "/inc/cfg.asm", "w").write("cfg_words:\n" + "".join(f"        dw {w}\n" for w in [0] * 9 + [0, 0, g.TZ, FOCAL, 256, 212, g.ZNEAR, W, H]))
    json.dump(dict(eq, pals=[p.tolist() for _, p in tex]), open(OUT + "/assets.json", "w"))
    print(f"{len(verts)} vertices, {len(faces)} faces, raio {rx} x {ry}, caixa {max(boxx)} x {max(boxy)}, banco 1: {len(b1)} bytes")


if __name__ == "__main__":
    main()
