# AI disclosure

This page says how CPS1Hero is made and how much of it an AI wrote.

## These are ports

I didn't invent any of this. CPS1Hero takes work that other people made and brings it to one more platform, the Icepi Zero 45F.

- The CPS1 game logic is Jotego's jtcps1 (jtcores, GPL-3.0).
- The 68000 is Jorge Cwik's fx68k.
- The framework, the menu and the microcontroller firmware come from the MiSTle-Dev family (FPGA-Companion).
- The games belong to Capcom. The ROM layouts come from MAME and the jtbin files.

The credit is theirs, and the full list is in [CREDITS.md](CREDITS.md). If I forgot someone, tell me and I'll add them.

## I use Claude

I use Claude (Anthropic's AI, through Claude Code) as much as I can, because it lets me bring more cores to this platform than I could alone. Most of what runs in the FPGA is other people's work. Counting the lines of HDL that go into the bitstream, about 8 percent (roughly 3,200 of 42,000 lines) was written for this port, and that is the part Claude and I write together. The other 92 percent comes from the credited authors. I count all of that 8 percent as Claude's, so it is an upper bound. Around the core, the converter, the tests, the scripts and these pages are mostly Claude's work.

I don't just hand Claude jobs. We write it together. My part is deciding what to build and in what order, steering it and reviewing what it makes. I run every build on real hardware, the Icepi Zero 45F, and I test what I can. I say what I couldn't test. I make the small changes myself. Claude also corrects my spelling and wording, including in texts like this one.

## How the 8 percent was counted

I counted lines (`wc -l`) of the HDL files the build reads on 2026-12-17, rounded. Other people's code: jtcps1 about 5,100, jtframe about 15,800 (not counting the 21,000 generated lines of the T80 Z80 core, which would make my share smaller), fx68k about 5,700, jt51, jt6295 and jteeprom about 7,100, and the menu, SD card and HDMI parts from MiSTle-Dev, NanoMig and hdl-util about 5,000. Written for this port: about 3,200 lines (the core wrapper, the board top, video and line buffers, the CRT-Lite scanlines). The numbers move with every commit, and this is a rough measure, not an audit.

## How well it is tested

The Status section of the [README](README.md) lists what I have confirmed on my board and what I haven't. I only write that something works if I have seen it work. AI-written code can contain mistakes I didn't notice. If you find one, please open an issue.

This repository is the source of CPS1Hero: FPGA code, build scripts, simulation and developer notes. The ready-made bitstream, the converter and the user documentation are in [CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release), which carries the same disclosure.

## The commits are the record

Every commit in this repository carries a `Co-Authored-By: Claude` line except one merge commit. That line only says Claude worked on the commit, not how much of it. `git log` is there if you want to look for yourself.

## If you don't want AI-assisted work

That's fair, and you don't have to use it. Everything here is open under the GPL-3.0, so you can read exactly what it is. The developer notes in `docs/dev/` are technical notes written during the project, many of them by Claude.
