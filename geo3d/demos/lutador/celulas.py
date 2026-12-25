# SPDX-License-Identifier: MIT
"""Poses of a sheet made of cells: a colour between the cells, another inside."""
import numpy as np
from memo import memo
from PIL import Image
from scipy import ndimage


@memo
def cells(path, outer, inner):
    """-> list of (rgb, mask, x, y, w, h, cell) in reading order; the pose cropped inside its cell."""
    a = np.array(Image.open(path).convert("RGB")).astype(int); eq = lambda c: (a == np.array(c)).all(-1); bg = eq(inner)
    # a cell is a filled block of the inner colour: the belt or the outline may have the outer colour
    lab, n = ndimage.label(~eq(outer)); B = []
    for i, s in enumerate(ndimage.find_objects(lab), 1):
        h, w = s[0].stop - s[0].start, s[1].stop - s[1].start
        if w < 12 or h < 12 or bg[s].mean() < .2: continue
        B.append((s[1].start, s[0].start, w, h))
    rows = []
    for b in sorted(B, key=lambda b: (b[1] + b[3], b[0])):          # rows share the bottom line
        for r in rows:
            if abs(r[0][1] + r[0][3] - b[1] - b[3]) < 6: r.append(b); break
        else: rows.append([b])
    out = []
    for r in rows:
        for x, y, w, h in sorted(r):
            m = ~bg[y:y + h, x:x + w]
            if eq(outer)[y:y + h, x:x + w].any():                   # the outer colour on the border is not the pose
                e = eq(outer)[y:y + h, x:x + w]; l, k = ndimage.label(e); t = set(l[0]) | set(l[-1]) | set(l[:, 0]) | set(l[:, -1]); m &= ~np.isin(l, [v for v in t if v])
            ys, xs = np.nonzero(m)
            if len(ys) < 30: continue
            c = np.s_[y + ys.min():y + ys.max() + 1, x + xs.min():x + xs.max() + 1]; out.append((a[c].astype("u1"), m[ys.min():ys.max() + 1, xs.min():xs.max() + 1], int(x + xs.min()), int(y + ys.min()), int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1), (x, y, w, h)))
    return out
