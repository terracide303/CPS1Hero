#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Direct-mode SD loader testbench (iverilog). usage: tools/sdload_sim.sh [extra iverilog -D flags]
# iverilog cannot take paths with spaces (External II), so the sources are copied to /tmp/ext2tmp/sdload_src first.
set -e
export PATH=/opt/homebrew/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
R=$(cd "$(dirname "$0")/.." && pwd); W=/tmp/ext2tmp/sdload_src; mkdir -p $W "$R/build"
C="$R/src/ecp5/companion"
cp "$R/sim/sdload_tb.sv" "$R/sim/sdcard_model.v" "$R/sim/sector_dpram_sim.v" "$C/cps1_sdload.sv" "$C/cps1_sd_direct.sv" "$C/rom_loader_sd.sv" "$C/sd_card.v" "$C/sd_rw.v" "$C/sdcmd_ctrl.v" "$R/ref/jtcores/modules/jtframe/hdl/sdram/jtframe_dwnld.v" $W/
cd $W
iverilog -g2012 $IVPARGS -D SDIO_SPLIT -D ENABLE_ROM_LOADER -D SIMULATION "$@" -o sdload_tb sdload_tb.sv sdcard_model.v sector_dpram_sim.v cps1_sdload.sv cps1_sd_direct.sv rom_loader_sd.sv sd_card.v sd_rw.v sdcmd_ctrl.v jtframe_dwnld.v
vvp sdload_tb $VVPARGS > "$R/build/sdload_sim.log"
grep -v "^sd_card.v:" "$R/build/sdload_sim.log"
