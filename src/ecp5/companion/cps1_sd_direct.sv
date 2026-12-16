// SPDX-License-Identifier: GPL-3.0-or-later
// cps1_sd_direct.sv - the FPGA reads the .cps1 container from the SD card itself ("direct mode", as PCEHero / Minimig / Atari cores).
// See docs/dev/DIRECTLOAD.md.
//
// The RP2350 mounts the file as DRIVE 0 (cps1.xml <fileselector index="0">): SDC cmd 4 (inserted, size) and, when the file is one
// contiguous run of sectors, SDC cmd 6 (start sector). This module then asks sd_card.v for sector 0..N-1 of drive 0 (rstart[0] /
// rsector, file relative). sd_card.v adds the start sector (direct mode, no RP2350 involved) or, without cmd 6, interrupts the RP2350
// which translates the sector number through its FAT link table (existing firmware, slower, still much faster than the 64-byte FIFO).
// The sector bytes (outen/outaddr/outbyte) are written into one of two 512-byte RAMs (ping-pong), so the SD card reads sector n+1 while
// the loader drains sector n. The byte stream is presented to rom_loader_sd as the same data_avail/data/data_strobe interface as the
// old image FIFO.
module cps1_sd_direct (
	input         clk,                 // clk_lo (40 MHz), same domain as sd_card.v
	input         rstn,
	// sd_card.v
	input         mounted,             // image_mounted[0], one clk pulse (cmd 4 done); image_size is valid
	input  [31:0] img_size,
	input         direct_en,           // sd_card: direct_start[0] != 0 (cmd 6 received)
	output reg    rstart,              // -> rstart[0]
	output reg [31:0] rsector,
	input         rdone,
	input         outen,
	input  [8:0]  outaddr,
	input  [7:0]  outbyte,
	// rom_loader_sd.sv
	output reg    sel_strobe,
	output reg [31:0] sel_size,
	input         accepted,
	output reg    abort,
	output        data_avail,
	output [7:0]  data,
	input         data_strobe,
	output reg    active,              // this module owns the loader (mux select)
	// probe
	output reg [31:0] p_bytes,         // bytes handed to the loader
	output reg [15:0] p_sectors,       // sectors finished by the SD card
	output reg [15:0] p_nsec,          // sectors this file needs
	output reg [15:0] p_ms,            // load time in ms (running while loading, frozen when done)
	output [7:0]  p_flags              // [0] mount seen [1] cmd6 seen [2] loading [3] done [4] rstart [5] size rejected [6] cmd6 late/missing at first request [7] restarted
);
reg f_mount, f_cmd6, f_run, f_done, f_rej, f_late, f_rst;
assign p_flags = {f_rst, f_late, f_rej, rstart, f_done, f_run, f_cmd6, f_mount};
typedef enum logic [2:0] {S_IDLE, S_SETTLE, S_SEL, S_RUN, S_DONE} st_t;
st_t st;
reg [15:0] settle;
reg [31:0] size_r, nsec;
reg [31:0] sec_req;                  // next sector to request
reg        wr_b, rd_b;               // buffer being written by the SD side / read by the loader
reg [1:0]  full;
reg        tgt;                      // buffer of the running request
reg [8:0]  rd_addr;
reg [2:0]  hold;                     // RAM read latency guard after each pop
reg [31:0] out_cnt;
reg [15:0] us_div;                   // clk -> ms
reg        first_req_done;

wire [7:0] q0, q1;
// two 512-byte sector RAMs (SCUBA DP16KD netlist as in sd_card.v), port A written by the SD reader, port B read by the loader
sector_dpram buf0(.clka(clk), .reseta(1'b0), .cea(1'b1), .ada(outaddr), .wrea(outen && !tgt), .dina(outbyte), .ocea(1'b1), .douta(),
                  .clkb(clk), .resetb(1'b0), .ceb(1'b1), .adb(rd_addr), .wreb(1'b0), .dinb(8'h00), .oceb(1'b1), .doutb(q0));
sector_dpram buf1(.clka(clk), .reseta(1'b0), .cea(1'b1), .ada(outaddr), .wrea(outen &&  tgt), .dina(outbyte), .ocea(1'b1), .douta(),
                  .clkb(clk), .resetb(1'b0), .ceb(1'b1), .adb(rd_addr), .wreb(1'b0), .dinb(8'h00), .oceb(1'b1), .doutb(q1));
assign data       = rd_b ? q1 : q0;
assign data_avail = (st == S_RUN) && full[rd_b] && (hold == 0) && (out_cnt < size_r);

always @(posedge clk or negedge rstn) begin
	if (!rstn) begin
		st <= S_IDLE; rstart <= 0; rsector <= 0; sel_strobe <= 0; sel_size <= 0; abort <= 0; active <= 0;
		full <= 0; wr_b <= 0; rd_b <= 0; tgt <= 0; rd_addr <= 0; hold <= 0; out_cnt <= 0; sec_req <= 0; settle <= 0;
		size_r <= 0; nsec <= 0; p_bytes <= 0; p_sectors <= 0; p_nsec <= 0; p_ms <= 0; us_div <= 0; first_req_done <= 0;
		{f_mount, f_cmd6, f_run, f_done, f_rej, f_late, f_rst} <= 0;
	end else begin
		sel_strobe <= 0; abort <= 0;
		if (hold != 0) hold <= hold - 1'd1;
		if (st == S_SETTLE || st == S_RUN) begin
			if (us_div == 16'd39999) begin us_div <= 0; if (st == S_RUN && p_ms != 16'hffff) p_ms <= p_ms + 1'd1; end
			else us_div <= us_div + 1'd1;
		end
		if (direct_en && !(st == S_SETTLE && settle < 16'd8)) f_cmd6 <= 1'b1;   // direct_start[0] is cleared by cmd 4 a cycle or two after the mount pulse

		// a (new) file was mounted as drive 0, or ejected (size 0)
		if (mounted) begin
			if (st != S_IDLE || active) begin abort <= 1'b1; f_rst <= 1'b1; end
			rstart <= 0; full <= 0; wr_b <= 0; rd_b <= 0; rd_addr <= 0; hold <= 0; out_cnt <= 0; sec_req <= 0;
			p_bytes <= 0; p_sectors <= 0; p_ms <= 0; us_div <= 0; first_req_done <= 0;
			f_mount <= 1'b1; f_cmd6 <= 1'b0; f_run <= 1'b0; f_done <= 1'b0; f_late <= 1'b0;
			if (img_size > 32'd4096 && img_size <= 32'h1F00000) begin
				size_r <= img_size; nsec <= (img_size + 32'd511) >> 9; p_nsec <= ((img_size + 32'd511) >> 9);
				settle <= 16'd0; st <= S_SETTLE; active <= 1'b1; f_rej <= 1'b0;
			end else begin
				st <= S_IDLE; active <= 1'b0; f_rej <= (img_size != 0);
			end
		end else case (st)
		// give the RP2350 time to send cmd 6 right after cmd 4 (about 0.8 ms; a late cmd 6 only makes the first sector slow)
		S_SETTLE: begin
			settle <= settle + 1'd1;
			if (&settle) begin st <= S_SEL; sel_strobe <= 1'b1; sel_size <= size_r; end
		end
		// offer the file to the loader until it accepts (it is busy while the previous game is still being released)
		S_SEL: begin
			settle <= settle + 1'd1;
			if (accepted) begin st <= S_RUN; f_run <= 1'b1; us_div <= 0; p_ms <= 0; end
			else if (&settle[7:0]) begin sel_strobe <= 1'b1; sel_size <= size_r; end
		end
		S_RUN: begin
			// SD side: one sector in flight, into a free buffer
			if (!rstart) begin
				if (sec_req < nsec && !full[wr_b]) begin
					rstart <= 1'b1; rsector <= sec_req; tgt <= wr_b;
					if (!first_req_done) begin first_req_done <= 1'b1; f_late <= !direct_en; end
				end
			end else if (rdone) begin
				rstart <= 1'b0; full[tgt] <= 1'b1; wr_b <= ~wr_b; sec_req <= sec_req + 1'd1; p_sectors <= p_sectors + 1'd1;
			end
			// loader side
			if (data_strobe) begin
				out_cnt <= out_cnt + 1'd1; p_bytes <= p_bytes + 1'd1; hold <= 3'd4;
				if (rd_addr == 9'd511) begin rd_addr <= 0; full[rd_b] <= 1'b0; rd_b <= ~rd_b; end
				else rd_addr <= rd_addr + 1'd1;
				if (out_cnt + 1'd1 == size_r) begin st <= S_DONE; active <= 1'b0; f_done <= 1'b1; f_run <= 1'b0; end
			end
		end
		S_DONE: begin end
		default: ;
		endcase
	end
end
endmodule
