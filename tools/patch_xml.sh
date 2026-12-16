#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Put a changed cps1.xml into a built bitstream without place-and-route (the menu ROM is an init-BRAM, 1024x8 after padding;
# the gzip must still fit XML_GZIP_LEN bytes, see tools/mkxml.sh). Usage: tools/patch_xml.sh old.xml in.bit out.bit
# Needs oss-cad-suite on PATH and TRELLIS_DB (default /tmp/ext2tmp/oss/share/trellis/database). ecppack flags as in README.
set -e
DB=${TRELLIS_DB:-/tmp/ext2tmp/oss/share/trellis/database}
D=$(cd "$(dirname "$0")/../src/ecp5/companion" && pwd); T=$(mktemp -d)
padto() { awk -v n="$1" '{print} END{for(i=NR;i<n;i++) print "00"}' "$2" > "$3"; }
gzip -9nc "$1" | xxd -p -c1 > "$T/o.raw"; n=$(wc -l < "$T/o.raw")
padto 728 "$T/o.raw" "$T/o.hex"; padto 1024 "$T/o.hex" "$T/o1k.hex"; padto 1024 "$D/cps1_xml.hex" "$T/n1k.hex"
ecpunpack --db "$DB" "$2" "$T/in.config" >/dev/null
ecpbram -i "$T/in.config" -o "$T/out.config" -f "$T/o1k.hex" -t "$T/n1k.hex"
ecppack --db "$DB" --compress --freq 62.0 "$T/out.config" "$3"; rm -rf "$T"; echo "patched -> $3"
