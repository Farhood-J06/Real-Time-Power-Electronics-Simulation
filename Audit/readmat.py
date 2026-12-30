"""Minimal MATLAB v5 numeric structure reader for the included captures only."""
from pathlib import Path
import zlib, struct, numpy as np

def parts(b):
    i = 0
    while i + 8 <= len(b):
        t, n = struct.unpack_from('<II', b, i)
        if t >> 16:
            yield (t & 65535, b[i + 4:i + 4 + (t >> 16)])
            i += 8
        else:
            x = b[i + 8:i + 8 + n]
            if t == 15:
                yield from parts(zlib.decompress(x))
            else:
                yield (t, x)
            i += 8 + (n if t == 15 else (n + 7) // 8 * 8)

def decode(b, out, prefix=''):
    g = iter(parts(b))
    flags = next(g)[1][0]
    dims = np.frombuffer(next(g)[1], '<i4')
    name = next(g)[1].decode(errors='replace')
    path = prefix + name
    if flags == 2:
        w = int.from_bytes(next(g)[1], 'little')
        s = next(g)[1]
        names = [s[i:i + w].strip(b'\x00').decode(errors='replace') for i in range(0, len(s), w)]
        for j, (k, x) in enumerate(g):
            if k == 14 and x:
                decode(x, out, path + '.' + names[j % len(names)] + (':' + str(j // len(names)) if j >= len(names) else ''))
    elif flags == 1:
        for j, (k, x) in enumerate(g):
            if k == 14 and x:
                decode(x, out, path + '.' + str(j))
    elif flags in (6, 7, 8, 9, 10, 11, 12, 13, 14, 15):
        k, x = next(g, (0, None))
        if k in [9, 7, 1, 2, 3, 4, 5, 6, 12, 13] and x:
            out[path] = np.frombuffer(x, {9: '<f8', 7: '<f4', 1: 'i1', 2: 'u1', 3: '<i2', 4: '<u2', 5: '<i4', 6: '<u4', 12: '<i8', 13: '<u8'}[k]).reshape(dims, order='F').squeeze()

def load(p):
    b = p.read_bytes()
    if not b.startswith(b'MATLAB 5.0'):
        return {}
    out = {}
    for k, x in parts(b[128:]):
        if k == 14 and x:
            decode(x, out)
    return out
