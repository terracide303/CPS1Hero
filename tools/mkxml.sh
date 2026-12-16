#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# cps1.xml -> gzip -9n -> one hex byte per line (cps1_xml.hex, git-ignored).
# The hex is padded with 00 up to XML_GZIP_LEN of tools/build_b.sh (the firmware reads the gzip stream and ignores
# trailing bytes), so the menu ROM keeps its size and a changed menu can be patched into a built bitstream with ecpbram.
D=$(cd "$(dirname "$0")/../src/ecp5/companion" && pwd)
B="$(dirname "$0")/build_b.sh"
want=$(grep -o 'XML_GZIP_LEN=[0-9]*' "$B" | head -1 | cut -d= -f2)
gzip -9nc "$D/cps1.xml" | xxd -p -c1 > "$D/cps1_xml.hex"
n=$(wc -l < "$D/cps1_xml.hex" | tr -d ' ')
if [ "$n" -gt "$want" ]; then echo "WARNING: gzip is $n bytes, set XML_GZIP_LEN=$n in tools/build_b.sh (a bitstream patch is then not possible)"; fi
i=$n; while [ "$i" -lt "$want" ]; do echo 00 >> "$D/cps1_xml.hex"; i=$((i+1)); done
echo "cps1_xml.hex: gzip $n bytes, padded to $(wc -l < "$D/cps1_xml.hex" | tr -d ' ') (XML_GZIP_LEN=$want)"
