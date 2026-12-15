// SPDX-License-Identifier: GPL-3.0-or-later
// Verilator harness for cps1_core: loads a CPS1 container through the ioctl download path (same bytes the companion
// sends), runs N frames against jtframe's C++ SDRAM model (from ref/, not copied) and writes PPM frames.
//   cps1_sim <container.cps1> <frames> <outdir> [dump_every]
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <string>
#include "Vcps1_core.h"
#include "verilated.h"
#include "sdram.h"

static Vcps1_core *top;
static SDRAMModel *model;
static uint64_t simtime_ps = 0;
static uint64_t cyc = 0;              // clk72 cycles
static const uint64_t HALF_PS = 6944; // 72 MHz half period

// frame capture
static std::vector<uint8_t> fb(512*300*3);
static int px = 0, py = 0, frames = 0;
static bool lhbl_d = false, lvbl_d = false, vs_d = false;
static std::string outdir;
static int dump_every = 1;
static uint64_t last_frame_cyc = 0;
static int minx=9999,maxx=0;

static void save_frame(int w, int h) {
    char name[512]; snprintf(name, sizeof name, "%s/frame_%04d.ppm", outdir.c_str(), frames);
    FILE *f = fopen(name, "wb"); if(!f) return;
    fprintf(f, "P6\n%d %d\n255\n", w, h);
    for(int y=0;y<h;y++) fwrite(&fb[y*512*3], 3, w, f);
    fclose(f);
}

static void sdram_tick() {
    SDRAMPins p;
    p.cke = top->sdram_cke; p.ncs = top->sdram_ncs; p.nras = top->sdram_nras; p.ncas = top->sdram_ncas; p.nwe = top->sdram_nwe;
    p.ba = top->sdram_ba; p.dqm = (top->sdram_dqmh<<1)|top->sdram_dqml; p.a = top->sdram_a; p.din = top->sdram_din;
    auto o = model->tick(p, simtime_ps);
    top->sdram_dq = o.dq_drive ? o.dq : 0;
}

// one clk36 period = 2 clk72 cycles
static void step_cycle(int half) {
    // half = 0: clk72 cycle 0 (clk36 rises), half = 1: clk72 cycle 1 (clk36 low)
    top->clk_cpu = half==0 ? 1 : 0;
    // pixel enables
    unsigned pc = cyc % 9;
    top->pxl_cen  = pc==0;
    top->pxl2_cen = pc==0 || pc==4;
    top->clk = 1; top->eval(); simtime_ps += HALF_PS;
    // video capture on rising edge when cen
    if( top->pxl_cen ) {
        bool vis = top->LHBL && top->LVBL;
        if( vis && px<512 && py<300 ) { uint8_t *d=&fb[(py*512+px)*3]; d[0]=top->red; d[1]=top->green; d[2]=top->blue; if(px>maxx)maxx=px; px++; }
        if( lhbl_d && !top->LHBL ) { if(top->LVBL && py<299) py++; px = 0; }
        lhbl_d = top->LHBL;
        if( !lvbl_d && top->LVBL ) { py = 0; px = 0; }       // active video starts
        if( lvbl_d && !top->LVBL ) {                           // frame done
            if( frames % dump_every == 0 ) save_frame(maxx+1, py);
            frames++; last_frame_cyc = cyc; maxx=0;
        }
        lvbl_d = top->LVBL;
    }
    top->clk = 0; top->eval(); simtime_ps += HALF_PS;
    sdram_tick();           // the chip sees the falling edge of the controller clock
    top->eval();
    cyc++;
}
static void step_clk36() { step_cycle(0); step_cycle(1); }

int main(int argc, char **argv) {
    Verilated::commandArgs(argc, argv);
    if( argc < 4 ) { fprintf(stderr, "usage: %s container frames outdir [dump_every]\n", argv[0]); return 1; }
    FILE *rf = fopen(argv[1], "rb"); if(!rf) { perror("container"); return 1; }
    std::vector<uint8_t> rom; { uint8_t b[65536]; size_t n; while((n=fread(b,1,sizeof b,rf))>0) rom.insert(rom.end(), b, b+n); fclose(rf); }
    int want_frames = atoi(argv[2]); outdir = argv[3]; if(argc>4) dump_every = atoi(argv[4]);
    top = new Vcps1_core; model = new SDRAMModel(9, false);
    top->rst = 1; top->game_rst = 1; top->cab_1p = 0xf; top->coin = 0xf; top->joystick1 = 0x3ff; top->joystick2 = 0x3ff;
    top->service = 1; top->dip_pause = 1; top->dip_test = 1; top->dipsw = 0x009ff4ff;
    top->ioctl_rom = 0; top->ioctl_wr = 0; top->ioctl_addr = 0; top->ioctl_dout = 0; top->ioctl_ram = 0;
    top->sdram_dq = 0; top->pxl_cen = 0; top->pxl2_cen = 0;
    for(int i=0;i<200;i++) step_clk36();
    top->rst = 0;
    int guard = 0;
    while( top->init && guard++ < 400000 ) step_clk36();
    fprintf(stderr, "sdram init done after %d clk36 cycles\n", guard);
    for(int i=0;i<200;i++) step_clk36();
    // download
    top->ioctl_rom = 1;
    for(int i=0;i<20;i++) step_clk36();
    for(size_t i=0;i<rom.size();i++) {
        top->ioctl_addr = i; top->ioctl_dout = rom[i]; top->ioctl_wr = 1;
        step_clk36();
        top->ioctl_wr = 0;
        for(int k=0;k<7;k++) step_clk36();        // 8 clk36 per byte, as rom_loader_sd
        if( (i & 0x3ffff)==0 ) fprintf(stderr, "download %zu/%zu\n", i, rom.size());
    }
    for(int i=0;i<2000;i++) step_clk36();
    top->ioctl_rom = 0;
    for(int i=0;i<2000;i++) step_clk36();
    fprintf(stderr, "download done, busy=%d; releasing game reset\n", top->dwnld_busy);
    top->game_rst = 0;
    frames = 0; maxx = 0;
    uint64_t t0 = cyc;
    while( frames < want_frames && (cyc - t0) < 72000000ULL*60 ) step_clk36();
    fprintf(stderr, "ran %d frames in %llu clk72 cycles\n", frames, (unsigned long long)(cyc-t0));
    top->final(); delete top; return 0;
}
