// SPDX-License-Identifier: GPL-3.0-or-later
`timescale 1ps/1ps
// iverilog test of cps1_lines: four line banks, three taps, plain path alignment against the CRT-Lite kernel latency.
// Source pixel (line L, x): R = {(L+1)[2:0], (L+1)[5:3], 2'b0}, G = {(L+1)[7:6], x[8:6], 2'b0 ...}, B = {x[5:0], 2'b0}. Expect at HDMI (cx,cy): own line = cy>>1.
module tb;
reg clk_core = 0, clk_pix = 0;
always #6250 clk_core = ~clk_core;       // 80 MHz
always #18518 clk_pix = ~clk_pix;        // 27 MHz
integer cc = 0; reg ce_pix = 0;
always @(posedge clk_core) begin cc <= (cc == 9) ? 0 : cc + 1; ce_pix <= (cc == 9); end
// game timing: 512 pixels x 262 lines
integer p = 0, l = 0;
reg HBlank = 1, VBlank = 1;
reg [7:0] R = 0, G = 0, B = 0;
wire [7:0] lv = l + 1;
always @(posedge clk_core) if (ce_pix) begin
	p <= (p == 511) ? 0 : p + 1;
	if (p == 511) l <= (l == 261) ? 0 : l + 1;
end
// simpler explicit: recompute blanking from the counters
always @(posedge clk_core) if (ce_pix) begin
	HBlank <= (p >= 383) && (p != 511);
	if (p == 449) VBlank <= (l >= 223 && l != 261);   // changes inside the line blanking
	R <= {lv[2:0], lv[5:3], 2'b0};
	G <= {lv[7:6], p[8:6], 3'b0};
	B <= {p[5:0], 2'b0};
end
wire vstart_tgl;
reg asp = 0, scan = 0;
wire [23:0] rgb_game; wire [17:0] q_dbg;
// HDMI counter model (START_Y 520), restarted by the game's frame start
reg [9:0] cx = 0, cy = 520;
reg [2:0] vs = 0; always @(posedge clk_pix) vs <= {vs[1:0], vstart_tgl};
wire vstart = vs[2] ^ vs[1];
always @(posedge clk_pix) begin
	if (vstart) begin cx <= 0; cy <= 520; end
	else begin cx <= (cx == 863) ? 0 : cx + 1; if (cx == 863) cy <= (cy == 523) ? 0 : cy + 1; end
end
cps1_lines dut(.clk_core(clk_core), .ce_pix(ce_pix), .HBlank(HBlank), .VBlank(VBlank), .R(R), .G(G), .B(B), .vstart_tgl(vstart_tgl),
	.clk_pix(clk_pix), .cx(cx), .cy(cy), .asp(asp), .scan(scan), .rgb_game(rgb_game), .q_dbg(q_dbg));
// kernel taps delayed by 5 to line up with rgb_game
reg [8:0] tp [0:4], to_ [0:4], tn [0:4]; integer i;
always @(posedge clk_pix) begin tp[0] <= dut.t_prev; to_[0] <= dut.t_own; tn[0] <= dut.t_next;
	for (i = 1; i < 5; i = i + 1) begin tp[i] <= tp[i-1]; to_[i] <= to_[i-1]; tn[i] <= tn[i-1]; end end
integer errs = 0, checked = 0, frames = 0, tapok = 0, tapbad = 0;
integer xoff = -999, xbad = 0;
integer D;
always @(posedge clk_pix) if (vstart) frames <= frames + 1;
// decode plain-mode own pixel: R6 = {lv[2:0], lv[5:3]}, G6 = {lv[7:6], x[8:6], 1'b0}, B6 = x[5:0]
reg [5:0] r6, g6, b6; reg [7:0] lvd; integer xd;
always @(posedge clk_pix) if (frames >= 3 && cy < 448 && cx >= 2 && cx < 768 && !scan && (!asp || (cx >= 87 && cx < 682))) begin   // the first source pixel of a line carries the previous line in this generator (its R lags one ce)
	r6 = rgb_game[23:18]; g6 = rgb_game[15:10]; b6 = rgb_game[7:2];
	lvd = {g6[5:4], r6[2:0], r6[5:3]};
	xd = {g6[3:1], b6};
	D = cy >> 1; checked = checked + 1;
	if (lvd !== D + 1) begin errs = errs + 1; if (errs < 8) $display("LINE ERR cx=%0d cy=%0d got lv=%0d want %0d", cx, cy, lvd, D + 1); end
	if (!asp) begin
		if (xoff == -999) xoff = 2 * xd - cx;
		else if (2 * xd - cx != xoff && 2 * xd - cx != xoff + 1 && 2*xd - cx != xoff - 1) begin xbad = xbad + 1; if (xbad < 8) $display("X ERR cx=%0d xd=%0d off=%0d", cx, xd, 2*xd-cx); end
	end
end
// taps with scanlines on: prev / own / next of the output pixel (3 bits per colour: lv mod 8 in R[8:6])
reg [2:0] lp, lo, ln;
always @(posedge clk_pix) if (frames >= 3 && cy < 448 && cx >= 2 && cx < 768 && scan && dut.w_dl[4]) begin
	lp = tp[4][8:6]; lo = to_[4][8:6]; ln = tn[4][8:6]; D = cy >> 1;
	if (lo == ((D + 1) & 7) && (D == 0 || lp == (D & 7)) && (D == 223 || ln == ((D + 2) & 7)) && (D != 0 || lp == 0) && (D != 223 || ln == 0)) tapok = tapok + 1;
	else begin tapbad = tapbad + 1; if (tapbad < 8) $display("TAP ERR cx=%0d cy=%0d prev=%0d own=%0d next=%0d D=%0d", cx, cy, lp, lo, ln, D); end
end
initial begin
	// 8 frames plain fill (frame time 16.77 ms)
	#(16780000000 * 1); #1;
	#(16780000000 * 4);
	$display("plain fill: checked %0d errs %0d xbad %0d xoff %0d", checked, errs, xbad, xoff);
	asp = 1; errs = 0; checked = 0;
	#(16780000000 * 2);
	$display("plain 4:3: checked %0d errs %0d", checked, errs);
	asp = 0; scan = 1;
	#(16780000000 * 3);
	$display("scanlines: tap ok %0d bad %0d, frames %0d", tapok, tapbad, frames);
	$finish;
end
endmodule
