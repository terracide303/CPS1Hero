// SPDX-License-Identifier: GPL-3.0-or-later
// run: for o in 0 1 2 3; do iverilog -g2012 -DLATTICE -P tb.OFFSET=$o -o t$o sim/serializer_tb.sv src/ecp5/hdmi/serializer.sv; vvp t$o; done  (phase of the pixel clock vs the x5 clock; module mon prints the load distance)
`timescale 1ps/1ps
module ODDRX1F(input D0, D1, SCLK, RST, output reg Q);
  reg d1r;
  always @(posedge SCLK) begin Q <= D0; d1r <= D1; end
  always @(negedge SCLK) Q <= d1r;
endmodule
module tb;
parameter OFFSET = 0;   // relative phase of the pixel clock in VCO periods (0..3)
reg vco = 0; always #926 vco = ~vco;   // 540 MHz
reg [4:0] c20 = 0; reg [1:0] c4 = 0;
always @(posedge vco) begin c20 <= (c20 == 19) ? 0 : c20 + 1; c4 <= c4 + 1; end
wire clk5 = c4[1];
wire clkp = (((c20 + (OFFSET*1)) % 20) >= 10) ? 1'b0 : 1'b1; // placeholder, replaced below
reg clkp_r = 0; reg [4:0] c20b = OFFSET;
always @(posedge vco) begin c20b <= (c20b == 19) ? 0 : c20b + 1; end
wire clk_x5 = clk5;
wire clk_p = (c20b < 10);
reg reset = 1;
reg [9:0] w0 = 0, w1 = 0, w2 = 0;
logic [9:0] ti [2:0];
always @(posedge clk_p) begin w0 <= w0 + 10'd7; w1 <= w1 + 10'd11; w2 <= w2 + 10'd13; end
assign ti[0] = w0; assign ti[1] = w1; assign ti[2] = w2;
wire [2:0] tmds; wire tclk; wire [31:0] dbg;
serializer #(.NUM_CHANNELS(3)) dut(.clk_pixel(clk_p), .clk_pixel_x5(clk_x5), .reset(reset), .tmds_internal(ti), .dbg(dbg), .tmds(tmds), .tmds_clock(tclk));
// deserialiser: sample all outputs at both edges of x5, 5 pairs per pixel word; align on the clock pattern 0000011111 (LSB first)
reg [9:0] sr0, srk; integer nb = 0; integer errs = 0, words = 0; reg [9:0] hist [0:3]; integer hp = 0; reg locked = 0; integer phase = 0;
reg [9:0] expq [0:7];
always @(posedge clk_x5 or negedge clk_x5) begin
  sr0 <= {tmds[0], sr0[9:1]}; srk <= {tclk, srk[9:1]};
end
// when the clock channel shows 0000011111 in the shift register (after the transition), the data word is complete
reg [9:0] sr0_d; reg [9:0] seen [0:255]; integer ns = 0;
always @(posedge clk_x5 or negedge clk_x5) begin
  if (srk == 10'b1111100000 && !locked) begin end
end
integer i; reg [9:0] cur;
always @(posedge clk_x5 or negedge clk_x5) begin
  // after each rising edge sample 10 bits are 5 cycles; check word when clock pattern complete
  if (srk == 10'b0000011111) begin cur = sr0; if (ns < 255) begin seen[ns] = cur; ns = ns + 1; end end
end
initial begin
  #50000 reset = 0;
  #3000000;
  // words from the data channel 0 must be an arithmetic sequence with step 7 (mod 1024), no repeats / skips
  for (i = 2; i < ns; i = i + 1) if (((seen[i] - seen[i-1]) & 10'h3ff) != 10'd7) errs = errs + 1;
  $display("OFFSET %0d: words captured %0d, step errors %0d, dbg=%h aligned=%b exp_bc=%0d first_bc=%0d slips=%0d", OFFSET, ns, errs, dbg, dbg[9], dbg[15:13], dbg[12:10], dbg[31:24]);
  $finish;
end
endmodule
module mon; time tp; integer n = 0;
always @(posedge tb.clk_p) tp = $time;
always @(posedge tb.clk_x5) if (tb.dut.aligned && tb.dut.bit_cnt == 3'd4 && n < 3 && $time > 1000000) begin $display("OFFSET %0d: load edge is %0d ps after the pixel edge (x5 period 7408 ps)", tb.OFFSET, $time - tp); n = n + 1; end
endmodule
