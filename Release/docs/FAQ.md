# FAQ

## What is this?
CPS1 is the arcade board Capcom used from 1988 for Final Fight, Street Fighter II, Ghouls'n Ghosts and many more. CPS1Hero plays those games on an Icepi Zero 45F (an FPGA board), using [Jotego's jtcps1](https://github.com/jotego/jtcores) core.

## Do you give me the games?
No, and nobody here can. You need your own game files: MAME zips of CPS1 games you own. The converter turns them into `.cps1` files.

## Is my data safe? Is anything uploaded?
The converter (web page and command line) runs on your computer. The web page has no server part. Your zips are read from your disk by the browser, and the result is made in the browser. Once the page has loaded you can switch your network off and it still works.

## Which games work?
159 CPS1 games are in the list ([GAMES.md](GAMES.md)). I have seen Final Fight, Mercs and Strider run on the board. The others use the same core and I expect them to run, but I haven't seen it, so they are marked untested.

## Which games don't work?
- QSound (CPS1.5) games such as Cadillacs and Dinosaurs, The Punisher, Warriors of Fate, Saturday Night Slam Masters and Muscle Bomber. The core has no QSound yet.
- CPS2 games.
- Bootlegs and hacks that the jtcps1 authors don't list.

## Which MAME version do I need?
The list uses the names and file contents of MAME 0.282. Older zips often work, because the converter recognises a game by the files inside and not by the zip's name. An old `captcomm.zip`, for example, is found as the game it is called today. If the files themselves differ (another dump), the converter says so.

## Why do clone sets need the parent zip?
MAME stores the files that two versions share only once, in the parent zip. `sf2ce.zip` has only the differences with `sf2.zip`. Put both in the same folder or drop both together.

## Why does loading take so long?
It shouldn't, any more. Since beta6 the FPGA reads the SD card itself (direct mode). On my board a game of 5.6 MB loads in about 2.5 seconds, and the picture is there after 4 to 5 seconds. I haven't timed Final Fight, and going by its size it should take around 1.5 seconds.

The file has to lie in one piece (contiguous) on the SD card. Copy the big files first, one after the other, onto a freshly formatted card. The script `tools/check_contiguous.py` in the core repository tells you whether a file is contiguous. A file in pieces still loads, only slower.

If loading takes a minute or more (I measured 65 to 70 seconds), the old slow route is in use. It goes at 80 KB per second through the RP2350 microcontroller, and the menu is blocked meanwhile. The usual cause is an old `image1=/sd/game.cps1` line in `cps1.ini`. Delete it, or pick the game with Game (.cps1) and press Save settings, which writes `drive0=/sd/game.cps1`. See [TROUBLESHOOTING.md](TROUBLESHOOTING.md).

## Do I need a coin?
No, free play is on by default. You can switch it off in the menu (Setup > Game options) and use Select as the coin button.

## Can I use a keyboard?
Yes, see [CONTROLS.md](CONTROLS.md). A gamepad is nicer, and the menu is easiest with a pad (Select + Start).

## Can two people play?
Player 2 is a second USB pad or the second keyboard block. I haven't tested a second player on the board yet.

## Why is there no sound on my monitor?
The sound goes over HDMI, so the monitor or TV must play HDMI sound. A monitor without speakers needs headphones or speakers on its own audio jack. The mixer in the menu sets the volumes.

## Is it exactly like the arcade?
It is Jotego's jtcps1, which is made to be very close to the arcade board. I haven't compared timing or sound myself.

## Can I rotate vertical games?
Not yet. They are shown sideways.

## The picture is black or flickers
Check the power, see [TROUBLESHOOTING.md](TROUBLESHOOTING.md#black-picture-or-flicker).

## Where does the code come from, and can I get the source?
The game logic is Jotego's (GPL-3.0), and the core is GPL-3.0 too, so the source belongs with the bitstream. The bitstream (beta6) is in the bitstream folder. The FPGA source is in [the rest of this repository](../../README.md) (GPL-3.0). The converter, its tests and these docs are in this repository.

## Can I help or report something?
Yes. Tell me the set name (for example `sf2ce`), what you did and what you saw. A photo of the screen helps.
