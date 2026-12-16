#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""make_cps1.py - convert a MAME CPS1 romset (zip) into a .cps1 container for the Icepi CPS1 core.

  make_cps1.py --mra MRA_FOLDER_OR_FILE --out OUTPUT_FOLDER  ffight.zip [sf2.zip ...]
  make_cps1.py --mra MRA_FOLDER --out OUTPUT_FOLDER --romdir ROM_FOLDER  captcomm kod 1941    (clone sets find their parent files in ROM_FOLDER by CRC)
  make_cps1.py --mra MRA_FOLDER --romdir ROM_FOLDER --suggest --all        (old MAME name -> MRA setname table)
  make_cps1.py --mra MRA_FOLDER --out OUTPUT_FOLDER --romdir ROM_FOLDER --all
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


# ------------------------------------------------------------------ ROM pool and MRA stream
class Missing(Exception):
    pass

class RomPool:
    """Files of one game: the game zip first, then its parent zips and (--romdir) every other zip of a folder, all looked up by
    CRC32 (MAME renames files between versions, the CRC is the stable key). Each ZipInfo is only ever read from the ZipFile that
    owns it (reading a member through another zip's handle gives 'Bad magic number for file header')."""
    _open = {}                                   # path -> ZipFile, shared (opened once)
    _index = {}                                  # path -> {'names': {name: info}, 'crcs': {crc: info}}

    @classmethod
    def zip_of(cls, path):
        if path not in cls._open:
            try:
                zf = zipfile.ZipFile(path)
            except (zipfile.BadZipFile, OSError) as e:
                raise SystemExit(f"error: cannot open {path}: {e}")
            cls._open[path] = zf
            names = {i.filename: i for i in zf.infolist() if not i.is_dir()}
            crcs = {}
            for i in zf.infolist():
                if not i.is_dir():
                    crcs.setdefault(i.CRC, i)
            cls._index[path] = {'names': names, 'crcs': crcs}
        return cls._open[path], cls._index[path]

    def __init__(self, primary, parents=(), romdir_zips=()):
        self.paths = [primary] + [p for p in list(parents) + list(romdir_zips) if p != primary]
        self.paths = list(dict.fromkeys(self.paths))
        self.missing = []
        self.mismatch = []

    def crc_set(self, only_primary=False):
        out = set()
        for p in (self.paths[:1] if only_primary else self.paths):
            out |= set(self.zip_of(p)[1]['crcs'])
        return out

    def get(self, name, crc, allow_mismatch=False):
        if crc is not None:
            for p in self.paths:                  # same name + same CRC in the game zip, then any file with that CRC anywhere
                zf, ix = self.zip_of(p)
                i = ix['crcs'].get(crc)
                if i is not None:
                    return zf.read(i)
            for p in self.paths:                  # the name exists but with another CRC: another dump of the ROM
                zf, ix = self.zip_of(p)
                if name in ix['names']:
                    self.mismatch.append((name, crc, ix['names'][name].CRC, os.path.basename(p)))
                    if allow_mismatch:
                        return zf.read(ix['names'][name])
                    break
            self.missing.append((name, crc))
            return b''
        for p in self.paths:                      # no CRC in the MRA: by name only
            zf, ix = self.zip_of(p)
            if name in ix['names']:
                return zf.read(ix['names'][name])
        self.missing.append((name, None))
        return b''

def part_bytes(pool, p, allow_mismatch=False):
    if p.get('name') is None:                    # literal bytes; repeat= applies here too (e.g. 0x40000 x FF padding in Ghouls'n Ghosts)
        return bytes(int(x, 16) for x in p.text.split()) * int(p.get('repeat', '1'), 0)
    crc = int(p.get('crc'), 16) if p.get('crc') else None
    d = pool.get(p.get('name'), crc, allow_mismatch)
    off = int(p.get('offset', '0'), 0)
    ln = int(p.get('length', '0'), 0) or len(d) - off
    d = d[off:off + ln]
    return d * int(p.get('repeat', '1'), 0)

def interleave(pool, el, allow_mismatch=False):
    width = int(el.get('output')) // 8
    parts = []
    for p in el.findall('part'):
        m = p.get('map')
        data = part_bytes(pool, p, allow_mismatch)
        digits = [int(c) for c in m][::-1]   # MRA map strings are written MSB first: the rightmost digit is output byte 0
        assert len(digits) == width, f"map {m} does not match output {width*8}"
        parts.append((data, digits, sum(1 for d in digits if d)))
    if any(len(d) == 0 for d, _, _ in parts):    # a missing file: the error is reported by the caller
        return b''
    words = len(parts[0][0]) // parts[0][2]
    out = bytearray(words * width)
    for data, digits, n in parts:
        assert len(data) == words * n, "interleave parts of different length"
        for pos, d in enumerate(digits):
            if d:
                out[pos::width] = data[d - 1::n]
    return bytes(out)

def build_stream(root, pool, allow_mismatch=False):
    rom = [r for r in root.iter('rom') if r.get('index') == '0'][0]
    out = bytearray()
    bounds = {0}
    for el in rom:
        if el.tag == 'part':
            out += part_bytes(pool, el, allow_mismatch)
        elif el.tag == 'interleave':
            out += interleave(pool, el, allow_mismatch)
        bounds.add(len(out) - 64)
    # self-check: the region offsets of the header (Z80, OKI, graphics, 1 KiB units) must fall exactly on a boundary between MRA elements;
    # otherwise some element has the wrong length (this caught the ignored repeat= of literal parts) and the game would load scrambled
    if len(out) > 64 and not pool.missing:
        for i, nm in ((0, 'Z80'), (2, 'OKI'), (4, 'graphics')):
            off = int.from_bytes(out[i:i + 2], 'little') << 10
            if off not in bounds:
                raise ValueError(f"header says the {nm} region starts at 0x{off:x}, but no MRA element ends there (element boundaries: {', '.join('0x%x' % b for b in sorted(bounds))}): a ROM has the wrong size")
    return bytes(out)

def mra_files(root):
    """[(file name, crc)] of everything the MRA needs for <rom index=0>."""
    out = []
    for r in root.iter('rom'):
        if r.get('index') == '0':
            for p in r.iter('part'):
                if p.get('crc'):
                    out.append((p.get('name'), int(p.get('crc'), 16)))
    return out

def mra_crcs(root):
    """CRCs of all files the MRA needs for <rom index=0>."""
    rom = [r for r in root.iter('rom') if r.get('index') == '0']
    out = set()
    for r in rom:
        for p in r.iter('part'):
            if p.get('crc'):
                out.add(int(p.get('crc'), 16))
    return out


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

def load_mras(mra_arg):
    paths = [mra_arg] if os.path.isfile(mra_arg) else [os.path.join(mra_arg, f) for f in sorted(os.listdir(mra_arg)) if f.lower().endswith('.mra')]
    out = []
    for pth in paths:
        try:
            root = ET.parse(pth).getroot()
        except ET.ParseError:
            continue
        if root.find('.//rom[@index="0"]') is None:
            continue
        out.append(dict(path=pth, root=root, setname=text(root, 'setname'), name=text(root, 'name'), rbf=text(root, 'rbf'), crcs=mra_crcs(root), files=mra_files(root)))
    return out

def inside_git(path):
    p = os.path.abspath(path)
    while True:
        if os.path.exists(os.path.join(p, '.git')):
            return p
        q = os.path.dirname(p)
        if q == p:
            return None
        p = q

def zip_crcs(path):
    return set(RomPool.zip_of(path)[1]['crcs'])

def rank_mras(zippath, mras, all_crcs, alias=None):
    """Candidate MRAs for a zip, best first. all_crcs = CRCs available (this zip + parents + romdir).
    Key: fully covered by the available files (matching is by ROM CRC, because old MAME set names do not mean the same dump as
    the same name today), then coverage, then setname == zip name (or --alias), then how many of the zip's own files the MRA uses.
    An --alias forces that MRA."""
    stem = os.path.splitext(os.path.basename(zippath))[0]
    want = (alias or {}).get(stem, stem)
    own = zip_crcs(zippath)
    rows = []
    for m in mras:
        if not m['crcs']:
            continue
        if want != stem and m['setname'] != want:      # --alias OLD=NEW: only the MRA NEW
            continue
        have = m['crcs'] & all_crcs
        used_own = len(m['crcs'] & own)
        if used_own == 0 and m['setname'] != want:      # the zip must contribute at least one file (otherwise any set that is covered by other zips would match)
            continue
        rows.append(dict(m=m, cov=len(have) / len(m['crcs']), full=(have == m['crcs']), name_eq=(m['setname'] == want),
                         used_own=used_own, own_frac=(used_own / len(own) if own else 0), missing=sorted(m['crcs'] - all_crcs)))
    rows.sort(key=lambda r: (not r['full'], -round(r['cov'], 3), not r['name_eq'], -r['own_frac'], -r['used_own'], len(r['m']['crcs'])))
    return rows

def cmd_list(folder):
    n_ok = n_bad = 0
    for m in load_mras(folder):
        ok = m['rbf'] in SUPPORTED_RBF
        n_ok += ok; n_bad += not ok
        print(f"{'ok ' if ok else 'NO '} {m['setname']:12} {m['rbf']:9} {m['name']}")
    print(f"{n_ok} supported, {n_bad} not supported (rbf other than jtcps1)")

def cmd_suggest(zips, mras, pool_extra, alias):
    """Table: zip name -> best MRA by ROM CRCs (this finds the new setname of old MAME names)."""
    print(f"{'zip':14} {'-> MRA setname':16} {'coverage':9} {'own':>5}  game")
    for z in zips:
        extra = pool_extra(z)
        all_crcs = zip_crcs(z)
        for e in extra:
            all_crcs |= zip_crcs(e)
        rows = rank_mras(z, [m for m in mras if m['rbf'] in SUPPORTED_RBF], all_crcs, alias)
        st = os.path.splitext(os.path.basename(z))[0]
        if not rows:
            print(f"{st:14} (no MRA)")
            continue
        r = rows[0]
        flag = "" if r['m']['setname'] == st else "   <-- different name"
        print(f"{st:14} {r['m']['setname']:16} {r['cov']*100:5.0f}%    {r['used_own']:>4}  {r['m']['name']}{flag}" + ("" if r['full'] else f"   MISSING {len(r['missing'])} crc: " + ' '.join(f'{c:08x}' for c in r['missing'][:6])))

def convert(zippath, mras, outdir, extra, allow_mismatch, alias, force_unsupported):
    stem = os.path.splitext(os.path.basename(zippath))[0]
    pool = RomPool(zippath, [], extra)
    rows = rank_mras(zippath, mras, pool.crc_set(), alias)
    if not rows:
        return False, "no MRA at all"
    r = rows[0]
    if r['m']['rbf'] not in SUPPORTED_RBF and not force_unsupported:
        return False, f"matches MRA {r['m']['setname']} ({r['m']['name']}), a '{r['m']['rbf']}' game (CPS1.5 / QSound or CPS2): not supported by this beta"
    if not r['full'] and not allow_mismatch:
        m = r['m']
        absent = set(r['missing'])
        names = [f"{n or '?'} ({c:08x})" for n, c in m['files'] if c in absent]
        near = []
        for n, c in m['files']:
            if c in absent:
                for pth in pool.paths:
                    ix = RomPool.zip_of(pth)[1]
                    if n in ix['names']:
                        near.append(f"{n}: the set has crc {ix['names'][n].CRC:08x}, the MRA wants {c:08x}")
                        break
        msg = f"MRA {m['setname']} ({m['name']}) needs {len(absent)} of {len(m['crcs'])} files that are in no zip given: " + ', '.join(dict.fromkeys(names))
        if near:
            msg += ". Same file names with another CRC (another MAME version/dump): " + '; '.join(near) + " (--allow-crc-mismatch uses them, the game may not run)"
        return False, msg
    m = r['m']
    root = m['root']
    if m['rbf'] not in SUPPORTED_RBF and not force_unsupported:
        return False, f"MRA {m['setname']} is a '{m['rbf']}' game (CPS1.5 / QSound or CPS2); this beta only supports jtcps1 games"
    data = build_stream(root, pool, allow_mismatch)
    if pool.missing:
        return False, "missing " + ', '.join(f"{n} (crc {c:08x})" if c is not None else n for n, c in pool.missing)
    for name, want, got, zname in pool.mismatch:
        print(f"  warning: {name} in {zname} has crc {got:08x}, the MRA expects {want:08x}; used it anyway (--allow-crc-mismatch)")
    trailer, info = build_trailer(root)
    size = len(data) + 64
    if size > 0x1F00000:
        return False, f"container would be {size} bytes, the loader accepts at most 31 MiB"
    out = os.path.join(outdir, stem + '.cps1')
    with open(out, 'wb') as f:
        f.write(data + trailer)
    alias_note = "" if m['setname'] == stem else f"   [MRA {m['setname']}, not {stem}]"
    print(f"{out}: {size} bytes ({m['name']}){alias_note}")
    print(f"  regions at 0x{int.from_bytes(data[0:2], 'little') << 10:x} (Z80), 0x{int.from_bytes(data[2:4], 'little') << 10:x} (OKI), 0x{int.from_bytes(data[4:6], 'little') << 10:x} (gfx); crc32 of the game data {zlib.crc32(data):08x}")
    d = info['default']
    print(f"  DIP defaults A/B/C = {d[0]:02x},{d[1]:02x},{d[2]:02x}; free play {info['free_play']}; flip {info['flip']}; test {info['test']}; difficulty {info['difficulty']}")
    for k in ('free_play', 'flip', 'difficulty'):
        if info[k] is None:
            print(f"  note: no {k.replace('_', ' ')} dip found in the MRA: that OSD option does nothing for this game")
    return True, out

def main():
    ap = argparse.ArgumentParser(description="Convert MAME CPS1 zips into .cps1 containers (see the docstring / docs/CONVERTING.md).")
    ap.add_argument('zips', nargs='*', help="MAME romset zip(s) (a bare name like ffight or ffight.zip is looked up in --romdir)")
    ap.add_argument('--mra', help="an .mra file, or the folder with the jtbin MRAs")
    ap.add_argument('--out', help="output folder (must NOT be inside a git repository)")
    ap.add_argument('--romdir', help="folder with MAME zips: every zip in it is indexed by CRC, so clone sets find their parent files without --parent")
    ap.add_argument('--all', action='store_true', help="convert every zip of --romdir")
    ap.add_argument('--parent', action='append', default=[], metavar='ZIP', help="extra zip to take files from (repeatable); not needed with --romdir")
    ap.add_argument('--alias', action='append', default=[], metavar='OLD=NEW', help="force the MRA setname NEW for the zip OLD (old MAME names differ from the MRA names)")
    ap.add_argument('--suggest', action='store_true', help="do not convert: print which MRA each zip matches by ROM CRCs (old name -> MRA setname)")
    ap.add_argument('--allow-crc-mismatch', action='store_true', help="use a file with the right name but another CRC (a different dump) instead of failing")
    ap.add_argument('--list', metavar='MRA_FOLDER', help="list the games of an MRA folder and whether they are supported")
    ap.add_argument('--force-in-git', action='store_true', help="allow writing inside a git work tree (never do this with game data)")
    ap.add_argument('--force-unsupported', action='store_true', help="also convert CPS1.5/QSound games (they will not run)")
    a = ap.parse_args()
    if a.list:
        return cmd_list(a.list)
    if not a.mra:
        ap.error("need --mra (or --list)")
    mras = load_mras(a.mra)
    alias = dict(x.split('=', 1) for x in a.alias)
    romdir_zips = sorted(os.path.join(a.romdir, f) for f in os.listdir(a.romdir) if f.lower().endswith('.zip')) if a.romdir else []
    zips = []
    for z in a.zips:
        if os.path.isfile(z):
            zips.append(z)
        elif a.romdir and os.path.isfile(os.path.join(a.romdir, z if z.endswith('.zip') else z + '.zip')):
            zips.append(os.path.join(a.romdir, z if z.endswith('.zip') else z + '.zip'))
        else:
            raise SystemExit(f"error: zip not found: {z}")
    if a.all:
        zips += [z for z in romdir_zips if z not in zips]
    if not zips:
        ap.error("no zips given")
    extra = lambda z: [p for p in a.parent + romdir_zips if os.path.abspath(p) != os.path.abspath(z)]
    if a.suggest:
        return cmd_suggest(zips, mras, extra, alias)
    if not a.out:
        ap.error("need --out")
    os.makedirs(a.out, exist_ok=True)
    g = inside_git(a.out)
    if g and not a.force_in_git:
        raise SystemExit(f"error: {a.out} is inside the git work tree {g}; game data must never be committed. Use another folder.")
    ok = bad = 0
    failed = []
    for z in zips:
        try:
            good, msg = convert(z, mras, a.out, extra(z), a.allow_crc_mismatch, alias, a.force_unsupported)
        except (zipfile.BadZipFile, KeyError, AssertionError, ValueError) as e:
            good, msg = False, f"{type(e).__name__}: {e}"
        if good:
            ok += 1
        else:
            bad += 1
            failed.append((os.path.basename(z), msg))
            print(f"FAILED {os.path.basename(z)}: {msg}")
    print(f"\n{ok} converted, {bad} failed")
    if failed:
        sys.exit(1)

if __name__ == '__main__':
    main()
