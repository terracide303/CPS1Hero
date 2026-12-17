# The line counts behind the AI disclosure
This is the file list for the table in [AI-DISCLOSURE.md](../AI-DISCLOSURE.md). Counted with `wc -l` on 2026-12-17, the HDL files the build reads, one line per file. The numbers move with every commit; this is a rough measure, not an audit. Other people's code is listed by its path in the upstream repository (the link under each heading). Code written for this port lives in the [rest of this repository](../../README.md).

## jtcps1 (CPS1 game logic, Jotego)

Upstream / source: <https://github.com/jotego/jtcores/tree/master/cores/cps1/hdl>  
Files: 26, lines: **5,631**

```
    165  jtcps1_colmix.v
    429  jtcps1_dma.v
     51  jtcps1_eeprom.v
    377  jtcps1_game.v
     61  jtcps1_gfx_map.v
     82  jtcps1_gfx_mappers.v
    655  jtcps1_main.v
    472  jtcps1_mmr.v
    112  jtcps1_obj.v
    141  jtcps1_obj_draw.v
     55  jtcps1_obj_line.v
    210  jtcps1_obj_line_table.v
    148  jtcps1_obj_table.v
     67  jtcps1_obj_tile_match.v
    118  jtcps1_pal.v
     77  jtcps1_ram.v
     37  jtcps1_romcfg.v
    313  jtcps1_scroll.v
    218  jtcps1_sound.v
    115  jtcps1_stars.v
    303  jtcps1_tilemap.v
     81  jtcps1_timing.v
    643  jtcps1_video.v
     78  jtcps1_vram.v
     84  jtcps1_watch.v
    539  mappers.inc
```

## jtframe (framework: SDRAM, RAM, video, clocks, Jotego)

Upstream / source: <https://github.com/jotego/jtcores/tree/master/modules/jtframe/hdl>  
Files: 139, lines: **15,825**

The generated T80s.v (about 21,000 lines) is not in this list.

```
     39  clocking/jtframe_cencross_strobe.v
     37  clocking/jtframe_cendiv.v
     35  clocking/jtframe_crossclk_cen.v
     55  clocking/jtframe_crossclk_strobe.v
     92  clocking/jtframe_frac_cen.v
     72  clocking/jtframe_freqinfo.v
    112  clocking/jtframe_gated_cen.v
     17  clocking/jtframe_int_cen.v
     44  clocking/jtframe_pxlcen.v
     22  clocking/jtframe_rst_sync.v
     70  clocking/jtframe_rtc.v
     77  clocking/jtframe_sync.v
    153  cpu/jtframe_6805mcu.v
     42  cpu/jtframe_68kdma.v
     76  cpu/jtframe_68kdtack.v
    159  cpu/jtframe_68kdtack_cen.v
     35  cpu/jtframe_68kramcs.v
    141  cpu/jtframe_i8742.v
    109  cpu/jtframe_kabuki.v
     94  cpu/jtframe_m68k.v
     59  cpu/jtframe_mos6502.v
    443  cpu/jtframe_sys6809.v
     57  cpu/jtframe_tms32010.v
     56  cpu/jtframe_virq.v
    434  cpu/jtframe_z80.v
    200  cpu/jtframe_z80wait.v
    814  jt74.v
     61  jt7497.v
     62  jtframe_16bit_reg.v
     63  jtframe_8bit_reg.v
     52  jtframe_bcd_cnt.v
     39  jtframe_count_ld.v
     20  jtframe_counter.v
     23  jtframe_countup.v
    139  jtframe_dip.v
     59  jtframe_edge.v
     43  jtframe_enlarger.v
     51  jtframe_ff.v
     25  jtframe_ff_jk.v
     52  jtframe_led.v
     98  jtframe_reset.v
     47  jtframe_rsthold.v
     47  jtframe_serializer.v
     32  jtframe_sh.v
    194  jtframe_sort.v
     31  jtframe_toggle.v
    139  jtframe_uart.v
     36  jtframe_watchdog.v
    267  keyboard/jt4701.v
     25  ram/jtframe_bram_burst.v
     39  ram/jtframe_bram_dma.v
     82  ram/jtframe_bram_rom.v
     58  ram/jtframe_dual_nvram.v
     88  ram/jtframe_dual_nvram16.v
    350  ram/jtframe_dual_ram.v
    125  ram/jtframe_dual_ram16.v
    168  ram/jtframe_dual_ram32.v
     37  ram/jtframe_dualwr_ram.v
     40  ram/jtframe_dualwr_ram16.v
    220  ram/jtframe_ioctl_dump.v
    231  ram/jtframe_obj_buffer.v
    110  ram/jtframe_prom.v
    174  ram/jtframe_ram.v
    100  ram/jtframe_ram16.v
    141  ram/jtframe_ram32.v
     43  ram/jtframe_ram_rdmux.v
     60  ram/jtframe_ram_rst.v
     51  ram/jtframe_rpwp_ram.v
     24  ram/jtframe_wait_on_shared.v
    357  sdram/jtframe_dwnld.v
     84  sdram/jtframe_gatecen.v
     23  sdram/jtframe_headerbyte.v
     36  sdram/jtframe_ioctl_range.v
     20  sdram/jtframe_okdly.v
     93  sdram/jtframe_ram1_1slot.v
    187  sdram/jtframe_ram1_2slots.v
    222  sdram/jtframe_ram1_3slots.v
    255  sdram/jtframe_ram1_4slots.v
    112  sdram/jtframe_ram_rq.v
     94  sdram/jtframe_ramslot_ctrl.v
    331  sdram/jtframe_rom.v
     80  sdram/jtframe_rom_1slot.v
    173  sdram/jtframe_rom_2slots.v
    208  sdram/jtframe_rom_3slots.v
    244  sdram/jtframe_rom_4slots.v
     23  sdram/jtframe_rom_sync.v
    139  sdram/jtframe_romrq.v
    297  sdram/jtframe_romrq_bcache.v
     87  sdram/jtframe_romrq_xscache.v
    241  sdram/jtframe_sdram64_bank.v
     94  sdram/jtframe_sdram64_init.v
     82  sdram/jtframe_sdram64_latch.v
    105  sdram/jtframe_sdram64_rfsh.v
    422  sdram/jtframe_sdram_mux.v
     83  sdram/jtframe_sdram_rq.v
     45  sdram/jtframe_shadow.v
     78  sdram/jtframe_ucache.v
    101  sound/hifi_1bit_dac.v
     45  sound/hybrid_pwm_sd.v
     58  sound/jtframe_dcrm.v
    100  sound/jtframe_fir.v
     82  sound/jtframe_fir2.v
    109  sound/jtframe_fir_mono.v
     29  sound/jtframe_gainmux.v
     58  sound/jtframe_hipass.v
     50  sound/jtframe_iir2.v
     46  sound/jtframe_jt49_filters.v
     45  sound/jtframe_limmul.v
     46  sound/jtframe_limsum.v
    133  sound/jtframe_mixer.v
     64  sound/jtframe_mixer_en.v
     59  sound/jtframe_pole.v
    208  sound/jtframe_rcmix.v
    173  sound/jtframe_sndchain.v
     43  sound/jtframe_st2mono.v
     50  sound/jtframe_volume.v
     47  video/jtframe_blank.v
    144  video/jtframe_blank_length.v
    133  video/jtframe_draw.v
    204  video/jtframe_hretime.v
    109  video/jtframe_hsize.v
     51  video/jtframe_linebuf.v
     90  video/jtframe_linebuf_gate.v
    106  video/jtframe_objdraw.v
    242  video/jtframe_objdraw_gate.v
     99  video/jtframe_objdraw_trunc.v
     86  video/jtframe_objscan.v
     93  video/jtframe_prom_colmix.v
     52  video/jtframe_pxl.v
     96  video/jtframe_resync.v
    383  video/jtframe_scan2x.v
     64  video/jtframe_short_blank.v
     45  video/jtframe_video_counter.v
    198  video/jtframe_vtimer.v
    138  video/jtframe_wirebw.v
    133  video/tilemap/jtframe_scroll.v
     74  video/tilemap/jtframe_scroll_offset.v
     76  video/tilemap/jtframe_tilebuf.v
    158  video/tilemap/jtframe_tilemap.v
```

## fx68k (68000, Jorge Cwik)

Upstream / source: <https://github.com/ijor/fx68k>  
Files: 3, lines: **5,738**

```
   2707  fx68k.sv
    839  fx68kAlu.sv
   2192  uaddrPla.sv
```

## jt51, jt6295, jteeprom (Jotego)

Upstream / source: <https://github.com/jotego/jt51/tree/master/hdl>  
Files: 44, lines: **7,250**

Paths start at a folder that holds the three repositories side by side: jt51, jt6295, jteeprom.

```
    368  jt51/hdl/jt51.v
    144  jt51/hdl/jt51_acc.v
    104  jt51/hdl/jt51_csr_op.v
    444  jt51/hdl/jt51_eg.v
     41  jt51/hdl/jt51_exp2lin.v
     77  jt51/hdl/jt51_exprom.v
     69  jt51/hdl/jt51_kon.v
    234  jt51/hdl/jt51_lfo.v
     96  jt51/hdl/jt51_lin2exp.v
    406  jt51/hdl/jt51_mmr.v
     66  jt51/hdl/jt51_mod.v
    110  jt51/hdl/jt51_noise.v
     47  jt51/hdl/jt51_noise_lfsr.v
    343  jt51/hdl/jt51_op.v
    339  jt51/hdl/jt51_pg.v
   1057  jt51/hdl/jt51_phinc_rom.v
     76  jt51/hdl/jt51_phrom.v
     94  jt51/hdl/jt51_pm.v
    302  jt51/hdl/jt51_reg.v
    102  jt51/hdl/jt51_reg_ch.v
     45  jt51/hdl/jt51_sh.v
    127  jt51/hdl/jt51_timers.v
     63  jt51/hdl/filter/jt51_dac2.v
    189  jt51/hdl/filter/jt51_fir.v
     83  jt51/hdl/filter/jt51_fir4.v
    111  jt51/hdl/filter/jt51_fir8.v
     43  jt51/hdl/filter/jt51_fir_ram.v
    130  jt51/hdl/filter/jt51_interpol.v
     53  jt51/hdl/filter/jt51_sincf.v
     64  jt51/hdl/deprecated/jt51_sh2.v
     66  jt6295/hdl/jt12_comb.v
     92  jt6295/hdl/jt12_interpol.v
    179  jt6295/hdl/jt6295.v
     91  jt6295/hdl/jt6295_acc.v
    211  jt6295/hdl/jt6295_adpcm.v
    165  jt6295/hdl/jt6295_ctrl.v
     81  jt6295/hdl/jt6295_rom.v
    146  jt6295/hdl/jt6295_serial.v
     54  jt6295/hdl/jt6295_sh_rst.v
     77  jt6295/hdl/jt6295_timing.v
     82  jteeprom/ver/top/test.v
    206  jteeprom/hdl/jt5911.sv
    276  jteeprom/hdl/jt9346.v
     97  jteeprom/hdl/jt9346_16b8b.v
```

## Menu, SD card and USB link (FPGA side; Till Harbaum and MiSTle-Dev)

Upstream / source: <../../src/ecp5/companion>  
Files: 13, lines: **2,879**

```
    128  src/ecp5/companion/cps1_sd_direct.sv
     96  src/ecp5/companion/cps1_sdload.sv
    114  src/ecp5/companion/hid_cps1.v
     94  src/ecp5/companion/hid_neo.v
    123  src/ecp5/companion/mcu_spi.v
    263  src/ecp5/companion/osd_u8g2.v
    102  src/ecp5/companion/rom_loader_sd.sv
    871  src/ecp5/companion/sd_card.v
    508  src/ecp5/companion/sd_rw.v
    211  src/ecp5/companion/sdcmd_ctrl.v
    151  src/ecp5/companion/sector_dpram.v
    120  src/ecp5/companion/sysctrl_cps1.v
     98  src/ecp5/companion/sysctrl_neo.v
```

## HDMI video and sound (Sameer Puri, hdl-util)

Upstream / source: <../../src/ecp5/hdmi>  
Files: 11, lines: **2,066**

```
     73  src/ecp5/hdmi/audio_clock_regeneration_packet.sv
     53  src/ecp5/hdmi/audio_info_frame.sv
    109  src/ecp5/hdmi/audio_sample_packet.sv
     80  src/ecp5/hdmi/auxiliary_video_information_info_frame.sv
    395  src/ecp5/hdmi/hdmi_cps1.sv
    379  src/ecp5/hdmi/hdmi_neo.sv
     86  src/ecp5/hdmi/packet_assembler.sv
    197  src/ecp5/hdmi/packet_picker.sv
    461  src/ecp5/hdmi/serializer.sv
     64  src/ecp5/hdmi/source_product_description_info_frame.sv
    169  src/ecp5/hdmi/tmds_channel.sv
```

## Core wrapper (written for this port)

Upstream / source: <../../src/core>  
Files: 6, lines: **581**

```
    379  src/core/cps1_core.v
     62  src/core/cps1_dipmeta.v
     39  src/core/cps1_mix.v
     14  src/core/cps1_tagram.v
     16  src/core/jtcps1_header.v
     71  src/core/mem_ports.inc
```

## Board top, PLL and stubs (written for this port)

Upstream / source: <../../src/top>  
Files: 4, lines: **383**

```
     84  src/top/cps1_fmax_top.v
    220  src/top/dp16kd_stub.v
     60  src/top/pll_cps1.v
     19  src/top/prim_stubs.v
```

## Board top, video and line buffers (written for this port)

Upstream / source: <../../src/ecp5>  
Files: 6, lines: **794**

```
    393  src/ecp5/cps1_ecp5_top.sv
    113  src/ecp5/cps1_lines.sv
    146  src/ecp5/cps1_video.sv
     11  src/ecp5/jtag_dbg.v
    106  src/ecp5/neo_video.sv
     25  src/ecp5/pll_vid27.v
```

## CRT-Lite scanlines (written for this port)

Upstream / source: <../../src/ecp5/crt>  
Files: 1, lines: **1,553**

```
   1553  src/ecp5/crt/crt_lite_px.v
```

## Sums

```
   5631  jtcps1
  15825  jtframe
   5738  fx68k
   7250  jt51-jt6295-jteeprom
   2879  menu-sd-usb
   2066  hdmi
    581  core-wrapper
    383  board-top
    794  video-lines
   1553  crt-lite

  39389  other people's work
   3311  written for this port (7.8 percent of 42,700)
```
