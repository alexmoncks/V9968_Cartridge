# SPDX-License-Identifier: MIT
"""Songs for the OPL4 from VGM logs of a QSound board: its 16 channels become the OPL4's voices 8 to 23, its samples
the instruments. build(): the instruments of all the songs in one pool (each stored once), and for every song which of
them it loads and its score, a stream of commands a blank."""
import collections
import gzip
import struct
import numpy as np
from scipy import signal
from memo import memo

CLOCK, QS, OPL = 44100, 60e6 / 2 / 1248, 22050.0                  # the log, QSound, the OPL4 at octave 0
BLANK = 262 * 1368 / 21477270 * CLOCK                              # a picture of the V9968, in samples of the log
FULL = 0x4000
HEADS, WAVE, LOUD, BUSY = 0x300, 0xC0, .19, 9                       # the instruments' headers (waves 1C0h on); loudness of a song; commands a blank
RATES = (1, .75, .5, .375, .25, .1875, .125)


def read(path):
    """-> writes [(time, register, value)], samples, end, loop"""
    d = open(path, "rb").read(); d = gzip.decompress(d) if d[:2] == b"\x1f\x8b" else d; u = lambda o: struct.unpack_from("<I", d, o)[0]
    assert d[:4] == b"Vgm ", f"{path}: não é VGM"; p = 0x34 + u(0x34); lp = 0x1C + u(0x1C) if u(0x1C) else 0; t = 0; rom = np.zeros(1 << 24, "i1"); W = []; loop = None
    while p < len(d):
        if p == lp: loop = t
        c = d[p]
        if c == 0x66: break
        if c == 0x67:
            n = u(p + 3) & 0x7FFFFFFF; assert d[p + 2] == 0x8F, f"{path}: não é QSound"; s = u(p + 11); q = d[p + 15:p + 7 + n]; rom[s:s + len(q)] = np.frombuffer(q, "i1"); p += 7 + n
        elif c == 0xC4: W.append((t, d[p + 3], d[p + 1] << 8 | d[p + 2])); p += 4
        elif c == 0x61: t += d[p + 1] | d[p + 2] << 8; p += 3
        elif c in (0x62, 0x63): t += 735 if c == 0x62 else 882; p += 1
        elif 0x70 <= c < 0x80: t += c - 0x6F; p += 1
        else: raise SystemExit(f"{path}: comando {c:02X}h desconhecido")
    return W, rom, t, loop


def notes(W, end):
    """A note: a channel told where to start and then how fast. key = bank, start, loop, end"""
    ch = [dict(b=0, s=0, l=0, e=0, v=0) for _ in range(16)]; pan = [0x120] * 16; out = []; cur = [None] * 16; arm = [False] * 16
    def stop(c, t):
        if cur[c]: cur[c]["t1"] = t; out.append(cur[c]); cur[c] = None
    for t, r, v in W:
        if 0x80 <= r < 0x90:
            pan[r & 15] = v
            if cur[r & 15]: cur[r & 15]["pan"].append((t, v))
        if r >= 0x80: continue
        c, k = r >> 3, r & 7; h = ch[c]
        if k == 0: ch[(c + 1) & 15]["b"] = v & 0x7F
        elif k == 1: h["s"] = v; arm[c] = True
        elif k == 4: h["l"] = v
        elif k == 5: h["e"] = v
        elif k == 2:
            if v and arm[c]: stop(c, t); arm[c] = False; cur[c] = dict(t0=t, c=c, key=(h["b"], h["s"], h["l"], h["e"]), rate=[(t, v)], vol=[(t, h["v"])], pan=[(t, pan[c])])
            elif not v: stop(c, t)
            elif cur[c]: cur[c]["rate"].append((t, v))
        elif k == 6:
            h["v"] = v
            if cur[c]: cur[c]["vol"].append((t, v))
    for c in range(16): stop(c, end)
    return sorted((n for n in out if max(v for _, v in n["vol"]) and n["t1"] > n["t0"] and n["key"][3] > n["key"][1]), key=lambda n: (n["t0"], n["c"]))


def at(l, t):
    """The value of a step list at the times t."""
    a = np.array(l, float); return a[np.clip(np.searchsorted(a[:, 0], t, "right") - 1, 0, None), 1]


def played(n):
    """How far into its sample a note gets while it can be heard."""
    e = [u for (_, v), (u, _) in zip(n["vol"], n["vol"][1:] + [(n["t1"], 0)]) if v >= 24]; stop = max(e, default=n["t0"]) + 300; r = n["rate"] + [(n["t1"], 0)]
    return sum(max(0, min(u, stop) - t) * v for (t, v), (u, _) in zip(r, r[1:])) / 4096 * QS / CLOCK


def gains(p):
    """QSound's position 110h-130h -> left, right (equal power)."""
    i = min(max((p & 0x3F) - 0x10, 0), 32); return np.sqrt((32 - i) / 32), np.sqrt(i / 32)


def instrument(raw, loop, use, ratio):
    """8-bit sample at another rate, as loud as 8 bits allow -> bytes (padded), length, loop, true ratio, gain"""
    n = len(raw); x = raw.astype(float); looped = use > n - 2 and loop >= 64
    if looped:
        nl = max(8, round(loop * ratio)); ratio = nl / loop; y = np.concatenate([x] + [x[n - loop:]] * (2 + 4096 // loop))
    else:
        x = x[:min(n, use + 32)].copy(); f = min(24, len(x)); x[-f:] *= np.linspace(1, 0, f); y = np.concatenate([x, np.zeros(256)])
    if ratio < 1:                                                  # windowed sinc at the new places
        m = int(len(y) * ratio); pos = np.arange(m) / ratio; w = 16; k = np.arange(-int(w / ratio), int(w / ratio) + 1); i = np.floor(pos).astype(int); fr = pos - i; z = np.pad(y, len(k)); o = np.zeros(m)
        for q in k: s = q - fr; o += z[i + q + len(k)] * np.sinc(s * ratio) * ratio * (.5 + .5 * np.cos(np.pi * np.clip(s * ratio / w, -1, 1)))
        y = o
    ln = round(n * ratio) if looped else int(np.ceil(len(x) * ratio)) + 8; y = y[:ln]; g = max(1e-6, abs(y).max()) / 127; b = np.clip(np.round(y / g), -127, 127).astype("i1"); lp = ln - nl if looped else ln - 6
    if not looped: b[-6:] = 0
    # beyond the end the chip still reads one dot to interpolate
    return b.tobytes() + b[lp:lp + 1].tobytes(), ln, lp, ratio, g


def pitch(freq):
    """dots a second -> octave and F number"""
    o = int(np.floor(np.log2(freq / OPL))); f = round((freq / OPL / 2.0 ** o - 1) * 1024)
    if f == 1024: o += 1; f = 0
    assert -7 <= o <= 7; return o, f


@memo
def build(files, budget, base=0, resident=()):
    """files: [(name, path)] resident: the songs whose instruments never leave the memory, the first one's before the others'. base: where the chip finds the first instrument
    -> pool (bytes), per song: pieces [(offset, 512-byte pieces)], headers, stream, loop, pages"""
    S = {}
    for name, path in files:
        W, rom, end, loop = read(path); S[name] = (notes(W, end), rom, end, loop)
    use = collections.defaultdict(float); who = collections.defaultdict(set); loss = collections.defaultdict(lambda: np.zeros(len(RATES))); raw = {}; loud = collections.defaultdict(float)
    for name, (N, rom, end, loop) in S.items():
        for n in N:
            b, s, l, e = k = n["key"]; use[k] = max(use[k], played(n)); who[k].add(name); raw[k] = rom[b << 16 | s:b << 16 | e]
            loud[k, name] += np.mean([v for _, v in n["vol"]]) ** 2 * (n["t1"] - n["t0"]) / end
    for k in who:
        if who[k] & set(resident): who[k] |= set(S)
    use = {k: min(int(np.ceil(v)) + 1, len(raw[k])) for k, v in use.items()}; nb = lambda k, r: -(-int(min(use[k] + 32, len(raw[k])) * RATES[r] + 9) // 512) * 512
    for k in raw:                                                  # what each rate takes away, as heard: energy over its limit
        x = raw[k][:max(64, use[k])].astype(float); F = abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2 / len(x) / (x.var() + 1e-9); f = np.fft.rfftfreq(len(x)); r = np.median([v for name in S for n in S[name][0] if n["key"] == k for _, v in n["rate"]]) / 4096 * QS; aud = 1 / (1 + (f * r / 9000) ** 4)
        for i, q in enumerate(RATES): loss[k][i] = (F * aud)[f > .46 * q].sum() / len(x) * 2 * x.var() * max(loud[k, n] for n in who[k]) if q < 1 else 0
    pick = {k: 0 for k in raw}
    while True:
        size = {n: sum(nb(k, pick[k]) for k in raw if n in who[k]) for n in S}; n = max(size, key=size.get)
        if size[n] <= budget: break
        k = min((k for k in raw if n in who[k] and pick[k] + 1 < len(RATES)), key=lambda k: (loss[k][pick[k] + 1] - loss[k][pick[k]] + 1e-9) / max(1, nb(k, pick[k]) - nb(k, pick[k] + 1))); pick[k] += 1
    pool = b""; place = {}; I = {}
    for k in sorted(raw):
        d, ln, lp, ra, g = I[k] = instrument(raw[k], k[2], use[k], RATES[pick[k]]); place[k] = (len(pool), -(-len(d) // 512)); pool += d.ljust(place[k][1] * 512, b"\0")
    songs = {}; keys_ = {name: sorted({n["key"] for n in N}) for name, (N, *_) in S.items()}; common = list(dict.fromkeys(k for n in resident for k in keys_.get(n, []))); full = lambda C: max(sum(place[k][1] for k in set(C) | set(L)) for L in keys_.values()) * 512
    for k in sorted((k for k in raw if len(who[k]) > 1 and k not in common), key=lambda k: (-len(who[k]), k)):      # what several songs use stays in the memory, if there is room
        if full(common + [k]) <= max(budget, full([])): common.append(k)
    shared = sum(place[k][1] for k in common) * 512
    for name, (N, rom, end, loop) in S.items():
        keys = common + [k for k in keys_[name] if k not in common]; assert len(keys) <= 40; heads = b""; pos = 0
        for k in keys:
            _, ln, lp, _, _ = I[k]; e = 0x10000 - ln; assert 0 < ln < 65536; p = base + pos; heads += bytes([p >> 16, p >> 8 & 255, p & 255, lp >> 8, lp & 255, e >> 8, e & 255, 0, 0xF0, 0, 0xFF, 0]); pos += place[k][1] * 512
        top = 0
        for n in N: g = max(max(gains(p)) for _, p in n["pan"]); top = max(top, max(v for _, v in n["vol"]) * I[n["key"]][4] * g)
        var = {k: np.frombuffer(I[k][0], "i1").astype(float).var() / 127 ** 2 * (I[k][4] * 127) ** 2 for k in keys}; mean = lambda n: np.mean(at(n["vol"], np.linspace(n["t0"], n["t1"], 32)) ** 2); power = sum(mean(n) * var[n["key"]] / 127 ** 2 * min(1, use[n["key"]] / max(1, played(n))) * (n["t1"] - n["t0"]) for n in N) / end / 2; top = max(top, np.sqrt(power) / LOUD)
        st, lt, mix = score(N, {k: i for i, k in enumerate(keys)}, I, end, loop, top); songs[name] = dict(pieces=[place[k] for k in keys], own=len(common), heads=heads.ljust(512, b"\0"), size=pos, stream=st, start=lt, blanks=mix, rms=float(np.sqrt(power) / top), **pages(st, lt))
    info = {"%02x:%04x" % k[:2]: (len(raw[k]), use[k], RATES[pick[k]], sorted(who[k])) for k in raw}
    return dict(shared=shared, pool=pool, songs=songs, info=info, size={n: s["size"] for n, s in songs.items()})


def score(N, idx, I, end, loop, top):
    """The stream. A blank's commands, then 80h+n: n blanks more. Low nibble = channel:
    0x TL | 1x F number, octave | 2x F number, instrument, octave, TL, position: a new note | 3x silence"""
    T = int(round(end / BLANK)); first = 0 if loop is None else int(round(loop / BLANK)); E = [[] for _ in range(T + 1)]; state = []
    by = collections.defaultdict(list); [by[n["c"]].append(n) for n in N]
    def tl(v, g): return 127 if v * g <= 0 else int(min(127, max(0, round(-20 * np.log10(v * g / top) / .375))))
    for c, L in by.items():
        for j, n in enumerate(L):
            a = int(round(n["t0"] / BLANK)); z = int(round(n["t1"] / BLANK)); nx = int(round(L[j + 1]["t0"] / BLANK)) if j + 1 < len(L) else T + 9
            if nx <= a or a >= T: continue                         # two in the same blank: the second one
            z = min(max(z, a + 1), nx, T); _, ln, lp, ra, g = I[n["key"]]; t = (np.arange(a, z) + .5) * BLANK; t[0] = max(t[0], n["t0"] + 60); V = at(n["vol"], t); R = at(n["rate"], t) / 4096 * QS * ra; P = [gains(int(p)) for p in at(n["pan"], t)]
            def pos(l, r):
                if min(l, r) <= .01 * max(l, r): return 7 if l > r else 9
                d = 20 * np.log10(r / l); q = int(round(d / 3)); return 0 if q == 0 else (min(6, -q) if q < 0 else 16 - min(6, q))
            # the chip lowers one side by steps of 3 dB: position 1-7 the right one, 15-9 the left one
            lt, lf, lp_ = None, None, None
            for i, k in enumerate(range(a, z)):
                q, f, p = tl(V[i], g * max(P[i])), pitch(R[i]), pos(*P[i]); fr = (f[0] + 1 + f[1] / 1024, ); fresh = k == first and i > 0
                if i == 0: E[k].append((0x20 | c, (f[1] & 127) << 1 | 1, WAVE + idx[n["key"]], (f[0] & 15) << 4 | f[1] >> 7, q << 1 | 1, p)); lt, lf, lp_ = q, f, p; continue
                last = i == len(V) - 1 or V[i] == V[min(i + 1, len(V) - 1)]
                if q != lt and (abs(q - lt) >= 2 or last or fresh): E[k].append((c, q << 1 | 1)); lt = q
                cents = 1200 * abs(np.log2(((1 + f[1] / 1024) * 2.0 ** f[0]) / ((1 + lf[1] / 1024) * 2.0 ** lf[0])))
                if cents > 8 and (k - a) % 2 == 0 or cents > 60: E[k].append((0x10 | c, (f[1] & 127) << 1 | 1, (f[0] & 15) << 4 | f[1] >> 7)); lf = f
            if z < nx and z < T: E[z].append((0x30 | c,))
    # a crowded blank: more than four notes, the softer ones a blank later (1/60 s), if their channel is free there;
    # the changes that can wait go to the next one, the older first
    for k in range(T - 1):
        new = sorted((e for e in E[k] if e[0] >> 4 == 2), key=lambda e: e[4]); busy = {e[0] & 15 for e in E[k + 1]}
        if k + 1 != first:
            for e in new[4:]:
                if e[0] & 15 not in busy and len(e) == 6: E[k] = [q for q in E[k] if q is not e]; E[k + 1].append(e + (0,))
        E[k] = [e[:6] for e in E[k]]
    cost = lambda e: 3 if e[0] >> 4 == 2 else 1; late = []
    for k in range(T):
        L = late + E[k]; new = {e[0] & 15 for e in E[k] if e[0] >> 4 >= 2}; L = [e for e in late if e[0] & 15 not in new] + E[k]; seen = {}; [seen.__setitem__(e[0], e) for e in L]; L = list(seen.values()); keep = [e for e in L if e[0] >> 4 >= 2]; soft = [e for e in L if e[0] >> 4 < 2]; room = max(0, BUSY - sum(map(cost, keep))) if k + 1 not in (first, T) else 99
        E[k] = keep + soft[:room]; late = soft[room:]
    out = b""; w = 0; lt = 0
    for k in range(T):
        if k == first: out, w = out + (wait(w) if w else b""), 0; lt = len(out)
        out += (wait(w) if w and E[k] else b"") + b"".join(map(bytes, mixed(E[k]))); w = 1 if E[k] else w + 1
    return out + wait(w) + b"\xff", lt, T


def mixed(L):
    """The chip takes 0.3 ms to start on a note: other changes go between two notes."""
    a = [e for e in L if e[0] >> 4 == 2]; b = [e for e in L if e[0] >> 4 != 2]; out = b[3 * max(0, len(a) - 1):]; b = b[:3 * max(0, len(a) - 1)]
    for i, e in enumerate(a): out += [e] + b[3 * i:3 * i + 3]
    return out


def wait(n): return b"\xfe" * (n // 126) + (bytes([0x80 + n % 126]) if n % 126 else b"")


def pages(st, loop):
    """The stream in banks of 16 KB: 40h = it goes on in the next one."""
    out = [bytearray()]; p = 0; at = None
    while p < len(st):
        c = st[p]; n = 1 if c >= 0x80 else (2, 3, 6, 1)[c >> 4]
        if len(out[-1]) + n > 0x3FFF: out[-1].append(0x40); out.append(bytearray())
        if p == loop: at = (len(out) - 1, len(out[-1]))
        out[-1] += st[p:p + n]; p += n
    return dict(pages=[bytes(o).ljust(0x4000, b"\xff") for o in out], loop=at)
