#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""check_contiguous.py - is a file on a FAT32 SD card one contiguous run of sectors? (read only)

The CPS1 direct-mode loader (docs/dev/DIRECTLOAD.md) is fast when the RP2350 can tell the FPGA the start sector of the .cps1 file once
(SDC cmd 6). That is only possible when all clusters of the file follow each other. Otherwise the FPGA asks the RP2350 to translate
every sector (slower but still works).

usage: tools/check_contiguous.py IMAGE_OR_DEVICE PATH_ON_CARD [PATH2 ...]
         IMAGE_OR_DEVICE  a raw SD image (dd of the card), or a device node (read only; macOS: /dev/rdiskN, may need sudo)
         PATH_ON_CARD     e.g. /game.cps1 or /games/Final Fight (Japan) [ffightj].cps1 ; "*" lists every .cps1 below the root
       tools/check_contiguous.py --mount /Volumes/NO\\ NAME game.cps1 ...
         with --mount the card is found from the mount point (diskutil info) and the paths are relative to it

Prints, per file: size, first cluster, start sector (absolute LBA = what the firmware sends in SDC cmd 6), cluster runs, verdict.
Exit status 0 if every file is contiguous, 1 otherwise, 2 on errors. Handles MBR or superfloppy FAT32 and long file names. Never writes.
"""
import struct, sys, os, subprocess, re

class Fat32:
    def __init__(self, f):
        self.f = f
        f.seek(0); boot = f.read(512)
        self.part_lba = 0
        if boot[510:512] != b'\x55\xaa':
            raise SystemExit("no 55AA signature in sector 0: not a FAT card image")
        if not self._is_fat_boot(boot):
            # MBR: take the first partition entry of type 0x0b/0x0c (FAT32) or any non-empty one
            ent = None
            for i in range(4):
                e = boot[446 + 16 * i: 462 + 16 * i]
                ptype, lba = e[4], struct.unpack('<I', e[8:12])[0]
                if ptype in (0x0b, 0x0c, 0x0e, 0x06) and lba:
                    ent = lba; break
            if ent is None:
                raise SystemExit("no FAT partition in the MBR")
            self.part_lba = ent
            f.seek(ent * 512); boot = f.read(512)
            if not self._is_fat_boot(boot):
                raise SystemExit("partition does not start with a FAT boot sector")
        (self.bps, self.spc, self.rsvd, self.nfats) = struct.unpack('<HBHB', boot[11:17])
        self.fatsz = struct.unpack('<I', boot[36:40])[0]
        self.root_clus = struct.unpack('<I', boot[44:48])[0]
        if self.bps != 512 or self.fatsz == 0:
            raise SystemExit("not FAT32 with 512-byte sectors (bytes/sector %d, FAT size %d)" % (self.bps, self.fatsz))
        self.fat_lba = self.part_lba + self.rsvd
        self.data_lba = self.fat_lba + self.nfats * self.fatsz
        self._fat_cache = {}

    @staticmethod
    def _is_fat_boot(b):
        return b[0] in (0xeb, 0xe9) and struct.unpack('<H', b[11:13])[0] == 512 and b[16] in (1, 2)

    def sector(self, lba):
        self.f.seek(lba * 512); return self.f.read(512)

    def clus_lba(self, c):
        return self.data_lba + (c - 2) * self.spc

    def next_clus(self, c):
        sec = self.fat_lba + (c * 4) // 512
        if sec not in self._fat_cache:
            self._fat_cache[sec] = self.sector(sec)
        v = struct.unpack('<I', self._fat_cache[sec][(c * 4) % 512:(c * 4) % 512 + 4])[0] & 0x0fffffff
        return v

    def chain(self, c):
        out = []
        while 2 <= c < 0x0ffffff8:
            out.append(c)
            if len(out) > 10_000_000: raise SystemExit("cluster chain loop")
            c = self.next_clus(c)
        return out

    def read_dir(self, c):
        """yield (name, attr, first_cluster, size) of a directory (long names assembled)"""
        lfn = []
        for cl in self.chain(c):
            for s in range(self.spc):
                data = self.sector(self.clus_lba(cl) + s)
                for i in range(0, 512, 32):
                    e = data[i:i + 32]
                    if e[0] == 0: return
                    if e[0] == 0xe5: lfn = []; continue
                    if e[11] == 0x0f:
                        part = (e[1:11] + e[14:26] + e[28:32]).decode('utf-16-le', 'ignore')
                        lfn.insert(0, part.split('\x00')[0].split('￿')[0]); continue
                    if e[11] & 0x08: lfn = []; continue    # volume label
                    name = ''.join(lfn) if lfn else self._short(e[0:11])
                    lfn = []
                    hi, lo = struct.unpack('<H', e[20:22])[0], struct.unpack('<H', e[26:28])[0]
                    yield name, e[11], (hi << 16) | lo, struct.unpack('<I', e[28:32])[0]

    @staticmethod
    def _short(n):
        b = n[:8].decode('latin1').rstrip(); x = n[8:11].decode('latin1').rstrip()
        return b + ('.' + x if x else '')

    def find(self, path):
        parts = [p for p in path.replace('\\', '/').split('/') if p]
        c = self.root_clus; ent = None
        for i, p in enumerate(parts):
            ent = None
            for name, attr, fc, size in self.read_dir(c):
                if name.lower() == p.lower() and name not in ('.', '..'):
                    ent = (name, attr, fc, size); break
            if ent is None: return None
            if i < len(parts) - 1:
                if not ent[1] & 0x10: return None
                c = ent[2]
        return ent

    def walk(self, c=None, prefix=''):
        c = self.root_clus if c is None else c
        for name, attr, fc, size in self.read_dir(c):
            if name in ('.', '..'): continue
            if attr & 0x10:
                if fc >= 2: yield from self.walk(fc, prefix + name + '/')
            else:
                yield prefix + name

def report(fs, path):
    ent = fs.find(path)
    if ent is None:
        print("%s: NOT FOUND" % path); return 2
    name, attr, fc, size = ent
    if attr & 0x10 or fc < 2:
        print("%s: not a file (or empty)" % path); return 2
    ch = fs.chain(fc)
    need = (size + fs.spc * 512 - 1) // (fs.spc * 512)
    runs = []; start = ch[0]; prev = ch[0]
    for c in ch[1:]:
        if c != prev + 1: runs.append((start, prev)); start = c
        prev = c
    runs.append((start, prev))
    ok = len(runs) == 1 and len(ch) >= need
    print("%s: %d bytes, %d clusters of %d sectors, first cluster %d, start sector (LBA) %d, %d run(s): %s" % (
        path, size, len(ch), fs.spc, fc, fs.clus_lba(fc), len(runs),
        ", ".join("%d-%d" % r for r in runs[:6]) + (" ..." if len(runs) > 6 else "")))
    print("   -> %s" % ("CONTIGUOUS: the RP2350 sends SDC cmd 6 (start sector %d), the FPGA reads the card alone (fast)" % fs.clus_lba(fc) if ok else
                        "FRAGMENTED (%d runs): no cmd 6, every sector is translated by the RP2350 (slower). Fix: copy the file again to a freshly formatted card, big file first" % len(runs)))
    return 0 if ok else 1

def main(argv):
    if len(argv) < 3 or argv[1] in ('-h', '--help'):
        print(__doc__); return 2
    if argv[1] == '--mount':
        info = subprocess.run(['diskutil', 'info', argv[2]], capture_output=True, text=True).stdout
        m = re.search(r'Device Node:\s+(\S+)', info)
        if not m: raise SystemExit("diskutil info %s failed" % argv[2])
        argv = [argv[0], m.group(1).replace('/dev/disk', '/dev/rdisk')] + argv[3:]
    with open(argv[1], 'rb') as f:
        fs = Fat32(f)
        print("FAT32: partition at LBA %d, %d sectors/cluster, data area at LBA %d" % (fs.part_lba, fs.spc, fs.data_lba))
        worst = 0; paths = []
        for p in argv[2:]:
            if p == '*': paths += ['/' + x for x in fs.walk() if x.lower().endswith('.cps1')]
            else: paths.append(p)
        for p in paths: worst = max(worst, report(fs, p))
    return worst

if __name__ == '__main__':
    sys.exit(main(sys.argv))
