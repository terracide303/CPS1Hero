// SPDX-License-Identifier: GPL-3.0-or-later
// CPS1 (jtcps1 from jtcores) on Icepi-Zero class boards (LFE5U-45F, CABGA256).
// Top structure follows neogeo_ecp5_top.sv of the sibling Neo Geo ECP5 repo (companion SPI/SD/OSD, ROM loader, HDMI).
// Clocks: clk_hi (SDRAM/video, 72 or 80 MHz), clk_lo = clk_hi/2 (CPU/sound), 27 MHz pixel + 135 MHz TMDS.
module cps1_ecp5_top(
	input         clk,                 // 50 MHz
	input         reset_n,             // button
	input         user_n,              // button (coin 1 / OSD)
	output  [4:0] leds,
	// SDRAM
	output        O_sdram_clk, O_sdram_cke, O_sdram_cs_n, O_sdram_cas_n, O_sdram_ras_n, O_sdram_wen_n,
	inout  [15:0] IO_sdram_dq,
	output [12:0] O_sdram_addr,
	output  [1:0] O_sdram_ba, O_sdram_dqm,
	// DB9 joysticks and companion SPI pins
	input  [27:0] gpio_i,
	output [1:0]  gpio_o,   // [0]=gpio21 spi miso/dir, [1]=gpio22 spi irqn
	// SD card (shared with the FPGA Companion)
	output        sd_clk,
	inout         sd_cmd,
	inout   [3:0] sd_dat,
	output  [3:0] gpdi_dp
);
// ---------------- clocks ----------------
wire clk_hi, clk_lo, clk_dqpll, pll_locked;
pll_cps1 pll(.clk50(clk), .clk80(clk_hi), .clk40(clk_lo), .clkdq(clk_dqpll), .locked(pll_locked));
// SDRAM read-data capture clock: clk_hi (v4) or the phase-shifted PLL output when built with -D CPS1_DQ_N=n [-D CPS1_DQ_F=f]
`ifdef CPS1_DQ_SHIFT
wire clk_dq = clk_dqpll;
`else
wire clk_dq = clk_hi;
`endif
// SDRAM clock = inverted controller clock through the I/O DDR cell (as the working 68KHero/PCEHero ports)
ODDRX1F ddr_sdramclk(.D0(1'b0), .D1(1'b1), .Q(O_sdram_clk), .SCLK(clk_hi), .RST(1'b0));

// ---------------- reset ----------------
reg [3:0] rs_sync = 0;
always @(posedge clk_lo or negedge pll_locked)
	if (!pll_locked) rs_sync <= 0; else rs_sync <= {rs_sync[2:0], reset_n};
wire sys_resetn = rs_sync[3];
wire rst_lo = ~pll_locked;

// ---------------- ROM loader ----------------
wire        ioctl_downl, ioctl_wr, loading, loaded;
wire  [7:0] ioctl_index, ioctl_dout;
wire [26:0] ioctl_addr;

// ---------------- companion (MiSTle FPGA-Companion RP2350 on SPI, USB, SD, OSD) ----------------
wire spi_dir, spi_irqn;
assign {gpio_o[1], gpio_o[0]} = {spi_irqn, spi_dir};
wire spi_csn = gpio_i[18], spi_dat = gpio_i[25];
`ifdef NO_FILTER
wire spi_sclk = gpio_i[24];
`else
wire [15:0] spi_sclk_D = { spi_sclk_D[14:0], gpio_i[24] } /* synthesis syn_keep=1 */ /* synthesis syn_dont_touch=1 */;
wire spi_sclk = ( spi_sclk && spi_sclk_D != 16'h0000) ||
                (!spi_sclk && spi_sclk_D == 16'hffff) /* synthesis syn_keep=1 */ /* synthesis syn_dont_touch=1 */;
`endif

wire [7:0] mcu_data_out, sys_data_out, hid_data_out, sdc_data_out;
wire mcu_sys_strobe, mcu_hid_strobe, mcu_osd_strobe, mcu_sdc_strobe, mcu_start;
mcu_spi mcu (.clk(clk_lo), .reset(rst_lo),
	.spi_io_ss(spi_csn), .spi_io_clk(spi_sclk), .spi_io_din(spi_dat), .spi_io_dout(spi_dir),
	.mcu_sys_strobe(mcu_sys_strobe), .mcu_hid_strobe(mcu_hid_strobe), .mcu_osd_strobe(mcu_osd_strobe),
	.mcu_sdc_strobe(mcu_sdc_strobe), .mcu_start(mcu_start), .mcu_dout(mcu_data_out),
	.mcu_sys_din(sys_data_out), .mcu_hid_din(hid_data_out), .mcu_osd_din(8'h55), .mcu_sdc_din(sdc_data_out));

wire [7:0] int_ack;
wire hid_int, sdc_int;
wire sys_reset_osd, sys_type_u, sys_video_u, sys_fix_u, sys_spr_u, sys_scan_u, sys_swap_u, sys_trate_u; wire [5:0] sys_vm_u, sys_vf_u, sys_vo_u; wire [1:0] sys_turbo_u;
wire [3:0] sys_dip_u; wire [2:0] sys_diff_u; wire sys_aspect_u, sys_go_u, sys_auto_u;
wire [9:0] hid_p1, hid_p2;
wire hid_coin1, hid_coin2, hid_start1, hid_start2, hid_menu;
// Select+Start (P1 or P2 pad) -> 100 ms virtual press of the OSD button (buttons[1]), as FPGA Companion expects
wire ss_now = hid_menu;
reg ss_d = 0, ss_q = 0; reg [22:0] ss_cnt = 0;
always @(posedge clk_lo) begin
	ss_d <= ss_now; ss_q <= ss_d;
	if (ss_d && !ss_q) ss_cnt <= 23'd3_600_000;
	else if (ss_cnt != 0) ss_cnt <= ss_cnt - 1'd1;
end
wire osd_btn = ~user_n | (ss_cnt != 0);
wire spi_irqn_w;
assign spi_irqn = spi_irqn_w;
sysctrl_cps1 sysctrl (.clk(clk_lo), .reset(rst_lo),
	.data_in_strobe(mcu_sys_strobe), .data_in_start(mcu_start), .data_in(mcu_data_out), .data_out(sys_data_out),
	.int_out_n(spi_irqn_w), .int_in({4'b0000, sdc_int, 1'b0, hid_int, 1'b0}), .int_ack(int_ack),
	.buttons({osd_btn, ~reset_n}), .leds(),
	.system_reset(sys_reset_osd), .system_type(sys_type_u), .system_video(sys_video_u), .system_dip(sys_dip_u), .system_diff(sys_diff_u), .system_aspect(sys_aspect_u), .system_go(sys_go_u), .system_auto(sys_auto_u),
	.system_scan(sys_scan_u), .system_vol_main(sys_vm_u), .system_vol_fm(sys_vf_u), .system_vol_oki(sys_vo_u), .system_swap(sys_swap_u), .system_turbo(sys_turbo_u), .system_trate(sys_trate_u),
	.system_fix_en(sys_fix_u), .system_spr_en(sys_spr_u));

// DB9 joysticks (active low on pins) -> {fire2,fire,up,down,left,right}
wire [5:0] js0 = gpio_i[5:0];
wire [5:0] db9_joy0 = { !js0[5], !js0[0], !js0[2], !js0[1], !js0[4], !js0[3] };
hid_cps1 hid (.clk(clk_lo), .reset(rst_lo), .clr(osd_vis),
	.data_in_strobe(mcu_hid_strobe), .data_in_start(mcu_start), .data_in(mcu_data_out), .data_out(hid_data_out),
	.db9_port(db9_joy0), .irq(hid_int), .iack(int_ack[1]),
	.p1(hid_p1), .p2(hid_p2), .start1(hid_start1), .start2(hid_start2), .coin1(hid_coin1), .coin2(hid_coin2), .menu_combo(hid_menu));

// SD card + ROM image interface
wire [7:0]  sd_rd, sd_wr; wire [31:0] sd_sector; wire [8:0] sd_byte_index; wire sd_rd_byte_strobe, sd_busy, sd_done;
wire [7:0]  sd_rd_data;
wire [63:0] sd_img_size; wire [7:0] sd_img_mounted;
wire        rom_selection_strobe, rom_data_available, rom_accepted; wire [2:0] rom_selected; wire [7:0] rom_data; wire rom_data_strobe;
wire [3:0] dbg_cs; wire [1:0] dbg_ct; wire [15:0] dbg_seen; wire [7:0] dbg_sub;
sd_card #(.CLK_DIV(3'd1), .IMAGE_FIFO_BITS(6)) sd_card (
	.rstn(pll_locked), .clk(clk_lo), .sdclk(sd_clk), .sdcmd(sdcmd_o), .sdcmd_oe(sdcmd_oe), .sdcmd_in(sdcmd_i), .sddat(sddat_o), .sddat_oe(sddat_oe), .sddat_in(sddat_i),
	.data_strobe(mcu_sdc_strobe), .data_start(mcu_start), .data_in(mcu_data_out), .data_out(sdc_data_out),
	.irq(sdc_int), .iack(int_ack[3]),
	.image_size(sd_img_size), .dbg_card_stat(dbg_cs), .dbg_card_type(dbg_ct), .dbg_cmd_seen(dbg_seen), .dbg_sub(dbg_sub), .image_mounted(sd_img_mounted),
	.rom_image_selection_strobe(rom_selection_strobe), .rom_image_selected(rom_selected),
	.rom_image_accepted(rom_accepted), .rom_image_data_available(rom_data_available),
	.rom_image_data(rom_data), .rom_image_data_strobe(rom_data_strobe),
	.rstart(sd_rd), .wstart(sd_wr), .rsector(sd_sector), .rbusy(sd_busy), .rdone(sd_done),
	.inbyte(8'h00), .outen(sd_rd_byte_strobe), .outaddr(sd_byte_index), .outbyte(sd_rd_data));
assign sd_rd = 8'h00; assign sd_wr = 8'h00; assign sd_sector = 32'h0;

wire [191:0] meta_b; wire meta_ok;
rom_loader_sd loader(.clk48(clk_lo), .clk96(clk_hi), .resetn(sys_resetn),
	.sel_strobe(rom_selection_strobe), .sel_index(rom_selected), .img_size(sd_img_size[31:0]),
	.accepted(rom_accepted), .data_avail(rom_data_available), .data(rom_data), .data_strobe(rom_data_strobe),
	.loading(loading), .loaded(loaded), .meta(meta_b), .meta_ok(meta_ok),
	.ioctl_downl(ioctl_downl), .ioctl_index(ioctl_index), .ioctl_wr(ioctl_wr), .ioctl_addr(ioctl_addr),
	.ioctl_dout(ioctl_dout));

// ---------------- reset of the core ----------------
// SDRAM controller reset: until the PLL is locked. Game reset: while loading, until loaded, or while the OSD holds reset.
reg [1:0] osd_rst_s;
always @(posedge clk_hi) osd_rst_s <= {osd_rst_s[0], sys_reset_osd};
// A game starts only after the user picked one in the OSD (G, set by the image action) or when Autoload is on (U): the file mounted at
// boot by the Companion (cps1.ini / default.cps1) is loaded into SDRAM but the core stays in reset and the colour bars stay on.
reg [1:0] go_s;
always @(posedge clk_hi) go_s <= {go_s[0], sys_go_u | sys_auto_u};
reg rst_mem = 1; reg [7:0] rcnt = 0;
always @(posedge clk_hi or negedge pll_locked) begin
	if (!pll_locked) begin rst_mem <= 1; rcnt <= 0; end
	else if (rcnt != 8'hff) rcnt <= rcnt + 1'd1;
	else rst_mem <= 0;
end
reg game_rst = 1; reg [15:0] gcnt = 16'hffff;
always @(posedge clk_hi) begin
	if (rst_mem | !sys_resetn | ioctl_downl | !loaded | !go_s[1] | osd_rst_s[1]) gcnt <= 16'hffff;
	else if (gcnt != 0) gcnt <= gcnt - 1'd1;
	game_rst <= (gcnt != 0);
end

// ---------------- pixel clock enables (8 MHz, 16 MHz) from clk_hi ----------------
`ifdef CPS1_CLK72
localparam [3:0] PXL_DIV = 4'd8, PXL_MID = 4'd4;
`else
localparam [3:0] PXL_DIV = 4'd9, PXL_MID = 4'd5;
`endif
reg [3:0] pc = 0;
always @(posedge clk_hi) pc <= (pc==PXL_DIV) ? 4'd0 : pc + 1'd1;
wire pxl_cen  = pc==4'd0;
wire pxl2_cen = pc==4'd0 || pc==PXL_MID;

// ---------------- player inputs ----------------
// hid_cps1 outputs {btn6..btn1, up, down, left, right} active high = jtframe joystick order; the core wants them active low
// OSD Controller page: swap pads (pad, start and coin), turbo fire (fire 1..3 pulsed while held; both players), rate slow ~9.5 Hz / fast ~19 Hz
reg [21:0] turbo_cnt = 0; always @(posedge clk_lo) turbo_cnt <= turbo_cnt + 1'd1;
wire turbo_ph = sys_trate_u ? turbo_cnt[20] : turbo_cnt[21];
wire [9:0] pa1 = sys_swap_u ? hid_p2 : hid_p1, pa2 = sys_swap_u ? hid_p1 : hid_p2;
// pad bits {btn6..btn1 = 9:4, up, down, left, right = 3:0}: the turbo button is gated by the phase, everything else passes
wire [9:0] tg = {3'b111, (sys_turbo_u == 2'd3) ? turbo_ph : 1'b1, (sys_turbo_u == 2'd2) ? turbo_ph : 1'b1, (sys_turbo_u == 2'd1) ? turbo_ph : 1'b1, 4'b1111};
wire [9:0] joy1 = ~(pa1 & tg), joy2 = ~(pa2 & tg);
wire c_start1 = sys_swap_u ? hid_start2 : hid_start1, c_start2 = sys_swap_u ? hid_start1 : hid_start2;
wire c_coin1 = sys_swap_u ? hid_coin2 : hid_coin1, c_coin2 = sys_swap_u ? hid_coin1 : hid_coin2;
wire [3:0] cab_1p = ~{2'b00, c_start2, c_start1};
wire [3:0] coin   = ~{2'b00, c_coin2, c_coin1 | ~user_n};
// DIP switches: Final Fight MRA defaults ff,f4,9f (DSWA, DSWB, DSWC) with the OSD options applied:
// "Free Play" (DSWC bit 2, active low) and "Flip Screen" (DSWC bit 4, active low).
wire dip_freeplay = sys_dip_u[1], dip_flip_osd = sys_dip_u[0];
// DIP bytes, free play / flip / difficulty / test come from the metadata trailer of the container + the OSD (src/core/cps1_dipmeta.v)
wire [23:0] dsw24; wire svc_n, tst_n;
cps1_dipmeta dipmeta(.meta_ok(meta_ok),
	.m_dswa(meta_b[10*8 +: 8]), .m_dswb(meta_b[11*8 +: 8]), .m_dswc(meta_b[12*8 +: 8]),
	.m_fp(meta_b[16*8 +: 8]), .m_flip(meta_b[17*8 +: 8]), .m_diff(meta_b[18*8 +: 8]), .m_test(meta_b[23*8 +: 8]),
	.m_d1(meta_b[19*8 +: 8]), .m_d2(meta_b[20*8 +: 8]), .m_d3(meta_b[21*8 +: 8]), .m_d4(meta_b[22*8 +: 8]),
	.osd_freeplay(dip_freeplay), .osd_flip(dip_flip_osd), .osd_diff(sys_diff_u), .osd_service(sys_dip_u[2]), .osd_test(sys_dip_u[3]),
	.dsw(dsw24), .service_n(svc_n), .test_n(tst_n));
wire [31:0] dipsw = {8'h00, dsw24};

// ---------------- core + SDRAM ----------------
wire [7:0] R, G, B;
wire LHBL, LVBL, HS, VS, init, dwnld_busy;
wire signed [15:0] snd_l, snd_r;
wire [7:0] ioctl_din;
wire sd_ldqm, sd_udqm;
wire z_m1n, z_rst, z_wait, z_rdn, z_mreqn, z_cen_fm, z_cen_fm2, z_cen_oki; wire [15:0] z_a; wire [7:0] z_din, z_fmdout, z_okidout;
wire z_fm_wr, z_fm_a0, z_oki_wr, z_lat_rd, z_int_n; wire [7:0] z_dout, z_lat0, z_lat1; wire signed [15:0] z_fm_l, z_fm_r; wire signed [13:0] z_pcm;
wire [7:0] d_snd_data; wire [18:0] d_snd_addr; wire d_snd_ok; wire [31:0] d_obj_data; wire [15:0] d_main_data; wire [20:1] d_ram_addr_u; wire d_ram_we_u, d_ram_ok_u; wire [15:0] d_ram_din_u, d_ram_data_u; wire [1:0] d_ram_dsn_u;
wire d_main_cs, d_main_ok, d_ram_cs, d_scr_cs, d_snd_cs, d_pcm_cs, d_obj_ok, d_pcm_ok, d_ba_rdy, d_hold; wire [21:1] d_main_addr;
// Explicit bidirectional pads (SDRAM data bus, SD CMD and DAT): the yosys-slang in the build toolchain drops the tri-state of an `inout` + 'z'.
wire [15:0] sdram_dq_in, sdram_din; wire sdram_dq_oe;
wire sdcmd_o, sdcmd_oe, sdcmd_i; wire [3:0] sddat_o, sddat_i; wire sddat_oe;
genvar gi;
generate for (gi = 0; gi < 16; gi = gi + 1) begin : g_dqio
	TRELLIS_IO #(.DIR("BIDIR")) io_dq (.B(IO_sdram_dq[gi]), .I(sdram_din[gi]), .T(~sdram_dq_oe), .O(sdram_dq_in[gi]));
end endgenerate
TRELLIS_IO #(.DIR("BIDIR")) io_sdcmd (.B(sd_cmd), .I(sdcmd_o), .T(~sdcmd_oe), .O(sdcmd_i));
generate for (gi = 0; gi < 4; gi = gi + 1) begin : g_datio
	TRELLIS_IO #(.DIR("BIDIR")) io_sddat (.B(sd_dat[gi]), .I(sddat_o[gi]), .T(~sddat_oe), .O(sddat_i[gi]));
end endgenerate
cps1_core core(
	.rst(rst_mem), .game_rst(game_rst), .clk(clk_hi), .clk_cpu(clk_lo), .clk_dq(clk_dq), .pxl_cen(pxl_cen), .pxl2_cen(pxl2_cen),
	.red(R), .green(G), .blue(B), .LHBL(LHBL), .LVBL(LVBL), .HS(HS), .VS(VS),
	.snd_l(snd_l), .snd_r(snd_r), .vol_main(sys_vm_u), .vol_fm(sys_vf_u), .vol_oki(sys_vo_u),
	.cab_1p(cab_1p), .coin(coin), .joystick1(joy1), .joystick2(joy2),
	.service(svc_n), .dip_pause(1'b1), .dip_test(tst_n),
	.dipsw(dipsw),
	.ioctl_rom(ioctl_downl), .ioctl_addr(ioctl_addr[25:0]), .ioctl_dout(ioctl_dout), .ioctl_wr(ioctl_wr),
	.ioctl_din(ioctl_din), .ioctl_ram(1'b0), .dwnld_busy(dwnld_busy), .init(init),
	.dbg_main_cs(d_main_cs), .dbg_main_ok(d_main_ok), .dbg_ram_cs(d_ram_cs), .dbg_scr_cs(d_scr_cs), .dbg_snd_cs(d_snd_cs),
	.dbg_pcm_cs(d_pcm_cs), .dbg_obj_ok(d_obj_ok), .dbg_pcm_ok(d_pcm_ok), .dbg_ba_rdy(d_ba_rdy), .dbg_hold_rst(d_hold), .dbg_main_addr(d_main_addr), .dbg_fm_wr(z_fm_wr), .dbg_fm_a0(z_fm_a0), .dbg_oki_wr(z_oki_wr), .dbg_latch_rd(z_lat_rd), .dbg_int_n(z_int_n), .dbg_z80_dout(z_dout), .dbg_m1_n(z_m1n), .dbg_z80_rst(z_rst), .dbg_rom_wait(z_wait), .dbg_z80_a(z_a), .dbg_z80_din(z_din), .dbg_rd_n(z_rdn), .dbg_mreq_n(z_mreqn), .dbg_fm_dout(z_fmdout), .dbg_oki_dout(z_okidout), .dbg_cen_fm(z_cen_fm), .dbg_cen_fm2(z_cen_fm2), .dbg_cen_oki(z_cen_oki), .dbg_lat0(z_lat0), .dbg_lat1(z_lat1), .dbg_fm_l(z_fm_l), .dbg_fm_r(z_fm_r), .dbg_pcm(z_pcm),
	.dbg_snd_data(d_snd_data), .dbg_snd_addr(d_snd_addr), .dbg_snd_ok(d_snd_ok), .dbg_obj_data(d_obj_data),
	.dbg_ram_addr(d_ram_addr_u), .dbg_ram_we(d_ram_we_u), .dbg_ram_ok(d_ram_ok_u), .dbg_ram_din(d_ram_din_u), .dbg_ram_data(d_ram_data_u), .dbg_ram_dsn(d_ram_dsn_u), .dbg_main_data(d_main_data),
	.sdram_dq(sdram_dq_in), .sdram_din(sdram_din), .sdram_dq_oe(sdram_dq_oe), .sdram_a(O_sdram_addr), .sdram_dqml(sd_ldqm), .sdram_dqmh(sd_udqm),
	.sdram_ba(O_sdram_ba), .sdram_nwe(O_sdram_wen_n), .sdram_ncas(O_sdram_cas_n), .sdram_nras(O_sdram_ras_n),
	.sdram_ncs(O_sdram_cs_n), .sdram_cke(O_sdram_cke));
assign O_sdram_dqm = {sd_udqm, sd_ldqm};

wire [15:0] v_pk_l, v_pk_r; wire [31:0] v_aticks, v_awnz, v_pkt;
wire [31:0] v_ser, v_tim0, v_tim1, v_tim2; wire [15:0] v_txrel; wire osd_vis;
wire [31:0] v_nz_last; wire [23:0] v_rgb_or; wire [17:0] v_q_or; wire [15:0] v_vstarts;
// ---------------- video out ----------------
wire clk_pix, clk_x5, vid_locked;
pll_vid27 pllv(.clkin(clk), .clkx5(clk_x5), .clkpix(clk_pix), .locked(vid_locked));
cps1_video video(.aspect43(sys_aspect_u), .scanlines(sys_scan_u), .clk_core(clk_hi), .test(!loaded || !go_s[1]), .ce_pix(pxl_cen), .ch_left(snd_l), .ch_right(snd_r), .R(R), .G(G), .B(B),
	.HBlank(~LHBL), .VBlank(~LVBL),
	.clk_pix(clk_pix), .clk_x5(clk_x5), .rst_n(vid_locked), .clk48(clk_lo), .rst48(rst_lo),
	.osd_strobe(mcu_osd_strobe), .osd_start(mcu_start), .osd_data(mcu_data_out), .gpdi_dp(gpdi_dp),
	.dbg_nz_last(v_nz_last), .dbg_rgb_or(v_rgb_or), .dbg_q_or(v_q_or), .dbg_vstarts(v_vstarts), .dbg_aw_pk_l(v_pk_l), .dbg_aw_pk_r(v_pk_r), .dbg_aticks(v_aticks), .dbg_aw_nz(v_awnz), .dbg_pkt(v_pkt), .dbg_ser(v_ser), .dbg_txrel(v_txrel), .osd_vis(osd_vis), .dbg_tim0(v_tim0), .dbg_tim1(v_tim1), .dbg_tim2(v_tim2));

// ---------------- status + JTAG debug probe (ER1) ----------------
assign leds = {HS, VS, game_rst, loaded, loading};
reg [2:0] vs_d; reg [31:0] n_frames = 0; reg [15:0] n_main = 0, n_ram = 0, n_scr = 0, n_snd = 0, n_pcm = 0, n_mainok = 0, n_objok = 0;
reg [20:0] last_main = 0; reg [7:0] ed = 0; reg mok_d = 0; reg [15:0] n_rdy = 0;     // ed: previous values of the probed levels, for edge counting
always @(posedge clk_hi) begin
	vs_d <= {vs_d[1:0], VS};
	ed <= {d_ba_rdy, d_pcm_ok, d_obj_ok, d_pcm_cs, d_snd_cs, d_scr_cs, d_ram_cs, d_main_cs};
	if (vs_d[2] & ~vs_d[1]) n_frames <= n_frames + 1'd1;
	if (d_main_cs & ~ed[0]) begin n_main <= n_main + 1'd1; last_main <= d_main_addr; end
	mok_d <= d_main_ok;
	if (d_main_ok & ~mok_d) n_mainok <= n_mainok + 1'd1;   // main ROM answers (ok rising edges)
	if (d_ba_rdy & ~ed[7]) n_rdy <= n_rdy + 1'd1;           // SDRAM read-data-ready pulses (all banks)
	if (d_ram_cs  & ~ed[1]) n_ram <= n_ram + 1'd1;
	if (d_scr_cs  & ~ed[2]) n_scr <= n_scr + 1'd1;
	if (d_snd_cs  & ~ed[3]) n_snd <= n_snd + 1'd1;
	if (d_pcm_ok  & ~ed[6]) n_pcm <= n_pcm + 1'd1;          // PCM slot answers (edges)
	if (d_obj_ok  & ~ed[5]) n_objok <= n_objok + 1'd1;      // obj slot answers (edges)
end
// SDRAM read-back probe: last values returned by the slots for the reset-vector words / Z80 first bytes / first gfx long word.
// Final Fight expectation: main words 0..3 = 00ff 1000 0005 e7ac, Z80 bytes 0..3 = f3 ed 56 c3, gfx long 0 = ffffffff.
reg [15:0] mv0 = 0, mv1 = 0, mv2 = 0, mv3 = 0; reg [7:0] sb0 = 0, sb1 = 0, sb2 = 0, sb3 = 0; reg [31:0] obj_last = 0;
always @(posedge clk_hi) begin
	if (d_main_cs & d_main_ok) case (d_main_addr[21:1])
		21'd0: mv0 <= d_main_data;  21'd1: mv1 <= d_main_data;  21'd2: mv2 <= d_main_data;  21'd3: mv3 <= d_main_data;
		default: ;
	endcase
	if (d_snd_ok) case (d_snd_addr)
		19'd0: sb0 <= d_snd_data;  19'd1: sb1 <= d_snd_data;  19'd2: sb2 <= d_snd_data;  19'd3: sb3 <= d_snd_data;
		default: ;
	endcase
	if (d_obj_ok) obj_last <= d_obj_data;
end
// companion/SPI/SD probe (same idea as the Neo Geo repo's words): SPI transactions (CS falling edges), per-target strobe counts, last command bytes, SD command bitmask
reg [2:0] csn_s = 3'b111; reg [7:0] c_sys = 0, c_hid = 0, c_osd = 0, c_sdc = 0, last_mcu = 0;
reg [15:0] n_csn = 0, n_start = 0, n_sys = 0, n_hid = 0, n_osd = 0, n_sdc = 0, n_menu = 0, n_stat = 0, n_ini = 0;
always @(posedge clk_lo) begin
	csn_s <= {csn_s[1:0], spi_csn};
	if (csn_s[2] & ~csn_s[1]) n_csn <= n_csn + 1'd1;
	if (mcu_start) n_start <= n_start + 1'd1;
	if (mcu_sys_strobe | mcu_hid_strobe | mcu_osd_strobe | mcu_sdc_strobe) last_mcu <= mcu_data_out;
	if (mcu_sys_strobe) begin n_sys <= n_sys + 1'd1;
		if (mcu_start) begin c_sys <= mcu_data_out; if (mcu_data_out == 8'd0) n_stat <= n_stat + 1'd1; if (mcu_data_out == 8'd8) n_menu <= n_menu + 1'd1; end end
	if (mcu_hid_strobe) begin n_hid <= n_hid + 1'd1; if (mcu_start) c_hid <= mcu_data_out; end
	if (mcu_osd_strobe) begin n_osd <= n_osd + 1'd1; if (mcu_start) c_osd <= mcu_data_out; end
	if (mcu_sdc_strobe) begin n_sdc <= n_sdc + 1'd1; if (mcu_start) c_sdc <= mcu_data_out; end
end
// SD line diagnostics (card never leaves init in v8: card_stat=2, card_type=0): which init states were visited, SD clock edges, CMD falling edges, line levels seen
reg [15:0] stat_seen = 16'h0001; reg [3:0] stat_d = 0; reg [15:0] n_statchg = 0; reg [31:0] n_sdclk = 0, n_cmdfall = 0; reg sdclk_d = 0, cmd_d = 1;
reg cmd_lo_seen = 0, cmd_hi_seen = 0; reg [3:0] dat_lo_seen = 0, dat_hi_seen = 0;
always @(posedge clk_lo) begin
	stat_d <= dbg_cs; stat_seen[dbg_cs] <= 1'b1; if (stat_d != dbg_cs) n_statchg <= n_statchg + 1'd1;
	sdclk_d <= sd_clk; if (sd_clk & ~sdclk_d) n_sdclk <= n_sdclk + 1'd1;
	cmd_d <= sdcmd_i; if (~sdcmd_i & cmd_d) n_cmdfall <= n_cmdfall + 1'd1;
	if (sdcmd_i) cmd_hi_seen <= 1'b1; else cmd_lo_seen <= 1'b1;
	dat_hi_seen <= dat_hi_seen | sddat_i; dat_lo_seen <= dat_lo_seen | ~sddat_i;
end
`ifdef CPS1_BIG_PROBE
// CPU trace: last 16 distinct main-ROM word addresses (ring) and the first 8 after the game starts; RAM write statistics
reg [20:0] ring [0:15]; reg [3:0] ringp = 0; reg [20:0] first8 [0:7]; reg [3:0] firstn = 0; reg [20:0] ra_prev = 21'h1fffff; reg gr_d = 1;
reg [15:0] n_vram_wr = 0, n_wram_wr = 0, n_oth_wr = 0; reg [19:0] last_wr_addr = 0; reg [15:0] last_wr_data = 0; reg [1:0] last_wr_dsn = 0; reg we_d = 0;
always @(posedge clk_hi) begin
	gr_d <= game_rst;
	if (game_rst) begin firstn <= 0; ra_prev <= 21'h1fffff; end
	else if (d_main_cs && d_main_addr != ra_prev) begin
		ra_prev <= d_main_addr; ring[ringp] <= d_main_addr; ringp <= ringp + 1'd1;
		if (firstn < 8) begin first8[firstn[2:0]] <= d_main_addr; firstn <= firstn + 1'd1; end
	end
	we_d <= d_ram_we_u & d_ram_cs;
	if ((d_ram_we_u & d_ram_cs) & ~we_d) begin
		last_wr_addr <= d_ram_addr_u[20:1]; last_wr_data <= d_ram_din_u; last_wr_dsn <= d_ram_dsn_u;
		if (d_ram_addr_u[20:19] == 2'b00) n_vram_wr <= n_vram_wr + 1'd1; else if (d_ram_addr_u[19]) n_wram_wr <= n_wram_wr + 1'd1; else n_oth_wr <= n_oth_wr + 1'd1;
	end
end
`endif
// Sound probe (clk_lo domain): Z80 writes to YM2151 / OKI6295, latch reads, YM IRQs, audio levels
reg zfm_d = 0, zoki_d = 0, zlat_d = 0, zint_d = 1; reg [15:0] n_ymwr = 0, n_okiwr = 0, n_latrd = 0, n_latchg = 0, n_keyon = 0, n_irq = 0;
reg [7:0] ym_addr = 0, last_ym_a = 0, last_ym_d = 0, last_oki = 0, lat0_d = 0, lat1_d = 0; reg [31:0] n_mix_nz = 0;
reg [15:0] pk_fm = 0, pk_pcm = 0, pk_mixl = 0, pk_mixr = 0;
function [15:0] absv(input signed [15:0] v); absv = v[15] ? -v : v; endfunction
always @(posedge clk_lo) begin
	zfm_d <= z_fm_wr; zoki_d <= z_oki_wr; zlat_d <= z_lat_rd; zint_d <= z_int_n; lat0_d <= z_lat0; lat1_d <= z_lat1;
	if (z_fm_wr & ~zfm_d) begin
		n_ymwr <= n_ymwr + 1'd1;
		if (!z_fm_a0) ym_addr <= z_dout; else begin last_ym_a <= ym_addr; last_ym_d <= z_dout; if (ym_addr == 8'h08 && z_dout[6:3] != 4'd0) n_keyon <= n_keyon + 1'd1; end
	end
	if (z_oki_wr & ~zoki_d) begin n_okiwr <= n_okiwr + 1'd1; last_oki <= z_dout; end
	if (z_lat_rd & ~zlat_d) n_latrd <= n_latrd + 1'd1;
	if (z_lat0 != lat0_d || z_lat1 != lat1_d) n_latchg <= n_latchg + 1'd1;
	if (~z_int_n & zint_d) n_irq <= n_irq + 1'd1;
	if ((snd_l != 0) || (snd_r != 0)) n_mix_nz <= n_mix_nz + 1'd1;
	if (absv(z_fm_l) > pk_fm) pk_fm <= absv(z_fm_l);
	if (absv({{2{z_pcm[13]}}, z_pcm}) > pk_pcm) pk_pcm <= absv({{2{z_pcm[13]}}, z_pcm});
	if (absv(snd_l) > pk_mixl) pk_mixl <= absv(snd_l);
	if (absv(snd_r) > pk_mixr) pk_mixr <= absv(snd_r);
end
// Z80 bus trace (v15). Events are taken at the END of a memory read cycle (rd_n and mreq_n low -> end), using the
// address/data of the previous clock, so A and din are the settled values of that cycle.
//  zf: first 16 opcode fetches (M1) after each Z80 reset, zr: last 8 opcode fetches, zd: last 8 non-M1 reads,
//  zq: last 8 reads from the F000-FFFF page (YM2151 / OKI / latch / banks); entries are {din, A}.
reg [23:0] zf [0:15]; reg [4:0] zfn = 0; reg [23:0] zr [0:7]; reg [2:0] zrp = 0; reg [23:0] zd [0:7]; reg [2:0] zdp = 0; reg [23:0] zq [0:7]; reg [2:0] zqp = 0;
reg zrd_d = 0, zrst_d = 0, zm1_d = 1; reg [15:0] za_d = 0; reg [7:0] zdin_d = 0;
reg [31:0] n_m1 = 0, n_zwait = 0, n_rdf = 0, n_rdf001 = 0, n_rdf001_busy = 0; reg [15:0] n_zrst = 0;
wire z_rdact = ~z_rdn & ~z_mreqn;
always @(posedge clk_lo) begin
	zrd_d <= z_rdact; zrst_d <= z_rst; za_d <= z_a; zdin_d <= z_din; zm1_d <= z_m1n;
	if (z_rst & ~zrst_d) begin n_zrst <= n_zrst + 1'd1; zfn <= 0; end
	if (z_wait) n_zwait <= n_zwait + 1'd1;
	if (zrd_d & ~z_rdact & ~z_rst) begin
		if (~zm1_d) begin
			n_m1 <= n_m1 + 1'd1; zr[zrp] <= {zdin_d, za_d}; zrp <= zrp + 1'd1;
			if (!zfn[4]) begin zf[zfn[3:0]] <= {zdin_d, za_d}; zfn <= zfn + 1'd1; end
		end else begin
			zd[zdp] <= {zdin_d, za_d}; zdp <= zdp + 1'd1;
			if (za_d[15:12] == 4'hf) begin
				zq[zqp] <= {zdin_d, za_d}; zqp <= zqp + 1'd1; n_rdf <= n_rdf + 1'd1;
				if (za_d == 16'hf001) begin n_rdf001 <= n_rdf001 + 1'd1; if (zdin_d[7]) n_rdf001_busy <= n_rdf001_busy + 1'd1; end
			end
		end
	end
end
// clock-enable rate check: pulses per 40e6 clk_lo cycles (one second at 40 MHz), snapshot at the end of each window
reg [25:0] win = 0; reg [23:0] c_fm = 0, c_fm2 = 0, c_oki = 0, c_busy = 0, c_rst = 0, c_cpu = 0, s_fm = 0, s_fm2 = 0, s_oki = 0, s_busy = 0, s_rst = 0, s_cpu = 0; reg [7:0] n_win = 0;
always @(posedge clk_lo) begin
	if (win == 26'd39999999) begin
		win <= 0; n_win <= n_win + 1'd1; s_fm <= c_fm; s_fm2 <= c_fm2; s_oki <= c_oki; s_busy <= c_busy; s_rst <= c_rst; s_cpu <= c_cpu;
		c_fm <= 0; c_fm2 <= 0; c_oki <= 0; c_busy <= 0; c_rst <= 0; c_cpu <= 0;
	end else begin
		win <= win + 1'd1;
		if (z_cen_fm) c_fm <= c_fm + 1'd1;
		if (z_cen_fm2) c_fm2 <= c_fm2 + 1'd1;
		if (z_cen_oki) c_oki <= c_oki + 1'd1;
		if (z_fmdout[7]) c_busy <= c_busy + 1'd1;
		if (z_rst) c_rst <= c_rst + 1'd1;
		if (z_rdact & ~zrd_d) c_cpu <= c_cpu + 1'd1;   // memory reads started per window
	end
end
// OSD latency probe: ms from the first HID strobe after the OSD was closed to the OSD switching on, enable events, OSD bytes since the last enable
reg [15:0] ms_cnt = 0; reg [15:0] t_hid0 = 0, dt_ms = 0, dt_max = 0, n_en = 0; reg [15:0] cyc_ms = 0; reg hid_armed = 1, osd_vis_d = 0; reg [15:0] n_osd_en = 0;
always @(posedge clk_lo) begin
	cyc_ms <= (cyc_ms == 16'd39999) ? 16'd0 : cyc_ms + 1'd1;
	if (cyc_ms == 16'd39999) ms_cnt <= ms_cnt + 1'd1;
	osd_vis_d <= osd_vis;
	if (mcu_hid_strobe && hid_armed && !osd_vis) begin t_hid0 <= ms_cnt; hid_armed <= 1'b0; end
	if (osd_vis && !osd_vis_d) begin dt_ms <= ms_cnt - t_hid0; if ((ms_cnt - t_hid0) > dt_max) dt_max <= ms_cnt - t_hid0; n_en <= n_en + 1'd1; n_osd_en <= n_osd; end
	if (!osd_vis && osd_vis_d) hid_armed <= 1'b1;
end
reg [31:0] n_rombytes = 0, last_size = 0; reg [15:0] n_sel = 0, n_acc = 0;
always @(posedge clk_lo) begin
	if (rom_selection_strobe) begin n_sel <= n_sel + 1'd1; last_size <= sd_img_size[31:0]; end
	if (rom_accepted) n_acc <= n_acc + 1'd1;
	if (rom_data_strobe) n_rombytes <= n_rombytes + 1'd1;
end
wire [31:0] dbg_flags = {12'h0, d_hold, init, dwnld_busy, ioctl_downl, spi_csn, spi_irqn, spi_dir, pll_locked, vid_locked, sys_resetn, loaded, loading,
	rom_accepted, rom_data_available, game_rst, rst_mem, LVBL, LHBL, VS, HS};
`ifdef CPS1_BIG_PROBE
jtag_dbg #(.W(32*60)) dbg (.data({{16'h0, v_vstarts}, {14'h0, v_q_or}, {8'h0, v_rgb_or}, v_nz_last, {n_oth_wr, n_wram_wr}, {n_vram_wr, 16'h0}, {last_wr_dsn, 12'h0, last_wr_addr[17:0]}, {16'h0, last_wr_data},
	{11'h0, ring[0]}, {11'h0, ring[1]}, {11'h0, ring[2]}, {11'h0, ring[3]}, {11'h0, ring[4]}, {11'h0, ring[5]}, {11'h0, ring[6]}, {11'h0, ring[7]},
	{11'h0, ring[8]}, {11'h0, ring[9]}, {11'h0, ring[10]}, {11'h0, ring[11]}, {11'h0, ring[12]}, {11'h0, ring[13]}, {11'h0, ring[14]}, {11'h0, ring[15]}, {28'h0, ringp},
	{11'h0, first8[0]}, {11'h0, first8[1]}, {11'h0, first8[2]}, {11'h0, first8[3]}, {11'h0, first8[4]}, {11'h0, first8[5]}, {11'h0, first8[6]}, {11'h0, first8[7]}, n_cmdfall, n_sdclk, {stat_seen[15:0], n_statchg}, {16'h0, 6'h0, cmd_hi_seen, cmd_lo_seen, dat_hi_seen, dat_lo_seen}, {24'h0, last_mcu}, {c_sys, c_hid, c_osd, c_sdc}, {dbg_seen, dbg_sub, dbg_cs, dbg_ct, 2'b0}, {n_menu, n_stat}, {n_sdc, n_osd}, {n_hid, n_sys}, {n_csn, n_start}, obj_last, {sb3, sb2, sb1, sb0}, mv3, mv2, mv1, mv0, dbg_flags, 5'b0, ioctl_addr, n_frames, n_sel, n_acc, last_size, n_rombytes, n_main, n_mainok, 11'b0, last_main, n_ram, n_scr, n_snd, n_pcm, n_objok, n_rdy, 32'hC9510001}));
`else
`ifdef CPS1_TRACE_PROBE
jtag_dbg #(.W(32*(37+1+1+1+8+16+16+11))) dbg (.data({{8'h0, zq[0]}, {8'h0, zq[1]}, {8'h0, zq[2]}, {8'h0, zq[3]}, {8'h0, zq[4]}, {8'h0, zq[5]}, {8'h0, zq[6]}, {8'h0, zq[7]}, {8'h0, zd[0]}, {8'h0, zd[1]}, {8'h0, zd[2]}, {8'h0, zd[3]}, {8'h0, zd[4]}, {8'h0, zd[5]}, {8'h0, zd[6]}, {8'h0, zd[7]}, {8'h0, zr[0]}, {8'h0, zr[1]}, {8'h0, zr[2]}, {8'h0, zr[3]}, {8'h0, zr[4]}, {8'h0, zr[5]}, {8'h0, zr[6]}, {8'h0, zr[7]}, {8'h0, zf[0]}, {8'h0, zf[1]}, {8'h0, zf[2]}, {8'h0, zf[3]}, {8'h0, zf[4]}, {8'h0, zf[5]}, {8'h0, zf[6]}, {8'h0, zf[7]}, {8'h0, zf[8]}, {8'h0, zf[9]}, {8'h0, zf[10]}, {8'h0, zf[11]}, {8'h0, zf[12]}, {8'h0, zf[13]}, {8'h0, zf[14]}, {8'h0, zf[15]}, {8'h0, s_fm}, {8'h0, s_fm2}, {8'h0, s_oki}, {8'h0, s_busy}, {8'h0, s_rst}, {8'h0, s_cpu}, {n_win, 24'h0}, {z_fmdout, z_okidout, 8'h0, 3'b0, z_rst, z_int_n, z_rdn, z_mreqn, z_m1n}, n_rdf, n_rdf001, n_rdf001_busy, n_zwait, n_m1, {13'h0, zrp, n_zrst}, v_pkt, v_aticks, {v_pk_l, v_pk_r}, {pk_mixl, pk_mixr}, {pk_fm, pk_pcm}, n_mix_nz, {last_ym_a, last_ym_d, last_oki, z_lat0}, {n_keyon, n_irq}, {n_latrd, n_latchg}, {n_ymwr, n_okiwr}, n_cmdfall, n_sdclk, {stat_seen[15:0], n_statchg}, {16'h0, 6'h0, cmd_hi_seen, cmd_lo_seen, dat_hi_seen, dat_lo_seen}, {24'h0, last_mcu}, {c_sys, c_hid, c_osd, c_sdc}, {dbg_seen, dbg_sub, dbg_cs, dbg_ct, 2'b0}, {n_menu, n_stat}, {n_sdc, n_osd}, {n_hid, n_sys}, {n_csn, n_start}, obj_last, {sb3, sb2, sb1, sb0}, mv3, mv2, mv1, mv0, dbg_flags, 5'b0, ioctl_addr, n_frames, n_sel, n_acc, last_size, n_rombytes, n_main, n_mainok, 11'b0, last_main, n_ram, n_scr, n_snd, n_pcm, n_objok, n_rdy, 32'hC9510001}));

`else
jtag_dbg #(.W(32*(37+14))) dbg (.data({{n_en, dt_ms}, {16'h0, n_osd - n_osd_en}, v_tim0, v_tim1, v_tim2, v_ser, {16'h0, v_txrel}, n_rdf, n_rdf001_busy, n_rdf001, {z_fmdout, z_okidout, 8'h0, 3'b0, z_rst, z_int_n, z_rdn, z_mreqn, z_m1n}, {8'h0, s_busy}, {8'h0, s_fm}, {16'h0, n_zrst}, v_pkt, v_aticks, {v_pk_l, v_pk_r}, {pk_mixl, pk_mixr}, {pk_fm, pk_pcm}, n_mix_nz, {last_ym_a, last_ym_d, last_oki, z_lat0}, {n_keyon, n_irq}, {n_latrd, n_latchg}, {n_ymwr, n_okiwr}, n_cmdfall, n_sdclk, {stat_seen[15:0], n_statchg}, {16'h0, 6'h0, cmd_hi_seen, cmd_lo_seen, dat_hi_seen, dat_lo_seen}, {24'h0, last_mcu}, {c_sys, c_hid, c_osd, c_sdc}, {dbg_seen, dbg_sub, dbg_cs, dbg_ct, 2'b0}, {n_menu, n_stat}, {n_sdc, n_osd}, {n_hid, n_sys}, {n_csn, n_start}, obj_last, {sb3, sb2, sb1, sb0}, mv3, mv2, mv1, mv0, dbg_flags, 5'b0, ioctl_addr, n_frames, n_sel, n_acc, last_size, n_rombytes, n_main, n_mainok, 11'b0, last_main, n_ram, n_scr, n_snd, n_pcm, n_objok, n_rdy, 32'hC9510001}));
`endif
`endif
endmodule
