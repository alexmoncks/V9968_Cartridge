# SPDX-License-Identifier: MIT
"""The OPL4's memory on openMSX (640 KB), in the menus and in a fight of each fighter's song, against what luta.py put in
the ROM. OPENMSX, OPENMSX_SYSTEM_DATA as in testar_luta.py; needs the extension TESTE_OPL4_640 (a MoonSound)."""
import json, os, pickle, subprocess, sys
D = os.path.dirname(os.path.abspath(__file__)) + "/out/luta"; T = D + "/teste_opl4"; os.makedirs(T, exist_ok=True); q = pickle.load(open(D + "/opl4.pkl", "rb")); WHO = [w.lower() for w in json.load(open(D + "/luta.json"))["quem"]]
tcl = 'set throttle off\nproc g n {set f [open ' + T + '/$n.bin w]; fconfigure $f -translation binary; puts -nonewline $f [debug read_block "Sunrise MoonSound wave RAM" 0 655360]; close $f}\nproc p {l} {foreach {a v} $l {debug write memory $a $v}}\nafter time 12 {p {0xC180 0 0xC164 2}}\nafter time 45 {g menu}\n' + "".join(f"after time {46 + 14 * i} {{p {{0xC165 0 0xC166 {i} 0xC167 1 0xC164 4}}}}\nafter time {59 + 14 * i} {{g {w}}}\n" for i, w in enumerate(WHO)) + f"after time {60 + 14 * len(WHO)} exit\n"
open(T + "/t.tcl", "w").write(tcl); subprocess.run([os.environ.get("OPENMSX", "openmsx"), "-machine", "C-BIOS_V9968_JP", "-ext", "TESTE_OPL4_640", "-cart", D + "/LUTA_98.ROM", "-script", T + "/t.tcl"], capture_output=True, timeout=400); bad = 0
for n in ["menu"] + WHO:
    m = open(f"{T}/{n}.bin", "rb").read(); a, r = q["skip"]; v = q["voices"]; e = []; h = len(q["songs"]["songs"][WHO[0]]["heads"]); lo = 0x300
    if m[:lo] != v[:lo] or m[a + r:a + r + len(v) - a] != v[a:]: e.append("vozes")
    if m[q["base"] - 1:q["base"]] and a + r + len(v) - a > q["base"]: e.append("vozes sobre os instrumentos")
    for name in {"selecao", n if n != "menu" else "selecao"} & (set(q["songs"]["songs"]) - {"vs"}):
        s = q["songs"]["songs"][name]; x = q["base"]; k = len(s["heads"].rstrip(b"\0")) // 12
        if name == n and m[lo:lo + h] != s["heads"]: e.append(f"cabeçalhos de {name}")
        for o, c in s["pieces"]:
            if m[x:x + 512 * c] != q["songs"]["pool"][o:o + 512 * c]: e.append(f"{name} em {x:05X}h")
            x += 512 * c
    bad += bool(e); print(n, "ok" if not e else e)
sys.exit(bad)
