# Converting your own CPS1 ROM zips (one page)

> **Just want to convert your games?** The easiest way is the [online converter](https://terracide303.github.io/CPS1Hero-Release/convert/) or `cps1convert.py` in [CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release) (step by step: its `docs/CONVERT.md`). This page describes the developer tool `tools/make_cps1.py` of this repository; both make the same files.


You need: Python 3 (3.8 or newer, nothing to install), your MAME romset zips (for example `ffight.zip`) and the MRA files of the jtcps1 core.
The MRA files are small text files without game data; get them from https://github.com/jotego/jtbin (folder `mra`, files like `ffight_world1.mra`). Put the ones you need in a folder, e.g. `~/cps1-mra`.

## Convert
```
python3 tools/make_cps1.py --mra ~/cps1-mra --romdir ~/roms --out ~/cps1-games  ffight captcomm kod 1941
python3 tools/make_cps1.py --mra ~/cps1-mra --romdir ~/roms --out ~/cps1-games  --all      # every zip in ~/roms
python3 tools/make_cps1.py --mra ~/cps1-mra --romdir ~/roms --suggest --all          # table: zip name -> MRA, coverage, no conversion
```
`--romdir` indexes every zip of a folder by CRC, so a clone set finds the files it shares with its parent (and with any other set) without `--parent`.
The MRA is chosen by ROM CRC, not by name: old MAME set names (MAME 0.13x: `captcomm`, `kod`, `1941`, `pang3` ...) do not mean the same dump as the same name today, so the table shows e.g. `captcomm -> captcommr1`. `--alias OLD=NEW` forces an MRA setname. A zip that no MRA is built from (bootlegs, hacks, `sf2m1`...) or whose files are partly absent is reported with the missing file names and CRCs (`FAILED ...`); `--allow-crc-mismatch` uses same-named files with another CRC (another dump), the game may not run.
QSound games (`dino`, `punisher`, `wof`...) are reported as not supported.
* The zip name does not have to match an MRA name (see above). Output file name = zip name + `.cps1`.
* `--out` is a folder OUTSIDE this git repository (the tool refuses to write inside any git work tree: the result contains the game).
* Without `--romdir` a clone set needs its parent zip: `--parent sf2.zip` (repeatable).
* Several zips at once: `... --out ~/cps1-games a.zip b.zip` (the same `--parent`s apply to all).
* `python3 tools/make_cps1.py --list ~/cps1-mra` shows the MRA set and whether each game is supported.

The tool prints the size, the region offsets and the DIP information it found (free play, flip, difficulty, test). If a ROM file is missing or has a wrong CRC it stops and says which one.

## Use
1. Copy the `.cps1` files to the SD card (any folder; for example `/games`) and `cps1.ini` to the SD card root (the repo has an example, `examples/cps1.ini`; it says `drive0=/sd/game.cps1`; the OSD can write it for you: `Save settings` writes `drive0=` since beta6). An old `image1=/sd/game.cps1` line is the old slow route (about 65 to 70 s load at power-up, and the OSD stays blocked meanwhile, docs/dev/OSD-LATE.md): remove it. For the fast route (about 2.5 s for 5.6 MB, confirmed on the board) the `.cps1` file must lie contiguous on the card: copy the big files first or use a freshly formatted card, and check with `python3 tools/check_contiguous.py` (docs/dev/DIRECTLOAD.md).
2. Power on, press Select+Start on the pad (or F12 on a keyboard, or the USER button), choose `Game (.cps1)`, pick a file. The game starts by itself; another file can be picked later without powering off (the core resets).
3. `Save settings` writes the last game and the options to `cps1.ini`; the board starts that game next time.

## Which games work
The jtcps1 core covers the CPS1 board family with a YM2151 + OKI M6295 sound system. The MRA set made by `mame2mra` (jtcores `cores/cps1/cfg/mame2mra.toml`) contains roughly 170 sets: Final Fight, Street Fighter II (all World/USA/Japan/Champion Edition/Hyper Fighting/Turbo variants), Ghouls'n Ghosts, Strider, Forgotten Worlds, Mercs, Magic Sword, King of Dragons, Knights of the Round, Captain Commando, 1941, Varth, Willow, Nemo, Carrier Air Wing, Mega Twins, Dynasty Wars, Quiz and Dragons, Pang! 3, Mega Man (Rockman), Street Fighter Zero (CPS "ch" boards), U.N. Squadron (Area 88), Three Wonders and more (`--list` shows exactly what your MRA folder contains). The authors skip some sets that do not boot (certain bootlegs, `ganbare`, `pmonster`, `ffightae` ...).

NOT supported in this beta (the tool refuses them, `--list` marks them `NO`):
* CPS1.5 / QSound games (MRA `<rbf>` is not `jtcps1`): Cadillacs and Dinosaurs, The Punisher, Warriors of Fate and other QSound boards. They need another core.
* CPS2 games.
* Bootlegs and sets the jtcps1 authors list as "won't boot".

Games that need special handling (all taken from the MRA, nothing for you to do, but not verified on this board):
* Pang! 3: ROM decryption bit in the header.
* Dial / rotary games (Forgotten Worlds `forgottn*`, `mpumpkin`): the original uses a rotary dial; this beta only maps buttons (rotate left / right = the pad buttons), so they are playable but awkward.
* Games with 6 buttons (the Street Fighter II family) use pad buttons 1..6 (face buttons + L + R); see `docs/INPUTS.md`.
* Vertical-monitor games are shown horizontally (no rotation in this beta).

Verified on the board so far: Final Fight, Mercs and Strider (when this page was first written only Final Fight (World set 1) had been tried). The current list is in the Status section of README.md. Everything else is "should work per the MRA"; report problems with the set name.
