# SPDX-License-Identifier: MIT
"""A flat, animated stage -> layers for parallax: far (behind the roof line,
filled in where the roofs hide it), middle and floor."""
import numpy as np
from PIL import Image
from memo import memo


def load(path):
    g = Image.open(path); F = []
    for i in range(getattr(g, "n_frames", 1)): g.seek(i); F.append(np.array(g.convert("RGB")))
    return np.stack(F), max(1, round((g.info.get("duration") or 100) * 60 / 1000))


@memo
def roof_line(img, pts, snap):
    """The line given by points x,y, moved to the strongest edge within +-snap lines."""
    H, W = img.shape[:2]; x = np.arange(W); p = np.array(pts, float); y = np.interp(x, p[:, 0], p[:, 1]); l = img.astype(float); out = np.empty(W, int)
    for i in x:
        a = [(np.abs(l[k + 1:k + 3, max(0, i - 1):i + 2].mean((0, 1)) - l[k - 2:k, max(0, i - 1):i + 2].mean((0, 1))).sum() - 3 * abs(k - y[i]), k) for k in range(max(2, int(y[i]) - snap), min(H - 4, int(y[i]) + snap + 1))]
        out[i] = max(a)[1] if snap else int(y[i])
    return np.array([int(np.median(out[max(0, i - 1):i + 2])) for i in x])


@memo
def split(F, roof, low):
    """far: F above the roof line, down to line `low`; hidden parts copied from the nearest open columns."""
    far = F[:, :low].copy(); W = F.shape[2]
    for y in range(low):
        ok = roof > y; idx = np.arange(W); good = idx[ok]
        if len(good) == 0 or ok.all(): far[:, y] = far[:, y] if ok.all() else far[:, y - 1]; continue
        for i in idx[~ok]:
            k = np.searchsorted(good, i); l = good[k - 1] if k else -9999; r = good[k] if k < len(good) else 99999
            j = 2 * l - i + 1 if i - l <= r - i else 2 * r - i - 1          # mirrored around the edge
            if not (0 <= j < W and ok[j]): j = l if i - l <= r - i else r
            far[:, y, i] = F[:, y, j]
    return far, np.arange(F.shape[1])[:, None] >= roof[None]
