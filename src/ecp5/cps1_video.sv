// CPS1 video -> HDMI (video + audio), derived from the Neo Geo repo's neo_video.sv. Line doubler: 384x224 active,
// 512x262 core frame (8 MHz pixel clock, 15.625 kHz) -> 864x524 @ 27 MHz (31.25 kHz), active 768x448 (pixels and lines doubled).
// 27 MHz / 864 = exactly twice the core line rate when both come from the 50 MHz crystal, so there is no drift.
module cps1_video (
	input         clk_core, ce_pix, test,
	input  [15:0] ch_left, ch_right,
	input   [7:0] R, G, B,
	input         HBlank, VBlank,
	input         clk_pix, clk_x5, rst_n,
	input         aspect43,          // OSD: 1 = 4:3 pillarbox (597 of the 768 active pixels, black bars), 0 = fill (pixels doubled)
	input         clk48, rst48, osd_strobe, osd_start,
	input   [7:0] osd_data,
	output  [3:0] gpdi_dp,
	// diagnostics (JTAG probe)
	output reg [31:0] dbg_nz_last = 0,      // visible pixels with non-zero RGB written in the last complete frame
	output reg [23:0] dbg_rgb_or = 0,       // sticky OR of the visible core RGB
	output reg [17:0] dbg_q_or = 0,         // sticky OR of the line-buffer read data while showing the game
	output reg [15:0] dbg_vstarts = 0,      // frame starts seen by the HDMI side
	output reg [15:0] dbg_aw_pk_l = 0, dbg_aw_pk_r = 0,   // sticky peaks (absolute) of the 48 kHz hold registers
	output reg [31:0] dbg_aticks = 0, dbg_aw_nz = 0,       // 48 kHz sample ticks, non-zero held samples
	output [31:0] dbg_pkt,
	output [31:0] dbg_ser,                  // HDMI serializer phase diagnostics (hdmi/serializer.sv)
	output reg [15:0] dbg_txrel = 0,        // times the HDMI transmitter was released from its start-up reset
	output osd_vis,                         // OSD switched on by the firmware (clk48 domain)
	output [31:0] dbg_tim0, dbg_tim1, dbg_tim2   // HDMI timing check: {lines, pixels per line}, active pixels per frame, {vstart realignments, cy at the last one}
);
// ---------------- write side (clk_core) ----------------
reg [17:0] lbuf [0:1023];   // two banks of 512 pixels (6 bits per colour)
reg        wbank = 0;
reg  [8:0] wx = 0;
reg        hb_d = 1, vb_d = 1;
reg        vstart_tgl = 0;
reg [31:0] nz_cnt = 0;
always @(posedge clk_core) begin
	if (ce_pix) begin
		if (!HBlank && !VBlank && (|{R,G,B})) begin nz_cnt <= nz_cnt + 1'd1; dbg_rgb_or <= dbg_rgb_or | {R,G,B}; end
		if (!VBlank && vb_d) begin dbg_nz_last <= nz_cnt; nz_cnt <= 0; end
		hb_d <= HBlank; vb_d <= VBlank;
		if (!HBlank && !VBlank) begin
			lbuf[{wbank, wx}] <= {R[7:2], G[7:2], B[7:2]};
			wx <= wx + 1'd1;
		end
		if (HBlank && !hb_d) begin   // end of an active line
			wx <= 0;
			wbank <= ~wbank;
		end
		if (HBlank) wx <= 0;
		if (!VBlank && vb_d) begin  // frame start (bank restarts at 0)
			vstart_tgl <= ~vstart_tgl;
			wbank <= 0;
			wx <= 0;
		end
	end
end

// ---------------- read side (clk_pix) ----------------
reg [2:0] vs_sync = 0;
always @(posedge clk_pix) vs_sync <= {vs_sync[1:0], vstart_tgl};
wire vstart = vs_sync[2] ^ vs_sync[1];
always @(posedge clk_pix) if (vstart) dbg_vstarts <= dbg_vstarts + 1'd1;

// hdmi_neo counters: cx/cy = pixel being generated now. vstart restarts them so that
// source frame start == cy 526 (2 lines before active, line-buffer delay)
wire [9:0] cx, cy;
reg [1:0] test_s = 0; always @(posedge clk_pix) test_s <= {test_s[0], test};
// Start-up of the HDMI transmitter: held in reset until the video PLL has been locked for ~1 ms (27000 pixel clocks), released
// synchronously in the pixel domain. ser_reset (serializer only) is exactly this; the frame-restart pulses (vstart) no longer reset the serializer.
reg [1:0] lk_s = 2'b00; reg [15:0] tx_cnt = 16'd0; reg tx_ready = 1'b0;
always @(posedge clk_pix or negedge rst_n)
	if (!rst_n) begin lk_s <= 2'b00; tx_cnt <= 16'd0; tx_ready <= 1'b0; end
	else begin
		lk_s <= {lk_s[0], 1'b1};
		if (lk_s[1] && !tx_ready) begin tx_cnt <= tx_cnt + 1'd1; if (tx_cnt == 16'd30000) tx_ready <= 1'b1; end
	end
reg txr_d = 1'b0; always @(posedge clk_pix) begin txr_d <= tx_ready; if (tx_ready & ~txr_d) dbg_txrel <= dbg_txrel + 1'd1; end
wire ser_reset = ~tx_ready;
wire hreset = (vstart & ~test_s[1]) | ~rst_n | ~tx_ready;

// next pixel position (BRAM read has 1 cycle latency)
wire last_x = (cx == 10'd863);
wire [9:0] nx = last_x ? 10'd0 : cx + 1'd1;
wire [9:0] ny = last_x ? ((cy == 10'd523) ? 10'd0 : cy + 1'd1) : cy;
reg [17:0] q;
// Aspect: fill = every core pixel twice (384 -> 768). 4:3 = 384 core pixels spread over 597 output pixels (448 * 4/3) centred in the 768
// active pixels with a phase accumulator (597/384 = 1.555 output pixels per core pixel, nearest neighbour), black bars left and right.
localparam [9:0] XL = 10'd85, XW = 10'd597;
reg [1:0] asp_s = 2'b00; always @(posedge clk_pix) asp_s <= {asp_s[0], aspect43};
wire asp = asp_s[1];
reg [8:0] aidx = 9'd0; reg [10:0] aacc2 = 11'd0; reg awin_d = 1'b1;
wire [10:0] aacc_n = aacc2 + 11'd384;
wire in_win = (nx >= XL) && (nx < XL + XW);
always @(posedge clk_pix) begin
	awin_d <= !asp || in_win;
	if (nx < XL) begin aidx <= 9'd0; aacc2 <= 11'd0; end
	else if (in_win) begin
		if (aacc_n >= {1'b0, XW}) begin aacc2 <= aacc_n - {1'b0, XW}; aidx <= aidx + 1'd1; end
		else aacc2 <= aacc_n;
	end
end
wire [8:0] raddr = asp ? aidx : nx[9:1];
always @(posedge clk_pix) q <= lbuf[{ny[1], raddr}];
always @(posedge clk_pix) if (!test_s[1] && act) dbg_q_or <= dbg_q_or | q;
wire act = cy < 10'd448 && cx < 10'd768;
wire [2:0] bar = cx[9:0] / 10'd96;
wire [23:0] bars = {{8{bar[2]}}, {8{bar[1]}}, {8{bar[0]}}} ^ ((cy[5]) ? 24'h0 : 24'h0);
wire [23:0] rgb0 = test_s[1] ? (act ? bars : 24'd0) : (act && awin_d) ? {q[17:12], q[17:16], q[11:6], q[11:10], q[5:0], q[5:4]} : 24'd0;

// ---- audio: 48 kHz clock from clk_pix by phase accumulator ----
localparam [63:0] AINC64 = (64'd48000 << 32) / 64'd27000000;
localparam [31:0] AINC = AINC64[31:0];
reg [31:0] aacc = 0;
reg clk_audio = 0, aclk_tick = 0;
reg [15:0] l_s1, l_s2, l_s3, r_s1, r_s2, r_s3, l_ok = 0, r_ok = 0;
reg [15:0] aw [1:0];
always @(posedge clk_pix) begin
	aacc <= aacc + AINC;
	clk_audio <= aacc[31];
	aclk_tick <= (clk_audio != aacc[31]);
	l_s1 <= ch_left; l_s2 <= l_s1; l_s3 <= l_s2; r_s1 <= ch_right; r_s2 <= r_s1; r_s3 <= r_s2;
	// ch_left/right come from the 40 MHz core domain without synchronisation: a multi-bit value that changes exactly
	// when it is sampled is read torn (e.g. -1 -> 0 gives 0x7fff or 0x8000, heard as a click). A torn sample is
	// seen for one clk_pix only, so accept a value only when two consecutive samples agree.
	if (l_s2 == l_s3) l_ok <= l_s3;
	if (r_s2 == r_s3) r_ok <= r_s3;
	if (aclk_tick) begin aw[0] <= l_ok; aw[1] <= r_ok;
		dbg_aticks <= dbg_aticks + 1'd1;
		if ({l_ok, r_ok} != 32'd0) dbg_aw_nz <= dbg_aw_nz + 1'd1;
		if ((l_ok[15] ? -l_ok : l_ok) > dbg_aw_pk_l) dbg_aw_pk_l <= l_ok[15] ? -l_ok : l_ok;
		if ((r_ok[15] ? -r_ok : r_ok) > dbg_aw_pk_r) dbg_aw_pk_r <= r_ok[15] ? -r_ok : r_ok;
	end
end

// ---- OSD overlay (NanoMig osd_u8g2): 272x144 window centred in the 640x448 active area ----
localparam [9:0] OSD_LEFT = 10'd384 - 10'd136, OSD_TOP = 10'd152;
wire osd_win = cx >= OSD_LEFT && cx < OSD_LEFT + 10'd272 && cy >= OSD_TOP && cy < OSD_TOP + 10'd144;
reg osd_preq = 0, osd_freq = 0;
always @(posedge clk_pix) begin
	osd_preq <= osd_win;
	osd_freq <= (cx == OSD_LEFT) && (cy == OSD_TOP);
end
reg [1:0] hr_s = 2'b11;
always @(posedge clk_pix) hr_s <= {hr_s[0], hreset};
wire [5:0] osd_r, osd_g, osd_b;
osd_u8g2 osd (
	.clk(clk48), .reset(rst48),
	.data_in_strobe(osd_strobe), .data_in_start(osd_start), .data_in(osd_data),
	.r_in(rgb0[23:18]), .g_in(rgb0[15:10]), .b_in(rgb0[7:2]),
	.r_out(osd_r), .g_out(osd_g), .b_out(osd_b),
	.pixel_clk(clk_pix), .pixel_reset(hr_s[1]),
	.pixel_request(osd_preq), .frame_request(osd_freq), .osd_enabled(osd_vis));
wire [23:0] rgb = {osd_r, osd_r[5:4], osd_g, osd_g[5:4], osd_b, osd_b[5:4]};

wire [2:0] tmds;
wire       tmds_clk;
hdmi_cps1 #(.VIDEO_ID_CODE(201), .BIT_WIDTH(10), .BIT_HEIGHT(10), .START_X(0), .START_Y(522),
	.AUDIO_RATE(48000), .AUDIO_BIT_WIDTH(16), .DVI_OUTPUT(1'b0),
	.VENDOR_NAME({"CPS1", 8'd0}), .PRODUCT_DESCRIPTION({"ECP5 CPS1", 56'd0})) hdmi (
	.clk_pixel_x5(clk_x5), .clk_pixel(clk_pix), .clk_audio(clk_audio),
	.reset(hreset), .ser_reset(ser_reset), .dbg_ser(dbg_ser), .rgb(rgb), .audio_sample_word(aw),
	.tmds(tmds), .tmds_clock(tmds_clk), .cx(cx), .cy(cy),
	.frame_width(), .frame_height(), .screen_width(), .screen_height(), .dbg_pkt_cnt(dbg_pkt));
assign gpdi_dp = {tmds_clk, tmds[2], tmds[1], tmds[0]};

// ---- HDMI timing check (probe): pixels per line, lines per frame, active pixels per frame (expect 864, 524, 768*448 = 344064) ----
reg [9:0] cx_d = 0, cy_d = 0, px_line = 0, ln_frame = 0, cy_at_vs = 0; reg [31:0] de_cnt = 0, de_last = 0; reg [15:0] n_vmis = 0; reg [9:0] cx_at_vs = 0, cx_at_vs_p = 0, cy_at_vs_p = 0; reg vs_seen = 0;
always @(posedge clk_pix) begin
	cx_d <= cx; cy_d <= cy;
	if (cx == 10'd0 && cx_d != 10'd0) px_line <= cx_d + 1'd1;
	if (act) de_cnt <= de_cnt + 1'd1;
	if (cy == 10'd0 && cy_d != 10'd0) begin ln_frame <= cy_d + 1'd1; de_last <= de_cnt; de_cnt <= 32'd0; end
	if (vstart && !test_s[1]) begin          // the HDMI counters are restarted here; a different position than last time = the frame was not aligned
		cx_at_vs <= cx; cy_at_vs <= cy; vs_seen <= 1'b1;
		if (vs_seen && (cx != cx_at_vs || cy != cy_at_vs)) n_vmis <= n_vmis + 1'd1;
	end
end
assign dbg_tim0 = {6'd0, ln_frame, 6'd0, px_line};
assign dbg_tim1 = de_last;
assign dbg_tim2 = {n_vmis, 6'd0, cy_at_vs};
endmodule
