# Release history (moved here from the old README)

This is the text of the project README as it was before the README became the project page (commit 4f90c8c and earlier),
kept unchanged so nothing is lost. The current status is in the top-level README.md; user-facing release notes are on the
[Releases page](https://github.com/terracide303/CPS1Hero-Release/releases) of CPS1Hero-Release. Paths such as
`cps1.ini`, `docs/PLAN.md` below are the old locations: `cps1.ini` is now `examples/cps1.ini`, the developer docs are in `docs/dev/`.

---

# CPS1 for the Icepi Zero 45F (Lattice ECP5 LFE5U-45F)

Capcom CP System 1 arcade games on an Icepi Zero 45F: HDMI video and sound, SD card game loader, USB pads / keyboard / DB9 through the FPGA-Companion (RP2350). The game logic is Jotego's jtcps1 core (jtcores / jtframe, GPL-3.0-or-later; credit: Jose Tejada, https://github.com/jotego/jtcores), ported to the open-source ECP5 toolchain (yosys + nextpnr-ecp5). Licence of this repo: GPL-3.0-or-later (see LICENSE, NOTICE). The repo is private for now.
The repo never contains ROMs, game images or bitstreams; you convert your own MAME romsets (docs/CONVERTING.md).

## Release notes: beta4 (cps1_beta4.bit)
New OSD (root: Game / Screen / Mixer / Setup, at most 4 rows per page): **Screen** = CRT scanlines (CRT-Lite from PCEHero), Aspect Fill / 4:3, Flip screen; **Mixer** = Main, FM music, OKI voice (0..32, 16 = normal); **Setup** = Controller (swap pads, turbo fire 1..3, turbo rate), Game options (free play, difficulty, test, service), System (autoload, save settings, reset). Details: docs/INPUTS.md. Beta3 fixes (pad works more than once, OSD labels fit) are included.
Not tested on the board yet: scanlines, mixer, controller page. Timing: best of 26 nextpnr seeds gives clk_dq 79.54 MHz against the 80 MHz target (every other clock passes); the SDRAM controller is the limit, not the new logic.

## Release notes: beta2 (cps1_beta2.bit)
What is new since beta1: OSD option **Aspect (Fill 16:9 / 4:3)** (the HDMI output stays widescreen 768x448; in 4:3 the FPGA draws the black bars and spreads the 384-pixel game picture over 597 pixels); **boot to colour bars** (no game starts at power-up; pick one in the OSD, or turn on **Autoload last game**); converter fixes (see below).

Tested on the board by the owner: Final Fight, Mercs, Strider (picture, sound, pad, picking a second game without power-cycling), SD loading, the HDMI start-up fix, sound.
Fixed in the converter but not tested on the board: Ghouls'n Ghosts and the other padding games (Ghouls'n Ghosts USA, Daimakaimura x2, Area 88, U.N. Squadron: the MRA pads 256 KB of FF with a literal `<part repeat=...>`, which beta1's converter dropped, so every later ROM region sat in the wrong place and the tiles were scrambled).
Not tested: the other ~85 games the converter can build, Save settings / Autoload, 4:3 mode on a real monitor.
Not supported: CPS1.5 / QSound games (Cadillacs, Punisher, Warriors of Fate, Slam Masters...), CPS2, vertical rotation, the rotary dial (buttons only), a second DB9 (pad 2 = USB pad or keyboard).

### Release notes: beta6 (direct-mode loader, `cps1_beta6_direct.bit`)
Confirmed on the board by the owner (2026-12-16): the mixer works, the Screen page (Scanlines CRT, Aspect 4:3 selected, normal picture) and the menu structure are seen on monitor photos. Not confirmed: player 2, turbo, scanline persistence via Save settings.
The game picker is now a *drive* (menu **Game (.cps1)**): the RP2350 sends the start sector of the .cps1 file once and the FPGA reads the SD card itself (docs/DIRECTLOAD.md). Load time confirmed on the board by the owner: a 5.57 MB game loads in about 2.5 s (picture 4 to 5 s after the start), instead of 43 s to 70 s; Final Fight is about 1 to 2 s. Needs the **file to be contiguous** on the card (check with `tools/check_contiguous.py`); a fragmented file still loads, slower. The old slow route is kept as **Setup > Game (slow)**. `cps1.ini` now uses `drive0=/sd/game.cps1`; `Save settings` writes it. `image1=` is the old slow route (65 to 70 s at power-up and the OSD is blocked meanwhile): remove an old `image1=` line. Four probe words (w51..w54) show bytes, sectors, load time and whether the start sector was received.

### SD card layout
* `/games/*.cps1` (any folder works): the converted games (see docs/CONVERTING.md). 
* `/cps1.ini` is optional (beta6: `drive0=/sd/game.cps1` is the game line; an old `image1=` line is the old slow route and must be removed; `Save settings` writes `drive0=` since beta6). The OSD `Save settings` writes it (last game + options). It is only used for the options; at power-up the board always shows colour bars until you pick a game, unless **Autoload last game** is On (saved in the ini the same way).
* Start: power on -> colour bars -> `Select+Start` on the pad (or F12 on a keyboard, or the board USER button) -> `Game (.cps1)` -> choose a file. Another file can be picked at any time.

### Converting your own ROMs
`python3 tools/make_cps1.py --mra <folder with the jtbin .mra files> --romdir <folder with your MAME zips> --out <output folder, not inside this repo> --all` (or give set names). `--suggest` shows which MRA each zip matches. Details: docs/CONVERTING.md.

## Status (beta)
* Works on the board: Final Fight, Mercs, Strider (the owner's tests); sound; HDMI start-up; game picker.
* Per-game settings come with the file (docs/CONTAINER.md): DIP defaults, and the OSD options Free play, Flip screen, Difficulty, Service, Test mode work on any game whose MRA has those dips.
* Limits: see "Not supported" above. Only the games listed as tested have been seen working.

## Documents
docs/PLAN.md (architecture, memory map, clocks), docs/STATUS.md (history, lessons, build results), docs/CONTAINER.md (.cps1 format), docs/CONVERTING.md (owner's converter guide), docs/INPUTS.md, docs/MORNING.md (owner test list), docs/TEST-REQUEST.md (JTAG probe word maps).

## Build (open-source toolchain only)
`export PATH=<oss-cad-suite>/bin:$PATH`; `tools/build_b.sh build/b` (yosys-slang synth_ecp5), `THRESH=80 tools/pnr_until_pass.sh build/b src/ecp5/cps1_icepi.lpf b 1 14` (nextpnr, one seed at a time; a pass is clk_dq >= 80 MHz), `ecppack --compress build/b/b_sN.cfg out.bit`. Clocks: 80 MHz SDRAM/video, 40 MHz 68000 + Z80 + sound, 27 MHz pixel / 135 MHz TMDS, 768x448 at 59.64 Hz.
Simulation: `tools/sim_build.sh` + `sim/cps1_sim.cpp` (Verilator; `RELOAD_AT=n` loads a second container after n frames), `sim/loader_tb.sv` and `sim/dipmeta_tb.v` (iverilog).
