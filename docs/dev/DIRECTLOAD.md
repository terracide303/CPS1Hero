# Direct-mode SD loader for the .cps1 container (beta6)

Status 2026-12-16: RTL written, simulated (iverilog, real `sd_card.v`/`sd_rw.v`/`sdcmd_ctrl.v`/`rom_loader_sd.sv`/`jtframe_dwnld` against an SD card model), synthesised, bitstream built, timing passes (section 6). **Confirmed on the board by Dennis (2026-12-16): about 2.5 s for a 5.57 MB game, picture 4 to 5 s after the load starts, OSD directly after boot** (see docs/dev/STATUS.md). Branch `directload` merged into `main`.

Working example looked at: `PCEHero/rtl/mistle/pce_companion.v:245-300` (rom loader client of `sd_card.v`: `sd_rd`/`sd_sector`/`sd_done`, bytes straight from `sd_outen`/`sd_outaddr`/`sd_outdata`), `sd_card.v` here (`:517-521` direct start + request, `:665-675` SDC cmd 6) and the firmware `FPGA-Companion/src/sdc.c:556-570` (`sdc_image_enable_direct`) + `:736-780` (`sdc_image_open`: link map, cmd 4, cmd 6).

## 1. What it does

Before (beta1..5): SD card -> FPGA -> RP2350 (sector by sector over SPI) -> back into a 64-byte FIFO -> `rom_loader_sd` -> `jtframe_dwnld` -> SDRAM = measured 80 KB/s (docs/dev/LOAD-SPEED.md), Final Fight 43 s.

Now: the RP2350 only tells the FPGA once **where the file starts**; the FPGA reads the sectors from the card itself (4-bit, 10 MHz) and the RP2350 is no longer in the data path. Final Fight is expected in about 1.5 to 3 s (card dependent, see 5).

```
RP2350 (once):  SDC cmd 4 (drive 0 inserted, size)  +  SDC cmd 6 (drive 0, start sector, only if the file is one contiguous run)
FPGA:  cps1_sd_direct  --rstart/rsector (file relative sector n)-->  sd_card.v  --CMD17-->  SD card
       sd_card.v adds the start sector (direct) -------------------->  4-bit data -> outen/outaddr/outbyte
       2 x 512-byte RAM (ping-pong): the SD card reads sector n+1 while the loader drains sector n
       -> data_avail/data/data_strobe  (same interface as the old FIFO)  -> rom_loader_sd -> ioctl -> jtframe_dwnld -> SDRAM
```

New files: `src/ecp5/companion/cps1_sd_direct.sv` (the reader), `src/ecp5/companion/cps1_sdload.sv` (wrapper: sd_card + reader + old FIFO route + loader + source mux, shared by the top and the testbench). Changed: `rom_loader_sd.sv` (inputs `fast`, `wr_busy`, `abort`), `sd_card.v` (output `dbg_direct0`), `cps1_core.v` (output `dwnld_we`), `cps1_ecp5_top.sv`, `cps1.xml`, `build_b.sh`.

## 2. Interface (unchanged towards the core)

* `ioctl_downl / ioctl_index / ioctl_wr / ioctl_addr / ioctl_dout`, `loading`, `loaded`, the 24 trailer bytes `meta`/`meta_ok`: identical to before. The last 64 bytes of the container are still captured and not sent to the core. `jtframe_dwnld` is untouched.
* **Pacing**: the old loader waited a fixed 32 clk_lo per byte (jtframe_dwnld has only a one-byte pending buffer). In direct mode the loader waits 8 clk_lo per byte **and** until `jtframe_dwnld` has no write pending (`prog_we` of the core, exported as `dwnld_we`, synchronised into clk_lo). One byte in flight at most, so no byte can be lost, whatever the SDRAM latency (the testbench varies it, 6 to 13 clk_hi per write).
* A new mount while a load runs aborts the running load (`abort`, `loaded` goes low, game reset stays on) and restarts.

## 3. What the firmware does (no new firmware needed)

The RP2350 firmware (FPGA-Companion) already has everything: for a `<fileselector index="N">` (a *drive*) `sdc_image_open()` opens the file, builds the FatFS link map (`CREATE_LINKMAP`), sends **SDC cmd 4** (inserted + size) and, **only if the link table has exactly one entry (contiguous file)**, **SDC cmd 6** with the start sector (`sdc.c:762-776`). The command exists since FPGA-Companion 2025-07 (commit 9259cb7 "Preparations for direct SD IO"); `strings` finds `enable direct mapping` in `PCEHero-Beta/fpga_companion_pcehero_rp2350.uf2` (v1.4.37-17-g47ca358) and `68KHero-testdata/release/fpga_companion_standard_rp2350.uf2`. PCEHero uses this path for its HuCards. The CPS1 menu used an `<image>` (ROM image, SDC cmd 8, the slow FIFO route) until beta5.

Which firmware is on Dennis's Icepi board cannot be established without the board. What is known: PCEHero's firmware is FPGA-Companion `v1.4.37-17-g47ca358` (RP2350/PICO2, its UF2 contains the cmd 6 code path and PCEHero's HuCard loading relies on it); the 68KHero session flashed that same UF2 on the owner's Icepi on 2026-12-10 ("the SAME RP2350 firmware serves both cores"), so the board most likely has it. How to check in one minute with the board: after the first load read probe w20 (`cmd_seen` bitmask, bit 6 = SDC cmd 6 received) and w53 flag bit1; or watch the debug UART for `DRV 0: enable direct mapping @...`. If it is missing the game still loads (translation fallback, section 3) and the slow route stays available; only then would a firmware update be needed (docs/dev/FIRMWARE-QUIET.md is the optional extra for the slow route).

What changed on our side:
* `cps1.xml`: `<fileselector label="Game (.cps1)" index="0" ...>` is now the game picker (drive 0). The old `<image index="1">` stays as **Setup > Game (slow)**, the fallback.
* `cps1.ini`: the game is saved as `drive0=/sd/game.cps1` (was `image1=`). **Remove an old `image1=` line**, otherwise both are loaded at power-up (the firmware mounts drives before images, so drive0 is loaded first and the image is then rejected, but the clean fix is to delete the `image1=` line).
* The XML is 741 bytes gzipped (was 722): `XML_GZIP_LEN=741`, so beta6 cannot be made by patching a beta5 bitstream.

Fallbacks, from fast to slow, all in the same bitstream:

| Situation | What happens | Speed (sim, 1.0 = see section 5) |
|---|---|---|
| file contiguous, cmd 6 arrives | FPGA reads the card alone | fastest |
| file **not contiguous** (no cmd 6) | `sd_card.v` raises the IRQ for every sector, the firmware translates the sector number through its link table (`sdc_handle_event`, existing code) and sends SDC cmd 2; the FPGA still reads the card itself | still many times the old speed |
| cmd 6 late (arrives after the first sector request) | the first sector goes the IRQ way, the rest direct | no visible loss |
| direct reader misbehaves on some card | pick the game in **Setup > Game (slow)** (old FIFO route, SDC cmd 8, unchanged) | 80 KB/s |
| even that is too slow / noisy | the quiet firmware build (docs/dev/FIRMWARE-QUIET.md) | about 2x |

## 4. Design details of `cps1_sd_direct`

* Starts on `image_mounted[0]` (SDC cmd 4 for drive 0) with the size from `image_size`. Waits 1.6 ms (cmd 6 follows cmd 4 within microseconds), then offers the file to `rom_loader_sd` (`sel_strobe`, retried every 256 clocks until accepted; it is busy a moment after a previous game).
* Producer: one CMD17 in flight, into a free buffer (`rstart`/`rsector` held until `rdone`; sd_card needs the request held in the IRQ route, and drops it after `rdone` so it is not repeated). Consumer: `data_avail` = the current buffer is full; `data` = RAM output (SCUBA `sector_dpram` x2, the DP16KD netlist already proven in `sd_card.v`, read latency 2, guarded by a 4-clock hold after each pop).
* `sd_card` input `rom_image_accepted` is masked while the direct reader owns the loader, so no spurious RP2350 IRQ is raised.
* Source mux in `cps1_sdload`: direct reader owns the loader from mount to the last byte; a later SDC cmd 8 selection (slow route) takes it back.
* No CRC check of the sector data (sd_rw.v does not check it either; unchanged behaviour). No error recovery beyond sd_rw's own retry on a missing start bit.
* Limit: files up to 31 MiB (same as before). Sector numbers are 32 bit (SDHC only, as before).

## 5. Simulation result

Testbench `sim/sdload_tb.sv` (run: `tools/sdload_sim.sh`, iverilog; sources are copied to /tmp/ext2tmp because iverilog cannot take the space in "External II"; about 10 minutes). The DUT is the real `cps1_sdload` (= real `sd_card.v`, `sd_rw.v`, `sdcmd_ctrl.v`, `rom_loader_sd.sv`, `cps1_sd_direct.sv`) at 40 / 80 MHz, SD clock clk_lo/4 = 10 MHz, against `sim/sdcard_model.v` (SDHC, runs the whole init CMD0..CMD16 and CMD17 with 4-bit data, adjustable card access time) and the real `jtframe_dwnld` with an SDRAM write model (random acknowledge 6 to 13 clk_hi per write). The "firmware" in the testbench does what the RP2350 does: SDC cmd 4 + cmd 6, or answers the sector IRQ (cmd 1 / cmd 2), or pushes the file through the old image FIFO (cmd 8, 700 us per 64-byte chunk). Checked per run: every ioctl byte, every byte in the SDRAM model (all present, none wrong, one write per byte), the 24 trailer bytes. **ALL PASS (7 tests, 0 failing checks).**

| Test | Result (100 KB container, 201 sectors) |
|---|---|
| T1 direct mode (cmd 4 + cmd 6), card access time 0 us | 27 ms = **3.8 MB/s** (loader + SDRAM write ceiling about 3.6 MB/s; the SD wire time is 134 us per sector = 3.8 MB/s) |
| T1 direct, card access time 100 us | 46 ms = **2.2 MB/s** |
| T1 direct, card access time 300 us | 86 ms = **1.2 MB/s** |
| T2 second game after the first (new mount, restart) | correct |
| T3 no cmd 6, firmware translates every sector (IRQ per sector), model firmware latency 0 / 50 us, card 100 us | 2.1 / 1.8 MB/s (real RP2350: expect 0.4 to 1 MB/s, est., about 0.3 to 1 ms per IRQ round trip incl. its debug print) |
| T4 fragmented file (2 fragments), translation | correct, 201 translated sectors |
| T5 new mount while a load is running | aborted and restarted, second game byte-exact |
| T6 old FIFO route (cmd 8, 64 B FIFO, 700 us per chunk) | **88 KB/s** (board: 80 KB/s) - confirms the model |
| T7 direct again after the old route | correct |

Extrapolation (est., SD card dependent): Final Fight 3,473,472 B: card access time 0 / 100 / 300 us = 0.9 / 1.6 / 2.9 s (was 43 s). Typical SD cards need 100 to 300 us for a single-block read (est.), so expect 1.5 to 3 s. With `SD_CLK_DIV` 0 (20 MHz SD clock) the sim shows no gain at access time 0 (the loader/SDRAM side is then the limit at 3.6 MB/s) and about 10 to 15% when the card latency dominates: not worth the timing risk now.
Not covered by the simulation: real card timing quirks, real RP2350 timing, the HDMI/game side (unchanged), and the real `jtframe_sdram64` write latency (the testbench uses a model of 6 to 13 clk_hi per write; the byte-wise flow control on `dwnld_we` makes the pacing adaptive, so a slower SDRAM only lowers the speed). A quick run of the old Verilator core harness (`LOAD_GAP=8`, compares the first 64 words of each region) also showed no mismatch.


## 6. Build result

Bitstream (outside git): `/Volumes/External II/tmp/cps1-out/cps1_beta6_direct.bit` (687,097 bytes), build `build/b23`, source = the commit that carries this note. Synthesis (yosys-slang + abc9, `tools/build_b.sh build/b23`): LUT4 22,021 (beta4: 21,489), DP16KD 29 of 108 (+2 for the two sector buffers), TRELLIS_FF 17,428, MULT18X18D 25, TRELLIS_IO 21; `inout` ports checked in the JSON (IO_sdram_dq x16, sd_cmd, sd_dat x4 are `inout`, explicit TRELLIS_IO cells present).
nextpnr (ECP5-45F CABGA256 speed 6, seeds one at a time, nice 19): seed 1 75.93, 2 77.65, 3 75.29, 4 68.45, 5 77.63, **seed 6 82.08 MHz PASS** (clk_dq/clk_hi, target 80), clk_lo 48.59 (40), clk_pix 54.61 (27), clk_x5 204.6 (135): all PASS, 6 of the allowed 12 seeds. Packed with `ecppack --compress --freq 62.0 build/b23/b_s6.cfg`. XML menu ROM 741 bytes (the host parse test `tools/xml_check.sh` lists the 6 root rows, the first is the new fileselector).
Rebuild: `tools/build_b.sh build/b23 && THRESH=80 tools/pnr_until_pass.sh build/b23 src/ecp5/cps1_icepi.lpf b 1 12` (use the /tmp/ext2tmp/cps1 symlink: the scripts do not cope with the space in "External II").

## 7. Probe words (JTAG, appended after w50: w0..w50 are unchanged)

| word | content |
|---|---|
| w51 | bytes handed to the loader by the direct reader (== file size when done) |
| w52 | `{sectors finished [31:16], sectors needed [15:0]}` |
| w53 | `{load time in ms [31:16], translated-sector IRQs mod 256 [15:8], flags [7:0]}` |
| w54 | `{.., use_direct [16], translated-sector IRQs [15:0]}` |

w53 flags: bit0 mount seen (cmd 4), bit1 cmd 6 seen (**1 = direct start sector received**), bit2 loading, bit3 done, bit4 SD request pending, bit5 size rejected (file smaller than 4 KB or over 31 MiB), bit6 cmd 6 late/missing at the first sector request, bit7 not the first mount since power-up (a previous load was replaced).
Load time = w53[31:16] ms (counts from the loader accepting the file to the last byte); bytes/time = MB/s. w54[15:0] = 0 means no sector was translated by the RP2350 (pure direct mode); equal to the sector count means no cmd 6 (fallback translation). The old w20 (`cmd_seen` bit 6 = SDC cmd 6 seen at all) and w6 (bytes received by the loader) still work.

## 8. How to test on the board

Needs: beta6 bitstream (`cps1_beta6_direct.bit`, not in git), **no new firmware** (stock/PCEHero RP2350 firmware v1.4.x with direct mode). Flash it with `--write-flash` (he carries the board to a monitor).

1. **SD card: the game file must be contiguous.** Check on the Mac with the card in a reader: `tools/check_contiguous.py --mount /Volumes/<card> game.cps1 games/*.cps1` or on a dd image `tools/check_contiguous.py card.img '*'` (FAT32, read only). It prints start sector and number of cluster runs; `CONTIGUOUS` = fast route. Typical cause of fragments: a nearly full card, many deleted/rewritten files. Fix: copy the files to a freshly formatted FAT32 card (biggest game first, one file at a time; do not copy in parallel).
2. `cps1.ini` on the card: `drive0=/sd/game.cps1` (see `examples/cps1.ini`) and **no `image1=` line**. Or no cps1.ini: pick the game in the OSD.
3. Power on, colour bars, Select+Start, **Game (.cps1)**, choose the file. LED0 (loading) is on for about a second or two instead of 43 s.
4. Read the probe (same JTAG tool as before): w53 flags should show `0x0f` or `0x0b`...: bit1 (cmd 6) = 1, bit3 (done) = 1, bit6 = 0; w51 = file size; w52 equal halves; w53[31:16] = ms; w54[15:0] = 0.
5. If w53 bit1 = 0: the firmware did not send cmd 6 (file fragmented, or an old firmware): w54 then counts the translated sectors, the load still works but is slower. Run `check_contiguous.py`.
6. If the game does not start or the data is wrong (picture garbage): pick it via **Setup > Game (slow)** to see whether the container itself is fine, and report w51..w54 and w20.

Debug UART (921600 baud) of the RP2350 shows `DRV 0: Short link table ok with 1 entries`, `DRV 0: enable direct mapping @<sector>` when cmd 6 is sent.

## 9. Not done / next

* `IMAGE_FIFO_BITS` of the old route is 6 (unchanged): the slow fallback stays 80 KB/s; raising it to 9 (512 B, as MiSTle MiniMig) is a one-parameter bitstream change (`IMAGE_FIFO_BITS` parameter of `cps1_sdload`) if the slow route ever matters.
* SD clock: `SD_CLK_DIV` = 1 (10 MHz, as beta1..5). PCEHero runs this board at CLK_DIV 0 (about 20 MHz) at the cost of a timing risk on the SD pins; halves the wire time per sector.
* CMD18 (multi-block) in `sd_rw.v` would remove the per-sector command overhead and card latency; only worth it if the board shows that the card latency dominates (w53 time / w52 sectors).
* Tested on the board by Dennis (one card, one contiguous file); other cards are not tested. CRC of the sector data is not checked.
