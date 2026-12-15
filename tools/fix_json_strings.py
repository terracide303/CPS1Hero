#!/usr/bin/env python3 -I
# SPDX-License-Identifier: GPL-3.0-or-later
"""fix_json_strings.py in.json out.json: yosys-slang writes string parameters of black-box primitive instances (here the SCUBA DP16KD of
sector_dpram.v) as bit vectors; nextpnr then aborts with 'Expecting string value but got integer'. Convert bit vectors that decode to printable ASCII back to strings."""
import json, sys
j = json.load(open(sys.argv[1]))
n = 0
for m in j['modules'].values():
    for c in m.get('cells', {}).values():
        if c['type'] not in ('DP16KD', 'EHXPLLL', 'PDPW16KD', 'TRELLIS_DPR16X4'):
            continue
        for k, v in c.get('parameters', {}).items():
            if isinstance(v, str) and len(v) >= 24 and len(v) % 8 == 0 and set(v) <= set('01'):
                b = bytes(int(v[i:i+8], 2) for i in range(0, len(v), 8))
                if all(32 <= x < 127 for x in b):
                    c['parameters'][k] = b.decode(); n += 1
json.dump(j, open(sys.argv[2], 'w'))
print('converted', n, 'string parameters')
