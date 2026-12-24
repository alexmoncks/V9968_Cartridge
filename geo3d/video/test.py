#!/usr/bin/env python3
# SPDX-License-Identifier: MIT
"""test.py clip.mp4... : the pictures sim.py rebuilds from the file must be the
encoder's own, and every picture must fit in its time. 4 s of each clip."""
import os, sys, tempfile
import numpy as np
import enc, sim
bad = 0
for clip in sys.argv[1:]:
    for mach, vbl in (("z80-sd", 5), ("z80-rom", 4)):
        e = enc.Encoder(clip, vbl, mach, 0, 4, 0); keep = []; commit = e.commit
        def spy(*a):
            x = commit(*a); keep.append((e.scene, e.prev.copy())); return x
        e.commit = spy; pre = 2 * enc.CLOCK * e.m["share"]; e.run(pre); keep = keep[-e.N:]
        with tempfile.TemporaryDirectory() as d:
            e.write(d + "/t.vd9", pre); n = m = 0; top = 0
            for (sc, ix), (f, cyc, _, load) in zip(keep, sim.play(d + "/t.vd9", e.m)):
                n += 1; m += not (f == (e.pals[sc][ix].astype("u2") * 255 // 31)).all(); top = max(top, cyc / (vbl * enc.VBL))
        ok = n == e.N and m == 0 and top <= 1; bad += not ok
        print(f"{os.path.basename(clip)} {mach}: {n} quadros, {m} diferentes, pior quadro {top * 100:.0f}% do tempo, carga {load / enc.CLOCK:.1f} s: {'ok' if ok else 'ERRO'}")
sys.exit(bad > 0)
