#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""Plays a .vd9 file as the MSX would, from the file alone: 16 banks of VRAM,
the VDP commands of the lists, the Z80 cycles of each picture.

  sim.py in.vd9 [--ref original.mp4 --start s] [--mp4 out.mp4] [--machine z80-sd]"""
import argparse, struct, subprocess, sys
import numpy as np
from enc import MACHINES, VBL, CLOCK, load, YUV


def play(path, m):
    d = open(path, "rb").read(); sig, h8, vbl, N, _ = struct.unpack_from("<6sBBHB", d); assert sig == b"V9VD1\0"; H = h8 * 8
    V = np.zeros((16, 1024, 256), "u1"); ok = np.zeros((16, 1024, 256), bool); pal = np.zeros((256, 3), "u1"); page = 0; o = 512
    def ups(o):
        n, = struct.unpack_from("<H", d, o); o += 2; c = 0
        for _ in range(n):
            b, y, x, w, h = struct.unpack_from("<BHBBB", d, o); o += 6; w = w or 256; assert x + w <= 256 and y + h <= 1024 and b > 0
            V[b, y:y + h, x:x + w] = np.frombuffer(d, "u1", w * h, o).reshape(h, w); ok[b, y:y + h, x:x + w] = 1; o += w * h; c += m["cmd"] + w * h * m["up"]
        return o, c
    size, = struct.unpack_from("<I", d, o); o += 4; o, c = ups(o); pre = c + size * m["read"]
    for t in range(N):
        size, = struct.unpack_from("<H", d, o); o += 2; end = o + size; cyc = size * m["read"] + m["over"]; o, c = ups(o); cyc += c; hid = page ^ 1; A, B = V[0, page * 256:page * 256 + H], V[0, hid * 256:hid * 256 + H]
        B[:] = A; np_ = None
        if d[o]: np_ = np.frombuffer(d, "u1", 768, o + 1).reshape(256, 3); cyc += 768 * 21; o += 768
        o += 1; n, = struct.unpack_from("<H", d, o); o += 2; cyc += n * m["cmd"]
        for _ in range(n):
            sx, sy, x, y, w, h = d[o:o + 6]; o += 6; w = w or 256; assert sx + w <= 256 and sy + h <= H and x + w <= 256 and y + h <= H; B[y:y + h, x:x + w] = A[sy:sy + h, sx:sx + w]
        n, = struct.unpack_from("<H", d, o); o += 2; cyc += n * m["cmd"]
        for _ in range(n): x, y, w, h, c = d[o:o + 5]; o += 5; B[y:y + h, x:x + (w or 256)] = c
        for half in (0, 1):
            n, = struct.unpack_from("<H", d, o); o += 2; cyc += n * m["cmd"]
            for _ in range(n):
                b, sy, sx, x, y, w = struct.unpack_from("<BHBBBB", d, o); o += 7; w = w or 256; k = 2 if half else 1; s = np.s_[b, sy:sy + 8 // k, sx:sx + w // k]; assert ok[s].all()
                B[y:y + 8, x:x + w] = V[s].repeat(k, 0).repeat(k, 1)
        assert o == end; page = hid; pal = pal if np_ is None else np_
        yield (pal[B].astype("u2") * 255 // 31).astype("u1"), cyc, vbl, pre


def main():
    ap = argparse.ArgumentParser(); ap.add_argument("src"); ap.add_argument("--ref"); ap.add_argument("--start", type=float, default=0); ap.add_argument("--mp4"); ap.add_argument("--machine", default="z80-sd"); a = ap.parse_args()
    F, cyc = [], []
    for f, c, vbl, pre in play(a.src, MACHINES[a.machine]): F.append(f); cyc.append(c)
    F = np.stack(F); cyc = np.array(cyc) / (vbl * VBL); print(f"  player: {len(F)} quadros a {CLOCK / VBL / vbl:.1f}/s; Z80 ocupado {cyc.mean() * 100:.0f}% em média, {cyc.max() * 100:.0f}% no pior quadro; carga {pre / CLOCK:.1f} s")
    if a.ref:
        R = load(a.ref, vbl, a.start, len(F) * vbl * VBL / CLOCK + .5, F.shape[1])[:len(F)]; F_ = F[:len(R)]
        y = ((R.astype("f4") - F_) @ (YUV[0].astype("f4") / 2)); q = 10 * np.log10(255 ** 2 / np.maximum((y ** 2).mean((1, 2)), .1)); print(f"  luminância: {q.mean():.1f} dB em média, {q.min():.1f} no pior quadro ({q.argmin()})"); F = np.concatenate([R, F_], 2)
    if a.mp4:
        p = subprocess.Popen(["ffmpeg", "-y", "-v", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", f"{F.shape[2]}x{F.shape[1]}", "-r", f"{CLOCK / VBL / vbl:.5f}", "-i", "-", "-vf", "scale=iw*3:-2:flags=neighbor", "-c:v", "libx264", "-crf", "19", "-pix_fmt", "yuv420p", "-movflags", "+faststart", a.mp4], stdin=subprocess.PIPE)
        p.stdin.write(F.tobytes()); p.stdin.close(); p.wait()


if __name__ == "__main__":
    main()
