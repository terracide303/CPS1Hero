#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# usage: tools/pnr_one.sh <builddir> <json> <lpf> <tag> <seed>   - ONE nextpnr seed (about 1.5 GB), nice 19. Never run two at once (owner's 8 GB Mac).
B=$1; J=$2; L=$3; T=$4; s=$5
export PATH=/tmp/ext2tmp/oss/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
nice -n 19 nextpnr-ecp5 --45k --package CABGA256 --speed 6 --json $J --lpf $L --timing-allow-fail --lpf-allow-unconstrained --seed $s --textcfg $B/${T}_s$s.cfg > $B/${T}_s$s.out 2> $B/${T}_s$s.log
