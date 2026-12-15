// Memory/audio/clock ports of jtcps1_game for the ECP5 port.
// Hand-written equivalent of the file jtframe's Go generator (jtframe mem cps1) would produce from
// cores/cps1/cfg/{mem,sdram,audio}.yaml for CPS1 + ROMCACHE (jtcores 63c5164, hdl/inc/ports.v template).
    // Clock enables from mem.yaml clocks (clk48 domain)
    input cen_fm,   // 3579545 Hz
    input cen_fm2,  // 3579545 Hz
    input cen_oki,  // 1 MHz
    // Audio channels (audio.yaml)
    output signed [15:0] fm_l,
    output signed [15:0] fm_r,
    output signed [13:0] pcm,
    output        [ 1:0] pcm_rcen,
    // debug taps of the sound path
    output dbg_fm_wr, dbg_fm_a0, dbg_oki_wr, dbg_latch_rd, dbg_int_n,
    output [7:0] dbg_z80_dout, dbg_lat0, dbg_lat1,
    output dbg_m1_n, dbg_z80_rst, dbg_rom_wait, output [15:0] dbg_z80_a, output [7:0] dbg_z80_din,
    output dbg_rd_n, dbg_mreq_n, output [7:0] dbg_fm_dout, dbg_oki_dout,
    // Download / programming
    input   [21:0]  prog_addr,
    input   [ 7:0]  prog_data,
    input           prog_we,
    input   [ 1:0]  prog_ba,
    input   [25:0]  ioctl_addr,
    input           prom_we,
    input           header,
    input           ioctl_wr,
    output  [ 7:0]  ioctl_din,
    input   [ 7:0]  ioctl_dout,
    input           ioctl_ram,
    input           ioctl_cart,
    // bank 0: 68000 RAM / VRAM / program / Z80 program
    input    [15:0] ram_data,
    output          ram_cs,
    output  [20:1]  ram_addr,
    output          ram_we,
    output   [15:0] ram_din,
    output   [ 1:0] ram_dsn,
    input           ram_ok,
    input    [15:0] vram_data,
    output          vram_cs,
    output  [17:1]  vram_addr,
    input           vram_ok,
    input    [15:0] main_data,
    output          main_cs,
    output  [21:1]  main_addr,
    input           main_ok,
    input     [7:0] snd_data,
    output          snd_cs,
    output  [18:0]  snd_addr,
    input           snd_ok,
    // bank 1: OKI samples
    input     [7:0] pcm_data,
    output          pcm_cs,
    output  [17:0]  pcm_addr,
    input           pcm_ok,
    // bank 3: graphics
    input    [31:0] obj_data,
    output  [22:2]  obj_addr,
    input           obj_ok,
    input    [31:0] scr_data,
    output          scr_cs,
    output  [22:2]  scr_addr,
    input           scr_ok,
    input    [31:0] star0_data,
    output          star0_cs,
    output  [22:2]  star0_addr,
    input           star0_ok,
    input    [31:0] star1_data,
    output          star1_cs,
    output  [22:2]  star1_addr,
    input           star1_ok
