# Build notes

What the build looks like, what the numbers are, and the problems that cost time. This replaces the old per-build log; the facts that still matter are here. Design and memory layout are in [../ARCHITECTURE.md](../ARCHITECTURE.md) and [PLAN.md](PLAN.md), the SD loader in [DIRECTLOAD.md](DIRECTLOAD.md).

## Toolchain and numbers

The flow is yosys (synth_ecp5 with abc9) and nextpnr-ecp5 for the ECP5-45F (CABGA256, speed grade 6), packed with ecppack. The top level is `src/ecp5/cps1_ecp5_top.sv`. It has a PLL for 80/40 MHz (core and SDRAM), a 27 MHz pixel clock and a 135 MHz serializer clock for HDMI. `src/top/cps1_fmax_top.v` is the older core-only top used to measure the speed of the core with the SDRAM controller and without video and firmware.

Release beta6 uses 22,021 LUT4 plus 2,429 CCU2C, 17,428 flip-flops, 29 of 108 block RAMs and 25 MULT18X18D. With seed 6 nextpnr reports 82.08 MHz on the 80 MHz clock, 48.59 MHz on the 40 MHz clock, 54.61 MHz for the pixel clock and 204.6 MHz for the serializer clock.

The 80 MHz SDRAM/video clock is the one that decides the build. The critical path is the direct-mapped ROM cache: the 256 valid flops, the tag compare, the slot request and the SDRAM request. Roughly one seed in 6 to 26 closes timing at 80 MHz. At 72/36 MHz timing closes easily, but the 68000 (fx68k) needs its phase enables at least two clocks apart and 5/18 of 36 MHz gives 1.8, so the game does not boot. The original jtframe design at 96 MHz does not close on this chip (71 to 75 MHz). The paths between the 80 and 40 MHz domains through the fx68k bus logic are multicycle in reality (the CPU is enabled every fourth 40 MHz clock), but nextpnr cannot express that and counts them as single-cycle.

Tag RAM in block RAM (the jtframe default) is slower in nextpnr (55 to 62 MHz) than the LUT-RAM tags used here.

## Problems that are easy to hit

- Altera-isms in the jtcores code: `cache_size: 2kB` has to instantiate the large cache module (otherwise the CAM cache grows to 258k LUT4), and `ramstyle="m9k"` attributes have to be stripped (`attrmap`).
- The `sector_dpram` of `sd_card.v` maps to about 18k LUTs unless it is written as a single always block with read-first behaviour and `(* no_rw_check *)`.
- The EHXPLLL blackbox parameters have to default to strings, or nextpnr stops while writing the bitstream with "Expecting string value but got integer 0".
- The SPI clock glitch filter of the SD/MCU code is a combinational loop and is built with `NO_FILTER`.
- `inout` ports: the yosys-slang front end in the oss-cad-suite turns `inout` plus `assign x = oe ? v : 1'bz` into a plain output. The SDRAM data bus and the SD CMD/DAT pads then have no output enable and no input path. The Verilator simulation cannot show this because it uses split ports. The design uses explicit `TRELLIS_IO` primitives (21 pads) together with `-D SDRAM_SPLIT` (a patched `jtframe_sdram64`) and `-D SDIO_SPLIT` (split ports in `sd_card`, `sd_rw`, `sdcmd_ctrl`). After every synthesis, check in the final JSON that the pad cells are `TRELLIS_IO` with direction inout.
- YM2151 and OKI clock enables: `jtframe_frac_cen` with a 14-bit counter truncates the modulus 40000 to 7232 and makes the sound chips run about 5.5 times too fast. The core uses a 16-bit width. The simulation had the same bug, so it looked fine there. Counting clock enables per second on the board with the JTAG probe found it (expected 3,579,000 / 1,789,500 / 1,000,000 per second for FM, FM/2 and OKI).
- Audio clicks: the left/right sample crosses from the 40 MHz domain to the pixel clock without synchronisation. A value that changes at the sampling instant (for example -1 to 0) is read as 0x7fff/0x8000. `cps1_video.sv` accepts a sample only when two consecutive pixel-clock samples agree.
- HDMI start-up: the serializer is aligned once to the pixel clock and the PLL lock is held for 1 ms before video starts, so the picture comes up the same way each time.
- OSD and the firmware: the firmware stops forwarding pad events while the OSD is open, so the FPGA clears the pad and keyboard state while the OSD is visible. Otherwise a held Select+Start is never seen as a new edge. Menu labels have to fit the 128x64 OSD; an overlong label made the OSD redraw continuously and kept the firmware busy.
- Testing: picture and sound should be checked with the USB cable to the PC unplugged (USB power gave a flashing or black picture on the test board). JTAG can be read with it plugged in.

## Menu patching without a rebuild

The menu is an XML file compressed with gzip and stored as block RAM initial data (`XML_GZIP_LEN` = 728 bytes). `tools/mkxml.sh` builds it and pads the gzip stream with zero bytes to that length; the firmware ignores bytes after the stream. A menu change that keeps the size can be put into an existing bitstream without place and route: `tools/patch_xml.sh` unpacks the bitstream with `ecpunpack`, swaps the initial data with `ecpbram` and packs it again with `ecppack --compress --freq 62.0`. Round trips of an unchanged bitstream are byte-identical. `tools/xml_check.sh` parses the generated XML with the real FPGA-Companion `puff.c`, `xml.c` and `config.c` on the host.

## JTAG probe

`src/ecp5/jtag_dbg.v` shifts out a block of status words (SDRAM read-back of the reset vector and first graphics words, SPI and SD command counters, sound clock-enable counts, Z80 and YM activity, HDMI timing, OSD latency). The words are described in the comments of `src/ecp5/cps1_ecp5_top.sv` from the line "status + JTAG debug probe". Words are LSB first, in the reverse order of the concatenation list: the highest word is the first item. The compact default probe has 44 words; `-D CPS1_BIG_PROBE` and `-D CPS1_TRACE_PROBE` select larger ones.

## Simulation

`sim/cps1_sim.cpp` and `tools/sim_build.sh` run the whole core in Verilator: the container goes through `jtframe_dwnld` into jtframe's C++ SDRAM model, the game is released from reset and PPM frames are written. At 80/40 MHz Final Fight reaches its self-test screen (colour RAM and work RAM OK) one to four seconds after reset. `tools/run_tests.sh` runs the iverilog testbenches (aspect and line buffer, DIP metadata, mixer, loader, HDMI serializer, SD direct loader). A simulation that passes does not show wrong pad directions or wrong clock enables; see the problems above.

## Build history in short

- Phase 1 (study): synthesis of the blocks alone gave main CPU 5.8k, sound 5.8k, video 3.6k and SDRAM controller 0.76k logic cells, 16 block RAMs.
- Core plus jtframe SDRAM controller at 80/40 MHz: 17.2k logic cells, 20 to 22 block RAMs, 9 seeds reached 68 to 78 MHz on the 80 MHz clock.
- Full top with companion, HDMI and probe: about 21.8k cells at first, 22k with the scanline engine, mixer and direct loader.
- First game on the board: Final Fight attract mode in colour and moving. Mercs and Strider followed.
- beta1 to beta6 added: per-game DIP metadata in the container trailer, aspect 4:3 with pillarbox, boot to colour bars, scanlines (CRT-Lite kernel, `src/ecp5/cps1_lines.sv`), a three-channel mixer (`src/core/cps1_mix.v`), pad swap and turbo, a restructured menu, and the direct-mode SD loader (about 2.5 s for a 5.57 MB game).
- Not confirmed on a board: player 2, turbo, saving the scanline setting.
