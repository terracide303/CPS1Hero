// SPDX-License-Identifier: GPL-3.0-or-later
// Testbench of the CPS1 direct-mode SD loader (src/ecp5/companion/cps1_sdload.sv = sd_card + cps1_sd_direct + rom_loader_sd) with
//   * sim/sdcard_model.v   : 4-bit SDHC card (sd_card.v / sd_rw.v run their real init and CMD17 sequences against it)
//   * a firmware model     : sends SDC cmd 4 (inserted) and cmd 6 (direct start), or translates sectors on the IRQ (no cmd 6), or
//                            pushes the file through the old 64-byte image FIFO (cmd 8) like the RP2350 does
//   * the real jtframe_dwnld with an SDRAM write model (random ack latency): every byte of the container must arrive in the
//     SDRAM model byte-exact, the 24 trailer bytes in the meta output.
// run: tools/sdload_sim.sh
`timescale 1ps/1ps
module tb;
parameter SDDIV = 1;
reg clk_hi = 0, clk_lo = 0;
always #6250 clk_hi = ~clk_hi;        // 80 MHz
always #12500 clk_lo = ~clk_lo;       // 40 MHz, rising edges coincide with clk_hi edges
reg rstn = 0, resetn_loader = 0;

// ---------------- DUT ----------------
wire sd_clk, sdcmd_o, sdcmd_oe, sdcmd_i; wire [3:0] sddat_o, sddat_i; wire sddat_oe;
reg mcu_strobe = 0, mcu_start = 0; reg [7:0] mcu_din = 0; wire [7:0] mcu_dout; wire irq; reg iack = 0;
wire dwnld_we;
wire loading, loaded, meta_ok, ioctl_downl, ioctl_wr, use_direct, sel_s, acc, dav, dst; wire [191:0] meta; wire [7:0] ioctl_index, ioctl_dout; wire [26:0] ioctl_addr;
wire [31:0] szlo; wire [3:0] dcs; wire [1:0] dct; wire [15:0] dseen; wire [7:0] dsub; wire dd0;
wire [31:0] p_bytes; wire [15:0] p_sectors, p_nsec, p_ms, p_irq; wire [7:0] p_flags;
cps1_sdload #(.SIMULATE(1), .SD_CLK_DIV(SDDIV)) dut(.clk_lo(clk_lo), .clk_hi(clk_hi), .rstn(rstn), .resetn_loader(resetn_loader),
	.sd_clk(sd_clk), .sdcmd_o(sdcmd_o), .sdcmd_oe(sdcmd_oe), .sdcmd_i(sdcmd_i), .sddat_o(sddat_o), .sddat_oe(sddat_oe), .sddat_i(sddat_i),
	.mcu_strobe(mcu_strobe), .mcu_start(mcu_start), .mcu_din(mcu_din), .mcu_dout(mcu_dout), .irq(irq), .iack(iack),
	.dwnld_we(dwnld_we), .loading(loading), .loaded(loaded), .meta(meta), .meta_ok(meta_ok),
	.ioctl_downl(ioctl_downl), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout),
	.use_direct(use_direct), .rom_selection_strobe(sel_s), .rom_accepted(acc), .rom_data_available(dav), .rom_data_strobe(dst),
	.sd_img_size_lo(szlo), .dbg_cs(dcs), .dbg_ct(dct), .dbg_seen(dseen), .dbg_sub(dsub), .dbg_direct0(dd0),
	.p_bytes(p_bytes), .p_sectors(p_sectors), .p_nsec(p_nsec), .p_ms(p_ms), .p_flags(p_flags), .p_irq(p_irq));

// ---------------- SD card ----------------
wire card_cmd, card_dat_unused; wire [3:0] card_dat;
sdcard_model card(.sdclk(sd_clk), .host_cmd_oe(sdcmd_oe), .host_cmd_o(sdcmd_o), .cmd_i(card_cmd), .host_dat_oe(sddat_oe), .host_dat_o(sddat_o), .dat_i(card_dat));
assign sdcmd_i = card_cmd;
assign sddat_i = card_dat;

// ---------------- files on the card ----------------
// file f: first fragment at base0[f] (frag_at[f] sectors), rest at base1[f]; seed makes the content differ
integer base0 [0:2], base1 [0:2], frag_at [0:2], fsize [0:2], fseed [0:2];
function [7:0] pat(input integer seed, input integer off);
	pat = (off * 7 + (off >> 8) * 13 + (off >> 16) * 29 + seed * 31 + 5) & 8'hff;
endfunction
function [7:0] file_byte(input integer f, input integer off);
	integer t;
	begin
		t = off - (fsize[f] - 64);
		if (t >= 0) begin   // trailer: CPS1META, version 1, DSWA..C = 11 22 33
			case (t) 0: file_byte="C"; 1: file_byte="P"; 2: file_byte="S"; 3: file_byte="1"; 4: file_byte="M"; 5: file_byte="E"; 6: file_byte="T"; 7: file_byte="A";
			8: file_byte=8'h01; 10: file_byte=8'h11; 11: file_byte=8'h22; 12: file_byte=8'h33; default: file_byte=8'h00; endcase
		end else file_byte = pat(fseed[f], off);
	end
endfunction
function [31:0] abs_sector(input integer f, input integer s);   // file sector -> card sector (what the firmware's FAT link table does)
	abs_sector = (s < frag_at[f]) ? base0[f] + s : base1[f] + (s - frag_at[f]);
endfunction
function [7:0] card_byte(input [31:0] blk, input integer off);   // called by sdcard_model
	integer f, s; reg hit;
	begin
		hit = 0; card_byte = 8'hee;
		for (f = 0; f < 3; f = f + 1) begin
			s = blk - base0[f];
			if (!hit && s >= 0 && s < frag_at[f] && s < (fsize[f] + 511) / 512) begin card_byte = file_byte(f, s * 512 + off); hit = 1; end
			s = blk - base1[f];
			if (!hit && frag_at[f] < (fsize[f] + 511) / 512 && s >= 0 && s < (fsize[f] + 511) / 512 - frag_at[f]) begin card_byte = file_byte(f, (frag_at[f] + s) * 512 + off); hit = 1; end
		end
	end
endfunction

integer cur = 0;   // file being loaded
// ---------------- jtframe_dwnld + SDRAM write model ----------------
wire [22:1] prog_addr; wire [15:0] prog_data; wire [1:0] prog_mask, prog_ba; wire prog_we, prog_rd, prom_we, header;
reg sdram_ack = 0;
assign dwnld_we = prog_we;
jtframe_dwnld #(.SDRAMW(23), .HEADER(0), .SWAB(0)) dwnld(.clk(clk_hi), .ioctl_rom(ioctl_downl), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout), .ioctl_wr(ioctl_wr),
	.prog_addr(prog_addr), .prog_data(prog_data), .prog_mask(prog_mask), .prog_we(prog_we), .prog_rd(prog_rd), .prog_ba(prog_ba),
	.gfx4_en(1'b0), .gfx8_en(1'b0), .gfx16_en(1'b0), .gfx16b_en(1'b0), .gfx16c_en(1'b0), .prom_we(prom_we), .header(header), .sdram_ack(sdram_ack));
reg [7:0] sdram [0:(1<<23)-1];
reg [7:0] sdram_wr [0:(1<<23)-1];   // written flag
integer ack_lat = 8, ack_cnt = 0, n_prog = 0, n_ioctl = 0, n_ioctl_bad = 0, seed = 1;
reg prog_we_d = 0;
always @(posedge clk_hi) begin
	sdram_ack <= 0;
	if (prog_we && !sdram_ack) begin
		if (ack_cnt >= ack_lat) begin
			sdram_ack <= 1; ack_cnt <= 0; n_prog <= n_prog + 1;
			sdram[{prog_addr, prog_mask[1]}] <= prog_data[7:0]; sdram_wr[{prog_addr, prog_mask[1]}] <= 1;
			ack_lat <= 6 + ($random(seed) & 7);      // 6..13 clk_hi per SDRAM write
		end else ack_cnt <= ack_cnt + 1;
	end else ack_cnt <= 0;
	if (ioctl_wr) begin n_ioctl <= n_ioctl + 1; if (ioctl_dout !== file_byte(cur, ioctl_addr)) n_ioctl_bad <= n_ioctl_bad + 1; end
end

// ---------------- firmware (RP2350) model ----------------
task mcu_xfer(input start, input [7:0] din);
	begin
		@(posedge clk_lo); #1 mcu_strobe = 1; mcu_start = start; mcu_din = din;
		@(posedge clk_lo); #1 mcu_strobe = 0; mcu_start = 0;
		repeat (2) @(posedge clk_lo);
	end
endtask
task fw_insert(input [7:0] drive, input [31:0] size);   // SDC cmd 4
	begin mcu_xfer(1, 8'd4); mcu_xfer(0, drive); mcu_xfer(0, size[31:24]); mcu_xfer(0, size[23:16]); mcu_xfer(0, size[15:8]); mcu_xfer(0, size[7:0]); end
endtask
task fw_direct(input [7:0] drive, input [31:0] start_s);   // SDC cmd 6
	begin mcu_xfer(1, 8'd6); mcu_xfer(0, drive); mcu_xfer(0, start_s[31:24]); mcu_xfer(0, start_s[23:16]); mcu_xfer(0, start_s[15:8]); mcu_xfer(0, start_s[7:0]); end
endtask
// translation responder: no cmd 6 or not contiguous -> every sector request interrupts the RP2350
reg xlat_on = 0; integer xlat_delay = 0; integer n_xlat = 0;
reg [7:0] st_req; reg [31:0] st_sec, xs;
always @(posedge clk_lo) if (xlat_on && irq) begin : xl
	integer k;
	@(posedge clk_lo); #1 iack = 1; @(posedge clk_lo); #1 iack = 0;
	repeat (xlat_delay) @(posedge clk_lo);
	mcu_xfer(1, 8'd1);   // status
	mcu_xfer(0, 0); st_req = mcu_dout;
	mcu_xfer(0, 0); st_sec[31:24] = mcu_dout; mcu_xfer(0, 0); st_sec[23:16] = mcu_dout; mcu_xfer(0, 0); st_sec[15:8] = mcu_dout; mcu_xfer(0, 0); st_sec[7:0] = mcu_dout;
	if (st_req[0]) begin
		n_xlat = n_xlat + 1;
		xs = abs_sector(cur, st_sec);
		mcu_xfer(1, 8'd2);   // core rw
		mcu_xfer(0, xs[31:24]); mcu_xfer(0, xs[23:16]); mcu_xfer(0, xs[15:8]); mcu_xfer(0, xs[7:0]);
	end
end
// old route: SDC cmd 8 image FIFO, one chunk per IRQ (what image_send_chunk does)
reg fifo_on = 0; integer fifo_delay = 0; integer fifo_pos = 0, fifo_size = 0, n_chunks = 0;
reg [7:0] fifo_st; reg [15:0] fifo_av;
always @(posedge clk_lo) if (fifo_on && irq) begin : ff
	integer k, n;
	@(posedge clk_lo); #1 iack = 1; @(posedge clk_lo); #1 iack = 0;
	repeat (fifo_delay) @(posedge clk_lo);
	mcu_xfer(1, 8'd8); mcu_xfer(0, 8'd0); mcu_xfer(0, 8'd1); fifo_st = mcu_dout;
	mcu_xfer(0, 0); fifo_av[15:8] = mcu_dout; mcu_xfer(0, 0); fifo_av[7:0] = mcu_dout;
	n = fifo_av; if (n > fifo_size - fifo_pos) n = fifo_size - fifo_pos;
	if (fifo_st[7] && n > 0) begin
		n_chunks = n_chunks + 1;
		mcu_xfer(1, 8'd8); mcu_xfer(0, 8'd2); mcu_xfer(0, 8'd1);
		for (k = 0; k < n; k = k + 1) mcu_xfer(0, file_byte(cur, fifo_pos + k));
		fifo_pos = fifo_pos + n;
	end
end

// ---------------- test driver ----------------
time t0, t1; integer errs = 0, total_errs = 0, i, nb, bad_mem, miss_mem;
real mbs;
task check(input integer f, input [255:0] name);
	integer i, e; reg [191:0] mexp;
	begin
		e = 0; bad_mem = 0; miss_mem = 0;
		for (i = 0; i < fsize[f] - 64; i = i + 1) begin
			if (!sdram_wr[i]) miss_mem = miss_mem + 1;
			else if (sdram[i] !== file_byte(f, i)) bad_mem = bad_mem + 1;
		end
		for (i = 0; i < 24; i = i + 1) if (meta[i*8 +: 8] !== file_byte(f, fsize[f] - 64 + i)) e = e + 1;
		$display("  [%0s] bytes ioctl=%0d (expect %0d) ioctl_bad=%0d, SDRAM: prog writes=%0d missing=%0d bad=%0d, meta_ok=%b meta_diff=%0d",
			name, n_ioctl, fsize[f] - 64, n_ioctl_bad, n_prog, miss_mem, bad_mem, meta_ok, e);
		if (n_ioctl != fsize[f] - 64 || n_ioctl_bad != 0 || miss_mem != 0 || bad_mem != 0 || !meta_ok || e != 0 || n_prog != fsize[f] - 64) begin errs = errs + 1; $display("  *** FAIL %0s", name); end
	end
endtask
task reset_counters;
	begin n_ioctl = 0; n_ioctl_bad = 0; n_prog = 0; for (i = 0; i < (1<<20); i = i + 1) sdram_wr[i] = 0; end
endtask
task wait_loaded(input integer max_us);
	integer w;
	begin
		w = 0;
		while (loaded !== 1'b1 && w < max_us * 40) begin @(posedge clk_lo); w = w + 1; end
		if (loaded !== 1'b1) begin errs = errs + 1; $display("  *** TIMEOUT waiting for loaded (bytes so far %0d)", n_ioctl); end
		repeat (400) @(posedge clk_lo);
	end
endtask
task report(input integer f, input time t_start);
	real us;
	begin
		us = ($time - t_start) / 1.0e6;
		mbs = (fsize[f] * 1.0) / us;
		$display("  load %0d bytes in %0.1f us => %0.3f MB/s (%0.0f KB/s); probe: bytes=%0d sectors=%0d/%0d ms=%0d irq=%0d flags=%02h; card blocks=%0d",
			fsize[f], us, mbs, mbs * 1000, p_bytes, p_sectors, p_nsec, p_ms, p_irq, p_flags, card.n_blocks);
	end
endtask

task run_direct(input integer f, input integer lat_clk, input [255:0] name, input send_cmd6);
	time ts;
	begin
		cur = f; reset_counters; card.LAT_CLK = lat_clk; card.n_blocks = 0;
		ts = $time;
		fw_insert(0, fsize[f]);
		if (send_cmd6) fw_direct(0, base0[f]);
		repeat (40) @(posedge clk_lo);   // let the abort of the previous game reach `loaded`
		wait_loaded(150000);
		report(f, ts); check(f, name);
	end
endtask

initial begin
	base0[0] = 16384; base1[0] = 90000; frag_at[0] = 100000; fsize[0] = 102464; fseed[0] = 3;   // 200 sectors + partial, contiguous
	base0[1] = 40000; base1[1] = 60000; frag_at[1] = 100000; fsize[1] = 51264;  fseed[1] = 9;
	base0[2] = 70000; base1[2] = 80000; frag_at[2] = 100000; fsize[2] = 12864; fseed[2] = 17;
	#100000 rstn = 1; resetn_loader = 1;
	// wait for the SD card init (CMD0..CMD16) to finish: card_stat READY = 8
	wait (dcs == 4'd8); repeat (100) @(posedge clk_lo);
	$display("card initialised (type %0d), sd clock = clk_lo/4", dct);
	if (!$test$plusargs("skip12")) begin
	$display("T1 direct mode (cmd 4 + cmd 6), card access latency 0 / 100 / 300 us (0 / 1000 / 3000 sd clocks):");
	run_direct(0, 0,    "direct lat0",   1);
	run_direct(0, 1000, "direct lat100", 1);
	if ($test$plusargs("t1")) $finish;
	run_direct(0, 3000, "direct lat300", 1);
	$display("T2 second game while the first is loaded (new file, same card, restart):");
	run_direct(1, 1000, "direct file1",  1);
	end
	$display("T3 fallback: no cmd 6, RP2350 translates every sector over SPI (IRQ per sector), firmware latency 0 / 2000 clk_lo (50 us):");
	xlat_on = 1; xlat_delay = 0; n_xlat = 0;
	run_direct(0, 1000, "xlat contiguous lat0", 0);
	$display("  sector requests translated by the firmware model: %0d", n_xlat);
	xlat_delay = 2000; n_xlat = 0;
	run_direct(0, 1000, "xlat contiguous lat50us", 0);
	$display("T4 fallback: fragmented file (2 fragments), translation:");
	frag_at[0] = 77; base1[0] = 90000; xlat_delay = 0; n_xlat = 0;
	run_direct(0, 1000, "xlat fragmented", 0);
	frag_at[0] = 100000; xlat_on = 0;
	$display("T5 mount of a new file while the previous one is still loading (restart):");
	cur = 0; reset_counters; card.LAT_CLK = 1000;
	fw_insert(0, fsize[0]); fw_direct(0, base0[0]);
	repeat (60000) @(posedge clk_lo);
	cur = 1; reset_counters;
	fw_insert(0, fsize[1]); fw_direct(0, base0[1]);
	wait_loaded(150000);
	$display("  restart flag=%b", p_flags[7]);
	check(1, "restart file1");
	$display("T6 old route (SDC cmd 8, 64-byte... IMAGE_FIFO as built) with RP2350 round trip 800 us per chunk, as measured on the board (80 KB/s):");
	repeat (70000) @(posedge clk_lo);   // the loader is busy for 1.6 ms after a game (S_DONE), a selection in that time is refused
	cur = 2; reset_counters; fifo_on = 1; fifo_delay = 28000; fifo_pos = 0; fifo_size = fsize[2]; n_chunks = 0; t1 = $time;
	// select: cmd 8 sub 1, image 1, size
	mcu_xfer(1, 8'd8); mcu_xfer(0, 8'd1); mcu_xfer(0, 8'd1); mcu_xfer(0, fsize[2][31:24]); mcu_xfer(0, fsize[2][23:16]); mcu_xfer(0, fsize[2][15:8]); mcu_xfer(0, fsize[2][7:0]);
	repeat (40) @(posedge clk_lo);
	wait_loaded(400000);
	report(2, t1); $display("  chunks=%0d use_direct=%b", n_chunks, use_direct); check(2, "fifo route");
	fifo_on = 0;
	$display("T7 direct mode again after the old route (selection switches back):");
	run_direct(0, 1000, "direct after fifo", 1);
	$display("%0s: %0d failing check(s)", errs == 0 ? "ALL PASS" : "FAILED", errs);
	$finish;
end
integer mx;
initial begin #4000000000000; $display("GLOBAL TIMEOUT"); $finish; end
initial if ($value$plusargs("maxus=%d", mx)) begin #(mx * 1000000); $display("maxus reached: card_stat=%0d loaded=%b n_ioctl=%0d", dcs, loaded, n_ioctl); $finish; end
always @(dcs) if (dcs != 0 && (dcs < 8 || $test$plusargs("trace"))) $display("%0t card_stat -> %0d", $time, dcs);
endmodule
