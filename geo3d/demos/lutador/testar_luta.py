#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""testar_luta.py [98|88] : plays the fight in openMSX (OPENMSX, OPENMSX_SYSTEM_DATA) with
keys pressed at random and compares every 3rd picture with a model of the scene."""
import json, os, random, subprocess, sys
import numpy as np
port = (sys.argv + ["98"])[1]; D = os.path.dirname(os.path.abspath(__file__)) + "/out/luta"; T = D + "/teste" + port; os.makedirs(T, exist_ok=True)
E = json.load(open(D + "/luta.json")); V = np.fromfile(D + "/vram.bin", "u1").reshape(16, 1024, 256); B = np.frombuffer(open(D + "/b1.bin", "rb").read(), "u1").astype(int); g = lambda n: B[E[n] - 0x8000:]
rnd = random.Random(7); K = [(8, 0x10), (8, 0x80), (8, 0x20), (8, 0x40), (5, 0x80), (5, 0x20), (2, 0x40), (5, 1), (3, 1), (5, 8), (2, 0x80)]
keys = "k 0.3 5 8 0x10; k 6 6 8 0x80;" + "".join(f"k {12.5 + i * .3:.2f} {rnd.choice((.06, .25)):.2f} {r} {m};" for i in range(50) for r, m in [rnd.choice(K)])
v, q, ext = ("VDP", "physical VRAM", []) if port == "98" else ("V9968", "physical V9968 VRAM", ["-ext", "HRA_V9968"])
open(T + "/t.tcl", "w").write(f"""set renderer none
set throttle off
set o [open t.bin w]; fconfigure $o -translation binary; set on 0
proc k {{t d r m}} {{ after time $t "keymatrixdown $r $m"; after time [expr {{$t+$d}}] "keymatrixup $r $m" }}
proc fl {{}} {{ global o on; set f [expr {{[debug read memory 0xC001]+256*[debug read memory 0xC002]}}]
 if {{!$on && $f == 1}} {{ set on 1; {keys} after time 28 {{ close $::o; exit }} }}
 if {{$on && $f % 3 == 0}} {{ set pg [expr {{([debug read "{v} regs" 2] >> 5) & 1}}]; puts -nonewline $o [debug read_block memory 0xC000 0x80][debug read_block "{q}" [expr {{$pg*32768}}] 27136][debug read_block "{q}" [expr {{65536+$pg*32768}}] 27136] }} }}
debug set_watchpoint write_mem 0xC002 {{}} fl
after time 90 exit
""")
open(T + "/s.xml", "w").write("<!DOCTYPE settings SYSTEM 'settings.dtd'>\n<settings><settings/><bindings/></settings>\n")
subprocess.run([os.environ.get("OPENMSX", "openmsx"), "-setting", "s.xml", "-machine", "C-BIOS_V9968_JP" if port == "98" else "C-BIOS_MSX2+"] + ext + ["-cart", f"{D}/LUTA_{port}.ROM", "-romtype", "ASCII16", "-script", "t.tcl"], cwd=T, capture_output=True, timeout=110)
R = 128 + 54272; d = np.fromfile(T + "/t.bin", "u1"); d = d[:len(d) // R * R].reshape(-1, R); s8 = lambda b: int(b) - 256 * (b > 127); YA, YH, YC, TOP, NB = (E[k] for k in ("YA", "YH", "YC", "MTOP", "NBAND")); bad = 0; an = set(); cams = set()
wide = lambda y, h, gap: np.concatenate([V[1, y:y + h], V[1, y + gap:y + gap + h]], 1)
def put(e, c, X, Y):
    ys, xs = np.nonzero(c); y, x = ys + Y, xs + X; k = (y >= 0) & (y < 212) & (x >= 0) & (x < 256); e[y[k], x[k]] = c[ys[k], xs[k]]
for r in d:
    m = r[:128].astype(int); cam = m[12]; cams.add(int(cam)); o = g("T_OFF")[NB * cam:][:NB]; e = np.zeros((212, 256), "u1"); w = lambda y, h, gap, k: wide(y, h, gap)[:, o[k]:o[k] + 256]
    e[:YA] = w(2 * YA * m[13], YA, YA, 0); e[YA:YH] = w(E["S_FARS"], YH - YA, YH - YA, 0); e[YH:YC] = w(E["S_MIDO"], YC - YH, YC - YH, 1); put(e, w(E["S_MIDT"], YH - TOP, YH - TOP, 1), 0, TOP)
    for i, y in enumerate(E["ys"]): h = min(E["STRIP"], 212 - y); e[y:y + h] = w(E["S_FLOOR"] + y - YC, h, 212 - YC, 2 + i)
    for b in (0x50, 0x40): put(e, V[0, 528:536, :56], m[b] + 256 * m[b + 1] - cam - 28, E["FEET"] - 5)
    for b, n in ((0x50, "KEN"), (0x40, "RYU"), (0x60, "FX"), (0x70, "FOGO")):
        if not m[b + 10]: continue
        t = g("T_A_" + n)[8 * m[b + 3]:]; k = g("T_STEP")[5 * (t[2] + 256 * t[3] + m[b + 4]):]; bk, sx, y0, y1, pw, ph, ax, ay = g("T_P_" + n)[8 * k[0]:][:8]; c = V[bk, y0 + 256 * y1:][:ph, sx:sx + pw]; mir = m[b + 2]; X = m[b] + 256 * m[b + 1] - cam; an.add((n, E["names"][m[b + 3]] if b < 0x60 else int(m[b + 3]))); dx = s8(k[1])
        put(e, c[:, ::-1] if mir else c, X + dx - (pw - 1 - ax) if mir else X - dx - ax, E["FEET"] + s8((k[2] + m[b + 11]) & 255) - ay)
    e[4:16, 8:40] = V[0, 512:524, :32]; e[4:16, 216:248] = V[0, 512:524, 32:64]
    p = r[128:].reshape(2, 212, 128); got = np.empty((212, 256), "u1"); got[:, 0::2], got[:, 1::2] = p; n = int((got != e).sum())
    if n: bad += 1; bad < 4 and print(f"quadro {m[1] + 256 * m[2]}: {n} pontos, linhas {np.nonzero((got != e).any(1))[0][[0, -1]]}, anim {m[0x43]} {m[0x53]}")
m = d[-1][:128].astype(int); print(f"LUTA_{port}: {len(d)} quadros comparados, {bad} diferentes; câmera de {min(cams)} a {max(cams)}; {len(an)} de 42 animações vistas; {m[3] + 256 * m[4]} atrasos em {m[1] + 256 * m[2]} quadros"); sys.exit(bool(bad))
