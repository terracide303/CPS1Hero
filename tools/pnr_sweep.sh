#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# usage: tools/pnr_sweep.sh <builddir> <json> <lpf> <tag> <seed...>   (max 3 seeds in parallel, nice 10)
# Writes <builddir>/<tag>_s<seed>.{log,cfg}; prints the summary line per seed.
B=$1; J=$2; L=$3; T=$4; shift 4
export PATH=/tmp/ext2tmp/oss/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
run() { s=$1; nice -n 19 nextpnr-ecp5 --45k --package CABGA256 --speed 6 --json $J --lpf $L --timing-allow-fail --lpf-allow-unconstrained --seed $s --textcfg $B/${T}_s$s.cfg > $B/${T}_s$s.out 2> $B/${T}_s$s.log; }
export -f run; export B J L T
printf '%s\n' "$@" | xargs -P 3 -I{} bash -c 'run {}'
for s in "$@"; do echo "seed $s: $(grep -E 'Max frequency for clock' $B/${T}_s$s.log | tail -3 | sed 's/Info: //' | tr '\n' ' ')"; done
