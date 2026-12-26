#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""testar_luta.py [98|88] [shots] : plays the fight in openMSX with random keys, pauses it
now and then, and compares the emulator's screen with a model of the scene drawn from
the fighters' state alone. Needs a display (xvfb-run). OPENMSX, OPENMSX_SYSTEM_DATA."""
import json, os, random, subprocess, sys
import numpy as np
from PIL import Image
port = (sys.argv + ["98"])[1]; N = int((sys.argv + ["", "24"])[2] or 24) if len(sys.argv) > 2 else 24; D = os.path.dirname(os.path.abspath(__file__)) + "/out/luta"; T = D + "/teste" + port; os.makedirs(T, exist_ok=True)
E = json.load(open(D + "/luta.json")); V = np.fromfile(D + "/vram.bin", "u1").reshape(16, 0x40000); B = np.frombuffer(open(D + "/b1.bin", "rb").read(), "u1").astype(int); ROM = open(D + "/LUTA_98.ROM", "rb").read(); VIT = np.load(D + "/vitoria.npz"); BP, BA = (np.frombuffer(open(D + f"/{n_}.bin", "rb").read(), "u1").astype(int) for n_ in ("bp", "ba")); g = lambda n, b=B: b[E[n] - 0x8000:]; pal = np.load(D + "/pal.npy").astype(int); pal0 = pal.copy()
L0, L1 = V[0].reshape(1024, 256), V[1].reshape(1024, 256); d4 = lambda b: np.stack([V[b] >> 4, V[b] & 15], -1).reshape(2048, 256); S4 = {2: d4(2)}; PZ = np.load(D + "/poses.npz"); PO = {i: np.stack([PZ[str(i)] >> 4, PZ[str(i)] & 15], -1).reshape(4096, 256) for i in range(E["NWHO"])}; AR = np.load(D + "/arenas.npz"); NW, NS = E["NWHO"], E["NSTAGE"]; ROM = open(f"{D}/LUTA_{port}.ROM", "rb").read(); SB = lambda s: np.frombuffer(ROM[(E["STAGEBANK"] + s) * 0x4000:][:0x4000], "u1").astype(int)      # a stage: numbers, 160 colours, offsets
rnd = random.Random(int(os.environ.get("SEED", 11))); K = [(8, 0x10), (8, 0x80), (8, 0x20), (8, 0x40), (5, 0x80), (5, 0x20), (2, 0x40), (5, 1), (3, 1), (5, 8), (2, 0x80), (3, 2)] + ([(3, 0x80), (4, 2), (3, 0x40), (4, 1), (5, 4), (4, 0x10), (5, 0x40), (3, 0x20), (4, 0x20)] if os.environ.get("DOIS") else [])
t = 0; ev = []; WHO = [int(c, 36) for c in os.environ.get("QUEM", "".join("0123456789abc"[rnd.randrange(n_)] for n_ in (NW, NW, NS)))]          # first, second fighter, stage
for i in range(N):
    for _ in range(4): r, m = rnd.choice(K); ev.append(f"k {t + rnd.uniform(0, .7):.2f} {rnd.choice((.05, .3, .6))} {r} {m}")
    if i % 6 == 3: ev.append(f"after time {t + .1:.2f} {{debug write memory 0xC08E 64}}")
    if os.environ.get("PARTIDA") and i % 2: ev.append(f"after time {t + .3:.2f} {{if {{![debug read memory 0xC022]}} {{set a {rnd.choice(('0xC08D', '0xC0AD'))}; if {{[debug read memory $a]}} {{debug write memory $a 1}}}}}}")   # soon a K.O.: rounds, winner
    t += rnd.uniform(.8, 1.3); ev += [f"k {t:.2f} 0.04 8 1", f"after time {t + .06:.2f} {{set throttle on}}", f"after time {t + .28:.2f} {{foto {i}}}"]; t += .7 if os.environ.get("EXT") else 4.2
v = "VDP" if port == "98" else "V9968"
open(T + "/t.tcl", "w").write("""""" + ("set z80_freq_locked false; set z80_freq " + os.environ["TURBO"] if os.environ.get("TURBO") else "") + """
set throttle off
set maxframeskip 0
set go 0
proc k {t d r m} { after time $t "keymatrixdown $r $m"; after time [expr {$t+$d}] "keymatrixup $r $m" }
proc foto {i {n 0}} {
if {![debug read memory 0xC006]} { if {$n < 14} { k 0 0.04 8 1; after time 0.28 "foto $i [expr {$n+1}]" } else { puts stderr "SEM PAUSA $i"; set ::throttle off }; return }
set ::throttle on; after time 0.12 "assenta $i $n" }
proc assenta {i n} { if {![debug read memory 0xC006]} { foto $i [expr {$n+1}]; return }; tira $i; set ::throttle off; k 0.05 0.04 8 1 }
proc tira {i} { set o [open e_$i.bin w]; fconfigure $o -translation binary; puts -nonewline $o [debug read_block memory 0xC000 0x1000]; close $o; screenshot -raw [pwd]/f_$i.png }
proc go {} { if {$::go || [machine_info time] < 4} return; if {[debug read memory 0xC163] == 4 && [debug read memory 0xCF41] < 10} return; set ::go 1
debug write memory 0xC180 0; debug write memory 0xC1A0 0; debug write memory 0xC165 QUEM1; debug write memory 0xC166 QUEM2; debug write memory 0xC167 QUEM3; debug write memory 0xC164 4; luta }
proc luta {} { if {[debug read memory 0xC163] != 3 || [debug read memory 0xC16B]} { after time 0.05 luta; return }
catch { set ::videosource V9968 }
""".replace("QUEM1", str(WHO[0])).replace("QUEM2", str(WHO[1])).replace("QUEM3", str(WHO[2])) + "\n".join(ev) + f"""
after time {t + .3:.2f} {{ puts stderr "atrasos [expr {{[debug read memory 0xC003]+256*[debug read memory 0xC004]}}] quadros [expr {{[debug read memory 0xC001]+256*[debug read memory 0xC002]}}]"; exit }} }}
debug set_watchpoint write_mem 0xC005 {{$::wp_last_value==1}} go
after time 220 exit
""")
open(T + "/s.xml", "w").write("<!DOCTYPE settings SYSTEM 'settings.dtd'>\n<settings><settings/><bindings/></settings>\n")
for f in os.listdir(T):
    if f[:2] in ("e_", "f_", "d_"): os.remove(f"{T}/{f}")
r = subprocess.run([os.environ.get("OPENMSX", "openmsx"), "-setting", "s.xml", "-machine", "C-BIOS_V9968_JP" if port == "98" else "C-BIOS_MSX2+"] + ([] if port == "98" else ["-ext", "HRA_V9968"]) + (["-ext", os.environ["EXT"]] if os.environ.get("EXT") else []) + ["-cart", f"{D}/LUTA_{port}.ROM", "-script", "t.tcl"], cwd=T, capture_output=True, text=True, timeout=115)
info = [l for l in r.stderr.splitlines() if l.startswith("atrasos")]
s8 = lambda b: int(b) - 256 * (b > 127); YH, YA, TOP, ST, FEET = (E[k] for k in ("YH", "YA", "MTOP", "STRIP", "FEET")); C = lambda i: pal[i] * 255 / 31
# sprite sheet picture by name
def tile(n, w, h): p, q = E["P_" + n], E["G_" + n] >> 4; return S4[2][q * 256 + (p >> 4) * 16:][:h, (p & 15) * 16:][:, :w]
class Scene:
    def __init__(s, bg): s.im = C(bg).astype(float); s.n = np.zeros(212, int); s.L = []
    def add(s, x, y, ix, ps, tp=0, w=None, h=None, mir=0):                # first added = on top
        if mir: ix = ix[:, ::-1]
        w, h = ix.shape[1] if w is None else w, h or ix.shape[0]
        if w > 0: s.L.append((x, y, ix[np.arange(h) * ix.shape[0] // h][:, np.arange(w) * ix.shape[1] // w], ps, tp))
    def draw(s):
        done = np.zeros((212, 256), bool); im = s.im; out = im.copy()
        for x, y, ix, ps, tp in s.L:
            for i in range(0, ix.shape[1], 16 if ix.shape[1] % 16 == 0 and tp != 2 and ix.shape[0] not in (4, 6, 8, 10) else 999):
                if x + i < 256 and x + i + 16 > 0: s.n[max(0, y):max(0, min(212, y + (128 if ps in (2, 4, 5) and ix.shape[0] > 32 else ix.shape[0])))] += 1
            yy, xx = np.nonzero(ix); c = ix[yy, xx]; yy, xx = yy + y, xx + x; k = (yy >= 0) & (yy < 212) & (xx >= 0) & (xx < 256); yy, xx, c = yy[k], xx[k], c[k]; k = ~done[yy, xx]; yy, xx, c = yy[k], xx[k], c[k]; f = tp / 4
            out[yy, xx] = C(ps * 16 + c) * (1 - f) + im[yy, xx] * f; done[yy, xx] = True
        out[:, :8] = 0; return out
lost = [l for l in r.stderr.splitlines() if "SEM PAUSA" in l]                  # a digitised voice on the PSG holds the keys back: foto presses again
def colours():                                                             # of the chosen stage and fighters
    pal[48:64] = pal0[48:64]
    pal[96:256] = SB(WHO[2])[32:512].reshape(160, 3)
    for s_, w_, o_ in ((E["PS_RYU"], WHO[0], 0), (E["PS_KEN"], WHO[1], WHO[0] == WHO[1])): pal[16 * s_:16 * s_ + 16] = g("T_COR")[48 * (2 * w_ + o_):][:48].reshape(16, 3)
bad = lim = n = menus = 0; seen = set()
for i in range(N):
    if not os.path.exists(f"{T}/f_{i}.png"): continue
    m = np.fromfile(f"{T}/e_{i}.bin", "u1").astype(int)
    if m[0x163] != 3 or m[0x16B]: menus += 1; continue                    # the match ended, and the keys are choosing again
    WHO = [int(v) for v in m[0x165:0x168]]; colours(); cam = m[12]; st_ = SB(WHO[2]); o = st_[512 + 16 * cam:][:16]; YC = st_[1]; ys = E["ys"][WHO[2]]; n += 1
    ch = int(m[0x7F]); sf = int(m[0xFCB]); vs = int(m[0xFCD]); bgf = m[1] | 256 if sf else 0
    if (m[0x1F] or vs or ch) and not sf: pal[96:244] = np.round(pal[96:244] * .42)
    if sf:                                                                 # the turn of its colours that is on show
        turn = np.frombuffer(ROM[2 * 0x4000 + E["MPTURN"] - 0x8000:][:28 * 36], "u1").reshape(28, 12, 3).astype(int); a_ = np.array(Image.open(f"{T}/f_{i}.png").convert("RGB")).astype(float)[14:226, 32:288]; b_ = L1[512:724].astype(int) - 244; ok_ = b_ >= 0; pal[244:256] = min(turn, key=lambda p_: np.median(np.abs(a_ - (p_[np.maximum(b_, 0)] * 255 / 31)).max(-1)[ok_]))
    if m[0xFCC]: pal[81:96] = g("T_AZUL")[3:48].reshape(15, 3)
    else: pal[81:96] = 31
    if bgf: bg = L1[(512 if not bgf & 4 else 768):][:212].copy()
    elif st_[0]:                                                          # flat: one picture, or the one of the animation's turn
        full = AR[f"i{WHO[2]}_{m[13]}"]; full = np.concatenate([full, np.repeat(full[:, -1:], 512 - full.shape[1], 1)], 1); bg = full[:, o[1]:o[1] + 256].copy()
        for j, y in enumerate(ys): bg[y:y + ST] = full[y:y + ST, o[2 + j]:o[2 + j] + 256]
    else:
        bg = np.zeros((212, 256), "u1"); w = lambda a, h, k: np.concatenate([L0[a:a + h], L0[a + h:a + 2 * h]], 1)[:, o[k]:o[k] + 256]; bg[:YA] = w(2 * YA * m[13], YA, 0); bg[YA:YH] = w(E["S_FARS"], YH - YA, 0); t_ = w(E["S_MIDT"], YH - TOP, 1); bg[TOP:YH][t_ > 0] = t_[t_ > 0]; full = np.concatenate([L1[:212], L1[256:468]], 1)
        bg[YH:YC] = full[YH:YC, o[1]:o[1] + 256]
        for j, y in enumerate(ys): bg[y:y + ST] = full[y:y + ST, o[2 + j]:o[2 + j] + 256][:212 - y]
    if m[0xFD4] & 128:                                                    # the copy with a Super's shadow (sombra.asm)
        k_ = int(m[0xFD5]); x, y, w, h, sx, sy, bk, mi = map(int, m[0xFD8 + 8 * k_:][:8]); bg = L1[512 + 256 * k_:][:212].copy() if m[0xFD6 + k_] == 2 else bg; b_ = bk >> 4
        if w: p_ = PZ[str(int(m[0xF64 + (b_ >= 10)]))].reshape(2, 1024, 256)[b_ - (10 if b_ >= 10 else 3)][sy + 256 * (bk & 3):][:h, sx:sx + w]; p_ = p_[:, ::-1] if mi else p_; q_ = bg[y:y + h, x:x + w]; q_[p_ > 0] = p_[p_ > 0]; shad = globals().get("shad", 0) + 1
    for alt in (1, 2, 3):                                                # a full gauge blinks every 8 pictures; the one on show was drawn 1 to 3 pictures ago
        s = Scene(bg); fg = {k: m[0x80 + 32 * j:][:32] for j, k in enumerate(("ryu", "ken", "s1", "s2", "e1", "e2", "e3"))}; r_, k_ = fg["ryu"], fg["ken"]; one = lambda x, y, w, h, nm, pt=16: s.add(x, y, tile(nm, 16, pt), 0, 0, w, h)
        tb = lambda n_, k_: (lambda p: S4[2][(p[0] >> 4) * 256 + (p[1] >> 4) * 16:][:, (p[1] & 15) * 16:])(g(n_)[2 * k_:]); lv = g("T_VIDA"); tm = int(m[0xFB8]); la, lb = (lv[min(104, m[a_] + (0, 2, 1)[alt - 1] * (m[a_] >= q_[13]))] for a_, q_ in ((0xFBC, r_), (0xFBF, k_))); va, vb = lv[r_[13]], lv[k_[13]]
        s.add(115, 10, tb("T_REL", tm // 10)[:16, :16], 0); s.add(125, 10, tb("T_REL", tm % 10)[:16, :16], 0); one(113 - va, 15, va, 8, "CHEIO"); one(143, 15, vb, 8, "CHEIO"); one(113 - la, 15, la, 8, "FALTA"); one(143, 15, lb, 8, "FALTA")
        s.add(94, 26, tile(("VIT0", "VIT1D", "VIT2")[m[0x7C]], 16, 16), 0); s.add(146, 26, tile(("VIT0", "VIT1E", "VIT2")[m[0x7D]], 16, 16), 0)
        for x, q in ((8, r_), (232, k_)): s.add(x, 193, tb("T_NIV", min(3, q[14] // 64))[:16, :16], 0)
        for x, q in ((0, r_), (143, k_)):
            t_ = g("T_BARRA")[q[14]]; lv_ = min(3, q[14] // 64); c_ = g("T_COMP")[3 * lv_:][:3]; blk = "NIVEL2" if (m[1] - alt) & 8 else "SUPER"; nm_ = [("FORCA", "NIVEL1", "NIVEL2", blk)[k_2] for k_2 in (max(0, lv_ - 1) if lv_ < 3 else 3, lv_)]; one(113 - c_[0] if not x else 143, 198, c_[0], 6, nm_[0]); one(113 - t_ if not x else 143 + c_[0], 198, t_ - c_[0], 6, nm_[1])
        s.add(112, 2, tile("RAIO", 32, 32), 0); s.add(8, 9, tb("T_CARA", WHO[0])[:32, :32], E["PS_RYU"], mir=1); s.add(216, 9, tb("T_CARA", WHO[1])[:32, :32], E["PS_KEN"])
        for x in (27, 142): one(x, 14, 87, 10, "VAZIO")
        s.add(8, 15, tile("FAIXA", 16, 16), 0, 0, 62, 21); s.add(186, 15, tile("FAIXA", 16, 16), 0, 0, 62, 21, mir=1); N_ = E["quem"]; W_ = [32 if len(q_) < 4 else 64 for q_ in E["nome"]]; s.add(8, 41, tile("N_" + N_[WHO[0]], W_[WHO[0]], 16), 0); s.add(248 - W_[WHO[1]], 41, tile("N_" + N_[WHO[1]], W_[WHO[1]], 16), 0)
        for x in (25, 211): s.add(x, 205, tile("LEVEL", 32, 16), 0)
        for x in (24, 142): one(x, 197, 90, 8, "FUNDO")
        def obj(q, who):
            fx_ = who == "FX"; t = g("T_A_" + who, B if fx_ else BA)[8 * q[3]:]; k = (g("T_STEP") if fx_ else g("T_STEPF", BA))[5 * (t[2] + 256 * t[3] + q[4]):]; b, sx, y0, y1, w, h, ax, ay = map(int, g("T_P_" + who, B if fx_ else BP)[8 * k[0]:][:8]); dx, dy = s8(k[1]), s8(k[2]); X = int(q[0] + 256 * q[1] - cam); mir = int(q[2])
            ix = (S4[2] if who == "FX" else PO[E["quem"].index(who)])[y0 + 256 * y1 + (0 if who == "FX" else 2048 * b):][:h, sx:sx + w]; seen.add((who, int(q[3]))); s.add(X + dx - (w - 1 - ax) if mir else X - dx - ax, FEET + dy + s8(q[11]) - ay, ix, 5 if q[18] else int(q[21]) & 15, int(q[21]) >> 6, mir=mir)
        for k in ("e1", "e2", "e3"): fg[k][10] and obj(fg[k], "FX")
        for x, q in ((14, r_), (164, k_)):
            if q[16]:
                for c in str(q[22]): p = g("T_DIG")[2 * int(c):]; s.add(x, 59, S4[2][(p[0] >> 4) * 256 + (p[1] >> 4) * 16:][:16, (p[1] & 15) * 16:][:, :16], 0); x += 12
                s.add(x + 4, 59, tile("HITS", 48, 16), 0)
        if vs or ch:                                                   # the "VS", or the winner
            s.L = []; tl = lambda n_, w, h: (lambda p, q: S4[2][q * 256 + (p >> 4) * 16:][:h, (p & 15) * 16:][:, :w])(E["P_" + n_], E["G_" + n_] >> 4); up = [w_.upper() for w_ in N_]; ro = lambda w_, set_: pal.__setitem__(slice(16 * set_, 16 * set_ + 16), g("T_ROSTOP")[48 * w_:][:48].reshape(16, 3))
            def nm(w_, x, y): s.add(x - W_[w_] // 2, y, tl("N_" + up[w_], W_[w_], 16), 0)
            if vs:
                pal[48:64] = g("T_VSP")[:48].reshape(16, 3); vv = vs + alt - 1; e_ = 12 * max(0, vv - 200); ro(WHO[0], 2); ro(WHO[1], 4)
                if vv < 198: s.add(88, 113, tl("VS", 80, 64), 3 if vv < 188 else 5); nm(WHO[0], 48, 149); nm(WHO[1], 208, 149)
                s.add(12 - e_, 37, tl("ROSTO_" + up[WHO[0]], 80, 112), 2); s.add(164 + e_, 37, tl("ROSTO_" + up[WHO[1]], 80, 112), 4, mir=1)
            else:
                w_ = WHO[0 if m[0x7C] == 2 else 1]; pal[32:48] = g("T_VITP")[48 * w_:][:48].reshape(16, 3); v_ = VIT["vit"][w_].reshape(128, 128); S4[2][1920:2048] = np.stack([v_ >> 4, v_ & 15], -1).reshape(128, 256); S4[2][1472:1504, :176] = VIT["frase"][2 * w_ + int(m[0xFCE])]; b_ = (m[1] - alt) >> 1 & 31; b_ = 2 * (b_ if b_ < 16 else ~b_ & 15); pal[81] = 31, b_, b_; s.add(48, 11, tl("WINNER", 256, 48)[:, 48:208], 5); s.add(0, 11, tl("WINNER", 16, 16), 5, 1, 48, 46); s.add(208, 11, tl("WINNER", 16, 16), 5, 1, 48, 46); s.add(14, 67, tl("VIT", 144, 96), 2); nm(w_, 210, 85); s.add(170, 103, tl("VENCEU", 80, 16), 0); s.add(40, 172, tl("FRASE", 176, 32), 0)
                for x_, y_, w2, h2 in ((28, 167, 200, 1), (28, 208, 200, 1)): one(x_, y_, w2, h2, "BRANCO")
                s.add(29, 168, tl("PRETO", 16, 16), 0, 1, 198, 40)
            e = s.draw(); a = np.array(Image.open(f"{T}/f_{i}.png").convert("RGB")).astype(float); a = a[14:226, 32:288]; ok = np.abs(a - e).max(-1) <= 12; ok[s.n > 16] = True; d = int((~ok).sum())
            if alt == 1 or d < best[0]: best = d, ok, e, s
            if not d: break
            continue
        if sf: s.L = [l_ for l_ in s.L if l_[3] not in (0,) and not (l_[1] == 9 and l_[2].shape == (32, 32))]
        if sf: pass
        elif m[0x22] and m[0xFBB]: s.add(80, 79, tile("TEMPO" if m[0xFBB] == 1 else "EMPATE", 96, 32), 0)
        elif m[0x22]: s.add(88, 79, tile("KO", 80, 32), 0)
        elif ch: s.add(64, 49, tile("V_" + N_[WHO[0 if m[0x7C] == 2 else 1]], 128, 32), 0)
        elif m[0x66] > 50: s.add(80, 79, tile(f"ROUND{m[0x7E]}", 96, 32), 0)
        elif m[0x66]: s.add(88, 79, tile("LUTE", 80, 32), 0)
        for k in ("s1", "s2"): fg[k][10] and obj(fg[k], "FX")
        out = {0: (r_, k_), 1: (r_,), 2: (k_,)}[0 if not ch else 1 if m[0x7C] == 2 else 2]
        for q in out: obj(q, N_[WHO[0 if q is r_ else 1]])
        for q in out if m[0x180] and m[0xFCC] and not ch and not m[0x1F] else ():
            if q[3] == E["AN_SUPER"]: z_ = q.copy(); x_ = q[0] + 256 * q[1] + (-18 if q[2] else 18); z_[0], z_[1], z_[18] = x_ & 255, x_ >> 8, 1; obj(z_, N_[WHO[0 if q is r_ else 1]])
        for q in out: s.add(int(q[0] + 256 * q[1] - cam) - 22, FEET - 4, tile("SOMBRA", 16, 16), 0, 2, 44, 8)
        e = s.draw(); a = np.array(Image.open(f"{T}/f_{i}.png").convert("RGB")).astype(float); a = a[14:226, 32:288]; ok = np.abs(a - e).max(-1) <= 12; ok[s.n > 16] = True; d = int((~ok).sum())
        if alt == 1 or d < best[0]: best = d, ok, e, s
        if not d: break
    q, ok, e, s = best
    lim += (s.n > 16).any()
    if q > 0:
        bad += 1; yy, xx = np.nonzero(~ok); print(f"foto {i}: {q} pontos, linhas {yy.min()}-{yy.max()} colunas {xx.min()}-{xx.max()}, câmera {cam}, anim {r_[3]} {k_[3]}, sprites por linha {s.n.max()}"); Image.fromarray(np.hstack([a, e, np.repeat(~ok[..., None], 3, 2) * 255.]).clip(0, 255).astype("u1")).save(f"{T}/d_{i}.png")
print(f"LUTA_{port} {WHO}: {n} telas comparadas, {menus} nos menus, {bad} diferentes; {lim} com mais de 16 sprites numa linha; {len(seen)} animações vistas; {info} {lost or ''} rounds {sorted({(int(a[0x7C]), int(a[0x7D]), bool(a[0x7F])) for a in (np.fromfile(f"{T}/e_{i}.bin", "u1") for i in range(N) if os.path.exists(f"{T}/e_{i}.bin"))})}"); sys.exit(bool(bad or lost) or n + menus < N)
