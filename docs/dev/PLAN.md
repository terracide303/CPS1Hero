# CPS1 on ECP5-45F (Icepi Zero 45F) - Phase 1 plan

Status: study + yosys estimates. Nothing placed/routed yet, nothing on a board.
All numbers below were measured with `yosys read_slang` + `synth_ecp5` (Yosys 0.68, script
`tools/est/syn_blk.sh`) on blocks of the real upstream RTL, unless marked ESTIMATE.

## 1. Upstream (not committed; `ref/` is git-ignored)

| repo | commit | licence |
|------|--------|---------|
| jotego/jtcores (cores/cps1, modules/jtframe) | 63c5164 (2026-12-14) | GPL-3.0-or-later (SPDX headers: Jose Tejada Gomez, Andrea Bogazzi) |
| jotego/jt51 (YM2151) | 2ca6601 | GPL-3 |
| jotego/jt6295 (OKI MSM6295) | f55e8e2 | GPL-3 |
| ijor/fx68k (68000) | 0602ee4 | GPL-3 |
| jotego/jtcps (2023, archived) | 7d43855 | GPL-3 (old layout, still has a hand-written `jtcps1_sdram.v` = useful reference of the slot map) |

Note: the URL in the task (`jotego/jtframe`) no longer exists; jtframe now lives inside jtcores (`modules/jtframe`).
`jtcores` has a Go code generator (`jtframe mem cps1`) that writes `jtcps1_game_sdram.v`, `mem_ports.inc`,
`jtcps1_header.v`. It cannot be built here (Go module hosts are not reachable from this machine), so those
three files will be written by hand from `cores/cps1/cfg/mem.yaml` / `sdram.yaml` (small).
CPS1.5 (QSound, DSP16, Kabuki) and CPS2 are out of scope for now; the same tree supports them (`CPS15`/`CPS2` ifdefs).

## 2. Block list of the CPS1 core (`cores/cps1/hdl`, 25 files, 5.1k lines)

| block | what | clock |
|-------|------|-------|
| `jtcps1_main` | 68000 (fx68k, 10 MHz via cen) + inputs/dial/EEPROM glue | clk48 |
| `jtcps1_sound` | Z80 (T80s Verilog) + jt51 YM2151 + jt6295 OKI + filters/mixer | clk48 (cen 3.58 / 1 MHz) |
| `jtcps1_video` | CPS-A/CPS-B: mmr, dma (obj copy, row scroll), 3 scroll layers (tilemap/scroll), obj engine (table, line table, draw, line buffers), stars, colmix, palette, timing | clk (96) with pxl_cen 8 MHz |
| `jtcps1_ram` | 68000 RAM/VRAM/DMA access (SDRAM, or BRAM if `CPS_VRAM`) | |
| `jtcps1_eeprom`, `jtcps1_romcfg`, `jtcps1_header` | 93C46 EEPROM, ROM header (CPS-B config bytes) | |
| jtframe | SDRAM controller (`jtframe_sdram64`), slot multiplexers (`jtframe_ram*_Nslots`, `jtframe_rom_Nslots`), ROM caches (`jtframe_cache`), download (`jtframe_dwnld`), cen generators, dual RAMs, mixer/filters | |

Memory map in SDRAM (`sdram.yaml`): bank0 = 68000 RAM+VRAM (`ram` 16-bit RW, `vram` DMA reader), main ROM (cache 2 kB), Z80 ROM (cache 1 kB);
bank1 = OKI samples (256 kB); bank3 = gfx 32-bit (`obj`, `scr`, `star0/1`). Everything (program, gfx, sound, samples, RAM, VRAM) lives in SDRAM;
only small tables live in BRAM. Banks 2 and 3 are CPS2 / graphics split.
Download header is 64 bytes (CPS-B config), then regions main / snd / oki / gfx (MRA order, see `rom/` and the jtbin MRAs).

## 3. Altera/Quartus-only primitives

None in the core path (checked grep for altsyncram/altpll/lpm_*/alt*): `jtframe_ram*`/`dual_ram*` are inferred memories, `jtframe_sdram64`
is plain Verilog (needs a phase-shifted SDRAM clock). Quartus-only parts are the MiSTer shell (`target/mister`: HPS, PLL, scaler)
which we replace with a thin top (our PLL + SDRAM pads + HDMI + companion), as in the Neo Geo repo.
Slang elaboration needs three small workarounds (done only in scratch copies): `config` is used as an identifier in
`jtcps1_gfx_map.v` (file is unused), `fx68k.sv` has non-blocking assignments in an `initial` block, and 2-3 jtframe macros must be defined.

## 4. Measured resource numbers (yosys `synth_ecp5`, upstream RTL, no placement)

LUT4 + 2 x CCU2C = logic cells in the same convention as the 68KHero/Neo Geo notes (PFUMX/L6MUX21 are packed in slices, not counted).

| block | LUT4 | CCU2C | PFUMX | FF | DP16KD | MULT18 | logic cells |
|-------|-----:|------:|------:|---:|-------:|-------:|------------:|
| jtcps1_main (fx68k + glue) | 5550 | 122 | 997 | 1666 | 3 | 0 | 5.8k |
| jtcps1_sound (Z80+jt51+jt6295+filters) | 4853 | 481 | 766 | 4944 | 2 | 4 | 5.8k |
| jtcps1_video (incl. stars, objs, line buffers) | 2952 | 317 | 504 | 1980 | 11 | 1 | 3.6k |
| jtframe_sdram64 (AW=23, 64-word bursts) | 730 | 13 | 141 | 381 | 0 | 0 | 0.76k |
| **core + SDRAM controller measured** | | | | 8.97k | 16 | 5 | **16.0k** |

Not measured yet (ESTIMATE, Phase 2 will measure): slot multiplexers + caches + download wrapper 2-4k, HDMI (Neo Geo's `hdmi_neo`, TMDS) ~1.5-2k and
its line-doubler BRAM (2 lines), FPGA-Companion (mcu_spi/sysctrl/hid/sd_card/osd) 2-3k and a few BRAM, glue/CDC ~1k.
**Estimate for the whole top: 24-27k logic cells (55-62% of 43.8k), ~13k FF, 30-45 of 108 BRAM (DP16KD), 5-6 MULT18.**
Reference points: Neo Geo top (68000+Z80+YM2610+HDMI+companion) measured 27.9k LUT4 / 58 BRAM on the same chip; jtframe's own note for fx68k
says 5174 logic cells on Cyclone V (we measure 5.8k).

BRAM use is small because VRAM/RAM sit in SDRAM. CPS_VRAM (192 kB of VRAM in BRAM) would need 96 of 108 blocks: **not an option**; keep VRAM in SDRAM
(this is the MiST/SiDi configuration of jtcps, `common.def` omits `CPS_VRAM` there). Spare BRAM (~60 blocks = ~130 kB) can go to a gfx-ROM cache.

## 5. SDRAM bandwidth (the real question)

Chip: W9825G6KH, 32 MiB, 16 bit, 4 banks, CL2/CL3, as in the 68KHero notes (`docs/SDRAM-PLAN.md` there). The jtframe design target is exactly
this: MiSTer's 16-bit SDRAM at 96 MHz (peak 192 MB/s). The Neo Geo ECP5 build ran clk96 (closed at 96.9 MHz on 1 of ~10 seeds).
CPS1 raster: 8 MHz pixel clock, 512 x 262, 64 us per line, 59.64 Hz.

Per-line demand, from the design (ESTIMATE from tile sizes, to be confirmed by a simulated frame count in Phase 2):
- scroll 1 (8x8, 32-bit/row): ~49 words = 196 B; scroll 2 (16x16, 64-bit/row): ~25 x 8 B = 200 B; scroll 3 (32x32): ~26 x 8 B = 208 B
- tile-map reads from VRAM (2 words per tile, 3 layers + row scroll): ~190 words = ~380 B
- objects: up to ~100 tiles/line worst case x 8 B = ~800 B (limit set by the obj engine; typical far lower)
- sum worst case ~1.8 kB/line = ~28 MB/s at 59.64 Hz; plus 68000 ROM/RAM (~10 MB/s, cached), Z80 + OKI (<1 MB/s), 1 obj-table DMA per frame.
- Efficiency of 4-beat bursts on 4 interleaved banks is ~50%: usable ~90-100 MB/s at 96 MHz, ~75-80 MB/s at 80 MHz.
=> demand 40-45 MB/s worst case vs 90-100 MB/s usable: about 2x margin, but latency (68000 DTACK waiting on ROM/RAM) matters as much as throughput.
Bandwidth is NOT the blocker on paper; the MiSTer original makes it work with the same chip width and clock.

## 6. What the existing Tang Nano 20K CPS1 port tells us (retrodojo-co/TANGFPGA, r32 prerelease)

Found by search: no other CPS1/CPS1.5 port to Gowin/ECP5/Lattice on GitHub (searched `cps1 fpga/tang/gowin/ecp5/mister`, code search for `jtcps1_game`;
only Neptuno/MiST/Unamiga forks of jtcps on Altera/Cyclone, and `yankaihero/gamebub-cps1/-cps15/-cps2` = Chisel/Xilinx-style (XPM) ports of JTCORES to the
Game Bub handheld, GPL-3). The pointer to it was the only small-FPGA port found.

Facts from its release (`arcade-r32`, 2026-12-03, assets `TangFPGA-Arcade-System-r32.zip` 15.5 MB + sha256 (verified), contains firmware,
bitstreams, `Source.zip` (RTL inputs, tools, tests), `Licenses/GPL-3.0.txt`; no ROMs):
- **It is Jotego's jtcps1 + jtframe + fx68k + jt51 + jt6295 + T80s** (280 files in `RTL/cps1/*/inputs`, hash-prefixed copies of upstream with SPDX headers
  GPL-3.0-or-later kept), synthesised with yosys + slang + a Gowin recipe. Its own files are GPL-3.0-or-later too.
- Board: Tang Nano 20K (GW2AR-18: 20,736 logic cells, 46 BRAM, embedded **32-bit** 64 Mbit SDRAM, 8 MB). Own `cps1_sdram_adapter.sv` maps jtframe's 4-bank
  16-bit slots to the native 32-bit SDRAM at **one single clock of 48 MHz** (not 96/48), with a 32 KiB direct-mapped gfx cache; VRAM, work RAM and the
  frame buffer live in the same 8 MB.
- Game scope: **one game only**, Street Fighter II' Hyper Fighting USA 921209. The 8 MB limit forced a "lossless page map" (packed program),
  `CPS1_FIXED_HF_LAYOUT` (all offsets constants), `CPS1_NO_STARS` (starfield removed), a "compact" ROM header; ROM loaded from the original JTCORES MRA through the BL616 firmware.
- Resource use reported (r25): **20,315 / 20,736 logic cells, 46 / 46 block RAM** (93%/100%), Fmax 48.0-48.9 MHz main (constraint 48) and 80 MHz pixel,
  zero setup/hold violations in their internal check. Everything (CPS1 + HDMI/VGA + SD + console + menu) is in that number.
- Video: native 512x262 line repeated, 480p/720p HDMI, 15 kHz RGB, 31 kHz VGA (pixel clock 32 MHz, serial 160 MHz).
- Quality: their notes list remaining "background deadline overruns" and "frame pacing" issues, row-scroll bugs fixed in r23, and a flicker problem in VGA mode.
  `release.json` says `hardware_tested: false`; a separate `hardware-result.json` records one user confirmation (2026-12-02) that the *video flashing* on
  CPS1 pc_vga was fixed. So: it demonstrably runs SF2HF on a real board at least for that user, but it is a prerelease, one game, and not validated broadly.
  We have not run it. (The statement that CPS1 runs on a Nano 20K is consistent with this, for that one game.)

Comparison with my estimate:
- Their 20.3k cells (after trimming stars, packing the ROM, replacing the SDRAM glue, mono mixer/own palette stage, dropping debug/credits) versus my
  16.0k measured for core+controller and ~25k estimated for the full untrimmed top: consistent; the difference is exactly what they cut and what we keep (companion, full jtframe slot/caches).
- BRAM: they are at 46/46 with a 32 KiB cache, we have 108: not a constraint for us.
- Bandwidth: they need the same raw 192 MB/s (32 bit x 48 MHz) and still report deadline overruns, so memory efficiency matters; our 16-bit/96 MHz is the
  MiSTer-native situation of jtframe (their adapter exists because of the 32-bit bus; its code does not transfer).
- Video logic: they run the whole video engine at 48 MHz; jtframe expects 96 MHz for `clk`. On ECP5 the 96 MHz video clock is a timing risk (see below).

### Reuse and licence consequences
- Everything here is GPL-3.0-or-later (jtcores, jt51, jt6295, fx68k, TANGFPGA RTL). Our repo is a derivative: it must be GPL-3.0-or-later as a whole, keep the
  SPDX/copyright headers (Jose Tejada Gomez, Andrea Bogazzi, Jorge Cwik, retrodojo-co/NANOBLAST for their files) and publish corresponding source if distributed.
  The repo `terracide303/cps1-ecp5-45f` is private now; making it public later is allowed and needs a LICENSE file (GPL-3.0) + NOTICE listing the upstreams.
  Their repo's top-level LICENSE covers only their docs/branding (not RTL); third-party files without headers (hdl-util HDMI by Sameer Puri, T80, j68) keep their own licences:
  hdl-util/hdmi is dual MIT/Apache-2.0 upstream (to be confirmed from its repo before reuse; the copy in TANGFPGA has no header). We already use hdl-util HDMI in the Neo Geo repo.
- Nothing from TANGFPGA has been copied into our repo. Candidates for later (after the boss has seen this): only ideas/patches that are board-independent:
  the single-lookup palette scheduling (`cps1_palette_48.sv`), the row-scroll fix in `jtcps1_dma.v` (r23, relevant to any clock below 96 MHz), the sprite-DMA batch regression ideas.
  Their SDRAM adapter, map/page logic, loader, SNES pad and Gowin PLL/serializers are Gowin/32-bit specific: no reuse.
- Upstream jtcores changes continuously (several commits per day); pin to 63c5164 and re-merge deliberately.

## 7. Memory strategy for our top (proposal, to be discussed before more code)

Keep jtframe's structure unchanged on purpose (it is validated against 90+ games in jtcores/cores/cps1/ver): `jtframe_sdram64` at 96 MHz
(4 banks, burst 64, auto-precharge bank 0 as in `common.def`) + generated slot wrapper written by hand + ROMCACHE (2 kB main, 1 kB sound, BRAM). Everything stays in SDRAM (32 MiB chip: the
whole biggest CPS1 set fits, README of jtcps: all CPS1/CPS1.5 fit in 32 MB). Stage 2 optimisation only if measured necessary: a 16-32 kB gfx cache in spare BRAM.
SDRAM pads: our `sdram` pin set from `neogeo_icepi.lpf` (DQ tri-state in pads, output clock via PLL with phase shift as in Neo Geo's `pll_core.v`).
Clocks: one PLL, 48 MHz (CPU/sound, cen based), 96 MHz (video + SDRAM), 24 MHz pixel (=clk96/4, same as Neo Geo's HDMI timing 768x528 / 640x448 active),
120 MHz TMDS bit clock: the Neo Geo repo's HDMI (`hdmi_neo.sv`, line doubler 384x264 -> 768x528) maps almost 1:1 to CPS1's 384x224 @ 59.64 Hz (8 MHz x 3 = 24 MHz).
Controls: companion (hid/sysctrl) as in Neo Geo; ROM from SD via companion with a `.cps1` container built by `tools/make_cps1.py`, which will be a small MRA interpreter
(reads the jtbin `.mra` for a game + the user's MAME zip, writes the same byte stream MiSTer would send: 64-byte header + regions). jtbin has MRAs for CPS1 games (`jotego/jtbin/mra`).

## 8. Verdict

**GO, with two measured-first risks.** Logic and BRAM fit comfortably (est. 55-62% logic, <45% BRAM); the Tang Nano 20K port with less than half our logic budget proves the
design shrinks to a 20k-cell part. Risks, in order:
1. **Timing at 96 MHz (ECP5 speed grade 6)**: the video engine and `jtframe_sdram64` are designed for 96 MHz on Cyclone V. The Neo Geo build closed 96 MHz only on 1 of ~10 seeds (87-93 MHz otherwise). Mitigation: seed sweeps, targeted pipelining in the obj/colmix paths, or a 80 MHz clk (needs re-timing of the controller; k68's `sdram4b` ran at 80 MHz). Measured in Phase 2 before any feature work.
2. **SDRAM latency/throughput under real load**: the 2x margin is a paper estimate; the Tang port (same raw bandwidth) still shows deadline overruns. Mitigation: count fetches per frame in simulation, add a gfx cache in spare BRAM if needed.
3. **ROM data preparation and testing**: needs CPS1 ROM zips (none found on the work drive) and a game choice; the author has to supply them. CPS1.5/QSound is a later step.
4. Fx68k + Z80 + FM at 48 MHz: Neo Geo's equivalents passed at 54-62 MHz, low risk.

## 9. Update 2026-12-15: estimate versus measurement
- Full top (core + jtframe SDRAM + companion + HDMI + loader + JTAG probe) synthesises to LUT4 18.6k + 1.6k CCU2C (~21.8k cells, ~50% of the 44k), FF 13.5k, DP16KD 24 of 108, MULT18 5.
  Phase-1 estimate was 24-27k cells and 30-45 BRAM: the real number is lower because VRAM lives in SDRAM and the ROM caches are small.
- Memory strategy as proposed worked: everything in SDRAM through jtframe's slots; only caches/line buffers/palette in BRAM. SDRAM bandwidth was not the problem in simulation (Final Fight boots and renders).
- Clocks: 96 MHz is not reachable (71-75 MHz); 80/40 MHz closes on some seeds (84.0 MHz best so far); 72/36 closes everywhere but breaks fx68k (phase enables must be >= 2 clocks apart; 5/18 gives 1.8),
  so the ratio must be 80/40 (or the CPU enable reduced to 9 MHz on 72/36).
- Verdict stays GO. What the simulation (Verilator, `sim/`) bought: four bugs found before any board test.
- Reused unchanged: jtcps1_*, fx68k, jt51, jt6295, T80s, jtframe_sdram64/slots/dwnld/caches (upstream, patched only by tools/prep_ref.sh: fx68k initial block, 36/40 MHz cen constants,
  lcache tag RAM in LUT RAM); from the Neo Geo repo: companion, sd_card (BRAM fix), rom_loader_sd, sysctrl (renamed), hid, hdmi + neo_video (new 864x524 mode), board LPF, jtag_dbg.
- Written new: cps1_core.v (slot wrapper), pll_cps1/pll_vid27, cps1_ecp5_top, hdmi mode 201, cps1.xml, make_cps1.py (MRA interpreter), sim harness, build scripts.
