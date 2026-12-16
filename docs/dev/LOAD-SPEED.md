# Why loading a .cps1 container from the SD card is slow (and how to speed it up)

Status: research from source reading plus one live measurement, 2026-12-16. Nothing was built, nothing was flashed. Every number marked (est.) is a calculation or estimate, not a measurement; the measured ones say so.

## 0. Summary

- Measured: the container loads at a constant **80 KB/s** (79-81 KB/s in 55 consecutive 1-second probe intervals). Final Fight (3,473,472 bytes) therefore needs about 43 s, a 4.5 MB game 56 s, a 5.57 MB game 70 s. This is the whole delay, there is no big fixed "hold" after the download (see 4).
- The companion on the Icepi Zero is an **RP2350** (FPGA-Companion firmware, Pico-class), not a BL616. The SD card is wired to the **FPGA**, not to the RP2350. The RP2350 reads the file through the FPGA (sector by sector over SPI), then pushes it back to the FPGA over SPI into a **64-byte FIFO** (`IMAGE_FIFO_BITS(6)` in `cps1_ecp5_top.sv:107`).
- Measured proof that the FPGA starves: `rom_data_avail` (probe w11 bit 6) was 0 in 100 % of the samples during both loads, `spi_irqn` was high in 98 %, and `ioctl_addr` (w10) sat on a multiple of 64 minus 1 almost every time. The loader is idle about 94 % of the time (est.: 64 bytes drain in 51 us, one cycle lasts 800 us); the RP2350 handler is the bottleneck, one 64-byte chunk per IRQ round trip.
- 80 KB/s = 1250 chunks of 64 bytes per second = **800 us per chunk** (the 6.4 ms per 512-byte sector in the report is just 8 chunks; there is no sector-per-timer-tick behaviour, and the firmware has no ~150 Hz timer in this path, see 1.3).
- Most likely big item (not yet measured separately): the firmware prints one debug line per chunk (`sdc_debugf("IMG %d: sending %lu of %lu")`, `image_send_chunk`, sdc.c:409) on a UART at 921600 baud. About 46 characters x 10 bits / 921600 = **about 0.5 ms per chunk (est.)**, which is already 60 % of the 800 us. The string is present in the shipped RP2350 UF2 files (checked with `strings` on `PCEHero-Beta/fpga_companion_pcehero_rp2350.uf2` and `68KHero-testdata/release/fpga_companion_standard_rp2350.uf2`).
- First improvement to try: remove that per-chunk print (firmware only, no bitstream, 1 line). Estimated 2 to 3 times faster (about 200 KB/s). The big step is the FPGA reading the SD card itself ("direct" mode, how PCEHero and the Atari/Amiga style MiSTle cores read images): estimated 10 to 40 times faster, needs RTL and a seed round.

## 1. The loading chain and its limits

### 1.1 Chain

```
SD card (4-bit SDIO, wired to the FPGA only)
  -> FPGA sd_rw/sdcmd_ctrl (CMD17 per sector, 10 MHz clk, 4 bit)       companion/sd_rw.v, sdcmd_ctrl.v
  -> FPGA sector buffer (sector_dpram, 512 B)                          companion/sector_dpram.v
  -> SPI to the RP2350, 1 byte per spi_write_read_blocking call        FPGA-Companion sdc.c:51 sdc_read_sector
  -> FatFS f_read in the RP2350 (file -> 64 byte buffer)               sdc.c:387-425 image_send_chunk
  -> SPI back to the FPGA, SDC cmd 8 / IMAGE_WRITE, 3+64 bytes         sdc.c:420-427
  -> sd_card.v rom_image_fifo, 64 bytes (IMAGE_FIFO_BITS = 6)          sd_card.v:306-326, 755-771
  -> rom_loader_sd.sv: 1 byte per 32 clk_lo                            rom_loader_sd.sv:62-66
  -> ioctl_wr (toggle sync clk_lo -> clk_hi)                           rom_loader_sd.sv:76-82
  -> jtframe_dwnld (one byte pending) -> jtframe_sdram64 write         ref/jtcores/modules/jtframe/hdl/sdram/jtframe_dwnld.v
```

Every byte of the container crosses the SD -> FPGA -> RP2350 -> FPGA path: it goes over the SPI link twice (once as sector read, once as image write).

### 1.2 One cycle (one chunk of 64 bytes)

1. The loader reads the FIFO; when `fill < 32` and the `rom_image_fifo_filled` flag is set, `sd_card.v:396-414` sets `rom_image_trigger_irq` and the FPGA pulls `spi_irqn` low (IRQ bit 3, SDC).
2. The RP2350 GPIO interrupt (rp2040/mcu_hw.c:~510-525, level low) disables itself, notifies the FreeRTOS task (main.c:100 `ulTaskNotifyTake`), which reads the IRQ register (`sys_irq_ctrl`) and calls `sdc_handle_event` (sysctrl.c:339; sdc.c:474).
3. `sdc_handle_event` (sdc.c:474-): SPI read of SDC status (7 bytes), then `sdc_rom_image_get_buffer` (SPI, 3 header + 3 reply bytes: free FIFO space, normally 64), then `image_send_chunk(len = 64)`.
4. `image_send_chunk`: **debug print**, `f_read` of 64 bytes (a new SD sector via the FPGA only every 8th chunk, FatFS caches the 512-byte window), then `SPI_SDC_IMAGE / IMAGE_WRITE / image` plus 64 bytes, one `mcu_hw_spi_tx_u08` call each (sdc.c:427).
5. The main loop re-enables the IRQ and waits again.

Because the loader eats 1.25 MB/s (32 clk_lo per byte at 40 MHz) and the FIFO is only 64 bytes, the FIFO empties 26 to 51 us after each chunk and then waits for the next 800 us cycle. This matches the probe: `rom_data_avail` = 0 in every sample.

### 1.3 Step by step upper bounds

| Step | Bound | Where |
|---|---|---|
| SD card, FPGA side: 4-bit SDIO, clk_lo/4 = 10 MHz, 1024 clocks of data per sector plus CMD17 and response about 100 clocks | about 115 us per sector on the wire (4.4 MB/s) plus card latency of 100 to 400 us (est., card dependent) -> 1 to 2 MB/s with one CMD17 per sector | `cps1_ecp5_top.sv:107` CLK_DIV=1, `sdcmd_ctrl.v:125-136`, `sd_rw.v:292,256` (ACMD6 arg 2 = 4-bit), single block CMD17 only, no CMD18 |
| SPI link RP2350 <-> FPGA | 20 MHz requested, SDK gives about 19.2 MHz (est., clk_sys 192 MHz): 0.42 us per byte on the wire = 2.3 MB/s; but one function call per byte (about 0.5 to 1 us each, est.) -> about 1 MB/s | `rp2040/mcu_hw.c:533`, `set_sys_clock_khz(16*12000)` line 1894, `mcu_hw_spi_tx_u08` line 583. The FPGA side (`mcu_spi.v:35-60`) accepts up to 64 MHz |
| Sector copy SD -> RP2350 | 512 calls plus status poll plus command plus FPGA read: about 0.6 to 1.2 ms per sector (est.) = 0.4 to 0.8 MB/s | sdc.c:51-83 (`sdc_read_sector`) |
| Per-chunk fixed cost in the RP2350 | about 85 SPI bytes in 4 transactions (est. 80 to 100 us), RTOS wake-up, **debug print about 500 us (est.)** | sdc.c:409, `debug.h` |
| FPGA FIFO | 64 bytes: 64 bytes per round trip | `cps1_ecp5_top.sv:107`, `sd_card.v:40` |
| Loader | 32 clk_lo per byte at 40 MHz = 0.8 us -> 1.25 MB/s | `rom_loader_sd.sv:66` |
| jtframe_dwnld + SDRAM write | one SDRAM write transaction per byte (`prog_data = {2{data_out}}`), a few clk_hi (est. 100 to 200 ns at 80 MHz) -> at least 5 MB/s | jtframe_dwnld.v:86 |

Conclusion: the weakest step is not the SPI clock, not the SD card clock, not the loader and not the SDRAM. It is **the round-trip structure: 64 bytes per IRQ cycle at about 800 us**. Increasing the SPI clock would help almost nothing (SPI wire time is about 70 us of the 800 us).

Questions from the coordinator, answered:
- Timer/tick loop of about 150 Hz in the RP2350? No. The load path is IRQ driven (`ulTaskNotifyTake(portMAX_DELAY)`, main.c). The only SD related delays are `vTaskDelay(10 ms)` in the *initial* "wait for SD card" loop (sdc.c:280) and 10 ms steps in `sys_wait4fpga`; neither runs per chunk.
- SD-SPI clock stuck at 400 kHz or 1-bit mode? No, and the RP2350 does not drive the SD card at all on this board (SD is on the FPGA; the RP2350 `sdio.c` direct path exists only for MISTLE_BOARD 4/6, see 2). The FPGA switches to the fast clock after CMD7 (`sd_rw.v:292`, `FASTCLKDIV = CLK_DIV = 1` -> 10 MHz) and to 4-bit after ACMD6 (`sd_rw.v:256`).
- Does our sd_card handshake wait? The FPGA never waits: it raises the IRQ at half-empty and answers each SPI byte with a one-cycle strobe. The watchdog of the Neo Geo repo (`sd_card.v` there, "refill watchdog") is NOT in our copy (our sd_card.v is the version without it; diff against `neogeo-ecp5-45f/src/ecp5/companion/sd_card.v` shows exactly these 6 lines). It is a stall guard (its README, Update 19: a load froze at 0x4d000), not a speed item. We saw no stall in the two measured loads.

## 2. How the other cores do it

| Core / platform | SD location | How the file gets to the core | Speed |
|---|---|---|---|
| **CPS1 (this repo)**, Icepi Zero 45F, RP2350 | FPGA | RP2350 reads via FPGA, pushes via SPI into a 64 B FIFO (`ENABLE_ROM_LOADER` image protocol) | **measured 80 KB/s** |
| **Neo Geo ECP5** (`neogeo-ecp5-45f`), same companion code | FPGA | same, FIFO 64 B first ("about 40 KB/s", README Update 18), then `IMAGE_FIFO_BITS(11)` (2 KB). README says "loaded=1 after about 11 min" for the 2 KB build: for a 27.5 MB `mslug.neo` this is about 42 KB/s. That does not prove the FIFO helps (it is not clear which build that sentence belongs to); it shows that the Neo path is no faster than ours | 40 KB/s measured by them, not repeatable here |
| **PCEHero** on the Icepi (`PCEHero/rtl/mistle/sd_card.v`, `pce_companion.v`) | FPGA | **No ROM-loader FIFO** (no `ENABLE_ROM_LOADER`, no `rom_image_*` in the RTL tree). The game is a *drive/image that is mapped directly*: the RP2350 only sends SDC cmd 4 (inserted) and cmd 6 (`SPI_SDC_DIRECT` = start sector of a contiguous file), after that the **FPGA reads the sectors itself** (`sd_card.v:316-324`, `core_sector = direct_start + rsector`). The RP2350 is not in the data path. CD images use the RP2350 (`firmware/pcecd`) | not measured by me; by construction limited by the FPGA SD controller, 4-bit 10 MHz (est. 1 to 2 MB/s) |
| **MSXHero** (Icepi) | FPGA | disk/HDD images through the same sd_card sector interface (core requests sectors; direct mapping when the file is contiguous) | not measured |
| **MiSTle on the Tang Nano 20K** (BL616, FPGA-Companion `src/bl616`) | FPGA (the Nano 20K slot is wired to the FPGA) | same protocol as ours (sector translation via BL616, `IMAGE_WRITE` for ROM images). The BL616 SPI runs at `SPI_FREQUENCY` 20 MHz (bl616/mcu_hw.c:1003) and has a faster CPU, so the per-chunk cost is lower, but the 64 B (or small) FIFO round trip is the same. In the memory notes, Atari ST TOS and the MSX BIOS pack are loaded from FPGA flash, not through this path; the Tang Nano 20K cores are quick mostly because their images are small (a floppy or a 64 to 512 KB ROM), not because the transfer is better. I did not find a measured MB/s for them | n/a |
| BL616 `sdc_direct.c` (Console 60K/138K only) and RP2350 `sdio.c` (MISTLE_BOARD 4 and 6: MiSTeryDev20k, GW5A dev) | MCU has its own SD host | `SDIO_DIRECT_READ` makes `sdc_read` bypass the FPGA: the MCU reads the card itself (BL616: hardware SDH; RP2350: software 1-bit SDIO, `sdio.c:300`). Not applicable to the Icepi Zero, where the card is on the FPGA | n/a |
| MiSTer `hps_io` (original) | Linux on the ARM | ioctl download over a 16-bit bus at tens of MB/s | not comparable |

So the cores that "feel faster" are either small (few hundred KB) or use the FPGA-side direct SD mapping (PCEHero, Atari/Amiga/MSX disk images). Our 3.4 to 5.6 MB through a 64-byte ping-pong is the worst case of the companion's image protocol; the protocol was designed for kickstart-size images.

## 3. Improvement options (ranked by gain/risk)

| # | Change | Part | Needs bitstream? | Est. result | Risk |
|---|---|---|---|---|---|
| 1 | Remove (or compile out) the per-chunk `sdc_debugf("IMG %d: sending ...")` in `image_send_chunk`, and the other debug lines on the path; or stop the UART (`pico_enable_stdio_uart` off / `stdio_set_driver_enabled`) | RP2350 firmware (a rebuild of the PCEHero-style fork, source zip `PCEHero-Beta/PCEHero_RP2350_firmware_source.zip`, or the FPGA-Companion tree) | no | 800 us -> about 300 us per chunk, about 200 KB/s (est.): FF in about 17 s | very low. The only uncertainty is whether the 0.5 ms is really the print: that is the experiment |
| 2 | `IMAGE_FIFO_BITS(6)` -> 11 (2 KB, as the Neo repo). The firmware already sends `len = free FIFO space` per cycle, so no firmware change | RTL (`cps1_ecp5_top.sv:107`), one parameter | yes (seed round; CPS1 is tight at clk_hi 80 MHz) | the fixed 600 us/cycle is spread over 32x more bytes; per-byte cost then = SPI (about 1 us) + sector copy (about 1.4 us) = about 2.4 us -> about 400 KB/s (est.), FF in about 9 s | low to medium: the timing of the big LUT-RAM (use a DP16KD, the Neo build closed with 2 KB). With the Neo observation in 2 (no proven gain), do #1 first and measure |
| 3 | Bulk SPI in the firmware: `spi_write_blocking(buf, 64..2048)` for IMAGE_WRITE and a tight loop (or DMA) for the sector copy instead of one call per byte | RP2350 firmware; for the sector read direction the FPGA needs a prefetched `data_out` (`sd_card.v` CMD 3, one byte lookahead from `doutb`), because bytes then come back to back (the comment in `mcu_spi.v:34-43` only guarantees the MOSI direction at high clocks) | MOSI part: no; MISO part: yes | 2 to 3x on the per-byte part | medium |
| 4 | **Direct mode** (as PCEHero): declare the container as a drive instead of an `<image>` (`cps1.xml:30`), let the firmware's existing drive path (`sdc_image_open`, `lktbl` link map, `sdc_image_enable_direct`, sdc.c:556-780) send the start sector once, and add a small RTL loader that sets `rstart[drive]` with a sector number to `sd_card.v`, takes the sector from `outen/outaddr/outbyte` (ports already wired, `sd_rd`/`sd_wr` tied to 0 in `cps1_ecp5_top.sv:117`) and feeds the existing byte loader. The RP2350 and the SPI link are out of the data path | RTL (new sector loader FSM replacing the FIFO read in `rom_loader_sd.sv`), XML (generated into the bitstream via `tools/mkxml.sh`); firmware unchanged | yes | per sector: CMD17 + 512 B = 0.15 to 0.5 ms (est.), the byte loader at 0.8 us/byte = 0.41 ms; serial = 0.6 to 0.9 ms per sector = 0.6 to 0.85 MB/s, FF in 4 to 6 s. With a second 512 B buffer (ping-pong) and the loader gap cut from 32 to about 8 clk_lo (see 5) the SD speed is the limit: 1 to 2 MB/s, FF in 2 to 4 s | medium. Needs a contiguous file (link-table length 4, sdc.c:762; a freshly copied file on a clean FAT32 card normally is; if not, the firmware falls back to MCU sector translation = one IRQ round trip per sector, about the same as today). Verify first in the Verilator sim (the repo has a loader testbench) |
| 5 | Cut `gap <= 6'd31` in `rom_loader_sd.sv:66`. Today 0.8 us/byte = 1.25 MB/s cap. Only matters after #4 (or #2 with #3) | RTL | yes | removes the 1.25 MB/s ceiling; the comment says `jtframe_dwnld` has a one-byte pending buffer and lost bytes at 8 clk, so find the real minimum in the sim before changing | low |
| 6 | Port the Neo "refill watchdog" (`neogeo-ecp5-45f/src/ecp5/companion/sd_card.v`, 6 lines) | RTL | yes | none (robustness: a lost IRQ stalls the load for ever) | low |
| 7 | Compress the container (zlib/LZ4 in FPGA) | RTL + tool | yes | not worth it: the transport, not the volume, is the limit once #4 is in | high effort |

Recommended order: **#1 now** (rebuild firmware, no bitstream, one measurement run with the poller to confirm 80 -> about 200 KB/s). If the print is not the cause the measurement says so cheaply. Combine #2 (one-parameter bitstream) with the next bitstream that is built anyway (it is a seed-round item). Plan #4 as the real fix; #5/#6 ride along with it.

## 4. What the live log says (/tmp/ext2tmp/cps1_loadpoll.log, 148 samples, epoch 1797428223 to 1797428441)

Time axis = the VS frame counter w9 divided by 59.6 Hz (better than the 1 s epoch stamps, a probe read takes about 1.2 s).

| | Load 1 (from the log start) | Load 2 |
|---|---|---|
| ioctl_addr (w10) at the first sample | 4,316,287 (already running when the poll started) | 71,807 |
| ioctl_addr at the end | 5,570,623 = 0x55003f (container about 5.57 MB) | 4,521,023 = 0x45003f (about 4.52 MB) |
| bytes seen over the sampled part | 1,171,200 in 14.6 s | 4,342,912 in 54.4 s |
| rate | **80.2 KB/s** | **79.8 KB/s** (interval rates 78.7 to 81.1) |
| w6 (bytes received) delta = w10 delta | yes | yes: no bytes lost between SD and loader |
| `rom_data_avail` high in | 0 of 12 samples | 0 of 44 samples |
| `spi_irqn` low in | 0 | 1 of 44 samples (2 %) |
| `loading` / `ioctl_downl` / `dwnld_busy` / `hold_rst` | all 1 until the end | all 1 until the end |

Derived: 80 KB/s = 156 sectors/s = 1250 chunks of 64 B/s = **800 us per chunk**. Extrapolation for the files: Final Fight 3,473,472 B = 43 s; 4.52 MB = 56 s (measured); 5.57 MB = 70 s.

After the last byte: `w11` goes from `0x0008de0c` (loaded = 1, hold_rst = 1) to `0x0000de0c` within one sample (about 1.2 s): `hold_rst` (jtframe RAM erase / init flag) and `game_rst` (`gcnt` 65535 clk_hi = 0.8 ms) release almost at once. So the "picture only 13 to 23 s after load-done" that was reported is **not** the loader or the memory init; it is the game booting (Final Fight: RAM test screens, attract) or the HDMI side, and is not covered by the probe words polled (w6, w9, w10, w11). The earlier "picture after about 95 s" for Final Fight fits 43 s load + OSD selection + boot, not the 10 s estimate.

## 5. What is still not measured (and how)

1. Share of the debug print in the 800 us: run the same poller with a firmware without the `image_send_chunk` print (option 3.1). If the rate does not rise, then the cost is in the SPI/FatFS part; then time one cycle with a GPIO toggle in `image_send_chunk`.
2. Real split of a cycle: toggle a spare RP2350 GPIO at IRQ entry, after `sdc_rom_image_get_buffer`, after `f_read` and after `IMAGE_WRITE` (logic analyser/scope), or read `time_us_32()` and print four deltas once at the end of the load.
3. Time of one FPGA sector read (CMD17 + 512 B) with this card (`sd_rw.v`): add a probe word with a free-running clk_lo counter latched at `mcu_request` MCU_REQ_READ -> MCU_READY2TRANSFER. It decides how fast option 4 can be. The card class also matters (single block reads on cheap cards are often 0.3 to 1 ms).
4. Minimum safe `gap` in `rom_loader_sd.sv` with `jtframe_dwnld` and `jtframe_sdram64` (simulation, the loader testbench) for option 5.
5. Is the file on the card contiguous? (firmware debug line "Short link table ok with 1 entries"/lktbl length 4 only appears for drives; the container is an image today.) Check with `fsck.fat -v` or `fatcat` on the card or the file's cluster chain before relying on option 4.
6. The time from "loaded" to the first game picture (w56 visible pixels, w59 vstarts) is not logged by the current poller: add w56/w59 to the poll to separate game boot from loading.
7. Which firmware build is on the board (stock FPGA-Companion RP2350 UF2, or the PCEHero fork with CD changes): the print and chunk logic is in both, but confirm with the debug UART (921600 baud, 8N1) once: the lines `SDC: IMG 1: sending 64 of ...` should scroll at about 1250 per second.

## 6. Source references

- CPS1: `src/ecp5/cps1_ecp5_top.sv:107` (sd_card, IMAGE_FIFO_BITS(6), CLK_DIV 1), `:117` (sd_rd/sd_wr tied 0), `:120-127` (loader), `:130-145` (game_rst, gcnt); `src/ecp5/companion/sd_card.v:40, 267-326, 396-414, 700-771`; `rom_loader_sd.sv:62-82`; `sd_rw.v:85-94, 256, 292`; `sdcmd_ctrl.v:125-136`; `mcu_spi.v`.
- FPGA-Companion (`/Volumes/External II/tools/FPGA-Companion/src`): `sdc.c:44-83` (sector read through the FPGA, byte per call), `:127-139`, `:387-450` (`image_send_chunk`), `:452-472` (`sdc_rom_image_get_buffer`), `:474-554` (`sdc_handle_event`), `:556-570, 632-650, 666-780` (drive direct mapping, image start); `rp2040/mcu_hw.c:527-587` (SPI init 20 MHz, per-byte transfer), `:1894-1901` (192 MHz, stdio UART 921600); `bl616/mcu_hw.c:986-1020` (BL616 SPI), `bl616/sdc_direct.c`, `rp2040/sdio.c:300`; `debug.h` (printf-based `debugf`).
- Neo Geo repo: `README.md` Updates 18 and 19; `src/ecp5/companion/sd_card.v` (watchdog); PCEHero: `rtl/mistle/sd_card.v:116-141, 316-324`.
