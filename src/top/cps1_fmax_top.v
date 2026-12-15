// SPDX-License-Identifier: GPL-3.0-or-later
// Phase 2A: Fmax / utilisation experiment top. CPS1 core + SDRAM controller + PLL, with LFSR
// stimulus on the download and control inputs and a registered reduction on the outputs so
// that nothing is optimised away. No video/audio/companion yet.
module cps1_fmax_top(
    input         clk,           // 50 MHz
    output [4:0]  leds,
    inout  [15:0] IO_sdram_dq,
    output [12:0] O_sdram_addr,
    output [ 1:0] O_sdram_ba,
    output [ 1:0] O_sdram_dqm,
    output        O_sdram_cs_n, O_sdram_cke, O_sdram_clk, O_sdram_wen_n, O_sdram_cas_n, O_sdram_ras_n
);
wire clk80, clk40, locked;
pll_cps1 u_pll(.clk50(clk), .clk80(clk80), .clk40(clk40), .clkdq(), .locked(locked));

// SDRAM clock = inverted controller clock through the I/O DDR cell (as the working 68KHero/PCEHero ports)
ODDRX1F ddr_sdramclk(.D0(1'b0), .D1(1'b1), .Q(O_sdram_clk), .SCLK(clk80), .RST(1'b0));

reg [7:0] rcnt = 0;
reg       rst = 1;
always @(posedge clk80) begin
    if( !locked ) begin rcnt <= 0; rst <= 1; end
    else if( rcnt != 8'hff ) rcnt <= rcnt + 1'd1;
    else rst <= 0;
end

// pixel clock enables: 8 MHz = clk80/10, pxl2 = 16 MHz = clk80/5 (pxl_cen coincides with every other pxl2_cen)
`ifdef CPS1_CLK72
localparam [3:0] PXL_DIV = 4'd8, PXL_MID = 4'd4;
`elsif CPS1_CLK96
localparam [3:0] PXL_DIV = 4'd11, PXL_MID = 4'd6;
`else
localparam [3:0] PXL_DIV = 4'd9,  PXL_MID = 4'd5;
`endif
reg [3:0] pc = 0;
always @(posedge clk80) pc <= (pc==PXL_DIV) ? 4'd0 : pc + 1'd1;
wire pxl_cen  = pc==4'd0;
wire pxl2_cen = pc==4'd0 || pc==PXL_MID;

// stimulus
reg [31:0] lfsr = 32'h1234abcd;
always @(posedge clk80) lfsr <= {lfsr[30:0], lfsr[31]^lfsr[21]^lfsr[1]^lfsr[0]};
reg [25:0] ia = 0; reg [7:0] id = 0; reg iw = 0;
always @(posedge clk80) begin
    iw <= lfsr[3:0]==0;
    if( iw ) ia <= ia + 1'd1;
    id <= lfsr[15:8];
end

wire [7:0] red, green, blue;
wire LHBL, LVBL, HS, VS;
wire signed [15:0] snd_l, snd_r;
wire [7:0] ioctl_din;
wire dwnld_busy, init;
wire sdram_dqml, sdram_dqmh;

cps1_core u_core(
    .rst(rst), .game_rst(1'b0), .clk(clk80), .clk_cpu(clk40), .clk_dq(clk80), .pxl_cen(pxl_cen), .pxl2_cen(pxl2_cen),
    .red(red), .green(green), .blue(blue), .LHBL(LHBL), .LVBL(LVBL), .HS(HS), .VS(VS),
    .snd_l(snd_l), .snd_r(snd_r),
    .cab_1p(lfsr[19:16]), .coin(lfsr[23:20]),
    .joystick1(lfsr[9:0]), .joystick2(lfsr[19:10]),
    .service(lfsr[24]), .dip_pause(1'b1), .dip_test(lfsr[25]),
    .dipsw(32'hffff_ffff ^ {lfsr[31:28], 28'd0}),
    .ioctl_rom(ia[25]), .ioctl_addr(ia), .ioctl_dout(id), .ioctl_wr(iw), .ioctl_din(ioctl_din),
    .ioctl_ram(1'b0), .dwnld_busy(dwnld_busy), .init(init),
    .dbg_main_cs(), .dbg_main_ok(), .dbg_ram_cs(), .dbg_scr_cs(), .dbg_snd_cs(), .dbg_pcm_cs(), .dbg_obj_ok(), .dbg_hold_rst(), .dbg_main_addr(), .dbg_snd_data(), .dbg_snd_addr(), .dbg_snd_ok(), .dbg_obj_data(), .dbg_ram_addr(), .dbg_ram_we(), .dbg_ram_ok(), .dbg_ram_din(), .dbg_ram_data(), .dbg_ram_dsn(), .dbg_main_data(),
    .sdram_dq(IO_sdram_dq), .sdram_a(O_sdram_addr), .sdram_dqml(sdram_dqml), .sdram_dqmh(sdram_dqmh),
    .sdram_ba(O_sdram_ba), .sdram_nwe(O_sdram_wen_n), .sdram_ncas(O_sdram_cas_n), .sdram_nras(O_sdram_ras_n),
    .sdram_ncs(O_sdram_cs_n), .sdram_cke(O_sdram_cke)
);
assign O_sdram_dqm = {sdram_dqmh, sdram_dqml};

reg [4:0] r;
always @(posedge clk80) begin
    r[0] <= ^{red,green,blue,HS,VS,LHBL,LVBL};
    r[1] <= ^snd_l;
    r[2] <= ^snd_r;
    r[3] <= dwnld_busy ^ (^ioctl_din);
    r[4] <= init;
end
assign leds = r;
endmodule
