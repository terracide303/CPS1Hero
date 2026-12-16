#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# usage: syn_blk.sh top [defines...] -> yosys synth_ecp5 stat for one block of the CPS1 core (estimate only)
export PATH=/tmp/ext2tmp/oss/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
cd /tmp/ext2tmp/cps1/est
R=/tmp/ext2tmp/cps1/ref; JC=$R/jtcores; H=$JC/cores/cps1/hdl
TOP=$1; shift
DEFS=""; for d in "$@"; do DEFS="$DEFS -D$d"; done
FILES="$(ls $H/*.v | grep -v -E "gfx_map.v|jtcps1_game.v" | tr '\n' ' ') $R/patched/fx68k.sv $R/patched/fx68kAlu.sv $R/patched/uaddrPla.sv $(cat ip_files.txt jtframe_files.txt | tr '\n' ' ') $JC/modules/jtframe/hdl/cpu/t80/T80s.v"
yosys -q -l log_$TOP.txt -p "plugin -i slang; read_slang --top $TOP -D SYNTHESIS -D CPS1 -D JTFRAME_COLORW=8 -D JTFRAME_WIDTH=384 -D JTFRAME_HEIGHT=224 -D JTFRAME_BUTTONS=6 -D JTFRAME_DIAL -D JTFRAME_STEREO -D JTFRAME_MCLK=48000000 -D JTFRAME_DEBUG_VPOS=4 $DEFS -I $H -I $JC/modules/jtframe/hdl/inc -I $R/jt51/hdl -I $R/jt6295/hdl --allow-use-before-declare $FILES; hierarchy -top $TOP; synth_ecp5 -top $TOP; tee -o stat_$TOP.txt stat" > out_$TOP.txt 2>&1
grep -E "error" -A3 out_$TOP.txt | cut -c1-200 | head -40
grep -E "^ +[0-9]+ +(LUT4|TRELLIS_FF|DP16KD|TRELLIS_DPR16X4|MULT18X18D|CCU2C|L6MUX21|PFUMX)|Number of cells" stat_$TOP.txt 2>/dev/null | tail -12
