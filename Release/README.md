# CPS1Hero - Capcom CP System 1 arcade games on the Icepi Zero 45F

Downloads, docs and converter (this page) | [Source code](../README.md) | [Online converter](https://terracide303.github.io/CPS1Hero-Release/convert/) | [Latest release](bitstream)

[![Support me on Ko-fi](https://img.shields.io/badge/Support%20me%20on%20Ko--fi-%E2%98%95-FF5E5B?style=flat&logo=ko-fi&logoColor=white)](https://ko-fi.com/terracide)
*This is free. I build it in my spare time and don't earn anything from it. If it saved you an evening, a coffee on [Ko-fi](https://ko-fi.com/terracide) helps.*

<p align="center"><img src="images/menu-main.jpg" alt="Photo of a monitor: the CPS1Hero main menu (Game (.cps1), Screen, Mixer, Setup) open over a running CPS1 game" width="720"></p>
<p align="center"><em>The main menu on the board, opened with Select + Start over a running CPS1 game (photo of my monitor). Scanlines (CRT) are switched on in this photo.</em></p>

This is a core that plays Capcom CP System 1 (CPS1) arcade games on the Icepi Zero 45F. The game list has 159 of them, including Final Fight, Street Fighter II, Ghouls'n Ghosts, Strider, Mercs, 1941, Captain Commando and Knights of the Round. You get HDMI picture and sound, a menu on the screen and USB gamepads, and the games sit on an SD card.

The game logic is [Jotego's jtcps1](https://github.com/jotego/jtcores) core (GPL-3.0). I moved it to the Lattice ECP5 and the open-source toolchain (yosys + nextpnr). The rest, meaning HDMI, SD card, menu and scanlines, comes from the same MiSTle family as [PCEHero](https://github.com/terracide303/PCEHero-Release), my PC Engine core for the same board.

This is a beta. It works on my board and I'd like to know how it does on yours. What I have seen working and what I haven't is in [Status](#status) below.

The core is out: download `CPS1Hero_beta6.bit` from the [bitstream folder](bitstream). The FPGA source is in the same repository, in the [folders above this one](../README.md), under GPL-3.0. The converter for your game files is in this repository too, see [Convert your games](#convert-your-games).

## Convert your games

The core doesn't play MAME zip files directly. You turn your own CPS1 zips into `.cps1` files first. There are two ways to do that, both in this repository, and both run on your own computer. Nothing is uploaded.

- In the browser: open [https://terracide303.github.io/CPS1Hero-Release/convert/](https://terracide303.github.io/CPS1Hero-Release/convert/), drop your zips or a whole folder on it and press download. The same page is `docs/convert/index.html` in this repository, and it also works from a file. Step by step: [CONVERT.md](docs/CONVERT.md).
- On the command line, with one Python file and nothing to install:

  ```
  python3 cps1convert.py ~/roms/cps1 -o ~/cps1-games
  ```

Both use the same game list. For every file they say what happened (OK, not supported, which file is missing, wrong MAME version, damaged), and they make byte-identical output. They know 159 CPS1 games under their MAME 0.282 names, and older MAME names are found by the files inside the zip. I can't give you any game files. You need your own romset.

## What you need

- An Icepi Zero 45F on the MiSTle carrier board, with an RP2350 (Pico 2)
- A micro SD card (FAT32)
- A USB gamepad (an SNES-style one works well) or a keyboard
- An HDMI screen or TV that plays HDMI sound
- A power supply plugged into the carrier. USB power from a computer alone can give a black or flickering picture, see [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- A computer with [openFPGALoader](https://github.com/trabucayre/openFPGALoader), to put the core on the board
- Your own MAME CPS1 zip files, and either Python 3 or a web browser to convert them

## Files

| File | What it is |
|---|---|
| `cps1convert.py` | The converter for the command line (one file, Python 3.8+) |
| `docs/convert/` | The converter as a web page, online at [https://terracide303.github.io/CPS1Hero-Release/convert/](https://terracide303.github.io/CPS1Hero-Release/convert/). It runs in your browser and nothing is uploaded |
| `data/games.json` | The game list both converters use: which file of a MAME zip goes where. No game data in it |
| `CPS1Hero_beta6.bit` | The core (FPGA bitstream). It is in the [bitstream folder](bitstream). SHA-256 `9f7c3fb974b9abd0aa14064c3aab30921d8ab2f1e6b958249a3fffd31b545a0b` |

## Install

The full steps are in [INSTALL.md](docs/INSTALL.md). In short:

1. Put the core on the board once: `openFPGALoader -b icepi-zero --write-flash <bitstream>.bit`. This writes to the flash, so it stays after you unplug.
2. Convert your zips and copy the `.cps1` files to the SD card, for example into a folder `/games`.
3. Power on. You see colour bars. Press Select and Start together on the pad, choose Game (.cps1) and pick a file. The game loads and starts.

Loading is fast if the file lies in one piece on the card, because the FPGA reads the SD card itself. A game of 5.6 MB loads in about 2.5 seconds and the picture is there after 4 to 5 seconds. I measured that on my board with beta6. I haven't timed Final Fight (3.3 MB), but going by the file size it should take around 1.5 seconds. Each `.cps1` file has to be contiguous on the card for this, so copy the big files first onto a freshly formatted card. The script `tools/check_contiguous.py` in the [core repository](../README.md) checks a card. A file in pieces still loads, only slower. More in the [FAQ](docs/FAQ.md).

## Play

Select + Start opens the menu. On a keyboard that's F12, and the USER button on the board does it too. Details are in [MENU.md](docs/MENU.md).

Select is insert coin and Start is start. Free play is on by default, so you don't need a coin. The full button list, with keyboard and second player, is in [CONTROLS.md](docs/CONTROLS.md).

## Status

This is a beta.

I have seen this working on my board: Final Fight, Mercs and Strider, with picture, sound and gamepad. I can pick a second game without switching off, and the HDMI picture starts up stable. In the menu, Save settings and Reset are in the main list, the keyboard works and I can pick games. The mixer (Main, FM music and OKI voice levels) works well. Scanlines: CRT are visible in the picture, and Aspect 4:3 can be selected while the game keeps a normal picture. The 4:3 crash of earlier betas doesn't show up in beta6.

The fast SD loader (beta6, direct mode) works too. A 5.6 MB game loads in about 2.5 seconds. Save settings writes `cps1.ini` with the game line `drive0=/sd/game.cps1` (the path of the file you picked), and after a power cycle the menu is there right away and the game loads from that line. That depends on `drive0=` being used. An old `image1=` line in `cps1.ini` is the slow route, and with it the menu is blocked for a minute or more after power-up. See [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md).

I haven't tried these on a board:

- Almost every other game. They convert and use the same core, so I expect them to run, but I haven't seen it. [GAMES.md](docs/GAMES.md) has the list with the status of each.
- Whether the scanlines setting survives Save settings and a power cycle. The scanlines themselves are visible in the picture and in the photos.
- Swap pads, turbo, Autoload and the second player.

Not supported:

- CPS1.5 / QSound games (Cadillacs and Dinosaurs, The Punisher, Warriors of Fate, Saturday Night Slam Masters and others). There is no QSound in the core yet.
- CPS2 games.
- Vertical games are shown sideways, because there is no rotation yet. Games with a rotary dial only get buttons.

## The menu, the pads, the games

- [MENU.md](docs/MENU.md): the on-screen menu (Game, Screen, Mixer, Setup, Save settings, Reset)
- [CONTROLS.md](docs/CONTROLS.md): pad and keyboard, player 1 and 2, turbo
- [GAMES.md](docs/GAMES.md): which games work, which don't, which I have seen run
- [CONVERT.md](docs/CONVERT.md): converting your zips, step by step
- [FAQ.md](docs/FAQ.md) and [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)
- [CONTAINER.md](docs/CONTAINER.md): what is inside a `.cps1` file, if you're curious

## About MiSTle

CPS1Hero runs on the same hardware as the MiSTle cores, with the same firmware on the on-board microcontroller. [MiSTle-Dev](https://github.com/MiSTle-Dev) is the FPGA Retro Computing Framework. It pairs an FPGA core with a small microcontroller (here the RP2350 running [FPGA-Companion](https://github.com/MiSTle-Dev/FPGA-Companion)) that handles the SD card, the USB gamepads and the on-screen menu. The carrier board is the [Icepi Zero carrier](https://github.com/MiSTle-Dev/Boards/tree/main/icepi_carrier) and the FPGA board is the [Icepi Zero](https://github.com/cheyao/icepi-zero).

## Thanks

Above all to Jose Tejada (Jotego), whose jtcps1 core this is. Everyone else is in [CREDITS.md](CREDITS.md). The licence is GPL-3.0 ([LICENSE](LICENSE)), and the other licence texts are in the `licenses` folder.

---

## AI disclosure

These are ports. I didn't invent any of this. The CPS1 game logic is [Jotego's jtcps1](https://github.com/jotego/jtcores), the 68000 is [Jorge Cwik's fx68k](https://github.com/ijor/fx68k), and the framework, menu and firmware belong to [MiSTle-Dev](https://github.com/MiSTle-Dev) and the people behind FPGA-Companion. The games are Capcom's. My part is bringing their work to one more platform, the Icepi Zero 45F. The credit is theirs, see [CREDITS.md](CREDITS.md).

I use Claude, Anthropic's AI (through Claude Code), as much as I can to get more cores onto this platform. Most of what runs in the FPGA is other people's work. Counting the lines of HDL that go into the bitstream, about 8 percent (roughly 3,300 of 42,700 lines) was written for this port, and that is the part Claude and I write together. The other 92 percent comes from the credited authors. I count all of that 8 percent as Claude's, so it is an upper bound. Around the core, the converter, the tests, the scripts and these pages are mostly Claude's work. We write it together: I decide what gets built, I steer it and review what it makes, I run every build on real hardware, I test what I can and I make the small changes myself. Claude also corrects my spelling and wording, including in these pages. AI-written code can contain mistakes I didn't catch, so please tell me when something is wrong. The [Status](#status) section says what I have confirmed on my board and what I haven't.

You can check how much Claude did in the commit history. Every commit in this repository has a `Co-Authored-By: Claude` line. Full text: [AI-DISCLOSURE.md](AI-DISCLOSURE.md).
