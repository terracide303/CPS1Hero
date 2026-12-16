#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# usage: pnr_summary.sh <builddir> <tag> : final (post-route) Fmax per clock and seed
for f in $1/$2_s*.log; do s=${f##*_s}; s=${s%.log}
  echo "seed $s: $(grep -E 'Max frequency for clock' $f | sed -E "s/.*clock +'\\\$glbnet\\\$([A-Za-z0-9_.]+)': ([0-9.]+) MHz \(([A-Z]+).*/\1 \2 \3/" | awk '{a[$1]=$2" "$3} END{for(k in a) printf "%s=%s | ", k, a[k]}')"
done | sort -V
