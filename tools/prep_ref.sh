#!/bin/bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Build ref/patched/ from the pinned upstream clones in ref/ (nothing from upstream is committed).
# Patches are small and stored here as sed commands:
#  - fx68k.sv: non-blocking assignments in an initial block (slang rejects them)
#  - jtcps1_main.v: CPU clock-enable ratio for a 40 MHz clk48 domain (10 MHz CPU = 1/4) and MFREQ
set -e
R=$(cd "$(dirname "$0")/.." && pwd)/ref
P=$R/patched; mkdir -p $P
cp $R/fx68k/fx68k.sv $R/fx68k/fx68kAlu.sv $R/fx68k/uaddrPla.sv $R/fx68k/*.mem $P/
python3 - "$P" "$R" <<'PY'
import sys,re
P,R=sys.argv[1],sys.argv[2]
s=open(P+'/fx68k.sv').read()
s=s.replace("regs68L[i] <= '0;\n\t\t\tregs68H[i] <= '0;\n\t\t}","X") # no-op guard
lines=s.split('\n')
out=[];ininit=False
for l in lines:
    if re.match(r'\s*initial begin',l): ininit=True
    if ininit and 'regs68' in l and '<=' in l: l=l.replace('<=','=')
    if ininit and re.match(r'\s*end\s*$',l): ininit=False
    out.append(l)
open(P+'/fx68k.sv','w').write('\n'.join(out))
m=open(R+'/jtcores/cores/cps1/hdl/jtcps1_main.v').read()
m=m.replace("assign cen_num = turbo ? 4'd1 : 4'd5;\nassign cen_den = turbo ? 5'd4 : 5'd24;",
"`ifdef CPS1_CLKCPU36\n// 36 MHz clk48 domain: 10 MHz = 5/18, turbo 12 MHz = 6/18\nassign cen_num = turbo ? 4'd6 : 4'd5;\nassign cen_den = 5'd18;\n`elsif CPS1_CLKCPU40\n// 40 MHz clk48 domain: 10 MHz = 6/24, turbo 12 MHz = 6/20\nassign cen_num = 4'd6;\nassign cen_den = turbo ? 5'd20 : 5'd24;\n`else\nassign cen_num = turbo ? 4'd1 : 4'd5;\nassign cen_den = turbo ? 5'd4 : 5'd24;\n`endif")
m=m.replace("jtframe_68kdtack_cen #(.MFREQ(48000))","jtframe_68kdtack_cen #(.MFREQ(`ifdef CPS1_CLKCPU36 36000 `elsif CPS1_CLKCPU40 40000 `else 48000 `endif))")
open(P+'/jtcps1_main.v','w').write(m)
# jtcps1_pal: register the palette RAM output (block RAM clk-to-q is 5.8 ns in nextpnr and fed the brightness LUT: it was the clk_hi critical path)
pl=open(R+'/jtcores/cores/cps1/hdl/jtcps1_pal.v').read()
assert "assign raw_br   = pal_raw[15:12]; // r" in pl
pl=pl.replace("assign raw_br   = pal_raw[15:12]; // r\nassign raw_r    = pal_raw[11: 8]; // br\nassign raw_g    = pal_raw[ 7: 4]; // b\nassign raw_b    = pal_raw[ 3: 0]; // g","reg [15:0] pal_raw_r; always @(posedge clk) pal_raw_r <= pal_raw;   // CPS1 port: one extra register (lut_k scheduling has the slack)\nassign raw_br   = pal_raw_r[15:12]; // r\nassign raw_r    = pal_raw_r[11: 8]; // br\nassign raw_g    = pal_raw_r[ 7: 4]; // b\nassign raw_b    = pal_raw_r[ 3: 0]; // g")
open(P+'/jtcps1_pal.v','w').write(pl)
# jtframe_sdram64: explicit split tri-state (-D SDRAM_SPLIT): yosys-slang of oss-cad-suite turns the inout+z into a plain output
# (the data bus is then never read back); the pad is a TRELLIS_IO instantiated in the top
sd=open(R+'/jtcores/modules/jtframe/hdl/sdram/jtframe_sdram64.v').read()
sd=sd.replace("    inout       [15:0]  sdram_dq,       // SDRAM Data bus 16 Bits\n    `ifdef VERILATOR // sdram_dq is used as input-only in Verilator sims\n    output reg  [15:0]  sdram_din,      // Data to be stored in SDRAM\n    `endif",
"`ifdef SDRAM_SPLIT\n    input       [15:0]  sdram_dq,       // data read from the pad\n    output reg  [15:0]  sdram_din,      // data to write\n    output reg          sdram_dq_oe,    // drive the data bus\n`else\n    inout       [15:0]  sdram_dq,       // SDRAM Data bus 16 Bits\n    `ifdef VERILATOR // sdram_dq is used as input-only in Verilator sims\n    output reg  [15:0]  sdram_din,      // Data to be stored in SDRAM\n    `endif\n`endif")
assert "SDRAM_SPLIT" in sd
sd=sd.replace("`ifndef VERILATOR\nreg  [15:0] dq_pad;\nassign sdram_dq = dq_pad;\n`endif","`ifndef VERILATOR\n`ifndef SDRAM_SPLIT\nreg  [15:0] dq_pad;\nassign sdram_dq = dq_pad;\n`endif\n`endif")
a="`ifndef VERILATOR\n    dq_pad <= wr_cycle ? (prog_en ? prog_din : din) : 16'hzzzz;\n`else\n    sdram_din <= prog_en ? prog_din : din;\n`endif"
assert a in sd
sd=sd.replace(a,"`ifdef SDRAM_SPLIT\n    sdram_din <= prog_en ? prog_din : din;\n    sdram_dq_oe <= wr_cycle;\n`elsif VERILATOR\n    sdram_din <= prog_en ? prog_din : din;\n`else\n    dq_pad <= wr_cycle ? (prog_en ? prog_din : din) : 16'hzzzz;\n`endif")
open(P+'/jtframe_sdram64.v','w').write(sd)
# jtcps1_sound / jtcps1_game: debug taps for the sound path (Z80 writes to YM2151/OKI, latch reads, IRQ) routed out through extra ports
so=open(R+'/jtcores/cores/cps1/hdl/jtcps1_sound.v').read()
so=so.replace("    input         [ 7:0] debug_bus\n);","    input         [ 7:0] debug_bus,\n    output               dbg_fm_wr, dbg_fm_a0, dbg_oki_wr, dbg_latch_rd, dbg_int_n,\n    output        [ 7:0] dbg_z80_dout,\n    output               dbg_m1_n, dbg_z80_rst, dbg_rom_wait, output [15:0] dbg_z80_a, output [7:0] dbg_z80_din,\n    output               dbg_rd_n, dbg_mreq_n, output [7:0] dbg_fm_dout, dbg_oki_dout\n);",1)
assert "dbg_z80_dout" in so
so=so.replace("jtframe_z80_romwait u_cpu(","assign dbg_fm_wr = fm_cs & ~WRn;\nassign dbg_fm_a0 = A[0];\nassign dbg_oki_wr = ~oki_wrn;\nassign dbg_latch_rd = (latch0_cs | latch1_cs) & ~rd_n;\nassign dbg_int_n = int_n;\nassign dbg_z80_dout = dout;\nassign dbg_m1_n = m1_n;\nassign dbg_z80_rst = rst;\nassign dbg_rom_wait = rom_cs & ~rom_ok;\nassign dbg_z80_a = A;\nassign dbg_z80_din = din;\nassign dbg_rd_n = rd_n;\nassign dbg_mreq_n = mreq_n;\nassign dbg_fm_dout = fm_dout;\nassign dbg_oki_dout = oki_dout;\n\njtframe_z80_romwait u_cpu(",1)
open(P+'/jtcps1_sound.v','w').write(so)
ga=open(R+'/jtcores/cores/cps1/hdl/jtcps1_game.v').read()
a="    .pcm            ( pcm           ),\n    .debug_bus      ( debug_bus     )\n);"
assert a in ga
ga=ga.replace(a,"    .pcm            ( pcm           ),\n    .debug_bus      ( debug_bus     ),\n    .dbg_fm_wr(dbg_fm_wr), .dbg_fm_a0(dbg_fm_a0), .dbg_oki_wr(dbg_oki_wr), .dbg_latch_rd(dbg_latch_rd), .dbg_int_n(dbg_int_n), .dbg_z80_dout(dbg_z80_dout),\n    .dbg_m1_n(dbg_m1_n), .dbg_z80_rst(dbg_z80_rst), .dbg_rom_wait(dbg_rom_wait), .dbg_z80_a(dbg_z80_a), .dbg_z80_din(dbg_z80_din),\n    .dbg_rd_n(dbg_rd_n), .dbg_mreq_n(dbg_mreq_n), .dbg_fm_dout(dbg_fm_dout), .dbg_oki_dout(dbg_oki_dout)\n);",1)
ga=ga.replace("\nendmodule","\nassign dbg_lat0 = snd_latch0;\nassign dbg_lat1 = snd_latch1;\nendmodule")
open(P+'/jtcps1_game.v','w').write(ga)
# lcache: tag RAM in LUT RAM (cps1_tagram) so that TAG_RAM=1 can be used without the BRAM clk-to-q
l=open(R+'/jtcores/modules/jtframe/hdl/sdram/jtframe_romrq_lcache.v').read()
assert "jtframe_dual_ram #(\n            .DW( SDRAMW-CACHE_AW+1 )" in l
l=l.replace("jtframe_dual_ram #(\n            .DW( SDRAMW-CACHE_AW+1 )","cps1_tagram #(\n            .DW( SDRAMW-CACHE_AW+1 )")
open(P+'/jtframe_romrq_lcache.v','w').write(l)
PY
grep -c "CPS1_CLKCPU40" $P/jtcps1_main.v; cp $R/jtcores/cores/cps1/hdl/pal_lut.hex $P/
