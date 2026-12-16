#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Stage B: synthesise the full CPS1 top (core + SDRAM + companion + HDMI) with yosys (slang) for the ECP5-45F.
# usage: [CLKDEF=.. MCLK=..] tools/build_b.sh [outdir]   (default build/b)
set -e
export PATH=/tmp/ext2tmp/oss/bin:$PATH TMPDIR=/tmp/ext2tmp DYLD_LIBRARY_PATH=/tmp/ext2tmp/oss/lib
R=$(cd "$(dirname "$0")/.." && pwd); REF=$R/ref; JC=$REF/jtcores; JF=$JC/modules/jtframe/hdl; H=$JC/cores/cps1/hdl
OUT=${1:-$R/build/b}; mkdir -p $OUT; cd $OUT
$R/tools/prep_ref.sh
$R/tools/mkxml.sh   # cps1.xml -> gzip -> cps1_xml.hex (git-ignored); XML_GZIP_LEN below must equal its byte count
cp $REF/patched/*.mem $REF/patched/pal_lut.hex $R/src/ecp5/companion/cps1_xml.hex .
DEFS="-D SYNTHESIS -D LATTICE -D ENABLE_ROM_LOADER -D YOSYS -D NO_FILTER -D XML_GZIP_LEN=741 -D SDIO_SPLIT -D SDRAM_SPLIT -D CPS1 -D JTFRAME_MEMGEN -D JTFRAME_CLK48 -D JTFRAME_PXLCLK=8 -D JTFRAME_COLORW=8 -D JTFRAME_WIDTH=384 -D JTFRAME_HEIGHT=224
 -D JTFRAME_BUTTONS=6 -D JTFRAME_DIAL -D JTFRAME_STEREO -D JTFRAME_HEADER=64 -D JTFRAME_IOCTL_RD=128 -D JTFRAME_DIPBASE=16 -D JTFRAME_NOMULTIWAY
 -D JTFRAME_BA0_AUTOPRECH=1 -D JTFRAME_BA0_LEN=64 -D JTFRAME_BA2_LEN=64 -D JTFRAME_BA3_LEN=64 -D ROMCACHE -D CPS_OBJ_LATCH=1
 -D JTFRAME_MCLK=${MCLK:-40000000} ${CLKDEF:--D CPS1_CLKCPU40} $EXTRADEFS -D JTFRAME_DEBUG_VPOS=4 -D JTFRAME_RATE=59.64 -D JTFRAME_SDRAM_LARGE=0"
FILES="$R/src/core/cps1_core.v $R/src/core/cps1_mix.v $R/src/core/cps1_dipmeta.v $R/src/core/jtcps1_header.v $R/src/core/cps1_tagram.v $REF/patched/jtframe_romrq_lcache.v $REF/patched/jtframe_sdram64.v $R/src/top/prim_stubs.v $R/src/top/pll_cps1.v $R/src/ecp5/pll_vid27.v $R/src/ecp5/jtag_dbg.v $R/src/ecp5/cps1_ecp5_top.sv $R/src/ecp5/cps1_video.sv $R/src/ecp5/cps1_lines.sv $R/src/ecp5/crt/crt_lite_px.v $R/src/ecp5/hdmi/*.sv $R/src/ecp5/companion/mcu_spi.v $R/src/ecp5/companion/sd_card.v $R/src/ecp5/companion/sector_dpram.v $R/src/top/dp16kd_stub.v $R/src/ecp5/companion/sd_rw.v $R/src/ecp5/companion/sdcmd_ctrl.v $R/src/ecp5/companion/osd_u8g2.v $R/src/ecp5/companion/rom_loader_sd.sv $R/src/ecp5/companion/cps1_sdload.sv $R/src/ecp5/companion/cps1_sd_direct.sv $R/src/ecp5/companion/sysctrl_cps1.v $R/src/ecp5/companion/hid_cps1.v
 $(ls $H/*.v | grep -v -E 'gfx_map.v|jtcps1_main.v|jtcps1_pal.v|jtcps1_game.v|jtcps1_sound.v|jtcps1_header' | tr '\n' ' ') $REF/patched/jtcps1_main.v $REF/patched/jtcps1_pal.v $REF/patched/jtcps1_game.v $REF/patched/jtcps1_sound.v
 $REF/patched/fx68k.sv $REF/patched/fx68kAlu.sv $REF/patched/uaddrPla.sv
 $(cat $R/tools/est/ip_files.txt | sed "s|/tmp/ext2tmp/cps1|$R|" | tr '\n' ' ')
 $(cat $R/tools/est/jtframe_files.txt | sed "s|/tmp/ext2tmp/cps1|$R|" | tr '\n' ' ')
 $(ls $JF/sdram/*.v $JF/sdram/*.sv | grep -v -E 'stats|jtframe_sdram.v|jtframe_sdram64.v|jtframe_ram2_|burst|jtframe_cache|romrq_lcache|jtframe_rom_[567]|jtframe_ram1_5' | tr '\n' ' ') $REF/jteeprom/hdl/jt9346.v $REF/jteeprom/hdl/jt9346_16b8b.v
 $JF/cpu/t80/T80s.v"
DEFS=$(echo $DEFS); FILES=$(echo $FILES)
yosys -l synth.log -p "plugin -i slang; read_slang --top cps1_ecp5_top $DEFS -I $R/src/core -I $H -I $JF/inc -I $REF/jt51/hdl -I $REF/jt6295/hdl --allow-use-before-declare $FILES; hierarchy -top cps1_ecp5_top; attrmap -remove ramstyle -remove ram_block; synth_ecp5 $SYNTH_OPTS -top cps1_ecp5_top -json cps1_b.json; tee -o stat.txt stat" > synth.out 2>&1 || { grep -E "error" -A3 synth.out | cut -c1-200 | head -40; exit 1; }
grep -E "TRELLIS_FF|LUT4|CCU2C|DP16KD|PFUMX|L6MUX21|MULT18X18D|TRELLIS_DPR16X4|EHXPLLL|ODDRX1F|TRELLIS_IO" stat.txt | tail -12
python3 -I $R/tools/fix_json_strings.py cps1_b.json cps1_b.fixed.json && mv cps1_b.fixed.json cps1_b.json
