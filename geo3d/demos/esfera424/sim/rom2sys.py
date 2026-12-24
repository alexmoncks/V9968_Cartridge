#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""One picture of the ROM, as traced in openMSX (trace.tcl), as stimulus for
tb_system_s7i.v: rom2sys.py <trace dir>  -> stim.txt, vram.hex; prints the bank.
With --cmp: compares got.hex (the RTL's picture) with post.bin (openMSX's)."""
import json, os, sys
import numpy as np
D = sys.argv[1]; A = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../out/assets.json")))
T = [l.split() for l in open(D + "/trace.txt")]; bank = int(T[-1][1])
if "--cmp" in sys.argv:
    a = np.arange(0x40000); ph = (a & 0x20000) | ((a & 1) << 16) | ((a >> 1) & 0xFFFF)
    e = np.fromfile(D + "/post.bin", "u1")[bank * 0x40000:][:0x40000][ph][:424 * 256]
    g = np.array([int(x, 16) for x in open(D + "/got.hex").read().split()], "u1")
    n = int(((e ^ g) >> 4 != 0).sum() + ((e ^ g) & 15 != 0).sum()); print(f"{D}: {n} de {424 * 512} pontos diferentes"); sys.exit()
np.savetxt(D + "/vram.hex", np.pad(np.fromfile(D + "/pre.bin", "u1"), (0, (16 - 5) * 0x40000)).view("<u4"), "%08x")
b1 = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "../out/bank1.bin"), "rb").read(); t = lambda n, k: b1[A[n] - 0x8000:][:k]
L = []; W = lambda i, *b: (L.append(f"W 0 {i:02x}"), L.extend(f"W 1 {x:02x}" for x in b)); w = lambda *v: [b for x in v for b in (x & 255, x >> 8 & 255)]
nv, nf = A["NVERT"], A["NFACE"]
W(0x68, 0, 0, nv >> 8, 0, 0, nf >> 8, 0, 1)
W(0, *w(*[0] * 9, 0, 0, 4096, 480, 256, 212, 16, 512, 424)); W(0x40, 0, 0, nv & 255, 0, 15, 0, 0, 0); W(0x50, *t("T_VERTS", nv * 6))
W(0x58, 0, nf & 255, *w(A["LIGHTX"], A["LIGHTY"], A["LIGHTZ"])); W(0x52, *t("T_FACES", nf * 12)); W(0x60, 0, 0, 0, 0, A["TSTRIDE"], 0); W(0x53, *t("T_UVS", nf * 8))
latch = None; r17 = 0; idx = 0; t0 = None; wait = []
def reg(r, v):
    if r == 30: L.append(f"B {v:02x}")
    elif 32 <= r <= 58:
        L.append(f"V {r} {v:02x}")
        if r == 46: L.append("C")
for l in T[:-1]:
    if l[0] == "R51":
        for i in range(8): reg(51 + i, int(l[1 + i].strip("{}")))
        continue
    p, v = int(l[0]), int(l[1])
    if p == 0x99:
        if latch is None: latch = v
        else:
            if v & 0x80:
                r = v & 63; r17 = latch if r == 17 else r17
                if r != 17: reg(r, latch)
            latch = None
    elif p == 0x9B: reg(r17 & 63, v); r17 += not r17 & 0x80
    elif p in (0x9D, 0x9F):
        L.append(f"W {int(p == 0x9F)} {v:02x}")
        if p == 0x9D: idx = v
        elif idx == 0x48 and v & 1: L.append("R")
L.append(f"D {bank}"); open(D + "/stim.txt", "w").write("\n".join(L) + "\n")
