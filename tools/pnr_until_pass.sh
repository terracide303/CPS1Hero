#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# usage: tools/pnr_until_pass.sh <builddir> <lpf> <tag> <first_seed> <last_seed> : one seed at a time (nice 19), stops at the first seed with clk_hi >= 80 MHz
B=$1; L=$2; T=$3
for s in $(seq $4 $5); do
  /tmp/ext2tmp/cps1/tools/pnr_one.sh $B $B/cps1_b.json $L $T $s
  f=$(grep -E "Max frequency for clock +'\\\$glbnet\\\$clk_(dq|hi)'" $B/${T}_s$s.log | tail -1 | sed -E "s/.*': ([0-9.]+) MHz.*/\1/")
  echo "seed $s clk_hi $f" >> $B/until_pass.txt
  awk -v T="${THRESH:-80.0}" -v f="$f" 'BEGIN{exit !(f>=T)}' && { echo "PASS seed $s" >> $B/until_pass.txt; break; }
done
echo done >> $B/until_pass.txt
