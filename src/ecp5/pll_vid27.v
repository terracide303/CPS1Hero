// SPDX-License-Identifier: GPL-3.0-or-later
// Video PLL of the CPS1 port: VCO 540 MHz = 50/10*27*4. clkx5 = 135 MHz TMDS, clkpix = 27 MHz (864 x 524 @ 31.25 kHz).
// 27 MHz = 3.375 x 8 MHz core pixel clock; both derive exactly from the 50 MHz crystal, so the line rates never drift.
module pll_vid27 (input clkin, output clkx5, clkpix, output locked);
wire clkfb;
(* FREQUENCY_PIN_CLKI="50" *)
(* FREQUENCY_PIN_CLKOP="135" *)
(* FREQUENCY_PIN_CLKOS="27" *)
(* ICP_CURRENT="12" *) (* LPF_RESISTOR="8" *) (* MFG_ENABLE_FILTEROPAMP="1" *) (* MFG_GMCREF_SEL="2" *)
EHXPLLL #(
    .PLLRST_ENA("DISABLED"), .INTFB_WAKE("DISABLED"), .STDBY_ENABLE("DISABLED"), .DPHASE_SOURCE("DISABLED"),
    .OUTDIVIDER_MUXA("DIVA"), .OUTDIVIDER_MUXB("DIVB"), .OUTDIVIDER_MUXC("DIVC"), .OUTDIVIDER_MUXD("DIVD"),
    .CLKI_DIV(10),
    .CLKOP_ENABLE("ENABLED"), .CLKOP_DIV(4),  .CLKOP_CPHASE(2),  .CLKOP_FPHASE(0),
    .CLKOS_ENABLE("ENABLED"), .CLKOS_DIV(20), .CLKOS_CPHASE(10), .CLKOS_FPHASE(0),
    .FEEDBK_PATH("CLKOP"),
    .CLKFB_DIV(27)
) pll_i (
    .RST(1'b0), .STDBY(1'b0), .CLKI(clkin),
    .CLKOP(clkx5), .CLKOS(clkpix), .CLKFB(clkx5), .CLKINTFB(),
    .PHASESEL0(1'b0), .PHASESEL1(1'b0), .PHASEDIR(1'b1), .PHASESTEP(1'b1), .PHASELOADREG(1'b1),
    .PLLWAKESYNC(1'b0), .ENCLKOP(1'b0),
    .LOCK(locked)
);
endmodule
