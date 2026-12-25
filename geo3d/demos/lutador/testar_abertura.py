#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""testar_abertura.py [98|88] [shots] : plays the opening in openMSX and compares its scenes
with the pictures drawn by abertura.py. Needs a display (xvfb-run). OPENMSX, OPENMSX_SYSTEM_DATA, EXT."""
import json, os, pickle, subprocess, sys
import numpy as np
from PIL import Image
import filme
port = (sys.argv + ["98"])[1]; N = int((sys.argv + ["", ""])[2] or 60); HERE = os.path.dirname(os.path.abspath(__file__)); D = HERE + "/out/luta"; T = D + "/abre" + port + os.environ.get("EXT", ""); os.makedirs(T, exist_ok=True)
o = pickle.load(open(HERE + "/out/abertura.pkl", "rb"))[1]; F = pickle.load(open(D + "/filme.pkl", "rb")); E = json.load(open(D + "/luta.json")); rom = open(f"{D}/LUTA_{port}.ROM", "rb").read()
v = "VDP" if port == "98" else "V9968"
for f in os.listdir(T): f[:2] in ("e_", "f_", "d_") and os.remove(f"{T}/{f}")
open(T + "/t.tcl", "w").write(f"""{"set z80_freq_locked false; set z80_freq " + os.environ["TURBO"] if os.environ.get("TURBO") else ""}
set throttle off
set maxframeskip 0
set n 0; set m4 0; set m -1; set z {{}}
proc olha {{}} {{ set k [debug read memory 0xC163]; set d [debug read memory 0xC180]; if {{"$k $d" ne $::m}} {{ set ::m "$k $d"; puts stderr "modo $k demo $d em [format %.2f [machine_info time]] s, atrasos [expr {{[debug read memory 0xC003]+256*[debug read memory 0xC004]}}], partes [debug read memory 0xCF40] [debug read memory 0xCF41] [debug read memory 0xCF42] [debug read memory 0xCF43] [debug read memory 0xCF44] [debug read memory 0xCF45] [debug read memory 0xCF46] [debug read memory 0xCF47] [debug read memory 0xCF48] [debug read memory 0xCF49] opl [expr {{[debug read memory 0xC1AF]+256*[debug read memory 0xC1B0]}}] musica [debug read memory 0xC1B7]"; if {{$k == 0 && $::m4}} {{ after time 1 exit }}; if {{$k == 4}} {{ set ::m4 1 }} }}; after time 0.01 olha }}
proc foto {{}} {{ if {{[debug read memory 0xC163] == 4 && [debug read memory 0xC16B] == 0}} {{ set ::throttle on; after time 0.05 tira; return }}; after time 0.1 foto }}
proc tira {{}} {{ set f [open e_$::n.bin w]; fconfigure $f -translation binary; puts -nonewline $f [debug read_block memory 0xC000 0x200]; close $f; screenshot -raw [pwd]/f_$::n.png; incr ::n; set ::throttle off; after time {23 / N:.3f} foto }}
after time 4 {{ catch {{ set ::videosource V9968 }}; olha; foto }}
""" + """after time 48 { puts -nonewline stderr "modo ? parado: PC [format %04x [reg PC]] SP [format %04x [reg SP]] pilha "; for {set i 0} {$i<16} {incr i 2} {set p [expr {[reg SP]+$i}]; puts -nonewline stderr "[format %04x [expr {[debug read memory $p]+256*[debug read memory [expr {$p+1}]]}]] "}; puts stderr ""; exit }
""")
open(T + "/s.xml", "w").write("<!DOCTYPE settings SYSTEM 'settings.dtd'>\n<settings><settings/><bindings/></settings>\n")
r = subprocess.run([os.environ.get("OPENMSX", "openmsx"), "-setting", "s.xml", "-machine", "C-BIOS_V9968_JP" if port == "98" else "C-BIOS_MSX2+"] + ([] if port == "98" else ["-ext", "HRA_V9968"]) + (["-ext", os.environ["EXT"]] if os.environ.get("EXT") else []) + ["-cart", f"{D}/LUTA_{port}.ROM", "-script", "t.tcl"], cwd=T, capture_output=True, text=True, timeout=110)
print("\n".join(l for l in r.stderr.splitlines() if l.startswith("modo") or "rror" in l))
# where each record is in the ROM
at = {}; k = 0; b = E["SCRBANK"]; i = 0; rec = []
while True:
    q = rom[b * 0x4000 + i]
    if not q: b += 1; i = 0; continue
    rec.append(rom[b * 0x4000 + i:][:q]); at[b, 0x8000 + i + q] = len(rec) - 1; i += q
    if rec[-1][1] == 4: break
step = {i: d for _, d, i in F["steps"]}; o.planes["final"] = V = np.fromfile(D + "/vram.bin", "u1").reshape(16, 0x40000)[9].reshape(1024, 256)[768:980]; p = np.zeros((256, 3)); p[:96] = F["base"] * 255 / 31; p[96:96 + len(F["cols"])] = F["cols"]; o.pal.append(p); bad = n = tear = 0; seen = {}
for i in range(N * 2):
    if not os.path.exists(f"{T}/f_{i}.png"): break
    m = np.fromfile(f"{T}/e_{i}.bin", "u1").astype(int); key = (int(m[0x183]), int(m[0x184] + 256 * m[0x185])); r_ = at.get(key)
    if r_ is None or m[0x163] != 4: continue
    a = np.array(Image.open(f"{T}/f_{i}.png").convert("RGB")).astype(float)[14:226, 32:288]; best = None; js = [j for j in range(r_, max(-1, r_ - 7), -1) if j in step][:4]
    for j in js:
        e = o.draw(step[j]); ok = np.abs(a - e).max(-1) <= 14; ok[:, :8] = True; d = int((~ok).sum())
        if best is None or d < best[0]: best = d, j, e, ok
        if not d: break
    if best is None: continue
    n += 1; d, j, e, ok = best
    if d and d < 6000 and np.nonzero(~ok)[0].max() < 40: tear += 1; continue   # 240 colours take a little longer than the blank: for one picture the first lines have some of the old ones
    if d: bad += 1; yy, xx = np.nonzero(~ok); print(f"foto {i}: registro {j} (de {r_}), {step[j]['plane']}: {d} pontos, linhas {yy.min()}-{yy.max()} colunas {xx.min()}-{xx.max()}"); Image.fromarray(np.hstack([a, e, np.repeat(~ok[..., None], 3, 2) * 255.]).clip(0, 255).astype("u1")).save(f"{T}/d_{i}.png")
print(f"abertura em {port}h: {n} telas comparadas, {bad} diferentes; {tear} com a paleta ainda chegando"); sys.exit(bool(bad) or n < 10)
