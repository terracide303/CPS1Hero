#!/bin/bash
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
# lcache: tag RAM in LUT RAM (cps1_tagram) so that TAG_RAM=1 can be used without the BRAM clk-to-q
l=open(R+'/jtcores/modules/jtframe/hdl/sdram/jtframe_romrq_lcache.v').read()
assert "jtframe_dual_ram #(\n            .DW( SDRAMW-CACHE_AW+1 )" in l
l=l.replace("jtframe_dual_ram #(\n            .DW( SDRAMW-CACHE_AW+1 )","cps1_tagram #(\n            .DW( SDRAMW-CACHE_AW+1 )")
open(P+'/jtframe_romrq_lcache.v','w').write(l)
PY
grep -c "CPS1_CLKCPU40" $P/jtcps1_main.v; cp $R/jtcores/cores/cps1/hdl/pal_lut.hex $P/
