# Install

You need two things on the board: the core (the FPGA bitstream, written once) and your games on the SD card.

> Download: `CPS1Hero_beta6.bit` is in the [bitstream folder](../bitstream). Check it with `shasum -a 256 CPS1Hero_beta6.bit`. The result must be `9f7c3fb974b9abd0aa14064c3aab30921d8ab2f1e6b958249a3fffd31b545a0b`. The FPGA source is in [the rest of this repository](../../README.md).

## 1. What you need

- An Icepi Zero 45F on the MiSTle carrier board, with an RP2350 (Pico 2) on it
- A micro SD card, formatted FAT32
- An HDMI screen or TV, and a USB gamepad (or a keyboard)
- A power supply on the carrier (see below)
- [openFPGALoader](https://github.com/trabucayre/openFPGALoader) on your computer (Windows, macOS or Linux)

## 2. The RP2350 firmware

The RP2350 runs [FPGA-Companion](https://github.com/MiSTle-Dev/FPGA-Companion), which reads the gamepads and shows the menu. If your board already runs a MiSTle core, it has it already. If not, unplug the carrier, hold SW1 and plug it in at J2. A drive called `RP2350` appears. Copy the `.uf2` file onto it and the drive disappears by itself.

CPS1Hero needs a standard FPGA-Companion for the RP2350 from July 2025 or later. The fast loader uses the drive and direct-load command that was added to it then (FPGA-Companion `sdc.c`, commands 4 and 6). Builds from the MiSTle-Dev/FPGA-Companion repository since then have it, and so does the RP2350 firmware that comes with PCEHero. I checked that in the source and I haven't tested CPS1Hero with every build. I tested the beta with the firmware that was already on my board, and I didn't write down its exact build. If a game takes about a minute to load instead of a few seconds, look here first.

## 3. The core (once)

Connect the Icepi to your computer with USB-C (next to the HDMI socket) and run:

```
openFPGALoader -b icepi-zero --write-flash CPS1Hero_beta6.bit
```

This writes the core to the board's flash, so it is still there after you unplug. If you load it to RAM only, without `--write-flash`, it's gone when the power goes.

### Power

After flashing, power the board from a supply plugged into the carrier, not only from the USB cable of a computer. With USB power alone I got a black or flickering picture, and the monitor said "no signal". If you need the USB cable for flashing, plug the carrier supply in as well.

## 4. The SD card

Format the card as FAT32 and put your converted games on it. Any folder works, because the menu shows all folders. A tidy layout looks like this:

```
/games/                                      <- your .cps1 files
    Final Fight (World, set 1) [ffight].cps1
    Strider (USA, B-Board 89624B-2) [strider].cps1
    ...
/cps1.ini                                    <- optional, written by the menu (Save settings)
```

A game is one `.cps1` file. Make them with the converter ([CONVERT.md](CONVERT.md)), because a MAME zip doesn't work directly.

`cps1.ini` is optional. The menu entry Save settings creates it, and it remembers your settings and the last game.

The fast loader (about 2.5 s for 5.6 MB) needs every `.cps1` file to lie in one piece (contiguous) on the card. Copying the files one after the other onto a freshly formatted card, the biggest first, does that. To check a card, run `python3 tools/check_contiguous.py` from the core repository (it isn't part of this repository). A file in pieces still loads, only slower.

`cps1.ini` has the game line `drive0=/sd/game.cps1`. An old `image1=` line is the old slow route, which takes 65 to 70 s at power-up while the menu is blocked. Delete it. Save settings writes `drive0=` for you.

## 5. First start

1. Power on. You see colour bars. That's normal, because no game starts by itself.
2. Press Select and Start together on the pad (keyboard: F12, or use the USER button on the board). The menu opens.
3. Choose Game (.cps1) and pick a file. The core loads the game. A game of 5.6 MB loads in about 2.5 seconds, and the picture is there after 4 to 5 seconds (see the [FAQ](FAQ.md#why-does-loading-take-so-long)). The screen shows the game's self-test first, then the game.
4. You can pick another file from the menu at any time. The core restarts with the new game and you don't need to power off.

To start the last game by itself next time, see [MENU.md](MENU.md): Setup > Autoload, then Save settings. I haven't confirmed Autoload on a board.
