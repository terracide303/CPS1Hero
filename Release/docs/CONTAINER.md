# The .cps1 file format

A `.cps1` file is what a MiSTer downloads for a jtcps1 `.mra` (`<rom index="0">`), plus a 64-byte trailer that this port adds. It contains the game. It is made from your own zip, and you keep it for yourself.

```
offset 0            64-byte jtcps1 header (from the .mra, unchanged)
offset 64           main CPU (68000) ROM, 16-bit words, byte order as the .mra says
offset 64+Z         Z80 program ROM   (Z = header bytes 0..1, little endian, in 1 KiB units)
offset 64+O         OKI ADPCM samples (O = header bytes 2..3, 1 KiB units)
offset 64+G         graphics ROMs     (G = header bytes 4..5, 1 KiB units)
end-64              metadata trailer (64 bytes, see below)
```

The header bytes 6..39 hold the game's CPS-B register layout / id; 39[7] = Pang! 3 ROM decryption, 40[1:0] = joystick / dial mode (see the jtcores `mame2mra.toml`). The core uses bytes 0..5 to place the Z80, OKI and graphics data in the SDRAM banks.

## Trailer (version 1)

The board's loader knows the size of the selected file. The last 64 bytes are not sent to the core but kept for the DIP logic. If bytes 0..8 are `CPS1META` followed by version 1, the menu options use them. A file without a trailer loses its last 64 bytes (graphics padding) and gets the Final Fight defaults.

| offset | meaning |
|---|---|
| 0..7 | magic `CPS1META` |
| 8 | version = 1 |
| 9 | bit 0: vertical monitor (information) |
| 10, 11, 12 | DSWA, DSWB, DSWC defaults (the `.mra` `<switches default=..>`) |
| 13 | players (1..4), information |
| 14 | number of fire buttons (3 or 6), information |
| 16 | Free play switch |
| 17 | Flip screen switch |
| 18 | Difficulty switch (field) |
| 19..22 | Difficulty values for Easiest, Easy, Hard, Hardest |
| 23 | Test switch (the "Game Mode" switch; `Test` = on) |
| 24..63 | game name, ASCII, zero padded |

Single-bit switch bytes (16, 17, 23): `[7]` valid, `[6:5]` DSW byte (0 = A, 1 = B, 2 = C), `[4:2]` bit number, `[0]` the bit value that means ON. Difficulty byte (18): `[7]` valid, `[6:5]` DSW byte, `[4:2]` lowest bit, `[1:0]` width minus 1. Where the `.mra` has no matching switch, the byte is 0 and the menu option does nothing for that game.

Final Fight, trailer bytes 10..23: `ff f4 9f 02 03 00 c8 d0 a2 07 05 02 00 dc`.

## Where the layout rules come from

`data/games.json` holds, per game, the steps that the `.mra` file describes. A step is a literal block (the header, `FF` padding), a piece of a file (`offset`, `length`, `repeat`), or several files interleaved to 16 or 64 bits with a map like `00002100`. Files are looked up by CRC32 in the zips. After building, the converter checks that the Z80, OKI and graphics offsets of the header fall exactly on the end of a step. If they don't, a file has the wrong size and no `.cps1` is written.
