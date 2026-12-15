#!/usr/bin/env python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""ppm2png.py in.ppm out.png [scale]: tiny P6 -> PNG converter (no dependencies)."""
import sys, zlib, struct
d = open(sys.argv[1], 'rb').read()
parts = d.split(b'\n', 3); w, h = map(int, parts[1].split()); px = parts[3]
sc = int(sys.argv[3]) if len(sys.argv) > 3 else 1
rows = []
for y in range(h):
    r = px[y*w*3:(y+1)*w*3]
    if sc > 1: r = b''.join(r[i:i+3]*sc for i in range(0, len(r), 3))
    for _ in range(sc): rows.append(b'\x00' + r)
raw = b''.join(rows)
def ch(t, b): c = struct.pack('>I', len(b)) + t + b; return c + struct.pack('>I', zlib.crc32(t + b) & 0xffffffff)
open(sys.argv[2], 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w*sc, h*sc, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw)) + ch(b'IEND', b''))
