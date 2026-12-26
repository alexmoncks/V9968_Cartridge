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


@memo
def strips(path, outer, inner):
    """The same from a sheet of labelled strips: several poses, facing right, in each block of the inner colour. A pose
    is a large piece and the small ones near it."""
    a = np.array(Image.open(path).convert("RGB")).astype(int); eq = lambda c: (a == np.array(c)).all(-1); bg = eq(inner); lab, n = ndimage.label(~eq(outer)); B = []; rows = []; out = []
    for i, s in enumerate(ndimage.find_objects(lab), 1):
        c = lab[s] == i; b = bg[s] & c
        if b.sum() < 300 or c.mean() < .5: continue
        r = np.flatnonzero(b.sum(1) >= .02 * b.shape[1]); q = np.flatnonzero(b.any(0)); w, h = int(q[-1] - q[0]) + 1, int(r[-1] - r[0]) + 1      # (without its label)
        if w >= 24 and h >= 24: B.append((s[1].start + int(q[0]), s[0].start + int(r[0]), w, h))
    for b in sorted(B, key=lambda b: (b[1] + b[3], b[0])):
        for r in rows:
            if abs(r[0][1] + r[0][3] - b[1] - b[3]) < 6: r.append(b); break
        else: rows.append([b])
    for r in rows:
        for x, y, w, h in sorted(r):
            m = ~bg[y:y + h, x:x + w] & ~eq(outer)[y:y + h, x:x + w]; l, k = ndimage.label(m, np.ones((3, 3)))
            if not k: continue
            ar = ndimage.sum(m, l, range(1, k + 1)); ob = ndimage.find_objects(l); big = sorted((i for i in range(k) if ar[i] >= max(60, .12 * ar.max())), key=lambda i: ob[i][1].start); g = {i: [i] for i in big}; gap = lambda i, j, d: max(ob[j][d].start - ob[i][d].stop, ob[i][d].start - ob[j][d].stop, 0)
            for i in range(k):
                if i in g or ar[i] < 3 or not big: continue
                j = min(big, key=lambda j: gap(i, j, 0) + gap(i, j, 1)); gap(i, j, 0) + gap(i, j, 1) < 14 and g[j].append(i)
            for j in big:
                q = np.isin(l, [i + 1 for i in g[j]]); ys, xs = np.nonzero(q); c = np.s_[y + ys.min():y + ys.max() + 1, x + xs.min():x + xs.max() + 1]
                out.append((a[c].astype("u1")[:, ::-1], q[ys.min():ys.max() + 1, xs.min():xs.max() + 1][:, ::-1], int(x + xs.min()), int(y + ys.min()), int(xs.max() - xs.min() + 1), int(ys.max() - ys.min() + 1), (x, y, w, h)))
    return out


@memo
def loose(path, back, least):
    """The same from a sheet with nothing but poses, facing right, on a plain background; higher and
    wider than the two first numbers of `least`."""
    a = np.array(Image.open(path).convert("RGB")); m = ~(a == np.array(back)).all(-1); l, n = ndimage.label(ndimage.binary_dilation(m, np.ones((3, 3))), np.ones((3, 3))); l[~m] = 0; O = ndimage.find_objects(l); rows = []; out = []; B = [(i + 1, q) for i, q in enumerate(O) if q and (l[q] == i + 1).sum() > 40]
    for i, q in sorted(B, key=lambda b: b[1][0].stop):
        for r in rows:
            if abs(r[0][1][0].stop - q[0].stop) < 14: r.append((i, q)); break
        else: rows.append([(i, q)])
    for r in rows:
        for i, q in sorted(r, key=lambda b: b[1][1].start):
            k = l[q] == i; h, w = k.shape
            if h > least[0] and w > least[1]: out.append((a[q][:, ::-1], k[:, ::-1], q[1].start, q[0].start, w, h, None))
    return out
