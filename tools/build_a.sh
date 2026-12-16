#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Phase 2A: synthesise the CPS1 core + SDRAM controller top with yosys (slang) for the ECP5-45F.
# usage: tools/build_a.sh [outdir]   (default build/a)
set -e
export PATH=/tmp/ext2tmp/oss/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
R=$(cd "$(dirname "$0")/.." && pwd); REF=$R/ref; JC=$REF/jtcores; JF=$JC/modules/jtframe/hdl; H=$JC/cores/cps1/hdl
OUT=${1:-$R/build/a}; mkdir -p $OUT; cd $OUT
$R/tools/prep_ref.sh
cp $REF/patched/*.mem $REF/patched/pal_lut.hex .
DEFS="-D SYNTHESIS -D CPS1 -D JTFRAME_MEMGEN -D JTFRAME_CLK48 -D JTFRAME_PXLCLK=8 -D JTFRAME_COLORW=8 -D JTFRAME_WIDTH=384 -D JTFRAME_HEIGHT=224
 -D JTFRAME_BUTTONS=6 -D JTFRAME_DIAL -D JTFRAME_STEREO -D JTFRAME_HEADER=64 -D JTFRAME_IOCTL_RD=128 -D JTFRAME_DIPBASE=16 -D JTFRAME_NOMULTIWAY
 -D JTFRAME_BA0_AUTOPRECH=1 -D JTFRAME_BA0_LEN=64 -D JTFRAME_BA2_LEN=64 -D JTFRAME_BA3_LEN=64 -D ROMCACHE -D CPS_OBJ_LATCH=1
 -D JTFRAME_MCLK=${MCLK:-40000000} ${CLKDEF:--D CPS1_CLKCPU40} -D JTFRAME_DEBUG_VPOS=4 -D JTFRAME_RATE=59.64 -D JTFRAME_SDRAM_LARGE=0"
FILES="$R/src/core/cps1_core.v $R/src/core/jtcps1_header.v $R/src/core/cps1_tagram.v $REF/patched/jtframe_romrq_lcache.v $R/src/top/prim_stubs.v $R/src/top/pll_cps1.v $R/src/top/cps1_fmax_top.v
 $(ls $H/*.v | grep -v -E 'gfx_map.v|jtcps1_main.v|jtcps1_pal.v|jtcps1_header' | tr '\n' ' ') $REF/patched/jtcps1_main.v $REF/patched/jtcps1_pal.v
 $REF/patched/fx68k.sv $REF/patched/fx68kAlu.sv $REF/patched/uaddrPla.sv
 $(cat $R/tools/est/ip_files.txt | sed "s|/tmp/ext2tmp/cps1|$R|" | tr '\n' ' ')
 $(cat $R/tools/est/jtframe_files.txt | sed "s|/tmp/ext2tmp/cps1|$R|" | tr '\n' ' ')
 $(ls $JF/sdram/*.v $JF/sdram/*.sv | grep -v -E 'stats|jtframe_sdram.v|jtframe_ram2_|burst|jtframe_cache|romrq_lcache|jtframe_rom_[567]|jtframe_ram1_5' | tr '\n' ' ') $REF/jteeprom/hdl/jt9346.v $REF/jteeprom/hdl/jt9346_16b8b.v
 $JF/cpu/t80/T80s.v"
DEFS=$(echo $DEFS); FILES=$(echo $FILES)
yosys -l synth.log -p "plugin -i slang; read_slang --top cps1_fmax_top $DEFS -I $R/src/core -I $H -I $JF/inc -I $REF/jt51/hdl -I $REF/jt6295/hdl --allow-use-before-declare $FILES; hierarchy -top cps1_fmax_top; attrmap -remove ramstyle -remove ram_block; synth_ecp5 $SYNTH_OPTS -top cps1_fmax_top -json cps1_a.json; tee -o stat.txt stat" > synth.out 2>&1 || { grep -E "error" -A3 synth.out | cut -c1-200 | head -40; exit 1; }
grep -E "TRELLIS_FF|LUT4|CCU2C|DP16KD|PFUMX|L6MUX21|MULT18X18D|TRELLIS_DPR16X4|EHXPLLL|ODDRX1F|TRELLIS_IO" stat.txt | tail -12
