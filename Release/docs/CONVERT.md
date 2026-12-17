# Convert your games

The core doesn't read MAME zip files. It reads `.cps1` files, which are one file per game with the game's data in the order the core wants it. You make them from your own MAME CPS1 zips.

I can't give you any game files, and this repository has none. The converter only knows the rules (which file of a zip goes where). The game data comes from your zips and stays on your computer.

You can use the web page or the command line. They make exactly the same files.

## What you need

- Your MAME CPS1 romset, with one zip per game, for example `ffight.zip`, `sf2.zip` and `sf2ce.zip`. The names and contents should be those of MAME 0.282. Older names (for example `captcomm.zip`) are recognised by the files inside.
- The parent zip for clone sets. `sf2ce.zip` holds only what differs from `sf2.zip`, so put both in the same folder (or drop both on the page) and the converter finds the files itself.
- All your zips in one folder. Sub-folders are fine.

## A. In the browser (easiest)

> [SCREENSHOT PLACEHOLDER 1 - the empty converter page with the big drop zone: `images/convert_1_empty.png`. Not taken yet.]

1. Open the converter page: [https://terracide303.github.io/CPS1Hero-Release/convert/](https://terracide303.github.io/CPS1Hero-Release/convert/). You can also double-click `docs/convert/index.html` from this repository. It should work in any current browser (Chrome, Edge, Firefox, Safari), but I haven't tried them all.
2. Drag your folder (or your zip files) onto the dashed box, or press Choose a folder... or Choose zip files.... Everything happens inside your browser, on your computer. Nothing is uploaded.

> [SCREENSHOT PLACEHOLDER 2 - the page after dropping a folder, with the green and red result rows: `images/convert_2_result.png`. Not taken yet.]

3. Wait a few seconds. You get one line per zip:
   - OK (green): converted. A Download button appears.
   - OK (other name): converted. Your zip has an older MAME name, and nothing is wrong.
   - Not supported: QSound (CPS1.5). The core can't play this game yet.
   - Unknown set: not a CPS1 game the core can play (CPS2, a bootleg, a hack and so on).
   - Files missing, Other MAME version or Damaged file: the line says which file and what to do.
4. Press Download all as zip, unpack it, and copy the `.cps1` files to your SD card (for example into a folder `/games`). In Chrome and Edge you can also press Save into a folder... and pick the SD card directly.

For fast loading, the `.cps1` file has to lie in one piece (contiguous) on the SD card. Then a game of 5.6 MB loads in about 2.5 s. Copy the biggest files first, one after the other, onto a freshly formatted card. `tools/check_contiguous.py` in the core repository checks a card.

> [SCREENSHOT PLACEHOLDER 3 - the downloaded `.cps1` files in a folder on the SD card: `images/convert_3_sdcard.png`. Not taken yet.]

The file names are the game's title plus your zip's name, for example `Final Fight (World, set 1) [ffight].cps1`. A switch on the page gives plain names instead (`ffight.cps1`).

## B. On the command line

You need Python 3.8 or newer and nothing else, no packages.

```
python3 cps1convert.py <folder-with-your-zips> -o <output-folder>
```

Examples:

```
python3 cps1convert.py ~/roms/cps1                      # writes into ./cps1-games
python3 cps1convert.py ~/roms/cps1 -o /Volumes/SD/games
python3 cps1convert.py ffight.zip sf2.zip sf2ce.zip -o out
```

On Windows use `py cps1convert.py C:\roms\cps1 -o D:\games`. You can also start the script without arguments and drag your folder into the window.

It prints one line per zip and a summary. These options are useful:

| Option | What it does |
|---|---|
| `-o FOLDER` | Where the `.cps1` files go (default `./cps1-games`) |
| `--names set` | Short file names: `ffight.cps1` |
| `--lang nl` | Messages in Dutch (default: your system language) |
| `--dry-run` | Check everything and write nothing |
| `--list` | Show which games the converter knows |
| `--report FILE` | Also write the result per zip as JSON |

The output folder must not be inside a git repository. The tool refuses, because game data must never be committed.

## What the messages mean

| Message | What it means | What to do |
|---|---|---|
| OK | Converted | Copy to the SD card |
| OK (other name) | Converted, older MAME name | Nothing |
| Not supported: QSound (CPS1.5) | Cadillacs and Dinosaurs, Punisher, Warriors of Fate and others use a sound chip the core doesn't have yet | Nothing to do, no file is made |
| Unknown set | Not in the list: CPS2, a bootleg or hack, or not an arcade zip | Nothing to do |
| Files missing | The zip looks like a known game, but files are not found in any zip you gave | Add the parent zip (the message names it), or get a complete set |
| Other MAME version | The files have the right names but other contents (another dump) | Get the set from MAME 0.282 |
| Damaged file in zip (CRC error) | The zip is broken | Download or copy it again |
| Not a readable zip | The file is not a zip, or it is cut off | Download or copy it again |
| Unpack first | A `.7z` or `.rar` | Unpack it and use the zips inside |

## Check that it worked

A `.cps1` file is a few MB (Final Fight is 3.3 MB). Put it on the SD card, open the menu on the board, choose Game (.cps1) and pick it. The format itself is described in [CONTAINER.md](CONTAINER.md).

## For developers

- `scripts/gen_games.py <folder with the jtbin .mra files>` makes `data/games.json`, `docs/convert/games.js` and the copy inside `cps1convert.py` from the layout files of the jtcps1 core. The `.mra` files hold no game data.
- `python3 -m unittest discover -s tests` runs the tests (made-up data only).
- `tests/verify_local.sh <romdir> <refdir>` compares the converters, byte for byte, with containers you made before. It needs your own romset and never copies anything into the repository.
