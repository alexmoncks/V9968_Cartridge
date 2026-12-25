# SPDX-License-Identifier: MIT
"""Packs pages of 16 KB with lzpack.c (compiled here, in out/); unpacks them, to be sure."""
import os, subprocess
from concurrent.futures import ThreadPoolExecutor
from memo import memo
HERE = os.path.dirname(os.path.abspath(__file__))


def unpack(d):
    i = 0; page = b""
    while len(page) < 0x4000:
        o = bytearray()
        while True:
            t = d[i]; i += 1; n = t >> 4 & 7
            if n == 7: n += d[i]; i += 1
            o += d[i:i + n]; i += n
            if len(o) == 0x1000: break
            f = d[i] - 256; i += 1
            if t & 128: f = (f & 255 | d[i] << 8) - 65536; i += 1
            n = (t & 15) + 3
            if n == 18: n += d[i]; i += 1
            for _ in range(n): o.append(o[f])
        page += o
    return page


@memo
def one(p, src):
    r = subprocess.run([HERE + "/out/lzpack"], input=p, stdout=subprocess.PIPE, check=True).stdout[2:]; assert not r or unpack(r) == p, "lzpack errou"; return r


def pack(pages):
    """-> the packed pages (empty where it cannot be done), or None without a C compiler."""
    src = open(HERE + "/lzpack.c").read(); exe = HERE + "/out/lzpack"
    if not os.path.exists(exe) or os.path.getmtime(exe) < os.path.getmtime(HERE + "/lzpack.c"):
        try: subprocess.run(["cc", "-O2", "-o", exe, HERE + "/lzpack.c"], check=True)
        except (OSError, subprocess.CalledProcessError): print("sem compilador C: a ROM vai sem compactar"); return None
    with ThreadPoolExecutor(os.cpu_count()) as ex: return list(ex.map(lambda p: one(p, src), pages))
