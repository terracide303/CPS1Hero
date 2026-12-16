# Credits

CPS1Hero is built on the work of many people. Thank you all. These are ports: the credit belongs to them. I use Claude (an AI) to do the porting work, see [AI-DISCLOSURE.md](AI-DISCLOSURE.md). Licences and per-file origin: [NOTICE](NOTICE).

## The CPS1 core (fetched at build time, not stored in this repository)

- **Jose Tejada Gomez (Jotego)**: [jtcores](https://github.com/jotego/jtcores): the **jtcps1** core (the CPS1 board in an FPGA) and **jtframe** (the framework around it), [jt51](https://github.com/jotego/jt51) (YM2151 FM chip), [jt6295](https://github.com/jotego/jt6295) (OKI MSM6295 sampler) and [jteeprom](https://github.com/jotego/jteeprom). GPL-3.0-or-later. This whole project is his core on another board. Support his work: [patreon.com/jotego](https://patreon.com/jotego).
- **Andrea Bogazzi**: contributor to jtcps1 (SPDX header in `jtcps1_game.v`).
- **Jorge Cwik (ijor)**: [fx68k](https://github.com/ijor/fx68k), the cycle-accurate Motorola 68000 that runs the game code. GPL-3.0.
- **Daniel Wallner** and contributors: the T80 Z80 core (`T80s`), as shipped inside jtframe. BSD-style licence (see NOTICE).
- **The jtbin `.mra` files** ([jotego/jtbin](https://github.com/jotego/jtbin)): they say which ROM file of a MAME zip goes where. The converter (`tools/make_cps1.py`) reads them; they hold no game data.
- **The MAME team**: the names, file names and checksums of the CPS1 sets.

## Borrowed parts (stored in this repository)

- **The FPGA side of the menu, SD card and USB link** (`src/ecp5/companion/`: `mcu_spi`, `sd_card`, `sd_rw`, `sdcmd_ctrl`, `osd_u8g2`, `rom_loader_sd`, `sysctrl_*`, `hid_neo`): by **Till Harbaum** and the [MiSTle-Dev](https://github.com/MiSTle-Dev) developers, from [MiSTeryNano](https://github.com/MiSTle-Dev/MiSTeryNano) / [NanoMig](https://github.com/MiSTle-Dev/NanoMig) / [FPGA-Companion](https://github.com/MiSTle-Dev/FPGA-Companion), by way of my own Neo Geo ECP5 port. `sector_dpram.v` is from MiSTle-Dev's [snescore](https://github.com/MiSTle-Dev/snescore) (GPL-3.0). See NOTICE: the upstream NanoMig / MiSTeryNano repositories carry no licence file of their own.
- **HDMI video and sound** (`src/ecp5/hdmi/`): Sameer Puri, [hdl-util/hdmi](https://github.com/hdl-util/hdmi), MIT OR Apache-2.0 (MIT text in `licenses/`), via NanoMig's TMDS/serializer adaptation.
- **The firmware** that makes the menu, SD card and USB gamepads work is [FPGA-Companion](https://github.com/MiSTle-Dev/FPGA-Companion) (Till Harbaum, vossstef, Manger74 and others; Apache-2.0). Not part of this repository.
- **CRT-Lite scanlines** (`src/ecp5/crt/crt_lite_px.v`): my own (PCEHero / CRTLiteTN), modelled on how a CRT beam spreads.

## Reference only

- **TANGFPGA** by retrodojo-co, a CPS1 port for the Tang Nano 20K: read for comparison, ideas only; no code from it is in this repository.
- The Amiga/SNES cores of MiSTle-Dev ([MiniMig](https://github.com/MiSTle-Dev/MiniMig), NanoMig, [snescore](https://github.com/MiSTle-Dev/snescore)): read to see how they load files and build the menu.

## Hardware

- The **[Icepi Zero](https://github.com/cheyao/icepi-zero)** FPGA board (cheyao and the Icepi Zero community).
- The **[MiSTle carrier](https://github.com/MiSTle-Dev/Boards/tree/main/icepi_carrier)** board by [MiSTle-Dev](https://github.com/MiSTle-Dev).
- The open FPGA toolchain: [Yosys](https://github.com/YosysHQ/yosys) with yosys-slang, [nextpnr-ecp5](https://github.com/YosysHQ/nextpnr), [Project Trellis](https://github.com/YosysHQ/prjtrellis), [openFPGALoader](https://github.com/trabucayre/openFPGALoader), Icarus Verilog and Verilator.

CPS1 and the game titles belong to Capcom. This project has nothing to do with Capcom and contains none of their game data.
