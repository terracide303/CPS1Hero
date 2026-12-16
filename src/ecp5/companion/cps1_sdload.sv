// SPDX-License-Identifier: GPL-3.0-or-later
// cps1_sdload.sv - SD card + container loader of the CPS1 port: sd_card.v, the direct-mode SD reader (cps1_sd_direct.sv),
// the old RP2350 image FIFO route and rom_loader_sd.sv with one ioctl output. Shared by cps1_ecp5_top.sv and sim/sdload_tb.sv.
// Direct mode (SDC cmd 4 + cmd 6 on drive 0) is the fast route; the FIFO route (<image index="1">, SDC cmd 8) stays as the fallback.
module cps1_sdload #(parameter SIMULATE = 0, parameter [2:0] SD_CLK_DIV = 3'd1, parameter IMAGE_FIFO_BITS = 6) (
	input         clk_lo,              // 40 MHz
	input         clk_hi,              // 80 MHz (ioctl)
	input         rstn,                // pll_locked
	input         resetn_loader,       // sys_resetn
	// SD card pins (split, the top has the TRELLIS_IO cells)
	output        sd_clk,
	output        sdcmd_o, sdcmd_oe, input sdcmd_i,
	output [3:0]  sddat_o, output sddat_oe, input [3:0] sddat_i,
	// companion SPI target (mcu_spi.v)
	input         mcu_strobe, mcu_start,
	input  [7:0]  mcu_din,
	output [7:0]  mcu_dout,
	output        irq,
	input         iack,
	// jtframe_dwnld flow control (clk_hi domain): high while a write is still pending
	input         dwnld_we,
	// ioctl (clk_hi)
	output        loading, loaded,
	output [191:0] meta, output meta_ok,
	output        ioctl_downl,
	output [7:0]  ioctl_index,
	output        ioctl_wr,
	output [26:0] ioctl_addr,
	output [7:0]  ioctl_dout,
	// status / probes
	output        use_direct,
	output        rom_selection_strobe, rom_accepted, rom_data_available, rom_data_strobe,
	output [31:0] sd_img_size_lo,
	output [3:0]  dbg_cs, output [1:0] dbg_ct, output [15:0] dbg_seen, output [7:0] dbg_sub,
	output        dbg_direct0,
	output [31:0] p_bytes, output [15:0] p_sectors, p_nsec, p_ms, output [7:0] p_flags, output [15:0] p_irq
);
wire [63:0] sd_img_size; wire [7:0] sd_img_mounted;
assign sd_img_size_lo = sd_img_size[31:0];
wire [2:0] rom_selected; wire [7:0] rom_data;
wire       fifo_strobe_out;

wire        dd_sel, dd_abort, dd_avail, dd_active; wire [31:0] dd_size; wire [7:0] dd_data;
wire        ld_strobe;
// SD core side (drive 0 = direct reader)
wire        d_rstart, d_rdone, d_outen, d_busy; wire [31:0] d_rsector; wire [8:0] d_outaddr; wire [7:0] d_outbyte;
sd_card #(.CLK_DIV(SD_CLK_DIV), .SIMULATE(SIMULATE), .IMAGE_FIFO_BITS(IMAGE_FIFO_BITS)) sd_card (
	.rstn(rstn), .clk(clk_lo), .sdclk(sd_clk), .sdcmd(sdcmd_o), .sdcmd_oe(sdcmd_oe), .sdcmd_in(sdcmd_i), .sddat(sddat_o), .sddat_oe(sddat_oe), .sddat_in(sddat_i),
	.data_strobe(mcu_strobe), .data_start(mcu_start), .data_in(mcu_din), .data_out(mcu_dout),
	.irq(irq), .iack(iack),
	.image_size(sd_img_size), .dbg_card_stat(dbg_cs), .dbg_card_type(dbg_ct), .dbg_cmd_seen(dbg_seen), .dbg_sub(dbg_sub), .dbg_direct0(dbg_direct0), .image_mounted(sd_img_mounted),
	.rom_image_selection_strobe(rom_selection_strobe), .rom_image_selected(rom_selected),
	.rom_image_accepted(rom_accepted && !dd_active), .rom_image_data_available(rom_data_available),
	.rom_image_data(rom_data), .rom_image_data_strobe(fifo_strobe_out),
	.rstart({7'b0, d_rstart}), .wstart(8'h00), .rsector(d_rsector), .rbusy(d_busy), .rdone(d_rdone),
	.inbyte(8'h00), .outen(d_outen), .outaddr(d_outaddr), .outbyte(d_outbyte));

cps1_sd_direct direct (.clk(clk_lo), .rstn(rstn),
	.mounted(sd_img_mounted[0]), .img_size(sd_img_size[31:0]), .direct_en(dbg_direct0),
	.rstart(d_rstart), .rsector(d_rsector), .rdone(d_rdone), .outen(d_outen), .outaddr(d_outaddr), .outbyte(d_outbyte),
	.sel_strobe(dd_sel), .sel_size(dd_size), .accepted(rom_accepted), .abort(dd_abort), .data_avail(dd_avail), .data(dd_data), .data_strobe(ld_strobe), .active(dd_active),
	.p_bytes(p_bytes), .p_sectors(p_sectors), .p_nsec(p_nsec), .p_ms(p_ms), .p_flags(p_flags));

// source select: the direct reader owns the loader from its selection until it is done or a FIFO image is selected
reg direct_sel = 0;
always @(posedge clk_lo or negedge rstn) begin
	if (!rstn) direct_sel <= 0;
	else if (dd_sel) direct_sel <= 1'b1;
	else if (rom_selection_strobe && !dd_active && sd_img_size[31:0] != 32'd0) direct_sel <= 1'b0;   // the RP2350 starts a FIFO image (cmd 8)
end
assign use_direct = direct_sel;
assign fifo_strobe_out = ld_strobe && !direct_sel;

// the FIFO route's selection must not reach the loader while the direct reader owns it
wire        sel_strobe_m = dd_sel | (rom_selection_strobe & ~dd_active);
wire [31:0] sel_size_m   = dd_active ? dd_size : sd_img_size[31:0];
wire  [2:0] sel_index_m  = dd_active ? 3'd1 : rom_selected;
wire        ld_avail     = direct_sel ? dd_avail : rom_data_available;
wire  [7:0] ld_data      = direct_sel ? dd_data : rom_data;
assign rom_data_strobe = ld_strobe;

rom_loader_sd loader(.clk48(clk_lo), .clk96(clk_hi), .resetn(resetn_loader),
	.sel_strobe(sel_strobe_m), .sel_index(sel_index_m), .img_size(sel_size_m),
	.accepted(rom_accepted), .data_avail(ld_avail), .data(ld_data), .data_strobe(ld_strobe),
	.fast(direct_sel), .wr_busy(dwnld_we), .abort(dd_abort),
	.loading(loading), .loaded(loaded), .meta(meta), .meta_ok(meta_ok),
	.ioctl_downl(ioctl_downl), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr), .ioctl_dout(ioctl_dout));

// RP2350 interrupts while the direct reader runs = sectors that the firmware had to translate (no cmd 6 or not contiguous)
reg irq_d = 0; reg [15:0] n_irq = 0;
always @(posedge clk_lo) begin
	irq_d <= irq;
	if (irq && !irq_d && direct_sel) n_irq <= n_irq + 1'd1;
end
assign p_irq = n_irq;
endmodule
