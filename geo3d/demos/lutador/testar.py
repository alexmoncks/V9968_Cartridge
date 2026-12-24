#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""testar.py <NOME> [98|88] : plays out/<NOME>/<NOME>_98.ROM in openMSX (OPENMSX,
OPENMSX_SYSTEM_DATA), presses keys, and compares pictures with a model made
from the ROM's own tables. The tables are checked against animacoes.txt, and
each pose against the sheet itself."""
import os, re, subprocess, sys
import numpy as np
import json
import conv
name, port = sys.argv[1], (sys.argv + ["98"])[2]; D = f"{os.path.dirname(os.path.abspath(__file__))}/out/{name}"; T = f"{D}/teste{port}"; os.makedirs(T, exist_ok=True)
rom = np.fromfile(f"{D}/{name}_{port}.ROM", "u1"); eq = dict(re.findall(r"(\w+): equ (\d+)", open(D + "/equ.asm").read())); A = {k: int(v) - 0x8000 + 0x4000 for k, v in eq.items() if k.startswith("T_")}; nan = int(eq["NANIM"])
V = np.zeros((16, 1024, 256), "u1"); up = rom[A["T_UP"]:]
for i in range(up[0]): V.reshape(256, -1)[up[1 + i]] = rom[0x8000 + i * 0x4000:][:0x4000]
J = json.load(open(D + "/poses.json")); L = conv.anims(D + "/animacoes.txt", len(J["poses"])); used = sorted({s[0] for _, S, _ in L for s in S}); pal = rom[A["T_PAL"]:][:768].reshape(256, 3).astype(int) * 255 // 31
rgb, msk = conv.sheet(J["folha"], J["cor"]); worst = 0
for a, (_, S, once) in enumerate(L):
    t = rom[A["T_ANIM"] + 4 * a:][:4].astype(int); assert t[0] == len(S) and t[1] == once, f"animação {a}"
    for i, s in enumerate(S):
        k = rom[A["T_STEP"] + 5 * (t[2] + 256 * t[3] + i):][:5].astype(int); assert used[k[0] + 256 * k[1]] == s[0] and k[4] == s[3], f"animação {a}, passo {i}"
for n, i in enumerate(used):
    b, sx, y0, y1, w, h = rom[A["T_POSE1"] + 8 * n:][:6].astype(int); c = V[b, y0 + 256 * y1:][:h, sx:sx + w]; p = J["poses"][i]; s = np.s_[p["y"]:p["y"] + p["h"], p["x"]:p["x"] + p["w"]]
    worst = max(worst, abs(pal[c][c > 0].mean(0) - rgb[s][msk[s]].mean(0)).max()); assert abs((c > 0).mean() - msk[s].mean()) < .06, f"pose {i}"
assert worst < 14, f"cores: {worst}"
v, q, ext = ("VDP", "physical VRAM", []) if port == "98" else ("V9968", "physical V9968 VRAM", ["-ext", "HRA_V9968"])
open(T + "/t.tcl", "w").write(f"""set renderer none
set throttle off
set o [open t.bin w]; fconfigure $o -translation binary
set n 0; set t0 -1
proc k {{t d r m}} {{ after time $t "keymatrixdown $r $m"; after time [expr {{$t+$d}}] "keymatrixup $r $m" }}
proc fl {{}} {{ global o n t0
  set f [expr {{[debug read memory 0xC001]+256*[debug read memory 0xC002]}}]
  if {{$t0 < 0}} {{ if {{$f != 1}} return; set t0 1; script }}
  if {{$f % 2 == 0}} {{ set pg [expr {{([debug read "{v} regs" 2] >> 5) & 1}}]; puts -nonewline $o [debug read_block memory 0xC000 0x60][debug read_block "{q}" [expr {{$pg*32768}}] 32768][debug read_block "{q}" [expr {{65536+$pg*32768}}] 32768] }}
}}
proc script {{}} {{
  k 0.2 2.0 8 0x10; k 2.4 0.05 4 0x04; k 2.7 0.5 8 0x80; k 3.4 0.7 8 0x10; k 4.2 0.05 4 0x04; k 4.4 4.0 8 0x80
  for {{set i 0}} {{$i < {2 * nan}}} {{incr i}} {{ k [expr {{8.6+$i*0.7}}] 0.05 8 0x20; if {{$i % 3 == 1}} {{ k [expr {{8.7+$i*0.7}}] 0.05 4 0x04 }} }}
  k {8.8 + 1.4 * nan} 0.05 8 0x40; k {9.2 + 1.4 * nan} 0.05 8 1; k {9.4 + 1.4 * nan} 0.05 4 8; k {9.6 + 1.4 * nan} 0.05 4 8
  after time {10 + 1.4 * nan} {{ close $::o; exit }} }}
debug set_watchpoint write_mem 0xC002 {{}} fl
after time 90 {{ exit }}
""")
if not os.path.exists(T + "/s.xml"): open(T + "/s.xml", "w").write("<!DOCTYPE settings SYSTEM 'settings.dtd'>\n<settings><settings/><bindings/></settings>\n")
r = subprocess.run([os.environ.get("OPENMSX", "openmsx"), "-setting", "s.xml", "-machine", "C-BIOS_V9968_JP" if port == "98" else "C-BIOS_MSX2+"] + ext + ["-cart", f"{D}/{name}_{port}.ROM", "-romtype", "ASCII16", "-script", "t.tcl"], cwd=T, capture_output=True, text=True, timeout=110)
d = np.fromfile(T + "/t.bin", "u1"); d = d[:len(d) // (0x60 + 65536) * (0x60 + 65536)].reshape(-1, 0x60 + 65536); bad = 0; seen = set(); xs = set(); s8 = lambda b: int(b) - 256 * (b > 127)
for s in d:
    m = s[:0x60].astype(int); e = V[0, 512:724].copy(); fr = m[1] + 256 * m[2]; lb = m[0x49]; e[4:16, 8:136] = V[0, 724 + 12 * lb:736 + 12 * lb, :128]
    for b, tab in ((0x50, "T_POSE2"), (0x40, "T_POSE1")):
        x, mir, an, st = int(m[b]) + 256 * int(m[b + 1]), m[b + 2] & 1, int(m[b + 3]), int(m[b + 4]); t = rom[A["T_ANIM"] + 4 * an:]; k = rom[A["T_STEP"] + 5 * (int(t[2]) + 256 * int(t[3]) + st):]; pz = int(k[0]) + 256 * int(k[1])
        bk, sx, y0, y1, w, h, ax, ay = map(int, rom[A[tab] + 8 * pz:][:8]); c = V[bk, y0 + 256 * y1:][:h, sx:sx + w]; dx, dy = s8(k[2]), s8(k[3])
        if mir: c = c[:, ::-1]; X = x - dx - (w - 1 - ax)
        else: X = x + dx - ax
        Y = 200 + dy - ay; ys, xx = np.nonzero(c); yy, xz = ys + Y, xx + X; g = (yy >= 0) & (yy < 212) & (xz >= 0) & (xz < 256); e[yy[g], xz[g]] = c[ys[g], xx[g]]
        if b == 0x40: seen.add((an, pz, int(mir))); xs.add(x)
    p = s[0x60:]; got = np.empty((256, 256), "u1"); got[:, 0::2] = p[:32768].reshape(256, 128); got[:, 1::2] = p[32768:].reshape(256, 128); n = int((got[:212] != e).sum())
    if n: bad += 1; bad < 4 and print(f"quadro {fr}: {n} pontos diferentes; x={int(m[0x40])} mir={m[0x42]} anim={m[0x43]} passo={m[0x44]}")
    np.save(T + "/ultimo.npy", got[:212])
m = d[-1][:0x60].astype(int) if len(d) else np.zeros(96, int); late = int(m[3]) + 256 * int(m[4]); fr = int(m[1]) + 256 * int(m[2])
print(f"{name}_{port}: {len(d)} quadros comparados, {bad} diferentes; {len({s[0] for s in seen})} animações, {len({s[1] for s in seen})} de {len(used)} poses vistas, x de {min(xs, default=0)} a {max(xs, default=0)}; {late} atrasos em {fr} quadros"); sys.exit(bool(bad) or not len(d))
