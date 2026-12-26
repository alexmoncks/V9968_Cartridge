# SPDX-License-Identifier: MIT
"""PSG sound effects, one step a blank: (period, volume, noise period or None, tone on)."""
import math


def sweep(n, p0, p1, v0, v1, noise=None, tone=True, curve=1.0):
    o = []
    for i in range(n):
        t = i / max(1, n - 1); nz = None if noise is None else round(noise[0] + (noise[1] - noise[0]) * t); o.append((round(p0 * (p1 / p0) ** (t ** curve)), round(v0 + (v1 - v0) * t), nz, tone))
    return o


hz = lambda f: max(1, min(4095, round(111861 / f)))
notes = lambda seq, n, v=12: [(hz(440 * 2 ** ((m - 69) / 12)), max(3, v - i // 2), None, True) for m, k in seq for i in range(n * k)]
EFFECTS = {
    "golpe": sweep(6, 300, 300, 9, 3, (6, 16), False),
    "golpe_forte": sweep(9, 300, 300, 12, 3, (12, 28), False),
    "acerto": sweep(3, 260, 420, 15, 13, (10, 14)) + sweep(7, 500, 1300, 12, 2, (16, 28)),
    "acerto_forte": sweep(4, 300, 700, 15, 15, (14, 20)) + sweep(14, 800, 2400, 14, 2, (22, 31)),
    "defesa": sweep(3, 180, 240, 13, 12, (4, 8)) + sweep(6, 240, 420, 10, 2, (8, 14)),
    "tiro": sweep(8, 900, 260, 9, 14, (28, 10)) + sweep(22, 260, 700, 13, 2, (10, 24)),
    "explosao": sweep(26, 1500, 3200, 15, 1, (18, 31)),
    "gancho": sweep(18, 700, 150, 11, 13, (20, 6)) + sweep(10, 150, 260, 11, 2, (6, 12)),
    "giro": [x for _ in range(4) for x in sweep(8, 420, 260, 6, 12, (20, 8), False)],
    "pulo": sweep(8, 520, 260, 9, 4),
    "chao": sweep(6, 1400, 2600, 13, 4, (26, 31)),
    "carga": [(hz(220 * 2 ** (i / 14)), 8 + i // 8, None, bool(i % 4 < 3)) for i in range(48)],
    "ko": sweep(8, 500, 2000, 15, 14, (10, 31)) + sweep(40, 1800, 3600, 14, 1, (24, 31)),
    "vitoria": notes([(67, 1), (72, 1), (76, 1), (79, 2), (76, 1), (79, 4)], 7, 13),
}


def tables(org):
    """Pointers (word) to the effects, then 4 bytes a step: period low, period high | flags, volume, noise. FFh ends."""
    head = 2 * len(EFFECTS); body = b""; ptr = b""
    for e in EFFECTS.values():
        ptr += (org + head + len(body)).to_bytes(2, "little")
        for p, v, n, t in e: body += bytes([p & 255, p >> 8 | (0 if t else 0x80) | (0x40 if n is not None else 0), v, n or 0])
        body += b"\0\xff"
    return ptr + body


# ---------------------------------------------------------------- OPL4 and digitised PSG
import os
import subprocess
import numpy as np
from memo import memo

RATE = 22050                    # the music; 456 samples are exactly 64 steps of the OPL4's timer 2
CHUNK, RING, PERBANK = 456, 70, 35
SRATE = 11025                   # samples: with the songs' instruments they fill 508 KB; for 256 KB, as many as fit
SAY = "round um dois tres lute ko voce vence perde".split()
HEAD = 0x600                    # headers of the waves, then the ring, then the samples
PSGRATE = 7600


@memo
def read(path, rate, a=None, b=None):
    c = ["ffmpeg", "-v", "error"] + (["-ss", str(a)] if a is not None else []) + ["-i", path] + (["-t", str(b - a)] if a is not None else [])
    return np.frombuffer(subprocess.check_output(c + ["-ac", "1", "-ar", str(round(rate)), "-f", "f32le", "-"]), "<f4").copy()


def resample(x, n):
    return np.interp(np.linspace(0, len(x), n, endpoint=False), np.arange(len(x)), x)


def s8(x, seed=1):
    r = np.random.default_rng(seed); d = r.uniform(-.5, .5, len(x)) + r.uniform(-.5, .5, len(x))
    return (np.clip(np.round(x * 126 + d * .5), -127, 127).astype("i1")).view("u1")


def shape(x, peak, rate):
    x = x - x.mean(); x = x / max(1e-6, np.abs(x).max()) * peak; n = int(rate * .004); x[:n] *= np.linspace(0, 1, n); m = int(rate * .03); x[-m:] *= np.linspace(1, 0, m); return x


def header(start, length, loop):
    """12 bytes: 8 bits, start, loop, end (two's complement); attack at once, no decay, quick release."""
    e = (0x10000 - length) & 0xFFFF; return bytes([start >> 16 & 63, start >> 8 & 255, start & 255, loop >> 8, loop & 255, e >> 8, e & 255, 0, 0xF0, 0, 0xFF, 0])


def build(cfg, base, names, log=print, film=None, who=("ryu", "ken")):
    """cfg: the [sons] lines. -> dict: music (bytes), image (OPL4 RAM), tables, or None without files."""
    files = {k: os.path.join(base, cfg[k].split()[0]) for k in ("musica", "vozes", "efeitos", "narrador") if k in cfg}; ok = {k for k, f in files.items() if os.path.exists(f)}
    if not ok: return None
    if "musica" in ok:
        a, b = map(float, cfg["musica"].split()[1:3]); x = read(files["musica"], RATE); ni = round(a * RATE / CHUNK); nl = round((b - a) * RATE / CHUNK)
        lo, hi = int(a * RATE), int(b * RATE); intro = resample(x[:lo], ni * CHUNK); loop = resample(x[lo:hi], nl * CHUNK); f = int(.02 * RATE); w = np.linspace(0, 1, f); pre = x[lo - f:lo]
        loop[-f:] = loop[-f:] * (1 - w) + pre * w; m = np.concatenate([intro, loop]); music = s8(np.tanh(m / np.percentile(np.abs(m), 99.5) * .9) * .98)
    else: ni, nl = 0, RING * 2; music = np.zeros(nl * CHUNK, "u1")
    music2 = b""
    if film:                                                       # the opening's: from a second of the video on, as fast as the V9968's blanks, then silence
        f, t0, t1, speed = film; y = read(f, RATE, t0, t1); y[-(RATE // 4):] *= np.linspace(1, 0, RATE // 4); n = round(len(y) / speed / CHUNK); y = resample(y, n * CHUNK); music2 = s8(np.tanh(y / np.percentile(np.abs(y), 99.5) * .9) * .98).tobytes() + bytes(CHUNK)
    want = cfg.get("psg", "").split(); L = []; psg = {}
    for k, v in cfg.items():
        m = v.split()
        if len(m) == 2 and m[0] in ok and "-" in m[1]: L.append((k, files[m[0]], *map(float, m[1].split("-"))))
    def picture(rate):                                             # the OPL4's memory: headers, ring, samples -> bytes, F number and octave, ends
        o = -1 if rate >= 11025 else -2; fn = int((rate / (22050 * 2. ** o) - 1) * 1024); rate = 22050 * 2. ** o * (1 + fn / 1024); heads = [header(0x200000 + HEAD, RING * CHUNK, 0)]; body = b""; pos = HEAD + RING * CHUNK; ends = []
        for k, f, a, b in L:
            q = s8(shape(read(f, rate, a, b), .97 if "." in k else .85, rate)).tobytes() + bytes(16); q += bytes(len(q) & 1); heads.append(header(0x200000 + pos, len(q), len(q) - 8)); body += q; pos += len(q); ends.append(pos)
        assert len(heads) * 12 <= HEAD; return dict(data=b"".join(heads).ljust(HEAD, b"\0") + body, size=pos, lo=(fn & 127) << 1 | 1, hi=(o & 15) << 4 | fn >> 7, ends=ends, rate=rate)
    big = picture(SRATE); small = big
    if big["size"] > 252 * 1024: small = picture((252 * 1024 - HEAD - RING * CHUNK - 40 * len(L)) / sum(b - a for *_, a, b in L)); assert small["size"] <= 252 * 1024
    assert big["size"] <= 380 * 1024, "amostras demais"; idx = {l[0]: i + 1 for i, l in enumerate(L)}
    for k, f, a, b in L:
        if k in want:                                              # 4 bits, the PSG's volumes are logarithmic
            y = shape(read(f, PSGRATE, a, b), 1, PSGRATE); y = np.tanh(y * 2.2) / np.tanh(2.2); lev = np.array([0] + [2 ** ((i - 15) / 2) for i in range(1, 16)]); z = np.clip((y + 1) / 2, 0, 1); n = np.abs(z[:, None] - lev[None]).argmin(1).astype("u1"); n = n[:len(n) & ~1]; psg[k] = (n[0::2] << 4 | n[1::2]).tobytes()
    fx = bytes(idx.get(n, 0xFF) for n in EFFECTS); voz = b"".join(bytes(idx.get(f"{w}.{n}", 0xFF) for n in names) for w in who); ptr = b""; pb = b""
    for k in ["ryu.super", "ryu.derrota", "ken.super", "ken.derrota"] + ["n." + n for n in SAY]:
        d = psg.get(k, b""); ptr += len(pb).to_bytes(2, "little") + len(d).to_bytes(2, "little"); pb += d
    log(f"som: música de {ni * CHUNK / RATE:.1f} + {nl * CHUNK / RATE:.1f} s em ciclo, {len(idx)} amostras; OPL4: {big["size"] / 1024:.0f} KB a {big["rate"]:.0f} Hz ou {small["size"] / 1024:.0f} KB a {small["rate"]:.0f} Hz; {len(pb) / 1024:.0f} KB de voz para o PSG")
    assert len(pb) < 65536; return dict(music=music.tobytes(), music2=music2, ni=ni, nl=nl, big=big, small=small, fx=fx, voz=voz, nar=bytes(idx.get("n." + n, 0xFF) for n in SAY), psg=pb, psgptr=ptr, n=len(L), n128=sum(e <= 0x1F000 for e in small["ends"]))
