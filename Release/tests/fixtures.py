#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Synthetic test data for the CPS1 converters. NO real game data: every "ROM" here is random bytes made on the spot.

make(outdir) writes
  outdir/games.json            a small game table made by scripts/gen_games.py from the fake .mra files below
  outdir/scenarios/<name>/*.zip   folders of synthetic zips (good sets, clone set, QSound set, damaged zips ...)
  outdir/expected/<set>.cps1   the container each good game must produce (computed here by a separate, plain implementation)
  outdir/expected.json         what status each zip of each scenario must get
"""
import importlib.util, json, os, random, struct, sys, zipfile, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

def _jload(p):
    with open(p, encoding='utf-8') as f:
        return json.load(f)

def _load_gen():
    spec = importlib.util.spec_from_file_location('gen_games', os.path.join(ROOT, 'scripts', 'gen_games.py'))
    m = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(m)
    return m

def crc(b):
    return zlib.crc32(b) & 0xffffffff

def rnd(seed, n):
    return random.Random(seed).randbytes(n) if hasattr(random.Random, 'randbytes') else bytes(random.Random(seed).getrandbits(8) for _ in range(n))

# ---- the fake game: header | main CPU (interleave 16 + FF padding) | Z80 | OKI | graphics (interleave 64)
FILES = {
    'm1.bin': rnd(1, 4096), 'm2.bin': rnd(2, 4096),
    'z80.bin': rnd(3, 4096),                                   # only bytes 16..2063 are used (offset/length)
    'oki1.bin': rnd(4, 1024), 'oki2.bin': rnd(5, 1024),
    'g1.bin': rnd(6, 1024), 'g2.bin': rnd(7, 1024), 'g3.bin': rnd(8, 1024), 'g4.bin': rnd(9, 1024),
}
CLONE_FILES = dict(FILES)
CLONE_FILES['m1.bin'] = rnd(11, 4096)                          # the clone has its own m1 and g4
CLONE_FILES['g4.bin'] = rnd(12, 1024)

def header(z80_kib, oki_kib, gfx_kib):
    h = bytearray(64)
    h[0:2] = struct.pack('<H', z80_kib); h[2:4] = struct.pack('<H', oki_kib); h[4:6] = struct.pack('<H', gfx_kib)
    h[6:10] = b'\x01\x02\x03\x04'
    return bytes(h)

HDR = header(10, 12, 14)

def mra(setname, name, files, rbf='jtcps1', zips=None, players=2):
    c = {n: '%08x' % crc(d) for n, d in files.items()}
    hdr = ' '.join('%02X' % b for b in HDR)
    body = f"""<misterromdescription>
    <rotation>horizontal</rotation>
    <name>{name}</name>
    <setname>{setname}</setname>
    <mameversion>0282</mameversion>
    <year>1990</year><manufacturer>Test</manufacturer>
    <players>{players}</players>
    <rbf>{rbf}</rbf>
    <region>World</region>
    <rom index="0" zip="{zips or setname + '.zip'}" md5="None" address="0x30000000">
        <part>{hdr}</part>
        <interleave output="16">
            <part name="m1.bin" crc="{c['m1.bin']}" map="01"/>
            <part name="m2.bin" crc="{c['m2.bin']}" map="10"/>
        </interleave>
        <part repeat="2048">FF</part>
        <part name="z80.bin" crc="{c['z80.bin']}" offset="0x10" length="0x800"/>
        <part name="oki1.bin" crc="{c['oki1.bin']}"/>
        <part name="oki2.bin" crc="{c['oki2.bin']}"/>
        <interleave output="64">
            <part name="g1.bin" crc="{c['g1.bin']}" map="00000021"/>
            <part name="g2.bin" crc="{c['g2.bin']}" map="00002100"/>
            <part name="g3.bin" crc="{c['g3.bin']}" map="00210000"/>
            <part name="g4.bin" crc="{c['g4.bin']}" map="21000000"/>
        </interleave>
    </rom>
    <rom index="1"><part>00 40</part></rom>
    <switches page_id="1" page_name="Switches" base="16" default="ff,f4,9f">
        <dip name="Difficulty Level 1" bits="8,10" ids="Hardest,Harder,Hard,Medium,Normal,Easy,Easier,Easiest"/>
        <dip name="Free Play" bits="18" ids="On,Off"/>
        <dip name="Flip Screen" bits="20" ids="On,Off"/>
        <dip name="Game Mode" bits="23" ids="Test,Game"/>
    </switches>
    <buttons names="A,B,C" count="3"/>
</misterromdescription>
"""
    return body

def zip_write(path, files, method=zipfile.ZIP_DEFLATED):
    with zipfile.ZipFile(path, 'w', method) as z:
        for n, d in files.items():
            z.writestr(zipfile.ZipInfo(n, (2020, 1, 1, 0, 0, 0)), d, compress_type=method)

def make(outdir):
    g = _load_gen()
    mra_dir = os.path.join(outdir, 'mra')
    os.makedirs(mra_dir, exist_ok=True)
    qs_files = dict(FILES); qs_files['g1.bin'] = rnd(21, 1024)
    games = {
        'testgame': mra('testgame', 'Test &amp; Game: The &quot;Fake&quot; (World 900101)', FILES),
        'testclone': mra('testclone', 'Test Game (Clone 900202)', CLONE_FILES, zips='testclone.zip|testgame.zip'),
        'qsgame': mra('qsgame', 'Q Sound Test (World)', qs_files, rbf='jtcps15'),
    }
    for k, v in games.items():
        with open(os.path.join(mra_dir, k + '.mra'), 'w', encoding='utf-8') as f:
            f.write(v)
    games_list, mame = g.load_games(mra_dir)
    table = {'format': 1, 'about': 'synthetic test table', 'mame_version': mame[0], 'messages': _jload(os.path.join(ROOT, 'data', 'messages.json')), 'games': games_list}
    with open(os.path.join(outdir, 'games.json'), 'w', encoding='utf-8') as f:
        f.write(g.dump(table))

    sc = os.path.join(outdir, 'scenarios')
    exp = {}
    def scen(name):
        d = os.path.join(sc, name); os.makedirs(d, exist_ok=True); return d

    # the two parts of a "clone set": the clone zip holds only what differs from the parent
    parent_only = {k: v for k, v in FILES.items() if CLONE_FILES[k] is v or CLONE_FILES[k] == v}
    clone_only = {k: v for k, v in CLONE_FILES.items() if FILES[k] != v}

    d = scen('good')
    zip_write(os.path.join(d, 'testgame.zip'), FILES)
    zip_write(os.path.join(d, 'testclone.zip'), clone_only)
    zip_write(os.path.join(d, 'oldname.zip'), FILES, zipfile.ZIP_STORED)          # same game under another (old MAME) name
    with open(os.path.join(d, 'readme.txt'), 'w') as f: f.write('not a zip')
    exp['good'] = {'testgame.zip': 'ok', 'testclone.zip': 'ok', 'oldname.zip': 'renamed'}

    d = scen('noparent')
    zip_write(os.path.join(d, 'testclone.zip'), clone_only)
    exp['noparent'] = {'testclone.zip': 'missing_files'}

    d = scen('qsound')
    zip_write(os.path.join(d, 'qsgame.zip'), qs_files)
    exp['qsound'] = {'qsgame.zip': 'qsound'}

    d = scen('wrongversion')
    changed = dict(FILES); changed['g2.bin'] = rnd(31, 1024)
    zip_write(os.path.join(d, 'testgame.zip'), changed)
    exp['wrongversion'] = {'testgame.zip': 'wrong_version'}

    d = scen('missing')
    part = dict(FILES); del part['oki2.bin']
    zip_write(os.path.join(d, 'testgame.zip'), part)
    exp['missing'] = {'testgame.zip': 'missing_files'}

    d = scen('unknown')
    zip_write(os.path.join(d, 'other.zip'), {'x.bin': rnd(41, 500), 'y.bin': rnd(42, 500)})
    exp['unknown'] = {'other.zip': 'unknown_set'}

    d = scen('damaged')
    with open(os.path.join(d, 'notazip.zip'), 'wb') as f: f.write(b'this is not a zip file at all, just text' * 5)
    full = os.path.join(d, 'full.tmp')
    zip_write(full, FILES)
    with open(full, 'rb') as f: raw = f.read()
    os.remove(full)
    with open(os.path.join(d, 'truncated.zip'), 'wb') as f: f.write(raw[:len(raw) // 2])
    # CRC error: a stored zip with one flipped data byte (the directory keeps the old CRC)
    stored = os.path.join(d, 'badcrc.zip')
    zip_write(stored, FILES, zipfile.ZIP_STORED)
    with open(stored, 'rb') as f: b = bytearray(f.read())
    pos = bytes(b).find(FILES['g3.bin'][:32])
    b[pos + 5] ^= 0xff
    with open(stored, 'wb') as f: f.write(bytes(b))
    exp['damaged'] = {'notazip.zip': 'not_zip', 'truncated.zip': 'not_zip', 'badcrc.zip': 'crc_error'}

    d = scen('archives')
    with open(os.path.join(d, 'sets.7z'), 'wb') as f: f.write(b'7z\xbc\xaf\x27\x1c' + b'\0' * 30)
    zip_write(os.path.join(d, 'testgame.zip'), FILES)
    exp['archives'] = {'sets.7z': 'not_zip_ext', 'testgame.zip': 'ok'}

    # expected containers, from the plain reference builder in this file
    ed = os.path.join(outdir, 'expected'); os.makedirs(ed, exist_ok=True)
    for setname, files in (('testgame', FILES), ('testclone', CLONE_FILES)):
        gm = [x for x in games_list if x['set'] == setname][0]
        with open(os.path.join(ed, setname + '.cps1'), 'wb') as f:
            f.write(plain_container(files, bytes.fromhex(gm['trailer'])))
    with open(os.path.join(outdir, 'expected.json'), 'w') as f:
        json.dump(exp, f, indent=1)
    return outdir

def plain_container(files, trailer):
    """Straight-line construction of the expected bytes of the fake game (independent of the layout engine in the converters)."""
    out = bytearray(HDR)
    main = bytearray(len(files['m1.bin']) * 2)
    main[0::2] = files['m1.bin']
    main[1::2] = files['m2.bin']
    out += main
    out += b'\xff' * 2048
    out += files['z80.bin'][0x10:0x10 + 0x800]
    out += files['oki1.bin'] + files['oki2.bin']
    gfx = bytearray(len(files['g1.bin']) * 4)
    for i, n in enumerate(('g1.bin', 'g2.bin', 'g3.bin', 'g4.bin')):
        gfx[2 * i::8] = files[n][0::2]
        gfx[2 * i + 1::8] = files[n][1::2]
    out += gfx
    return bytes(out) + trailer

if __name__ == '__main__':
    print(make(sys.argv[1]))
