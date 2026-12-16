# The .cps1 container format

> User guides (install, menu, controls, games, FAQ) are in [CPS1Hero-Release](https://github.com/terracide303/CPS1Hero-Release). This page is the format specification of the `.cps1` file.


A `.cps1` file is what a MiSTer would download for a jtcps1 `.mra` (`<rom index="0">`), plus a 64-byte metadata trailer that this port adds.
It is produced by `tools/make_cps1.py` from your own MAME romset zip and contains game data: keep it out of git, put it on the SD card.

```
offset 0            64-byte jtcps1 header (from the MRA, unchanged)
offset 64           main CPU (68000) ROM, 16-bit words, byte-swapped as the MRA says
offset 64+Z         Z80 program ROM   (Z = bytes 0..1 of the header, little endian, in 1 KiB units)
offset 64+O         OKI ADPCM samples (O = header bytes 2..3, 1 KiB units)
offset 64+G         graphics ROMs     (G = header bytes 4..5, 1 KiB units)
end-64              metadata trailer (64 bytes, this port; see below)
```

The header bytes 6..39 hold the CPS-B register layout / ID of the game, 39[7] = Pang! 3 ROM decryption, 40[1:0] = joystick/dial mode (see jtcores `cores/cps1/cfg/mame2mra.toml`).
The core (jtframe_dwnld, `BALUT_MAP`) uses bytes 0..5 to place Z80 / OKI / gfx in the SDRAM banks, so containers of different games can be mixed freely.

## Metadata trailer (version 1)
The board's loader (`src/ecp5/companion/rom_loader_sd.sv`) knows the size of the selected file; the last 64 bytes are NOT sent to the core, they are captured. If bytes 0..8 are `CPS1META` + version 1 the DIP logic uses them; a container without a trailer loses its last 64 bytes (graphics padding) and the Final Fight defaults are used.

| offset | meaning |
|---|---|
| 0..7 | magic `CPS1META` |
| 8 | version = 1 |
| 9 | bit0: vertical monitor (information only, the picture is not rotated in this beta) |
| 10, 11, 12 | DSWA, DSWB, DSWC defaults (from the MRA `<switches default=..>`, as the 68000 reads them) |
| 13 | players (1..4), information |
| 14 | number of fire buttons (3 or 6), information |
| 16 | Free play dip |
| 17 | Flip screen dip |
| 18 | Difficulty dip (field) |
| 19..22 | Difficulty field values for the OSD levels Easiest, Easy, Hard, Hardest |
| 23 | Test dip (the MRA "Game Mode" dip, `Test` = on) |
| 24..63 | game name, ASCII, zero padded |

Single-bit dip byte (16, 17, 23): `[7]` valid, `[6:5]` DSW byte (0 = A, 1 = B, 2 = C), `[4:2]` bit number, `[0]` the bit value that means ON.
Difficulty byte (18): `[7]` valid, `[6:5]` DSW byte, `[4:2]` lowest bit, `[1:0]` width minus 1 (1 to 4 bits).
Where the MRA has no matching dip the byte is 0 (not valid) and the OSD option does nothing for that game.

## How the core uses it (`src/core/cps1_dipmeta.v`)
`DIP = defaults`, then the OSD: Free play ON/OFF sets/clears the free-play bit, Flip likewise, Test mode ON forces the test dip and drives the core's `dip_test` input, Service ON drives the `service` input, Difficulty "Game default" leaves the field alone and Easiest/Easy/Hard/Hardest write the stored field value.
The "Easy" and "Hard" values are the midpoints between the game default and the extremes, so "Game default" is the "Normal" of the game. The easy/hard direction is guessed from the MRA labels (words like Easy/Hard, or numbers where a higher number means harder); check it in a game you know.
Final Fight example (trailer bytes 10..23): `ff f4 9f 02 03 00 c8 d0 a2 07 05 02 00 dc`: free play = DSWC bit 2 (ON = 0), flip = DSWC bit 4, difficulty = DSWB bits 2..0 with levels 7, 5, 2, 0, test = DSWC bit 7.

The settings chosen in the OSD (and the last selected file, `drive0=` since beta6; `image1=` was the old slow route up to beta5) are stored by "Save settings" in `cps1.ini` on the SD card; they apply to every game (the OSD overrides are re-applied on top of each game's own defaults).
