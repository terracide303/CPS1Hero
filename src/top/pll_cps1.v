// SPDX-License-Identifier: GPL-3.0-or-later
// pll_cps1: system clocks of the CPS1 port on the Icepi Zero 45F, from the 50 MHz oscillator.
//   VCO = 50/5*8*8 = 640 MHz, feedback from CLKOP (80 MHz)
//   clk80 (CLKOP, /8): SDRAM controller + video engine + slots (jtcores "clk")
//   clk40 (CLKOS, /16): 68000 / Z80 / sound domain (jtcores "clk48"); synchronous with clk80
`ifndef CPS1_DQ_N
`define CPS1_DQ_N 0
`endif
`ifndef CPS1_DQ_F
`define CPS1_DQ_F 0
`endif
`ifdef CPS1_CLK72
`define PLL_CLKI 25
`define PLL_FB 36
`define PLL_DIVP 8
`define PLL_DIVS 16
`define PLL_FP "72"
`define PLL_FS "36"
`elsif CPS1_CLK96
`define PLL_CLKI 25
`define PLL_FB 48
`define PLL_DIVP 6
`define PLL_DIVS 12
`define PLL_FP "96"
`define PLL_FS "48"
`else
`define PLL_CLKI 5
`define PLL_FB 8
`define PLL_DIVP 8
`define PLL_DIVS 16
`define PLL_FP "80"
`define PLL_FS "40"
`endif
(* keep *)
// clkdq: copy of clk80 delayed by CPS1_DQ_N VCO cycles (1.5625 ns each at 640 MHz) + CPS1_DQ_F/8, used to sample the SDRAM read data
module pll_cps1(input clk50, output clk80, clk40, clkdq, output locked);
(* FREQUENCY_PIN_CLKI="50" *)
(* FREQUENCY_PIN_CLKOP=`PLL_FP *)
(* FREQUENCY_PIN_CLKOS=`PLL_FS *)
(* FREQUENCY_PIN_CLKOS2=`PLL_FP *)
(* ICP_CURRENT="12" *) (* LPF_RESISTOR="8" *) (* MFG_ENABLE_FILTEROPAMP="1" *) (* MFG_GMCREF_SEL="2" *)
EHXPLLL #(
    .PLLRST_ENA("DISABLED"), .INTFB_WAKE("DISABLED"), .STDBY_ENABLE("DISABLED"), .DPHASE_SOURCE("DISABLED"),
    .OUTDIVIDER_MUXA("DIVA"), .OUTDIVIDER_MUXB("DIVB"), .OUTDIVIDER_MUXC("DIVC"), .OUTDIVIDER_MUXD("DIVD"),
    .CLKI_DIV(`PLL_CLKI),
    .CLKOP_ENABLE("ENABLED"), .CLKOP_DIV(`PLL_DIVP),  .CLKOP_CPHASE(`PLL_DIVP/2), .CLKOP_FPHASE(0),
    .CLKOS_ENABLE("ENABLED"), .CLKOS_DIV(`PLL_DIVS), .CLKOS_CPHASE(`PLL_DIVS/2), .CLKOS_FPHASE(0),
    .CLKOS2_ENABLE("ENABLED"), .CLKOS2_DIV(`PLL_DIVP), .CLKOS2_CPHASE(`PLL_DIVP/2 + `CPS1_DQ_N), .CLKOS2_FPHASE(`CPS1_DQ_F),
    .FEEDBK_PATH("CLKOP"),
    .CLKFB_DIV(`PLL_FB)
) pll_i (
    .RST(1'b0), .STDBY(1'b0),
    .CLKI(clk50),
    .CLKOP(clk80), .CLKOS(clk40), .CLKOS2(clkdq),
    .CLKFB(clk80), .CLKINTFB(),
    .PHASESEL0(1'b0), .PHASESEL1(1'b0), .PHASEDIR(1'b1), .PHASESTEP(1'b1), .PHASELOADREG(1'b1),
    .PLLWAKESYNC(1'b0), .ENCLKOP(1'b0),
    .LOCK(locked)
);
endmodule
