#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Packs rom/out (export.cjs) and orbita.asm in out/ORBITA_98.ROM and _88.ROM."""
import json, os, re, subprocess, sys
H = os.path.dirname(os.path.abspath(__file__)); O = H + "/out/"
meta, frames = json.load(open(O + "meta.json")), json.load(open(O + "frames.json"))
rom = [None]                                        # bank 0: the code
free = []                                           # [bank, used] with room at the end
seen = {}
def place(data):                                    # up to 16 KB, in one bank, 256-byte aligned
    if (k := bytes(data)) in seen: return seen[k]
    n = -(-len(data) // 256) * 256; data = data + bytes(n - len(data))
    for f in free:
        if 0x4000 - f[1] >= n: break
    else:
        rom.append(bytearray(0x4000)); f = [len(rom) - 1, 0]; free.append(f)
    b, a = f; rom[b][a:a + n] = data; f[1] += n
    seen[k] = b, 0x8000 + a, n // 256
    return seen[k]
def load(vbank, row, data):                         # entries for load_addr
    out = []
    for k in range(0, len(data), 0x4000):
        piece = data[k:k + 0x4000]; b, a, n = place(piece); v = row * 256 + k
        out.append((vbank, v >> 14, v >> 8 & 63, b, a & 255, a >> 8, n))
    return out
bank = {int(k): (a, open(f"{O}bank{k}.bin", "rb").read()) for k, a in meta["atlas"].items()}
def tex(k):
    d = bank[k][1]
    if k == 12:                                     # in space only the capsule's rows are used
        return sum((load(12, 144 * l + 112, d[(144 * l + 112) * 256:144 * (l + 1) * 256]) for l in range(7)), [])
    if k == 13: d = d[:64 * 256]                    # no clouds in space
    if 5 <= k <= 10:                                # the Earth: levels 5 and 6 (97% and 100%) share a copy
        n = 146 * 256; return sum((load(k, 146 * l, d[n * m:n * (m + 1)]) for l, m in enumerate((0, 1, 2, 3, 4, 6, 6))), [])
    return load(k, 0, d)
sheet = open(O + "sheet.bin", "rb").read()[:meta["sheetRows"] * 256]
boot = load(0, 512, sheet); first = len(boot); boot += sum((tex(k) for k in (1, 2, 3)), [])
bg = sum((tex(k) for k in (13, 12, 11, 5, 6, 7, 8, 9, 10)), [])
# models: pieces of at most 8 KB
w = lambda v: v & 255; tables = []; parts = []
for p, part in enumerate(meta["parts"]):
    ps = []
    def piece(data, size, start, regs):
        step = 8190 // size
        for k in range(0, len(data) // size, step):
            d = bytes(data[k * size:(k + step) * size]); b, a, _ = place(d); i = start + k
            ps.append((b, a, len(d), regs[0], i & 255, regs[1], i >> 8, regs[2]))
    rng = [(o["vfirst"], o["nvert"], o["ffirst"], o["nface"]) for o in (part["objs"][j] for j in part["only"])] if part.get("only") else [(0, part["nv"], 0, part["nf"])]
    for vf, nv, ff, nf in rng:
        piece(part["verts"][vf * 6:(vf + nv) * 6], 6, vf, (0x40, 0x68, 0x50)); piece(part["faces"][ff * 12:(ff + nf) * 12], 12, ff, (0x58, 0x6C, 0x52)); piece(part["uvs"][ff * 8:(ff + nf) * 8], 8, ff, (0x65, 0x6E, 0x53))
    parts.append((part["objs"], ps))
# the film
film_bank = len(rom); cur = bytearray(); film = []
for f in frames:
    for op in f["ops"] + [[0]] + f["pal"]:
        if len(cur) + len(op) + 1 > 0x4000: cur.append(14); film.append(cur); cur = bytearray()
        cur += bytes(op)
cur.append(15); film.append(cur); rom += [c + bytes(0x4000 - len(c)) for c in film]
if len(rom) > 256: sys.exit(f"{len(rom)} banks: more than 4 MB")
with open(O + "equ.asm", "w") as f:
    f.write(f"LOAD_FIRST: equ {first}\nLOAD_BOOT: equ {len(boot)}\nLOAD_BG: equ {len(bg)}\nFILM_BANK: equ {film_bank}\n")
with open(O + "tables.asm", "w") as f:
    for n, l in (("load_boot", boot), ("load_bg", bg)):
        f.write(n + ":\n" + "".join("        db " + ", ".join(map(str, e)) + "\n" for e in l))
    g = meta["wait"]; y = 100
    f.write("cmd_wait: db " + ", ".join(map(str, [g["x"], 0, g["y"] & 255, g["y"] >> 8, 128 - g["w"] // 2, 0, y, 0, g["w"], 0, g["h"], 0, 0, 0, 0x98])) + "\n")
    f.write("parts:\n" + "".join(f"        dw obj{i}, mdl{i}\n" for i in range(len(parts))))
    for i, (objs, ps) in enumerate(parts):
        f.write(f"obj{i}:\n" + "".join(f"        db {w(o['vfirst'])}, {o['vfirst'] >> 8}, {w(o['ffirst'])}, {o['ffirst'] >> 8}, {w(o['nvert'])}, {w(o['nface'])}, {o['nvert'] >> 8}, {o['nface'] >> 8}, {o['stride']}, {o['bank']}, {o['timp']}\n" for o in objs))
        f.write(f"mdl{i}:\n" + "".join(f"        db {b}\n        dw {a}, {n}\n        db {r0}, {v0}, {r1}, {v1}, {s}\n" for b, a, n, r0, v0, r1, v1, s in ps) + "        db 0\n")
src = open(H + "/orbita.asm").read().replace("        REPT_OUTI\n", "        outi\n" * 32).replace("o2_1:   REPT_OUTI\n", "o2_1:\n" + "        outi\n" * 32)
open(O + "main.asm", "w").write(src.replace('include "out/', 'include "').replace('"../../../tools/', '"../../../../tools/'))
for port in ("98", "88"):
    open(O + "ports.asm", "w").write(f"PORT_BASE: equ 0x{port}\n")
    r = subprocess.run(["z80asm", "-o", "bank0.bin", "--label=labels.txt", "main.asm"], cwd=O, capture_output=True, text=True)
    if r.returncode or "rror" in r.stderr: sys.exit(r.stderr[:2000])
    b0 = open(O + "bank0.bin", "rb").read(); assert len(b0) == 0x4000, len(b0); rom[0] = b0
    data = b"".join(bytes(b) for b in rom); open(f"{O}ORBITA_{port}.ROM", "wb").write(data + b"\xff" * (0x400000 - len(data)))
end = re.search(r"bank0_end:\s+equ \$([0-9a-fA-F]+)", open(O + "labels.txt").read())
print(f"{len(rom)} de 256 bancos; filme {len(film)} bancos a partir do {film_bank}; código e tabelas até {end and end[1]}h; carga {len(boot)} + {len(bg)}")
