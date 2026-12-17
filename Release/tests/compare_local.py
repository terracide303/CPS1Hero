#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Used by tests/verify_local.sh: compares converter output with reference containers, byte for byte.
   compare_local.py REPORT.json OUTDIR REFDIR [LABEL]   (output files are named <set>.cps1 because verify_local.sh uses --names set)"""
import collections, filecmp, json, os, sys

rep, out, ref = sys.argv[1:4]
label = sys.argv[4] if len(sys.argv) > 4 else 'converter'
rep = json.load(open(rep))
refs = {f[:-5] for f in os.listdir(ref) if f.endswith('.cps1')}
same = diff = noref = 0
bad = []
for r in rep:
    if not r.get('out'):
        continue
    stem = r['zip'][:-4]
    rp = os.path.join(ref, stem + '.cps1')
    if not os.path.exists(rp):
        noref += 1
        continue
    if filecmp.cmp(os.path.join(out, r['out']), rp, shallow=False):
        same += 1
    else:
        diff += 1
        bad.append(stem)
converted = {r['zip'][:-4] for r in rep if r.get('out')}
print(f"[{label}] {len(rep)} zips: {sum(1 for r in rep if r.get('out'))} converted, {len(rep) - sum(1 for r in rep if r.get('out'))} not converted")
print(f"[{label}] against the {len(refs)} reference containers: {same} byte-identical, {diff} different, {len(refs - converted)} reference(s) not produced, {noref} produced without a reference")
if bad:
    print(f"[{label}] DIFFERENT: " + ' '.join(bad))
if refs - converted:
    print(f"[{label}] NOT PRODUCED: " + ' '.join(sorted(refs - converted)))
why = collections.Counter(r['status'] for r in rep if not r.get('out'))
for k, v in why.most_common():
    print(f"[{label}]   not converted, {k}: {v}")
sys.exit(1 if (diff or refs - converted) else 0)
