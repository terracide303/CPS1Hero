#!/bin/bash
# usage: pnr_summary.sh <builddir> <tag> : final (post-route) Fmax per clock and seed
for f in $1/$2_s*.log; do s=${f##*_s}; s=${s%.log}
  echo "seed $s: $(grep -E 'Max frequency for clock' $f | sed -E "s/.*clock '\\\$glbnet\\\$([a-z0-9]+)': ([0-9.]+) MHz.*/\1 \2/" | awk '{a[$1]=$2} END{for(k in a) printf "%s=%s ", k, a[k]}')"
done | sort -V
