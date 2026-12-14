// SPDX-License-Identifier: GPL-3.0-or-later
// pll_cps1: system clocks of the CPS1 port on the Icepi Zero 45F, from the 50 MHz oscillator.
//   VCO = 50/5*8*8 = 640 MHz, feedback from CLKOP (80 MHz)
//   clk80 (CLKOP, /8): SDRAM controller + video engine + slots (jtcores "clk")
//   clk40 (CLKOS, /16): 68000 / Z80 / sound domain (jtcores "clk48"); synchronous with clk80
(* keep *)
module pll_cps1(input clk50, output clk80, clk40, output locked);
(* FREQUENCY_PIN_CLKI="50" *)
(* FREQUENCY_PIN_CLKOP="80" *)
(* FREQUENCY_PIN_CLKOS="40" *)
(* ICP_CURRENT="12" *) (* LPF_RESISTOR="8" *) (* MFG_ENABLE_FILTEROPAMP="1" *) (* MFG_GMCREF_SEL="2" *)
EHXPLLL #(
    .PLLRST_ENA("DISABLED"), .INTFB_WAKE("DISABLED"), .STDBY_ENABLE("DISABLED"), .DPHASE_SOURCE("DISABLED"),
    .OUTDIVIDER_MUXA("DIVA"), .OUTDIVIDER_MUXB("DIVB"), .OUTDIVIDER_MUXC("DIVC"), .OUTDIVIDER_MUXD("DIVD"),
    .CLKI_DIV(5),
    .CLKOP_ENABLE("ENABLED"), .CLKOP_DIV(8),  .CLKOP_CPHASE(4), .CLKOP_FPHASE(0),
    .CLKOS_ENABLE("ENABLED"), .CLKOS_DIV(16), .CLKOS_CPHASE(8), .CLKOS_FPHASE(0),
    .FEEDBK_PATH("CLKOP"),
    .CLKFB_DIV(8)
) pll_i (
    .RST(1'b0), .STDBY(1'b0),
    .CLKI(clk50),
    .CLKOP(clk80), .CLKOS(clk40),
    .CLKFB(clk80), .CLKINTFB(),
    .PHASESEL0(1'b0), .PHASESEL1(1'b0), .PHASEDIR(1'b1), .PHASESTEP(1'b1), .PHASELOADREG(1'b1),
    .PLLWAKESYNC(1'b0), .ENCLKOP(1'b0),
    .LOCK(locked)
);
endmodule
