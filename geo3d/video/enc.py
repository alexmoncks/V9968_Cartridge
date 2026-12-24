#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Video encoder for the V9968 with 4 MB (SCREEN 8, one 256-colour palette a scene).

  enc.py in.mp4 out.vd9 [--vbl 5] [--machine z80-sd] [--start s] [--time s] [--height n]

vbl: vertical blanks per picture (5 = 12 pictures a second). The format is in
README.md; sim.py plays the file as the MSX would."""
import argparse, ctypes as ct, json, os, struct, subprocess, sys, time
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); W = 256
CAP, HCAP = 14 * 4096, 16384          # tiles in banks 1-14, half tiles in bank 15
WINDOW = CAP - 16384                  # tiles that may still be used: the rest may be overwritten ahead
# Z80 cycles: read = a byte from the disk to RAM, up = a byte from RAM to VRAM,
# cmd = one VDP command from the list, over = page copy, flip, loop; share =
# the part of the time the video may take (the rest: DOS, sound)
# z80-slow: a slow disk interface
MACHINES = {"z80-sd": dict(read=22, up=21, cmd=380, over=8000, share=.80), "z80-rom": dict(read=0, up=23, cmd=380, over=8000, share=.80),
            "z80-slow": dict(read=40, up=23, cmd=500, over=12000, share=.75)}
CLOCK, VBL = 3579545, 59736           # Hz, cycles between vertical blanks
SKIP, MOVE, FILL, DICT, NEW, HALF = range(6)
YUV = np.array([[.299, .587, .114], [-.169, -.331, .5], [.5, -.419, -.081]]) * np.array([[2.], [1.6], [1.6]])

if not os.path.exists(HERE + "/core.so") or os.path.getmtime(HERE + "/core.so") < os.path.getmtime(HERE + "/core.c"):
    subprocess.check_call(["gcc", "-O3", "-march=native", "-fopenmp", "-shared", "-fPIC", "-o", HERE + "/core.so", HERE + "/core.c"])
C = ct.CDLL(HERE + "/core.so"); C.decide.restype = ct.c_double
p = lambda a: a.ctypes.data_as(ct.c_void_p)


def load(path, vbl, start, dur, height):
    q = json.loads(subprocess.check_output(["ffprobe", "-v", "error", "-select_streams", "v", "-show_entries", "stream=width,height", "-of", "json", path]))["streams"][0]
    H = height or min(208, round(W * q["height"] / q["width"] / 8) * 8)
    cmd = ["ffmpeg", "-v", "error"] + (["-ss", str(start)] if start else []) + ["-i", path] + (["-t", str(dur)] if dur else [])
    raw = subprocess.check_output(cmd + ["-vf", f"fps={CLOCK / VBL / vbl:.5f},scale={W}:{H}:force_original_aspect_ratio=increase:flags=area,crop={W}:{H}", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"])
    return np.frombuffer(raw, "u1").reshape(-1, H, W, 3)


def nearest(a, pal):
    a = np.ascontiguousarray(a.reshape(-1, 3), "f4"); o, e = np.empty(len(a), "u1"), np.empty(len(a), "f4"); pal = np.ascontiguousarray(pal, "f4")
    C.nearest(p(a), len(a), p(pal), len(pal), p(o), p(e)); return o, e


def palette(px):
    """256 colours of 5:5:5 for these RGB dots (k-means in the metric space)."""
    from PIL import Image
    im = Image.fromarray(px.reshape(1, -1, 3)).quantize(256, Image.MEDIANCUT, dither=0)
    c = np.array((im.getpalette()[:768] + [0] * 768)[:768], "f4").reshape(256, 3); x = px.astype("f4"); m = x @ YUV.T.astype("f4")
    for _ in range(12):
        o, e = nearest(m, c @ YUV.T); n = np.bincount(o, minlength=256)
        s = np.stack([np.bincount(o, x[:, k], 256) for k in range(3)], 1); worst = iter(np.argsort(-e))
        for i in range(256): c[i] = s[i] / n[i] if n[i] else x[next(worst)]
    return np.clip(np.round(c * 31 / 255), 0, 31).astype("u1")


tiles8 = lambda a: a.reshape(a.shape[0] // 8, 8, 32, 8, *a.shape[2:]).swapaxes(1, 2).reshape(-1, 64, *a.shape[2:])


class Encoder:
    def __init__(s, path, vbl, mach, start, dur, height):
        s.rgb = load(path, vbl, start, dur, height); s.N, s.H = s.rgb.shape[:2]; s.nb = 32 * s.H // 8; s.vbl = vbl; s.m = MACHINES[mach]
        s.P = vbl * VBL * s.m["share"] - s.m["over"]
        s.cost = np.array([s.m["cmd"] + 6 * s.m["read"], 10, 64 * (s.m["read"] + s.m["up"]) + 15, 16 * (s.m["read"] + s.m["up"]) + 15], "f8")
        small = s.rgb[:, ::4, ::4].astype("f4") @ YUV[0].astype("f4"); s.cuts = [0]
        hist = np.stack([np.histogram(f, 32, (0, 512))[0] for f in small]) / small[0].size
        for t in range(1, s.N):
            if np.abs(small[t] - small[t - 1]).mean() > 36 and np.abs(hist[t] - hist[t - 1]).sum() > .35 and t - s.cuts[-1] >= 3: s.cuts.append(t)
        rng = np.random.default_rng(1); s.pals = []
        for a, b in zip(s.cuts, s.cuts[1:] + [s.N]):
            px = s.rgb[a:b].reshape(-1, 3); s.pals.append(palette(px[rng.integers(0, len(px), min(60000, len(px)))]))

    def reset(s):
        s.prev = np.zeros((s.H, W), "u1"); s.tix = np.zeros((CAP, 64), "u1"); s.nt = s.nh = 0; s.scene = -1

    def prepare(s, t):
        """Everything about picture t that does not depend on lambda."""
        if t in s.cuts:
            s.scene = s.cuts.index(t); pal = s.pals[s.scene].astype("f4") * 255 / 31; s.pc = np.round(pal @ YUV.T).astype("i2").copy()
            s.tc = s.pc[s.tix]; s.tm = s.tc.mean(1, dtype="f4").copy()
        src = np.round(s.rgb[t].astype("f4") @ YUV.T).astype("i2").copy(); prev = s.pc[s.prev].copy(); nb = s.nb
        q, _ = nearest(src, s.pc); s.q = tiles8(q.reshape(s.H, W)); st = tiles8(src).astype("i4")
        half = st.reshape(nb, 4, 2, 4, 2, 3).mean((2, 4)); hq, _ = nearest(half, s.pc); s.hq = hq.reshape(nb, 16)
        big = s.pc[s.hq.reshape(nb, 4, 4).repeat(2, 1).repeat(2, 2)].reshape(nb, 64, 3)
        d = lambda a: ((st - a) ** 2).sum((1, 2)).astype("i4")
        sd, nd, hd = d(tiles8(prev)), d(s.pc[s.q]), d(big)
        i = lambda n: np.zeros(n, "i4"); mv, md, tid, td, fc, fd = i(2 * nb), i(nb), i(nb), i(nb), i(nb), i(nb); lo = max(0, s.nt - WINDOW)
        C.search(p(src), p(prev), s.H, 24, 16, p(s.tc), p(s.tm), lo, s.nt, CAP, p(s.pc), 256, p(mv), p(md), p(tid), p(td), p(fc), p(fd))
        s.st = (src, prev, mv, md, tid, td, fc, fd, sd, nd, hd)

    def modes(s, lam):
        src, prev, mv, md, tid, td, fc, fd, sd, nd, hd = s.st; o = np.zeros((s.nb, 4), "i4")
        C.decide(p(src), p(prev), s.H, p(s.tc), p(s.pc), p(mv), p(md), p(tid), p(td), p(fc), p(fd), p(sd), p(nd), p(hd), p(s.cost), ct.c_double(lam), p(o)); return o

    def ops(s, o):
        """The command lists of a picture and their cycles."""
        o = o.copy(); isn, ish = o[:, 0] == NEW, o[:, 0] == HALF; nn, nh = int(isn.sum()), int(ish.sum())
        o[isn, 1] = (s.nt + np.arange(nn)) % CAP; o[ish, 1] = (s.nh + np.arange(nh)) % HCAP; o[isn, 0] = DICT
        g = o[:, :3].reshape(-1, 32, 3).tolist(); R = s.H // 8; used = [[0] * 32 for _ in range(R)]; L = {MOVE: [], FILL: [], DICT: [], HALF: []}
        for y in range(R):
            for x in range(32):
                m, a, b = g[y][x]
                if used[y][x] or m == SKIP: continue
                w = h = 1
                if m in (MOVE, FILL):
                    while x + w < 32 and g[y][x + w] == g[y][x] and not used[y][x + w]: w += 1
                    while y + h < R and all(g[y + h][k] == g[y][x] and not used[y + h][k] for k in range(x, x + w)): h += 1
                    for j in range(y, y + h):
                        for k in range(x, x + w): used[j][k] = 1
                else:
                    per = 32 if m == DICT else 64
                    while x + w < 32 and g[y][x + w][0] == m and g[y][x + w][1] == a + w and (a + w) % per: w += 1
                    for k in range(x, x + w): used[y][k] = 1
                L[m].append((x * 8, y * 8, w * 8, h * 8, a, b))
        n = sum(map(len, L.values())); cyc = n * s.m["cmd"] + s.m["read"] * (6 * n + 12)
        up = nn * s.cost[2] + nh * s.cost[3] + (nn // 32 + (nn > 0) + (nh > 0)) * (s.m["cmd"] + 6 * s.m["read"])
        return L, cyc, up, isn, ish

    def commit(s, o, L, isn, ish):
        out = tiles8(s.prev).copy(); new = s.q[isn]; ids = (s.nt + np.arange(len(new))) % CAP
        s.tix[ids] = new; s.tc[ids] = s.pc[new]; s.tm[ids] = s.tc[ids].mean(1, dtype="f4"); pr = s.prev
        for n in np.flatnonzero((o[:, 0] != SKIP) & ~isn & ~ish):
            m, a, b = o[n, :3]; x, y = n % 32 * 8, n // 32 * 8
            out[n] = pr[y + b:y + b + 8, x + a:x + a + 8].reshape(64) if m == MOVE else a if m == FILL else s.tix[a]
        out[isn] = new; out[ish] = s.hq[ish].reshape(-1, 4, 4).repeat(2, 1).repeat(2, 2).reshape(-1, 64)
        s.prev = out.reshape(-1, 32, 8, 8).swapaxes(1, 2).reshape(s.H, W).copy(); s.nt += len(new); s.nh += int(ish.sum()); return new, s.hq[ish]

    def run(s, preload, log=True):
        lam0 = 3.0; s.reset(); u = np.zeros(s.N)
        for t in range(s.N):                                    # pass 1: how hard each picture is
            s.prepare(t); o = s.modes(lam0); L, cyc, up, a, b = s.ops(o); u[t] = cyc + up; s.commit(o, L, a, b)
        s.reset(); credit = preload; F = []; cu = np.cumsum(u + .02 * s.P)
        for t in range(s.N):                                    # pass 2: inside the time there is
            s.prepare(t); base = cu[t - 1] if t else 0
            r = ((credit + s.P * np.arange(1, s.N - t + 1)) / (cu[t:] - base)).min(); goal = min(credit + s.P, r * (u[t] + .02 * s.P))
            lo, hi = np.log(.05), np.log(3000.); best = None
            for _ in range(10):
                mid = (lo + hi) / 2; o = s.modes(np.exp(mid)); x = s.ops(o)
                if x[1] + x[2] <= goal and x[1] <= s.P: hi = mid; best = (o, x, mid)
                else: lo = mid
            if best is None: o = s.modes(1e9); best = (o, s.ops(o), hi)
            o, (L, cyc, up, a, b), lam = best; new, hn = s.commit(o, L, a, b); credit += s.P - cyc - up
            F.append(dict(L=L, cyc=cyc, up=up, new=new, half=hn, lam=float(np.exp(lam)), modes=np.where(a, NEW, o[:, 0]), pal=s.scene if t in s.cuts else None))
        s.F = F; return F

    def write(s, path, preload):
        """Uploads as late as possible, but never late: backwards from the end."""
        item = s.m["read"] + s.m["up"]; Q = []; it = ih = 0
        for t, f in enumerate(s.F):
            for k in f["new"]: Q.append((t, 0, it % CAP, k)); it += 1
            for k in f["half"]: Q.append((t, 1, ih % HCAP, k)); ih += 1
        slots = [[] for _ in range(s.N)]; pre = []; i = len(Q) - 1
        for t in range(s.N - 1, -1, -1):
            room = s.P - s.F[t]["cyc"] - 4 * (s.m["cmd"] + 6 * s.m["read"])
            while i >= 0 and Q[i][0] >= t and room > 0:
                c = len(Q[i][3]) * item + 25
                if c > room: break
                slots[t].append(Q[i]); room -= c; i -= 1
            # what does not fit goes to earlier pictures: their deadline moves
            for j in range(i, -1, -1):
                if Q[j][0] < t: break
                Q[j] = (t - 1,) + Q[j][1:]
        while i >= 0: pre.append(Q[i]); i -= 1
        def strips(q):
            q = sorted(q[::-1], key=lambda e: e[1]); out = bytearray(); n = 0; k = 0
            while k < len(q):
                _, h, a, _ = q[k]; per, sz = (64, 4) if h else (32, 8); w = 1
                while k + w < len(q) and q[k + w][1] == h and q[k + w][2] == a + w and (a + w) % per: w += 1
                d = np.stack([e[3] for e in q[k:k + w]]).reshape(w, sz, sz).swapaxes(0, 1).tobytes()
                y = (a // per % (256 if h else 128)) * sz; out += struct.pack("<BHBB", 15 if h else 1 + a // 4096, y, a % per * sz, w * sz & 255) + bytes([sz]) + d; n += 1; k += w
            return struct.pack("<H", n) + out
        with open(path, "wb") as f:
            f.write(struct.pack("<6sBBHB", b"V9VD1\0", s.H // 8, s.vbl, s.N, len(s.pals)).ljust(512, b"\0")); b = strips(pre); f.write(struct.pack("<I", len(b)) + b); s.pre = len(b)
            for t, fr in enumerate(s.F):
                b = bytearray(strips(slots[t])); b += b"\0" if fr["pal"] is None else b"\1" + s.pals[fr["pal"]].tobytes(); L = fr["L"]
                b += struct.pack("<H", len(L[MOVE])) + b"".join(bytes([x + a & 255, y + v, x, y, w & 255, h]) for x, y, w, h, a, v in L[MOVE])
                b += struct.pack("<H", len(L[FILL])) + b"".join(bytes([x, y, w & 255, h, a]) for x, y, w, h, a, _ in L[FILL])
                for k, per, sz in ((DICT, 32, 8), (HALF, 64, 4)):
                    b += struct.pack("<H", len(L[k]))
                    for x, y, w, h, a, _ in sorted(L[k], key=lambda e: e[4] // 4096 if k == DICT else 0):
                        b += struct.pack("<BHBBBB", 1 + a // 4096 if k == DICT else 15, (a // per % (128 if k == DICT else 256)) * sz, a % per * sz, x, y, w & 255)
                f.write(struct.pack("<H", len(b)) + b)
            return f.tell()


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("src"); ap.add_argument("out"); ap.add_argument("--vbl", type=int, default=5); ap.add_argument("--machine", default="z80-sd", choices=MACHINES)
    ap.add_argument("--start", type=float, default=0); ap.add_argument("--time", type=float, default=0); ap.add_argument("--height", type=int, default=0); ap.add_argument("--preload", type=float, default=2.0, help="seconds of loading before the first picture")
    a = ap.parse_args(); t0 = time.time(); e = Encoder(a.src, a.vbl, a.machine, a.start, a.time, a.height); pre = a.preload * CLOCK * e.m["share"]; F = e.run(pre); n = e.write(a.out, pre)
    c = np.bincount(np.concatenate([f["modes"] for f in F]), minlength=6) / (e.N * e.nb) * 100; lam = [f["lam"] for f in F]
    print(f"{os.path.basename(a.src)}: {e.N} quadros de 256x{e.H}, {len(e.cuts)} cena(s), {n / 1024:.0f} KB ({(n - e.pre) / e.N / 1024:.1f} KB por quadro, carga inicial {e.pre / 1024:.0f} KB), {time.time() - t0:.0f} s")
    print("  blocos: " + ", ".join(f"{k} {v:.1f}%" for k, v in zip(("iguais", "movidos", "lisos", "dicionário", "novos", "meia resolução"), c)) + f"; lambda {min(lam):.2f} a {max(lam):.1f}")


if __name__ == "__main__":
    main()
