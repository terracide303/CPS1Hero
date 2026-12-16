// cps1_lines.sv - line buffers + read side of the CPS1 video path (beta4).
// Four line banks (a line L of the game goes to bank L & 3) so that the HDMI side can read THREE source lines at once: the line above (prev),
// this line (own) and the line below (next). The HDMI frame therefore lags the game by two source lines (START_Y 520 in cps1_video) instead of one.
// Plain path: the own line is read as before (fill = every pixel twice, 4:3 = 597 px phase accumulator) and delayed by the kernel latency, so the
// picture does not move when the scanlines are switched on. CRT-Lite path: crt_lite_px (vendored from PCEHero) turns the 3 taps (3 bits per colour)
// into the output colour for the top (phase 0) or the bottom (phase 1) output row of the doubled source line.
// Memories: own 2048 x 18, prev / next copies 2048 x 9 (the kernel only takes 3 bits per colour), all written together by the game.
module cps1_lines #(parameter integer K = 6) (   // K = pixels the read address runs ahead of cx (1 BRAM + 5 kernel clocks)
	// write side (game clock)
	input         clk_core, ce_pix,
	input         HBlank, VBlank,
	input   [7:0] R, G, B,
	output reg    vstart_tgl = 0,        // toggles at the start of every game frame
	// read side (pixel clock)
	input         clk_pix,
	input   [9:0] cx, cy,                // HDMI counters (cx 0..863, cy 0..523)
	input         asp,                   // 1 = 4:3 pillarbox
	input         scan,                  // 1 = CRT-Lite scanlines
	output [23:0] rgb_game,              // picture colour, 0 outside the picture window (aligned with cx, cy)
	output [17:0] q_dbg
);
// ---------------- write side ----------------
reg [17:0] lown  [0:2047];
reg  [8:0] lprev [0:2047];
reg  [8:0] lnext [0:2047];
reg  [1:0] wbank = 0;
reg  [8:0] wx = 0;
reg        hb_d = 1, vb_d = 1;
wire [10:0] waddr = {wbank, wx};
wire [17:0] wdata = {R[7:2], G[7:2], B[7:2]};
wire [8:0]  wdat9 = {R[7:5], G[7:5], B[7:5]};
always @(posedge clk_core) begin
	if (ce_pix) begin
		hb_d <= HBlank; vb_d <= VBlank;
		if (!HBlank && !VBlank) begin
			lown[waddr]  <= wdata;
			lprev[waddr] <= wdat9;
			lnext[waddr] <= wdat9;
			wx <= wx + 1'd1;
		end
		if (HBlank && !hb_d) begin   // end of a line
			wx <= 0;
			wbank <= wbank + 1'd1;
		end
		if (HBlank) wx <= 0;
		if (!VBlank && vb_d) begin   // frame start (bank restarts at 0)
			vstart_tgl <= ~vstart_tgl;
			wbank <= 0;
			wx <= 0;
		end
	end
end

// ---------------- read side ----------------
// address position: K pixels ahead of cx (wrapping into the next line)
wire [9:0] cxk  = cx + 10'(K);
wire       wrap = (cxk >= 10'd864);
wire [9:0] ax   = wrap ? cxk - 10'd864 : cxk;
wire [9:0] ay   = wrap ? ((cy == 10'd523) ? 10'd0 : cy + 1'd1) : cy;
// Aspect: fill = every core pixel twice (384 -> 768). 4:3 = 384 core pixels spread over 597 output pixels (448 * 4/3) centred in the 768
// active pixels with a phase accumulator (597/384 = 1.555 output pixels per core pixel, nearest neighbour), black bars left and right.
localparam [9:0] XL = 10'd85, XW = 10'd597;
reg [8:0] aidx = 9'd0; reg [10:0] aacc2 = 11'd0; reg awin_d = 1'b1;
wire [10:0] aacc_n = aacc2 + 11'd384;
wire in_win = (ax >= XL) && (ax < XL + XW);
always @(posedge clk_pix) begin
	awin_d <= !asp || in_win;
	if (ax < XL) begin aidx <= 9'd0; aacc2 <= 11'd0; end
	else if (in_win) begin
		if (aacc_n >= {1'b0, XW}) begin aacc2 <= aacc_n - {1'b0, XW}; aidx <= aidx + 1'd1; end
		else aacc2 <= aacc_n;
	end
end
wire [8:0] raddr = asp ? aidx : ax[9:1];
wire [1:0] bk_own  = ay[2:1];
wire [1:0] bk_prev = ay[2:1] - 2'd1;
wire [1:0] bk_next = ay[2:1] + 2'd1;
reg [17:0] q_own; reg [8:0] q_prev, q_next;
always @(posedge clk_pix) begin
	q_own  <= lown [{bk_own,  raddr}];
	q_prev <= lprev[{bk_prev, raddr}];
	q_next <= lnext[{bk_next, raddr}];
end
assign q_dbg = q_own;
// first / last game line: no line above / below (black)
reg nop_d = 1'b0, non_d = 1'b0, ph_d = 1'b0;
always @(posedge clk_pix) begin
	nop_d <= (ay[9:1] == 9'd0);
	non_d <= (ay[9:1] == 9'd223);
	ph_d  <= ay[0];
end
wire [8:0] t_prev = nop_d ? 9'd0 : q_prev;
wire [8:0] t_own  = {q_own[17:15], q_own[11:9], q_own[5:3]};
wire [8:0] t_next = non_d ? 9'd0 : q_next;
wire [23:0] k_rgb;
crt_lite_px kernel (.clk(clk_pix), .ce(1'b1), .phase(ph_d), .prev(t_prev), .own(t_own), .next(t_next), .rgb(k_rgb));
// plain path and window flag, delayed by the kernel latency (5)
localparam integer KLAT = 5;
reg [17:0] q_dl [0:KLAT-1];
reg [KLAT-1:0] w_dl = 0;
reg [1:0] scan_s = 2'b00;
integer i;
always @(posedge clk_pix) begin
	scan_s <= {scan_s[0], scan};
	q_dl[0] <= q_own;
	for (i = 1; i < KLAT; i = i + 1) q_dl[i] <= q_dl[i-1];
	w_dl <= {w_dl[KLAT-2:0], awin_d};
end
wire [17:0] qp = q_dl[KLAT-1];
wire [23:0] plain = {qp[17:12], qp[17:16], qp[11:6], qp[11:10], qp[5:0], qp[5:4]};
wire act = cy < 10'd448 && cx < 10'd768;
assign rgb_game = (act && w_dl[KLAT-1]) ? (scan_s[1] ? k_rgb : plain) : 24'd0;
endmodule
