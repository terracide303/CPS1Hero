# AI disclosure

I want to be fully transparent about how CPS1Hero is made.

## These are ports

I did not invent any of this. CPS1Hero takes work that other people made and brings it to one more platform, the **Icepi Zero 45F**:

- the CPS1 game logic is **Jotego's jtcps1** (jtcores, GPL-3.0)
- the 68000 is **Jorge Cwik's fx68k**
- the framework, the menu and the microcontroller firmware come from the **MiSTle-Dev** family (FPGA-Companion)
- the games belong to **Capcom**; the ROM layouts come from MAME and the jtbin files

**I stand on the shoulders of giants, and all the credit goes to them.** The full list is in [CREDITS.md](CREDITS.md). If I have forgotten someone, tell me and I will add them.

## I use Claude

I use **Claude** (Anthropic's AI, through Claude Code) wherever I can, because it lets me bring more cores to this platform than I could on my own. Claude wrote most of the code, the converter, the tests and these pages. By my honest estimate that is roughly 80% of the work. What I do:

- decide what to build, and in what order
- run every build on real hardware (the Icepi Zero 45F)
- test everything I am able to test, and say what I could not
- correct what is wrong and make the small changes myself

## How well it is tested

I do this as well and as honestly as I can. The **Status** section of the [README](README.md) lists what I have confirmed on my board and what I have not. I do not claim anything that I have not seen working. AI-written code can contain mistakes that I did not notice. If you find one, please open an issue.

This repository is the **source** of CPS1Hero (FPGA code, build scripts, simulation, developer notes). The ready-made bitstream, the converter and the user documentation live in [CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release); it carries the same disclosure.

## The commits are the record

Every commit that Claude worked on carries a `Co-Authored-By: Claude` line. `git log` therefore shows how much Claude did, and which changes are mine alone. I would rather you can check it than take my word for it.

## If you do not want AI-assisted work

That is fair. You do not have to use it. Everything here is open under the GPL-3.0, so you can read exactly what it is. The developer notes in `docs/dev/` are working notes written during the project (many by Claude, in the voice of a session log); they are kept as they are so that the history stays honest.
