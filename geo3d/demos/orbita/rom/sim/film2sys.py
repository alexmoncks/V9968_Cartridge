#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""One picture of the film as stimulus for tb_system_s8.v: film2sys.py <outdir> <picture>...
Pictures count from 1. Transitions (which need the picture before the cut) are not supported."""
import json, os, sys
import numpy as np
O = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../out/")
meta, F = json.load(open(O + "meta.json")), json.load(open(O + "frames.json")); out = sys.argv[1]
v = np.zeros((16, 0x40000), "u1")
for k in meta["atlas"]:
    d = np.fromfile(f"{O}bank{k}.bin", "u1"); k = int(k)
    if 5 <= k <= 10: d[146 * 256 * 5:146 * 256 * 6] = d[146 * 256 * 6:]
    v[k, :len(d)] = d
s = np.fromfile(O + "sheet.bin", "u1")[:meta["sheetRows"] * 256]; v[0, 0x20000:0x20000 + len(s)] = s
a = np.arange(0x40000); phys = (a & 0x20000) | ((a & 1) << 16) | ((a >> 1) & 0xFFFF); p = np.zeros_like(v); p[:, phys] = v
words = p.reshape(-1).view("<u4"); np.savetxt(out + "/vram.hex", words, "%08x")
for n in map(int, sys.argv[2:]):
    L = []; W = lambda i, *b: (L.append(f"W 0 {i:02x}"), L.extend(f"W 1 {x:02x}" for x in b)); st = {}; part = None
    for f in F[:n - 1]:
        for op in f["ops"]:
            if op[0] in (1, 2, 3): st[op[0]] = op[1:]
            if op[0] == 13: part = op[1]
    ops = F[n - 1]["ops"]
    for op in ops:
        if op[0] == 13: part = op[1]
    P = meta["parts"][part]; W(0x6F, 1); W(0x18, 0, 1, 128, 0, 106, 0, 16, 0, 0, 1, 212, 0); W(0x44, 0, 0, 0, 0); W(0x60, 0, 0, 0, 0, 0)
    for lo, hi, stream, data in ((0x40, 0x68, 0x50, P["verts"]), (0x58, 0x6C, 0x52, P["faces"]), (0x65, 0x6E, 0x53, P["uvs"])): W(lo, 0); W(hi, 0); W(stream, *data)
    for k, i in ((1, 0), (2, 0x5A), (3, 0x18)):
        if k in st: W(i, *st[k])
    V = lambda r, *b: L.extend(f"V {r + i} {x:02x}" for i, x in enumerate(b)); V(51, 0, 0, 0, 0, 255, 0, 255, 3); src = -1
    def bank(b):
        global src
        if b != src: L.append(f"B {b:02x}"); src = b
    for op in ops:
        k, d = op[0], op[1:]
        if k in (1, 2, 3): W({1: 0, 2: 0x5A, 3: 0x18}[k], *d)
        elif k == 4:
            o = P["objs"][d[0]]; W(0x12, *d[1:]); W(0x54, o["vfirst"] & 255, o["vfirst"] >> 8, o["ffirst"] & 255, o["ffirst"] >> 8); W(0x42, o["nvert"] & 255); W(0x59, o["nface"] & 255); W(0x6A, o["nvert"] >> 8); W(0x6D, o["nface"] >> 8); W(0x64, o["stride"]); W(0x45, o["timp"])
            if o["bank"]: bank(o["bank"])
            W(0x48, 7); L.append("R")
        elif k == 5:
            V(36, 0, 0, 0, 0, 0, 1)
            for i in range(d[0]): V(42, d[1 + 2 * i], 0, d[2 + 2 * i], 0, 0xC0); L.append("C")
        elif k == 9:
            for i in range(d[0]): V(36, d[1 + 3 * i], 0, d[2 + 3 * i], 0); V(44, d[3 + 3 * i], 0, 0x50); L.append("C")
        elif k == 7: bank(d[0]); V(32, d[1], 0, d[2], 0, d[3], 0, d[4], 0, d[5], 0, d[6], 0, 0, 0); V(47, d[7], d[8], 0, 0); V(46, 0x38); L.append("C")
        elif k == 8: bank(0); V(32, d[0], 0, d[1], d[2], d[3], 0, d[4], 0, d[5], int(d[5] == 0), d[6], 0, 0, 0); V(46, 0x98); L.append("C")
        elif k in (10, 11, 12): sys.exit(f"picture {n} is in a transition")
    L.append("D 0"); open(f"{out}/f{n}.txt", "w").write("\n".join(L) + "\n")
