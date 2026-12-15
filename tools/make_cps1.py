#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""make_cps1.py - convert a MAME CPS1 romset (zip) into a .cps1 container for the Icepi CPS1 core.

  make_cps1.py --mra MRA_FOLDER_OR_FILE --out OUTPUT_FOLDER  ffight.zip [sf2.zip ...]
  make_cps1.py --mra MRA_FOLDER --out OUTPUT_FOLDER --parent sf2.zip  sf2ua.zip     (clone sets need their parent zip too)
  make_cps1.py --list MRA_FOLDER                               (what the MRA set contains, and what is supported)

How it works: the .mra files of jotego/jtbin (https://github.com/jotego/jtbin, folder mra) describe how the MAME zip files
are cut, interleaved and concatenated for the jtcps1 core. This tool does what a MiSTer does with an .mra: it builds the
download stream (64-byte header, main CPU, Z80, OKI samples, graphics) and appends a 64-byte metadata trailer with the
DIP defaults and the DIP positions of Free play / Flip / Difficulty / Test (docs/CONTAINER.md).

* The result contains copyrighted game data: write it to a folder OUTSIDE any git repository (the tool refuses to write
  inside a git work tree unless you pass --force-in-git). Copy the .cps1 file to the SD card, e.g. as games/ffight.cps1.
* The zip is untrusted input: it is only read through zipfile, nothing is extracted to disk.
* CPS1.5 / QSound games (MRA <rbf> other than jtcps1) are NOT supported by this beta and are refused.
"""
import argparse, os, re, struct, sys, zipfile, zlib
import xml.etree.ElementTree as ET

TRAILER_MAGIC = b"CPS1META"
TRAILER_VERSION = 1
SUPPORTED_RBF = {"jtcps1"}


# ------------------------------------------------------------------ MRA stream (same engine as before)
class MultiZip:
    """Several zips (clone set + parent set) looked up as one: first the game zip, then the parents."""
    def __init__(self, paths):
        self.zfs = [zipfile.ZipFile(p) for p in paths]
    def infolist(self):
        return [i for z in self.zfs for i in z.infolist()]
    def read(self, item):
        for z in self.zfs:
            try:
                return z.read(item)
            except KeyError:
                pass
        raise KeyError(item)

def load(zf, name, crc):
    names = {i.filename: i for i in zf.infolist()}
    if name in names and (crc is None or names[name].CRC == crc):
        return zf.read(name)
    if crc is not None:                       # same CRC under another name (parent/clone romsets)
        for i in zf.infolist():
            if i.CRC == crc:
                return zf.read(i)
    raise SystemExit(f"error: file {name} (crc {crc:08x}) is missing from the zip" if crc is not None else f"error: file {name} is missing from the zip")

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

def build_stream(root, zippath, parents=()):
    rom = [r for r in root.iter('rom') if r.get('index') == '0'][0]
    zf = MultiZip([zippath] + list(parents))
    out = bytearray()
    for el in rom:
        if el.tag == 'part':
            out += part_bytes(zf, el)
        elif el.tag == 'interleave':
            out += interleave(zf, el)
    return bytes(out)


# ------------------------------------------------------------------ DIP metadata
def text(root, tag, default=""):
    e = root.find(tag)
    return (e.text or "").strip() if e is not None and e.text else default

def parse_bits(s):
    b = [int(x) for x in s.split(',')]
    return (b[0], b[-1])

def one_bit_dip(dips, names):
    """Return (byte, bit, on_value) of the first single-bit dip whose name matches one of names, else None."""
    for d in dips:
        n = d.get('name', '').lower()
        if any(n == x or n.startswith(x) for x in names):
            lo, hi = parse_bits(d.get('bits'))
            if lo != hi or lo > 23:
                continue
            ids = [x.strip().lower() for x in d.get('ids', '').split(',')]
            on_names = ("on", "yes", "test", "free play", "freeplay", "flip", "upright")
            on_val = None
            for v, i in enumerate(ids[:2]):
                if i in on_names:
                    on_val = v
            if on_val is None:
                continue
            return (lo // 8, lo % 8, on_val)
    return None

def hardness(i):
    """Higher = harder, from an id label (word or number). None if unknown."""
    s = i.strip().lower()
    words = {"easiest": -3, "very easy": -3, "easier": -2, "easy": -1, "normal": 0, "medium": 0, "hard": 1, "harder": 2, "hardest": 3, "very hard": 3}
    if s in words:
        return words[s]
    m = re.fullmatch(r"\d+", s)
    return int(s) if m else None

def difficulty(dips, dsw_default):
    """First 'Difficulty' dip within DSWA..DSWC -> (byte, shift, width, [easiest, easy, hard, hardest]) or None."""
    for d in dips:
        if not d.get('name', '').lower().startswith('difficulty'):
            continue
        lo, hi = parse_bits(d.get('bits'))
        if hi > 23 or lo // 8 != hi // 8 or hi - lo + 1 > 4:
            continue
        ids = [x.strip() for x in d.get('ids', '').split(',')]
        n = 1 << (hi - lo + 1)
        if len(ids) != n:
            continue
        h = [hardness(i) for i in ids]
        if any(x is None for x in h) or len(set(h)) < 2:
            continue
        easiest = min(range(n), key=lambda v: h[v])
        hardest = max(range(n), key=lambda v: h[v])
        cur = (dsw_default[lo // 8] >> (lo % 8)) & (n - 1)
        easy = (easiest + cur) // 2
        hard = (hardest + cur) // 2
        return (lo // 8, lo % 8, hi - lo + 1, [easiest, easy, hard, hardest])
    return None

def enc_bit(t):
    return 0 if t is None else 0x80 | (t[0] << 5) | (t[1] << 2) | t[2]

def build_trailer(root):
    sw = root.find('switches')
    dips = sw.findall('dip') if sw is not None else []
    default = [int(x, 16) for x in (sw.get('default') if sw is not None else "ff,ff,ff").split(',')]
    default = (default + [0xff] * 3)[:3]
    fp = one_bit_dip(dips, ("free play", "freeplay"))
    flip = one_bit_dip(dips, ("flip screen", "flip"))
    test = one_bit_dip(dips, ("game mode", "test mode", "test"))
    diff = difficulty(dips, default)
    t = bytearray(64)
    t[0:8] = TRAILER_MAGIC
    t[8] = TRAILER_VERSION
    rot = text(root, 'rotation', 'horizontal')
    t[9] = 1 if rot.startswith('vert') else 0
    t[10:13] = bytes(default)
    t[13] = int(text(root, 'players', '2') or 2)
    buttons = root.find('buttons')
    t[14] = int(buttons.get('count', '2')) if buttons is not None else 2
    t[16] = enc_bit(fp)
    t[17] = enc_bit(flip)
    if diff:
        t[18] = 0x80 | (diff[0] << 5) | (diff[1] << 2) | (diff[2] - 1)
        t[19:23] = bytes(diff[3])
    t[23] = enc_bit(test)
    name = (text(root, 'name') or text(root, 'setname')).encode('ascii', 'replace')[:39]
    t[24:24 + len(name)] = name
    return bytes(t), dict(default=default, free_play=fp, flip=flip, test=test, difficulty=diff, rotation=rot)


# ------------------------------------------------------------------ MRA folder helpers
def read_mra(path):
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as e:
        raise SystemExit(f"error: cannot parse {path}: {e}")
    return root

def find_mra(mra_arg, setname):
    if os.path.isfile(mra_arg):
        return mra_arg
    best = []
    for f in sorted(os.listdir(mra_arg)):
        if f.lower().endswith('.mra'):
            try:
                root = ET.parse(os.path.join(mra_arg, f)).getroot()
            except ET.ParseError:
                continue
            if text(root, 'setname') == setname:
                best.append(os.path.join(mra_arg, f))
    if not best:
        raise SystemExit(f"error: no .mra with setname '{setname}' in {mra_arg}")
    if len(best) > 1:
        print(f"note: {len(best)} MRAs for {setname}, using {os.path.basename(best[0])} (others: {', '.join(os.path.basename(b) for b in best[1:])})")
    return best[0]

def inside_git(path):
    p = os.path.abspath(path)
    while True:
        if os.path.exists(os.path.join(p, '.git')):
            return p
        q = os.path.dirname(p)
        if q == p:
            return None
        p = q

def cmd_list(folder):
    n_ok = n_bad = 0
    for f in sorted(os.listdir(folder)):
        if not f.lower().endswith('.mra'):
            continue
        root = read_mra(os.path.join(folder, f))
        rbf = text(root, 'rbf')
        ok = rbf in SUPPORTED_RBF
        n_ok += ok; n_bad += not ok
        print(f"{'ok ' if ok else 'NO '} {text(root, 'setname'):12} {rbf:9} {text(root, 'name')}")
    print(f"{n_ok} supported, {n_bad} not supported (rbf other than jtcps1)")

def convert(zippath, mra_arg, outdir, force_git, force_unsupported, parents=()):
    setname = os.path.splitext(os.path.basename(zippath))[0]
    mra = find_mra(mra_arg, setname)
    root = read_mra(mra)
    rbf = text(root, 'rbf')
    if rbf not in SUPPORTED_RBF and not force_unsupported:
        raise SystemExit(f"error: {setname} is a '{rbf}' game (CPS1.5 / QSound or CPS2); this beta only supports jtcps1 games")
    data = build_stream(root, zippath, parents)
    trailer, info = build_trailer(root)
    size = len(data) + 64
    if size > 0x1F00000:
        raise SystemExit(f"error: container would be {size} bytes, the loader accepts at most 31 MiB")
    out = os.path.join(outdir, text(root, 'setname', setname) + '.cps1')
    with open(out, 'wb') as f:
        f.write(data + trailer)
    print(f"{out}: {size} bytes ({text(root, 'name')}); crc32 of the game data {zlib.crc32(data):08x}")
    print(f"  regions at 0x{int.from_bytes(data[0:2], 'little') << 10:x} (Z80), 0x{int.from_bytes(data[2:4], 'little') << 10:x} (OKI), 0x{int.from_bytes(data[4:6], 'little') << 10:x} (gfx)")
    d = info['default']
    print(f"  DIP defaults A/B/C = {d[0]:02x},{d[1]:02x},{d[2]:02x}; free play {info['free_play']}; flip {info['flip']}; test {info['test']}; difficulty {info['difficulty']}")
    for k in ('free_play', 'flip', 'difficulty'):
        if info[k] is None:
            print(f"  note: no {k.replace('_', ' ')} dip found in the MRA: that OSD option does nothing for this game")
    return out

def main():
    ap = argparse.ArgumentParser(description="Convert MAME CPS1 zips into .cps1 containers (see the docstring / docs/CONVERTING.md).")
    ap.add_argument('zips', nargs='*', help="MAME romset zip(s), e.g. ffight.zip; the zip name must be the MAME set name")
    ap.add_argument('--parent', action='append', default=[], metavar='ZIP', help="parent romset zip for a clone (repeatable), e.g. --parent sf2.zip when converting sf2ua.zip")
    ap.add_argument('--mra', help="an .mra file, or the folder with the jtbin MRAs (matched by <setname>)")
    ap.add_argument('--out', help="output folder (must NOT be inside a git repository)")
    ap.add_argument('--list', metavar='MRA_FOLDER', help="list the games of an MRA folder and whether they are supported")
    ap.add_argument('--force-in-git', action='store_true', help="allow writing inside a git work tree (never do this with game data)")
    ap.add_argument('--force-unsupported', action='store_true', help="also convert CPS1.5/QSound games (they will not run)")
    a = ap.parse_args()
    if a.list:
        return cmd_list(a.list)
    if not a.zips or not a.mra or not a.out:
        ap.error("need zip(s), --mra and --out (or --list)")
    os.makedirs(a.out, exist_ok=True)
    g = inside_git(a.out)
    if g and not a.force_in_git:
        raise SystemExit(f"error: {a.out} is inside the git work tree {g}; game data must never be committed. Use another folder.")
    for z in a.zips:
        convert(z, a.mra, a.out, a.force_in_git, a.force_unsupported, a.parent)

if __name__ == '__main__':
    main()
