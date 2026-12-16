#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Quick regression run of the small iverilog testbenches, the menu-XML check and the converter's self-check.
# usage: tools/run_tests.sh [--full]     (--full also runs the direct-mode SD loader testbench, about 10 minutes)
# iverilog cannot take paths with spaces, so the sources are copied to a scratch folder first (TESTTMP, default /tmp/ext2tmp/cps1_tests).
# Needs: iverilog (+ vvp), gcc (xml_check), python3. Nothing here needs a board, a ROM or the FPGA toolchain.
export PATH=/opt/homebrew/bin:/tmp/ext2tmp/oss/bin:$PATH DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
R=$(cd "$(dirname "$0")/.." && pwd); W=${TESTTMP:-/tmp/ext2tmp/cps1_tests}; mkdir -p "$W"
S="$R/sim"; C="$R/src/core"; E="$R/src/ecp5"
cp "$S"/*.v "$S"/*.sv "$C"/*.v "$E"/cps1_lines.sv "$E"/crt/crt_lite_px.v "$E"/hdmi/serializer.sv "$E"/companion/rom_loader_sd.sv "$W"/
cd "$W" || exit 1
fail=0
run() { # name, expected-grep, command...
  n=$1; g=$2; shift 2
  out=$("$@" 2>&1); rc=$?
  if [ $rc -eq 0 ] && echo "$out" | grep -q -E "$g" && ! echo "$out" | grep -q -E "FAIL|MISMATCH|[: ][1-9][0-9]* errors"; then echo "PASS  $n"; else echo "FAIL  $n"; echo "$out" | tail -8; fail=1; fi
}
run aspect_tb    "." bash -c "iverilog -g2012 -o aspect_tb aspect_tb.v && vvp aspect_tb"
run dipmeta_tb   "." bash -c "iverilog -g2012 -o dipmeta_tb dipmeta_tb.v cps1_dipmeta.v && vvp dipmeta_tb"
run mix_tb       "." bash -c "iverilog -g2012 -o mix_tb mix_tb.v cps1_mix.v && vvp mix_tb"
run loader_tb    "." bash -c "iverilog -g2012 -o loader_tb loader_tb.sv rom_loader_sd.sv && vvp loader_tb"
run serializer_tb "." bash -c "for o in 0 1 2 3; do iverilog -g2012 -DLATTICE -P tb.OFFSET=\$o -o ser\$o serializer_tb.sv serializer.sv && vvp ser\$o || exit 1; done"
run xml_check    "root 6" "$R/tools/xml_check.sh"
[ "$1" = "--full" ] && run sdload_tb "." "$R/tools/sdload_sim.sh"
[ $fail -eq 0 ] && echo "ALL PASS" || echo "SOME FAILED"
exit $fail
