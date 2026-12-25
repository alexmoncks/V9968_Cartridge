# SPDX-License-Identifier: MIT
"""Keeps the results of slow functions in out/cache, by their arguments and their module's text."""
import functools, hashlib, os, pickle, sys
DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "out", "cache")


def memo(f):
    src = open(sys.modules[f.__module__].__file__, "rb").read()
    @functools.wraps(f)
    def g(*a, **k):
        files = [(x, os.path.getmtime(x), os.path.getsize(x)) for x in [*a, *k.values()] if isinstance(x, str) and os.path.isfile(x)]
        h = hashlib.sha1(pickle.dumps((f.__name__, src, a, sorted(k.items()), files), 4)).hexdigest(); p = f"{DIR}/{h}.pkl"
        if os.path.exists(p):
            with open(p, "rb") as s: return pickle.load(s)
        r = f(*a, **k); os.makedirs(DIR, exist_ok=True); t = f"{p}.{os.getpid()}"
        with open(t, "wb") as s: pickle.dump(r, s, 4)
        os.replace(t, p); return r
    return g
