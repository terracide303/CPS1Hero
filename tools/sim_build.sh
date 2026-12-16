#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build the Verilator simulation of cps1_core (72/36 MHz variant) + C++ harness. usage: tools/sim_build.sh [outdir]
set -e
export PATH=/tmp/ext2tmp/oss/bin:/Volumes/External\ II/tools/oss-cad-suite/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
R=$(cd "$(dirname "$0")/.." && pwd); REF=$R/ref; JC=$REF/jtcores; JF=$JC/modules/jtframe/hdl; H=$JC/cores/cps1/hdl
OUT=${1:-$R/build/sim}; mkdir -p $OUT; cd $OUT
$R/tools/prep_ref.sh
cp $REF/patched/*.mem $REF/patched/pal_lut.hex .
DEFS="-DCPS1 -DJTFRAME_MEMGEN -DJTFRAME_CLK48 -DJTFRAME_PXLCLK=8 -DJTFRAME_COLORW=8 -DJTFRAME_WIDTH=384 -DJTFRAME_HEIGHT=224
 -DJTFRAME_BUTTONS=6 -DJTFRAME_DIAL -DJTFRAME_STEREO -DJTFRAME_HEADER=64 -DJTFRAME_IOCTL_RD=128 -DJTFRAME_DIPBASE=16 -DJTFRAME_NOMULTIWAY
 -DJTFRAME_BA0_AUTOPRECH=1 -DJTFRAME_BA0_LEN=64 -DJTFRAME_BA2_LEN=64 -DJTFRAME_BA3_LEN=64 -DROMCACHE -DCPS_OBJ_LATCH=1
 ${CLKDEFS:--DJTFRAME_MCLK=36000000 -DCPS1_CLK72 -DCPS1_CLKCPU36} $EXTRADEFS -DJTFRAME_DEBUG_VPOS=4 -DJTFRAME_RATE=59.64 -DJTFRAME_SDRAM_LARGE=0 -DVERILATOR"
FILES="$R/src/core/cps1_core.v $R/src/core/jtcps1_header.v $R/src/core/cps1_tagram.v $REF/patched/jtframe_romrq_lcache.v
 $(ls $H/*.v | grep -v -E 'gfx_map.v|jtcps1_main.v|jtcps1_pal.v|jtcps1_game.v|jtcps1_sound.v|jtcps1_header' | tr '\n' ' ') $REF/patched/jtcps1_main.v $REF/patched/jtcps1_pal.v $REF/patched/jtcps1_game.v $REF/patched/jtcps1_sound.v
 $REF/patched/fx68k.sv $REF/patched/fx68kAlu.sv $REF/patched/uaddrPla.sv
 $(cat $R/tools/est/ip_files.txt | sed "s|/tmp/ext2tmp/cps1|$R|" | tr '\n' ' ')
 $(cat $R/tools/est/jtframe_files.txt | sed "s|/tmp/ext2tmp/cps1|$R|" | tr '\n' ' ')
 $(ls $JF/sdram/*.v $JF/sdram/*.sv | grep -v -E 'stats|jtframe_sdram.v|jtframe_ram2_|burst|jtframe_cache|romrq_lcache|jtframe_rom_[567]|jtframe_ram1_5' | tr '\n' ' ') $REF/jteeprom/hdl/jt9346.v $REF/jteeprom/hdl/jt9346_16b8b.v
 $JF/cpu/t80/T80s.v"
FILES=$(echo $FILES); DEFS=$(echo $DEFS)
VERILATOR_ROOT=/tmp/ext2tmp/ocs/share/verilator /tmp/ext2tmp/ocs/bin/verilator_bin --cc --exe -O1 --top-module cps1_core --x-assign fast --x-initial fast --no-assert -Wno-fatal -Wno-lint -Wno-style -Wno-WIDTH -Wno-CASEINCOMPLETE -Wno-BLKANDNBLK -Wno-MULTIDRIVEN -Wno-UNOPTFLAT \
  --no-timing --Mdir obj $DEFS -I$R/src/core -I$H -I$JF/inc -I$REF/jt51/hdl -I$REF/jt6295/hdl $FILES \
  $R/sim/cps1_sim.cpp $JC/modules/jtframe/verilator/sdram.cpp -CFLAGS "-I$JC/modules/jtframe/verilator -O1 -std=c++17 $SIMCFLAGS" -o cps1_sim > verilate.log 2>&1 || { grep -E '%Error' -A3 verilate.log | head -30 | cut -c1-200; exit 1; }
make -C obj -f Vcps1_core.mk -j 4 VERILATOR_ROOT=/tmp/ext2tmp/ocs/share/verilator CURDIR=/tmp/ext2tmp/cps1/build/sim/obj > make.log 2>&1 || { grep -E 'error|Error' -A3 make.log | head -30 | cut -c1-200; exit 1; }
cp obj/cps1_sim .
ls -la cps1_sim
