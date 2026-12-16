# Architecture of CPS1Hero (overview)

This is the short, public overview. The longer notes, with measurements and the reasoning behind each choice, are in [dev/PLAN.md](dev/PLAN.md) (design and numbers) and [dev/BUILD-NOTES.md](dev/BUILD-NOTES.md) (toolchain, timing and the problems met on the way).

## Block diagram in words

```
 SD card <--> sd_card/sd_rw ---+                                    HDMI (768x448 @ 59.64 Hz, audio)
                               |                                         ^
 RP2350 (FPGA-Companion) <SPI> mcu_spi, sysctrl_cps1, hid_cps1, osd_u8g2   |
   menu (cps1.xml), USB pads,         | OSD, buttons, DIP/options         hdmi_cps1 (TMDS) <- cps1_video + cps1_lines (CRT-Lite)
   SD sector translation              v                                         ^
                       rom_loader_sd / cps1_sd_direct --> jtframe_dwnld --> SDRAM (32 MB, 16 bit) <--> jtframe_sdram64 + slots
                                                                                 ^
                                                    cps1_core: jtcps1_game = fx68k (68000) + Z80 (T80s) + jt51 (YM2151) + jt6295 (OKI) + CPS-A/CPS-B video
                                                                                 -> cps1_mix (volume) -> HDMI audio
```

## Where things come from

| Part | Origin | In this repo |
|---|---|---|
| jtcps1 game logic, jtframe (SDRAM controller, slots, download, caches), jt51, jt6295, jteeprom, T80s | Jotego (jtcores and friends) | fetched by `tools/fetch_ref.sh`, patched copies built by `tools/prep_ref.sh` |
| 68000 | fx68k, Jorge Cwik | fetched |
| slot wrapper around jtcps1_game | written here, following jtframe's generated `game_sdram.v` | `src/core/cps1_core.v`, `mem_ports.inc`, `jtcps1_header.v` |
| clocks and pins | written here | `src/top/pll_cps1.v`, `src/ecp5/pll_vid27.v`, `src/ecp5/cps1_icepi.lpf` |
| menu, SD card, USB link | MiSTle-Dev (NanoMig / FPGA-Companion), via the Neo Geo ECP5 port | `src/ecp5/companion/` |
| direct-mode SD loader | written here | `cps1_sd_direct.sv`, `cps1_sdload.sv` |
| HDMI transmitter | hdl-util/hdmi (Sameer Puri) | `src/ecp5/hdmi/` |
| scanlines | CRT-Lite (own, from PCEHero) | `src/ecp5/crt/` |
| converter | written here (an MRA interpreter) | `tools/make_cps1.py` |

## The patches to upstream (all in `tools/prep_ref.sh`)

1. `fx68k.sv`: non-blocking assignments inside an `initial` block become blocking ones (yosys-slang rejects them).
2. `jtcps1_main.v`: CPU clock-enable ratio for a 40 MHz clock domain (10 MHz CPU) and the matching `MFREQ`.
3. `jtcps1_pal.v`: one extra register on the palette RAM output (block RAM clock-to-output was the critical path).
4. `jtframe_sdram64.v`: an explicit split tri-state for the SDRAM data bus (`SDRAM_SPLIT`), because the pad has to be an explicit `TRELLIS_IO` with this Yosys.
5. `jtcps1_sound.v` / `jtcps1_game.v`: debug taps for the sound path, routed out for the JTAG probe.
6. `jtframe_romrq_lcache.v`: the ROM-cache tag RAM in LUT RAM (`cps1_tagram`).

## Clocks

| Clock | Use |
|---|---|
| 80 MHz | SDRAM, video, jtframe `clk` |
| 40 MHz | 68000, Z80, sound (clock enables inside the core) |
| 27 MHz / 135 MHz | HDMI pixel clock / TMDS bit clock (x5 DDR) |

The original jtframe design runs `clk` at 96 MHz; on this chip that does not close (71 to 75 MHz), so the design runs at 80/40 MHz. 72/36 closes everywhere but breaks fx68k's phase enables. The SDRAM controller is the speed limit; see [dev/BUILD-NOTES.md](dev/BUILD-NOTES.md).

## The `.cps1` container and the loader

[CONTAINER.md](CONTAINER.md) is the file format. At load time the firmware gives the FPGA the file; in beta6 the picker is a drive and the FPGA reads the card itself when the file is contiguous (about 2.5 s for 5.6 MB), and falls back to the firmware's sector translation when it is not. Details, test results and firmware requirements: [dev/DIRECTLOAD.md](dev/DIRECTLOAD.md).

## Menu

`src/ecp5/companion/cps1.xml` is gzip-compressed by `tools/mkxml.sh`, embedded in the bitstream and served to the firmware, which draws it. Root: Game (.cps1) / Screen / Mixer / Setup / Save settings / Reset (at most 4 rows per page below the root). Settings are saved to `cps1.ini` on the SD card ([../examples/cps1.ini](../examples/cps1.ini)).
