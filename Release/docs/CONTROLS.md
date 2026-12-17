# Controls

## Gamepad (USB)

Any USB gamepad that the FPGA-Companion firmware knows will do. An SNES-style pad works well.

| Pad | In the game |
|---|---|
| D-pad | Joystick |
| Buttons 1 to 4 (the four face buttons) | Fire 1 to 4 |
| L | Fire 5 |
| R | Fire 6 |
| Select | Insert coin (player 1; on the second pad, player 2) |
| Start | Start (player 1; on the second pad, player 2) |
| Select + Start together | Open the menu (it also gives one coin and start pulse, which does no harm with free play on) |

Final Fight uses fire 1 to attack and fire 2 to jump. The Street Fighter II family has six buttons, fire 1 to 6, which are the four face buttons plus L and R. A second USB pad is player 2, with the same mapping.

## Keyboard

| Key | Player 1 | | Key | Player 2 |
|---|---|---|---|---|
| Arrow keys | Joystick | | I J K L | Up, left, down, right |
| Z X C | Fire 1 to 3 | | G H T Y U O | Fire 1 to 6 |
| A S D | Fire 4 to 6 | | 2 | Start 2 |
| 1 | Start 1 | | 6 | Coin 2 |
| 5 | Coin 1 | | | |
| F12 | Open the menu | | | |

The USER button on the board gives coin 1 and opens the menu too.

## DB9 joystick

DB9 port 1 of the Icepi Zero carrier works with a stick and two fire buttons (fire 1 and 2). A second DB9 port is not used. I haven't checked that on the carrier.

## Turbo (auto-fire)

You find turbo under Menu > Setup > Controller.

- Turbo: Off / Fire 1 / Fire 2 / Fire 3. The chosen button pulses while you hold it, for both players.
- Turbo rate: Slow (about 9.5 times per second) or Fast (about 19 times per second).
- Swap pads: swaps player 1 and 2 (pad, start and coin).

## Not in this beta

The rotary dial of Forgotten Worlds and similar games isn't supported. There are only buttons (rotate left and right are pad buttons), which is playable but awkward. Vertical games are shown sideways.

Status: I used the pad and the menu on the board with Final Fight, Mercs and Strider. I haven't checked the keyboard mapping, the second player, DB9, turbo and swap pads on a board myself.
