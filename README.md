# CPS1 for the Icepi Zero 45F (Lattice ECP5 LFE5U-45F)

Capcom CP System 1 arcade games on an Icepi Zero 45F: HDMI video and sound, SD card game loader, USB pads / keyboard / DB9 through the FPGA-Companion (RP2350). The game logic is Jotego's jtcps1 core (jtcores / jtframe, GPL-3.0-or-later; credit: Jose Tejada, https://github.com/jotego/jtcores), ported to the open-source ECP5 toolchain (yosys + nextpnr-ecp5). Licence of this repo: GPL-3.0-or-later (see LICENSE, NOTICE). The repo is private for now.
The repo never contains ROMs, game images or bitstreams; you convert your own MAME romsets (docs/CONVERTING.md).

## Status (beta)
* Works on the board: Final Fight (attract mode, video, sound, SD loading). Verified by the owner's tests; sound verified through the JTAG probe, listening test in progress.
* Pick any converted `.cps1` file from the SD card in the OSD (`Select+Start`, F12 or the USER button -> Game (.cps1)); the core resets and starts it without a power cycle (verified in simulation; board test pending).
* Per-game settings come with the file (docs/CONTAINER.md): DIP defaults, and the OSD options Free play, Flip screen, Difficulty, Service, Test mode work on any game whose MRA has those dips. `Save settings` writes `cps1.ini`.
* Not supported: CPS1.5 / QSound games and CPS2 (other cores), vertical rotation, the rotary dial of Forgotten Worlds (buttons only), a second DB9 (pad 2 comes through USB or the keyboard).
* Only Final Fight has been tested; other CPS1 sets are expected to work per the jtcps1 MRAs but are unverified.

## Quick start
1. Flash `cps1_beta1.bit` (`openFPGALoader -f`) to the Icepi Zero; FPGA-Companion firmware on the RP2350 with the CPS1 core XML (built in).
2. SD card: `cps1.ini` (`image1=/sd/game.cps1` or your file) and your `.cps1` files. Convert with `python3 tools/make_cps1.py` (docs/CONVERTING.md).
3. Controls: docs/INPUTS.md. Test checklist: docs/MORNING.md.

## Documents
docs/PLAN.md (architecture, memory map, clocks), docs/STATUS.md (history, lessons, build results), docs/CONTAINER.md (.cps1 format), docs/CONVERTING.md (owner's converter guide), docs/INPUTS.md, docs/MORNING.md (owner test list), docs/TEST-REQUEST.md (JTAG probe word maps).

## Build (open-source toolchain only)
`export PATH=<oss-cad-suite>/bin:$PATH`; `tools/build_b.sh build/b` (yosys-slang synth_ecp5), `THRESH=80 tools/pnr_until_pass.sh build/b src/ecp5/cps1_icepi.lpf b 1 14` (nextpnr, one seed at a time; a pass is clk_dq >= 80 MHz), `ecppack --compress build/b/b_sN.cfg out.bit`. Clocks: 80 MHz SDRAM/video, 40 MHz 68000 + Z80 + sound, 27 MHz pixel / 135 MHz TMDS, 768x448 at 59.64 Hz.
Simulation: `tools/sim_build.sh` + `sim/cps1_sim.cpp` (Verilator; `RELOAD_AT=n` loads a second container after n frames), `sim/loader_tb.sv` and `sim/dipmeta_tb.v` (iverilog).
