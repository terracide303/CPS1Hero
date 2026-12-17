# Troubleshooting

## Black picture or flicker

Check the power first. If the picture is black, flashes on and off, or the monitor says "no signal" (or its LED turns red), the board is most likely getting too little power from a USB port.

Plug a power supply into the carrier board, not only the USB cable of your computer. You can leave the USB cable in for flashing, but add the carrier supply. This was the cause of exactly this problem on my board, and with the supply on the carrier the picture was stable.

## The picture is there but my monitor doesn't like it

The core sends 768x448 inside a 864x524 frame at about 59.6 Hz (a line frequency of about 31 kHz, with a pixel clock of 27 MHz). That's an unusual timing. It works on my monitor, but not every monitor or TV has to accept it. If yours shows "out of range" or nothing, try another screen and tell me which one didn't work.

## Colour bars, nothing else

That's normal at power-up, because no game starts by itself. Open the menu (Select + Start, or F12, or the USER button) and choose Game (.cps1). You can also turn on Setup > Autoload and Save settings, but I haven't confirmed Autoload on a board yet.

## The menu doesn't open

Press Select and Start at the same time on the pad. Pads differ in which buttons they call Select and Start, so try the keyboard (F12) or the USER button on the board. A pad that stopped working after the first use of the menu was a bug of earlier beta versions, fixed since.

## I picked a game and nothing happens for a long time

A game should load in a few seconds (about 2.5 s for 5.6 MB, with the picture after 4 to 5 s). If it takes a minute or more, there are two likely causes.

- `cps1.ini` has an old `image1=/sd/game.cps1` line. That's the old slow route, which takes 65 to 70 s at power-up and blocks the menu until it is done. Delete the line, or pick the game with Game (.cps1) and press Save settings. That writes `drive0=/sd/game.cps1`.
- The `.cps1` file is not contiguous on the card, because it was copied in pieces or the card is full of old files. It still loads, only slower. Copy the big files first onto a freshly formatted card. `tools/check_contiguous.py` in the core repository checks it ([FAQ](FAQ.md#why-does-loading-take-so-long)).

During the load the screen stays black or on colour bars. Then the game's self-test appears, and then the game.

## My game is not in the file list

- The file must end in `.cps1`. A zip doesn't work, so convert it first ([CONVERT.md](CONVERT.md)).
- The SD card must be FAT32.
- The menu shows all folders, so look in the folder where you put it.

## The game starts but looks scrambled, or doesn't start

- Convert it again with the current converter. Earlier converters made wrong files for some games (Ghouls'n Ghosts and the other games with padding).
- Check that the game is in [GAMES.md](GAMES.md). QSound games and CPS2 games don't run.
- A game other than Final Fight, Mercs and Strider may be one that nobody has tried on a board yet. Tell me the set name and what you see.

## No sound

- The sound is on HDMI. The monitor or TV must play HDMI sound, and its volume must be up.
- In Menu > Mixer all three volumes should be at 16 (normal) or higher.
- If you hear crackling or clicks, tell me the game and what you hear.

## Settings are not remembered

Choose Save settings in the main menu. It writes `cps1.ini` on the SD card. If the card is write-protected or not FAT32, nothing can be saved.

## The converter says...

See the table in [CONVERT.md](CONVERT.md#what-the-messages-mean). The short version is this. Files missing: add the parent zip. Other MAME version: get the MAME 0.282 set. CRC error or Not a readable zip: download the file again. QSound or Unknown set: this game can't run on the core.

## Flashing doesn't work

Check the cable and use the USB-C port next to the HDMI socket. Scanning for the board can be unreliable, so just try the command again. Use `--write-flash` if you want the core to stay after unplugging.
