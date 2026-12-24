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
