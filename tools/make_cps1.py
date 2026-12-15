#!/usr/bin/env python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""make_cps1.py - build the CPS1 download stream (what a MiSTer would receive for an .mra) from an MRA and a MAME zip.

    make_cps1.py game.mra game.zip out.cps1

The .mra files come from jotego/jtbin (never stored here, they carry no game data). The output is the byte stream of the
<rom index="0"> element: 64-byte header, main CPU, Z80, OKI samples, graphics. It contains game data: keep it OUT of git.
Implements the MRA features used by the jtcps1 MRAs: <part> literal hex / file, offset, length, repeat, <interleave output=N> with map.
The zip is untrusted data: it is only read through zipfile, nothing is extracted to disk.
"""
import sys, zipfile, zlib, re
import xml.etree.ElementTree as ET

def load(zf, name, crc):
    names = {i.filename: i for i in zf.infolist()}
    if name in names and (crc is None or names[name].CRC == crc):
        return zf.read(name)
    if crc is not None:                       # same CRC under another name
        for i in zf.infolist():
            if i.CRC == crc:
                return zf.read(i)
    raise SystemExit(f"missing file {name} (crc {crc:08x} if known) in zip" if crc is not None else f"missing file {name} in zip")

def part_bytes(zf, p):
    if p.get('name') is None:
        return bytes(int(x, 16) for x in p.text.split())
    crc = int(p.get('crc'), 16) if p.get('crc') else None
    d = load(zf, p.get('name'), crc)
    off = int(p.get('offset', '0'), 0)
    ln = int(p.get('length', '0'), 0) or len(d) - off
    d = d[off:off + ln]
    return d * int(p.get('repeat', '1'), 0)

def interleave(zf, el):
    width = int(el.get('output')) // 8
    parts = []
    for p in el.findall('part'):
        m = p.get('map')
        data = part_bytes(zf, p)
        digits = [int(c) for c in m][::-1]   # MRA map strings are written MSB first: the rightmost digit is output byte 0
        assert len(digits) == width, f"map {m} does not match output {width*8}"
        parts.append((data, digits, sum(1 for d in digits if d)))
    words = len(parts[0][0]) // parts[0][2]
    out = bytearray(words * width)
    for data, digits, n in parts:
        assert len(data) == words * n, "interleave parts of different length"
        for pos, d in enumerate(digits):
            if d:
                out[pos::width] = data[d - 1::n]
    return bytes(out)

def build(mra, zippath):
    root = ET.parse(mra).getroot()
    rom = [r for r in root.iter('rom') if r.get('index') == '0'][0]
    zf = zipfile.ZipFile(zippath)
    out = bytearray()
    for el in rom:
        if el.tag == 'part':
            out += part_bytes(zf, el)
        elif el.tag == 'interleave':
            out += interleave(zf, el)
    return bytes(out), root

if __name__ == '__main__':
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    data, root = build(sys.argv[1], sys.argv[2])
    open(sys.argv[3], 'wb').write(data)
    sw = root.find('switches')
    print(f"{sys.argv[3]}: {len(data)} bytes (0x{len(data):x}); header regions:",
          [hex(int.from_bytes(data[i:i+2], 'little') << 10) for i in (0, 2, 4)],
          "dip default", sw.get('default') if sw is not None else None)
