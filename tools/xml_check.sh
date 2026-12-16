#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Parse cps1_xml.hex (gzip, as the core serves it) with the real FPGA-Companion puff + xml + config code on the host
# and list the root menu. Usage: tools/xml_check.sh [path to FPGA-Companion/src]
S=${1:-/Volumes/External\ II/tools/FPGA-Companion/src}
T=$(mktemp -d); mkdir "$T/inc"
printf '#include <stdlib.h>\n#define pvPortMalloc malloc\n#define vPortFree free\n' > "$T/inc/FreeRTOS.h"
HEX="$(cd "$(dirname "$0")/../src/ecp5/companion" && pwd)/cps1_xml.hex"
gcc -I"$T/inc" -I"$S" -o "$T/xc" "$(dirname "$0")/xml_check.c" "$S/config.c" "$S/xml.c" "$S/puff.c" && "$T/xc" "$HEX" | sed 's/\x1b\[[0-9;]*m//g' | grep -E "^(hex|puff|xml parse|root)"
rm -rf "$T"
