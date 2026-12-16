#!/bin/bash
# cps1.xml -> gzip -9n -> one hex byte per line (cps1_xml.hex, git-ignored); prints the length for XML_GZIP_LEN in build_b.sh
D=$(cd "$(dirname "$0")/../src/ecp5/companion" && pwd)
gzip -9nc $D/cps1.xml | xxd -p -c1 > $D/cps1_xml.hex
n=$(wc -l < $D/cps1_xml.hex | tr -d ' ')
grep -q "XML_GZIP_LEN=$n " "$(dirname "$0")/build_b.sh" || echo "WARNING: set XML_GZIP_LEN=$n in tools/build_b.sh"
echo "cps1_xml.hex: $n bytes"
