// SPDX-License-Identifier: GPL-3.0-or-later
// CPS1 core shell for the ECP5 port: jtcps1_game (jtcores) + hand-written memory wrapper.
// The slot layout follows cores/cps1/cfg/sdram.yaml (CPS1, ROMCACHE) and the generated
// jtcps1_game_sdram.v of jtframe (hdl/inc/game_sdram.v template, jtcores 63c5164, GPL-3.0-or-later,
// Copyright Jose Tejada Gomez). Clock plan: clk = SDRAM/video clock (80 MHz), clk_cpu = clk/2 (40 MHz).
`ifndef CPS1_TAG_RAM
`define CPS1_TAG_RAM 1
`endif
`ifdef CPS1_CLK72
`define CPS1_CLKCPU_KHZ 36000
`define CPS1_RFSH_N 4607
`elsif CPS1_CLK96
`define CPS1_CLKCPU_KHZ 48000
`define CPS1_RFSH_N 6143
`else
`define CPS1_CLKCPU_KHZ 40000
`define CPS1_RFSH_N 5119
`endif
module cps1_core #(parameter CLKCPU_KHZ=`CPS1_CLKCPU_KHZ)(
    input         rst,           // async-ish reset, synchronised outside
    input         game_rst,      // extra reset for the game only (not for the SDRAM controller), e.g. while not loaded
    input         clk,           // 80 MHz
    input         clk_cpu,       // 40 MHz, same PLL, rising edges aligned with clk
    input         clk_dq,        // SDRAM read-data capture clock: clk, or clk delayed by a few ns (selectable sampling phase)
    input         pxl_cen, pxl2_cen,
    // video
    output [7:0]  red, green, blue,
    output        LHBL, LVBL, HS, VS,
    // audio
    output signed [15:0] snd_l, snd_r,
    input         [5:0]  vol_main, vol_fm, vol_oki,   // mixer gains (OSD): 0..32, 16 = unity
    // player controls
    input  [ 3:0] cab_1p, coin,
    input  [ 9:0] joystick1, joystick2,
    input         service, dip_pause, dip_test,
    input  [31:0] dipsw,
    // download (byte stream, like MiSTer ioctl)
    input         ioctl_rom,
    input  [25:0] ioctl_addr,
    input  [ 7:0] ioctl_dout,
    input         ioctl_wr,
    output [ 7:0] ioctl_din,
    input         ioctl_ram,
    output        dwnld_busy,
    output        dwnld_we,         // a download byte is still waiting for its SDRAM write (flow control of the direct SD loader)
    output        init,
    // debug taps
    output        dbg_main_cs, dbg_main_ok, dbg_ram_cs, dbg_scr_cs, dbg_snd_cs, dbg_pcm_cs, dbg_obj_ok, dbg_pcm_ok, dbg_ba_rdy, dbg_hold_rst,
    output [21:1] dbg_main_addr,
    output [ 7:0] dbg_snd_data, output [18:0] dbg_snd_addr, output dbg_snd_ok, output [31:0] dbg_obj_data,
`ifdef VERILATOR
    output [15:0] dbgz_a, output dbgz_m1n, dbgz_fm_wr, dbgz_oki_wr, dbgz_rom_cs, dbgz_rom_ok, output [7:0] dbgz_lat0, dbgz_lat1,
`endif
    output dbg_fm_wr, dbg_fm_a0, dbg_oki_wr, dbg_latch_rd, dbg_int_n, output [7:0] dbg_z80_dout, dbg_lat0, dbg_lat1,
    output dbg_m1_n, dbg_z80_rst, dbg_rom_wait, output [15:0] dbg_z80_a, output [7:0] dbg_z80_din,
    output dbg_rd_n, dbg_mreq_n, output [7:0] dbg_fm_dout, dbg_oki_dout, output dbg_cen_fm, dbg_cen_fm2, dbg_cen_oki,
    output signed [15:0] dbg_fm_l, dbg_fm_r, output signed [13:0] dbg_pcm,
    output [20:1] dbg_ram_addr, output dbg_ram_we, output dbg_ram_ok, output [15:0] dbg_ram_din, dbg_ram_data, output [1:0] dbg_ram_dsn, output [15:0] dbg_main_data,
    // SDRAM pins
`ifdef SDRAM_SPLIT
    input  [15:0] sdram_dq,          // pad read-back (TRELLIS_IO in the top)
    output [15:0] sdram_din,         // data to drive
    output        sdram_dq_oe,       // drive enable
`elsif VERILATOR
    input  [15:0] sdram_dq,          // simulation: the C++ SDRAM model drives it, sdram_din carries the written data
    output [15:0] sdram_din,
`else
    inout  [15:0] sdram_dq,
`endif
    output [12:0] sdram_a,
    output        sdram_dqml, sdram_dqmh,
    output [ 1:0] sdram_ba,
    output        sdram_nwe, sdram_ncas, sdram_nras, sdram_ncs, sdram_cke
);

localparam SDRAMW = 23;
localparam [22:0] RAM_OFFSET = 23'h20_0000,
                  SND_OFFSET = 23'h38_0000;

// ---------------- clock enables of the 40 MHz domain ----------------
wire cen_fm, cen_fm2, cen_oki;
wire [1:0] unused_cb;
jtframe_frac_cen #(.W(2),.WC(16)) u_cenfm(
    .rst(rst), .clk(clk_cpu),
    .n(16'd3579), .m(16'(CLKCPU_KHZ)),      // 3.579 MHz (3.579545 within 0.01%)
    .cen({cen_fm2, cen_fm}), .cenb(unused_cb)
);
wire [1:0] oki2;
jtframe_frac_cen #(.W(2),.WC(16)) u_cenoki(
    .rst(rst), .clk(clk_cpu),
    .n(16'd1000), .m(16'(CLKCPU_KHZ)),
    .cen(oki2), .cenb()
);
assign cen_oki = oki2[0];

// ---------------- game ----------------
wire [ 7:0] debug_view;
wire [ 7:0] pcb_unused;
wire signed [15:0] fm_l, fm_r;
wire signed [13:0] pcm;
wire        [ 1:0] pcm_rcen;

wire [15:0] ram_data, vram_data, main_data;
wire [ 7:0] snd_data, pcm_data;
wire [31:0] obj_data, scr_data, star0_data, star1_data;
wire        ram_cs, ram_ok, vram_cs, vram_ok, main_cs, main_ok, snd_cs, snd_ok, pcm_cs, pcm_ok;
wire        obj_ok, scr_cs, scr_ok, star0_cs, star0_ok, star1_cs, star1_ok;
wire [20:1] ram_addr;  wire [17:1] vram_addr; wire [21:1] main_addr; wire [18:0] snd_addr; wire [17:0] pcm_addr;
wire [22:2] obj_addr, scr_addr, star0_addr, star1_addr;
wire        ram_we; wire [15:0] ram_din; wire [1:0] ram_dsn;

wire        prom_we, header, prog_we, hold_rst;
wire [ 1:0] prog_ba;
wire [21:0] raw_addr;
wire [15:0] raw_data;
wire [ 1:0] prog_mask;

reg  [3:0] rst_cpu_sr, rst_sr;
always @(posedge clk_cpu) rst_cpu_sr <= {rst_cpu_sr[2:0], rst | game_rst | hold_rst | init | dwnld_busy};
always @(posedge clk)     rst_sr     <= {rst_sr[2:0],     rst | game_rst | hold_rst | init | dwnld_busy};
wire rst_h = rst_sr[3], rst48_h = rst_cpu_sr[3];
// slots (and their RAM erase) are reset like jtframe's game_rst: system reset, game reset, SDRAM init and download; NOT hold_rst (it is the erase-busy flag)
reg [3:0] slot_rst_sr = 4'hf;
always @(posedge clk) slot_rst_sr <= {slot_rst_sr[2:0], rst | game_rst | init | dwnld_busy};
wire slot_rst = slot_rst_sr[3];

jtcps1_game u_game(
    .rst        ( rst_h     ),
    .clk        ( clk       ),
    .rst24      ( rst48_h   ),
    .clk24      ( clk_cpu   ),     // unused by CPS1
    .rst48      ( rst48_h   ),
    .clk48      ( clk_cpu   ),
    .rst96      ( rst_h     ),
    .clk96      ( clk       ),
    .pxl2_cen   ( pxl2_cen  ),
    .pxl_cen    ( pxl_cen   ),
    .red        ( red       ), .green( green ), .blue( blue ),
    .LHBL       ( LHBL      ), .LVBL ( LVBL  ), .HS( HS ), .VS( VS ),
    .cab_1p     ( cab_1p    ), .coin ( coin  ),
    .joystick1  ( joystick1 ), .joystick2( joystick2 ), .joystick3( 10'd0 ), .joystick4( 10'd0 ),
    .dial_x     ( 2'd0      ), .dial_y( 2'd0 ),
    .joyana_l1  ( 16'd0 ), .joyana_l2( 16'd0 ), .joyana_l3( 16'd0 ), .joyana_l4( 16'd0 ),
    .joyana_r1  ( 16'd0 ), .joyana_r2( 16'd0 ), .joyana_r3( 16'd0 ), .joyana_r4( 16'd0 ),
    .snd_en     ( 6'h3f     ), .snd_vol( 8'hff ),
    .status     ( 32'd0     ), .dipsw( dipsw ),
    .dip_pause  ( dip_pause ), .dip_test( dip_test ), .service( service ), .tilt( 1'b1 ),
    .dip_flip   (           ),
    .dip_fxlevel( 2'd2      ),
    .gfx_en     ( 4'hf      ),
    .debug_bus  ( 8'd0      ), .debug_view( debug_view ),
    .dbg_fm_wr(dbg_fm_wr), .dbg_fm_a0(dbg_fm_a0), .dbg_oki_wr(dbg_oki_wr), .dbg_latch_rd(dbg_latch_rd), .dbg_int_n(dbg_int_n), .dbg_z80_dout(dbg_z80_dout), .dbg_lat0(dbg_lat0), .dbg_lat1(dbg_lat1),
    .dbg_m1_n(dbg_m1_n), .dbg_z80_rst(dbg_z80_rst), .dbg_rom_wait(dbg_rom_wait), .dbg_z80_a(dbg_z80_a), .dbg_z80_din(dbg_z80_din), .dbg_rd_n(dbg_rd_n), .dbg_mreq_n(dbg_mreq_n), .dbg_fm_dout(dbg_fm_dout), .dbg_oki_dout(dbg_oki_dout),
    .cen_fm     ( cen_fm    ), .cen_fm2( cen_fm2 ), .cen_oki( cen_oki ),
    .fm_l       ( fm_l      ), .fm_r( fm_r ), .pcm( pcm ), .pcm_rcen( pcm_rcen ),
    .prog_addr  ( raw_addr  ), .prog_data( raw_data[7:0] ), .prog_we( prog_we ), .prog_ba( prog_ba ),
    .ioctl_addr ( ioctl_addr), .prom_we( 1'b0 ), .header( header ),
    .ioctl_wr   ( ioctl_wr  ), .ioctl_din( ioctl_din ), .ioctl_dout( ioctl_dout ),
    .ioctl_ram  ( ioctl_ram ), .ioctl_cart( 1'b0 ),
    .ram_data( ram_data ), .ram_cs( ram_cs ), .ram_addr( ram_addr ), .ram_we( ram_we ),
    .ram_din( ram_din ), .ram_dsn( ram_dsn ), .ram_ok( ram_ok ),
    .vram_data( vram_data ), .vram_cs( vram_cs ), .vram_addr( vram_addr ), .vram_ok( vram_ok ),
    .main_data( main_data ), .main_cs( main_cs ), .main_addr( main_addr ), .main_ok( main_ok ),
    .snd_data( snd_data ), .snd_cs( snd_cs ), .snd_addr( snd_addr ), .snd_ok( snd_ok ),
    .pcm_data( pcm_data ), .pcm_cs( pcm_cs ), .pcm_addr( pcm_addr ), .pcm_ok( pcm_ok ),
    .obj_data( obj_data ), .obj_addr( obj_addr ), .obj_ok( obj_ok ),
    .scr_data( scr_data ), .scr_cs( scr_cs ), .scr_addr( scr_addr ), .scr_ok( scr_ok ),
    .star0_data( star0_data ), .star0_cs( star0_cs ), .star0_addr( star0_addr ), .star0_ok( star0_ok ),
    .star1_data( star1_data ), .star1_cs( star1_cs ), .star1_addr( star1_addr ), .star1_ok( star1_ok )
);

// ---------------- simplified audio mix (instead of jtframe_rcmix): cps1_mix.v ----------------
assign dbg_cen_fm = cen_fm, dbg_cen_fm2 = cen_fm2, dbg_cen_oki = cen_oki;
assign dbg_fm_l = fm_l, dbg_fm_r = fm_r, dbg_pcm = pcm;
cps1_mix mix (.clk(clk), .fm_l(fm_l), .fm_r(fm_r), .pcm(pcm), .vol_main(vol_main), .vol_fm(vol_fm), .vol_oki(vol_oki), .snd_l(snd_l), .snd_r(snd_r));

// ---------------- download ----------------
// BALUT_MAP: header table = [audiocpu, oki, gfx] start offsets (1 kB units, reverse byte order).
// main -> bank0 @0 ; audiocpu -> bank0 @SND_OFFSET ; oki -> bank1 @0 ; gfx -> bank3 @0
wire        prog_rd;
wire        prog_ack, prog_dst, prog_dok, prog_rdy;
wire [ 7:0] pcb_id_unused;

jtframe_dwnld #(
    .SDRAMW     ( SDRAMW        ),
    .HEADER     ( 64            ),
    .BALUT      ( 1             ),
    .BALUT_LEN  ( 3             ),
    .LUTSH      ( 10            ),
    .BALUT_REVERSE( 1           ),
    .BALUT_MAP  ( 1             ),
    //            entry2=gfx:3  entry1=oki:1  entry0=audiocpu:0
    .BALUT_BA   ( { 3'd0,3'd0,3'd0,3'd0,3'd0,3'd3,3'd1,3'd0 } ),
    .BALUT_OFS  ( { 27'd0,27'd0,27'd0,27'd0,27'd0,27'd0,27'd0, 27'(SND_OFFSET<<1) } ),
    .BALUT_PROM ( 8'h00         ),
    .BALUT_ILV  ( 0             ),
    .SWAB       ( 1             )
) u_dwnld(
    .clk          ( clk              ),
    .ioctl_rom    ( ioctl_rom        ),
    .ioctl_addr   ( {1'b0, ioctl_addr} ),
    .ioctl_dout   ( ioctl_dout       ),
    .ioctl_wr     ( ioctl_wr         ),
    .gfx4_en      ( 1'b0 ), .gfx8_en( 1'b0 ), .gfx16_en( 1'b0 ), .gfx16b_en( 1'b0 ), .gfx16c_en( 1'b0 ),
    .prog_addr    ( raw_addr         ),
    .prog_data    ( raw_data         ),
    .prog_mask    ( prog_mask        ),
    .prog_we      ( prog_we          ),
    .prog_rd      ( prog_rd          ),
    .prog_ba      ( prog_ba          ),
    .prom_we      ( prom_we          ),
    .header       ( header           ),
    .sdram_ack    ( prog_ack         )
);
assign dwnld_busy = ioctl_rom | prom_we | prog_we;
assign dwnld_we   = prog_we;

// ---------------- SDRAM slots ----------------
wire [21:0] ba0_addr, ba1_addr, ba2_addr, ba3_addr;
wire [15:0] ba0_din, ba1_din, ba2_din, ba3_din;
wire [ 1:0] ba0_dsn, ba1_dsn, ba2_dsn, ba3_dsn;
wire [ 3:0] ba_rd, ba_wr, ba_ack, ba_dst, ba_dok, ba_rdy;
wire [15:0] data_read;

`ifdef VERILATOR
assign dbgz_a=u_game.u_sound.A, dbgz_m1n=u_game.u_sound.m1_n, dbgz_fm_wr=u_game.u_sound.fm_cs & ~u_game.u_sound.WRn, dbgz_oki_wr=~u_game.u_sound.oki_wrn,
       dbgz_rom_cs=u_game.u_sound.rom_cs, dbgz_rom_ok=u_game.u_sound.rom_ok, dbgz_lat0=u_game.snd_latch0, dbgz_lat1=u_game.snd_latch1;
`endif
assign dbg_snd_data=snd_data, dbg_snd_addr=snd_addr, dbg_snd_ok=snd_ok, dbg_obj_data=obj_data;
assign dbg_ram_addr=ram_addr, dbg_ram_we=ram_we, dbg_ram_ok=ram_ok, dbg_ram_din=ram_din, dbg_ram_data=ram_data, dbg_ram_dsn=ram_dsn, dbg_main_data=main_data;
assign dbg_main_cs=main_cs, dbg_main_ok=main_ok, dbg_ram_cs=ram_cs, dbg_scr_cs=scr_cs, dbg_snd_cs=snd_cs, dbg_pcm_cs=pcm_cs, dbg_obj_ok=obj_ok, dbg_pcm_ok=pcm_ok, dbg_ba_rdy=|ba_rdy, dbg_hold_rst=hold_rst, dbg_main_addr=main_addr;

jtframe_ram1_4slots #(
    .SDRAMW(SDRAMW-1), .TAG_RAM(`CPS1_TAG_RAM),
    .SLOT0_AW(20), .SLOT0_DW(16),
    .SLOT1_OFFSET(RAM_OFFSET[SDRAMW-2:0]), .SLOT1_LATCH(1), .SLOT1_AW(17), .SLOT1_DW(16),
    .SLOT2_LATCH(1), .CACHE2_SIZE(2048), .CACHE2_LARGE(1), .SLOT2_AW(21), .SLOT2_DW(16),
    .SLOT3_OFFSET(SND_OFFSET[SDRAMW-2:0]), .CACHE3_SIZE(1024), .CACHE3_LARGE(1), .SLOT3_AW(19), .SLOT3_DW(8)
    ,.SLOT1_DOUBLE(1), .SLOT2_DOUBLE(1), .SLOT3_DOUBLE(1)
    ,.SLOT1_BURSTLEN(64), .SLOT2_BURSTLEN(64), .SLOT3_BURSTLEN(64)
) u_bank0(
    .rst         ( slot_rst   ),
    .clk         ( clk        ),
    .slot0_addr  ( ram_addr   ),
    .slot1_addr  ( vram_addr  ),
    .slot2_addr  ( main_addr  ),
    .slot3_addr  ( snd_addr   ),
    .hold_rst    ( hold_rst   ),
    .slot0_wen   ( ram_we     ),
    .slot0_din   ( ram_din    ),
    .slot0_wrmask( ram_dsn    ),
    .slot0_offset( RAM_OFFSET[SDRAMW-2:0] ),
    .slot1_clr   ( 1'b0 ), .slot2_clr( 1'b0 ), .slot3_clr( 1'b0 ),
    .slot0_dout  ( ram_data   ), .slot1_dout( vram_data ), .slot2_dout( main_data ), .slot3_dout( snd_data ),
    .slot0_cs    ( ram_cs     ), .slot1_cs( vram_cs ), .slot2_cs( main_cs ), .slot3_cs( snd_cs ),
    .slot0_ok    ( ram_ok     ), .slot1_ok( vram_ok ), .slot2_ok( main_ok ), .slot3_ok( snd_ok ),
    .sdram_ack   ( ba_ack[0]  ),
    .sdram_rd    ( ba_rd[0]   ),
    .sdram_addr  ( ba0_addr   ),
    .sdram_wr    ( ba_wr[0]   ),
    .sdram_wrmask( ba0_dsn    ),
    .data_write  ( ba0_din    ),
    .data_dst    ( ba_dst[0]  ),
    .data_rdy    ( ba_rdy[0]  ),
    .data_read   ( data_read  )
);

jtframe_rom_1slot #(
    .SDRAMW(SDRAMW-1), .TAG_RAM(`CPS1_TAG_RAM), .SLOT0_AW(18), .SLOT0_DW(8),
    .SLOT0_DOUBLE(1), .SLOT0_BURSTLEN(64)
) u_bank1(
    .rst         ( slot_rst   ),
    .clk         ( clk        ),
    .slot0_addr  ( pcm_addr   ),
    .slot0_dout  ( pcm_data   ),
    .slot0_cs    ( pcm_cs     ),
    .slot0_ok    ( pcm_ok     ),
    .sdram_ack   ( ba_ack[1]  ),
    .sdram_rd    ( ba_rd[1]   ),
    .sdram_addr  ( ba1_addr   ),
    .data_dst    ( ba_dst[1]  ),
    .data_rdy    ( ba_rdy[1]  ),
    .data_read   ( data_read  )
);
assign ba_wr[1] = 0, ba1_din = 0, ba1_dsn = 3;

assign ba2_addr = 0, ba_rd[2] = 0, ba_wr[2] = 0, ba2_dsn = 3, ba2_din = 0;

jtframe_rom_4slots #(
    .SDRAMW(SDRAMW-1), .TAG_RAM(`CPS1_TAG_RAM),
    .SLOT0_LATCH(1), .SLOT0_AW(22), .SLOT0_DW(32),
    .SLOT1_AW(22), .SLOT1_DW(32),
    .SLOT2_AW(22), .SLOT2_DW(32),
    .SLOT3_AW(22), .SLOT3_DW(32)
    ,.SLOT0_DOUBLE(1), .SLOT1_DOUBLE(1), .SLOT2_DOUBLE(1), .SLOT3_DOUBLE(1)
    ,.SLOT0_BURSTLEN(64), .SLOT1_BURSTLEN(64), .SLOT2_BURSTLEN(64), .SLOT3_BURSTLEN(64)
) u_bank3(
    .rst         ( slot_rst   ),
    .clk         ( clk        ),
    .slot0_addr  ( { obj_addr,   1'b0 } ),
    .slot1_addr  ( { scr_addr,   1'b0 } ),
    .slot2_addr  ( { star0_addr, 1'b0 } ),
    .slot3_addr  ( { star1_addr, 1'b0 } ),
    .slot0_dout  ( obj_data   ), .slot1_dout( scr_data ), .slot2_dout( star0_data ), .slot3_dout( star1_data ),
    .slot0_cs    ( 1'b1       ), .slot1_cs( scr_cs ), .slot2_cs( star0_cs ), .slot3_cs( star1_cs ),
    .slot0_ok    ( obj_ok     ), .slot1_ok( scr_ok ), .slot2_ok( star0_ok ), .slot3_ok( star1_ok ),
    .sdram_ack   ( ba_ack[3]  ),
    .sdram_rd    ( ba_rd[3]   ),
    .sdram_addr  ( ba3_addr   ),
    .data_dst    ( ba_dst[3]  ),
    .data_rdy    ( ba_rdy[3]  ),
    .data_read   ( data_read  )
);
assign ba_wr[3] = 0, ba3_din = 0, ba3_dsn = 3;

// One refresh burst (RFSHCNT=9 commands) every 64 us: 9 x (64 ms / 64 us) = 9000 >= 8192 rows.
reg [12:0] rfsh_cnt=0;
reg        rfsh=0;
always @(posedge clk) begin
    rfsh <= 0;
    if( rfsh_cnt >= 13'd`CPS1_RFSH_N ) begin rfsh_cnt <= 0; rfsh <= 1; end
    else rfsh_cnt <= rfsh_cnt + 13'd1;
end

`ifdef VERILATOR
wire [15:0] dq_w = sdram_dq;
`endif
jtframe_sdram64 #(
    .AW           ( SDRAMW-1 ),
    .HF           ( 1  ),
    .BA0_LEN      ( 64 ), .BA1_LEN( 64 ), .BA2_LEN( 64 ), .BA3_LEN( 64 ),
    .BA0_AUTOPRECH( 1  ),
    .PROG_LEN     ( 64 ),
    .MISTER       ( 0  ),
    .SHIFTED      ( 0  )
) u_sdram(
    .rst        ( rst           ),
    .clk        ( clk           ),
    .clk_dq     ( clk_dq        ),
    .init       ( init          ),
    .ba0_addr   ( ba0_addr ), .ba1_addr( ba1_addr ), .ba2_addr( ba2_addr ), .ba3_addr( ba3_addr ),
    .rd         ( ba_rd ), .wr( ba_wr ),
    .ba0_din    ( ba0_din ), .ba0_dsn( ba0_dsn ),
    .ba1_din    ( ba1_din ), .ba1_dsn( ba1_dsn ),
    .ba2_din    ( ba2_din ), .ba2_dsn( ba2_dsn ),
    .ba3_din    ( ba3_din ), .ba3_dsn( ba3_dsn ),
    .rdy        ( ba_rdy ), .ack( ba_ack ), .dok( ba_dok ), .dst( ba_dst ),
    .prog_en    ( ioctl_rom | prog_we ),
    .prog_addr  ( raw_addr ),
    .prog_ba    ( prog_ba ),
    .prog_rd    ( prog_rd ),
    .prog_wr    ( prog_we ),
    .prog_din   ( raw_data ),
    .prog_dsn   ( prog_mask ),
    .prog_rdy   ( prog_rdy ),
    .prog_dst   ( prog_dst ),
    .prog_dok   ( prog_dok ),
    .prog_ack   ( prog_ack ),
    .rfsh       ( rfsh ),
    .dout       ( data_read ),
`ifdef SDRAM_SPLIT
    .sdram_dq   ( sdram_dq ),
    .sdram_din  ( sdram_din ),
    .sdram_dq_oe( sdram_dq_oe ),
`elsif VERILATOR
    .sdram_dq   ( dq_w ),
    .sdram_din  ( sdram_din ),
`else
    .sdram_dq   ( sdram_dq ),
`endif
    .sdram_a    ( sdram_a ),
    .sdram_dqml ( sdram_dqml ), .sdram_dqmh( sdram_dqmh ),
    .sdram_ba   ( sdram_ba ),
    .sdram_nwe  ( sdram_nwe ), .sdram_ncas( sdram_ncas ), .sdram_nras( sdram_nras ),
    .sdram_ncs  ( sdram_ncs ), .sdram_cke( sdram_cke )
);


endmodule
