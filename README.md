# CPS1Hero - Capcom CP System 1 arcade games on the Icepi Zero 45F (source)

**Navigation:** 🧩 **Source code: you are here** · 📥 [**Downloads, docs and converter**: terracide303/CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release) · 📦 [Latest release (v0.1.0-beta6)](https://github.com/terracide303/CPS1Hero-Release/releases/tag/v0.1.0-beta6) · 🔄 [Online converter](https://terracide303.github.io/CPS1Hero-Release/convert/)

**This repository, [terracide303/CPS1Hero](https://github.com/terracide303/CPS1Hero), is the source code** (it was called `cps1-ecp5-45f` until 2026-12-16; GitHub redirects the old name). If you only want to play: the ready-made bitstream, the game converter and the user guides are in **[CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release)**.

| I want to ... | Go to |
|---|---|
| download the core (`CPS1Hero_beta6.bit`) | [Release v0.1.0-beta6](https://github.com/terracide303/CPS1Hero-Release/releases/tag/v0.1.0-beta6) |
| turn my own MAME zips into `.cps1` files, in the browser | [Online converter](https://terracide303.github.io/CPS1Hero-Release/convert/) |
| read how to install, which menu does what, which games work | [CPS1Hero-Release docs](https://github.com/terracide303/CPS1Hero-Release#readme) (INSTALL, MENU, CONTROLS, GAMES, FAQ) |
| build the core myself, read or change the FPGA code | this page, below |

<p align="center"><img src="https://raw.githubusercontent.com/terracide303/CPS1Hero-Release/main/images/menu-main.jpg" alt="Photo of a monitor: the CPS1Hero main menu (Game (.cps1), Screen, Mixer, Setup) open over a running CPS1 game" width="640"></p>
<p align="center"><em>The main menu on the board (photo of my monitor), opened with Select + Start over a running game, scanlines (CRT) on. More photos: <a href="https://raw.githubusercontent.com/terracide303/CPS1Hero-Release/main/images/menu-screen.jpg">Screen page</a>, <a href="https://raw.githubusercontent.com/terracide303/CPS1Hero-Release/main/images/menu-setup.jpg">Setup page</a>.</em></p>

## What it is

CPS1Hero plays Capcom **CP System 1** arcade games (Final Fight, Street Fighter II, Ghouls'n Ghosts, Strider, Mercs, 1941, Captain Commando, Knights of the Round, and many more) on the **Icepi Zero 45F** (Lattice ECP5 LFE5U-45F): HDMI picture and sound, an on-screen menu, USB gamepads or keyboard, and your own games on an SD card.

The game logic is Jotego's **jtcps1** (jtcores / jtframe, GPL-3.0). It was written for MiSTer's Altera/Intel FPGAs; this project moves it to the ECP5 and the **fully open toolchain** (Yosys with yosys-slang, nextpnr-ecp5, ecppack), and adds what a bare board needs: a clock plan, an SDRAM wiring, an HDMI transmitter, the MiSTle menu/SD/USB link, a fast SD loader and a converter for the game files. It runs on the same hardware and with the same RP2350 firmware ([FPGA-Companion](https://github.com/MiSTle-Dev/FPGA-Companion)) as the MiSTle cores. It is **not** an official MiSTle core.

This repository never contains ROMs, game images or bitstreams. You convert your own MAME romsets ([docs/CONVERTING.md](docs/CONVERTING.md)).

## Status

This is a **beta** (v0.1.0-beta6). Honest list:

**Seen working on my board:** Final Fight, Mercs and Strider (picture, sound, gamepad, picking a second game without power-cycling, stable HDMI start-up); the mixer (Main / FM / OKI levels); Scanlines (CRT); Aspect 4:3 selectable with a normal picture; the menu (Select + Start, keyboard in the menu, Save settings, Reset); the **fast SD loader** (a 5.6 MB game loads in about 2.5 s, the menu is there directly after power-up).

**Built, not yet seen on my board:** almost every other game (they convert and use the same core, so they are expected to run); saving the scanline setting with Save settings; swap pads, turbo, Autoload; the second player.

**Not supported:** CPS1.5 / QSound games (Cadillacs and Dinosaurs, The Punisher, Warriors of Fate, Slam Masters ...), CPS2, vertical rotation (vertical games are shown sideways), the rotary dial (buttons only).

Build numbers of beta6: 22,021 LUT4 + 2,429 CCU2C, 17,428 flip-flops, 29 of 108 block RAMs, 25 MULT18X18D; nextpnr seed 6 closes all clocks (SDRAM/video 82.08 MHz against the 80 MHz target). History and measurements: [docs/dev/STATUS.md](docs/dev/STATUS.md).

## Hardware

- **Icepi Zero 45F** FPGA board ([cheyao/icepi-zero](https://github.com/cheyao/icepi-zero)) on the **MiSTle Icepi carrier** ([MiSTle-Dev/Boards](https://github.com/MiSTle-Dev/Boards/tree/main/icepi_carrier)) with an **RP2350 (Pico 2)** running a recent FPGA-Companion firmware (July 2025 or later; the fast loader needs its drive/direct-load commands, see [docs/dev/DIRECTLOAD.md](docs/dev/DIRECTLOAD.md))
- micro SD card (FAT32), HDMI screen with sound, USB gamepad or keyboard, a power supply on the carrier (USB power from a PC alone can give a black or flickering picture)

## How it works, in short

- **Clocks:** 80 MHz SDRAM and video, 40 MHz for the 68000, Z80 and sound (CPU enables inside the core give the original 10 MHz / 3.58 MHz), 27 MHz pixel and 135 MHz TMDS; HDMI 768x448 at 59.64 Hz.
- **Memory:** everything big (program, graphics, sound, samples, work RAM, VRAM) lives in the 32 MB SDRAM behind jtframe's `jtframe_sdram64` controller and slot multiplexers; only caches, line buffers and the palette use block RAM.
- **Game files:** a converter (`tools/make_cps1.py`, and the browser version in CPS1Hero-Release) turns your MAME zip into a `.cps1` container: the byte stream MiSTer would get for the game's `.mra`, plus a small trailer with the game's DIP defaults ([docs/CONTAINER.md](docs/CONTAINER.md)).
- **Menu, SD card, USB:** the RP2350 shows the menu (described in `src/ecp5/companion/cps1.xml`), reads USB pads and keyboard and talks to the FPGA over SPI. In beta6 the game picker is a *drive*: the firmware tells the FPGA the start sector of the file and the FPGA reads the SD card itself (`src/ecp5/companion/cps1_sd_direct.sv`).
- **Upstream stays upstream:** nothing from jtcores, fx68k, jt51 or jt6295 is stored here. `tools/fetch_ref.sh` fetches them at pinned commits, and `tools/prep_ref.sh` applies a handful of small patches (listed in the script) to copies in `ref/patched/`.

More: [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Build it yourself (open toolchain only)

You need the [OSS CAD Suite](https://github.com/YosysHQ/oss-cad-suite-build) (Yosys with the `slang` plugin, nextpnr-ecp5, Project Trellis `ecppack`), Python 3 and, for the tests, Icarus Verilog. No Lattice Diamond, no board needed to build.

```sh
git clone https://github.com/terracide303/CPS1Hero.git && cd CPS1Hero
tools/fetch_ref.sh                       # clones jtcores, jt51, jt6295, jteeprom, fx68k into ref/ at the pinned commits (about 60 MB)
tools/build_b.sh build/b                 # prep_ref.sh + yosys synthesis -> build/b/cps1_b.json
THRESH=80 tools/pnr_until_pass.sh build/b src/ecp5/cps1_icepi.lpf b 1 14    # nextpnr, one seed at a time, stops at the first with clk_dq >= 80 MHz
ecppack --compress build/b/b_sN.cfg CPS1Hero.bit                            # N = the seed that passed (see build/b/until_pass.txt)
openFPGALoader -b icepi-zero --write-flash CPS1Hero.bit
```

Things to know before you start (they are honest warts of the current scripts):

- **Seeds matter.** The SDRAM/video clock sits near the limit of this chip (target 80 MHz): in my runs one seed in roughly 6 to 26 closes it (beta6: seed 6 of 6 tried; beta4: best of 26 seeds was 79.54 MHz). That is why the scripts try one seed after the other. Each nextpnr run takes about 1.5 GB of RAM, so run **one at a time** on a small machine.
- **The scripts expect my directory layout.** They use `/tmp/ext2tmp/cps1` (a symlink to this checkout) and the toolchain in `/tmp/ext2tmp/oss`. On your machine, create the same symlinks (`ln -s <this checkout> /tmp/ext2tmp/cps1; ln -s <oss-cad-suite> /tmp/ext2tmp/oss`) until the scripts take a variable; taking the paths from variables is on the to-do list.
- Menu changes: edit `src/ecp5/companion/cps1.xml`, run `tools/mkxml.sh` (gzip to `cps1_xml.hex`) and `tools/xml_check.sh` (parses it with the real FPGA-Companion code). The gzip size must stay at `XML_GZIP_LEN`.

### Tests and simulation

```sh
tools/run_tests.sh          # iverilog testbenches (aspect, DIP metadata, mixer, loader, HDMI serializer) + menu XML check, a few seconds
tools/run_tests.sh --full   # also the direct-mode SD loader testbench against an SD card model (about 10 minutes)
tools/sim_build.sh          # Verilator simulation of the whole core + sim/cps1_sim.cpp (RELOAD_AT=n loads a second container after n frames)
```

Simulation passing is not hardware proof; the hardware status is in [Status](#status).

## Repository map

| Path | What |
|---|---|
| `src/core/` | the CPS1 core shell: slot wrapper around jtcps1_game, mixer, DIP metadata, tag RAM |
| `src/ecp5/` | the Icepi top (`cps1_ecp5_top.sv`), video/line buffers, HDMI, CRT-Lite scanlines, companion link (`companion/`), pin file `cps1_icepi.lpf` |
| `src/top/` | PLL, primitive stubs, the Fmax-test top |
| `sim/` | testbenches and the Verilator harness |
| `tools/` | build, place-and-route, converter (`make_cps1.py`), SD checks, test runner |
| `examples/cps1.ini` | example settings file for the SD card |
| `docs/` | `ARCHITECTURE.md`, `CONVERTING.md`, `CONTAINER.md`, `INPUTS.md` |
| `docs/dev/` | developer notes, measurements, plans; index in [docs/dev/README.md](docs/dev/README.md) |
| `licenses/` | licence texts of the third-party code (see [NOTICE](NOTICE)) |

## Contributing

Bug reports, board test results (which game, which beta, what you saw) and pull requests are welcome. Please:

- say what you tested on a real board and what only in simulation;
- keep the upstream-patch approach: changes to jtcores/fx68k go into `tools/prep_ref.sh` as small patches, not as copied files;
- never add ROMs, game images, bitstreams or zips (the `.gitignore` blocks the usual extensions);
- keep SPDX/copyright headers of third-party files, and add new third-party code to [NOTICE](NOTICE).

If AI helped with your change, a `Co-Authored-By` line in the commit is appreciated, as in this repository.

## Licence

**GPL-3.0-or-later** ([LICENSE](LICENSE)), like the cores it is built on. Third-party components and their licences: [NOTICE](NOTICE) and [licenses/](licenses). CPS1 and the game titles belong to Capcom; this project has nothing to do with Capcom and contains none of their game data.

## Credits

Above all **Jose Tejada (Jotego)**, whose jtcps1 core this is, and Jorge Cwik (fx68k), the MiSTle-Dev developers (FPGA-Companion, MiSTeryNano, NanoMig), Sameer Puri (hdl-util/hdmi) and the Icepi Zero community. Everyone is in [CREDITS.md](CREDITS.md).

---

## AI disclosure

**These are ports. I did not invent any of this.** The CPS1 game logic is [Jotego's jtcps1](https://github.com/jotego/jtcores); the 68000 is [Jorge Cwik's fx68k](https://github.com/ijor/fx68k); the framework, menu and firmware belong to [MiSTle-Dev](https://github.com/MiSTle-Dev) and the people behind FPGA-Companion; the games are Capcom's. **I stand on the shoulders of giants, and all the credit goes to them** (see [CREDITS.md](CREDITS.md)). My part is to bring their work to one more platform, the Icepi Zero 45F.

**I use Claude, Anthropic's AI (through Claude Code), wherever I can** to get more cores onto this platform. Claude wrote most of the code, the converter, the tests and these pages: by my honest estimate roughly 80% of the work. I decide what gets built, I run every build on real hardware, I test as well as I can, and I correct what is wrong.

**I do this as well and as honestly as I can.** I test everything I am able to test, and the [Status](#status) section says plainly what I have confirmed on my board and what I have not. AI-written code can contain mistakes that I did not catch, so please tell me when something is wrong.

**I want to be fully transparent.** The commits show how much Claude did: every commit Claude worked on carries a `Co-Authored-By: Claude` line, so `git log` is the honest record. Full text: [AI-DISCLOSURE.md](AI-DISCLOSURE.md).
