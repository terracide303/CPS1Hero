// SPDX-License-Identifier: GPL-3.0-or-later
// Verilator harness for cps1_core: loads a CPS1 container through the ioctl download path (same bytes the companion
// sends), runs N frames against jtframe's C++ SDRAM model (from ref/, not copied) and writes PPM frames.
//   cps1_sim <container.cps1> <frames> <outdir> [dump_every]
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <cstring>
#include <vector>
#include <string>
#include <map>
#include <algorithm>
#include "Vcps1_core.h"
#include "verilated.h"
#include "sdram.h"

static Vcps1_core *top;
static SDRAMModel *model;
static uint64_t simtime_ps = 0;
static uint64_t cyc = 0;              // clk72 cycles
#ifndef SIM_HALF_PS
#define SIM_HALF_PS 6944
#endif
static const uint64_t HALF_PS = SIM_HALF_PS; // 72 MHz half period (6944 ps); 80 MHz: 6250

// frame capture
static std::vector<int16_t> wav; static double wacc=0;
static std::vector<uint8_t> fb(512*300*3);
static int px = 0, py = 0, frames = 0;
static bool lhbl_d = false, lvbl_d = false, vs_d = false;
static std::string outdir;
static int dump_every = 1;
static uint64_t last_frame_cyc = 0;
static int minx=9999,maxx=0;
static uint64_t n_main=0,n_ram=0,n_scr=0,n_snd=0,n_mok=0; static int pm=0,pr=0,ps=0,pn=0,pk=0; static unsigned last_main=0; static unsigned maxmain=0;

static std::string snap_prefix = "frame_";
static void save_frame(int w, int h) {
    char name[512]; snprintf(name, sizeof name, "%s/%s%04d.ppm", outdir.c_str(), snap_prefix.c_str(), frames);
    FILE *f = fopen(name, "wb"); if(!f) return;
    fprintf(f, "P6\n%d %d\n255\n", w, h);
    for(int y=0;y<h;y++) fwrite(&fb[y*512*3], 3, w, f);
    fclose(f);
}

static const std::vector<uint8_t>* g_rom=nullptr; static uint64_t rom_chk=0, rom_bad=0; static unsigned pv_main[4]={0,0,0,0}, pv_snd[4]={0,0,0,0}, pv_obj=0; static uint64_t zfm=0,zoki=0,zm1=0,zlat=0,zromstall=0; static unsigned zlast0=0,zlast1=0,zpc=0; static unsigned ring[64]; static int ringp=0; static unsigned last_seen=0; static unsigned last_seen2=0; static int vec_log=0; static int pr_ok=0, ram_log=0; static unsigned pr_addr=0; static std::map<unsigned,unsigned> hist; static int hist_on=0;
static uint64_t c_act=0,c_rd=0,c_wr=0,c_ref=0;
static void sdram_tick() {
    SDRAMPins p;
    p.cke = top->sdram_cke; p.ncs = top->sdram_ncs; p.nras = top->sdram_nras; p.ncas = top->sdram_ncas; p.nwe = top->sdram_nwe;
    p.ba = top->sdram_ba; p.dqm = (top->sdram_dqmh<<1)|top->sdram_dqml; p.a = top->sdram_a; p.din = top->sdram_din;
    if(!p.ncs){ if(!p.nras&&p.ncas&&p.nwe)c_act++; if(p.nras&&!p.ncas&&p.nwe)c_rd++; if(p.nras&&!p.ncas&&!p.nwe)c_wr++; if(!p.nras&&!p.ncas&&p.nwe)c_ref++; }
    auto o = model->tick(p, simtime_ps);
    top->sdram_dq = o.dq_drive ? o.dq : 0;
}

// one clk36 period = 2 clk72 cycles
static void step_cycle(int half) {
    // half = 0: clk72 cycle 0 (clk36 rises), half = 1: clk72 cycle 1 (clk36 low)
    top->clk_cpu = half==0 ? 1 : 0;
    // pixel enables
#ifndef SIM_PXL
#define SIM_PXL 9
#endif
    unsigned pc = cyc % SIM_PXL;
    top->pxl_cen  = pc==0;
    top->pxl2_cen = pc==0 || pc==SIM_PXL/2;
    top->clk = 1; top->clk_dq = 1; top->eval(); simtime_ps += HALF_PS;
    wacc += 48000.0*2*HALF_PS*1e-12; if(wacc>=1.0){ wacc-=1.0; wav.push_back((int16_t)top->snd_l); wav.push_back((int16_t)top->snd_r); }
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
            { static int ca=getenv("COIN_AT")?atoi(getenv("COIN_AT")):-1, sa=getenv("START_AT")?atoi(getenv("START_AT")):-1;
              top->coin = (ca>=0 && frames>=ca && frames<ca+8) ? 0xe : 0xf; top->cab_1p = (sa>=0 && frames>=sa && frames<sa+8) ? 0xe : 0xf; }
            if(frames==40) hist_on=1;
            if(frames==41){ hist_on=0; fprintf(stderr,"ADDR HISTOGRAM frame 40: %zu distinct\n", hist.size()); for(auto&kv:hist) fprintf(stderr,"  %06x %u\n", kv.first, kv.second); }
            if( frames%50==0 ) fprintf(stderr,"Z80: pc %04x m1 %llu YMwr %llu OKIwr %llu latch changes %llu (lat0 %02x lat1 %02x) rom-wait cycles %llu | A=%04x rom_cs %d rom_ok %d snd_cs %d snd_ok %d snd_addr %05x\n", zpc,(unsigned long long)zm1,(unsigned long long)zfm,(unsigned long long)zoki,(unsigned long long)zlat,zlast0,zlast1,(unsigned long long)zromstall, (unsigned)top->dbgz_a, (int)top->dbgz_rom_cs,(int)top->dbgz_rom_ok,(int)top->dbg_snd_cs,(int)top->dbg_snd_ok,(unsigned)top->dbg_snd_addr);
            if( frames%5==0 ) fprintf(stderr, "frame %d: main reqs %llu ok %llu last addr %06x max %06x ram %llu scr %llu snd %llu hold=%d init=%d busy=%d sdram act %llu rd %llu wr %llu ref %llu\n", frames, (unsigned long long)n_main,(unsigned long long)n_mok, last_main<<1, maxmain<<1, (unsigned long long)n_ram,(unsigned long long)n_scr,(unsigned long long)n_snd, (int)top->dbg_hold_rst, (int)top->init, (int)top->dwnld_busy, (unsigned long long)c_act,(unsigned long long)c_rd,(unsigned long long)c_wr,(unsigned long long)c_ref);
        }
        lvbl_d = top->LVBL;
    }
    { int m=top->dbg_main_cs, r=top->dbg_ram_cs, sc=top->dbg_scr_cs, sn=top->dbg_snd_cs, k=top->dbg_main_ok;
      if(hist_on && m && (!pm || (unsigned)top->dbg_main_addr!=last_seen)) hist[top->dbg_main_addr<<1]++; if(m) last_seen=top->dbg_main_addr;
      { unsigned ma=top->dbg_main_addr; if(m&&k&&ma<4) pv_main[ma]=top->dbg_main_data; if(top->dbg_snd_ok && top->dbg_snd_addr<4) pv_snd[top->dbg_snd_addr]=top->dbg_snd_data; if(top->dbg_obj_ok) pv_obj=top->dbg_obj_data; }
      { if(top->dbgz_fm_wr) zfm++; if(top->dbgz_oki_wr) zoki++; if(!top->dbgz_m1n) { zm1++; zpc=top->dbgz_a; } if(top->dbgz_lat0!=zlast0){zlast0=top->dbgz_lat0; zlat++;} if(top->dbgz_lat1!=zlast1){zlast1=top->dbgz_lat1; zlat++;} if(top->dbgz_rom_cs && !top->dbgz_rom_ok) zromstall++; }
      if(m && k && g_rom){ unsigned a=(unsigned)top->dbg_main_addr<<1; if(a<0x100000){ unsigned exp=((*g_rom)[64+a+1]<<8)|(*g_rom)[64+a]; rom_chk++; if(top->dbg_main_data!=exp){ rom_bad++; if(rom_bad<=12) fprintf(stderr,"ROM MISMATCH addr %06x got %04x expected %04x (frame %d)\n", a, top->dbg_main_data, exp, frames);} } }
      if(m && (unsigned)top->dbg_main_addr!=last_seen2){ last_seen2=top->dbg_main_addr; ring[ringp++&63]=top->dbg_main_addr<<1; if((top->dbg_main_addr<<1)<0x400 && frames>30 && vec_log<6){ vec_log++; fprintf(stderr,"VECTOR-AREA read addr %06x at frame %d; last addresses:", top->dbg_main_addr<<1, frames); for(int k=40;k>0;k--) fprintf(stderr," %x", ring[(ringp-k)&63]); fprintf(stderr,"\n"); } }
      if(m&&!pm){ if(n_main<40) fprintf(stderr,"main req %llu addr %06x at cyc %llu\n",(unsigned long long)n_main,(unsigned)top->dbg_main_addr<<1,(unsigned long long)cyc); n_main++; last_main=top->dbg_main_addr; if(last_main>maxmain)maxmain=last_main;} if(r&&!pr)n_ram++; if(sc&&!ps)n_scr++; if(sn&&!pn)n_snd++; if(k&&!pk)n_mok++; pm=m;pr=r;ps=sc;pn=sn;pk=k; }
    if(hist_on && top->dbg_ram_cs && (top->dbg_ram_ok||top->dbg_ram_we) && (!pr_ok||top->dbg_ram_addr!=pr_addr) && ram_log<60){ ram_log++; fprintf(stderr,"RAM %s addr %05x din %04x dsn %d data %04x ok %d\n", top->dbg_ram_we?"WR":"RD", (unsigned)top->dbg_ram_addr<<1, top->dbg_ram_din, top->dbg_ram_dsn, top->dbg_ram_data, top->dbg_ram_ok); }
    pr_ok = top->dbg_ram_cs&&(top->dbg_ram_ok||top->dbg_ram_we); pr_addr = top->dbg_ram_addr;
    top->clk = 0; top->clk_dq = 0; top->eval(); simtime_ps += HALF_PS;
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
    g_rom = &rom;
    top = new Vcps1_core; top->vol_main = 16; top->vol_fm = 16; top->vol_oki = 16; model = new SDRAMModel(9, false);
    top->rst = 1; top->game_rst = 1; top->cab_1p = 0xf; top->coin = 0xf; top->joystick1 = 0x3ff; top->joystick2 = 0x3ff;
    top->service = 1; top->dip_pause = 1; top->dip_test = 1; top->dipsw = getenv("DIPSW") ? strtoul(getenv("DIPSW"),0,16) : 0x009bf4ff;   // default: free play on
    top->ioctl_rom = 0; top->ioctl_wr = 0; top->ioctl_addr = 0; top->ioctl_dout = 0; top->ioctl_ram = 0;
    top->sdram_dq = 0; top->pxl_cen = 0; top->pxl2_cen = 0;
    for(int i=0;i<200;i++) step_clk36();
    top->rst = 0;
    int guard = 0;
    while( top->init && guard++ < 400000 ) step_clk36();
    fprintf(stderr, "sdram init done after %d clk36 cycles\n", guard);
    for(int i=0;i<200;i++) step_clk36();
    auto strip_trailer=[&](std::vector<uint8_t>& r){ // the board's loader keeps the last 64 bytes of a container back (metadata trailer)
        if(r.size()>64 && !memcmp(&r[r.size()-64],"CPS1META",8)){ fprintf(stderr,"trailer found: name '%.40s'; DIP defaults %02x %02x %02x\n",(char*)&r[r.size()-40],r[r.size()-54],r[r.size()-53],r[r.size()-52]); r.resize(r.size()-64); } };
    strip_trailer(rom);
    // download of one container (what rom_loader_sd + the companion do on the board); r is the byte stream WITHOUT the trailer
    auto do_load=[&](std::vector<uint8_t>& r){
    int load_gap = getenv("LOAD_GAP") ? atoi(getenv("LOAD_GAP")) : 32;
    fprintf(stderr, "download pacing: %d clk_cpu cycles per byte\n", load_gap);
    top->ioctl_rom = 1;
    for(int i=0;i<20;i++) step_clk36();
    for(size_t i=0;i<r.size();i++) {
        top->ioctl_addr = i; top->ioctl_dout = r[i]; top->ioctl_wr = 1;
        step_clk36();
        top->ioctl_wr = 0;
        for(int k=0;k<load_gap-1;k++) step_clk36();        // load_gap clk_cpu cycles per byte (rom_loader_sd: gap+1)
        if( (i & 0x3ffff)==0 ) fprintf(stderr, "download %zu/%zu\n", i, r.size());
    }
    for(int i=0;i<2000;i++) step_clk36();
    top->ioctl_rom = 0;
    { // compare SDRAM contents with the container: main (bank0 @0), audiocpu (bank0 @0x380000 words), oki (bank1 @0), gfx (bank3 @0)
      auto rd16=[&](size_t off){ return (r[off]<<8)|r[off+1]; };
      auto rdle=[&](size_t off){ return (r[off+1]<<8)|r[off]; };
      unsigned s1=(r[0]|r[1]<<8)<<10, s2=(r[2]|r[3]<<8)<<10, s3=(r[4]|r[5]<<8)<<10;
      fprintf(stderr,"regions snd %x oki %x gfx %x\n", s1,s2,s3);
      struct {const char*n;int bank;size_t w0;size_t off;} t[]={{"main",0,0,64},{"snd",0,0x380000,64+s1},{"oki",1,0,64+s2},{"gfx",3,0,64+s3}};
      { size_t nbad=0; for(size_t k=0;k<0x80000;k++){ unsigned w=model->read_word(0,k); unsigned e=rdle(64+2*k); if(w!=e){ if(nbad<10) fprintf(stderr,"SDRAM main mismatch byte addr %06zx got %04x expected %04x\n",2*k,w,e); nbad++; } } fprintf(stderr,"main region full compare: %zu bad words\n",nbad); }
      for(auto&x:t){ int bad_be=0,bad_le=0; for(int k=0;k<64;k++){ unsigned w=model->read_word(x.bank,x.w0+k); if(w!=rd16(x.off+2*k))bad_be++; if(w!=rdle(x.off+2*k))bad_le++; }
        fprintf(stderr,"%s: first words", x.n); for(int k=0;k<4;k++) fprintf(stderr," %04x", model->read_word(x.bank,x.w0+k)); fprintf(stderr," | container"); for(int k=0;k<4;k++) fprintf(stderr," %04x", rd16(x.off+2*k)); fprintf(stderr," mismatch_be %d mismatch_swapped %d\n", bad_be,bad_le); }
    }
    if( getenv("FULLCMP") ) { // compare every word of the Z80 / OKI / graphics regions with the container (SDRAM address range check, e.g. 8 MiB of graphics in bank 3)
      unsigned s1=(r[0]|r[1]<<8)<<10, s2=(r[2]|r[3]<<8)<<10, s3=(r[4]|r[5]<<8)<<10;
      struct {const char*n;int bank;size_t w0;size_t off;size_t len;} t2[]={{"snd",0,0x380000,64+(size_t)s1,(size_t)(s2-s1)},{"oki",1,0,64+(size_t)s2,(size_t)(s3-s2)},{"gfx",3,0,64+(size_t)s3,r.size()-64-s3}};
      for(auto&x:t2){ size_t bad_be=0,bad_le=0; for(size_t k=0;k<x.len/2;k++){ unsigned w=model->read_word(x.bank,x.w0+k); size_t o=x.off+2*k; if(w!=(unsigned)((r[o]<<8)|r[o+1]))bad_be++; if(w!=(unsigned)((r[o+1]<<8)|r[o]))bad_le++; }
        fprintf(stderr,"FULLCMP %s: %zu words, mismatches big-endian %zu little-endian %zu\n", x.n, x.len/2, bad_be, bad_le); }
    }
    for(int i=0;i<2000;i++) step_clk36();
    fprintf(stderr, "download done, busy=%d; releasing game reset\n", top->dwnld_busy);
    };
    do_load(rom);
    top->game_rst = 0;
    frames = 0; maxx = 0;
    uint64_t t0 = cyc;
    int reload_at = getenv("RELOAD_AT") ? atoi(getenv("RELOAD_AT")) : -1;
    std::vector<uint8_t> rom2;
    if( reload_at > 0 ) {
        while( frames < reload_at && (cyc - t0) < 72000000ULL*60 ) step_clk36();
        // second game: select another container while the first one runs; same sequence as the board (game_rst while loading, new download)
        const char* f2 = getenv("RELOAD_FILE") ? getenv("RELOAD_FILE") : argv[1];
        FILE *rf2 = fopen(f2, "rb"); if(!rf2) { perror("reload container"); return 1; }
        { uint8_t b[65536]; size_t n; while((n=fread(b,1,sizeof b,rf2))>0) rom2.insert(rom2.end(), b, b+n); fclose(rf2); }
        strip_trailer(rom2);
        fprintf(stderr, "RELOAD at frame %d with %s (%zu bytes)\n", frames, f2, rom2.size());
        top->game_rst = 1;
        for(int i=0;i<2000;i++) step_clk36();
        g_rom = &rom2;
        do_load(rom2);
        top->game_rst = 0; frames = 0; maxx = 0; snap_prefix = "r2_"; t0 = cyc;
    }
    while( frames < want_frames && (cyc - t0) < 72000000ULL*60 ) step_clk36();
    fprintf(stderr, "PROBE main words %04x %04x %04x %04x | Z80 bytes %02x %02x %02x %02x | obj %08x\n", pv_main[0],pv_main[1],pv_main[2],pv_main[3],pv_snd[0],pv_snd[1],pv_snd[2],pv_snd[3],pv_obj);
    fprintf(stderr, "ROM reads checked %llu bad %llu\n",(unsigned long long)rom_chk,(unsigned long long)rom_bad);
    fprintf(stderr, "ran %d frames in %llu clk72 cycles\n", frames, (unsigned long long)(cyc-t0));
    { std::string wn = outdir + "/audio.wav"; FILE *f = fopen(wn.c_str(), "wb"); if(f){ uint32_t n = wav.size()*2, r=48000, br=48000*4; uint16_t ch=2, bps=16, ba=4, fmt=1; uint32_t cs=16, tot=36+n;
        fwrite("RIFF",1,4,f); fwrite(&tot,4,1,f); fwrite("WAVEfmt ",1,8,f); fwrite(&cs,4,1,f); fwrite(&fmt,2,1,f); fwrite(&ch,2,1,f); fwrite(&r,4,1,f); fwrite(&br,4,1,f); fwrite(&ba,2,1,f); fwrite(&bps,2,1,f); fwrite("data",1,4,f); fwrite(&n,4,1,f); fwrite(wav.data(),2,wav.size(),f); fclose(f);
        int mx=0; for(auto v:wav) mx = std::max(mx, abs((int)v)); fprintf(stderr,"audio: %zu samples, peak %d\n", wav.size()/2, mx); } }
    top->final(); delete top; return 0;
}
