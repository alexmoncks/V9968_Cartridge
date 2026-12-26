#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Runs the ROM in openMSX and compares each screen, dot by dot, with the model made
from the layers. testar.py [98|88] [machine] [screens]; OPENMSX = the emulator to use."""
import os, subprocess, sys, tempfile
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); D = HERE + "/out"; port, mach, n = (sys.argv[1:] + ["98", "C-BIOS_V9968_JP", "10"][len(sys.argv) - 1:])[:3]; n = int(n); T = tempfile.mkdtemp(prefix="patio"); E = {k: v for k, v in np.load(D + "/modelo.npz", allow_pickle=True).items()}
tcl = f'''set throttle off
foreach {{o v}} {{maxframeskip 0 minframeskip 0 gamma 1 brightness 0 contrast 0 noise 0 blur 0 scanline 0 scale_algorithm simple}} {{catch {{set $o $v}}}}
if {{{int(os.environ.get("MHZ", "0"))}}} {{set z80_freq_locked off; set z80_freq {int(os.environ.get("MHZ", "0"))}}}
if {{[string match *R800* {mach}]}} {{after time 3 {{catch {{debug write ioports 0xE4 6; debug write ioports 0xE5 0x40}}}}}}
proc b a {{debug read memory $a}}
proc w a {{expr {{[b $a]+256*[b [expr {{$a+1}}]]}}}}
after time 4 {{catch {{set videosource V9968}}}}
set i 0
proc foto {{}} {{ debug write memory 0xC029 1; set ::throttle on; after time 0.4 pega }}
proc pega {{}} {{ global i
  puts stderr "F $i [b 0xC007] [w 0xC032] [w 0xC034] [b 0xC01B] [w 0xC01C] [b 0xC02A]"
  screenshot -raw {T}/f_$i.png; incr i; debug write memory 0xC029 0; set ::throttle off
  if {{$i<{n}}} {{after time 1.37 foto}} else {{ puts stderr "Q [w 0xC001] [w 0xC003]"; exit }} }}
after time 11 foto
after time 90 exit
{os.environ.get("TCL", "")}'''
open(T + "/t.tcl", "w").write(tcl); ext = os.environ.get("EXT", "").split(); r = subprocess.run([os.environ.get("OPENMSX", "openmsx"), "-machine", mach] + sum((["-ext", x] for x in ext), []) + ["-cart", f"{D}/PATIO_{port}.ROM", "-script", T + "/t.tcl"], capture_output=True, text=True); L = [l.split() for l in r.stderr.splitlines() if l[:2] in ("F ", "Q ")]
if not L: sys.exit("o emulador não respondeu:\n" + r.stderr[-800:])
hz = int(E["HZ"]); pal = np.round(E["pal"].astype(float) * 255 / 31)


sg = lambda v: v - 65536 * (v > 32767)


def model(cam, far, near, slow):
    o = np.zeros((212, 256), "u1")
    for k, y, lay, ob, x in E["ordem"]:
        im = E["i_" + k]; x = x + (0, far, near)[ob] - int(E["offs"][lay][cam]); a, b = max(0, x), min(256, x + im.shape[1])
        if b > a: c = im[:, a - x:b - x]; o[y:y + im.shape[0], a:b][c > 0] = c[c > 0]
    for i, v in enumerate(E["floor_o"][slow][cam]): o[hz + i] = E["floor"][i, v:v + 256]
    return pal[o]


bad = 0
for q in L:
    if q[0] == "Q": print("quadros", q[1], "atrasos", q[2]); continue
    i, cam, far, near, fps, sp, slow = map(int, q[1:]); far, near = sg(far), sg(near); im = np.array(Image.open(f"{T}/f_{i}.png").convert("RGB")).astype(float); im = im[(im.shape[0] - 212) // 2:][:212, (im.shape[1] - 256) // 2:][:, :256]; m = model(cam, far, near, 2 if port == "88" else slow // 2); d = np.abs(im - m).max(-1) > 12; d[:, :8] = 0; d[4:16] = 0; flat = im.std() < 20 or m.std() < 20; bad += d.any() or flat; y = np.flatnonzero(d.any(1))
    print(f"tela {i}: câmera {cam}, trem longe {far}, perto {near}, {fps} por segundo, laço {sp}: {int(d.sum())} pontos diferentes" + (f", linhas {y[0]} a {y[-1]}" if len(y) else "") + (" - TELA SEM IMAGEM" if flat else ""))
print(f"{len(L) - 1} telas, {bad} com erro ({T})"); sys.exit(bad > 0)
